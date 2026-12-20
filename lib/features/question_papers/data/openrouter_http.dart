import 'openrouter_http_io.dart'
    if (dart.library.js_interop) 'openrouter_http_web.dart' as impl;

class OpenRouterHttpResponse {
  const OpenRouterHttpResponse({
    required this.statusCode,
    required this.body,
  });

  final int statusCode;
  final String body;
}

class OpenRouterHttp {
  OpenRouterHttp._();

  static Future<OpenRouterHttpResponse> getJson({
    required Uri url,
    required Map<String, String> headers,
    Duration timeout = const Duration(seconds: 20),
  }) {
    return impl.OpenRouterHttpPlatform.getJson(
      url: url,
      headers: headers,
      timeout: timeout,
    );
  }

  static Future<OpenRouterHttpResponse> postJson({
    required Uri url,
    required Map<String, String> headers,
    required String body,
    Duration timeout = const Duration(seconds: 90),
  }) {
    return impl.OpenRouterHttpPlatform.postJson(
      url: url,
      headers: headers,
      body: body,
      timeout: timeout,
    );
  }
}
