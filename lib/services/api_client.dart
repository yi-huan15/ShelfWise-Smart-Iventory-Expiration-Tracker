import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../utils/net.dart';
import '../config.dart';
import 'auth_service.dart';

/// Thin REST client for Supabase (PostgREST + Storage).
/// Adds the JWT, refreshes it on 401, and maps errors to typed exceptions.
class ApiClient {
  ApiClient(this.auth);
  final AuthService auth;
  VoidCallback? onSessionExpired;
  final _client = http.Client();

  Future<http.Response> send(
    String method,
    String path, {
    Object? json,
    List<int>? bytes,
    String? contentType,
    Map<String, String>? headers,
  }) async {
    String token;
    try {
      token = await auth.validAccessToken();
    } on SessionExpiredException {
      onSessionExpired?.call();
      rethrow;
    }
    var res = await _once(method, path, token, json, bytes, contentType, headers);
    if (res.statusCode == 401) {
      final ok = await auth.refresh();
      if (!ok) {
        onSessionExpired?.call();
        throw SessionExpiredException();
      }
      res = await _once(method, path, auth.session!.accessToken, json, bytes, contentType, headers);
    }
    if (res.statusCode >= 400) {
      String msg = 'Request failed (${res.statusCode})';
      try {
        final j = jsonDecode(res.body);
        msg = (j['message'] ?? j['error'] ?? msg).toString();
      } catch (_) {}
      throw ApiException(res.statusCode, msg);
    }
    return res;
  }

  Future<http.Response> _once(String method, String path, String token, Object? json,
      List<int>? bytes, String? contentType, Map<String, String>? headers) {
    return guarded(() async {
      final req = http.Request(method, Uri.parse('${AppConfig.supabaseUrl}$path'));
      req.headers.addAll({
        'apikey': AppConfig.anonKey,
        'Authorization': 'Bearer $token',
        'Content-Type': contentType ?? 'application/json',
        ...?headers,
      });
      if (bytes != null) {
        req.bodyBytes = bytes;
      } else if (json != null) {
        req.body = jsonEncode(json);
      }
      return http.Response.fromStream(await _client.send(req));
    });
  }

  Future<dynamic> getJson(String path) async => jsonDecode((await send('GET', path)).body);
}
