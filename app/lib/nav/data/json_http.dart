import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/version.dart';
import 'routing_service.dart';

/// JSON requests to a public web service, with the app's name and a timeout. Every failure
/// becomes a [RoutingException] that starts with what failed, such as "Routing".
class JsonHttp {
  JsonHttp(this._client);

  final http.Client _client;
  static const _headers = {'User-Agent': 'OpenHalo/$appVersion (community SmartHalo app)'};
  static const _timeout = Duration(seconds: 20);

  Future<Map<String, dynamic>> get(Uri uri, String what) =>
      _json(() => _client.get(uri, headers: _headers), what);

  Future<Map<String, dynamic>> post(Uri uri, Map<String, dynamic> body, String what) => _json(
    () => _client.post(
      uri,
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    ),
    what,
  );

  Future<Map<String, dynamic>> _json(Future<http.Response> Function() request, String what) async {
    final http.Response response;
    try {
      response = await request().timeout(_timeout);
    } on Object {
      throw RoutingException(
        '$what failed: no answer from the server. Check the internet connection.',
        offline: true,
      );
    }
    Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      json = null;
    }
    if (json is Map<String, dynamic>) {
      // Valhalla explains refusals, such as "No path could be found", in the body.
      if (json['error'] is String) throw RoutingException('$what failed: ${json['error']}');
      if (response.statusCode == 200) return json;
    }
    throw RoutingException('$what failed: the server answered ${response.statusCode}.');
  }
}
