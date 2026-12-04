// إحصائيات ومض آرك — عدّاد استخدام مجهول للتطبيقات الأصلية (نفس نظام wamd-stats.js في الويب).
// يرسل فقط: اسم التطبيق، معرّف عشوائي يولّده الجهاز، نوع النسخة (apk أو Google Play أو App Store)،
// نوع الجهاز، رقم الإصدار والبناء، وهل التطبيق مفتوح الآن. لا أسماء ولا موقع ولا أي محتوى.
// الاستخدام في main() بعد ensureInitialized:  WamdStats.start('siraj');
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WamdStats with WidgetsBindingObserver {
  WamdStats._(this.app);
  static const api = 'https://push-wamdarc.bsshfi.workers.dev/hit';
  static const hb = 30; // نبضة كل ٣٠ ثانية والتطبيق مفتوح
  /// نسخة المتجر تنبني بـ --dart-define=STORE=play
  static const _store = String.fromEnvironment('STORE');
  static WamdStats? _i;

  final String app;
  String _dev = '', _ver = '', _build = '';
  Timer? _timer;
  DateTime? _hiddenAt;
  bool _gone = false;

  static String get channel => Platform.isIOS ? 'ios' : (_store == 'play' ? 'play' : 'apk');

  static void start(String app) {
    if (_i != null) return;
    final s = _i = WamdStats._(app);
    WidgetsBinding.instance.addObserver(s);
    s._init();
  }

  Future<void> _init() async {
    try {
      final p = await SharedPreferences.getInstance();
      var d = p.getString('wamd-dev') ?? '';
      if (!RegExp(r'^[a-z0-9]{8,32}$').hasMatch(d)) {
        final r = Random.secure();
        d = List.generate(20, (_) => '0123456789abcdefghijklmnopqrstuvwxyz'[r.nextInt(36)]).join();
        await p.setString('wamd-dev', d);
      }
      _dev = d;
      final info = await PackageInfo.fromPlatform();
      _ver = info.version;
      _build = info.buildNumber;
    } catch (_) {}
    if (_dev.isEmpty) return;
    _send('open');
    _beats();
  }

  void _beats() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: hb), (_) => _send('beat'));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_dev.isEmpty) return;
    if (state == AppLifecycleState.resumed) {
      if (!_gone) return;
      _gone = false;
      final h = _hiddenAt;
      _send(h != null && DateTime.now().difference(h).inMinutes >= 30 ? 'open' : 'beat');
      _beats();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      if (_gone) return;
      _gone = true;
      _hiddenAt = DateTime.now();
      _timer?.cancel();
      _send('bye');
    }
  }

  void _send(String ev) {
    final b = jsonEncode({
      'app': app, 'dev': _dev, 'ev': ev, 'ch': channel, 'inst': 1,
      'plat': Platform.isIOS ? 'ios' : (Platform.isAndroid ? 'android' : 'desktop'),
      'osv': _osv(), 'ver': _ver, 'build': _build, 'hb': hb, 'lang': 'ar',
    });
    http.post(Uri.parse(api), headers: {'Content-Type': 'text/plain'}, body: b).timeout(const Duration(seconds: 10)).catchError((_) => http.Response('', 0));
  }

  /// رقم إصدار النظام فقط (مثل 14 أو 18.1)
  static String _osv() {
    final v = Platform.operatingSystemVersion;
    final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(Platform.isAndroid ? (RegExp(r'Android (\d+(?:\.\d+)?)').firstMatch(v)?.group(1) ?? '') : v);
    return m?.group(1) ?? '';
  }
}
