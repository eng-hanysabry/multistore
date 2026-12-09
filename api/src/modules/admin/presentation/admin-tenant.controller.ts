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
@Controller('admin/tenants')
@UseGuards(AdminThrottlerGuard, SuperAdminGuard)
@UseFilters(AdminErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class AdminTenantController {
  constructor(private readonly admin: AdminService) {}

  @Get()
  @AdminActionName(ADMIN_ACTIONS.tenantList)
  listTenants(@Query() query: unknown, @Req() req: AdminRequest) {
    return this.admin.listTenants(adminActorOf(req), query);
  }

  @Post()
  @AdminActionName(ADMIN_ACTIONS.tenantCreate)
  createTenant(@Body() body: unknown, @Req() req: AdminRequest) {
    return this.admin.createTenant(adminActorOf(req), body);
  }

  @Patch(':tenantId')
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
