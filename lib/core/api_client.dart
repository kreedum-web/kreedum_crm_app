import 'package:dio/dio.dart';

import 'config.dart';
import 'session_storage.dart';

/// An error from the backend, with a message that's safe to show to the user.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Talks to the backend. Every screen uses this, never Dio directly.
///
/// It automatically:
///  - adds the login token to every request
///  - turns backend errors into ApiException with the backend's message
///  - calls [onSessionExpired] when the server says the login is no longer valid
///    (expired, blocked, password reset), so the app returns to the login screen
class ApiClient {
  ApiClient._() {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await SessionStorage.token();
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      },
    ));
  }

  static final ApiClient instance = ApiClient._();

  final Dio _dio = Dio(BaseOptions(
    baseUrl: AppConfig.apiUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
    headers: {'Content-Type': 'application/json'},
  ));

  /// Set by AuthProvider. Called on 401 (and 403 "blocked") from the server.
  void Function(String message)? onSessionExpired;

  /// Set by AuthProvider. Called when the server says the app is night-locked (423).
  void Function(Map<String, dynamic> lock)? onNightLock;

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get(path, queryParameters: query));

  Future<Map<String, dynamic>> post(String path, [Object? body]) =>
      _send(() => _dio.post(path, data: body));

  Future<Map<String, dynamic>> put(String path, [Object? body]) =>
      _send(() => _dio.put(path, data: body));

  Future<Map<String, dynamic>> patch(String path, [Object? body]) =>
      _send(() => _dio.patch(path, data: body));

  Future<Map<String, dynamic>> delete(String path) => _send(() => _dio.delete(path));

  Future<Map<String, dynamic>> _send(Future<Response> Function() request) async {
    try {
      final res = await request();
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  ApiException _toApiException(DioException e) {
    final res = e.response;
    if (res == null) {
      // No answer at all: wrong address, server off, or no internet.
      return ApiException(
        'Cannot reach the server. Check your internet connection and try again.',
      );
    }
    final data = res.data;
    final message = (data is Map && data['message'] is String)
        ? data['message'] as String
        : 'Something went wrong (${res.statusCode}).';

    final isLoginRequest = e.requestOptions.path.contains('/auth/login');
    final blocked = res.statusCode == 403 && message.toLowerCase().contains('blocked');
    if (!isLoginRequest && (res.statusCode == 401 || blocked)) {
      onSessionExpired?.call(message);
    }
    if (res.statusCode == 423 && data is Map && data['details'] is Map && (data['details'] as Map)['code'] == 'NIGHT_LOCK') {
      onNightLock?.call(Map<String, dynamic>.from((data['details'] as Map)['lock'] as Map));
    }
    return ApiException(message, statusCode: res.statusCode);
  }
}
