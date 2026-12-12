import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/profile/data/profile_api.dart';
import 'package:multistore_app/features/profile/data/profile_dtos.dart';
import 'package:multistore_app/features/profile/data/profile_repository_impl.dart';
import 'package:multistore_app/features/profile/domain/profile_models.dart';

/// A [ProfileApi] that answers with a fixed body or throws a fixed error.
class _FakeProfileApi extends ProfileApi {
  _FakeProfileApi({this.body, this.error}) : super(ApiClient(Dio()));

  final Map<String, dynamic>? body;
  final Object? error;
  final List<Map<String, dynamic>> patches = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> read() async {
    final failure = error;
    if (failure != null) throw failure;
    return body!;
  }

  @override
  Future<Map<String, dynamic>> patch(Map<String, dynamic> body) async {
    patches.add(body);
    final failure = error;
    if (failure != null) throw failure;
    return this.body!;
  }
}

void main() {
  const view = <String, dynamic>{
    'email': 'customer@example.com',
    'displayName': 'Asmaa',
    'locale': 'ar',
  };

  group('parseProfileView', () {
    test('reads email, display name and locale', () {
      final profile = parseProfileView(view);
      expect(profile.email, 'customer@example.com');
      expect(profile.displayName, 'Asmaa');
      expect(profile.locale, ProfileLocale.ar);
    });

    test('accepts a null display name', () {
      final profile = parseProfileView({...view, 'displayName': null});
      expect(profile.displayName, isNull);
    });

    test(
      'rejects a body without an email, a bad locale or a bad name type',
      () {
        expect(
          () => parseProfileView({...view, 'email': null}),
          throwsA(isA<InvalidDataError>()),
        );
        expect(
          () => parseProfileView({...view, 'locale': 'fr'}),
          throwsA(isA<InvalidDataError>()),
        );
        expect(
          () => parseProfileView({...view, 'displayName': 7}),
          throwsA(isA<InvalidDataError>()),
        );
      },
    );
  });

  group('ProfileRepositoryImpl', () {
    test('load returns the parsed profile', () async {
      final repo = ProfileRepositoryImpl(_FakeProfileApi(body: view));
      final profile = await repo.load();
      expect(profile.locale, ProfileLocale.ar);
    });

    test('saveDisplayName sends null to clear and the name to set', () async {
      final api = _FakeProfileApi(body: view);
      final repo = ProfileRepositoryImpl(api);
      await repo.saveDisplayName('Asmaa');
      await repo.saveDisplayName(null);
      expect(api.patches, [
        {'displayName': 'Asmaa'},
        {'displayName': null},
      ]);
    });

    test('saveLocale sends the wire value', () async {
      final api = _FakeProfileApi(body: view);
      final repo = ProfileRepositoryImpl(api);
      await repo.saveLocale(ProfileLocale.en);
      expect(api.patches.single, {'locale': 'en'});
    });

    test('maps every transport failure to a profile failure', () async {
      Future<ProfileFailureKind> kindFor(Object error) async {
        final repo = ProfileRepositoryImpl(_FakeProfileApi(error: error));
        try {
          await repo.load();
        } on ProfileFailure catch (failure) {
          return failure.kind;
        }
        fail('expected a ProfileFailure');
      }

      expect(
        await kindFor(
          const ApiError(
            status: 401,
            code: 'UNAUTHENTICATED',
            message: 'no session',
          ),
        ),
        ProfileFailureKind.unauthenticated,
      );
      expect(
        await kindFor(
          const ApiError(status: 400, code: 'VALIDATION', message: 'bad name'),
        ),
        ProfileFailureKind.validation,
      );
      expect(
        await kindFor(
          const ApiError(status: 500, code: 'INTERNAL', message: ''),
        ),
        ProfileFailureKind.unexpected,
      );
      expect(
        await kindFor(const ConnectionError()),
        ProfileFailureKind.connection,
      );
      expect(
        await kindFor(const TimeoutError()),
        ProfileFailureKind.connection,
      );
      expect(
        await kindFor(const RateLimitError()),
        ProfileFailureKind.rateLimited,
      );
      expect(
        await kindFor(const InvalidDataError()),
        ProfileFailureKind.unexpected,
      );
      expect(
        await kindFor(const UnexpectedError()),
        ProfileFailureKind.unexpected,
      );
    });

    test('keeps the validation reason from the server code', () async {
      final repo = ProfileRepositoryImpl(
        _FakeProfileApi(
          error: const ApiError(
            status: 400,
            code: 'VALIDATION',
            message: 'bad name',
          ),
        ),
      );
      try {
        await repo.saveDisplayName('x');
        fail('expected a ProfileFailure');
      } on ProfileFailure catch (failure) {
        expect(failure.reason, 'VALIDATION');
      }
    });
  });
}
