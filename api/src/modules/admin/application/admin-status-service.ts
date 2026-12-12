import { MailStatus, MailStatusProvider } from '../../../common/ports/mail-status';
import { DatabaseReadinessProbe } from '../domain/admin-ports';

/**
 * S6: system status (spec 19.3). Reads the same ports the health endpoints already use, so the
 * operator sees the answer /health/ready gives and there is no second health path:
 *
 * - the database probe is the ordinary runtime connection plus the RLS canary, with the
 *   bounded timeouts the readiness check already applies;
 * - the mail status is the outbox worker's circuit state, which never calls Gmail (10.7), so a
 *   status read cannot turn into an API call against Google.
 *
 * Only categories leave this service: 'up'/'down', the canary result and the mail status with
 * its reason code. No connection string, credential, host, driver message or exception detail
 * is included. S6 is not audited (spec 19.3 marks it as not audited), so it writes nothing.
 */
export interface SystemStatusView {
  readonly database: 'up' | 'down';
  readonly rlsCanary: 'ok' | 'failed' | 'unknown';
  readonly mail: MailStatus;
}

export class AdminStatusService {
  constructor(
    private readonly probe: DatabaseReadinessProbe,
    private readonly mail: MailStatusProvider,
  ) {}

  async status(): Promise<SystemStatusView> {
    let database: 'up' | 'down' = 'down';
    let rlsCanary: 'ok' | 'failed' | 'unknown' = 'unknown';
    try {
      const readiness = await this.probe.readiness();
      database = readiness.databaseOk ? 'up' : 'down';
      rlsCanary = !readiness.databaseOk ? 'unknown' : readiness.rlsCanaryOk ? 'ok' : 'failed';
    } catch {
      // The probe already swallows its own errors; this is belt and braces so a status read can
      // never throw a driver message to the caller.
      database = 'down';
      rlsCanary = 'unknown';
    }
    return { database, rlsCanary, mail: this.mail.current() };
  }
}
