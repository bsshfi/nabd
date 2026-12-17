import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/backup.dart';
import '../core/share.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../theme.dart';
import 'plus.dart';

/* نبض بلس — «احفظ حقك»: بلس مربوط بالعائلة مو بالجوال، فالمهم يقدر المشتري يرجع لعائلته لو انحذف التطبيق.
   طريقتين: Google Drive (النسخة فيها كود العائلة) أو الكود نفسه. تطلع بعد الشراء، ومن شاشة بلس أي وقت. */

bool get plusKept => Store.get('plusKept') == true || Backup.gdLast != null;

Future<void> keepSheet(BuildContext context, {bool bought = false}) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: C.bg,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _Keep(bought),
    );

class _Keep extends StatefulWidget {
  final bool bought;
  const _Keep(this.bought);
  @override
  State<_Keep> createState() => _KeepState();
}

class _KeepState extends State<_Keep> {
  bool busy = false;
  String msg = '', err = '';

  Future<void> _drive() async {
    setState(() {
      busy = true;
      err = '';
      msg = 'ندخل حسابك…';
    });
    try {
      await GDrive.signIn();
      if (mounted) setState(() => msg = 'نحفظها في Drive…');
      await Backup.toDrive();
    } catch (e) {
      err = e is BkErr ? e.msg : 'ما قدرنا نحفظ في Drive، جرّب مرة ثانية';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _kept() async {
    await Store.set('plusKept', true);
    if (mounted) setState(() {});
  }

  Widget _box(String e, String t, String sub, bool done, List<Widget> kids) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: done ? const Color(0xFF8FD6AC) : C.line, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text(e, style: const TextStyle(fontSize: 26)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text(sub, style: const TextStyle(fontSize: 12.5, color: C.muted, height: 1.6)),
              ]),
            ),
            if (done) const Icon(Icons.check_circle_rounded, color: Color(0xFF1E8E4A)),
          ]),
          const SizedBox(height: 12),
          ...kids,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final code = '${S.I.acct?['code'] ?? ''}', gd = Backup.gdLast != null, store = Platform.isIOS ? 'أبل' : 'Google';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.bought ? 'مبروك عليكم نبض بلس 🎉' : '🔑 احفظ حقك في نبض بلس', textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Baloo', fontSize: 24, fontWeight: FontWeight.w800, height: 1.4)),
          const SizedBox(height: 2),
          const Text('بلس مربوط بعائلتكم، مو بالجوال. لو انحذف التطبيق أو غيّرت جوالك، ارجع لعائلتك ويرجع معها.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: C.muted, height: 1.7)),
          const SizedBox(height: 16),
          if (GDrive.ready)
            _box('☁️', 'Google Drive', gd ? 'محفوظ في حسابك، ومعه كود العائلة' : 'نسخة في حسابك فيها كود العائلة ومحادثاتك', gd, [
              Btn(busy ? msg : gd ? 'حدّث النسخة' : 'احفظ في Google Drive', busy: busy, line: gd, onTap: busy ? null : _drive),
              if (err != '') Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: C.danger))),
            ]),
          if (code != '')
            _box('🔑', 'كود العائلة', 'اكتبه في أي جهاز وترجع عائلتك كاملة', Store.get('plusKept') == true, [
              Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(14)),
                child: Text(code, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: Btn('نسخ الكود', small: true, line: true, onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    toast(context, 'انتسخ ✓ الصقه في الملاحظات');
                    _kept();
                  }),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Btn('احفظه أو أرسله', small: true, line: true, onTap: () async {
                    final r = await shareIt(context, ShareParams(text: 'كود عائلتي في نبض: $code\nاحفظه، يرجّع العائلة ونبض بلس على أي جهاز.'));
                    if (r.status != ShareResultStatus.dismissed) _kept();
                  }),
                ),
              ]),
            ]),
          if (Plus.hasStore)
            Text('ضاع الكود؟ سوّ عائلة جديدة واضغط «استرجاع الشراء» بنفس حساب $store اللي شريت منه.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: C.soft, height: 1.7)),
          const SizedBox(height: 10),
          Btn('تم', line: !plusKept, onTap: () => Navigator.of(context).pop()),
        ]),
      ),
    );
  }
}
