import { Module } from '@nestjs/common';
import { AppConfig } from '../../common/config/app-config';
import { APP_CONFIG } from '../../common/config/config.token';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { PrismaTenantTransactionRunner } from '../../infrastructure/prisma/tenant-transaction-runner';
import { BrandingService } from './application/branding-service';
import { PrismaBrandingRepository } from './infrastructure/prisma-branding-repository';
import { MediaService } from '../media/application/media-service';
import { MediaModule } from '../media/media.module';
import { StorageProvider } from '../media/domain/storage-provider';
import { sharedLocalStorageDouble } from '../media/infrastructure/local-storage-double';
import {
  createDriveFilesClient,
  DriveStorageProvider,
} from '../media/infrastructure/drive-storage-provider';
import { PublicBrandingController } from './presentation/public-branding.controller';
import { MerchantBrandingController } from './presentation/merchant-branding.controller';

/**
 * Branding module (IP-6 Backend Mini-Batch Step 2): public store profile (D4), public
 * logo serving (D2) and merchant branding/contact writes (D1, D3). The global guard
 * chain (JWT, roles, tenant resolution, membership) is registered by the auth module
 * and not duplicated here (6.3, 6.7). StorageProvider selection mirrors the media
 * module's explicit configuration (Step 8, B6): local double by default, Drive only
 * when fully configured; logo bytes are served through the backend only (8.3).
 *
 * DI-2: the module imports MediaModule and passes its MediaService in as the merchant logo
 * lifecycle, so a branding PATCH changes the logo through the same coordinated path as
 * upload and removal instead of writing the pointer itself. Media never imports branding,
 * so the dependency is one-way.
 */
const storageProviderOf = (cfg: AppConfig): StorageProvider => {
  if (cfg.storageProvider === 'drive') {
    const drive = cfg.drive as NonNullable<AppConfig['drive']>;
    return new DriveStorageProvider(createDriveFilesClient(drive), drive.folderId);
  }
  return sharedLocalStorageDouble();
};

@Module({
  imports: [MediaModule],
  controllers: [PublicBrandingController, MerchantBrandingController],
  providers: [
    {
      provide: BrandingService,
      useFactory: (db: PrismaService, cfg: AppConfig, logos: MediaService) =>
        new BrandingService(
          new PrismaTenantTransactionRunner(db),
          new PrismaBrandingRepository(),
          storageProviderOf(cfg),
          logos,
        ),
      inject: [PrismaService, APP_CONFIG, MediaService],
    },
  ],
})
// eslint-disable-next-line @typescript-eslint/no-extraneous-class -- Nest module marker
export class BrandingModule {}
