import {
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  Put,
  Query,
  Req,
  UnauthorizedException,
  UseFilters,
  UseInterceptors,
} from '@nestjs/common';
import { toSafeError } from '../../../common/errors/safe-error';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { RequestSecurity } from '../../../common/auth/request-security';
import { Roles } from '../../../common/auth/roles.decorator';
import { CustomerScope, FavoritesService } from '../application/favorites-service';
import { FavoritesErrorFilter } from './favorites-error.filter';
import { ListFavoritesQueryDto } from './favorites.dtos';

/**
 * Customer favorites (IP-6 Step 3; J4/STM-03, approved D5). CUSTOMER tokens only:
 * Guests get 401, other roles 403. The tenant comes from the resolved URL code and the
 * user from the verified token — neither can arrive in a body or query (5.4).
 */
@Controller('t/:tenantCode/me/favorites')
@Roles('CUSTOMER')
@UseFilters(FavoritesErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class FavoritesController {
  constructor(private readonly favorites: FavoritesService) {}

  private scope(req: RequestSecurity): CustomerScope {
    if (!req.auth || !req.tenantId) {
      // unreachable: the global guards ran first; keeps the types narrow without trusting input
      throw new UnauthorizedException(toSafeError('UNAUTHENTICATED', 'Authentication required.'));
    }
    return { tenantId: req.tenantId, userId: req.auth.userId };
  }

  @Get()
  list(@Req() req: RequestSecurity, @Query() query: ListFavoritesQueryDto) {
    return this.favorites.list(this.scope(req), query);
  }

  @Put(':productId')
  add(@Req() req: RequestSecurity, @Param('productId') productId: string) {
    return this.favorites.add(this.scope(req), productId);
  }

  @Delete(':productId')
  @HttpCode(204)
  async remove(@Req() req: RequestSecurity, @Param('productId') productId: string): Promise<void> {
    await this.favorites.remove(this.scope(req), productId);
  }
}
