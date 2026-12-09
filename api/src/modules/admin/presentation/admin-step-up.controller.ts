import {
  Body,
  Controller,
  HttpCode,
  Post,
  Req,
  UseFilters,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { AdminStepUpService } from '../application/step-up-service';
import { AdminErrorFilter } from './admin-error.filter';
import { AdminThrottlerGuard } from './admin-throttler.guard';
import { ADMIN_ACTIONS } from '../domain/admin-rules';
import { AdminActionName, AdminRequest, SuperAdminGuard, adminActorOf } from './super-admin.guard';

/**
 * D3 step-up verification: POST /admin/step-up with the caller's password.
 *
 * This is the one admin route with an identity rate-limit bucket (5 per minute per account, 20
 * per minute per origin), because it verifies a password and must not become an oracle. The
 * answer is 200 with the expiry of the fresh window, or one generic 403 for a wrong password
 * and an unverifiable account alike. The body is `unknown` and parsed in the service so a
 * malformed attempt is audited like any other refusal.
 */
@Controller('admin/step-up')
@UseGuards(AdminThrottlerGuard, SuperAdminGuard)
@UseFilters(AdminErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class AdminStepUpController {
  constructor(private readonly stepUp: AdminStepUpService) {}

  @Post()
  @HttpCode(200)
  @AdminActionName(ADMIN_ACTIONS.stepUp)
  verify(@Body() body: unknown, @Req() req: AdminRequest) {
    return this.stepUp.verify(adminActorOf(req), body);
  }
}
