import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UseFilters,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiBody,
  ApiConflictResponse,
  ApiCreatedResponse,
  ApiForbiddenResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiParam,
  ApiQuery,
  ApiServiceUnavailableResponse,
  ApiTags,
  ApiTooManyRequestsResponse,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import {
  AdminErrorDto,
  AdminTenantCreateDto,
  AdminTenantPageDto,
  AdminTenantStatusDto,
  AdminTenantViewDto,
} from './admin-dto';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { AdminService } from '../application/admin-service';
import { ADMIN_ACTIONS } from '../domain/admin-rules';
import { AdminErrorFilter } from './admin-error.filter';
import { AdminThrottlerGuard } from './admin-throttler.guard';
import { AdminActionName, AdminRequest, SuperAdminGuard, adminActorOf } from './super-admin.guard';
import { StepUpGuard } from './super-admin.guard';

/**
 * S1-S3 (spec 19.3): list tenants, create a tenant, suspend or reactivate one.
 *
 * The guard chain is explicit per controller: the admin throttle first (so a refused call
 * cannot flood the audit table), then SuperAdminGuard, and StepUpGuard on the operation the
 * approved D3 plan puts behind step-up (S3). No @Roles metadata is used on purpose: RolesGuard
 * would reject a non-admin token before SuperAdminGuard runs, and then the refusal would not be
 * audited (ADM-03). The role check lives in SuperAdminGuard, which audits what it refuses.
 *
 * Bodies and queries are typed `unknown` and validated in the service, so a malformed call is
 * still an audited REJECTED row instead of a ValidationPipe rejection that never reaches the
 * audit writer.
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
@Controller('admin/tenants')
@UseGuards(AdminThrottlerGuard, SuperAdminGuard)
@UseFilters(AdminErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class AdminTenantController {
  constructor(private readonly admin: AdminService) {}

  @Get()
  @ApiOperation({
    summary: 'S1 list tenants',
    description: 'Bounded keyset page, newest first. Super Admin only.',
  })
  @ApiQuery({ name: 'limit', required: false, description: 'Page size, bounded server-side.' })
  @ApiQuery({ name: 'cursor', required: false, description: 'Opaque keyset cursor.' })
  @ApiOkResponse({ type: AdminTenantPageDto })
  @ApiBadRequestResponse({ type: AdminErrorDto, description: 'VALIDATION: query rejected.' })
  @AdminActionName(ADMIN_ACTIONS.tenantList)
  listTenants(@Query() query: unknown, @Req() req: AdminRequest) {
    return this.admin.listTenants(adminActorOf(req), query);
  }

  @Post()
  @ApiOperation({ summary: 'S2 create tenant', description: 'Creates a tenant and audits it.' })
  @ApiBody({ type: AdminTenantCreateDto })
  @ApiCreatedResponse({ type: AdminTenantViewDto })
  @ApiBadRequestResponse({ type: AdminErrorDto, description: 'VALIDATION: body rejected.' })
  @ApiConflictResponse({ type: AdminErrorDto, description: 'CONFLICT: the code already exists.' })
  @AdminActionName(ADMIN_ACTIONS.tenantCreate)
  createTenant(@Body() body: unknown, @Req() req: AdminRequest) {
    return this.admin.createTenant(adminActorOf(req), body);
  }

  @Patch(':tenantId')
  @ApiOperation({
    summary: 'S3 suspend or reactivate a tenant',
    description:
      'Requires a fresh D3 step-up (five-minute window), checked again in the write transaction.',
  })
  @ApiParam({ name: 'tenantId', format: 'uuid' })
  @ApiBody({ type: AdminTenantStatusDto })
  @ApiOkResponse({ type: AdminTenantViewDto })
  @ApiNotFoundResponse({ type: AdminErrorDto, description: 'NOT_FOUND: no such tenant.' })
  @ApiConflictResponse({
    type: AdminErrorDto,
    description: 'INVALID_STATE: not a settable status.',
  })
  @AdminActionName(ADMIN_ACTIONS.tenantStatus)
  @UseGuards(StepUpGuard)
  setTenantStatus(
    @Param('tenantId') tenantId: string,
    @Body() body: unknown,
    @Req() req: AdminRequest,
  ) {
    return this.admin.setTenantStatus(adminActorOf(req), tenantId, body);
  }
}
