import '../privacy.dart';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/backup.dart';
import '../core/config.dart';
import '../core/engine.dart';
import '../core/perm.dart';
import '../core/push.dart';
import '../core/remote.dart';
import '../core/share.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../plus/plus.dart';
import '../plus/screen.dart';
import '../theme.dart';
import '../widgets/av.dart';
import '../widgets/member_form.dart';
import '../widgets/pin.dart';
import '../widgets/portrait.dart';
import 'backup.dart';
import 'tabs.dart';

/* نبض — الإعدادات (نفس A.settings في admin.js): العائلة والقروب والأفراد، الأجهزة، صورة العائلة، التنبيهات، التخزين */

S get _s => S.I;
bool get _admin => _s.isAdmin(_s.me);
bool get _parentT => _s.isParent(_s.me) && _s.devTrusted.contains(_s.me);
String _kind(String? id) => _s.isParent(id) ? (_s.fem(id) ? 'أم' : 'أب') : (_s.fem(id) ? 'بنت' : 'ولد');
String _roleName(String? id) => _s.fem(id) ? 'مشرفة' : 'مشرف';

String _ago(num t) {
  final d = DateTime.now().millisecondsSinceEpoch - t;
  if (d < 60000) return 'الحين';
  if (d < 3600000) return 'قبل ${arNum(d ~/ 60000)} د';
  if (d < 86400000) return 'قبل ${arNum(d ~/ 3600000)} س';
  final days = d ~/ 86400000;
  return days == 1 ? 'أمس' : 'قبل ${arNum(days)} يوم';
}

String _mb(num b) => b < 1048576 ? '${arNum(max(1, (b / 1024).round()))} ك.ب' : '${arNum((b / 104857.6).round() / 10)} م.ب';

Future<bool> confirmDlg(BuildContext context, String text, {String ok = 'أكمل', bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(text, style: const TextStyle(fontSize: 15.5, height: 1.6)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(ok, style: TextStyle(color: danger ? C.danger : C.brand, fontWeight: FontWeight.w700))),
        ],
      ),
    ) ==
    true;

Future<T?> _sheet<T>(BuildContext context, Widget Function(BuildContext c, StateSetter set) body) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .9),
            child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(18, 14, 18, 18 + MediaQuery.of(c).viewInsets.bottom), child: body(c, set)),
          ),
        ),
      ),
    );

Widget _sheetHead(BuildContext c, String t) => Row(children: [
      Expanded(child: Text(t, style: const TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
      IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted)),
    ]);

Widget _label(String t) => Padding(padding: const EdgeInsets.fromLTRB(6, 16, 6, 6), child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted)));

Widget _list(List<Widget> rows) => Gl(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: C.line), rows[i]],
      ]),
    );

Widget _row(Widget lead, String t, {String? sub, VoidCallback? onTap, Widget? trail, Color? color}) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          SizedBox(width: 30, child: Center(child: lead)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5, color: color ?? C.ink)),
              if (sub != null) Text(sub, style: const TextStyle(fontSize: 12.5, color: C.muted)),
            ]),
          ),
          if (trail != null) trail else if (onTap != null) const Icon(Icons.chevron_left_rounded, color: C.soft),
        ]),
      ),
    );

Widget _e(String e) => Text(e, style: const TextStyle(fontSize: 22));

Widget _tog(bool on, ValueChanged<bool> f) => Switch(value: on, activeColor: C.brand, onChanged: f);

/// رمز القروب (grpIcon في app.js)
Widget grpIcon(double size, double radius, {Map<String, String>? g}) {
  final x = g ?? _s.grp;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: hex(x['c']), borderRadius: BorderRadius.circular(radius)),
    child: Center(
      child: (x['e'] ?? '').isNotEmpty ? Text(x['e']!, style: TextStyle(fontSize: size * .55, height: 1.1)) : Icon(Icons.home_rounded, color: Colors.white, size: size * .56),
    ),
  );
}

Future<void> _save(BuildContext context, void Function() apply, {List<Map>? add, List<String>? remove, String ok = 'انحفظ ✓'}) async {
  try {
    await _s.saveProfile(apply, add: add, remove: remove);
    if (context.mounted) toast(context, ok);
  } on ApiErr catch (e) {
    await _s.loadFamily().catchError((_) {});
    if (context.mounted) toast(context, e.error == 'full' ? 'اكتملت العائلة، والزيادة مع نبض بلس' : e.network ? 'ما فيه اتصال بالإنترنت' : 'ما قدرنا نحفظ، جرّب مرة ثانية');
  } catch (_) {
    await _s.loadFamily().catchError((_) {});
    if (context.mounted) toast(context, 'ما قدرنا نحفظ، جرّب مرة ثانية');
  }
}

