import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

/// التخزين على الجهاز: kv (مثل NB.kv) + الرسائل (مثل NB.msgs) + الوسائط ملفات
/// الرسالة نفس سجل الويب بالضبط (Map) عشان النسخ الاحتياطي والتوافق، والوسائط بدل buf تنحفظ في ملف
class Store {
  static late SharedPreferences _p;
  static late Database _db;
  static late Directory _media;

  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    final dir = await getApplicationDocumentsDirectory();
    _media = Directory('${dir.path}/m');
    if (!_media.existsSync()) _media.createSync(recursive: true);
    _db = await openDatabase('${dir.path}/nabd.db', version: 1, onCreate: (d, _) async {
      await d.execute('CREATE TABLE msgs (id TEXT PRIMARY KEY, chat TEXT, t INTEGER, k TEXT, j TEXT)');
      await d.execute('CREATE INDEX ix_chat ON msgs (chat, t)');
    });
  }

  /* ---------- kv ---------- */
  static dynamic get(String k) {
    final s = _p.getString('kv:$k');
    return s == null ? null : jsonDecode(s);
  }

  static Future<void> set(String k, Object? v) => v == null ? _p.remove('kv:$k') : _p.setString('kv:$k', jsonEncode(v));
  static Future<void> del(String k) => _p.remove('kv:$k');
  static String? str(String k) => _p.getString(k);
  static Future<void> setStr(String k, String v) => _p.setString(k, v);
  static bool flag(String k) => _p.getBool(k) ?? false;
  static Future<void> setFlag(String k, bool v) => _p.setBool(k, v);
  static Future<void> wipeAll() async {
    await _p.clear();
    await _db.delete('msgs');
    if (_media.existsSync()) {
      for (final f in _media.listSync()) {
        f.deleteSync();
      }
    }
  }

  /* ---------- الرسائل ---------- */
  static Map<String, dynamic> _row(Map<String, Object?> r) => Map<String, dynamic>.from(jsonDecode(r['j'] as String) as Map);

  static Future<Map<String, dynamic>?> msg(String id) async {
    final r = await _db.query('msgs', where: 'id=?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : _row(r.first);
  }

  static Future<bool> has(String id) async => (await _db.query('msgs', columns: ['id'], where: 'id=?', whereArgs: [id], limit: 1)).isNotEmpty;

  static Future<void> put(Map<String, dynamic> m) => _db.insert('msgs', {'id': m['id'], 'chat': m['chat'], 't': m['t'], 'k': m['k'], 'j': jsonEncode(m)}, conflictAlgorithm: ConflictAlgorithm.replace);

  static Future<void> delMsg(String id) async {
    await _db.delete('msgs', where: 'id=?', whereArgs: [id]);
    final f = File('${_media.path}/$id');
    if (f.existsSync()) f.deleteSync();
  }

  /// رسائل محادثة (بدون التفاعلات والأحداث المخفية)
  static Future<List<Map<String, dynamic>>> chat(String chat) async {
    final r = await _db.query('msgs', where: "chat=? AND k NOT IN ('react','ev')", whereArgs: [chat], orderBy: 't');
    return r.map(_row).toList();
  }

  /// آخر رسالة في كل محادثة + عدد غير المقروء لشخص
  static Future<List<Map<String, dynamic>>> all({String? kind}) async {
    final r = kind == null ? await _db.query('msgs', orderBy: 't') : await _db.query('msgs', where: 'k=?', whereArgs: [kind], orderBy: 't');
    return r.map(_row).toList();
  }

  static Future<Map<String, dynamic>?> last(String chat) async {
    final r = await _db.query('msgs', where: "chat=? AND k NOT IN ('react','ev')", whereArgs: [chat], orderBy: 't DESC', limit: 1);
    return r.isEmpty ? null : _row(r.first);
  }

  static Future<List<Map<String, dynamic>>> since(String chat, int t) async {
    final r = await _db.query('msgs', where: "chat=? AND t>? AND k NOT IN ('react','ev')", whereArgs: [chat, t], orderBy: 't');
    return r.map(_row).toList();
  }

  /* ---------- الوسائط ---------- */
  static File mediaFile(String id) => File('${_media.path}/$id');
  static Future<void> saveMedia(String id, Uint8List b) => mediaFile(id).writeAsBytes(b, flush: true);
  static Future<Uint8List?> media(String id) async {
    final f = mediaFile(id);
    return f.existsSync() ? f.readAsBytes() : null;
  }
}
