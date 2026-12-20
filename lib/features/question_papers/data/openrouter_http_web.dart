import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'openrouter_http.dart';

@JS('fetch')
external JSPromise<_JsResponse> _jsFetch(String url, JSObject init);

@JS('Headers')
extension type _JsHeaders._(JSObject _) implements JSObject {
  external factory _JsHeaders();
  external void set(String name, String value);
}

extension type _JsResponse._(JSObject _) implements JSObject {
  external int get status;
  external JSPromise<JSString> text();
}

class OpenRouterHttpPlatform {
  OpenRouterHttpPlatform._();

  static Future<OpenRouterHttpResponse> getJson({
    required Uri url,
    required Map<String, String> headers,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final jsHeaders = _JsHeaders();
    headers.forEach((k, v) => jsHeaders.set(k, v));

    final init = JSObject();
    init.setProperty('method'.toJS, 'GET'.toJS);
    init.setProperty('headers'.toJS, jsHeaders);

    final response = await _jsFetch(url.toString(), init).toDart.timeout(timeout);
    final text = await response.text().toDart.timeout(timeout);
    return OpenRouterHttpResponse(
      statusCode: response.status,
      body: text.toDart,
    );
  }

  static Future<OpenRouterHttpResponse> postJson({
    required Uri url,
    required Map<String, String> headers,
    required String body,
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final jsHeaders = _JsHeaders();
    headers.forEach((k, v) => jsHeaders.set(k, v));

    final init = JSObject();
    init.setProperty('method'.toJS, 'POST'.toJS);
    init.setProperty('headers'.toJS, jsHeaders);
    init.setProperty('body'.toJS, body.toJS);

    final response = await _jsFetch(url.toString(), init).toDart.timeout(timeout);
    final text = await response.text().toDart.timeout(timeout);
    return OpenRouterHttpResponse(
      statusCode: response.status,
      body: text.toDart,
    );
  }
}
