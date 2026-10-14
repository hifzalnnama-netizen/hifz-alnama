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

// Server messages shown to the user in Arabic
const _arabicErrors = <String, String>{
  'Wrong login details': 'بيانات الدخول غير صحيحة',
  'ACCOUNT_PENDING': 'حسابك قيد المراجعة من الإدارة',
  'ACCOUNT_REJECTED': 'عذراً، تم رفض طلب التوثيق',
  'ACCOUNT_DISABLED': 'تم إيقاف هذا الحساب',
  'Meal is no longer available': 'عذراً، الوجبة لم تعد متاحة',
  'Email already registered': 'البريد الإلكتروني مسجل مسبقاً',
  'Phone already registered': 'رقم الجوال مسجل مسبقاً',
  'Commercial register already registered': 'رقم السجل التجاري مسجل مسبقاً',
  'License number already registered': 'رقم الترخيص مسجل مسبقاً',
  'Please use your corporate email': 'يرجى استخدام البريد الإلكتروني الرسمي للمنشأة',
  'Wrong code': 'الرمز غير صحيح',
  'Code expired, request a new one': 'انتهت صلاحية الرمز، اطلب رمزاً جديداً',
  'No account with this phone, create one first': 'لا يوجد حساب بهذا الرقم، أنشئ حساباً أولاً',
  'Invalid or expired token': 'انتهت الجلسة، سجّل الدخول مرة أخرى',
  'Missing token': 'سجّل الدخول أولاً',
  'Not allowed for this account type': 'هذه العملية غير متاحة لنوع حسابك',
  'Expiry time must be at least 10 minutes from now': 'وقت الانتهاء يجب أن يكون بعد 10 دقائق على الأقل',
  'You already have open requests, finish them first': 'لديك طلبات مفتوحة، أكملها أولاً',
  'Only JPEG, PNG or WEBP images are accepted': 'الصورة يجب أن تكون JPEG أو PNG أو WEBP',
  'Image is larger than 5 MB': 'حجم الصورة أكبر من 5 ميجابايت',
  'You can rate after delivery': 'يمكنك التقييم بعد الاستلام',
  'Already rated': 'تم التقييم مسبقاً',
  'Google sign-in is not configured on the server': 'الدخول عبر Google غير مفعّل على الخادم بعد',
  'Apple sign-in is not configured on the server': 'الدخول عبر Apple غير مفعّل على الخادم بعد',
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

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, String>? query}) async {
    final uri = Uri.parse('$baseUrl/api/v1$path').replace(queryParameters: query);
    final request = http.Request(method, uri);
    request.headers['Content-Type'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);

    http.Response response;
    try {
      response = await http.Response.fromStream(await request.send().timeout(const Duration(seconds: 30)));
    } on TimeoutException {
      throw ApiException(0, 'انتهت مهلة الاتصال بالخادم');
    } catch (_) {
      throw ApiException(0, 'تعذّر الاتصال بالخادم. تأكد من عنوان الخادم في الإعدادات');
    }

    final text = utf8.decode(response.bodyBytes);
    final data = text.isEmpty ? null : jsonDecode(text);
    if (response.statusCode < 400) return data;

    // session ended: go back to the start screen
    if (response.statusCode == 401 && token != null) {
      await logout();
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const SplashScreen()),
        (_) => false,
      );
    }

    final detail = data is Map ? data['detail'] : null;
    if (detail is String) {
      throw ApiException(response.statusCode, _arabicErrors[detail] ?? detail, detail);
    }
    // FastAPI validation errors come as a list
    throw ApiException(response.statusCode, 'تأكد من صحة البيانات المدخلة');
  }
}
