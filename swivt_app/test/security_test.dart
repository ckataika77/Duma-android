import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/api.dart';
import 'package:swivt_app/data/store.dart';
import 'package:swivt_app/screens/entry.dart';
import 'package:swivt_app/screens/security.dart';
import 'package:swivt_app/theme/theme.dart';
import 'package:swivt_app/widgets/ui.dart';

/// Answers the account endpoints from [replies], keyed `METHOD path`: a map to
/// return or an error to throw. Remembers what was sent.
class FakeStore extends AppStore {
  FakeStore(this.replies);
  final Map<String, Object> replies;
  final sent = <(String, Map<String, dynamic>?)>[];

  @override
  Future<Map<String, dynamic>> account(
    String method,
    String path, [
    Map<String, dynamic>? body,
    String? key,
  ]) async {
    sent.add(('$method $path', body));
    final reply = replies['$method $path'] ?? const <String, dynamic>{};
    if (reply is Map<String, dynamic>) return reply;
    throw reply;
  }

  @override
  Future<void> forgotPassword(String phoneNumber) async =>
      sent.add(('forgot $phoneNumber', null));

  @override
  Future<void> resetPassword(String phone, String code, String pw) async =>
      sent.add(('reset $phone $code $pw', null));
}

Map<String, dynamic> user({String? phoneAt, String phone = '+265991234567'}) =>
    {
      'data': {
        'name': 'Test Customer',
        'phone': phone,
        'phone_verified_at': phoneAt,
        'email': null,
        'email_verified_at': null,
        'has_password': true,
      },
    };

Map<String, dynamic> device(int id, {bool current = false}) => {
  'id': id,
  'name': 'Phone $id',
  'created_at': '2026-12-18T09:00:00Z',
  'last_used_at': '2026-12-19T09:00:00Z',
  'is_current': current,
};

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<FakeStore> open(
    WidgetTester tester,
    Widget page,
    Map<String, Object> replies,
  ) async {
    Sw.use(Brightness.light);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = FakeStore(replies)
      ..signedIn = true
      ..name = 'Test Customer'
      ..phone = '+265 99 123 4567';
    await tester.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(home: page),
      ),
    );
    await settle(tester);
    return s;
  }

  Future<void> close(WidgetTester tester, AppStore s) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  }

  Finder field(String hint) => find.widgetWithText(TextField, hint);
  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await settle(tester);
    await tester.tap(f);
    await settle(tester);
  }

  testWidgets('the number is verified with a code, and a wrong one says why', (
    tester,
  ) async {
    final replies = <String, Object>{
      'POST me/phone/verify': const ApiException(
        422,
        'The code is invalid or has expired.',
        'invalid_code',
      ),
    };
    final s = await open(tester, const SecurityScreen(), replies);
    final number = tester.getRect(find.text('+265 99 123 4567'));
    expect(number.bottom, lessThan(tester.getRect(find.text('Verify')).top));
    await tap(tester, find.text('Verify'));
    expect(find.textContaining('+265 99 123 4567'), findsWidgets);
    await tester.enterText(field('6-digit code'), '111111');
    await settle(tester);
    await tap(tester, find.widgetWithText(SwButton, 'Confirm'));
    expect(find.text('The code is invalid or has expired.'), findsOneWidget);
    replies['POST me/phone/verify'] = user(phoneAt: '2026-12-19T09:00:00Z');
    await tap(tester, find.widgetWithText(SwButton, 'Confirm'));
    expect(s.phoneVerified, isTrue);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Verify'), findsNothing);
    await close(tester, s);
  });

  testWidgets('a taken number can be claimed with a code', (tester) async {
    final s = await open(tester, const SecurityScreen(), {
      'POST me/phone/change': const ApiException(
        422,
        'The phone has already been taken.',
        'validation_failed',
      ),
      'POST me/phone/claim/verify': user(
        phone: '+265881112223',
        phoneAt: '2026-12-19T09:00:00Z',
      ),
    });
    await tap(tester, find.text('Change').first);
    expect(find.text('It’s mine, send a code'), findsNothing);
    await tester.enterText(field('99 123 4567'), '881112223');
    await tester.enterText(field('Your password'), 'secret123');
    await settle(tester);
    await tap(tester, find.widgetWithText(SwButton, 'Send code'));
    expect(find.text('The phone has already been taken.'), findsOneWidget);
    await tap(tester, find.text('It’s mine, send a code'));
    expect(s.sent.last.$1, 'POST me/phone/claim');
    expect(s.sent.last.$2, {
      'phone': '+265881112223',
      'phone_country': 'MW',
      'current_password': 'secret123',
    });
    await tester.enterText(field('6-digit code'), '123456');
    await settle(tester);
    await tap(tester, find.widgetWithText(SwButton, 'Confirm'));
    expect(find.text('Sign-in and security'), findsOneWidget);
    expect(s.phone, '+265 88 111 2223');
    await close(tester, s);
  });

  testWidgets('devices are listed and signed out', (tester) async {
    final replies = <String, Object>{
      'GET me/tokens': {
        'data': [device(1, current: true), device(2)],
      },
    };
    final s = await open(tester, const SecurityScreen(), replies);
    expect(find.text('This device'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    replies['GET me/tokens'] = {
      'data': [device(1, current: true)],
    };
    await tap(tester, find.text('Sign out all other devices'));
    await tap(tester, find.text('Sign them out'));
    expect(s.sent.map((x) => x.$1), contains('POST me/tokens/revoke-others'));
    expect(find.text('Phone 2'), findsNothing);
    expect(find.text('Sign out all other devices'), findsNothing);
    await close(tester, s);
  });

  testWidgets('the password is changed', (tester) async {
    final s = await open(tester, const ChangePasswordScreen(), {});
    await tester.enterText(field('Current password'), 'secret123');
    await tester.enterText(field('New password'), 'short');
    await settle(tester);
    expect(
      tester
          .widget<SwButton>(find.widgetWithText(SwButton, 'Change password'))
          .onPressed,
      isNull,
    );
    await tester.enterText(field('New password'), 'secret456');
    await settle(tester);
    await tap(tester, find.widgetWithText(SwButton, 'Change password'));
    expect(s.sent.last.$2!['password_confirmation'], 'secret456');
    await close(tester, s);
  });

  testWidgets('a forgotten password is reset with a code', (tester) async {
    final s = await open(tester, const LoginScreen(), {});
    await tester.enterText(field('99 123 4567'), '991234567');
    await settle(tester);
    await tap(tester, find.text('Forgot password?'));
    await tap(tester, find.widgetWithText(SwButton, 'Send code'));
    expect(s.sent.last.$1, 'forgot +265991234567');
    await tester.enterText(field('6-digit code'), '123456');
    await tester.enterText(field('New password'), 'secret456');
    await settle(tester);
    await tap(tester, find.widgetWithText(SwButton, 'Change password'));
    expect(s.sent.last.$1, 'reset +265991234567 123456 secret456');
    expect(find.text('Forgot password?'), findsOneWidget);
    await close(tester, s);
  });
}
