/// Fixtures shaped exactly like the public contract responses (see
/// api/.../public-catalog-service.ts and public-catalog.dtos.ts):
/// `Page<T>` = {items, nextCursor}; PublicCategory = {id, name, createdAt};
/// PublicProduct carries decimal TEXT prices and a relative D3 imageUrl.
library;

Map<String, dynamic> categoriesPageJson({int count = 2, String? nextCursor}) {
  return {
    'items': [
      for (var i = 0; i < count; i++)
        {
          'id': '11111111-1111-1111-1111-11111111111$i',
          'name': 'Category $i',
          'createdAt': '2026-11-0${i + 1}T10:00:00.000Z',
        },
    ],
    'nextCursor': nextCursor,
  };
}

Map<String, dynamic> productJson({
  String id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
  String name = 'Product A',
  String? description = 'A description',
  String? priceAmount = '123.450',
  String? priceCurrency = 'EGP',
  String? categoryId = '11111111-1111-1111-1111-111111111110',
  String? imageUrl = '/t/store1/products/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/media/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/image',
}) {
  return {
    'id': id,
    'name': name,
    'description': description,
    'priceAmount': priceAmount,
    'priceCurrency': priceCurrency,
    'categoryId': categoryId,
    'publishedAt': '2026-11-01T10:00:00.000Z',
    'createdAt': '2026-11-01T09:00:00.000Z',
    'imageUrl': imageUrl,
  };
}

Map<String, dynamic> productsPageJson({
  int count = 2,
  String? nextCursor,
  String idPrefix = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa',
}) {
  return {
    'items': [
      for (var i = 0; i < count; i++)
        productJson(id: '$idPrefix$i', name: 'Product $i'),
    ],
    'nextCursor': nextCursor,
  };
}

/// The safe error envelope `{code, message, requestId}` (5.4, 6.8).
Map<String, dynamic> errorEnvelope({String code = 'NOT_FOUND'}) {
  return {'code': code, 'message': 'Not found.', 'requestId': 'req-1'};
}
