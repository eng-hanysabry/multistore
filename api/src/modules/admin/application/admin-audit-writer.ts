import { LogPort } from '../../../common/ports/log-port';
import { AdminDatabase, AdminRepository, AdminTx, AuditEntry } from '../domain/admin-ports';
import { AuditOutcome, sanitizeAuditDetail } from '../domain/admin-rules';

/**
 * The one audit writer for admin operations (spec 19.4 rule 9, ADM-03).
 *
 * Guarantees, and why they are shaped this way:
 *
 * - An ALLOWED or REJECTED row is written inside the operation's own transaction, so a
 *   privileged change cannot commit without its audit row, and a rejection cannot be recorded
 *   for a change that then rolled back. A failed audit insert therefore fails the operation.
 * - A FAILED row cannot live in that transaction: the failure rolls the transaction back,
 *   including the row. `recordFailure` writes it in a separate transaction afterwards. If even
 *   that fails, the failure is logged through the redacting logger and the caller still gets a
 *   safe error; no privileged change was committed, so nothing is unaudited.
 * - Only allowlisted detail keys with primitive values are stored (sanitizeAuditDetail), so a
 *   request payload, a password, a token or a header can never reach the audit table.
 */
export interface AuditInput {
  readonly actorUserId: string | null;
  readonly actorRole: string | null;
  readonly action: string;
  readonly tenantId?: string | null;
  readonly targetType?: string | null;
  readonly targetId?: string | null;
  readonly outcome: AuditOutcome;
  readonly requestId: string | null;
  readonly detail?: Record<string, unknown> | undefined;
}

export function toAuditEntry(input: AuditInput): AuditEntry {
  return {
    actorUserId: input.actorUserId,
    actorRole: input.actorRole,
    action: input.action,
    tenantId: input.tenantId ?? null,
    targetType: input.targetType ?? null,
    targetId: input.targetId ?? null,
    outcome: input.outcome,
    requestId: input.requestId,
    detail: sanitizeAuditDetail(input.detail),
  };
}

export class AdminAuditWriter {
  constructor(
    private readonly db: AdminDatabase,
    private readonly repo: AdminRepository,
    private readonly log: LogPort,
  ) {}

  /** Inside the operation's transaction: failure here fails the operation. */
  async write(tx: AdminTx, input: AuditInput): Promise<void> {
    await this.repo.insertAudit(tx, toAuditEntry(input));
  }

  /**
   * After a rollback, or for a call the guard refused before any operation started. Never
   * throws: the caller is already being rejected, and a broken audit sink must not turn a
   * refusal into a different answer.
   */
  async recordOutsideTransaction(input: AuditInput): Promise<void> {
    try {
      await this.db.transaction(async (tx) => this.write(tx, input));
    } catch {
      // Redacted logger only: the message names the action and the outcome, never a value.
      this.log.warn('admin audit write failed', {
        action: input.action,
        outcome: input.outcome,
      });
    }
  }
}
