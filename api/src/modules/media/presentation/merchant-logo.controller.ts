import {
  Body,
  Controller,
  Delete,
  Headers,
  HttpCode,
  Post,
  Req,
  UnauthorizedException,
  UploadedFile,
  UseFilters,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import {
  ApiBearerAuth,
  ApiBody,
  ApiConsumes,
  ApiCreatedResponse,
  ApiHeader,
  ApiNoContentResponse,
  ApiProperty,
  ApiResponse,
} from '@nestjs/swagger';
import { toSafeError } from '../../../common/errors/safe-error';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { RequestSecurity } from '../../../common/auth/request-security';
import { Roles } from '../../../common/auth/roles.decorator';
import { MediaService, MerchantScope } from '../application/media-service';
import { MAX_UPLOAD_BYTES } from '../domain/media-rules';
import { MediaError } from '../domain/media-errors';
import { MediaErrorFilter } from './media-error.filter';
import { PayloadTooLargeFilter } from './payload-too-large.filter';

interface UploadedMultipartFile {
  readonly buffer: Buffer;
  readonly originalname: string;
  readonly size: number;
}

export class StoreLogoResponseDto {
  @ApiProperty({ format: 'uuid' }) id!: string;
  @ApiProperty({ enum: ['STORE_LOGO'] }) kind!: 'STORE_LOGO';
  @ApiProperty({ enum: ['ACTIVE'] }) status!: 'ACTIVE';
  @ApiProperty({ example: 'image/webp' }) contentType!: string;
  @ApiProperty({ nullable: true, type: Number }) byteSize!: number | null;
  @ApiProperty({ nullable: true, type: Number }) widthPx!: number | null;
  @ApiProperty({ nullable: true, type: Number }) heightPx!: number | null;
  @ApiProperty({ format: 'date-time' }) createdAt!: string;
  @ApiProperty({
    example: '/t/my-store/branding/logo',
    description: 'The public logo endpoint of this store (unchanged by IP-7).',
  })
  logoUrl!: string;
}

/**
 * IP-7 B4: merchant store logo upload and removal. Same guard chain as every merchant
 * route (JWT, MERCHANT role, URL tenant, membership re-check); the tenant never comes from
 * the body, and multipart fields mentioning tenant, drive or storage are rejected. The
 * file is the single `file` part, 5 MB cap, jpeg/png/webp only (sniffed from the bytes),
 * 4000 px cap, SVG rejected: the same media pipeline limits as product images.
 */
@Controller('t/:tenantCode/merchant/branding/logo')
@Roles('MERCHANT')
@ApiBearerAuth()
@UseFilters(MediaErrorFilter, PayloadTooLargeFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class MerchantLogoController {
  constructor(private readonly media: MediaService) {}

  private scope(req: RequestSecurity): MerchantScope {
    if (!req.auth || !req.tenantId) {
      // unreachable: the global guards ran first; keeps the types narrow without trusting input
      throw new UnauthorizedException(toSafeError('UNAUTHENTICATED', 'Authentication required.'));
    }
    return { tenantId: req.tenantId, userId: req.auth.userId };
  }

  private key(header: string | undefined): string | undefined {
    return typeof header === 'string' && header.length > 0 ? header : undefined;
  }

  private assertNoSmuggledFields(body: Record<string, unknown> | undefined): void {
    if (!body || typeof body !== 'object') return;
    for (const k of Object.keys(body)) {
      const key = k.toLowerCase();
      if (key.includes('tenant') || key.includes('drive') || key.includes('storage'))
        throw new MediaError('VALIDATION');
    }
  }

  @Post()
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['file'],
      properties: {
        file: {
          type: 'string',
          format: 'binary',
          description:
            'One image, at most 5 MB and 4000x4000 px: JPEG, PNG or WebP (SVG is rejected).',
        },
      },
    },
  })
  @ApiHeader({
    name: 'Idempotency-Key',
    required: false,
    description: 'Optional, 1 to 128 characters. A replay returns the first result.',
  })
  @ApiCreatedResponse({
    type: StoreLogoResponseDto,
    description:
      'The logo is stored and is now the current store logo (a previous logo is replaced).',
  })
  @ApiResponse({ status: 400, description: 'INVALID_IMAGE, DIMENSIONS_TOO_LARGE or VALIDATION.' })
  @ApiResponse({ status: 401, description: 'UNAUTHENTICATED.' })
  @ApiResponse({ status: 403, description: 'FORBIDDEN: not a MERCHANT token.' })
  @ApiResponse({ status: 404, description: 'NOT_FOUND: unknown store or no active membership.' })
  @ApiResponse({
    status: 409,
    description: 'BRANDING_REQUIRED (no store branding yet) or IDEMPOTENCY_CONFLICT.',
  })
  @ApiResponse({ status: 413, description: 'PAYLOAD_TOO_LARGE: over 5 MB.' })
  @ApiResponse({ status: 415, description: 'UNSUPPORTED_MEDIA_TYPE: not JPEG, PNG or WebP.' })
  @ApiResponse({ status: 500, description: 'STORAGE_FAILURE.' })
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: MAX_UPLOAD_BYTES, files: 1 } }))
  async upload(
    @Req() req: RequestSecurity,
    @UploadedFile() file: UploadedMultipartFile,
    @Body() fields: Record<string, unknown>,
    @Headers('idempotency-key') key?: string,
  ): Promise<StoreLogoResponseDto> {
    this.assertNoSmuggledFields(fields);
    if (!file || file.buffer === undefined) throw new MediaError('VALIDATION');
    const result = await this.media.uploadLogo(
      this.scope(req),
      { bytes: new Uint8Array(file.buffer) },
      this.key(key),
    );
    const v = result.body;
    return {
      id: v.id,
      kind: 'STORE_LOGO',
      status: 'ACTIVE',
      contentType: v.contentType,
      byteSize: v.byteSize,
      widthPx: v.widthPx,
      heightPx: v.heightPx,
      createdAt: v.createdAt,
      logoUrl: `/t/${req.tenantCode ?? ''}/branding/logo`,
    };
  }

  @Delete()
  @HttpCode(204)
  @ApiHeader({ name: 'Idempotency-Key', required: false })
  @ApiNoContentResponse({
    description: 'The store logo is removed. Also returned when there was no logo (idempotent).',
  })
  @ApiResponse({ status: 401, description: 'UNAUTHENTICATED.' })
  @ApiResponse({ status: 403, description: 'FORBIDDEN: not a MERCHANT token.' })
  @ApiResponse({ status: 404, description: 'NOT_FOUND: unknown store or no active membership.' })
  @ApiResponse({ status: 409, description: 'IDEMPOTENCY_CONFLICT.' })
  async remove(
    @Req() req: RequestSecurity,
    @Headers('idempotency-key') key?: string,
  ): Promise<void> {
    await this.media.removeLogo(this.scope(req), this.key(key));
  }
}
