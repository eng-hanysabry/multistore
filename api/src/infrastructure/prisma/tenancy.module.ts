import { Global, Module } from '@nestjs/common';
import { TENANT_CACHE, TENANT_RESOLVER } from '../../common/tenancy/tenant-resolver';
import { PrismaModule } from './prisma.module';
import { PrismaTenantResolver } from './prisma-tenant-resolver';

/**
 * One tenant-resolution cache per process, shared by everything that needs it.
 *
 * The resolver keeps the cache in memory, so it must be a single provider: if the admin path
 * invalidated a second instance, the guard would keep serving the stale entry (ADM-06). This
 * module is global for that reason, and TENANT_CACHE resolves to the same object as
 * TENANT_RESOLVER through `useExisting`.
 *
 * It lives under infrastructure because it binds the Prisma implementation to the port; the
 * port itself stays in common/tenancy and nothing in common depends on this.
 */
@Global()
@Module({
  imports: [PrismaModule],
  providers: [
    { provide: TENANT_RESOLVER, useClass: PrismaTenantResolver },
    { provide: TENANT_CACHE, useExisting: TENANT_RESOLVER },
  ],
  exports: [TENANT_RESOLVER, TENANT_CACHE],
})
// eslint-disable-next-line @typescript-eslint/no-extraneous-class -- Nest module marker
export class TenancyModule {}
