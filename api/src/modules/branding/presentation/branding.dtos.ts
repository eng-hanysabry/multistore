import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsOptional, IsString } from 'class-validator';
import { IMAGE_VARIANTS } from '../domain/branding-rules';

/**
 * Merchant branding write DTO (D1). The global ValidationPipe (whitelist +
 * forbidNonWhitelisted, 5.4) rejects every unknown field; each known field is then
 * validated by its own STM-22 policy in the service (display name = inert plain text,
 * colors = #RRGGBB, logo = UUID). No tenant field can arrive in a body: the tenant
 * comes from the resolved URL code only.
 *
 * DI-2: `logoMediaId` has three states and the DTO passes all three through unchanged -
 * absent stays `undefined`, an explicit `null` stays `null`, a string stays a string.
 * `@IsOptional()` skips field validation for the first two, which is why the state decision
 * is made by the service (`resolveLogoUpdate`) and not here.
 */
export class UpdateBrandingDto {
  @IsString()
  displayName!: string;

  @IsString()
  primaryColor!: string;

  @IsOptional()
  @IsString()
  secondaryColor?: string | null;

  @ApiPropertyOptional({
    type: String,
    format: 'uuid',
    nullable: true,
    description:
      "Merchant store logo, three states. Omit the field to keep the current logo; send null to remove the current logo through the merchant logo lifecycle (its media row and stored objects are deleted); send the id of an ACTIVE store logo of this store to assign it, after the server verifies it exists, belongs to this store and is usable. An invalid, unknown or other store's id is rejected and leaves the current logo unchanged.",
    example: '8f1b1d2a-2b3c-4d5e-8f90-0123456789ab',
  })
  @IsOptional()
  @IsString()
  logoMediaId?: string | null;
}

/**
 * J7 contact write DTO (approved D3): the three optional channels only. Unknown
 * channels are rejected by the whitelist pipe; each channel is validated by its own
 * policy (digits-only phone/whatsapp, plain email) — no channel accepts a URL.
 */
export class UpdateContactDto {
  @IsOptional()
  @IsString()
  phone?: string;

  @IsOptional()
  @IsString()
  whatsapp?: string;

  @IsOptional()
  @IsString()
  email?: string;
}

/** Logo serving query: the same variant enum as product images (D8: reuse, no new path). */
export class LogoQueryDto {
  @IsOptional()
  @IsIn(IMAGE_VARIANTS as readonly string[])
  size?: (typeof IMAGE_VARIANTS)[number];
}
