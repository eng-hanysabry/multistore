import {
  CanActivate,
  ExecutionContext,
  ForbiddenException,
  Inject,
  Injectable,
  ServiceUnavailableException,
  SetMetadata,
  UnauthorizedException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { randomUUID } from 'node:crypto';
import { RequestSecurity } from '../../../common/auth/request-security';
import { toSafeError } from '../../../common/errors/safe-error';
import {
  ADMIN_DATABASE,
  ADMIN_IDENTITY,
  AdminDatabase,
  AdminIdentityReader,
  AdminRepository,
  ADMIN_REPOSITORY,
} from '../domain/admin-ports';
import { AdminAction, AdminError } from '../domain/admin-rules';
import { AdminActor } from '../application/admin-service';
import { AdminAuditWriter } from '../application/admin-audit-writer';

/**
 * IP-8 authorization guards.
 *
 * SuperAdminGuard is the security boundary for every /admin/* route (spec 6.6 point 2,
 * 19.4 rule 1). It is applied per controller, next to the throttle guard, and it does four
 * things in this order, cheapest and least privileged first:
 *
 * 1. Requires a verified token (the global JwtAuthGuard has already run; no token is a 401).
 * 2. Requires the token's role claim to be SUPER_ADMIN. This is a filter, never the authority:
 *    a forged claim gets no further than the next step.
 * 3. Re-reads the caller's own row from the database on every request - users.is_super_admin,
 *    users.status and the session row - so a revoked Super Admin, a disabled account, a
 *    logged-out or revoked session, or a deleted user stops working immediately, inside the
 *    access token's 15-minute lifetime. The admin database is NOT touched for this check.
 * 4. Writes exactly one REJECTED audit row for a refused call (ADM-03) before answering, and
 *    fails closed (403) if the identity state cannot be verified at all.
 *
 * StepUpGuard enforces D3 on the routes the approved plan puts behind step-up (S3 and S4). It
 * re-reads the step-up row rather than trusting anything on the request, and the service checks
 * the same row again inside its transaction, so neither an expired window nor a concurrent
 * request can slip between the guard and the write.
 */

export const ADMIN_ACTION_KEY = 'admin:action';

/** Names the audited operation on a handler, so a refusal is audited under its own action. */
export const AdminActionName = (action: AdminAction) => SetMetadata(ADMIN_ACTION_KEY, action);

export const ADMIN_UNRECOGNIZED_ROUTE = 'ADMIN_UNRECOGNIZED_ROUTE';

export interface AdminRequest extends RequestSecurity {
  params?: Record<string, unknown>;
  adminActor?: AdminActor;
}

/** The actor SuperAdminGuard attached. Unreachable on a guarded route; fails closed anyway. */
export function adminActorOf(req: AdminRequest): AdminActor {
  if (!req.adminActor) {
    throw new UnauthorizedException(toSafeError('UNAUTHENTICATED', 'Authentication required.'));
  }
  return req.adminActor;
}

const actionOf = (reflector: Reflector, context: ExecutionContext): string =>
  reflector.get<string>(ADMIN_ACTION_KEY, context.getHandler()) ?? ADMIN_UNRECOGNIZED_ROUTE;

const tenantIdOf = (req: AdminRequest): string | null => {
  const value = req.params?.['tenantId'];
  return typeof value === 'string' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value)
    ? value
    : null;
};

@Injectable()
export class SuperAdminGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    @Inject(ADMIN_IDENTITY) private readonly identities: AdminIdentityReader,
    private readonly audit: AdminAuditWriter,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest<AdminRequest>();
    const action = actionOf(this.reflector, context);
    const requestId = randomUUID();

    const deny = async (reason: string, kind: 'unauthenticated' | 'forbidden'): Promise<never> => {
      await this.audit.recordOutsideTransaction({
        actorUserId: req.auth?.userId ?? null,
        actorRole: req.auth?.role ?? null,
        action,
        tenantId: tenantIdOf(req),
        outcome: 'REJECTED',
        requestId,
        detail: { reason },
      });
      if (kind === 'unauthenticated') {
        throw new UnauthorizedException(
          toSafeError('UNAUTHENTICATED', 'Authentication required.', requestId),
        );
      }
      throw new ForbiddenException(
        toSafeError('FORBIDDEN', 'This request is not authorized.', requestId),
      );
    };

    if (!req.auth) return deny('unauthenticated', 'unauthenticated');
    if (req.auth.role !== 'SUPER_ADMIN') return deny('role_not_super_admin', 'forbidden');

    let identity;
    try {
      identity = await this.identities.loadSuperAdmin(req.auth.userId, req.auth.sessionId);
    } catch {
      // Unverifiable authorization state fails closed; the reason is audited, not returned.
      return deny('identity_unverifiable', 'forbidden');
    }
    if (!identity) return deny('identity_missing', 'forbidden');
    if (!identity.isSuperAdmin) return deny('flag_cleared', 'forbidden');
    if (!identity.active) return deny('account_not_active', 'forbidden');
    if (!identity.sessionActive) return deny('session_not_active', 'forbidden');

    req.adminActor = {
      userId: identity.userId,
      sessionId: req.auth.sessionId,
      email: identity.email,
    };
    return true;
  }
}

@Injectable()
export class StepUpGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    @Inject(ADMIN_DATABASE) private readonly db: AdminDatabase,
    @Inject(ADMIN_REPOSITORY) private readonly repo: AdminRepository,
    private readonly audit: AdminAuditWriter,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest<AdminRequest>();
    const action = actionOf(this.reflector, context);
    const requestId = randomUUID();
    const actor = req.adminActor;
    if (!actor) {
      // Unreachable while SuperAdminGuard runs first; fails closed rather than open.
      throw new ForbiddenException(toSafeError('FORBIDDEN', 'This request is not authorized.'));
    }

    let valid: boolean;
    try {
      const row = await this.db.transaction(async (tx) =>
        this.repo.findValidStepUp(tx, actor.userId, actor.sessionId, new Date()),
      );
      valid = row !== null;
    } catch (err) {
      await this.audit.recordOutsideTransaction({
        actorUserId: actor.userId,
        actorRole: 'SUPER_ADMIN',
        action,
        tenantId: tenantIdOf(req),
        outcome: 'FAILED',
        requestId,
        detail: { reason: 'step_up_unverifiable' },
      });
      throw new ServiceUnavailableException(
        toSafeError(
          err instanceof AdminError ? err.code : 'UNAVAILABLE',
          'The request could not be completed. Try again.',
          requestId,
        ),
      );
    }

    if (!valid) {
      await this.audit.recordOutsideTransaction({
        actorUserId: actor.userId,
        actorRole: 'SUPER_ADMIN',
        action,
        tenantId: tenantIdOf(req),
        outcome: 'REJECTED',
        requestId,
        detail: { reason: 'step_up_required' },
      });
      throw new ForbiddenException(
        toSafeError('STEP_UP_REQUIRED', 'Re-enter your password to continue.', requestId),
      );
    }
    return true;
  }
}