/* ================= الإعدادات ================= */
class SettingsTab extends StatefulWidget {
  final VoidCallback onSwitch;
  const SettingsTab({super.key, required this.onSwitch});
  @override
  State<SettingsTab> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsTab> with WidgetsBindingObserver {
  String notif = '…';
  NotifPerm? pst;
  String store = '…';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _paint();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.resumed) _paint();
  }

  Future<void> _paint() async {
    try {
      final st = await notifPerm();
      pst = st;
      notif = st == NotifPerm.on ? 'شغالة ✓' : st == NotifPerm.blocked ? 'مقفلة من إعدادات الجهاز' : 'مقفلة';
    } catch (_) {
      notif = 'غير متاحة على هذا الجهاز';
    }
    final all = await Store.all();
    var b = 0;
    for (final m in all) {
      final f = Store.mediaFile(m['id']);
      if (f.existsSync()) b += f.lengthSync();
      b += ((m['text'] as String?) ?? '').length * 2;
    }
    store = '${_mb(b)} · ${arNum(all.length)} رسالة';
    if (mounted) setState(() {});
  }

  Future<void> _enableNotif() async {
    if (pst == NotifPerm.blocked) {
      await openDeviceSettings();
      return;
    }
    await askNotif();
    await Push.register();
    await _paint();
  }

  String get _autoDel {
    if (_s.deviceHasAdmin) return 'ما ينطبق على المشرفين، رسائلك تبقى';
    final d = (_s.fam['auto_del'] as num?)?.toInt() ?? 0;
    return d > 0 ? 'الرسائل الأقدم من ${{7: '٧ أيام', 30: '٣٠ يوم', 90: '٩٠ يوم'}[d] ?? '${arNum(d)} يوم'} تنحذف من هذا الجهاز' : 'مقفل، الرسائل تبقى';
  }

  @override
  Widget build(BuildContext context) {
    final s = _s, admin = _admin, parent = _parentT, isP = s.isParent(s.me);
    final ids = s.live();
    final created = (s.fam['created'] ?? s.acct?['created']) as num?;
    final pill = admin ? (s.isOwner(s.me) ? 'المدير الأساسي' : _roleName(s.me)) : parent ? 'وليّ أمر' : null;
    final gap = wideGap(context);
    return ListView(padding: EdgeInsets.fromLTRB(16 + gap, 0, 16 + gap, 110 + MediaQuery.of(context).padding.bottom), children: [
      Padding(
        padding: EdgeInsets.fromLTRB(4, MediaQuery.of(context).padding.top + 16, 4, 10),
        child: Row(children: [
          const Expanded(child: Text('الإعدادات', style: TextStyle(fontFamily: 'Baloo', fontSize: 28, fontWeight: FontWeight.w800, height: 1.2))),
          if (pill != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(99)),
              child: Text(pill, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.brand)),
            ),
        ]),
      ),
      // ✚ نبض بلس: للأب والأم دايماً، وللعيال لما يكون مفتوح
      if (parent || Plus.on) const Padding(padding: EdgeInsets.only(bottom: 12), child: PlusCard()),
      // بطاقة العائلة: القروب والأفراد
      Gl(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            grpIcon(44, 14),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, children: [
                  Text('${s.prof['name'] ?? ''}', style: const TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800, height: 1.3)),
                  if (created != null) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('منذ ${fmtDate(created.toInt())}', style: const TextStyle(fontSize: 12, color: C.soft))),
                ]),
                Text('القروب: ${s.grp['name']}', style: const TextStyle(fontSize: 12.5, color: C.muted)),
              ]),
            ),
            if (admin)
              SizedBox(
                width: 92,
                child: Btn('✏️ تعديل', small: true, line: true, onTap: () => groupSheet(context)),
              ),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 8, children: [
            for (final id in ids)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: admin ? () => memberSheet(context, id) : null,
                child: SizedBox(
                  width: 62,
                  child: Column(children: [
                    Av(id, size: 48),
                    const SizedBox(height: 2),
                    Text(s.nm(id), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  ]),
                ),
              ),
            if (admin)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => addMember(context),
                child: SizedBox(
                  width: 62,
                  child: Column(children: [
                    Container(width: 48, height: 48, decoration: const BoxDecoration(color: C.brandSoft, shape: BoxShape.circle), child: const Icon(Icons.add_rounded, color: C.brand)),
                    const SizedBox(height: 2),
                    const Text('إضافة', style: TextStyle(fontSize: 12)),
                  ]),
                ),
              ),
          ]),
          if (admin) const Padding(padding: EdgeInsets.only(top: 8), child: Text('اضغط على أي فرد لتعديل اسمه وصورته وصلاحياته', style: TextStyle(fontSize: 12, color: C.muted))),
        ]),
      ),
      if (admin) ...[
        const SizedBox(height: 12),
        _list([
          _row(_e('📱'), 'أجهزة العائلة', sub: 'التحديث والحذف والصلاحيات', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DevicesScreen()))),
          _row(_e('🔗'), 'ربط جهاز جديد', onTap: () => linkSheet(context)),
        ]),
      ],
      if (parent) ...[
        const SizedBox(height: 12),
        _list([
          _row(const I3('house', size: 26), 'صورة العائلة في الرئيسية', sub: 'خلفية، ومين يطلع فيها', onTap: () => portraitSheet(context)),
          _row(_e('💾'), admin ? 'النسخ الاحتياطي وكود العائلة' : 'النسخ الاحتياطي', sub: GDrive.ready ? 'Google Drive أو ملف على جهازك' : 'ملف تحفظه في iCloud Drive أو على جهازك', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BackupScreen()))),
        ]),
      ],
      if (!parent && !admin) ...[
        const SizedBox(height: 12),
        _list([
          _row(_e('💾'), 'النسخ الاحتياطي',
              sub: 'نسخة كاملة على جهازك',
              trail: const Icon(Icons.lock_rounded, size: 16, color: C.soft),
              onTap: () => parentGate(context, 'النسخ الاحتياطي يحتاج رمز الأب أو الأم', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BackupScreen())))),
        ]),
      ],
      _label('التنبيهات'),
      _list([
        _row(_e('🔔'), notif,
            trail: pst != null && pst != NotifPerm.on
                ? SizedBox(width: 92, child: Btn(pst == NotifPerm.blocked ? 'الإعدادات' : 'فعّل', small: true, color: C.orange, onTap: _enableNotif))
                : null),
      ]),
      _label('التخزين'),
      _list([
        _row(_e('📦'), 'على هذا الجهاز', trail: Text(store, style: const TextStyle(fontSize: 12.5, color: C.muted))),
        _row(_e('🛡️'), 'الرسالة في السيرفر', sub: 'مشفّرة، وتنحذف أول ما توصل، وبحد أقصى ٣ أيام'),
        _row(_e('🗑️'), 'الحذف التلقائي لهذا الجهاز', sub: _autoDel),
      ]),
      _label(s.nm(s.me)),
      _list([
        if (!admin) _row(Av(s.me, size: 28), parent ? 'تغيير اسمي وصورتي' : 'تغيير صورتي', onTap: () => editMe(context)),
        if (parent)
          _row(_e('🔒'), 'تغيير رمزي السري', onTap: () async {
            final p = await setPinFlow(context, 'رمزك السري الجديد');
            if (p == null) return;
            try {
              await Api.post('/pin', {'member': s.me, 'pin': p});
              if (context.mounted) toast(context, 'تغيّر الرمز ✓');
            } catch (_) {
              if (context.mounted) toast(context, 'ما قدرنا نغيّره');
            }
          }),
        _row(_e('🔄'), 'تبديل الشخص',
            trail: parent ? null : const Icon(Icons.lock_rounded, size: 16, color: C.soft), onTap: () => parentGate(context, 'تبديل الشخص يحتاج رمز الأب أو الأم', widget.onSwitch)),
        _row(const Icon(Icons.close_rounded, color: C.danger), 'خروج ${s.nm(s.me)} من هذا الجهاز',
            color: C.danger, trail: parent ? const SizedBox() : const Icon(Icons.lock_rounded, size: 16, color: C.soft), onTap: () => parentGate(context, 'خروج الشخص من الجهاز يحتاج رمز الأب أو الأم', () => _leaveMe(context))),
        _row(_e('🚪'), 'فصل هذا الجهاز عن العائلة', sub: 'تنحذف المحادثات منه، وترجع بالكود', color: C.danger, trail: const SizedBox(), onTap: () => parentGate(context, 'فصل الجهاز يحتاج رمز الأب أو الأم', () async {
              if (await confirmDlg(context, 'تفصل الجهاز؟ بتنحذف المحادثات من هذا الجهاز، وتقدر ترجع للعائلة بالكود.', ok: 'افصل', danger: true)) await s.leave();
            })),
        if (isP && s.isOwner(s.me)) _row(_e('🗑️'), 'حذف العائلة نهائياً', sub: 'من كل الأجهزة ومن عندنا، وما ترجع', color: C.danger, trail: const SizedBox(), onTap: () => _deleteFamily(context)),
      ]),
      _label('نبض | NABD'),
      _list([
        _row(_e('💜'), 'حول التطبيق', onTap: () => _about(context)),
        if (isP) ...[
          _row(_e('🔗'), 'مشاركة التطبيق', onTap: () => shareIt(context, ShareParams(text: 'نبض: تطبيق تواصل خاص للعائلة، صوت وكتابة وصور ورسم، ومشفّر بين أجهزتكم 💙\nكل عائلة تسوي مجموعتها الخاصة:\n${Config.site}/get'))),
          _row(_e('✉️'), 'تواصل معنا', sub: Config.mail, onTap: () => launchUrl(Uri.parse('mailto:${Config.mail}?subject=${Uri.encodeComponent('نبض — ملاحظة v${Config.version}')}'))),
          _row(_e('🔒'), 'سياسة الخصوصية',
              onTap: () => _sheet(
                    context,
                    (c, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Align(alignment: Alignment.centerLeft, child: IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted))),
                      const PrivacyBody(site: Config.site, en: false, appName: 'نبض | NABD', st: PrivacyStyle(text: C.ink, muted: C.muted, card: C.card, accent: C.brand, font: 'Plex')),
                    ]),
                  )),
        ],
      ]),
      _label('التطبيق'),
      _list([
        _row(_e('🔄'), 'البحث عن تحديثات', trail: Row(mainAxisSize: MainAxisSize.min, children: [Text(Config.version, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12.5, color: C.muted)), const Icon(Icons.chevron_left_rounded, color: C.soft)]), onTap: () => Remote.check(context, manual: true)),
      ]),
      const SizedBox(height: 18),
      FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (_, p) => Column(children: [
          Text('نبض | NABD — الإصدار ${p.data?.version ?? Config.version} (${p.data?.buildNumber ?? ''})', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.muted)),
          const SizedBox(height: 8),
          GestureDetector(onTap: isP ? () => launchUrl(Uri.parse('https://wamdarc.com')) : null, child: Image.asset('assets/brand/wamdarc-light.png', height: 24)),
          const SizedBox(height: 4),
          const Text('WAMDARC.COM', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 11, color: C.soft, letterSpacing: 1)),
        ]),
      ),
    ]);
  }

  /// حذف العائلة من السيرفر وكل الأجهزة (شرط أبل وقوقل): المؤسس وبرمزه
  Future<void> _deleteFamily(BuildContext context) async {
    final s = S.I;
    if (!await confirmDlg(context, 'تحذف العائلة كلها؟ بتنمسح الأسماء والمحادثات والصور من كل الأجهزة ومن عندنا، وما نقدر نرجّعها.${Plus.on ? ' ونبض بلس يرجع لك من «استرجاع الشراء» لو سويت عائلة جديدة.' : ''}', ok: 'كمّل', danger: true)) return;
    if (!context.mounted) return;
    showPin(context, title: 'رمزك السري', sub: 'آخر خطوة لحذف العائلة نهائياً', who: s.me, onDone: (p, _) async {
      try {
        await Api.post('/family/delete', {'member': s.me, 'pin': p});
        Future.microtask(() => s.leave(tell: false));
        return null;
      } on ApiErr catch (e) {
        return pinErr(e);
      }
    });
  }

  Future<void> _leaveMe(BuildContext context) async {
    final s = _s, me = s.me;
    if (!await confirmDlg(context, 'تطلّع ${s.nm(me)} من هذا الجهاز؟ ما توصله رسائله هنا بعدها.', ok: 'طلّعه', danger: true)) return;
    try {
      final r = await Api.post('/unuse', {'member': me});
      s.devMembers = List<String>.from(r['members'] ?? []);
      s.devTrusted = s.devTrusted.where((x) => x != me).toList();
      await Store.set('dev', {'members': s.devMembers, 'trusted': s.devTrusted});
      await s.setMe(null);
    } catch (_) {
      if (context.mounted) toast(context, 'ما فيه اتصال');
    }
  }

  void _about(BuildContext context) {
    Widget row(String e, String t, String d) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(children: [
            Text(e, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: const TextStyle(fontWeight: FontWeight.w700)), Text(d, style: const TextStyle(fontSize: 12.5, color: C.muted))])),
          ]),
        );
    _sheet(
      context,
      (c, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(alignment: Alignment.centerLeft, child: IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted))),
        Center(child: SvgPicture.asset('assets/brand/logo.svg', width: 76)),
        const SizedBox(height: 6),
        const Text('نبض | NABD', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Baloo', fontSize: 28, fontWeight: FontWeight.w800)),
        Text('الإصدار ${Config.version}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: C.muted)),
        const SizedBox(height: 8),
        const Text('تطبيق تواصل خاص بعائلتك وبس: الأب والأم والعيال في مكان واحد آمن، بالصوت والكتابة والرسم والصور. بدون غرباء، وبدون إعلانات.', textAlign: TextAlign.center, style: TextStyle(height: 1.8)),
        _label('💬 التواصل'),
        _list([
          row('🎤', 'رسائل صوتية', 'بضغطة وحدة، ومع مؤثرات تغيّر الصوت للعيال'),
          row('✍️', 'كتابة وردود سريعة', 'ردود جاهزة، وإيموجي كبيرة للعيال، ومساعدة خفيفة في الإملاء'),
          row('❤️', 'تفاعلات ونجوم', 'اضغط مطوّل على أي رسالة وتفاعل، والنجمة ⭐ لها احتفال'),
          row('👨‍👩‍👧', 'قروب العائلة والخاص', 'محادثة للعائلة كلها، ومحادثة خاصة مع كل واحد'),
        ]),
        _label('🎨 للعيال'),
        _list([
          row('🖌️', 'استوديو الرسم', 'فُرش شمع ولمعة وبخاخ ومائي، ومرآة تعكس الرسمة، وأشكال جاهزة'),
          row('🖍️', 'صفحات تلوين', '٤٤ صفحة من تراثنا والحيوانات والفضاء، وشخصيات العائلة، وصورتك'),
          row('💾', 'رسوماتي', 'الرسمة اللي ما خلصت تنحفظ لحالها وتكمّلها بعدين'),
          row('⭐', 'معرض النجوم', 'الرسومات اللي أخذت نجمة تنحفظ للأبد'),
          row('🔥', 'سلسلة الأيام', 'كم يوم ورا بعض وأنتم تتواصلون'),
        ]),
        _label('👨‍👩‍👧 للأب والأم'),
        _list([
          row('🌙', 'وضع النوم', 'ما توصل تنبيهات للعيال وقت النوم'),
          row('⏰', 'رسائل مجدولة', 'تكتبها الحين وتوصل بوقتها، ورسالة النوم الصوتية'),
          row('💓', 'النبضة', 'نداء يرن عند الطفل لين يرد'),
          row('📱', 'أجهزة العائلة', 'تشوف كل جهاز، وتحدّثه أو تحذفه، وتتحكم بالصلاحيات'),
          row('🎂', 'أعياد الميلاد', 'تذكير وبطاقة تهنئة بضغطة'),
        ]),
        _label('✚ نبض بلس'),
        _list([
          row('🌌', 'خلفيات ومؤثرات', 'مشاهد للمحادثة، ورسائل توصل ببالونات وقصاصات'),
          row('🫧', 'شكل محادثاتك', 'ألوان للفقاعات وخطوط عربية وإطارات للصور'),
          row('📖', 'كتاب رسومات وأسبوع عائلتنا', 'كتاب للطباعة، وملخص أسبوعي للأب والأم'),
          row('🔒', 'قفل محادثة', 'ببصمتك أو وجهك'),
        ]),
        _label('🔐 الخصوصية'),
        _list([
          row('🔒', 'تشفير بين أجهزتكم', 'الرسائل تتشفّر بمفتاح العائلة، وما نقدر نقرأها'),
          row('🗑️', 'ما تبقى في السيرفر', 'تنمسح أول ما توصل، وبحد أقصى ٣ أيام'),
          row('🚫', 'بدون إعلانات ولا تتبّع', 'ولا نبيع أي بيانات'),
        ]),
        const SizedBox(height: 16),
        const Text('من تطوير', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.muted)),
        const SizedBox(height: 6),
        Center(child: Image.asset('assets/brand/wamdarc-light.png', height: 26)),
        const SizedBox(height: 4),
        const Text('صُنع بحب في الرياض 🇸🇦', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.muted)),
      ]),
    );
  }
}

