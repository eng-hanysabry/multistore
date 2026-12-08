import 'reflect-metadata';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { UpdateBrandingDto } from '../../src/modules/branding/presentation/branding.dtos';
import { resolveLogoUpdate } from '../../src/modules/branding/domain/branding-rules';

/**
 * DI-2: the DTO and the state mapping must keep the three logo states apart. `@IsOptional()`
 * skips field validation for `undefined` and `null` alike, so the pipeline has to pass both
 * through unchanged and the service has to decide between them. These tests pin the first
 * half (validation and transformation) without a database; the service half is pinned in
 * branding-service.spec.ts and the PostgreSQL suite.
 */

const LOGO = '22222222-2222-4222-8222-222222222222';

const toDto = (body: Record<string, unknown>): UpdateBrandingDto =>
  plainToInstance(UpdateBrandingDto, body);

const errorsOf = async (body: Record<string, unknown>): Promise<string[]> => {
  const found = await validate(toDto(body), {
    whitelist: true,
    forbidNonWhitelisted: true,
  });
  return found.map((e) => e.property);
};

describe('UpdateBrandingDto logoMediaId states', () => {
  it('keeps an omitted field undefined and an explicit null as null', async () => {
    const omitted = toDto({ displayName: 'A', primaryColor: '#a1B2c3' });
    const explicit = toDto({ displayName: 'A', primaryColor: '#a1B2c3', logoMediaId: null });
    expect(omitted.logoMediaId).toBeUndefined();
    expect(explicit.logoMediaId).toBeNull();
    expect(omitted).toHaveProperty('logoMediaId', undefined);
    expect(await errorsOf({ displayName: 'A', primaryColor: '#a1B2c3' })).toEqual([]);
    expect(
      await errorsOf({ displayName: 'A', primaryColor: '#a1B2c3', logoMediaId: null }),
    ).toEqual([]);
  });

  it('accepts a string id and passes it through unchanged', async () => {
    const dto = toDto({ displayName: 'A', primaryColor: '#a1B2c3', logoMediaId: LOGO });
    expect(dto.logoMediaId).toBe(LOGO);
    expect(
      await errorsOf({ displayName: 'A', primaryColor: '#a1B2c3', logoMediaId: LOGO }),
    ).toEqual([]);
  });

  it('still rejects non-string logo values and unknown fields', async () => {
    expect(
      await errorsOf({ displayName: 'A', primaryColor: '#a1B2c3', logoMediaId: 42 }),
    ).toContain('logoMediaId');
    expect(await errorsOf({ displayName: 'A', primaryColor: '#a1B2c3', tenantId: LOGO })).toContain(
      'tenantId',
    );
  });

  it('does not validate the uuid shape in the DTO: the service owns that policy', async () => {
    // A malformed id is a VALIDATION error from assertLogoMediaId, not a DTO failure, so the
    // error contract stays the one the endpoint already returns.
    expect(
      await errorsOf({ displayName: 'A', primaryColor: '#a1B2c3', logoMediaId: 'not-a-uuid' }),
    ).toEqual([]);
  });
});

describe('resolveLogoUpdate', () => {
  it('maps the three states without collapsing omission into null', () => {
    expect(resolveLogoUpdate(undefined)).toEqual({ kind: 'preserve' });
    expect(resolveLogoUpdate(null)).toEqual({ kind: 'remove' });
    expect(resolveLogoUpdate(LOGO)).toEqual({ kind: 'assign', mediaId: LOGO });
  });
});
