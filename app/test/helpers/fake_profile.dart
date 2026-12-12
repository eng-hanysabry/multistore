import 'package:multistore_app/core/storage/record_storage.dart';
import 'package:multistore_app/features/profile/profile.dart';

/// In-memory [RecordStorage] for tests, with failure switches.
class FakeRecordStorage implements RecordStorage {
  final Map<String, String> values = <String, String>{};
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('read failed');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('write failed');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failWrites) throw StateError('delete failed');
    values.remove(key);
  }
}

/// A [ProfileRepository] the tests drive directly: records every call and
/// fails on demand.
class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository({
    this.profile = const Profile(
      email: 'customer@example.com',
      displayName: 'Asmaa',
      locale: ProfileLocale.en,
    ),
  });

  Profile profile;
  ProfileFailure? loadFailure;
  ProfileFailure? saveFailure;
  int loadCalls = 0;
  final List<String?> savedNames = <String?>[];
  final List<ProfileLocale> savedLocales = <ProfileLocale>[];

  @override
  Future<Profile> load() async {
    loadCalls++;
    final failure = loadFailure;
    if (failure != null) throw failure;
    return profile;
  }

  @override
  Future<Profile> saveDisplayName(String? displayName) async {
    savedNames.add(displayName);
    final failure = saveFailure;
    if (failure != null) throw failure;
    profile = Profile(
      email: profile.email,
      displayName: displayName,
      locale: profile.locale,
    );
    return profile;
  }

  @override
  Future<Profile> saveLocale(ProfileLocale locale) async {
    savedLocales.add(locale);
    final failure = saveFailure;
    if (failure != null) throw failure;
    profile = Profile(
      email: profile.email,
      displayName: profile.displayName,
      locale: locale,
    );
    return profile;
  }
}
