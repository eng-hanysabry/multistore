import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsOptional } from 'class-validator';
import { PROFILE_LOCALES } from '../domain/profile-rules';

/**
 * C8 request and response shapes. The fields are optional in the DTO and validated by the domain
 * rules, so one code path produces the project's VALIDATION error for a wrong type, an empty
 * string, an over-length name and an unsupported language alike.
 */
export class UpdateProfileDto {
  @ApiPropertyOptional({
    type: String,
    nullable: true,
    maxLength: 80,
    description:
      'Display name, trimmed, 1 to 80 characters. Send null to clear it. An empty or ' +
      'whitespace-only string is a validation error rather than a silent clear.',
  })
  @IsOptional()
  displayName?: string | null;

  @ApiPropertyOptional({
    enum: [...PROFILE_LOCALES],
    description: 'App language. Only the languages Phase 1 ships: ar (RTL) and en (LTR).',
  })
  @IsOptional()
  locale?: string;
}

export class ProfileViewDto {
  @ApiProperty({ example: 'customer@example.com' })
  email!: string;

  @ApiProperty({ type: String, nullable: true, example: 'Asmaa' })
  displayName!: string | null;

  @ApiProperty({ enum: [...PROFILE_LOCALES], example: 'en' })
  locale!: string;
}
