/// Barrel for the auth feature (boundary rule: other features may import a
/// feature only through its barrel).
library;

export 'package:multistore_app/features/auth/application/session_controller.dart';
// IP-7 M8: domain contracts are public so tests implement fakes through the
// barrel instead of reaching into the feature's internals.
export 'package:multistore_app/features/auth/domain/auth_models.dart';
export 'package:multistore_app/features/auth/domain/auth_repository.dart';
