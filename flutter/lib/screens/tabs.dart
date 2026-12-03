import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/remote.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/av.dart';
import '../widgets/member_form.dart';
import '../widgets/pin.dart';
import 'backup.dart';
import 'chat.dart';

/// رأس الصفحات (عنوان كبير)
Widget pageHead(BuildContext context, String t, {String? sub}) => Padding(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: const TextStyle(fontFamily: 'Baloo', fontSize: 28, fontWeight: FontWeight.w800, height: 1.2)),
        if (sub != null) Text(sub, style: const TextStyle(fontSize: 13.5, color: C.muted, height: 1.6)),
      ]),
    );

/// الألبوم ومعرض النجوم: الصور والرسومات من محادثاتي
class Gallery extends StatefulWidget {
  final bool starsOnly;
  const Gallery({super.key, this.starsOnly = false});
  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  List<Map<String, dynamic>> items = [];
  bool loaded = false;
  S get s => S.I;

  @override
  void initState() {
    super.initState();
    s.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    s.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final out = <Map<String, dynamic>>[];
    for (final c in s.chatsFor(s.me)) {
      for (final m in await Store.chat(c)) {
        if (!['draw', 'photo', 'sticker'].contains(m['k']) || !Store.mediaFile(m['id']).existsSync()) continue;
        if (widget.starsOnly && !S.hasStar(m)) continue;
        out.add(m);
      }
    }
    out.sort((a, b) => (b['t'] as num).compareTo(a['t'] as num));
    if (mounted) {
      setState(() {
        items = out;
        loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.starsOnly;
    return ListView(padding: EdgeInsets.only(bottom: 110 + MediaQuery.of(context).padding.bottom), children: [
      pageHead(context, st ? '⭐ معرض النجوم' : '🖼️ ألبوم العائلة', sub: st ? 'كل رسمة أو صورة أخذت نجمة تنحفظ هنا للأبد، حتى لو انمسحت المحادثة.' : 'كل الصور والرسومات من محادثاتك'),
      if (loaded && items.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Gl(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
            child: Column(children: [
              Text(st ? '⭐' : '🖼️', style: const TextStyle(fontSize: 54)),
              const SizedBox(height: 8),
              Text(st ? 'لسى ما فيه نجوم' : 'لسى ما فيه صور', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              Text(st ? 'اضغط مطوّل على أي رسمة وعطها ⭐، وتنضاف هنا.' : 'الصور والرسومات اللي تنرسل تطلع هنا', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: C.muted)),
            ]),
          ),
        )
      else
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .82),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final m = items[i];
            final n = ((m['re'] as Map?) ?? {}).values.where((v) => v == '⭐').length;
            return GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(chat: m['chat']))),
              child: Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 12, offset: Offset(0, 4))]),
                clipBehavior: Clip.antiAlias,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: Stack(fit: StackFit.expand, children: [
                    Image.file(File(Store.mediaFile(m['id']).path), fit: BoxFit.cover, cacheWidth: 400),
                    if (n > 0) Positioned(top: 6, left: 6, child: Text('⭐' * (n > 3 ? 3 : n), style: const TextStyle(fontSize: 16))),
                  ])),
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Row(children: [Av(m['s'], size: 24), const SizedBox(width: 6), Expanded(child: Text(s.nm(m['s']), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)))]),
                  ),
                ]),
              ),
            );
          },
        ),
    ]);
  }
}

/// شخصيتي: صورتي واسمي وتبديل الشخص
class MeTab extends StatelessWidget {
  final VoidCallback onSwitch;
  const MeTab({super.key, required this.onSwitch});

  /// تعديل صورتي (واسمي للوالدين) — editMe في app.js
  Future<void> _edit(BuildContext context) async {
    final s = S.I, me = s.me!;
    final m = s.member(me);
    if (m == null) return;
    final adminMe = s.isAdmin(me), parentMe = s.isParent(me) && s.devTrusted.contains(me);
    final d = await memberForm(context, m: {'id': me, ...m}, lockKind: true, avatarOnly: !adminMe, lockName: !(adminMe || parentMe));
    if (d == null) return;
    try {
      await s.saveProfile(() {
        final members = Map<String, dynamic>.from(s.prof['members'] as Map);
        final cur = Map<String, dynamic>.from((members[me] ?? m) as Map);
        members[me] = {...cur, 'av': d['av'], 'name': (adminMe || parentMe) ? d['name'] : cur['name'], 'g': adminMe ? d['g'] : cur['g'], 'bd': adminMe ? d['bd'] : cur['bd']};
        s.prof['members'] = members;
      });
      if (context.mounted) toast(context, 'انحفظ ✓');
    } on ApiErr catch (e) {
      await s.loadFamily().catchError((_) {});
      if (context.mounted) toast(context, e.network ? 'ما فيه اتصال بالإنترنت' : 'ما قدرنا نحفظ، جرّب مرة ثانية');
    }
  }
  @override
  Widget build(BuildContext context) {
    final s = S.I;
    final bd = s.bdInfo(s.me ?? '');
    return ListView(padding: EdgeInsets.only(bottom: 110 + MediaQuery.of(context).padding.bottom), children: [
      pageHead(context, 'شخصيتي'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Gl(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            Av(s.me, size: 120),
            const SizedBox(height: 10),
            Text(s.nm(s.me), style: const TextStyle(fontFamily: 'Baloo', fontSize: 26, fontWeight: FontWeight.w800)),
            Text(s.isParent(s.me) ? (s.fem(s.me) ? 'أم' : 'أب') : (s.fem(s.me) ? 'بنت' : 'ولد'), style: const TextStyle(color: C.muted)),
            if (bd != null) Text(bd.days == 0 ? '🎂 اليوم عيد ميلادك!' : '🎈 عيد ميلادك بعد ${bd.days} يوم', style: const TextStyle(color: C.muted, fontSize: 13.5)),
            const SizedBox(height: 14),
            Btn('✏️ عدّل شخصيتي', onTap: () => _edit(context)),
          ]),
        ),
      ),
      const SizedBox(height: 14),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Btn('🔄 تبديل الشخص', line: true, onTap: onSwitch)),
    ]);
  }
}

