import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Scripted in-memory Dio adapter for integration tests: no sockets, no
/// external network. Matches requests by method+path and replays queued
/// responses; captures every request URI for assertions.
class FakeHttpAdapter implements HttpClientAdapter {
  final requests = <Uri>[];

  /// HTTP method per request (same order as [requests]).
  final methods = <String>[];

  /// path → queue of responses (status, body, headers).
  final routes = <String, List<FakeResponse>>{};
  FakeResponse? fallback;

  void onGet(String path, FakeResponse response, {bool replace = false}) {
    if (replace) routes.remove(path);
    routes.putIfAbsent(path, () => []).add(response);
  }

  void onPost(String path, FakeResponse response, {bool replace = false}) {
    if (replace) routes.remove(path);
    routes.putIfAbsent(path, () => []).add(response);
  }

  void onPut(String path, FakeResponse response, {bool replace = false}) {
    if (replace) routes.remove(path);
    routes.putIfAbsent(path, () => []).add(response);
  }

  void onDelete(String path, FakeResponse response, {bool replace = false}) {
    if (replace) routes.remove(path);
    routes.putIfAbsent(path, () => []).add(response);
  }

  /// Headers seen per request (same order as [requests]).
  final headersSeen = <Map<String, dynamic>>[];

  /// Bodies seen per request (decoded JSON when possible).
  final bodiesSeen = <Object?>[];

  /// Requests still open, for gated/concurrency tests.
  final pending = <RequestOptions, void Function(FakeResponse)>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    methods.add(options.method);
    headersSeen.add(Map<String, dynamic>.from(options.headers));
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.fold<List<int>>(
        [],
        (a, b) => a..addAll(b),
      );
      try {
        body = jsonDecode(utf8.decode(bytes));
      } catch (_) {
        body = null;
      }
    }
    bodiesSeen.add(body);
    final queue = routes[options.uri.path];
    final response = queue != null && queue.isNotEmpty
        ? (queue.length == 1 ? queue.first : queue.removeAt(0))
        : fallback;
    if (response == null) {
      throw StateError('No fake response for ${options.uri}');
    }
    if (response.gate != null) await response.gate;
    return ResponseBody.fromString(
      jsonEncode(response.body),
      response.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        for (final e in response.headers.entries) e.key: [e.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class FakeResponse {
  const FakeResponse(
    this.status,
    this.body, {
    this.headers = const {},
    this.gate,
  });

  final int status;
  final Object body;
  final Map<String, String> headers;

  /// When set, the adapter awaits this completer before responding, which
  /// lets tests interleave concurrent requests deterministically.
  final Future<void>? gate;
}
