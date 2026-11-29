import { ArgumentsHost, Catch, ExceptionFilter } from '@nestjs/common';
import { toSafeError } from '../../../common/errors/safe-error';
import { FavoritesError, FavoritesErrorCode } from '../domain/favorites-errors';

interface HttpResponseLike {
  status(code: number): { json(body: unknown): unknown };
}

/** Domain errors to HTTP with safe bodies (5.4, 6.8); NOT_FOUND never reveals tenancy (8.3). */
const MAP: Record<FavoritesErrorCode, { status: number; message: string }> = {
  NOT_FOUND: { status: 404, message: 'Not found.' },
  VALIDATION: { status: 400, message: 'The request is invalid.' },
};

@Catch(FavoritesError)
export class FavoritesErrorFilter implements ExceptionFilter {
  catch(exception: FavoritesError, host: ArgumentsHost): void {
    const res = host.switchToHttp().getResponse<HttpResponseLike>();
    const mapped = MAP[exception.code] ?? { status: 400, message: 'The request failed.' };
    res.status(mapped.status).json(toSafeError(exception.code, mapped.message));
  }
}