/* ----- قروب العائلة: الاسم والرمز واللون ----- */
const _ge = ['', '🏠', '🏡', '👨‍👩‍👧‍👦', '👨‍👩‍👧', '❤️', '💙', '💚', '🧡', '💜', '🌟', '🌙', '☀️', '🌴', '🐪', '🦅', '🌸', '🍉', '☕', '🎉', '⚽', '🎮', '🕌', '📚', '✈️', '🏕️', '🦁', '🐱'];
const _gc = ['#6E3FD9', '#3C5BD6', '#0F8B8D', '#A13D8F', '#C2410C', '#D4552B', '#23854D', '#1B2333'];

Future<void> groupSheet(BuildContext context) async {
  final g0 = Map<String, dynamic>.from((_s.prof['group'] as Map?) ?? {});
  final gn = TextEditingController(text: (g0['name'] as String?) ?? ''), fn = TextEditingController(text: '${_s.prof['name'] ?? ''}');
  var e = (g0['e'] as String?) ?? '', c = (g0['c'] as String?)?.isNotEmpty == true ? g0['c'] as String : _gc[0];
  final ok = await _sheet<bool>(context, (ctx, set) {
    final pv = {'name': gn.text.trim().isEmpty ? 'العائلة' : gn.text.trim(), 'e': e, 'c': c};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sheetHead(ctx, 'قروب العائلة'),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: hex(c), borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          Container(width: 56, height: 56, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), borderRadius: BorderRadius.circular(20)), child: Center(child: e.isNotEmpty ? Text(e, style: const TextStyle(fontSize: 30)) : const Icon(Icons.home_rounded, color: Colors.white, size: 30))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(pv['name']!, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)), const Text('معاينة', style: TextStyle(color: Colors.white70, fontSize: 12.5))])),
        ]),
      ),
      const SizedBox(height: 14),
      _field('اسم القروب', TextField(controller: gn, maxLength: 24, onChanged: (_) => set(() {}), decoration: _dec('العائلة'))),
      _field('اسم العائلة (يظهر تحت «مين معنا؟»)', TextField(controller: fn, maxLength: 30, decoration: _dec(''))),
      _field(
        'الرمز',
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (final x in _ge)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => set(() => e = x),
                child: Container(
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: e == x ? C.brand : C.line, width: e == x ? 2.5 : 1)),
                  child: Center(child: x.isEmpty ? const Icon(Icons.home_rounded, color: C.brand) : Text(x, style: const TextStyle(fontSize: 22))),
                ),
              ),
          ],
        ),
      ),
      _field(
        'اللون',
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final x in _gc)
            GestureDetector(
              onTap: () => set(() => c = x),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: hex(x), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3), boxShadow: [if (c == x) const BoxShadow(color: C.ink, spreadRadius: 3)]),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 14),
      Btn('حفظ', onTap: () => Navigator.pop(ctx, true)),
    ]);
  });
  if (ok != true || !context.mounted) return;
  await _save(context, () {
    _s.prof['group'] = {...Map<String, dynamic>.from((_s.prof['group'] as Map?) ?? {}), 'name': gn.text.trim(), 'e': e, 'c': c};
    if (fn.text.trim().isNotEmpty) _s.prof['name'] = fn.text.trim();
  });
}

