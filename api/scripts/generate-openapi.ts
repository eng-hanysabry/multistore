import 'reflect-metadata';
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { Module } from '@nestjs/common';
import { ThrottlerModule } from '@nestjs/throttler';
import { APP_CONFIG } from '../src/common/config/config.token';
import { HealthService } from '../src/modules/health/application/health.service';
import { HealthController } from '../src/modules/health/presentation/health.controller';
import { AuthService } from '../src/modules/auth/application/auth-service';
import { AuthController } from '../src/modules/auth/presentation/auth.controller';
import { CatalogService } from '../src/modules/catalog/application/catalog-service';
import { CatalogController } from '../src/modules/catalog/presentation/catalog.controller';
import { PublicCatalogService } from '../src/modules/catalog/application/public-catalog-service';
import { PublicCatalogController } from '../src/modules/catalog/presentation/public-catalog.controller';
import { MediaService } from '../src/modules/media/application/media-service';
import { MediaController } from '../src/modules/media/presentation/media.controller';
import { MediaImageController } from '../src/modules/media/presentation/media-image.controller';
import { BrandingService } from '../src/modules/branding/application/branding-service';
import { PublicBrandingController } from '../src/modules/branding/presentation/public-branding.controller';
import { MerchantBrandingController } from '../src/modules/branding/presentation/merchant-branding.controller';
import { MerchantTenantsService } from '../src/modules/auth/application/merchant-tenants-service';
import { MerchantTenantsController } from '../src/modules/auth/presentation/merchant-tenants.controller';
import { ProfileService } from '../src/modules/auth/application/profile-service';
import { ProfileController } from '../src/modules/auth/presentation/profile.controller';
import { MerchantLogoController } from '../src/modules/media/presentation/merchant-logo.controller';
import { FavoritesService } from '../src/modules/favorites/application/favorites-service';
import { FavoritesController } from '../src/modules/favorites/presentation/favorites.controller';
import { AdminService } from '../src/modules/admin/application/admin-service';
import { AdminStatusService } from '../src/modules/admin/application/admin-status-service';
import { AdminStepUpService } from '../src/modules/admin/application/step-up-service';
import { AdminAuditWriter } from '../src/modules/admin/application/admin-audit-writer';
import {
  ADMIN_DATABASE,
  ADMIN_IDENTITY,
  ADMIN_REPOSITORY,
} from '../src/modules/admin/domain/admin-ports';
import { AdminTenantController } from '../src/modules/admin/presentation/admin-tenant.controller';
import { AdminMembershipController } from '../src/modules/admin/presentation/admin-membership.controller';
import { AdminAuditController } from '../src/modules/admin/presentation/admin-audit.controller';
import { AdminStatusController } from '../src/modules/admin/presentation/admin-status.controller';
import { AdminStepUpController } from '../src/modules/admin/presentation/admin-step-up.controller';

/**
 * The contract is built from controllers only, with stub providers, so it needs no database, no
 * environment and no network. Every new controller is added to this list.
 */
@Module({
  imports: [
    // PublicCatalogController's G-12 throttler guard is instantiated here too; the
    // values are inert because the contract app never serves a request.
    ThrottlerModule.forRoot({ throttlers: [{ ttl: 60_000, limit: 60 }] }),
  ],
  controllers: [
    HealthController,
    AuthController,
    MerchantTenantsController,
    ProfileController,
    CatalogController,
    PublicCatalogController,
    MediaController,
    MediaImageController,
    MerchantLogoController,
    PublicBrandingController,
    MerchantBrandingController,
    FavoritesController,
    AdminTenantController,
    AdminMembershipController,
    AdminAuditController,
    AdminStatusController,
    AdminStepUpController,
  ],
  providers: [
    { provide: HealthService, useValue: {} },
    { provide: AuthService, useValue: {} },
    { provide: MerchantTenantsService, useValue: {} },
    { provide: ProfileService, useValue: {} },
    { provide: CatalogService, useValue: {} },
    { provide: PublicCatalogService, useValue: {} },
    { provide: MediaService, useValue: {} },
    { provide: BrandingService, useValue: {} },
    { provide: FavoritesService, useValue: {} },
    { provide: AdminService, useValue: {} },
    { provide: AdminStatusService, useValue: {} },
    { provide: AdminStepUpService, useValue: {} },
    // The admin guards are instantiated by @UseGuards at bootstrap; their dependencies are inert
    // here because the contract app never serves a request.
    { provide: AdminAuditWriter, useValue: {} },
    { provide: ADMIN_DATABASE, useValue: {} },
    { provide: ADMIN_REPOSITORY, useValue: {} },
    { provide: ADMIN_IDENTITY, useValue: {} },
    {
      provide: APP_CONFIG,
      useValue: {
        publicRateLimit: { trustedProxy: 'none' },
        authRateLimit: {
          windowMs: 60_000,
          identityBlockMs: 300_000,
          ipBlockMs: 60_000,
          trustedProxy: 'none',
        },
      },
    },
  ],
})
// eslint-disable-next-line @typescript-eslint/no-extraneous-class -- Nest module marker
class ContractModule {}

/** Generates contracts/openapi.json from code. `--check` fails when the committed file is out of date. */
async function main(): Promise<void> {
  const app = await NestFactory.create(ContractModule, { logger: false });
  const doc = SwaggerModule.createDocument(
    app,
    new DocumentBuilder().setTitle('MultiStore API').setVersion('0.0.1').addBearerAuth().build(),
  );
  await app.close();
  const text = `${JSON.stringify(doc, null, 2)}\n`;
  const target = join(__dirname, '..', '..', 'contracts', 'openapi.json');
  if (process.argv.includes('--check')) {
    const current = existsSync(target) ? readFileSync(target, 'utf8') : '';
    if (current !== text) {
      console.error(
        'contracts/openapi.json is out of date: run `npm run contract:generate` in api/',
      );
      process.exit(1);
    }
    console.log('contract check: contracts/openapi.json is up to date');
    return;
  }
  writeFileSync(target, text);
  console.log('wrote contracts/openapi.json');
}

main().catch((e: unknown) => {
  console.error(e instanceof Error ? e.message : 'contract generation failed');
  process.exit(1);
});
