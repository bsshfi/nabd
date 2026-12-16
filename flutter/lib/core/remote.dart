import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

/// تنبيه التحديث من ملف app-config.json على الموقع (بدون أي معرّف للجهاز):
/// android.minBuild → تحديث إجباري، android.latestBuild → تنبيه «فيه تحديث»
class Remote {
  static const url = 'https://nabd.wamdarc.com/app-config.json';
  static const apk = 'https://github.com/bsshfi/nabd/releases/download/android-test/nabd-test.apk';
  static const store = 'https://play.google.com/store/apps/details?id=com.wamdarc.nabd';
  /// نسخة المتجر: Google Play يتكفّل بالتحديثات، وإعداداتها في قسم play
  static const isPlay = String.fromEnvironment('STORE') == 'play';
  /// الآيفون: التحديث من App Store فقط، وإعداداته في قسم ios (url = رابط التطبيق في المتجر)
  static final isIos = Platform.isIOS;
  static int _shownFor = 0;

  static Future<void> check(BuildContext context, {bool manual = false}) async {
    void say(String m) {
      if (manual && context.mounted) toast(context, m);
    }

    if (manual) say('جاري التحقق من التحديثات… 🔄');
    try {
      final r = await http.get(Uri.parse('$url?t=${DateTime.now().millisecondsSinceEpoch}')).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return say('ما قدرت أتحقق، جرّب بعد شوي');
      final cfg = Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
      final a = Map<String, dynamic>.from((cfg[isIos ? 'ios' : isPlay ? 'play' : 'android'] as Map?) ?? {});
      final build = int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;
      final minB = (a['minBuild'] as num?)?.toInt() ?? 0, latest = (a['latestBuild'] as num?)?.toInt() ?? 0;
      if (!context.mounted) return;
      if (minB > build) {
        _show(context, a, force: true);
      } else if (latest > build) {
        if (!manual && _shownFor == latest) return; // مرة وحدة لكل نسخة في الجلسة
        _shownFor = latest;
        _show(context, a, force: false);
      } else {
        say('عندك آخر نسخة ✓');
      }
    } catch (_) {
      say('ما قدرت أتحقق، تأكد من الإنترنت');
    }
  }

  static void _show(BuildContext context, Map<String, dynamic> a, {required bool force}) {
    final link = isIos ? (a['url'] ?? 'https://nabd.wamdarc.com/get').toString() : isPlay ? store : (a['url'] ?? apk).toString();
    showDialog(
      context: context,
      barrierDismissible: !force,
      builder: (ctx) => PopScope(
        canPop: !force,
        child: AlertDialog(
          backgroundColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: Text((a['title'] ?? (force ? 'تحديث مطلوب' : 'فيه تحديث جديد 🎉')).toString(), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
          content: Text((a['message'] ?? 'فيه نسخة أحدث من نبض | NABD ✨').toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.6)),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Btn('حدّث الآن', onTap: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)),
                if (!force) TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لاحقًا', style: TextStyle(fontSize: 16, color: C.soft))),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