Widget _field(String t, Widget w) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(bottom: 6, right: 4), child: Text(t, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.muted))),
        w,
      ]),
    );

InputDecoration _dec(String h) => InputDecoration(
      hintText: h,
      counterText: '',
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0x223C2882), width: 1.5)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: C.brand, width: 2)),
    );

/* ----- صورة العائلة في الرئيسية: خلفية، ومين يطلع، وإضافة أحد مو في التطبيق أو حيوان أليف، أو صورة حقيقية ----- */
Future<void> portraitSheet(BuildContext context) async {
  final cur = Map<String, dynamic>.from((_s.prof['group'] as Map?) ?? {});
  final p = <String, dynamic>{
    'ph': cur['ph'] ?? '',
    'bg': cur['bg'] ?? '',
    'hide': List<String>.from(cur['hide'] ?? []),
    'add': List<Map<String, dynamic>>.from(((cur['add'] as List?) ?? []).map((x) => Map<String, dynamic>.from(x as Map))),
  };
  var busy = false;
  final ok = await _sheet<bool>(context, (ctx, set) {
    final w = min(320.0, MediaQuery.of(ctx).size.width - 72);
    final hide = p['hide'] as List<String>, add = p['add'] as List<Map<String, dynamic>>, ph = (p['ph'] as String).isNotEmpty;
    Future<void> pick() async {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000);
      if (x == null) return;
      set(() => busy = true);
      try {
        final d = await _portraitPhoto(await x.readAsBytes());
        set(() => p['ph'] = d);
      } catch (_) {
        if (ctx.mounted) toast(ctx, 'ما قدرنا نفتح الصورة');
      }
      set(() => busy = false);
    }

    Widget chip(String t, bool on, VoidCallback f) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: f,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(color: on ? C.brand : Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: on ? C.brand : C.line, width: 1.5)),
              child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : C.ink)),
            ),
          ),
        );

    Widget who(Widget lead, String n, bool on, VoidCallback f, {bool x = false}) => InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: f,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
            decoration: BoxDecoration(color: on ? C.brandSoft : Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: on ? C.brand : C.line, width: 1.5)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              lead,
              const SizedBox(width: 6),
              Text(n, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: on ? C.brand : C.muted)),
              if (x) const Padding(padding: EdgeInsets.only(right: 4), child: Text('✕', style: TextStyle(fontSize: 12, color: C.muted))),
              const SizedBox(width: 6),
            ]),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sheetHead(ctx, 'صورة العائلة'),
      Container(
        height: w * .47 + 16,
        alignment: Alignment.bottomCenter,
        decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.lav2, C.lav]), borderRadius: BorderRadius.circular(24)),
        child: busy ? const Center(child: CircularProgressIndicator(color: C.brand)) : FamPortrait(width: w, group: p, ratio: .47),
      ),
      const SizedBox(height: 12),
      Row(children: [chip('🎨 من شخصياتنا', !ph, () => set(() => p['ph'] = '')), const SizedBox(width: 8), chip('📷 صورة من جهازك', ph, () => ph ? null : pick())]),
      const SizedBox(height: 14),
      if (ph) ...[
        Btn('🖼️ غيّر الصورة', line: true, onTap: pick),
        const SizedBox(height: 6),
        const Text('الصورة تنحفظ مشفّرة مع بيانات العائلة، وتطلع لكل أفراد العائلة.', style: TextStyle(fontSize: 12.5, color: C.muted)),
      ] else ...[
        _field(
          'الخلفية',
          SizedBox(
            height: 74,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final k in fpBg.keys)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: InkWell(
                    onTap: () => set(() => p['bg'] = k),
                    child: Column(children: [
                      Container(
                        width: 54,
                        height: 46,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p['bg'] == k ? C.brand : C.line, width: p['bg'] == k ? 3 : 1),
                          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [for (final c in fpBg[k]!['sw'] as List) Color(c as int)]),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text('${fpBg[k]!['n']}', style: const TextStyle(fontSize: 11.5)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
        _field(
          'مين يطلع في الصورة؟',
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final id in _s.live()) who(Av(id, size: 30), _s.nm(id), !hide.contains(id), () => set(() => hide.contains(id) ? hide.remove(id) : hide.add(id))),
          ]),
        ),
        _field(
          'نضيف للصورة',
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < add.length; i++)
              who(
                  ClipOval(
                      child: Container(
                          width: 30,
                          height: 30,
                          color: C.lav,
                          child: add[i]['k'] == 'pet' ? Av(null, size: 30, av: {'a': add[i]['a'], 'bg': '#FFE3B3'}) : ChFig(add[i]['ch'] as Map, size: 30))),
                  '${add[i]['n'] ?? ''}',
                  true,
                  () => set(() => add.removeAt(i)),
                  x: true),
            if (add.length < 8)
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () async {
                  final x = await _addSheet(ctx);
                  if (x != null) set(() => add.add(x));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: C.brand, width: 1.5)),
                  child: const Text('＋ جد، جدة، بيبي، أو حيوان أليف', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.brand)),
                ),
              ),
          ]),
        ),
      ],
      const SizedBox(height: 12),
      Btn('حفظ', onTap: busy ? null : () => Navigator.pop(ctx, true)),
    ]);
  });
  if (ok != true || !context.mounted) return;
  await _save(context, () {
    final g = Map<String, dynamic>.from((_s.prof['group'] as Map?) ?? {});
    for (final k in ['ph', 'bg', 'hide', 'add']) {
      g.remove(k);
    }
    if ((p['ph'] as String).isNotEmpty) g['ph'] = p['ph'];
    if ((p['bg'] as String).isNotEmpty) g['bg'] = p['bg'];
    final hide = (p['hide'] as List<String>).where((id) => _s.live().contains(id)).toList();
    if (hide.isNotEmpty) g['hide'] = hide;
    if ((p['add'] as List).isNotEmpty) g['add'] = p['add'];
    _s.prof['group'] = g;
  }, ok: 'انحفظت صورة العائلة ✓');
}

