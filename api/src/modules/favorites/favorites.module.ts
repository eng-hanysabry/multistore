import { Module } from '@nestjs/common';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { PrismaTenantTransactionRunner } from '../../infrastructure/prisma/tenant-transaction-runner';
import { FavoritesService } from './application/favorites-service';
import { PrismaFavoritesRepository } from './infrastructure/prisma-favorites-repository';
import { FavoritesController } from './presentation/favorites.controller';

/**
 * Favorites module (IP-6 Backend Mini-Batch Step 3; J4/STM-03, approved D5). The
 * global guard chain (JWT, roles, tenant resolution) is registered by the auth module
 * and not duplicated here (6.3, 6.7); RLS owns the per-customer data boundary.
 */
@Module({
  controllers: [FavoritesController],
  providers: [
    {
      provide: FavoritesService,
      useFactory: (db: PrismaService) =>
        new FavoritesService(
          new PrismaTenantTransactionRunner(db),
          new PrismaFavoritesRepository(),
        ),
      inject: [PrismaService],
    },
  ],
})
// eslint-disable-next-line @typescript-eslint/no-extraneous-class -- Nest module marker
export class FavoritesModule {}
