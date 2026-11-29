import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// M1 contract tests against the ONLY shared artifact,
/// contracts/openapi.json (read-only reference). They pin the operations,
/// paths, query parameters and the 429 Retry-After contract the M1 client
/// relies on. No invented endpoints or schemas.
void main() {
  late Map<String, dynamic> spec;
  late Map<String, dynamic> paths;

  setUpAll(() {
    final file = File('../contracts/openapi.json');
    expect(file.existsSync(), isTrue, reason: 'contract must be readable');
    spec = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    paths = spec['paths'] as Map<String, dynamic>;
  });

  Map<String, dynamic>? op(String path, String method) {
    final entry = paths[path];
    if (entry is! Map<String, dynamic>) return null;
    final operation = entry[method];
    return operation is Map<String, dynamic> ? operation : null;
  }

  test('the three public catalog operations exist with exact paths', () {
    expect(
      op('/t/{tenantCode}/categories', 'get')?['operationId'],
      'PublicCatalogController_listCategories',
    );
    expect(
      op('/t/{tenantCode}/products', 'get')?['operationId'],
      'PublicCatalogController_listProducts',
    );
    expect(
      op('/t/{tenantCode}/products/{id}', 'get')?['operationId'],
      'PublicCatalogController_getProduct',
    );
  });

  test('the D3 image route exists with exact path', () {
    expect(
      op(
        '/t/{tenantCode}/products/{productId}/media/{mediaId}/image',
        'get',
      )?['operationId'],
      'MediaImageController_serve',
    );
  });

  test('every public catalog route documents 429 with Retry-After seconds', () {
    for (final path in [
      '/t/{tenantCode}/categories',
      '/t/{tenantCode}/products',
      '/t/{tenantCode}/products/{id}',
    ]) {
      final tooMany = op(path, 'get')?['responses']?['429'];
      expect(tooMany, isNotNull, reason: '$path must document 429');
      final retryAfter = tooMany?['headers']?['Retry-After'];
      expect(retryAfter, isNotNull, reason: '$path must carry Retry-After');
      expect(retryAfter?['schema']?['type'], 'integer');
      final body =
          tooMany?['content']?['application/json']?['schema']?['properties'];
      expect(body?['code']?['type'], 'string');
      expect(body?['message']?['type'], 'string');
      expect(body?['requestId']?['type'], 'string');
    }
  });

  test('query parameters: contract carries none; caps come from the DTOs', () {
    // The generated contract documents no query parameters for the public
    // list operations; the binding constraints (limit max 50, q maxLength 100)
    // live in the API DTOs, verified here as read-only reference source.
    for (final path in [
      '/t/{tenantCode}/categories',
      '/t/{tenantCode}/products',
    ]) {
      expect(op(path, 'get')?['parameters'], isEmpty, reason: path);
    }
    final dtos = File(
      '../api/src/modules/catalog/presentation/public-catalog.dtos.ts',
    ).readAsStringSync();
    expect(dtos, contains('@Max(50)'));
    expect(dtos, contains('@MaxLength(100)'));
    expect(dtos, contains('categoryId'));
    expect(dtos, contains('cursor'));
  });

  test('the IP-6 branding, contact and favorites operations exist with exact paths', () {
    // Approved IP-6 Backend Mini-Batch surface (D1-D4, J4/J7). The operationIds
    // below are the actual values in contracts/openapi.json, not invented ones.
    // Customer Profile remains absent: D7 is Deferred and /t/{tenantCode}/me/favorites
    // is the favorites route, not a profile endpoint.
    const expected = <String, Map<String, String>>{
      '/t/{tenantCode}/store-profile': {
        'get': 'PublicBrandingController_getStoreProfile',
      },
      '/t/{tenantCode}/branding/logo': {
        'get': 'PublicBrandingController_serveLogo',
      },
      '/t/{tenantCode}/merchant/branding': {
        'get': 'MerchantBrandingController_getBranding',
        'patch': 'MerchantBrandingController_updateBranding',
      },
      '/t/{tenantCode}/merchant/store/contact': {
        'get': 'MerchantBrandingController_getContact',
        'patch': 'MerchantBrandingController_updateContact',
      },
      '/t/{tenantCode}/me/favorites': {'get': 'FavoritesController_list'},
      '/t/{tenantCode}/me/favorites/{productId}': {
        'put': 'FavoritesController_add',
        'delete': 'FavoritesController_remove',
      },
    };
    for (final entry in expected.entries) {
      for (final method in entry.value.entries) {
        expect(
          op(entry.key, method.key)?['operationId'],
          method.value,
          reason: '${method.key.toUpperCase()} ${entry.key}',
        );
      }
    }
  });
}
