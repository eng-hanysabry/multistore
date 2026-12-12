import { readFileSync } from 'node:fs';
import { join } from 'node:path';

/**
 * C8 contract regression: `contracts/openapi.json` must keep the two profile operations.
 *
 * Scoped to GET /me and PATCH /me only. This is deliberately NOT a rule that every controller has to
 * appear in the document: the contract is generated from an explicit controller list, so a blanket
 * rule would fail for controllers that are intentionally absent.
 */
type Json = Record<string, unknown>;

const spec = JSON.parse(
  readFileSync(join(__dirname, '..', '..', '..', 'contracts', 'openapi.json'), 'utf8'),
) as Json;

function asObject(value: unknown): Json {
  return value !== null && typeof value === 'object' ? (value as Json) : {};
}

const paths = asObject(spec.paths);
const schemas = asObject(asObject(spec.components).schemas);
const me = asObject(paths['/me']);
const profileView = asObject(schemas.ProfileViewDto);
const updateProfile = asObject(schemas.UpdateProfileDto);

describe('contract: profile operations (C8)', () => {
  it('documents GET /me and PATCH /me', () => {
    expect(Object.keys(me).sort()).toEqual(['get', 'patch']);
    expect(asObject(me.get).operationId).toBe('ProfileController_get');
    expect(asObject(me.patch).operationId).toBe('ProfileController_update');
  });

  it('keeps both operations behind the bearer scheme and documents the 401', () => {
    for (const operation of [asObject(me.get), asObject(me.patch)]) {
      expect(operation.security).toEqual([{ bearer: [] }]);
      expect(Object.keys(asObject(operation.responses))).toEqual(
        expect.arrayContaining(['200', '401']),
      );
    }
  });

  it('returns ProfileViewDto and accepts UpdateProfileDto', () => {
    const okOf = (operation: Json): unknown =>
      asObject(asObject(asObject(asObject(operation.responses)['200']).content)['application/json'])
        .schema;
    expect(asObject(okOf(asObject(me.get))).$ref).toBe('#/components/schemas/ProfileViewDto');
    expect(asObject(okOf(asObject(me.patch))).$ref).toBe('#/components/schemas/ProfileViewDto');
    const body = asObject(asObject(asObject(me.patch).requestBody).content)['application/json'];
    expect(asObject(asObject(body).schema).$ref).toBe('#/components/schemas/UpdateProfileDto');
  });

  it('describes the supported fields and the ar/en locale values', () => {
    const viewProps = asObject(profileView.properties);
    expect(profileView.required).toEqual(
      expect.arrayContaining(['email', 'displayName', 'locale']),
    );
    expect(asObject(viewProps.displayName).nullable).toBe(true);
    expect(asObject(viewProps.locale).enum).toEqual(['ar', 'en']);

    const patchProps = asObject(updateProfile.properties);
    expect(asObject(patchProps.displayName).nullable).toBe(true);
    expect(asObject(patchProps.displayName).maxLength).toBe(80);
    expect(asObject(patchProps.locale).enum).toEqual(['ar', 'en']);
  });
});
