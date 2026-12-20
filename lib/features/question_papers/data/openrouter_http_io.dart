import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'openrouter_http.dart';

class OpenRouterHttpPlatform {
  OpenRouterHttpPlatform._();

  static Future<OpenRouterHttpResponse> getJson({
    required Uri url,
    required Map<String, String> headers,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.getUrl(url).timeout(timeout);
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(timeout);
      final respBody =
          await response.transform(utf8.decoder).join().timeout(timeout);
      return OpenRouterHttpResponse(
        statusCode: response.statusCode,
        body: respBody,
      );
    } on TimeoutException {
      throw Exception('OpenRouter request timed out.');
    } on SocketException catch (e) {
      throw Exception('Network error reaching OpenRouter: ${e.message}');
    } finally {
      client.close(force: true);
    }
  }

  static Future<OpenRouterHttpResponse> postJson({
    required Uri url,
    required Map<String, String> headers,
    required String body,
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.postUrl(url).timeout(timeout);
      headers.forEach(request.headers.set);
      final encoded = utf8.encode(body);
      request.contentLength = encoded.length;
      request.add(encoded);

      final response = await request.close().timeout(timeout);
      final respBody =
          await response.transform(utf8.decoder).join().timeout(timeout);
      return OpenRouterHttpResponse(
        statusCode: response.statusCode,
        body: respBody,
      );
    } on TimeoutException {
      throw Exception('OpenRouter request timed out. Try lowering concurrency or retrying.');
    } on SocketException catch (e) {
      throw Exception('Network error reaching OpenRouter: ${e.message}');
    } finally {
      client.close(force: true);
    }
  }
}
