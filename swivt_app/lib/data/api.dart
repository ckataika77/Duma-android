import 'dart:convert';
import 'dart:io';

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
/// customer's access [token]. An empty reply gives an empty map.
Future<Map<String, dynamic>> apiSend(
  String method,
  String path, {
  Map<String, String>? query,
  Map<String, dynamic>? body,
  String? token,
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

/// What to tell the customer when a request fails.
String apiErrorText(Object error) => error is ApiException
    ? error.message
    : 'Can\'t reach DumaBuy. Check your connection and try again';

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
