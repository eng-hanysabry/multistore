import { Inject, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import {
  InjectThrottlerOptions,
  InjectThrottlerStorage,
  ThrottlerGuard,
  ThrottlerModuleOptions,
  ThrottlerStorage,
} from '@nestjs/throttler';
import { AppConfig } from '../config/app-config';
import { APP_CONFIG } from '../config/config.token';
import { ClientIpRequest, resolveClientIp } from './trusted-client-ip';

/**
 * G-12 / STM-24 (IP-5 Step 9): rate limiting on public browsing endpoints (catalog, and
 * the public branding routes added in IP-6 Step 2). Originally catalog-only; moved to common
 * when the public branding routes adopted it (approved D4). Rate limiting the public catalog browsing and search
 * endpoints only. Applied with @UseGuards on PublicCatalogController alone — there is no
 * global APP_GUARD, so merchant, customer-authenticated, auth, media and health routes
 * are unaffected (authorization 30039255/B2).
 *
 * The trusted client IP rule lives in resolveClientIp (common/http/trusted-client-ip.ts)
 * so the auth throttler added in G-12 shares it exactly. The key embeds the controller and
 * handler names (library generateKey), so each endpoint has an independent counter per client.
 */
@Injectable()
export class PublicCatalogThrottlerGuard extends ThrottlerGuard {
  constructor(
    @InjectThrottlerOptions() options: ThrottlerModuleOptions,
    @InjectThrottlerStorage() storage: ThrottlerStorage,
    reflector: Reflector,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {
    super(options, storage, reflector);
  }

  protected override async getTracker(req: ClientIpRequest): Promise<string> {
    return resolveClientIp(req, this.config.publicRateLimit.trustedProxy, this.ipv6SubnetPrefix);
  }
}
