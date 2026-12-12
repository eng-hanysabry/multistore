import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/profile/data/profile_api.dart';
import 'package:multistore_app/features/profile/data/profile_dtos.dart';
import 'package:multistore_app/features/profile/domain/profile_models.dart';

/// Maps the transport's [AppError]s to the [ProfileFailure]s the screen
/// localizes. The server's own message text is never surfaced.
class ProfileRepositoryImpl implements ProfileRepository {
  ProfileRepositoryImpl(this._api);

  final ProfileApi _api;

  @override
  Future<Profile> load() => _guard(() async {
    final body = await _api.read();
    return parseProfileView(body);
  });

  @override
  Future<Profile> saveDisplayName(String? displayName) => _guard(() async {
    final body = await _api.patch({'displayName': displayName});
    return parseProfileView(body);
  });

  @override
  Future<Profile> saveLocale(ProfileLocale locale) => _guard(() async {
    final body = await _api.patch({'locale': locale.wire});
    return parseProfileView(body);
  });

  Future<Profile> _guard(Future<Profile> Function() run) async {
    try {
      return await run();
    } on ApiError catch (e) {
      if (e.isUnauthorized) {
        throw const ProfileFailure(ProfileFailureKind.unauthenticated);
      }
      if (e.status == 400 || e.code == 'VALIDATION') {
        throw ProfileFailure(ProfileFailureKind.validation, reason: e.code);
      }
      throw const ProfileFailure(ProfileFailureKind.unexpected);
    } on ConnectionError {
      throw const ProfileFailure(ProfileFailureKind.connection);
    } on TimeoutError {
      throw const ProfileFailure(ProfileFailureKind.connection);
    } on RateLimitError {
      throw const ProfileFailure(ProfileFailureKind.rateLimited);
    } on InvalidDataError {
      throw const ProfileFailure(ProfileFailureKind.unexpected);
    } on UnexpectedError {
      throw const ProfileFailure(ProfileFailureKind.unexpected);
    }
  }
}
