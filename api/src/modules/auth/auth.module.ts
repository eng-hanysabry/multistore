import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { ThrottlerModule } from '@nestjs/throttler';
import { AppConfig } from '../../common/config/app-config';
import { APP_CONFIG } from '../../common/config/config.token';
import { ACCESS_TOKEN_VERIFIER } from '../../common/auth/verified-token';
import { JwtAuthGuard } from '../../common/auth/jwt-auth.guard';
import { RolesGuard } from '../../common/auth/roles.guard';
import { TenancyModule } from '../../infrastructure/prisma/tenancy.module';
import { MEMBERSHIP_CHECKER } from '../../common/tenancy/membership-checker';
import { TenantResolverGuard } from '../../common/tenancy/tenant-resolver.guard';
import { MerchantMembershipGuard } from '../../common/tenancy/merchant-membership.guard';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { PrismaTenantTransactionRunner } from '../../infrastructure/prisma/tenant-transaction-runner';
import { PrismaMembershipChecker } from '../../infrastructure/prisma/prisma-membership-checker';
import { MailModule } from '../mail/mail.module';
import { OutboxService } from '../mail/application/outbox-service';
import { AuthService } from './application/auth-service';
import { Argon2SecretHasher } from './infrastructure/argon2-secret-hasher';
import { JwtAccessTokenSigner } from './infrastructure/jwt-access-token-signer';
import { PrismaAuthStore } from './infrastructure/prisma-auth-store';
import { MerchantTenantsService } from './application/merchant-tenants-service';
import { PrismaMerchantTenantsRepository } from './infrastructure/prisma-merchant-tenants-repository';
import { AuthController } from './presentation/auth.controller';
import { ProfileController } from './presentation/profile.controller';
import { ProfileService } from './application/profile-service';
import { PrismaProfileStore } from './infrastructure/prisma-profile-store';
import { AuthThrottlerGuard, authThrottlerOptions } from './presentation/auth-throttler.guard';
import { MerchantTenantsController } from './presentation/merchant-tenants.controller';

/**
 * Identity and access (IP-4). Wires the auth module and registers the global guard
 * chain in spec 6.3 order: verify the token, check the role claim, resolve the URL
 * tenant server-side, re-check merchant membership. No passport (approved dependency list).
 *
 * G-12 adds the @nestjs/throttler providers for the auth endpoints only. The guard is
 * applied with @UseGuards on AuthController — there is no global APP_GUARD — so no other
 * route is affected, exactly as the public catalog limiter is wired. Storage is the
 * library's in-memory storage: counters are per application instance, never distributed.
 * Route coverage is audited by AUTH_RATE_LIMIT_POLICY plus AUTH_RATE_LIMIT_EXEMPT_ROUTES
 * (MerchantTenantsController.list is the one documented exemption), and a test fails when a
 * route in this module has neither.
 */
@Module({
  imports: [
    TenancyModule,
    MailModule,
    ThrottlerModule.forRootAsync({
      inject: [APP_CONFIG],
      useFactory: (cfg: AppConfig) => authThrottlerOptions(cfg),
    }),
  ],
  controllers: [AuthController, MerchantTenantsController, ProfileController],
  providers: [
    AuthThrottlerGuard,
    {
      provide: JwtAccessTokenSigner,
      useFactory: (cfg: AppConfig) => new JwtAccessTokenSigner(cfg.jwtSecret),
      inject: [APP_CONFIG],
    },
    { provide: ACCESS_TOKEN_VERIFIER, useExisting: JwtAccessTokenSigner },
    { provide: MEMBERSHIP_CHECKER, useClass: PrismaMembershipChecker },
    {
      provide: AuthService,
      useFactory: (db: PrismaService, signer: JwtAccessTokenSigner, outbox: OutboxService) =>
        new AuthService(
          new PrismaTenantTransactionRunner(db),
          new PrismaAuthStore(),
          new Argon2SecretHasher(),
          signer,
          outbox,
        ),
      inject: [PrismaService, JwtAccessTokenSigner, OutboxService],
    },
    {
      provide: ProfileService,
      inject: [PrismaService],
      useFactory: (db: PrismaService): ProfileService =>
        new ProfileService(new PrismaTenantTransactionRunner(db), new PrismaProfileStore()),
    },
    {
      provide: MerchantTenantsService,
      useFactory: (db: PrismaService) =>
        new MerchantTenantsService(
          new PrismaTenantTransactionRunner(db),
          new PrismaMerchantTenantsRepository(),
        ),
      inject: [PrismaService],
    },
    { provide: APP_GUARD, useClass: JwtAuthGuard },
    { provide: APP_GUARD, useClass: RolesGuard },
    { provide: APP_GUARD, useClass: TenantResolverGuard },
    { provide: APP_GUARD, useClass: MerchantMembershipGuard },
  ],
  exports: [AuthService],
})
// eslint-disable-next-line @typescript-eslint/no-extraneous-class -- Nest module marker
export class AuthModule {}
