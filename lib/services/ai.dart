import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// An error whose message is safe and friendly to show to the user.
class AiException implements Exception {
  AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Single OpenAI-compatible client (no streaming). Never logs keys or content.
class AiService {
  static const _timeout = Duration(seconds: 30);

  Future<String> complete({
    required String baseUrl,
    required String apiKey,
    required String model,
    required List<Map<String, String>> messages,
  }) async {
    final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) throw AiException('Set a base URL in Settings.');
    if (apiKey.trim().isEmpty) throw AiException('Add your API key in Settings first.');
    if (model.trim().isEmpty) throw AiException('Choose a model name in Settings first.');
    final uri = Uri.tryParse('$base/chat/completions');
    if (uri == null || !uri.hasScheme) throw AiException('The base URL looks invalid.');

    try {
      final res = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${apiKey.trim()}',
            },
            body: jsonEncode({'model': model.trim(), 'messages': messages}),
          )
          .timeout(_timeout);

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AiException(_httpMessage(res.statusCode, res.bodyBytes));
      }
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      final choices = data is Map ? data['choices'] : null;
      if (choices is List && choices.isNotEmpty) {
        final msg = (choices.first as Map)['message'];
        final content = msg is Map ? msg['content'] : null;
        if (content is String && content.trim().isNotEmpty) return content.trim();
      }
      throw AiException('The model returned an empty reply. Try again or pick another model.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('The request timed out after 30 seconds. Check your connection and retry.');
    } on TlsException {
      throw _tls();
    } on SocketException {
      throw AiException('No internet connection (or the server cannot be reached).');
    } on http.ClientException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('handshake') || m.contains('certificate') || m.contains('tls')) throw _tls();
      if (m.contains('socket') || m.contains('host lookup')) {
        throw AiException('No internet connection (or the server cannot be reached).');
      }
      throw AiException('Network error. Please try again.');
    } on FormatException {
      throw AiException('The server sent an unexpected reply. Check the base URL.');
    }
  }

  AiException _tls() => AiException(
      'Secure connection failed (TLS/certificate error). On older Android versions this can '
      'happen if the phone is missing newer root certificates or its date/time is wrong. '
      'Check the date and time, update Android/Play services, or try another provider.');

  String _httpMessage(int code, List<int> body) {
    var detail = '';
    try {
      final j = jsonDecode(utf8.decode(body));
      if (j is Map && j['error'] is Map && (j['error'] as Map)['message'] is String) {
        detail = (j['error'] as Map)['message'] as String;
      } else if (j is List && j.isNotEmpty && j.first is Map) {
        final e = (j.first as Map)['error'];
        if (e is Map && e['message'] is String) detail = e['message'] as String;
      }
    } catch (_) {}
    if (detail.length > 200) detail = '${detail.substring(0, 200)}…';
    switch (code) {
      case 400:
        return 'The provider rejected the request (400). ${detail.isEmpty ? 'Check the model name.' : detail}';
      case 401:
      case 403:
        return 'The API key was rejected ($code). Check the key and provider in Settings.';
      case 404:
        return 'Not found (404). ${detail.isEmpty ? 'Check the base URL and the model name.' : detail}';
      case 429:
        return 'Rate limit reached (429). Wait a moment and retry.';
      default:
        if (code >= 500) return 'The provider is having problems ($code). Try again shortly.';
        return 'Request failed ($code). $detail'.trim();
    }
  }
}
