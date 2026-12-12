import {
  Body,
  Controller,
  Get,
  Patch,
  Req,
  UnauthorizedException,
  UseFilters,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOkResponse, ApiTags, ApiUnauthorizedResponse } from '@nestjs/swagger';
import { toSafeError } from '../../../common/errors/safe-error';
import { RequestSecurity } from '../../../common/auth/request-security';
import { Roles } from '../../../common/auth/roles.decorator';
import { ThrottlerErrorFilter } from '../../../common/http/throttler-error.filter';
import { ProfileService } from '../application/profile-service';
import { ProfileRow } from '../domain/profile-ports';
import { AuthThrottlerGuard } from './auth-throttler.guard';
import { ProfileErrorFilter } from './profile-error.filter';
import { ProfileViewDto, UpdateProfileDto } from './profile.dtos';

/**
 * C8 (baseline 18.2 C8, 20.1): the Customer's own profile and settings.
 *
 * Identity is taken only from the verified token attached by JwtAuthGuard; no route here accepts
 * a user id, and the user_self / user_self_update RLS policies make another user's row
 * unreachable even if one were supplied. Unauthenticated requests are answered 401 by the global
 * guard before this controller runs. Rate limits come from the shared auth policy table.
 */
@ApiTags('profile')
@ApiBearerAuth()
@ApiUnauthorizedResponse({ description: 'UNAUTHENTICATED: no usable session.' })
@Controller('me')
@UseGuards(AuthThrottlerGuard)
@UseFilters(ProfileErrorFilter, ThrottlerErrorFilter)
export class ProfileController {
  constructor(private readonly profiles: ProfileService) {}

  @Roles('CUSTOMER', 'MERCHANT')
  @Get()
  @ApiOkResponse({ type: ProfileViewDto })
  async get(@Req() req: RequestSecurity): Promise<ProfileViewDto> {
    return toView(await this.profiles.get(actorOf(req)));
  }

  @Roles('CUSTOMER', 'MERCHANT')
  @Patch()
  @ApiOkResponse({ type: ProfileViewDto })
  async update(
    @Req() req: RequestSecurity,
    @Body() dto: UpdateProfileDto,
  ): Promise<ProfileViewDto> {
    return toView(await this.profiles.update(actorOf(req), dto));
  }
}

function actorOf(req: RequestSecurity): { role: 'CUSTOMER' | 'MERCHANT'; userId: string } {
  const auth = req.auth;
  if (!auth) {
    // unreachable: the global JwtAuthGuard ran first; keep the type narrow without it
    throw new UnauthorizedException(toSafeError('UNAUTHENTICATED', 'Authentication required.'));
  }
  return { role: auth.role as 'CUSTOMER' | 'MERCHANT', userId: auth.userId };
}

function toView(row: ProfileRow | null): ProfileViewDto {
  if (!row) {
    // No row means the policy matched nothing for this identity: treat it as unauthenticated.
    throw new UnauthorizedException(toSafeError('UNAUTHENTICATED', 'Authentication required.'));
  }
  return { email: row.email, displayName: row.displayName, locale: row.locale };
}
