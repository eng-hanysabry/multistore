import { ArgumentsHost, Catch, ExceptionFilter } from '@nestjs/common';
import { toSafeError } from '../../../common/errors/safe-error';
import { AdminError, AdminErrorCode } from '../domain/admin-rules';

interface HttpResponseLike {
  status(code: number): { json(body: unknown): unknown };
}

/**
 * Admin domain errors to HTTP with safe bodies (5.4, 6.8). Every message is fixed text: no
 * database message, no reason code from the domain, no stack trace, and no distinction between
 * "this tenant does not exist" and "this tenant is not yours" - the admin surface has no
 * per-tenant ownership to leak, and the reason stays in the audit row and the log.
 *
 * The body carries the requestId, which is the same value written to the audit row for that
 * call, so an operator can correlate a refusal with its audit entry.
 */
const MAP: Record<AdminErrorCode, { status: number; message: string }> = {
  UNAUTHENTICATED: { status: 401, message: 'Authentication required.' },
  FORBIDDEN: { status: 403, message: 'This request is not authorized.' },
  STEP_UP_REQUIRED: { status: 403, message: 'Re-enter your password to continue.' },
  NOT_FOUND: { status: 404, message: 'Not found.' },
  VALIDATION: { status: 400, message: 'The request is invalid.' },
  CONFLICT: { status: 409, message: 'The record already exists.' },
  INVALID_STATE: { status: 409, message: 'The record is not in a state that allows this.' },
  UNAVAILABLE: { status: 503, message: 'The request could not be completed. Try again.' },
};

@Catch(AdminError)
export class AdminErrorFilter implements ExceptionFilter {
  catch(exception: AdminError, host: ArgumentsHost): void {
    const res = host.switchToHttp().getResponse<HttpResponseLike>();
    const mapped = MAP[exception.code] ?? { status: 400, message: 'The request failed.' };
    res
      .status(mapped.status)
      .json(toSafeError(exception.code, mapped.message, exception.requestId));
  }
}
