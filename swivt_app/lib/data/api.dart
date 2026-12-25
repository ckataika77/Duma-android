import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint;

/// Where the Duma API lives: the server on this computer, for now. A phone on
/// USB reaches it after `adb reverse tcp:8000 tcp:8000`. A build for real users
/// must name the hosted one with `--dart-define=API_URL=https://…`.
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://localhost:8000',
);

class ApiException implements Exception {
  const ApiException(
    this.status,
    this.message, [
    this.code = '',
    this.reason = '',
  ]);

  /// Reads the API's `{message, code, errors?, reason?}` reply. A validation
  /// failure gives its first field error, which is the part a customer can act
  /// on. Errors about cart lines aren't text, so the message stands for them.
  factory ApiException.fromBody(int status, String body) {
    try {
      final j = jsonDecode(body) as Map<String, dynamic>;
      final code = j['code'] as String? ?? '';
      final errors = j['errors'];
      final first = errors is Map && errors.isNotEmpty
          ? errors.values.first
          : null;
      final problem = first is List ? first.firstOrNull : null;
      return ApiException(
        status,
        problem is String ? problem : j['message'] as String,
        code,
        j['reason'] as String? ?? '',
      );
    } catch (_) {
      return ApiException(status, 'Something went wrong. Please try again');
    }
  }

  final int status;
  final String message;

  /// The API's name for the reason, such as `invalid_code`.
  final String code;

  /// Why a branch isn't taking orders, such as `closed`. Empty otherwise.
  final String reason;

  /// The same refusal, in the words [say] has for it.
  ApiException withText(String Function(ApiException) say) =>
      ApiException(status, say(this), code, reason);

  /// Another account already has the number or email that was sent.
  bool get contactTaken =>
      status == 422 && message.contains('already been taken');

  @override
  String toString() => 'ApiException($status): $message';
}

/// Reads `/api/v1/[path]`. Throws [ApiException] for an error reply, and the
/// usual IO or timeout exceptions when the server can't be reached.
Future<Map<String, dynamic>> apiGet(
  String path, [
  Map<String, String>? query,
]) => apiSend('GET', path, query: query);

/// Like [apiGet] for any method, with an optional JSON [body] and the
/// customer's access [token]. An empty reply gives an empty map. The API does
/// something only once for the same [key], however often it is asked.
Future<Map<String, dynamic>> apiSend(
  String method,
  String path, {
  Map<String, String>? query,
  Map<String, dynamic>? body,
  String? token,
  String? key,
}) async {
  // Home asks for every menu at once, and a development server answers them
  // one at a time, so the last can wait well over ten seconds.
  const limit = Duration(seconds: 30);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final uri = Uri.parse(
      '$apiUrl/api/v1/$path',
    ).replace(queryParameters: query);
    final request = await client.openUrl(method, uri);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (key != null) request.headers.set('Idempotency-Key', key);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(body)));
    }
    final response = await request.close().timeout(limit);
    final text = await response.transform(utf8.decoder).join().timeout(limit);
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw ApiException.fromBody(response.statusCode, text);
    }
    return text.isEmpty ? {} : jsonDecode(text) as Map<String, dynamic>;
  } finally {
    client.close(force: true);
  }
}

/// Asks for something that must not happen twice, such as an order. Asking
/// again for the same thing after no answer came uses the same key, so the API
/// knows it is the same request.
class Attempt {
  String _asked = '';
  String? _key;

  Future<T> send<T>(Object request, Future<T> Function(String key) post) async {
    final asked = jsonEncode(request);
    if (asked != _asked) _key = null;
    _asked = asked;
    final random = Random.secure();
    final key = _key ??= [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    try {
      final reply = await post(key);
      _key = null;
      return reply;
    } catch (e) {
      // Refused, so it wasn't done. Without an answer it may have been.
      if (e is ApiException && e.status >= 400 && e.status < 500) {
        _key = null;
        rethrow;
      }
      throw ApiException(
        e is ApiException ? e.status : 0,
        'We didn’t get an answer, so we don’t know if it went through. '
        'Try again: it won’t be done twice',
      );
    }
  }
}

/// What to tell the customer when a request fails.
String apiErrorText(Object error) {
  if (error is ApiException) return error.message;
  if (error is IOException || error is TimeoutException) {
    return 'Can\'t reach DumaBuy. Check your connection and try again';
  }
  debugPrint('Unexpected error: $error');
  return 'Something went wrong. Please try again';
}

/// A development server names itself `localhost` in picture links, which a
/// phone can't always reach; those are pointed at [apiUrl] instead.
String? apiImage(String? url) {
  if (url == null) return null;
  final uri = Uri.parse(url);
  if (uri.host != 'localhost' && uri.host != '127.0.0.1') return url;
  final base = Uri.parse(apiUrl);
  return uri
      .replace(scheme: base.scheme, host: base.host, port: base.port)
      .toString();
}
