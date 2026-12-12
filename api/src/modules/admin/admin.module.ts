import { Module } from '@nestjs/common';
import { ThrottlerModule } from '@nestjs/throttler';
import { AppConfig } from '../../common/config/app-config';
import { APP_CONFIG } from '../../common/config/config.token';
import { SafeLogger } from '../../common/logging/safe-logger';
import { TenancyModule } from '../../infrastructure/prisma/tenancy.module';
import { TENANT_CACHE, TenantCacheInvalidator } from '../../common/tenancy/tenant-resolver';
import { MAIL_STATUS, MailStatusProvider } from '../../common/ports/mail-status';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { PrismaTenantTransactionRunner } from '../../infrastructure/prisma/tenant-transaction-runner';
import { Argon2SecretHasher } from '../auth/infrastructure/argon2-secret-hasher';
import { DATABASE_PROBE } from '../health/domain/database-probe';
import { HealthModule } from '../health/health.module';
import { MailModule } from '../mail/mail.module';
import { AdminStatusService } from './application/admin-status-service';
import { AdminAuditWriter } from './application/admin-audit-writer';
import { AdminService } from './application/admin-service';
import { AdminRouteProtectionAssertion } from './presentation/admin-route-protection.assertion';
import { AdminStepUpService } from './application/step-up-service';
import {
  ADMIN_DATABASE,
  ADMIN_IDENTITY,
  ADMIN_REPOSITORY,
  AdminDatabase,
  AdminIdentityReader,
  AdminRepository,
  DatabaseReadinessProbe,
  PasswordVerifier,
} from './domain/admin-ports';
import {
  AdminDatabaseLifecycle,
  AdminPrismaDatabase,
  UnavailableAdminDatabase,
} from './infrastructure/prisma-admin-database';
import { PrismaAdminIdentityReader } from './infrastructure/prisma-admin-identity';
import { PrismaAdminRepository } from './infrastructure/prisma-admin-repository';
import { AdminAuditController } from './presentation/admin-audit.controller';
import { AdminMembershipController } from './presentation/admin-membership.controller';
import { AdminStatusController } from './presentation/admin-status.controller';
import { AdminStepUpController } from './presentation/admin-step-up.controller';
import { AdminTenantController } from './presentation/admin-tenant.controller';
import { AdminThrottlerGuard, adminThrottlerOptions } from './presentation/admin-throttler.guard';
import { StepUpGuard, SuperAdminGuard } from './presentation/super-admin.guard';

/**
 * IP-8 AdminModule: the only place the privileged connection exists (spec 6.6, 19.4 rule 2).
 *
 * The admin database is a provider, not a global: nothing outside this module can inject it,
 * and the module scan in test/unit/credential-isolation.spec.ts fails if any other module or
 * service references ADMIN_DATABASE_URL or the admin client. When ADMIN_DATABASE_URL is absent
 * the provider is UnavailableAdminDatabase, so the API still boots and every admin operation
 * answers a safe 503 instead of quietly using the ordinary application connection.
 *
 * The identity reader deliberately uses the ordinary PrismaService: the Super Admin re-check
 * and the D3 password verification must not need the privileged credential (see
 * prisma-admin-identity.ts).
 */
@Module({
  imports: [
    TenancyModule,
    HealthModule,
    MailModule,
    ThrottlerModule.forRootAsync({
      inject: [APP_CONFIG],
      useFactory: (cfg: AppConfig) => adminThrottlerOptions(cfg),
    }),
  ],
  controllers: [
    AdminTenantController,
    AdminMembershipController,
    AdminAuditController,
    AdminStatusController,
    AdminStepUpController,
  ],
  providers: [
    AdminThrottlerGuard,
    {
      provide: ADMIN_DATABASE,
      inject: [APP_CONFIG],
      useFactory: (cfg: AppConfig): AdminDatabase =>
        cfg.adminDatabaseUrl
          ? new AdminPrismaDatabase(cfg.adminDatabaseUrl)
          : new UnavailableAdminDatabase(),
    },
    { provide: ADMIN_REPOSITORY, useClass: PrismaAdminRepository },
    {
      provide: ADMIN_IDENTITY,
      inject: [PrismaService],
      useFactory: (db: PrismaService): AdminIdentityReader =>
        new PrismaAdminIdentityReader(new PrismaTenantTransactionRunner(db)),
    },
    {
      provide: AdminAuditWriter,
      inject: [ADMIN_DATABASE, ADMIN_REPOSITORY],
      useFactory: (db: AdminDatabase, repo: AdminRepository): AdminAuditWriter =>
        new AdminAuditWriter(db, repo, new SafeLogger()),
    },
    {
      provide: AdminService,
      inject: [ADMIN_DATABASE, ADMIN_REPOSITORY, AdminAuditWriter, TENANT_CACHE],
      useFactory: (
        db: AdminDatabase,
        repo: AdminRepository,
        audit: AdminAuditWriter,
        tenantCache: TenantCacheInvalidator,
      ): AdminService => new AdminService(db, repo, audit, undefined, undefined, tenantCache),
    },
    {
      provide: AdminStepUpService,
      inject: [ADMIN_DATABASE, ADMIN_REPOSITORY, ADMIN_IDENTITY, AdminAuditWriter],
      useFactory: (
        db: AdminDatabase,
        repo: AdminRepository,
        identity: AdminIdentityReader,
        audit: AdminAuditWriter,
      ): AdminStepUpService => {
        const hasher: PasswordVerifier = new Argon2SecretHasher();
        return new AdminStepUpService(db, repo, identity, hasher, audit);
      },
    },
    {
      provide: AdminStatusService,
      inject: [DATABASE_PROBE, MAIL_STATUS],
      useFactory: (probe: DatabaseReadinessProbe, mail: MailStatusProvider): AdminStatusService =>
        new AdminStatusService(probe, mail),
    },
    SuperAdminGuard,
    StepUpGuard,
    // Phase 3: refuses to boot if any registered /admin route is missing from the inventory or
    // from the guard chain. It reads what Nest registered, not what a decorator suggests.
    AdminRouteProtectionAssertion,
    {
      provide: AdminDatabaseLifecycle,
      inject: [ADMIN_DATABASE],
      useFactory: (db: AdminDatabase) => new AdminDatabaseLifecycle(db),
    },
  ],
})
// eslint-disable-next-line @typescript-eslint/no-extraneous-class -- Nest module marker
export class AdminModule {}
