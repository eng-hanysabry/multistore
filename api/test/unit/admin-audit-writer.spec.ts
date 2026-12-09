import { AdminAuditWriter } from '../../src/modules/admin/application/admin-audit-writer';
import type {
  AdminDatabase,
  AdminRepository,
  AdminTx,
} from '../../src/modules/admin/domain/admin-ports';
import type { AuditInput } from '../../src/modules/admin/application/admin-audit-writer';

/**
 * Review MEDIUM-1, part 1 (docs/ip8/IP8_security_review.md): the two halves of the audit writer
 * have opposite failure contracts, and nothing tested either of them.
 *
 * - write() runs inside the operation's transaction, so it MUST propagate: a privileged change
 *   that cannot record its audit row must abort.
 * - recordOutsideTransaction() runs after a rollback, so it MUST NOT propagate: the caller is
 *   already being refused, and a broken audit sink must not change that answer. It logs once,
 *   and the log carries the action and outcome only, never a value.
 */

const input: AuditInput = {
  actorUserId: '00000000-0000-4000-8000-000000000001',
  actorRole: 'SUPER_ADMIN',
  action: 'ADMIN_TENANT_CREATE',
  outcome: 'FAILED',
  requestId: '00000000-0000-4000-8000-000000000002',
  detail: { reason: 'operation_failed' },
};

const tx = {} as AdminTx;

const make = (insertAudit: jest.Mock) => {
  const transaction = jest.fn(async <T>(work: (t: AdminTx) => Promise<T>): Promise<T> => work(tx));
  const warn = jest.fn();
  const writer = new AdminAuditWriter(
    { transaction } as unknown as AdminDatabase,
    { insertAudit } as unknown as AdminRepository,
    { warn } as never,
  );
  return { writer, transaction, warn };
};

describe('AdminAuditWriter failure handling (review MEDIUM-1)', () => {
  it('write propagates a repository failure, so the caller transaction aborts', async () => {
    const { writer } = make(jest.fn().mockRejectedValue(new Error('audit insert failed')));
    await expect(writer.write(tx, input)).rejects.toThrow('audit insert failed');
  });

  it('recordOutsideTransaction resolves and logs once when the audit insert fails', async () => {
    const { writer, warn } = make(jest.fn().mockRejectedValue(new Error('audit insert failed')));
    await expect(writer.recordOutsideTransaction(input)).resolves.toBeUndefined();
    expect(warn).toHaveBeenCalledTimes(1);
    // Redaction: the log line names the action and the outcome, and carries no other field.
    expect(warn).toHaveBeenCalledWith('admin audit write failed', {
      action: 'ADMIN_TENANT_CREATE',
      outcome: 'FAILED',
    });
  });

  it('recordOutsideTransaction writes through a fresh transaction on the success path', async () => {
    const insertAudit = jest.fn().mockResolvedValue(undefined);
    const { writer, transaction, warn } = make(insertAudit);
    await writer.recordOutsideTransaction(input);
    expect(transaction).toHaveBeenCalledTimes(1);
    expect(insertAudit).toHaveBeenCalledTimes(1);
    expect(insertAudit.mock.calls[0]?.[0]).toBe(tx);
    expect(warn).not.toHaveBeenCalled();
  });

  it('recordOutsideTransaction also swallows a failure of the transaction itself', async () => {
    const transaction = jest.fn().mockRejectedValue(new Error('connection lost'));
    const warn = jest.fn();
    const writer = new AdminAuditWriter(
      { transaction } as unknown as AdminDatabase,
      { insertAudit: jest.fn() } as unknown as AdminRepository,
      { warn } as never,
    );
    await expect(writer.recordOutsideTransaction(input)).resolves.toBeUndefined();
    expect(warn).toHaveBeenCalledTimes(1);
  });
});
