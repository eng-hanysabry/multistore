import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/admin/admin.dart';

void main() {
  AdminFailureKind kindOf(AppError error) => adminFailureFrom(error).kind;

  ApiError api(int status, String code) =>
      ApiError(status: status, code: code, message: 'safe');

  test('the admin codes keep their own meaning', () {
    expect(
      kindOf(api(403, 'STEP_UP_REQUIRED')),
      AdminFailureKind.stepUpRequired,
    );
    expect(kindOf(api(403, 'FORBIDDEN')), AdminFailureKind.forbidden);
    expect(
      kindOf(api(401, 'UNAUTHENTICATED')),
      AdminFailureKind.unauthenticated,
    );
    expect(kindOf(api(404, 'NOT_FOUND')), AdminFailureKind.notFound);
    expect(kindOf(api(400, 'VALIDATION')), AdminFailureKind.validation);
    expect(kindOf(api(409, 'CONFLICT')), AdminFailureKind.conflict);
    expect(kindOf(api(409, 'INVALID_STATE')), AdminFailureKind.invalidState);
    expect(kindOf(api(503, 'UNAVAILABLE')), AdminFailureKind.unavailable);
  });

  test('the status decides when the envelope is generic', () {
    expect(kindOf(api(400, 'UNKNOWN')), AdminFailureKind.validation);
    expect(kindOf(api(403, 'UNKNOWN')), AdminFailureKind.forbidden);
    expect(kindOf(api(404, 'NOT_FOUND')), AdminFailureKind.notFound);
    expect(kindOf(api(409, 'UNKNOWN')), AdminFailureKind.conflict);
    expect(kindOf(api(503, 'UNKNOWN')), AdminFailureKind.unavailable);
    expect(kindOf(api(500, 'UNKNOWN')), AdminFailureKind.unexpected);
  });

  test('transport failures stay distinguishable', () {
    expect(kindOf(const ConnectionError()), AdminFailureKind.network);
    expect(kindOf(const TimeoutError()), AdminFailureKind.network);
    expect(kindOf(const InvalidDataError()), AdminFailureKind.invalidData);
    expect(kindOf(const UnexpectedError()), AdminFailureKind.unexpected);
    final limited = adminFailureFrom(
      const RateLimitError(retryAfter: Duration(seconds: 30)),
    );
    expect(limited.kind, AdminFailureKind.rateLimited);
    expect(limited.retryAfter, const Duration(seconds: 30));
  });

  test('access loss and step-up are not confusable', () {
    expect(adminFailureFrom(api(403, 'FORBIDDEN')).isAccessLoss, isTrue);
    expect(adminFailureFrom(api(401, 'UNAUTHENTICATED')).isAccessLoss, isTrue);
    final stepUp = adminFailureFrom(api(403, 'STEP_UP_REQUIRED'));
    expect(stepUp.isAccessLoss, isFalse);
    expect(stepUp.needsStepUp, isTrue);
  });

  test('an unknown write outcome is never reported as success', () {
    expect(adminFailureFrom(const ConnectionError()).outcomeUnknown, isTrue);
    expect(adminFailureFrom(api(400, 'VALIDATION')).outcomeUnknown, isFalse);
  });
}
