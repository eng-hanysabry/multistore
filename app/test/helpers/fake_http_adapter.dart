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

  void onPatch(String path, FakeResponse response, {bool replace = false}) {
    if (replace) routes.remove(path);
    routes.putIfAbsent(path, () => []).add(response);
  }

  /// Headers seen per request (same order as [requests]).
  final headersSeen = <Map<String, dynamic>>[];

  /// Bodies seen per request (decoded JSON when possible).
  final bodiesSeen = <Object?>[];

  /// Raw request bytes per request (multipart bodies are read from here).
  final rawBodiesSeen = <List<int>>[];

  /// Optional method-aware responder consulted before [routes]. Returning
  /// null falls through to the path-keyed queues (used by tests that need
  /// GET/POST/PATCH/DELETE on the same path).
  FakeResponse? Function(RequestOptions options, Object? body)? handler;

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
    var rawBody = <int>[];
    if (requestStream != null) {
      final bytes = await requestStream.fold<List<int>>(
        [],
        (a, b) => a..addAll(b),
      );
      rawBody = bytes;
      try {
        body = jsonDecode(utf8.decode(bytes));
      } catch (_) {
        body = null;
      }
    }
    bodiesSeen.add(body);
    rawBodiesSeen.add(rawBody);
    final custom = handler?.call(options, body);
    final queue = routes[options.uri.path];
    final response =
        custom ??
        (queue != null && queue.isNotEmpty
            ? (queue.length == 1 ? queue.first : queue.removeAt(0))
            : fallback);
    if (response == null) {
      throw StateError('No fake response for ${options.uri}');
    }
    if (response.offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    if (response.gate != null) await response.gate;
    final raw = response.bytes;
    if (raw != null) {
      return ResponseBody.fromBytes(
        raw,
        response.status,
        headers: {
          Headers.contentTypeHeader: ['image/webp'],
        },
      );
    }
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
    this.bytes,
  }) : offline = false;

  /// Simulates no connection: the adapter throws a connection error.
  const FakeResponse.offline()
    : status = 0,
      body = const <String, Object?>{},
      headers = const {},
      gate = null,
      bytes = null,
      offline = true;

  final int status;
  final Object body;
  final Map<String, String> headers;
  final bool offline;

  /// Raw response bytes (an image); when set, [body] is ignored.
  final List<int>? bytes;

  /// When set, the adapter awaits this completer before responding, which
  /// lets tests interleave concurrent requests deterministically.
  final Future<void>? gate;
}
