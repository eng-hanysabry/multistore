import { Controller, Get, Req, UnauthorizedException, UseInterceptors } from '@nestjs/common';
import { ApiBearerAuth, ApiOkResponse, ApiProperty, ApiResponse } from '@nestjs/swagger';
import { toSafeError } from '../../../common/errors/safe-error';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { RequestSecurity } from '../../../common/auth/request-security';
import { Roles } from '../../../common/auth/roles.decorator';
import { MerchantTenantsService } from '../application/merchant-tenants-service';

export class MerchantTenantDto {
  @ApiProperty({ example: 'my-store', description: 'Store code used in /t/{tenantCode}/... URLs.' })
  tenantCode!: string;

  @ApiProperty({ example: 'My Store' })
  name!: string;

  @ApiProperty({ enum: ['ACTIVE'], description: 'Always ACTIVE: other stores are not listed.' })
  status!: 'ACTIVE';
}

/**
 * IP-7 B2: GET /me/merchant/tenants. Not under /t/{tenantCode}: it is the user's own
 * list, so it takes no tenant, no user id and no query. Role MERCHANT only (the global
 * RolesGuard rejects Guest 401, Customer 403 and SUPER_ADMIN 403). The user comes from
 * the verified token. The response depends on the caller, so it is never cached.
 */
@Controller('me/merchant')
@ApiBearerAuth()
@Roles('MERCHANT')
@UseInterceptors(PrivateNoStoreInterceptor)
export class MerchantTenantsController {
  constructor(private readonly tenants: MerchantTenantsService) {}

  @Get('tenants')
  @ApiOkResponse({
    type: MerchantTenantDto,
    isArray: true,
    description:
      "The caller's ACTIVE stores (own ACTIVE memberships on ACTIVE tenants), ordered by name. Empty array when none.",
  })
  @ApiResponse({ status: 401, description: 'UNAUTHENTICATED.' })
  @ApiResponse({ status: 403, description: 'FORBIDDEN: not a MERCHANT token.' })
  list(@Req() req: RequestSecurity): Promise<MerchantTenantDto[]> {
    if (!req.auth) {
      // unreachable: the global guards ran first; keeps the types narrow without trusting input
      throw new UnauthorizedException(toSafeError('UNAUTHENTICATED', 'Authentication required.'));
    }
    return this.tenants.list(req.auth.userId);
  }
}
