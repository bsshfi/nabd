import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

/// خطأ من السيرفر بنفس شكل الويب: {error, status, ...}
class ApiErr implements Exception {
  final Map<String, dynamic> j;
  ApiErr(this.j);
  String? get error => j['error']?.toString();
  int get status => (j['status'] as int?) ?? 0;
  bool get network => error == 'network';
  @override
  String toString() => 'ApiErr($j)';
}

class Api {
  static String? token;
  static final _c = http.Client();

  /// body == null و raw == null ← GET. raw: نص مشفّر (رفع رسالة)
  static Future<dynamic> call(String path, {Object? body, String? raw, bool text = false, Duration? timeout}) async {
    final u = Uri.parse(Config.api + path);
    final h = <String, String>{if (token != null) 'Authorization': 'Bearer $token'};
    http.Response r;
    try {
      final to = timeout ?? Duration(seconds: raw != null ? 60 : 12);
      if (raw != null) {
        r = await _c.post(u, headers: {...h, 'Content-Type': 'text/plain'}, body: raw).timeout(to);
      } else if (body != null) {
        r = await _c.post(u, headers: {...h, 'Content-Type': 'application/json'}, body: jsonEncode(body)).timeout(to);
      } else {
        r = await _c.get(u, headers: h).timeout(to);
      }
    } catch (_) {
      throw ApiErr({'error': 'network'});
    }
    if (text) {
      if (r.statusCode >= 300) throw ApiErr({'status': r.statusCode});
      return r.body;
    }
    Map<String, dynamic> j;
    try {
      final d = jsonDecode(utf8.decode(r.bodyBytes));
      j = d is Map ? Map<String, dynamic>.from(d) : {'data': d};
    } catch (_) {
      j = {};
    }
    if (r.statusCode >= 300) {
      j['status'] = r.statusCode;
      throw ApiErr(j);
    }
    return j;
  }

  static Future<Map<String, dynamic>> post(String path, Object body) async => Map<String, dynamic>.from(await call(path, body: body) as Map);
  static Future<Map<String, dynamic>> get(String path) async => Map<String, dynamic>.from(await call(path) as Map);
}
