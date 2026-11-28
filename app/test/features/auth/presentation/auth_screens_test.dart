import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/storage/token_storage.dart';

import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/fake_token_storage.dart';
import '../../../helpers/test_app.dart';

/// C3: auth screens in both locales. Fake repository + fake secure storage
/// only; no network, no platform channels.
void main() {
  late FakeAuthRepository authRepo;
  late FakeTokenStorage storage;

  setUp(() {
    authRepo = FakeAuthRepository();
    storage = FakeTokenStorage();
  });

  Future<void> pump(
    WidgetTester tester,
    String location, {
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: location,
        locale: locale,
        authRepo: authRepo,
        tokenStorage: storage,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Login (B4)', () {
    testWidgets('validates email before submitting', (tester) async {
      await pump(tester, '/t/s1/auth/login');
      await tester.enterText(find.byKey(const Key('authEmailField')), 'bad');
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(authRepo.calls, isEmpty);
    });

    testWidgets('success stores the pair and lands on the store', (
      tester,
    ) async {
      await pump(tester, '/t/s1/auth/login');
      await tester.enterText(find.byKey(const Key('authEmailField')), 'a@b.co');
      await tester.enterText(
        find.byKey(const Key('authPasswordField')),
        'password123',
      );
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(authRepo.calls, ['login']);
      expect(storage.session?.accessToken, 'access-1');
      expect(storage.session?.accessTokenExpiresIn, 900);
      expect(find.text('Store s1'), findsOneWidget);
      expect(find.byKey(const Key('authSignOutButton')), findsOneWidget);
    });

    testWidgets('INVALID_CREDENTIALS shows the generic error', (tester) async {
      authRepo.nextError = const ApiError(
        status: 401,
        code: 'INVALID_CREDENTIALS',
        message: 'Invalid email or password.',
      );
      await pump(tester, '/t/s1/auth/login');
      await tester.enterText(find.byKey(const Key('authEmailField')), 'a@b.co');
      await tester.enterText(
        find.byKey(const Key('authPasswordField')),
        'wrong-pass',
      );
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(find.text('Invalid email or password.'), findsOneWidget);
      expect(storage.session, isNull);
    });

    testWidgets('EMAIL_NOT_VERIFIED offers the verify path (auto-login flow)', (
      tester,
    ) async {
      authRepo.nextError = const ApiError(
        status: 403,
        code: 'EMAIL_NOT_VERIFIED',
        message: 'Verify your email before signing in.',
      );
      await pump(tester, '/t/s1/auth/login');
      await tester.enterText(find.byKey(const Key('authEmailField')), 'a@b.co');
      await tester.enterText(
        find.byKey(const Key('authPasswordField')),
        'password123',
      );
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('authGoToVerifyButton')), findsOneWidget);
      await tester.tap(find.byKey(const Key('authGoToVerifyButton')));
      await tester.pumpAndSettle();
      expect(find.text('Verify your email'), findsOneWidget);
    });
  });

  group('Register (B3)', () {
    testWidgets('rejects short passwords locally', (tester) async {
      await pump(tester, '/t/s1/auth/register');
      await tester.enterText(find.byKey(const Key('authEmailField')), 'a@b.co');
      await tester.enterText(
        find.byKey(const Key('authPasswordField')),
        'short',
      );
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(
        find.text('Password must be at least 8 characters'),
        findsOneWidget,
      );
      expect(authRepo.calls, isEmpty);
    });

    testWidgets('success navigates to verify with the email', (tester) async {
      await pump(tester, '/t/s1/auth/register');
      await tester.enterText(find.byKey(const Key('authEmailField')), 'a@b.co');
      await tester.enterText(
        find.byKey(const Key('authPasswordField')),
        'password123',
      );
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(authRepo.calls, ['register']);
      expect(find.text('Verify your email'), findsOneWidget);
      expect(find.textContaining('a@b.co'), findsWidgets);
    });
  });

  group('Verify Email (auto-login amendment)', () {
    testWidgets('success persists tokens, becomes customer, lands on store; '
        'no login call', (tester) async {
      await pump(tester, '/t/s1/auth/verify?email=a%40b.co');
      await tester.enterText(find.byKey(const Key('authCodeField')), '123456');
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(authRepo.calls, ['verifyEmail']);
      expect(storage.session?.accessToken, 'access-1');
      expect(storage.session?.refreshToken, hasLength(36));
      expect(find.text('Store s1'), findsOneWidget);
      expect(find.byKey(const Key('authSignOutButton')), findsOneWidget);
    });

    testWidgets('rejects a non-6-digit code locally', (tester) async {
      await pump(tester, '/t/s1/auth/verify?email=a%40b.co');
      await tester.enterText(find.byKey(const Key('authCodeField')), '12a4');
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(authRepo.calls, isEmpty);
    });

    testWidgets('invalid verify response creates no local session', (
      tester,
    ) async {
      authRepo.nextError = const ApiError(
        status: 400,
        code: 'CODE_INVALID',
        message: 'The code is invalid.',
      );
      await pump(tester, '/t/s1/auth/verify?email=a%40b.co');
      await tester.enterText(find.byKey(const Key('authCodeField')), '000000');
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(find.text('The code is invalid.'), findsOneWidget);
      expect(storage.session, isNull);
    });

    testWidgets('resend starts a visible 60s cooldown', (tester) async {
      await pump(tester, '/t/s1/auth/verify?email=a%40b.co');
      await tester.tap(find.byKey(const Key('authResendButton')));
      await tester.pump();
      expect(authRepo.calls, ['resendVerification']);
      expect(find.textContaining('60'), findsWidgets);
      final button = tester.widget<TextButton>(
        find.byKey(const Key('authResendButton')),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('Password reset (B9)', () {
    testWidgets('request to confirm to success to login, generic responses', (
      tester,
    ) async {
      await pump(tester, '/t/s1/auth/reset');
      await tester.enterText(find.byKey(const Key('authEmailField')), 'a@b.co');
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(authRepo.calls, ['requestPasswordReset']);
      expect(find.text('Choose a new password'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('authCodeField')), '123456');
      await tester.enterText(
        find.byKey(const Key('authPasswordField')),
        'newpassword1',
      );
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(authRepo.calls, ['requestPasswordReset', 'confirmPasswordReset']);
      expect(
        find.text('Password updated. You can sign in now.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('authSubmitButton')));
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsWidgets);
    });
  });

  group('Guards (B10)', () {
    testWidgets('customer opening login is redirected to their store', (
      tester,
    ) async {
      storage.session = const StoredSession(
        accessToken: 'a',
        accessTokenExpiresIn: 900,
        refreshToken: '12345678-1234-1234-1234-123456789012',
      );
      await pump(tester, '/t/s1/auth/login');
      expect(find.text('Store s1'), findsOneWidget);
      expect(find.byKey(const Key('authSignOutButton')), findsOneWidget);
    });

    testWidgets('guest can open every auth page', (tester) async {
      await pump(tester, '/t/s1/auth/login');
      expect(find.text('Sign in'), findsWidgets);
      await pump(tester, '/t/s1/auth/register');
      expect(find.text('Create account'), findsWidgets);
    });
  });

  group('Arabic RTL (B11)', () {
    testWidgets('login renders in Arabic', (tester) async {
      await pump(tester, '/t/s1/auth/login', locale: const Locale('ar'));
      expect(find.text('تسجيل الدخول'), findsWidgets);
      expect(find.text('نسيتِ كلمة المرور؟'), findsOneWidget);
    });

    testWidgets('verify renders in Arabic', (tester) async {
      await pump(
        tester,
        '/t/s1/auth/verify?email=a%40b.co',
        locale: const Locale('ar'),
      );
      expect(find.text('تفعيل البريد الإلكتروني'), findsOneWidget);
      expect(find.text('إعادة إرسال الرمز'), findsOneWidget);
    });
  });
}
