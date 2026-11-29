import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEmail, IsIn, IsOptional, IsString, Length, Matches, MinLength } from 'class-validator';
import { SESSION_MODES, SessionMode } from '../domain/auth-rules';

/**
 * Request bodies for the auth endpoints. Unknown fields are rejected by the global
 * whitelist pipe (spec 5.4); tenant values in body, query or headers are therefore
 * rejected, never read (6.3).
 */

export class RegisterDto {
  @IsEmail()
  email!: string;

  @IsString()
  @MinLength(8)
  password!: string;
}

export class VerifyEmailDto {
  @IsEmail()
  email!: string;

  @IsString()
  @Matches(/^\d{6}$/, { message: 'code must be the 6-digit code from the email' })
  code!: string;
}

export class ResendVerificationDto {
  @IsEmail()
  email!: string;
}

export class LoginDto {
  @ApiProperty({ example: 'user@example.com' })
  @IsEmail()
  email!: string;

  @ApiProperty()
  @IsString()
  password!: string;

  @ApiPropertyOptional({
    enum: [...SESSION_MODES],
    default: 'CUSTOMER',
    description:
      'Session mode. Omitted means CUSTOMER (IP-6 behavior). MERCHANT requires at least one ' +
      'ACTIVE merchant membership in an ACTIVE store, otherwise the generic 401 ' +
      'INVALID_CREDENTIALS is returned. Only CUSTOMER and MERCHANT are accepted; any other ' +
      'value is a 400. The mode is stored with the session and kept by /auth/refresh.',
  })
  @IsOptional()
  @IsIn(SESSION_MODES as readonly string[])
  mode?: SessionMode;
}

export class RefreshDto {
  @IsString()
  @Length(36, 36)
  refreshToken!: string;
}

export class ResetRequestDto {
  @IsEmail()
  email!: string;
}

export class ResetConfirmDto {
  @IsEmail()
  email!: string;

  @IsString()
  @Matches(/^\d{6}$/, { message: 'code must be the 6-digit code from the email' })
  code!: string;

  @IsString()
  @MinLength(8)
  newPassword!: string;
}

export class ChangePasswordDto {
  @IsString()
  currentPassword!: string;

  @IsString()
  @MinLength(8)
  newPassword!: string;
}

/** Token response of verify-email, login and refresh. */
export class AuthTokensResponseDto {
  @ApiProperty() accessToken!: string;
  @ApiProperty({ description: 'Access token lifetime in seconds.' }) accessTokenExpiresIn!: number;
  @ApiProperty() refreshToken!: string;
  @ApiProperty({
    enum: ['CUSTOMER', 'MERCHANT'],
    description:
      'IP-7: the role of this session. Login mode MERCHANT gives MERCHANT; otherwise CUSTOMER. Refresh keeps it. The access token carries the same role.',
  })
  role!: 'CUSTOMER' | 'MERCHANT';
}
