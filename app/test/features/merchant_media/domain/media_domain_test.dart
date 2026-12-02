import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_media/data/merchant_media_dtos.dart';
import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/media_failure.dart';
import 'package:multistore_app/features/merchant_media/domain/operation_cancel.dart';

import '../../../helpers/fake_media_backend.dart';

ApiError api(int status, String code) =>
    ApiError(status: status, code: code, message: 'm');

void main() {
  group('image validation', () {
    test('sniffs JPEG, PNG and WebP from the bytes', () {
      expect(sniffImageKind(fakeJpeg()), ImageKind.jpeg);
      expect(sniffImageKind(tinyPng), ImageKind.png);
      expect(sniffImageKind(fakeWebp()), ImageKind.webp);
    });
    test('mime types and extensions', () {
      expect(ImageKind.jpeg.mimeType, 'image/jpeg');
      expect(ImageKind.png.extension, 'png');
      expect(ImageKind.webp.mimeType, 'image/webp');
    });
    test('GIF, SVG text, PDF and a RIFF that is not WebP are refused', () {
      Uint8List b(String s) => Uint8List.fromList(s.codeUnits);
      expect(sniffImageKind(b('GIF89a....')), isNull);
      expect(sniffImageKind(b('<svg xmlns="x"></svg>')), isNull);
      expect(sniffImageKind(b('%PDF-1.7 ....')), isNull);
      final wave = Uint8List.fromList([
        ...'RIFF'.codeUnits,
        0,
        0,
        0,
        0,
        ...'WAVE'.codeUnits,
      ]);
      expect(sniffImageKind(wave), isNull);
      expect(sniffImageKind(Uint8List(0)), isNull);
      expect(sniffImageKind(Uint8List.fromList([0xFF, 0xD8])), isNull);
    });
    test('the extension is never consulted: a PNG named .txt is a PNG', () {
      expect(validateImage(tinyPng.length, tinyPng), isNull);
    });
    test('empty, oversized and unsupported files are refused', () {
      expect(validateImage(0, Uint8List(0)), ImageIssue.empty);
      expect(validateImage(5, null), ImageIssue.empty);
      expect(
        validateImage(maxImageBytes + 1, null),
        ImageIssue.tooLarge,
        reason: 'size is judged before the bytes are looked at',
      );
      expect(
        validateImage(10, Uint8List.fromList(List.filled(10, 7))),
        ImageIssue.unsupportedType,
      );
    });
    test('exactly 5 MB is accepted by size', () {
      final big = Uint8List(maxImageBytes)..setRange(0, 3, [0xFF, 0xD8, 0xFF]);
      expect(validateImage(big.length, big), isNull);
      expect(maxImageBytes, 5 * 1024 * 1024);
    });
  });

  group('failure mapping', () {
    test('every documented API code has its own kind', () {
      final cases = {
        'VALIDATION': MediaFailureKind.validation,
        'INVALID_IMAGE': MediaFailureKind.invalidImage,
        'UNSUPPORTED_MEDIA_TYPE': MediaFailureKind.unsupportedType,
        'PAYLOAD_TOO_LARGE': MediaFailureKind.tooLarge,
        'DIMENSIONS_TOO_LARGE': MediaFailureKind.dimensionsTooLarge,
        'MEDIA_ON_PUBLISHED_PRODUCT': MediaFailureKind.mediaOnPublished,
        'IDEMPOTENCY_CONFLICT': MediaFailureKind.idempotencyConflict,
        'STORAGE_FAILURE': MediaFailureKind.storageFailure,
        'NOT_FOUND': MediaFailureKind.notFound,
      };
      cases.forEach((code, kind) {
        expect(mediaFailureFrom(api(409, code)).kind, kind, reason: code);
      });
    });
    test('envelope-less gateway answers are mapped by status', () {
      expect(
        mediaFailureFrom(api(413, 'UNKNOWN')).kind,
        MediaFailureKind.tooLarge,
      );
      expect(
        mediaFailureFrom(api(415, 'UNKNOWN')).kind,
        MediaFailureKind.unsupportedType,
      );
      expect(
        mediaFailureFrom(api(400, 'UNKNOWN')).kind,
        MediaFailureKind.validation,
      );
      expect(
        mediaFailureFrom(api(404, 'UNKNOWN')).kind,
        MediaFailureKind.notFound,
      );
      expect(
        mediaFailureFrom(api(502, 'UNKNOWN')).kind,
        MediaFailureKind.unexpected,
      );
      expect(
        mediaFailureFrom(api(401, 'UNAUTHENTICATED')).kind,
        MediaFailureKind.unauthorized,
      );
    });
    test('transport errors', () {
      expect(
        mediaFailureFrom(const ConnectionError()).kind,
        MediaFailureKind.network,
      );
      expect(
        mediaFailureFrom(const TimeoutError()).kind,
        MediaFailureKind.network,
      );
      expect(
        mediaFailureFrom(const InvalidDataError()).kind,
        MediaFailureKind.invalidData,
      );
      expect(
        mediaFailureFrom(const UnexpectedError()).kind,
        MediaFailureKind.unexpected,
      );
      final limited = mediaFailureFrom(
        const RateLimitError(retryAfter: Duration(seconds: 7)),
      );
      expect(limited.kind, MediaFailureKind.rateLimited);
      expect(limited.retryAfter, const Duration(seconds: 7));
      expect(
        mediaFailureFrom(const UnexpectedError(), cancelled: true).kind,
        MediaFailureKind.cancelled,
      );
    });
    test('flags: unknown outcome, definitive, refused file, reload', () {
      const network = MediaFailure(MediaFailureKind.network);
      expect(network.outcomeUnknown, isTrue);
      expect(network.definitive, isFalse);
      const limited = MediaFailure(MediaFailureKind.rateLimited);
      expect(limited.definitive, isFalse);
      expect(limited.outcomeUnknown, isFalse);
      const tooLarge = MediaFailure(MediaFailureKind.tooLarge);
      expect(tooLarge.definitive, isTrue);
      expect(tooLarge.fileRefused, isTrue);
      const published = MediaFailure(MediaFailureKind.mediaOnPublished);
      expect(published.needsReload, isTrue);
      expect(published.productStale, isTrue);
      expect(published.fileRefused, isFalse);
      const cancelled = MediaFailure(MediaFailureKind.cancelled);
      expect(cancelled.outcomeUnknown, isTrue);
      expect(cancelled.needsReload, isTrue);
      expect(cancelled.productStale, isFalse);
      expect(
        const MediaFailure(MediaFailureKind.storageFailure).definitive,
        isTrue,
      );
      expect(published.toString(), contains('mediaOnPublished'));
    });
  });

  group('DTOs', () {
    final base = <String, Object?>{
      'id': 'm1',
      'productId': 'p1',
      'status': 'ACTIVE',
      'contentType': 'image/webp',
      'byteSize': 10,
      'widthPx': 4,
      'heightPx': 3,
      'createdAt': '2026-12-01T08:00:00.000Z',
    };
    test('parses one media object and keeps no storage or URL data', () {
      final m = merchantMediaFromJson(base, productId: 'p1');
      expect(m.id, 'm1');
      expect(m.widthPx, 4);
      expect(m.createdAt, DateTime.utc(2026, 12, 1, 8));
    });
    test('malformed objects are InvalidDataError', () {
      for (final bad in <Object?>[
        'x',
        {...base, 'id': ''},
        {...base, 'id': 5},
        {...base, 'productId': 'other'},
        {...base, 'productId': null},
        {...base, 'contentType': 1},
      ]) {
        expect(
          () => merchantMediaFromJson(bad, productId: 'p1'),
          throwsA(isA<InvalidDataError>()),
          reason: '$bad',
        );
      }
    });
    test('the list keeps ACTIVE rows only', () {
      final list = merchantMediaListFromJson([
        base,
        {...base, 'id': 'm2', 'status': 'ORPHANED'},
        {...base, 'id': 'm3', 'status': 'UPLOADING'},
        {...base, 'id': 'm4', 'status': 'FAILED'},
      ], productId: 'p1');
      expect(list.map((m) => m.id), ['m1']);
    });
    test('a non-object entry or a row of another product is refused', () {
      expect(
        () => merchantMediaListFromJson(['x'], productId: 'p1'),
        throwsA(isA<InvalidDataError>()),
      );
      expect(
        () => merchantMediaListFromJson([
          {...base, 'productId': 'p2'},
        ], productId: 'p1'),
        throwsA(isA<InvalidDataError>()),
      );
    });
  });

  test('OperationCancel calls the attached hook, also when set late', () {
    var calls = 0;
    final c = OperationCancel();
    c.attach(() => calls++);
    expect(c.isCancelled, isFalse);
    c.cancel();
    expect(c.isCancelled, isTrue);
    expect(calls, 1);
    final late = OperationCancel()..cancel();
    late.attach(() => calls++);
    expect(calls, 2);
    OperationCancel().cancel();
  });
}
