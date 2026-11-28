import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/core/network/dio_factory.dart';

/// Build-time configuration. Overridden in tests; validated in `main`.
final environmentProvider = Provider<Environment>(
  (ref) => Environment.fromDefines(),
);

/// Single shared Dio, closed when the provider scope dies.
final dioProvider = Provider<Dio>((ref) {
  final dio = buildDio(ref.watch(environmentProvider));
  ref.onDispose(dio.close);
  return dio;
});

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(ref.watch(dioProvider)),
);
