import { Controller, Get, Query, Req, Res, UseFilters, UseGuards } from '@nestjs/common';
import { ApiTooManyRequestsResponse } from '@nestjs/swagger';
import { RequestSecurity } from '../../../common/auth/request-security';
import { Public } from '../../../common/auth/public.decorator';
import { BrandingService, PublicScope } from '../application/branding-service';
import { PublicCatalogThrottlerGuard } from '../../../common/http/public-throttler.guard';
import { ThrottlerErrorFilter } from '../../../common/http/throttler-error.filter';
import { ImageVariant } from '../domain/branding-rules';
import { BrandingErrorFilter } from './branding-error.filter';
import { LogoQueryDto } from './branding.dtos';

interface HttpResponseLike {
  setHeader(name: string, value: string): void;
  status(code: number): { json(body: unknown): unknown; end(body?: unknown): unknown };
}

const PROFILE_CACHE_CONTROL = 'no-cache';
const LOGO_CACHE_CONTROL = 'public, max-age=60';

/**
 * Public store profile and logo (IP-6 Step 2; D2, D4). @Public(): no token is required
 * and the server assigns GUEST visibility; a supplied Bearer token must verify (an
 * invalid token is a 401, never a silent downgrade). The tenant comes from the URL via
 * TenantResolverGuard; unknown or suspended tenants are a 404 with no detail. Every
 * read is ACTIVE-only by RLS (store_branding_public_read, media_logo_public_read,
 * tenant_resolve), regardless of the caller's token role.
 */
@Controller('t/:tenantCode')
@Public()
@UseFilters(BrandingErrorFilter, ThrottlerErrorFilter)
@UseGuards(PublicCatalogThrottlerGuard)
@ApiTooManyRequestsResponse({
  description:
    'Rate limit exceeded (G-12): the standard Retry-After header carries the seconds to wait before retrying.',
})
export class PublicBrandingController {
  constructor(private readonly branding: BrandingService) {}

  private scope(req: RequestSecurity): PublicScope {
    return {
      tenantId: req.tenantId as string,
      tenantCode: req.tenantCode as string,
      userId: req.auth?.userId,
    };
  }

  @Get('store-profile')
  async getStoreProfile(@Req() req: RequestSecurity, @Res() res: HttpResponseLike): Promise<void> {
    const profile = await this.branding.getStoreProfile(this.scope(req));
    res.setHeader('Cache-Control', PROFILE_CACHE_CONTROL);
    if (profile === null) {
      res.status(404).json({ code: 'NOT_FOUND', message: 'Not found.' });
      return;
    }
    res.status(200).json(profile);
  }

  @Get('branding/logo')
  async serveLogo(
    @Req() req: RequestSecurity,
    @Res() res: HttpResponseLike,
    @Query() query: LogoQueryDto,
  ): Promise<void> {
    const variant: ImageVariant = (query.size as ImageVariant | undefined) ?? 'display';
    const logo = await this.branding.serveLogo(this.scope(req), variant);
    res.setHeader('Content-Type', logo.contentType);
    res.setHeader('Cache-Control', LOGO_CACHE_CONTROL);
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.status(200).end(Buffer.from(logo.bytes));
  }
}
