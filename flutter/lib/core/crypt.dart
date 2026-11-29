import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// base64url بدون "=" (نفس NB.b64e / NB.b64d)
String b64e(List<int> b) => base64Url.encode(b).replaceAll('=', '');
Uint8List b64d(String s) {
  var t = s.replaceAll('-', '+').replaceAll('_', '/');
  while (t.length % 4 != 0) {
    t += '=';
  }
  return base64.decode(t);
}

final _rnd = Random.secure();
Uint8List randBytes(int n) => Uint8List.fromList(List.generate(n, (_) => _rnd.nextInt(256)));

const _alph = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
String rid([int n = 12]) => b64e(randBytes(n));

/// التشفير بمفتاح العائلة (AES-GCM) — متوافق بايت ببايت مع core.js
class Crypt {
  static final _gcm = AesGcm.with256bits();
  static SecretKey? _key;
  static String? _raw;

  static void setKey(String raw) {
    if (_raw == raw) return;
    _raw = raw;
    _key = SecretKey(b64d(raw));
  }

  static bool get ready => _key != null;

  /// بصمة قصيرة لنص (مفتاح كاش)
  static String hashStr(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(36);
  }

  static Future<String> enc(List<int> bytes) async {
    final iv = randBytes(12);
    final box = await _gcm.encrypt(bytes, secretKey: _key!, nonce: iv);
    return b64e([...iv, ...box.cipherText, ...box.mac.bytes]);
  }

  static Future<Uint8List> dec(String s) => decWith(_key!, s);

  static Future<Uint8List> decWith(SecretKey k, String s) async {
    final a = b64d(s);
    final box = SecretBox(a.sublist(12, a.length - 16), nonce: a.sublist(0, 12), mac: Mac(a.sublist(a.length - 16)));
    return Uint8List.fromList(await _gcm.decrypt(box, secretKey: k));
  }

  static Future<String> encJSON(Object o) => enc(utf8.encode(jsonEncode(o)));
  static Future<dynamic> decJSON(String s) async => jsonDecode(utf8.decode(await dec(s)));

  /* ---------- كود العائلة ---------- */
  static String normCode(String s) {
    s = s.replaceAllMapped(RegExp('[٠-٩]'), (m) => '${'٠١٢٣٤٥٦٧٨٩'.indexOf(m[0]!)}').toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (s.startsWith('NABD')) s = s.substring(4);
    return s.replaceAll('O', '0').replaceAll('I', '1');
  }

  static String newCode() {
    final a = randBytes(8);
    final s = a.map((b) => _alph[b % 32]).join();
    return 'NABD-${s.substring(0, 4)}-${s.substring(4)}';
  }

  static String prettyCode(String n) => 'NABD-${n.substring(0, 4)}-${n.substring(4, 8)}';

  static Future<String> sha256hex(String s) async {
    final h = await Sha256().hash(utf8.encode(s));
    return h.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static Future<SecretKey> codeKey(String norm, List<int> salt) =>
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 150000, bits: 256).deriveKey(secretKey: SecretKey(utf8.encode('nabd:$norm')), nonce: salt);

  static Future<String> unwrapKey(String code, String wrapped, String salt) async {
    final k = await codeKey(normCode(code), b64d(salt));
    return b64e(await decWith(k, wrapped));
  }

  static Future<Map<String, String>> wrapKey(String code, List<int> rawKey) async {
    final norm = normCode(code), salt = randBytes(16), iv = randBytes(12);
    final k = await codeKey(norm, salt);
    final box = await _gcm.encrypt(rawKey, secretKey: k, nonce: iv);
    return {'code_id': await sha256hex('nabd-code:$norm'), 'wrapped': b64e([...iv, ...box.cipherText, ...box.mac.bytes]), 'salt': b64e(salt)};
  }

  /* ---------- صيغة الرسالة: [طول الرأس ٤ بايت][رأس JSON][البيانات] ---------- */
  static Uint8List pack(Map head, List<int>? bytes) {
    final h = utf8.encode(jsonEncode(head));
    final out = Uint8List(4 + h.length + (bytes?.length ?? 0));
    ByteData.view(out.buffer).setUint32(0, h.length);
    out.setAll(4, h);
    if (bytes != null) out.setAll(4 + h.length, bytes);
    return out;
  }

  static (Map<String, dynamic>, Uint8List) unpack(Uint8List u8) {
    final n = ByteData.view(u8.buffer, u8.offsetInBytes).getUint32(0);
    return (Map<String, dynamic>.from(jsonDecode(utf8.decode(u8.sublist(4, 4 + n))) as Map), u8.sublist(4 + n));
  }
}
