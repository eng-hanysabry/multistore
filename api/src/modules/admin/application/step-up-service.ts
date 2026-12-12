import { randomUUID } from 'node:crypto';
import {
  AdminDatabase,
  AdminIdentityReader,
  AdminRepository,
  PasswordVerifier,
} from '../domain/admin-ports';
import { ADMIN_ACTIONS, AdminError, STEP_UP_WINDOW_MS, parseStepUp } from '../domain/admin-rules';
import { AdminActor } from './admin-service';
import { AdminAuditWriter } from './admin-audit-writer';

/**
 * D3 step-up: password re-entry with a five-minute window (approved decision D3).
 *
 * The password is verified against the user's existing argon2id hash through the same hasher
 * the login flow uses (spec 9: one hashing mechanism, no new dependency). The
 * verification runs on the ordinary runtime connection because ADM-05 forbids the admin role
 * any grant on password hashes; only the resulting state is written on the admin connection.
 *
 * Properties that matter:
 * - Bound to the user AND the session: a row for another user or another session never
 *   satisfies a check, so a step-up cannot be replayed across accounts.
 * - The window is server-side state with a table CHECK that forbids more than five minutes,
 *   not a client claim and not a cookie.
 * - A wrong password and an unverifiable account give the same generic refusal, so the
 *   endpoint is not an account or password oracle. Guessing is bounded by the admin throttler
 *   (5 per minute per user, 20 per minute per IP), which is why this endpoint is the one admin
 *   route with an identity bucket.
 * - Nothing about the password is stored or logged: only verified_at and expires_at.
 */

/** Same dummy hash the login flow uses, so an unknown account costs one verification too. */
const DUMMY_HASH =
  '$argon2id$v=19$m=19456,t=2,p=1$c2FsdHNhbHRzYWx0c2FsdA$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

export interface StepUpResult {
  readonly expiresAt: string;
  readonly validForSeconds: number;
}

export class AdminStepUpService {
  constructor(
    private readonly db: AdminDatabase,
    private readonly repo: AdminRepository,
    private readonly identity: AdminIdentityReader,
    private readonly hasher: PasswordVerifier,
    private readonly audit: AdminAuditWriter,
    private readonly ids: () => string = () => randomUUID(),
    private readonly clock: () => Date = () => new Date(),
  ) {}

  async verify(actor: AdminActor, body: unknown): Promise<StepUpResult> {
    const requestId = this.ids();
    let password: string;
    try {
      password = parseStepUp(body).password;
    } catch {
      await this.audit.recordOutsideTransaction({
        actorUserId: actor.userId,
        actorRole: 'SUPER_ADMIN',
        action: ADMIN_ACTIONS.stepUp,
        outcome: 'REJECTED',
        requestId,
        detail: { reason: 'password_shape' },
      });
      throw new AdminError('VALIDATION', 'password_shape', requestId);
    }

    const hash = await this.readHash(actor);
    const matches = await this.hasher.verify(hash ?? DUMMY_HASH, password);
    if (hash === null || !matches) {
      await this.audit.recordOutsideTransaction({
        actorUserId: actor.userId,
        actorRole: 'SUPER_ADMIN',
        action: ADMIN_ACTIONS.stepUp,
        outcome: 'REJECTED',
        requestId,
        // One reason for both cases: the audit says a verification failed, never why.
        detail: { reason: 'step_up_failed' },
      });
      throw new AdminError('FORBIDDEN', 'step_up_failed', requestId);
    }

    const now = this.clock();
    const expiresAt = new Date(now.getTime() + STEP_UP_WINDOW_MS);
    try {
      await this.db.transaction(async (tx) => {
        await this.repo.insertStepUp(tx, {
          id: this.ids(),
          userId: actor.userId,
          sessionId: actor.sessionId,
          verifiedAt: now,
          expiresAt,
        });
        await this.audit.write(tx, {
          actorUserId: actor.userId,
          actorRole: 'SUPER_ADMIN',
          action: ADMIN_ACTIONS.stepUp,
          outcome: 'ALLOWED',
          requestId,
          detail: { stepUpExpiresAt: expiresAt.toISOString() },
        });
      });
    } catch (err) {
      await this.audit.recordOutsideTransaction({
        actorUserId: actor.userId,
        actorRole: 'SUPER_ADMIN',
        action: ADMIN_ACTIONS.stepUp,
        outcome: 'FAILED',
        requestId,
        detail: { reason: 'step_up_write_failed' },
      });
      if (err instanceof AdminError) throw new AdminError(err.code, err.reason, requestId);
      throw new AdminError('UNAVAILABLE', 'step_up_write_failed', requestId);
    }
    return {
      expiresAt: expiresAt.toISOString(),
      validForSeconds: STEP_UP_WINDOW_MS / 1000,
    };
  }

  private async readHash(actor: AdminActor): Promise<string | null> {
    try {
      return await this.identity.readPasswordHash(actor.userId);
    } catch {
      // Unreadable credential state fails closed: no step-up is granted.
      return null;
    }
  }
}