/// نقصّ الصورة على مقاس مكانها في الرئيسية ونصغّرها (أقل من ٩٠ ألف حرف) عشان تنحفظ مع بيانات العائلة المشفّرة
Future<String> _portraitPhoto(List<int> bytes) async {
  final src = img.decodeImage(Uint8List.fromList(bytes));
  if (src == null) throw 'bad';
  final o = img.bakeOrientation(src);
  const r = 1.74;
  var sw = o.width.toDouble(), sh = o.width / r;
  if (sh > o.height) {
    sh = o.height.toDouble();
    sw = o.height * r;
  }
  final crop = img.copyCrop(o, x: ((o.width - sw) / 2).round(), y: ((o.height - sh) / 2).round(), width: sw.round(), height: sh.round());
  final out = img.copyResize(crop, width: 640, height: (640 / r).round(), interpolation: img.Interpolation.average);
  var q = 80;
  var d = 'data:image/jpeg;base64,${base64.encode(img.encodeJpg(out, quality: q))}';
  while (d.length > 90000 && q > 40) {
    q -= 10;
    d = 'data:image/jpeg;base64,${base64.encode(img.encodeJpg(out, quality: q))}';
  }
  return d;
}

Future<Map<String, dynamic>?> _addSheet(BuildContext context) {
  final animals = List<Map>.from(Engine.presets['animals'] ?? []);
  Widget tile(BuildContext c, Widget pic, String n, Map<String, dynamic> v) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.pop(c, v),
        child: Column(children: [
          Container(width: 64, height: 64, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line)), child: Center(child: pic)),
          const SizedBox(height: 3),
          Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
        ]),
      );
  return _sheet<Map<String, dynamic>>(
    context,
    (c, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sheetHead(c, 'مين نضيف للصورة؟'),
      _label('أشخاص'),
      GridView.count(crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), childAspectRatio: .82, children: [
        for (final x in fpExtra) tile(c, ChFig(x['ch'] as Map, size: 58), x['n'] as String, {'n': x['n'], 'k': x['k'], 'ch': x['ch'], if (x['age'] != null) 'age': x['age']}),
      ]),
      _label('حيوانات أليفة'),
      GridView.count(crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), childAspectRatio: .82, children: [
        for (final a in animals) tile(c, Av(null, size: 54, av: {'a': a['k'], 'bg': a['bg']}), '${a['n']}', {'n': a['n'], 'k': 'pet', 'a': a['k']}),
      ]),
    ]),
  );
}

/* ----- ربط جهاز ----- */
void linkSheet(BuildContext context) => _sheet(
      context,
      (c, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sheetHead(c, 'ربط جهاز جديد'),
        Text('١. نزّل نبض على الجهاز الجديد (من ${Platform.isIOS ? 'App Store' : 'Google Play'} أو nabd.wamdarc.com)\n٢. اكتب كود العائلة واضغط «رجّعني للعائلة»\n٣. اختار مين يستخدم الجهاز', style: TextStyle(fontSize: 14, color: C.muted, height: 1.9)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.brand.withValues(alpha: .4), width: 1.5)),
          child: Text('${_s.acct?['code'] ?? '—'}', textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2)),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Btn('نسخ', small: true, onTap: () {
              Clipboard.setData(ClipboardData(text: '${_s.acct?['code'] ?? ''}'));
              toast(c, 'انتسخ ✓');
            }),
          ),
          const SizedBox(width: 8),
          Expanded(child: Btn('مشاركة الرابط', small: true, line: true, onTap: () => shareIt(c, ShareParams(text: 'انضم لعائلتنا في نبض 💜\nالكود: ${_s.acct?['code']}\n${Config.site}')))),
        ]),
      ]),
    );

/* ================= إدارة فرد ================= */
Future<void> addMember(BuildContext context) async {
  if (!await roomForOne(context) || !context.mounted) return;
  final m = await memberForm(context);
  if (m == null || !context.mounted) return;
  await _save(context, () {
    final ms = Map<String, dynamic>.from(_s.prof['members'] as Map);
    ms[m['id']] = {'name': m['name'], 'kind': m['kind'], 'g': m['g'], 'av': m['av'], 'bd': m['bd'] ?? ''};
    _s.prof['members'] = ms;
    _s.prof['order'] = [...List<String>.from(_s.prof['order'] ?? []).where((x) => x != m['id']), m['id']];
  }, add: [
    {'id': m['id'], 'kind': m['kind']}
  ], ok: 'انضاف ${m['name']} ✓');
}

