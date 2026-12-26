import 'dart:async';
import 'dart:convert';
import 'dart:io';

class ApiException implements Exception {
  final int statusCode;
  final String message;

  const ApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

class BackendApi {
  BackendApi({this.host = '127.0.0.1', this.port = 8765, this.instance});

  final String host;
  final int port;
  final String? instance;

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5);

  String get baseUrl => 'http://$host:$port';

  void close() => _client.close(force: true);

  Future<Map<String, dynamic>> getInfo() => getJson('/api/info');

  Future<Map<String, dynamic>> getState() => getJson('/api/state');

  Future<Map<String, dynamic>> getExample(String id) =>
      getJson('/api/examples/$id');

  Future<Map<String, dynamic>> compileProject(Map<String, String> files) =>
      postJson('/api/compile', {'files': files});

  Future<Map<String, dynamic>> compile(String source) =>
      postJson('/api/compile', {'source': source, 'language': 'c'});

  Future<Map<String, dynamic>> loadFirmware(String hex, String name) =>
      postJson('/api/firmware', {'hex': hex, 'name': name});

  Future<Map<String, dynamic>> control(String action) =>
      postJson('/api/control', {'action': action});

  Future<Map<String, dynamic>> getExerciseSource(String id) {
    final encodedId = Uri.encodeComponent(id);
    return getJson('/api/erts/$encodedId/source');
  }

  Future<Map<String, dynamic>> runExercise(
    String id, {
    String? source,
    Map<String, String>? files,
  }) =>
      postJson('/api/erts/run', {'id': id, 'source': ?source, 'files': ?files});

  Future<Map<String, dynamic>> cancelExercise(String id) =>
      postJson('/api/erts/cancel', {'id': id});

  Future<Map<String, dynamic>> uartReceive(String text, {int port = 1}) =>
      postJson('/api/uart/receive', {
        'text': text,
        if (port != 1) 'port': port,
      });
  Future<Map<String, dynamic>> uartDrainTransmit({int port = 1}) =>
      postJson('/api/uart/transmit/read', {if (port != 1) 'port': port});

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
      final HttpClientRequest request = await _client.openUrl(method, uri);
      request.headers.contentType = ContentType.json;

      if (body != null) {
        request.write(jsonEncode(body));
      }

      final HttpClientResponse response = await request.close();
      if (instance != null &&
          response.headers.value('X-LPC-Desktop-Instance') != instance) {
        unawaited(response.listen(null).cancel());
        throw const ApiException(0, 'Response came from a different backend.');
      }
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
    } on HttpException catch (error) {
      throw ApiException(0, 'Backend connection closed: ${error.message}');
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
      return 'Backend request failed.';
    }

    return 'Backend request failed.';
  }
}
