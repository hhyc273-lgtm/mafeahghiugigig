import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class MafiaApi {
  static const baseUrl = 'https://mafia-game.mafia-game.workers.dev';

  static Future<Map<String, String>> _headers() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('تعذر تحديد حساب اللاعب.');
    final token = await user.getIdToken(true);
    if (token == null || token.isEmpty) {
      throw Exception('تعذر الحصول على رمز الدخول من Firebase.');
    }
    return {
      'Authorization': 'Bearer ' + token,
      'Content-Type': 'application/json',
    };
  }

  static Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final headers = await _headers();
    final uri = Uri.parse(baseUrl + path);
    late http.Response response;

    if (method == 'GET') {
      response = await http.get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } else {
      response = await http.post(
        uri,
        headers: headers,
        body: jsonEncode(body ?? {}),
      ).timeout(const Duration(seconds: 20));
    }

    dynamic decoded;
    try {
      decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    } catch (_) {
      throw Exception('استجابة غير مفهومة من الخادم (' +
          response.statusCode.toString() + ').');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['error']?.toString() : null;
      throw Exception(message ?? 'حدث خطأ في الاتصال بالخادم.');
    }
    return decoded;
  }

  static Future<Map<String, dynamic>> createRoom(String nickname) async {
    final result = await _request(
      'POST',
      '/api/rooms/create',
      body: {'nickname': nickname},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  static Future<Map<String, dynamic>> joinRoom(
    String code,
    String nickname,
  ) async {
    final result = await _request(
      'POST',
      '/api/rooms/join',
      body: {'code': code, 'nickname': nickname},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  static Future<List<dynamic>> listRooms() async {
    final result = await _request('GET', '/api/rooms');
    return List<dynamic>.from(result as List);
  }

  static Future<void> action(
    String code,
    String action, {
    String? targetId,
  }) async {
    await _request(
      'POST',
      '/api/rooms/' + code + '/action',
      body: {
        'action': action,
        if (targetId != null) 'targetId': targetId,
      },
    );
  }

  static Future<WebSocketChannel> connect(String code) async {
    final headers = await _headers();
    final wsBase = baseUrl.replaceFirst('https://', 'wss://');
    final uri = Uri.parse(wsBase + '/api/rooms/' + code + '/ws');
    return IOWebSocketChannel.connect(uri, headers: headers);
  }
}