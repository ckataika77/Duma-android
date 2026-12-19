// Runs the real sign-up, sign-in, profile and sign-out calls. It creates an
// account, so it only runs against a server you name:
//   flutter test test/session_test.dart --dart-define=SESSION_TEST=true
//     --dart-define=API_URL=http://127.0.0.1:8001
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/api.dart';
import 'package:swivt_app/data/store.dart';

void main() {
  test('error replies give the message a customer can act on', () {
    expect(
      ApiException.fromBody(
        422,
        '{"message":"x","code":"validation_failed","errors":{"phone":["Taken."]}}',
      ).message,
      'Taken.',
    );
    expect(
      ApiException.fromBody(422, '{"message":"No match.","code":"y"}').message,
      'No match.',
    );
    expect(
      ApiException.fromBody(502, '<html>').message,
      'Something went wrong. Please try again',
    );
  });

  test(
    'sign up, rename, sign out, sign in',
    () async {
      // The test binding replaces HttpClient with a stub; use the real one.
      HttpOverrides.global = null;
      final tail = (DateTime.now().millisecondsSinceEpoch % 10000000)
          .toString()
          .padLeft(7, '0');
      final number = '+26599$tail';
      final s = AppStore()
        ..birthday = DateTime(1990)
        ..photoPath = 'someone-elses-photo.jpg';
      await s.register('Test Customer', number, 'secret123');
      expect(s.signedIn, isTrue);
      expect(s.name, 'Test Customer');
      expect(s.phone.replaceAll(' ', ''), number);
      expect(s.email, '');
      expect(s.birthday, isNull);
      expect(s.photoPath, isNull);
      expect(s.phoneVerified, isFalse);

      await s.updateProfile(name: 'New Name', email: '');
      s.name = 'stale';
      await s.refreshProfile();
      expect(s.name, 'New Name');

      s.signOut();
      expect(s.signedIn, isFalse);
      await expectLater(
        s.signIn(number, 'wrong-pass1'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 422)),
      );
      expect(s.signedIn, isFalse);
      await s.signIn(number, 'secret123');
      expect(s.signedIn, isTrue);
      expect(s.name, 'New Name');
      await expectLater(
        AppStore().register('Other Person', number, 'secret123'),
        throwsA(isA<ApiException>()),
      );
    },
    // The default server is the live one, so it never runs without a named one.
    skip:
        !const bool.fromEnvironment('SESSION_TEST') ||
        !const bool.hasEnvironment('API_URL'),
  );
}