Future<void> memberSheet(BuildContext context, String id) async {
  final s = _s, r = s.role(id) ?? {}, owner = s.isOwner(id), meOwner = s.isOwner(s.me), m = s.member(id) ?? {};
  final canTouch = meOwner || (!owner && !(r['admin'] == true && id != s.me));
  final act = await _sheet<String>(
    context,
    (c, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(alignment: Alignment.centerLeft, child: IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted))),
      Center(child: Av(id, size: 96)),
      const SizedBox(height: 6),
      Text(s.nm(id), textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Baloo', fontSize: 24, fontWeight: FontWeight.w800)),
      Text('${_kind(id)}${owner ? ' · المدير الأساسي' : r['admin'] == true ? ' · ${_roleName(id)}' : ''}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: C.muted)),
      const SizedBox(height: 12),
      _list([
        _row(_e('✏️'), 'تعديل الاسم والنوع والصورة الرمزية', onTap: () => Navigator.pop(c, 'ed')),
        if (meOwner && !owner) _row(_e('🛡️'), _roleName(id), sub: 'بدونها تنطبق ${s.fem(id) ? 'عليها' : 'عليه'} إعدادات الإدارة مثل الأبناء', trail: _tog(r['admin'] == true, (_) => Navigator.pop(c, 'adm'))),
        if (meOwner && !owner && r['pin'] == true) _row(_e('🔓'), 'تصفير الرمز السري', onTap: () => Navigator.pop(c, 'rp')),
        if (canTouch) _row(const Icon(Icons.delete_outline_rounded, color: C.danger), 'حذف محادثات ${s.nm(id)} من أجهزته', color: C.danger, onTap: () => Navigator.pop(c, 'wp')),
        if (!owner && canTouch && id != s.me) _row(const Icon(Icons.close_rounded, color: C.danger), 'حذف ${s.nm(id)} من العائلة', color: C.danger, onTap: () => Navigator.pop(c, 'rm')),
      ]),
      const SizedBox(height: 10),
      Text(owner && !meOwner ? 'المدير الأساسي محمي، ما أحد يقدر يغيّر صلاحياته.' : 'الصورة الرمزية تتحدّث عند كل العائلة.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: C.muted)),
    ]),
  );
  if (act == null || !context.mounted) return;
  switch (act) {
    case 'ed':
      final d = await memberForm(context, m: {'id': id, ...m}, lockKind: true);
      if (d == null || !context.mounted) return;
      await _save(context, () {
        final ms = Map<String, dynamic>.from(s.prof['members'] as Map);
        ms[id] = {...Map<String, dynamic>.from((ms[id] ?? m) as Map), 'name': d['name'], 'av': d['av'], 'g': d['g'], 'bd': d['bd'] ?? ''};
        s.prof['members'] = ms;
      });
    case 'adm':
      await setAdmin(context, id);
    case 'rp':
      if (!await confirmDlg(context, 'نصفّر رمز ${s.nm(id)}؟ يختار رمز جديد أول ما يدخل.')) return;
      try {
        await Api.post('/pin', {'member': s.me, 'target': id});
        await s.loadFamily();
        if (context.mounted) toast(context, 'انصفّر ✓');
      } catch (_) {
        if (context.mounted) toast(context, 'ما قدرنا');
      }
    case 'wp':
      await wipeMember(context, id);
    case 'rm':
      if (!await confirmDlg(context, 'تحذف ${s.nm(id)} من العائلة؟ ما يقدر يرسل أو يستقبل بعدها.', ok: 'احذف', danger: true) || !context.mounted) return;
      await _save(context, () => s.prof['order'] = List<String>.from(s.prof['order'] ?? []).where((x) => x != id).toList(), remove: [id], ok: 'انحذف');
      await s.loadFamily().catchError((_) {});
  }
}

Future<void> setAdmin(BuildContext context, String id) async {
  final s = _s, on = s.role(id)?['admin'] != true;
  if (on && !await confirmDlg(context, 'تعطي ${s.nm(id)} صلاحية الإشراف؟ يقدر يدير الأجهزة والحذف والصور، لكن ما يقدر يشيل إدارتك.')) return;
  try {
    await Api.post('/admin/role', {'member': s.me, 'target': id, 'on': on});
    await s.loadFamily();
    if (context.mounted) toast(context, on ? (s.fem(id) ? 'صارت ${s.nm(id)} مشرفة ✓' : 'صار ${s.nm(id)} مشرف ✓') : 'انشالت الصلاحية');
  } catch (_) {
    if (context.mounted) toast(context, 'ما قدرنا نغيّرها');
  }
}

Future<void> wipeMember(BuildContext context, String id) async {
  final s = _s;
  if (!await confirmDlg(context, 'تحذف كل محادثات ${s.nm(id)} من أجهزته؟ (العائلة والخاصة)\nإذا جهازه مطفي، تنحذف أول ما يتصل.', ok: 'احذف', danger: true)) return;
  try {
    final r = await Api.post('/admin/wipe', {'member': s.me, 'target': id});
    final n = (r['devices'] as num?) ?? 0;
    if (context.mounted) toast(context, n > 0 ? 'انطلب الحذف من ${arNum(n)} جهاز ✓' : '${s.nm(id)} ما عنده أجهزة مربوطة', ms: 3500);
  } on ApiErr catch (e) {
    if (context.mounted) toast(context, e.error == 'owner_protected' ? 'المدير الأساسي محمي' : e.error == 'admin_protected' ? 'ما تقدر تحذف محادثات مشرف' : 'ما قدرنا');
  }
}

/* ================= أجهزة العائلة ================= */
const _pln = {'ios': 'آيفون', 'android': 'أندرويد', 'desktop': 'كمبيوتر', 'other': 'جهاز'};

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});
  @override
  State<DevicesScreen> createState() => _DevicesState();
}

