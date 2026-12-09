import {
  Controller,
  Get,
  Query,
  Req,
  UseFilters,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiForbiddenResponse,
  ApiOkResponse,
  ApiOperation,
  ApiQuery,
  ApiServiceUnavailableResponse,
  ApiTags,
  ApiTooManyRequestsResponse,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import {
  AdminAuditPageDto,
  AdminErrorDto,
} from './admin-dto';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { AdminService } from '../application/admin-service';
import { ADMIN_ACTIONS } from '../domain/admin-rules';
import { AdminErrorFilter } from './admin-error.filter';
import { AdminThrottlerGuard } from './admin-throttler.guard';
import { AdminActionName, AdminRequest, SuperAdminGuard, adminActorOf } from './super-admin.guard';

/**
 * S5 (spec 19.3): read the audit log. The read is itself audited, so this controller never
 * bypasses the audit trail it exposes.
 *
 * Bounded and filtered on the server: keyset pagination with a maximum page of 100 rows, only
 * the known admin actions are filterable, and `detail` is never returned - the operator sees
 * who/what/when/outcome, never a stored payload.
 */
@ApiTags('admin')
@ApiBearerAuth()
@ApiUnauthorizedResponse({
  type: AdminErrorDto,
  description: 'UNAUTHENTICATED: no usable session. Audited as REJECTED.',
})
@ApiForbiddenResponse({
  type: AdminErrorDto,
  description: 'FORBIDDEN or STEP_UP_REQUIRED. Audited as REJECTED.',
})
@ApiTooManyRequestsResponse({
  type: AdminErrorDto,
  description: 'Admin throttle (STM-24). Retry-After carries the seconds to wait.',
})
@ApiServiceUnavailableResponse({
  type: AdminErrorDto,
  description: 'UNAVAILABLE: the admin database is not configured or not reachable.',
})
@Controller('admin/audit-log')
@UseGuards(AdminThrottlerGuard, SuperAdminGuard)
@UseFilters(AdminErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class AdminAuditController {
  constructor(private readonly admin: AdminService) {}

  @Get()
  @ApiOperation({
    summary: 'S5 read the audit log',
    description:
      'Bounded keyset page with validated filters. The read is itself audited. The stored detail payload is never returned.',
  })
  @ApiQuery({ name: 'limit', required: false })
  @ApiQuery({ name: 'cursor', required: false })
  @ApiQuery({ name: 'actorUserId', required: false, format: 'uuid' })
  @ApiQuery({ name: 'tenantId', required: false, format: 'uuid' })
  @ApiQuery({ name: 'action', required: false, description: 'One of the known admin actions.' })
  @ApiQuery({ name: 'outcome', required: false, enum: ['ALLOWED', 'REJECTED', 'FAILED'] })
  @ApiQuery({ name: 'from', required: false, format: 'date-time' })
  @ApiQuery({ name: 'to', required: false, format: 'date-time' })
  @ApiOkResponse({ type: AdminAuditPageDto })
  @ApiBadRequestResponse({ type: AdminErrorDto, description: 'VALIDATION: query rejected.' })
  @AdminActionName(ADMIN_ACTIONS.auditRead)
  listAuditLog(@Query() query: unknown, @Req() req: AdminRequest) {
    return this.admin.listAuditLog(adminActorOf(req), query);
  }
}
