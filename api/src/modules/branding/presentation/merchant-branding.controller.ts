import {
  Body,
  Controller,
  Get,
  Patch,
  Req,
  UnauthorizedException,
  UseFilters,
  UseInterceptors,
} from '@nestjs/common';
import { toSafeError } from '../../../common/errors/safe-error';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { RequestSecurity } from '../../../common/auth/request-security';
import { Roles } from '../../../common/auth/roles.decorator';
import { BrandingService, MerchantScope } from '../application/branding-service';
import { BrandingErrorFilter } from './branding-error.filter';
import { UpdateBrandingDto, UpdateContactDto } from './branding.dtos';

/**
 * Merchant branding and contact writes (IP-6 Step 2; D1, D3). The global guard chain
 * (JWT, MERCHANT role, URL tenant resolution, MerchantMembershipGuard) owns
 * authentication and tenancy; no tenant value can arrive in a body (5.4 whitelist).
 * PATCH replaces the full record, so a replayed request has the same effect (A-18
 * idempotency semantics for full-state updates).
 */
@Controller('t/:tenantCode/merchant')
@Roles('MERCHANT')
@UseFilters(BrandingErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class MerchantBrandingController {
  constructor(private readonly branding: BrandingService) {}

  private scope(req: RequestSecurity): MerchantScope {
    if (!req.auth || !req.tenantId) {
      // unreachable: the global guards ran first; keeps the types narrow without trusting input
      throw new UnauthorizedException(toSafeError('UNAUTHENTICATED', 'Authentication required.'));
    }
    return { tenantId: req.tenantId, userId: req.auth.userId };
  }

  @Get('branding')
  getBranding(@Req() req: RequestSecurity) {
    return this.branding.getMerchantBranding(this.scope(req));
  }

  @Patch('branding')
  updateBranding(@Req() req: RequestSecurity, @Body() dto: UpdateBrandingDto) {
    return this.branding.updateBranding(this.scope(req), dto);
  }

  @Get('store/contact')
  getContact(@Req() req: RequestSecurity) {
    return this.branding.getMerchantContact(this.scope(req));
  }

  @Patch('store/contact')
  updateContact(@Req() req: RequestSecurity, @Body() dto: UpdateContactDto) {
    return this.branding.updateContactDetails(this.scope(req), dto);
  }
}