/// الإعدادات
class SettingsTab extends StatelessWidget {
  final VoidCallback onSwitch;
  const SettingsTab({super.key, required this.onSwitch});

  Widget _sec(String t, List<Widget> rows) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 6), child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted))),
          Gl(padding: EdgeInsets.zero, child: Column(children: [for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: C.line), rows[i]]])),
        ]),
      );

  Widget _row(String e, String t, {String? sub, VoidCallback? onTap, Widget? trail}) => ListTile(
        leading: Text(e, style: const TextStyle(fontSize: 22)),
        title: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5)),
        subtitle: sub == null ? null : Text(sub, style: const TextStyle(fontSize: 12.5, color: C.muted)),
        trailing: trail ?? (onTap == null ? null : const Icon(Icons.chevron_left_rounded, color: C.soft)),
        onTap: onTap,
      );

  @override
  Widget build(BuildContext context) {
    final s = S.I;
    final parent = s.isParent(s.me) && s.devTrusted.contains(s.me);
    return ListView(padding: EdgeInsets.only(bottom: 110 + MediaQuery.of(context).padding.bottom), children: [
      pageHead(context, 'الإعدادات'),
      if (parent)
        _sec('العائلة', [
          _row('🔑', 'كود العائلة', sub: s.acct?['code'] as String?, trail: IconButton(icon: const Icon(Icons.copy_rounded, color: C.brand), onPressed: () {
            Clipboard.setData(ClipboardData(text: (s.acct?['code'] as String?) ?? ''));
            toast(context, 'انتسخ الكود ✓');
          })),
          _row('📨', 'شارك الكود مع أحد من العائلة', onTap: () => SharePlus.instance.share(ShareParams(text: 'انضم لعائلتنا في نبض 💜\nالكود: ${s.acct?['code']}\n${Config.site}'))),
        ]),
      _sec('هذا الجهاز', [
        _row('💾', 'النسخ الاحتياطي', sub: (s.isParent(s.me) && s.devTrusted.contains(s.me)) ? 'Google Drive أو ملف على جهازك' : 'نسخة كاملة على جهازك', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BackupScreen()))),
        _row('🔄', 'تبديل الشخص', onTap: onSwitch),
        _row('🚪', 'فصل هذا الجهاز عن العائلة', sub: 'تقدر ترجع بالكود', onTap: () => parentGate(context, 'فصل الجهاز يحتاج رمز الأب أو الأم', () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('فصل الجهاز؟'),
                  content: const Text('بتنحذف المحادثات من هذا الجهاز. تقدر ترجع للعائلة بالكود.'),
                  actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('افصل', style: TextStyle(color: C.danger)))],
                ),
              );
              if (ok == true) await s.leave();
            })),
      ]),
      _sec('نبض', [
        _row('💜', 'حول التطبيق', onTap: () => _about(context)),
        _row('🔗', 'مشاركة التطبيق', onTap: () => SharePlus.instance.share(ShareParams(text: 'نبض | NABD — تواصل العائلة فقط 💜\n${Config.site}'))),
        _row('✉️', 'تواصل معنا', sub: Config.mail, onTap: () => launchUrl(Uri.parse('mailto:${Config.mail}'))),
        _row('🔄', 'البحث عن تحديث', onTap: () => Remote.check(context, manual: true)),
        _row('🔒', 'سياسة الخصوصية', onTap: () => launchUrl(Uri.parse('${Config.site}/privacy.html'), mode: LaunchMode.inAppBrowserView)),
      ]),
      const SizedBox(height: 8),
      FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (_, p) => Column(children: [
          Text('${s.nm(s.me)} · نبض | NABD — ${p.data?.version ?? Config.version} (${p.data?.buildNumber ?? ''})', style: const TextStyle(fontSize: 12, color: C.soft)),
          const SizedBox(height: 8),
          Image.asset('assets/brand/wamdarc-light.png', height: 28),
        ]),
      ),
    ]);
  }

  void _about(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: C.bg,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SvgPicture.asset('assets/brand/logo.svg', width: 72),
              const SizedBox(height: 8),
              const Text('نبض | NABD', style: TextStyle(fontFamily: 'Baloo', fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('تواصل العائلة فقط: صوت وكتابة وصور ورسم، ونبضة تنادي الطفل حتى وهو يلعب.\nكل شي يتشفّر على جهازك، والسيرفر ما يشوف الأسماء ولا الرسائل ولا الصور.',
                  textAlign: TextAlign.center, style: TextStyle(color: C.muted, height: 1.7)),
              const SizedBox(height: 14),
              Image.asset('assets/brand/wamdarc-light.png', height: 30),
            ]),
          ),
        ),
      );
}
