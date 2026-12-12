import { ArgumentsHost, BadRequestException, Catch, ExceptionFilter } from '@nestjs/common';
import { toSafeError } from '../../../common/errors/safe-error';
import { ProfileError } from '../domain/profile-rules';

interface HttpResponseLike {
  status(code: number): { json(body: unknown): unknown };
}

/**
 * One 400 shape for every profile input failure: the domain rules' ProfileError and a
 * class-validator BadRequestException both become the project's VALIDATION envelope. The body
 * never repeats the submitted value.
 */
@Catch(ProfileError, BadRequestException)
export class ProfileErrorFilter implements ExceptionFilter {
  catch(_exception: ProfileError | BadRequestException, host: ArgumentsHost): void {
    const res = host.switchToHttp().getResponse<HttpResponseLike>();
    res.status(400).json(toSafeError('VALIDATION', 'The profile request is not valid.'));
  }
}