class _DevicesState extends State<DevicesScreen> {
  Map<String, dynamic>? j;
  String? err;
  bool upd = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.get('/admin/devices?member=${Uri.encodeQueryComponent(_s.me ?? '')}');
      if (mounted) setState(() => j = Map<String, dynamic>.from(r as Map));
    } catch (_) {
      if (mounted) setState(() => err = 'ما قدرنا نجيب الأجهزة. تأكد من الاتصال.');
    }
  }

  List<Map<String, dynamic>> get devs => List<Map<String, dynamic>>.from(((j?['devices'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
  // تطبيقات المتجر (الإصدار ٥ وفوق) نقارنها بنسختنا، ونسخة الويب (٤) تتحدّث لحالها
  static int _major(Object? v) => int.tryParse('$v'.split('.').first) ?? 0;
  bool _fresh(Map d) => _major(d['ver']) < 5 || d['ver'] == Config.version;

  Future<void> _set(Map<String, dynamic> body, String ok) async {
    try {
      final r = await Api.post('/admin/settings', {'member': _s.me, ...body});
      if (r['auto_del'] != null) _s.fam['auto_del'] = r['auto_del'];
      if (r['quiet'] != null) _s.fam['quiet'] = r['quiet'];
      await Store.set('fam', _s.fam);
      setState(() {
        if (r['auto_del'] != null) j!['auto_del'] = r['auto_del'];
        if (r['quiet'] != null) j!['quiet'] = r['quiet'];
      });
      if (mounted) toast(context, ok == '' ? ((r['quiet'] as Map?)?['on'] == true ? 'وضع النوم شغّال 🌙' : 'انطفى وضع النوم') : ok);
    } catch (_) {
      if (mounted) toast(context, 'ما قدرنا');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s, meOwner = s.isOwner(s.me);
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        surfaceTintColor: Colors.transparent,
        title: const Text('أجهزة العائلة', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          Container(
            margin: const EdgeInsets.only(left: 14),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(99)),
            child: Text(meOwner ? 'المدير الأساسي' : _roleName(s.me), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.brand)),
          ),
        ],
      ),
      body: err != null
          ? Padding(padding: const EdgeInsets.all(20), child: Text(err!, textAlign: TextAlign.center, style: const TextStyle(color: C.danger)))
          : j == null
              ? const Center(child: CircularProgressIndicator(color: C.brand))
              : RefreshIndicator(onRefresh: _load, child: _body(context)),
    );
  }

  ({bool on, String txt, (Color, String)? warn, List<Map<String, dynamic>> ds}) _stat(String id) {
    final ds = devs.where((d) => List.from(d['members'] ?? []).contains(id)).toList();
    if (ds.isEmpty) return (on: false, txt: 'ما عنده جهاز مربوط', warn: null, ds: ds);
    final best = [...ds]..sort((a, b) => ((b['last'] as num?) ?? 0).compareTo((a['last'] as num?) ?? 0));
    final last = (best.first['last'] as num?) ?? 0;
    final on = ((j!['now'] as num?) ?? DateTime.now().millisecondsSinceEpoch) - last < ((j!['online_ms'] as num?) ?? 120000);
    final f = _s.fem(id);
    final warn = ds.any((d) => !_fresh(d))
        ? (const Color(0xFFB7791F), 'التحديث بانتظار الاتصال')
        : ds.every((d) => d['push'] != true)
            ? (C.danger, 'التنبيهات مقفلة على ${f ? 'جهازها' : 'جهازه'}')
            : null;
    return (on: on, txt: '${on ? (f ? 'متصلة' : 'متصل') : 'آخر اتصال ${_ago(last)}'} · ${best.first['ver'] ?? '—'}', warn: warn, ds: ds);
  }

  Widget _body(BuildContext context) {
    final s = _s, ids = s.live(), meOwner = s.isOwner(s.me), dv = devs;
    final fresh = dv.where(_fresh).length;
    final ad = (j!['auto_del'] as num?)?.toInt() ?? 0;
    final q = Map<String, dynamic>.from((j!['quiet'] ?? s.fam['quiet'] ?? {}) as Map);
    final kids = ids.where((id) => !s.isParent(id)).toList();
    final links = List<String>.from(s.fam['links'] ?? []);
    final adminIds = [...ids.where((id) => s.isParent(id) || s.role(id)?['admin'] == true || s.isOwner(id)), ...ids.where((id) => !s.isParent(id) && s.role(id)?['admin'] != true && !s.isOwner(id))];
    return ListView(padding: EdgeInsets.fromLTRB(16 + wideGap(context), 4, 16 + wideGap(context), 32), children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: C.brand, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.refresh_rounded, color: Colors.white, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('الإصدار ${Config.version}', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                Text('التحديث التلقائي شغال · ${arNum(fresh)} من ${arNum(dv.length)} أجهزة محدّثة', style: const TextStyle(color: Color(0xFFE6DDFF), fontSize: 12)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            for (var i = 0; i < dv.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: Container(height: 8, decoration: BoxDecoration(color: _fresh(dv[i]) ? Colors.white : Colors.white.withValues(alpha: .32), borderRadius: BorderRadius.circular(99)))),
            ],
          ]),
          const SizedBox(height: 12),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: upd
                  ? null
                  : () async {
                      setState(() => upd = true);
                      try {
                        await Api.post('/admin/update', {'member': s.me, 'ver': Config.version});
                        if (context.mounted) toast(context, 'الأجهزة المتصلة تتحدّث الحين، والباقي أول ما تتصل ✓', ms: 3500);
                        Future.delayed(const Duration(seconds: 9), _load);
                      } catch (_) {
                        if (context.mounted) toast(context, 'ما قدرنا');
                      }
                      if (mounted) setState(() => upd = false);
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: upd
                    ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: C.brand)))
                    : const Text('حدّث كل الأجهزة الآن', textAlign: TextAlign.center, style: TextStyle(color: C.brand, fontWeight: FontWeight.w800, fontSize: 15.5)),
              ),
            ),
          ),
        ]),
      ),
      _label('الأفراد'),
      _list([
        for (final id in ids)
          () {
            final st = _stat(id), owner = s.isOwner(id), r = s.role(id) ?? {};
            final canWipe = meOwner || (!owner && !(r['admin'] == true && id != s.me));
            return InkWell(
              onTap: () => _devSheet(context, id, st.ds),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(children: [
                  Av(id, size: 44),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.nm(id), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      Row(children: [
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: st.on ? const Color(0xFF23854D) : const Color(0xFFA6AFC0), shape: BoxShape.circle)),
                        const SizedBox(width: 5),
                        Flexible(child: Text(st.txt, style: TextStyle(fontSize: 12, color: st.on ? C.ok : C.muted))),
                      ]),
                      if (st.warn != null) Text(st.warn!.$2, style: TextStyle(fontSize: 12, color: st.warn!.$1)),
                    ]),
                  ),
                  if (canWipe)
                    IconButton(
                      onPressed: () => wipeMember(context, id),
                      style: IconButton.styleFrom(backgroundColor: const Color(0xFFFBE9E7)),
                      icon: const Icon(Icons.delete_outline_rounded, color: C.danger),
                    ),
                ]),
              ),
            );
          }(),
      ]),
      _label('الحذف التلقائي للمحادثات'),
      Gl(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('تنحذف الرسائل والوسائط الأقدم من:', style: TextStyle(fontSize: 13.5, color: C.muted)),
          const SizedBox(height: 10),
          Row(children: [
            for (final o in const [(7, '٧ أيام'), (30, '٣٠ يوم'), (90, '٩٠ يوم'), (0, 'أبداً')]) ...[
              if (o.$1 != 7) const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: () async {
                    if (o.$1 > 0 && o.$1 < (ad == 0 ? 9999 : ad) && !await confirmDlg(context, 'الرسائل الأقدم من المدة هذي تنحذف من أجهزة الأبناء وغير المشرفين. أكمل؟')) return;
                    await _set({'auto_del': o.$1}, 'انحفظ ✓');
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(color: ad == o.$1 ? C.brand : Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: ad == o.$1 ? C.brand : C.line, width: 1.5)),
                    child: Text(o.$2, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ad == o.$1 ? Colors.white : C.ink)),
                  ),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          const Text('ينطبق على كل الأجهزة ما عدا المشرفين. قبل ما تختار مدة قصيرة، خذ نسخة كاملة من «النسخ الاحتياطي».', style: TextStyle(fontSize: 12, color: C.muted)),
        ]),
      ),
      _label('وضع النوم 🌙'),
      Gl(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('إسكات تنبيهات الأبناء وقت النوم', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text('الرسائل توصل عادي وتنتظرهم الصبح. النبضة بس تقدر توصل لهم.', style: TextStyle(fontSize: 12, color: C.muted)),
              ]),
            ),
            _tog(q['on'] == true, (v) => _set({'quiet': {'on': v, 'from': q['from'] ?? '21:00', 'to': q['to'] ?? '06:00'}}, '')),
          ]),
          const SizedBox(height: 8),
          Opacity(
            opacity: q['on'] == true ? 1 : .5,
            child: Row(children: [
              Expanded(child: _timeSel('من', (q['from'] as String?) ?? '21:00', (v) => _set({'quiet': {'on': q['on'] == true, 'from': v, 'to': q['to'] ?? '06:00'}}, ''))),
              const SizedBox(width: 10),
              Expanded(child: _timeSel('إلى', (q['to'] as String?) ?? '06:00', (v) => _set({'quiet': {'on': q['on'] == true, 'from': q['from'] ?? '21:00', 'to': v}}, ''))),
            ]),
          ),
        ]),
      ),
      if (kids.length > 1) ...[
        _label('مين يكلّم مين'),
        _list([
          for (var a = 0; a < kids.length; a++)
            for (var b = a + 1; b < kids.length; b++)
              () {
                final x = kids[a], y = kids[b], k = x.compareTo(y) < 0 ? '$x:$y' : '$y:$x', on = links.contains(k);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(children: [
                    Av(x, size: 34),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('⇄', style: TextStyle(color: C.soft))),
                    Av(y, size: 34),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${s.nm(x)} و${s.nm(y)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
                    _tog(on, (v) async {
                      try {
                        final r = await Api.post('/admin/links', {'member': s.me, 'a': x, 'b': y, 'on': v});
                        s.fam['links'] = r['links'];
                        await Store.set('fam', s.fam);
                        s.refresh();
                        setState(() {});
                        if (context.mounted) toast(context, v ? '${s.nm(x)} و${s.nm(y)} يقدرون يتراسلون ✓' : 'انقفلت المحادثة بينهم');
                      } catch (_) {
                        if (context.mounted) toast(context, 'ما قدرنا');
                      }
                    }),
                  ]),
                );
              }(),
        ]),
        const Padding(padding: EdgeInsets.fromLTRB(6, 6, 6, 0), child: Text('الأب والأم يتكلمون مع الكل دائماً. فعّل المحادثة الخاصة بين الأبناء اللي تبيهم يتراسلون.', style: TextStyle(fontSize: 12, color: C.muted))),
      ],
      _label('صلاحيات الإدارة'),
      _list([
        for (final id in adminIds)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              Av(id, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${s.nm(id)}${s.isOwner(id) ? '' : ' ${_roleName(id)}'}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  if (!s.isOwner(id)) Text('بدونها تنطبق ${s.fem(id) ? 'عليها' : 'عليه'} إعدادات الإدارة مثل الأبناء', style: const TextStyle(fontSize: 12, color: C.muted)),
                ]),
              ),
              if (s.isOwner(id))
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(99)),
                  child: const Text('المدير الأساسي', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.brand)),
                )
              else if (meOwner)
                _tog(s.role(id)?['admin'] == true, (_) async {
                  await setAdmin(context, id);
                  if (mounted) setState(() {});
                })
              else
                Text(s.role(id)?['admin'] == true ? _roleName(id) : '—', style: const TextStyle(fontSize: 12, color: C.muted)),
            ]),
          ),
      ]),
      if (!meOwner) const Padding(padding: EdgeInsets.only(top: 8), child: Text('المدير الأساسي بس يعطي ويشيل الإشراف.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.muted))),
    ]);
  }

  Widget _timeSel(String t, String v, ValueChanged<String> f) {
    final opts = [for (var i = 0; i < 48; i++) '${(i ~/ 2).toString().padLeft(2, '0')}:${i.isOdd ? '30' : '00'}'];
    return _field(
      t,
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x223C2882), width: 1.5)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: opts.contains(v) ? v : opts.first,
            isExpanded: true,
            menuMaxHeight: 320,
            items: [for (final o in opts) DropdownMenuItem(value: o, child: Text(o, textDirection: TextDirection.ltr))],
            onChanged: (x) {
              if (x != null && x != v) f(x);
            },
          ),
        ),
      ),
    );
  }

  Future<void> _devSheet(BuildContext context, String id, List<Map<String, dynamic>> ds) async {
    final s = _s, meOwner = s.isOwner(s.me);
    final dev = await _sheet<String>(
      context,
      (c, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Av(id, size: 52),
          const SizedBox(width: 10),
          Expanded(child: Text('أجهزة ${s.nm(id)}', style: const TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
          IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted)),
        ]),
        const SizedBox(height: 8),
        if (ds.isEmpty)
          Gl(child: Text('${s.nm(id)} ما عنده جهاز مربوط. اربطه من «ربط جهاز جديد».', style: const TextStyle(fontSize: 13.5, color: C.muted)))
        else
          _list([
            for (final d in ds)
              () {
                final others = List<String>.from(d['members'] ?? []).where((x) => x != id).map(s.nm).toList();
                final prot = List.from(d['members'] ?? []).contains(s.fam['owner']) && !meOwner;
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      const Text('📱', style: TextStyle(fontSize: 20)),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${_pln[d['plat'] ?? 'other'] ?? 'جهاز'}${d['me'] == true ? ' · هذا الجهاز' : ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
                      Text('v${d['ver'] ?? '—'}', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12, color: C.muted)),
                    ]),
                    const SizedBox(height: 4),
                    Text('آخر اتصال ${_ago((d['last'] as num?) ?? 0)} · التنبيهات ${d['push'] == true ? 'شغالة ✓' : 'مقفلة'}${others.isNotEmpty ? ' · يستخدمه أيضاً: ${others.join('، ')}' : ''}', style: const TextStyle(fontSize: 12, color: C.muted)),
                    if (d['me'] != true && !prot) ...[
                      const SizedBox(height: 8),
                      Btn('فصل هذا الجهاز عن العائلة', small: true, color: C.danger, onTap: () => Navigator.pop(c, '${d['id']}')),
                    ],
                  ]),
                );
              }(),
          ]),
      ]),
    );
    if (dev == null || !context.mounted) return;
    if (!await confirmDlg(context, 'تفصل هذا الجهاز؟ يحتاج كود العائلة عشان يرجع.', ok: 'افصل', danger: true)) return;
    try {
      await Api.post('/admin/device/remove', {'member': s.me, 'dev': dev});
      if (context.mounted) toast(context, 'انفصل الجهاز');
      _load();
    } catch (_) {
      if (context.mounted) toast(context, 'ما قدرنا');
    }
  }
}
