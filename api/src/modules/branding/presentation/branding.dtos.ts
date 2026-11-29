import { IsIn, IsOptional, IsString } from 'class-validator';
import { IMAGE_VARIANTS } from '../domain/branding-rules';

/**
 * Merchant branding write DTO (D1). The global ValidationPipe (whitelist +
 * forbidNonWhitelisted, 5.4) rejects every unknown field; each known field is then
 * validated by its own STM-22 policy in the service (display name = inert plain text,
 * colors = #RRGGBB, logo = UUID). No tenant field can arrive in a body: the tenant
 * comes from the resolved URL code only.
 */
export class UpdateBrandingDto {
  @IsString()
  displayName!: string;

  @IsString()
  primaryColor!: string;

  @IsOptional()
  @IsString()
  secondaryColor?: string | null;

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
