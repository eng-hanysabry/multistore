import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

/**
 * Documentation-only shapes for the admin contract (plan 9.1). Nothing here validates anything:
 * the controllers keep typing bodies and queries as `unknown` and validate them in the service,
 * so a malformed admin call is still an audited REJECTED row instead of a ValidationPipe
 * rejection. These classes exist so `contracts/openapi.json` describes what the admin routes
 * actually accept and return.
 */

export class AdminErrorDto {
  @ApiProperty({ example: 'FORBIDDEN', description: 'Stable admin error code.' })
  code!: string;

  @ApiProperty({
    example: 'This account is not allowed to perform admin operations.',
    description:
      'Fixed human-readable text chosen by the API. It is never a driver or server message; the internal reason is written to the audit row only.',
  })
  message!: string;

  @ApiPropertyOptional({ example: 'req-1', description: 'Correlation id for the audit row.' })
  requestId?: string;
}

export class AdminTenantViewDto {
  @ApiProperty({ format: 'uuid' }) id!: string;
  @ApiProperty({ example: 'acme', maxLength: 40 }) code!: string;
  @ApiProperty({ example: 'Acme' }) name!: string;
  @ApiProperty({ enum: ['ACTIVE', 'SUSPENDED'] }) status!: string;
  @ApiProperty({ format: 'date-time' }) createdAt!: string;
  @ApiProperty({ format: 'date-time' }) updatedAt!: string;
}

export class AdminMembershipViewDto {
  @ApiProperty({ format: 'uuid' }) id!: string;
  @ApiProperty({ format: 'uuid' }) tenantId!: string;
  @ApiProperty({ format: 'uuid' }) userId!: string;
  @ApiProperty({ enum: ['MERCHANT'] }) role!: string;
  @ApiProperty({ enum: ['ACTIVE', 'REVOKED'] }) status!: string;
  @ApiProperty({ format: 'date-time' }) createdAt!: string;
}

export class AdminAuditViewDto {
  @ApiProperty({ format: 'uuid' }) id!: string;
  @ApiProperty({ format: 'date-time' }) occurredAt!: string;
  @ApiProperty({ format: 'uuid', nullable: true }) actorUserId!: string | null;
  @ApiProperty({ example: 'SUPER_ADMIN', nullable: true }) actorRole!: string | null;
  @ApiProperty({ example: 'ADMIN_TENANT_LIST' }) action!: string;
  @ApiProperty({ format: 'uuid', nullable: true }) tenantId!: string | null;
  @ApiProperty({ nullable: true }) targetType!: string | null;
  @ApiProperty({ nullable: true }) targetId!: string | null;
  @ApiProperty({ enum: ['ALLOWED', 'REJECTED', 'FAILED'] }) outcome!: string;
  @ApiProperty({ nullable: true }) requestId!: string | null;
}

export class AdminTenantPageDto {
  @ApiProperty({ type: [AdminTenantViewDto] }) items!: AdminTenantViewDto[];
  @ApiProperty({ nullable: true, description: 'Opaque keyset cursor; null on the last page.' })
  nextCursor!: string | null;
}

export class AdminAuditPageDto {
  @ApiProperty({ type: [AdminAuditViewDto] }) items!: AdminAuditViewDto[];
  @ApiProperty({ nullable: true }) nextCursor!: string | null;
}

export class AdminMailStatusDto {
  @ApiProperty({ enum: ['OK', 'DEGRADED'] }) status!: string;
  @ApiPropertyOptional({ description: 'Why mail is degraded, when the API can say.' })
  reason?: string;
}

export class AdminSystemStatusDto {
  @ApiProperty({ enum: ['up', 'down'] }) database!: string;
  @ApiProperty({ enum: ['ok', 'failed', 'unknown'] }) rlsCanary!: string;
  @ApiProperty({ type: AdminMailStatusDto }) mail!: AdminMailStatusDto;
}

export class AdminStepUpResultDto {
  @ApiProperty({ format: 'date-time' }) expiresAt!: string;
  @ApiProperty({ example: 300, description: 'D3 window length in seconds.' })
  validForSeconds!: number;
}

export class AdminTenantCreateDto {
  @ApiProperty({ example: 'acme', maxLength: 40 }) code!: string;
  @ApiProperty({ example: 'Acme' }) name!: string;
}

export class AdminTenantStatusDto {
  @ApiProperty({ enum: ['ACTIVE', 'SUSPENDED'] }) status!: string;
}

export class AdminMembershipGrantDto {
  @ApiProperty({ format: 'uuid' }) userId!: string;
  @ApiPropertyOptional({ enum: ['MERCHANT'], default: 'MERCHANT' }) role?: string;
}

export class AdminStepUpDto {
  @ApiProperty({ description: 'The signed-in account password. Never logged or stored.' })
  password!: string;
}
