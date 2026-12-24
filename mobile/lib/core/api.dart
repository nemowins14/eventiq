// All communication with the FastAPI back end goes through this file.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// JSON data from the server, for example one event.
typedef Json = Map<String, dynamic>;

/// An error with a message that can be shown to the user.
class ApiException implements Exception {
  final String message;
  final int status;
  ApiException(this.message, this.status);

  @override
  String toString() => message;
}

/// The address of the online server. It is empty when the app runs on your own computer.
/// The published app is built with: --dart-define=SERVER=https://...
const onlineServer = String.fromEnvironment('SERVER');
const isOnlineVersion = onlineServer != '';

class EventApi {
  EventApi._();
  static final EventApi instance = EventApi._();

  String baseUrl = defaultAddress();
  String? token;
  Json? user;

  /// Called when the server no longer accepts this session, for example after blocking.
  void Function(String message)? onSessionEnd;

  /// One client for all requests keeps the connection open, which is much faster.
  final client = http.Client();

  /// The last answers, so a page can show them at once while it loads new ones.
  final cache = <String, dynamic>{};

  /// The Android emulator uses 10.0.2.2 to reach the computer it runs on.
  static String defaultAddress() {
    if (isOnlineVersion) return onlineServer;
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return android ? 'http://10.0.2.2:8000' : 'http://127.0.0.1:8000';
  }

  /// The free online server sleeps when nobody uses it and needs a minute to wake up.
  static const waitingTime = Duration(seconds: isOnlineVersion ? 90 : 15);

  // ---------------------------------------------------------------- requests

  Future<dynamic> get(String path) => send('GET', path);
  Future<dynamic> post(String path, [Json? body]) => send('POST', path, body);
  Future<dynamic> patch(String path, Json body) => send('PATCH', path, body);

  Future<List<Json>> getList(String path) async => List<Json>.from(await get(path) as List);

  Future<dynamic> send(String method, String path, [Json? body]) async {
    try {
      final request = http.Request(method, Uri.parse('$baseUrl$path'));
      request.headers['Content-Type'] = 'application/json';
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      if (body != null) request.body = jsonEncode(body);

      final response = await http.Response.fromStream(
        await client.send(request).timeout(waitingTime),
      );
      final data = jsonDecode(utf8.decode(response.bodyBytes));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        // The server explains the problem in "detail".
        final message = errorText(data);
        if (response.statusCode == 401 && token != null) {
          await logout();
          onSessionEnd?.call(message);
        }
        throw ApiException(message, response.statusCode);
      }
      return data;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('Connection timed out. Check the server address.', 0);
    } on FormatException {
      throw ApiException('This address is not an EventIQ server.', 0);
    } catch (_) {
      throw ApiException('Cannot reach backend. Check the Wi-Fi and the server address.', 0);
    }
  }

  /// "detail" is a text, or a list when the server refuses a form field.
  String errorText(dynamic data) {
    final detail = data is Map ? data['detail'] : null;
    if (detail is List && detail.isNotEmpty) {
      final field = (detail.first['loc'] as List).last;
      return '$field: ${detail.first['msg']}';
    }
    return detail?.toString() ?? 'Server error';
  }

  // ---------------------------------------------------------------- session

  Future<void> login(String email, String password) async {
    await saveSession(await post('/auth/login', {'email': email, 'password': password}));
  }

  Future<void> signUp(String name, String email, String password) async {
    await saveSession(
      await post('/auth/register', {'name': name, 'email': email, 'password': password}),
    );
  }

  Future<void> saveSession(dynamic data) async {
    cache.clear();
    token = data['token'];
    user = data['user'];
    final storage = await SharedPreferences.getInstance();
    await storage.setString('token', token!);
    await storage.setString('user', jsonEncode(user));
  }

  Future<void> logout() async {
    token = null;
    user = null;
    cache.clear();
    final storage = await SharedPreferences.getInstance();
    await storage.remove('token');
    await storage.remove('user');
  }

  /// Read the session that was saved when the app was last used.
  Future<void> load() async {
    final storage = await SharedPreferences.getInstance();
    if (!isOnlineVersion) baseUrl = storage.getString('server') ?? baseUrl;
    final savedUser = storage.getString('user');
    if (savedUser != null) {
      token = storage.getString('token');
      user = jsonDecode(savedUser);
    }
  }

  /// Check the saved session and get the latest role of the user.
  /// Without a session this only wakes up the server, so the login is faster.
  Future<void> validateSession() async {
    try {
      if (token == null) {
        await get('/health');
      } else {
        user = await get('/auth/me');
      }
    } on ApiException {
      // No connection, or the session has ended (see onSessionEnd).
    }
  }

  // ---------------------------------------------------------------- server address

  /// Test the address first, and save it only if an EventIQ server answers.
  Future<void> changeServer(String address) async {
    final previous = baseUrl;
    baseUrl = address.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      final health = await get('/health');
      if (health is! Map || health['service'] != 'eventiq') {
        throw ApiException('This address is not an EventIQ server.', 0);
      }
      final storage = await SharedPreferences.getInstance();
      await storage.setString('server', baseUrl);
    } catch (_) {
      baseUrl = previous;
      rethrow;
    }
  }
}
