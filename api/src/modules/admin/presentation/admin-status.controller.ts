import { Controller, Get, UseFilters, UseGuards, UseInterceptors } from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiForbiddenResponse,
  ApiOkResponse,
  ApiOperation,
  ApiServiceUnavailableResponse,
  ApiTags,
  ApiTooManyRequestsResponse,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { AdminErrorDto, AdminSystemStatusDto } from './admin-dto';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { AdminStatusService } from '../application/admin-status-service';
import { AdminErrorFilter } from './admin-error.filter';
import { AdminThrottlerGuard } from './admin-throttler.guard';
import { AdminActionName, SuperAdminGuard } from './super-admin.guard';
import { ADMIN_ACTIONS } from '../domain/admin-rules';

/**
 * S6 (spec 19.3): system status. Database readiness and mail status, read from the ports the
 * health endpoints already use. No Gmail call, no credential, no driver message, and no audit
 * row (the specification marks this operation as not audited).
 *
 * The handler needs no actor of its own; SuperAdminGuard still requires one and still audits a
 * refusal.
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
@Controller('admin/status')
@UseGuards(AdminThrottlerGuard, SuperAdminGuard)
@UseFilters(AdminErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class AdminStatusController {
  constructor(private readonly status: AdminStatusService) {}

  @Get()
  @AdminActionName(ADMIN_ACTIONS.statusRead)
  @ApiOperation({
    summary: 'S6 system status',
    description: 'Database, RLS canary and mail readiness. Not audited (spec 19.3).',
  })
  @ApiOkResponse({ type: AdminSystemStatusDto })
  getStatus() {
    return this.status.status();
  }
}
