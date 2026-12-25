// Runs the real sign-up, sign-in, profile and sign-out calls. It creates an
// account, so it only runs against a server you name:
//   flutter test test/session_test.dart --dart-define=SESSION_TEST=true
//     --dart-define=API_URL=http://127.0.0.1:8001
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swivt_app/data/api.dart';
import 'package:swivt_app/data/catalog.dart';
import 'package:swivt_app/data/store.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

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

  test('only a failed connection is called one', () {
    const unreachable =
        'Can\'t reach DumaBuy. Check your connection and try again';
    expect(apiErrorText(const SocketException('refused')), unreachable);
    expect(apiErrorText(TimeoutException('slow')), unreachable);
    expect(apiErrorText(const ApiException(404, 'Gone.')), 'Gone.');
    expect(
      apiErrorText(StateError('a mistake in the app')),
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

      await s.updateProfile(name: 'New Name');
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

      Matcher refused(String code) =>
          throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

      // Codes: one is sent, and a wrong one is refused.
      expect(s.hasPassword, isTrue);
      await s.account('POST', 'me/phone/verification');
      await expectLater(
        s.confirmCode('me/phone/verify', '000000'),
        refused('invalid_code'),
      );
      await s.account('POST', 'me/email/change', {
        'email': 'test$tail@example.com',
        'current_password': 'secret123',
      });
      await expectLater(
        s.confirmCode('me/email/change/verify', '000000'),
        refused('invalid_code'),
      );
      await s.forgotPassword(number);
      await expectLater(
        s.resetPassword(number, '000000', 'secret456'),
        refused('invalid_code'),
      );

      // Another account can't just take the number. It can only ask to claim
      // it, and not from an account this new.
      final other = AppStore();
      await other.register('Other Person', '+26588$tail', 'secret123');
      final take = {
        'phone': number,
        'phone_country': 'MW',
        'current_password': 'secret123',
      };
      await expectLater(
        other.account('POST', 'me/phone/change', take),
        throwsA(
          isA<ApiException>().having((e) => e.contactTaken, 'taken', true),
        ),
      );
      await expectLater(
        other.account('POST', 'me/phone/claim', take),
        refused('contact_not_claimable'),
      );

      // Devices and password.
      final again = AppStore();
      await again.signIn(number, 'secret123');
      Future<int> devices() async =>
          ((await s.account('GET', 'me/tokens'))['data'] as List).length;
      final before = await devices();
      expect(before, greaterThan(1));
      await s.account('POST', 'me/tokens/revoke-others');
      expect(await devices(), 1);
      await expectLater(
        again.account('GET', 'me'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 401)),
      );
      expect(again.signedIn, isFalse);
      await expectLater(
        s.account('PUT', 'me/password', {
          'current_password': 'not-it-123',
          'password': 'secret456',
          'password_confirmation': 'secret456',
        }),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 422)),
      );
      expect(s.signedIn, isTrue);
      await s.account('PUT', 'me/password', {
        'current_password': 'secret123',
        'password': 'secret456',
        'password_confirmation': 'secret456',
      });
      await AppStore().signIn(number, 'secret456');

      // The catalogue's categories, and a quote that matches the list's fee.
      const blantyre = LatLng(-15.786, 35.005);
      final c = await fetchCatalog(blantyre);
      expect(c.categories.map((c) => c.id), contains('pizza'));
      final r = c.restaurants.first;
      final q = await fetchQuote(r, blantyre);
      expect((q!.fee, q.minOrder), (r.deliveryFee, r.minOrder));
      expect(
        (await fetchQuote(r, const LatLng(-9.7, 33.2)))!.eligible,
        isFalse,
      );
    },
    // It leaves an account behind, so it never runs without a named server.
    skip:
        !const bool.fromEnvironment('SESSION_TEST') ||
        !const bool.hasEnvironment('API_URL'),
  );
}
