import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/splash_screen.dart';

class ApiException implements Exception {
  final int status;
  final String message;
  final String? detail; // raw server text, e.g. ACCOUNT_PENDING
  ApiException(this.status, this.message, [this.detail]);

  @override
  String toString() => message;
}

// Server errors arrive in Arabic. Only these codes are translated here, because the app also branches on them.
const _accountErrors = <String, String>{
  'ACCOUNT_PENDING': 'حسابك قيد المراجعة من الإدارة',
  'ACCOUNT_REJECTED': 'عذراً، تم رفض طلب التوثيق',
  'ACCOUNT_DISABLED': 'تم إيقاف هذا الحساب',
  'ACCOUNT_EMAIL_UNVERIFIED': 'أكّد بريد المنشأة أولاً',
};

/// One place for every call to the backend. Keeps the token and the server address.
class Api {
  Api._();
  static final instance = Api._();

  final navigatorKey = GlobalKey<NavigatorState>();
  late String baseUrl;
  String? token;
  Map<String, dynamic>? user;

  static String get defaultServer {
    const fromBuild = String.fromEnvironment('API_URL');
    if (fromBuild.isNotEmpty) return fromBuild;
    // the Android emulator reaches the PC through 10.0.2.2
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8000';
    return 'http://localhost:8000';
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString('server') ?? defaultServer;
    token = prefs.getString('token');
    final savedUser = prefs.getString('user');
    user = savedUser == null ? null : jsonDecode(savedUser);
  }

  Future<void> saveServer(String url) async {
    // drop trailing slashes, because paths are joined as '$baseUrl/api/v1...'
    baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server', baseUrl);
  }

  Future<void> saveLogin(Map<String, dynamic> response) async {
    token = response['access_token'];
    user = Map<String, dynamic>.from(response['user']);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token!);
    await prefs.setString('user', jsonEncode(user));
  }

  Future<void> logout() async {
    token = null;
    user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('user');
  }

  String fileUrl(String path) => '$baseUrl$path';

  Future<dynamic> get(String path, {Map<String, String>? query}) => _send('GET', path, query: query);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body);
  Future<dynamic> patch(String path, Object body) => _send('PATCH', path, body: body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, String>? query}) async {
    final uri = Uri.parse('$baseUrl/api/v1$path').replace(queryParameters: query);
    final request = http.Request(method, uri);
    request.headers['Content-Type'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);

    http.Response response;
    try {
      final streamed = await request.send().timeout(const Duration(seconds: 30));
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw ApiException(0, 'انتهت مهلة الاتصال بالخادم');
    } catch (_) {
      throw ApiException(0, 'تعذّر الاتصال بالخادم. اضغط مطولاً على اسم التطبيق في الشاشة الأولى لتغيير عنوانه');
    }

    final text = utf8.decode(response.bodyBytes);
    dynamic data;
    try {
      data = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      // a crashed server answers with plain text, not JSON
      throw ApiException(response.statusCode, 'خطأ في الخادم، حاول مرة أخرى');
    }
    if (response.statusCode < 400) return data;

    // session ended: go back to the start screen (a wrong password on the sign-in screens is not that)
    if (response.statusCode == 401 && token != null && !path.startsWith('/auth/')) {
      await logout();
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const SplashScreen()),
        (_) => false,
      );
    }

    final detail = data is Map ? data['detail'] : null;
    if (detail is String) {
      throw ApiException(response.statusCode, _accountErrors[detail] ?? detail, detail);
    }
    // FastAPI validation errors come as a list; name the first bad field
    if (detail is List && detail.isNotEmpty && detail.first is Map) {
      final field = (detail.first['loc'] as List?)?.last;
      throw ApiException(response.statusCode, 'تأكد من صحة الحقل: $field');
    }
    throw ApiException(response.statusCode, 'تأكد من صحة البيانات المدخلة');
  }
}
