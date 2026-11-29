import { ArgumentsHost, Catch, ExceptionFilter } from '@nestjs/common';
import { toSafeError } from '../../../common/errors/safe-error';
import { BrandingError, BrandingErrorCode } from '../domain/branding-errors';

interface HttpResponseLike {
  status(code: number): { json(body: unknown): unknown };
}

/** Domain errors to HTTP with safe bodies (5.4, 6.8); NOT_FOUND never reveals tenancy (8.3). */
const MAP: Record<BrandingErrorCode, { status: number; message: string }> = {
  NOT_FOUND: { status: 404, message: 'Not found.' },
  VALIDATION: { status: 400, message: 'The request is invalid.' },
  INVALID_STATE: { status: 409, message: 'The record is not in a state that allows this.' },
};

@Catch(BrandingError)
export class BrandingErrorFilter implements ExceptionFilter {
  catch(exception: BrandingError, host: ArgumentsHost): void {
    const res = host.switchToHttp().getResponse<HttpResponseLike>();
    const mapped = MAP[exception.code] ?? { status: 400, message: 'The request failed.' };
    res.status(mapped.status).json(toSafeError(exception.code, mapped.message));
  }
}
