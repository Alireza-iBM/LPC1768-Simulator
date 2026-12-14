
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Error raised for a non-success backend HTTP response.
class ApiException implements Exception {
  final int statusCode;
  final String message;

  const ApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

/// Thin JSON client for the existing Flask backend on loopback.
///
/// The backend is authoritative for all hardware state; this client never
/// simulates anything locally.
class BackendApi {
  BackendApi({this.host = '127.0.0.1', this.port = 8765});

  final String host;
  final int port;

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5);

  String get baseUrl => 'http://$host:$port';

  Future<Map<String, dynamic>> getInfo() => getJson('/api/info');

  Future<Map<String, dynamic>> getState() => getJson('/api/state');

  Future<Map<String, dynamic>> getExample(String id) =>
      getJson('/api/examples/$id');

  Future<Map<String, dynamic>> compile(String source) =>
      postJson('/api/compile', {'source': source, 'language': 'c'});

  Future<Map<String, dynamic>> loadFirmware(String hex, String name) =>
      postJson('/api/firmware', {'hex': hex, 'name': name});

  Future<Map<String, dynamic>> control(String action) =>
      postJson('/api/control', {'action': action});

  Future<Map<String, dynamic>> uartReceive(String text) =>
      postJson('/api/uart/receive', {'text': text});

  Future<Map<String, dynamic>> uartDrainTransmit() =>
      postJson('/api/uart/transmit/read', {});

  Future<Map<String, dynamic>> getJson(String path) async {
    return _request('GET', path, null);
  }

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    return _request('POST', path, body);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path,
    Map<String, dynamic>? body,
  ) async {
    try {
      final uri = Uri.parse('$baseUrl$path');
      final HttpClientRequest request = await _client.openUrl(
        method,
        uri,
      );

      request.headers.contentType = ContentType.json;

      if (body != null) {
        request.write(jsonEncode(body));
      }

      final HttpClientResponse response = await request.close();
      final String text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 10));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(response.statusCode, _errorText(text));
      }

      final decoded = jsonDecode(text);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      throw ApiException(
        response.statusCode,
        'Backend returned an unexpected JSON payload.',
      );
    } on TimeoutException {
      throw ApiException(0, 'Backend request timed out: $path');
    } on SocketException catch (error) {
      throw ApiException(0, 'Backend is unreachable: ${error.message}');
    } on FormatException {
      throw ApiException(0, 'Backend returned an invalid JSON response.');
    }
  }

  String _errorText(String text) {
    try {
      final decoded = jsonDecode(text);

      if (decoded is Map<String, dynamic> && decoded['error'] is String) {
        return decoded['error'] as String;
      }
    } on FormatException {
      // Fall through to the generic message below.
    }

    return 'Backend request failed.';
  }
}
