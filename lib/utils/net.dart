import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class OfflineException implements Exception {
  final String message;
  OfflineException([this.message = 'No internet connection']);
  @override
  String toString() => message;
}

class ApiException implements Exception {
  final int status;
  final String message;
  ApiException(this.status, this.message);
  @override
  String toString() => message;
}

class SessionExpiredException implements Exception {}

/// Runs an HTTP call and converts network failures into OfflineException.
Future<http.Response> guarded(Future<http.Response> Function() call) async {
  try {
    return await call().timeout(const Duration(seconds: 20));
  } on SocketException {
    throw OfflineException();
  } on TimeoutException {
    throw OfflineException('Connection timed out');
  } on http.ClientException {
    throw OfflineException();
  }
}

/// Global toast (SnackBar) helper - used for asynchronous feedback.
final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();
void toast(String msg) {
  messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
}
