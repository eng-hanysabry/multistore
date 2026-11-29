import { Type } from 'class-transformer';
import { IsInt, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';
import { FAVORITES_MAX_CURSOR_LENGTH, FAVORITES_MAX_PAGE_SIZE } from '../domain/favorites-rules';

/** Favorites list query (J4): cursor pagination only; no tenant or user input (5.4). */
export class ListFavoritesQueryDto {
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(FAVORITES_MAX_PAGE_SIZE)
  limit?: number;

  @IsOptional()
  @IsString()
  @MaxLength(FAVORITES_MAX_CURSOR_LENGTH)
  cursor?: string;
}
