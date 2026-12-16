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
import '../plus/book.dart';
import '../plus/screen.dart';
import '../plus/style.dart' show PlusTag;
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
      // ✚ كتاب الرسومات
      if (!st && items.any((m) => m['k'] == 'draw'))
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: _plusBtn('📖 اجمع الرسومات في كتاب', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BookScreen(unlock: () => plusGate(context, focus: 'book'))))),
        ),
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
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: MediaQuery.sizeOf(context).width >= 700 ? 4 : 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .82),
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

/// زر ميزة من نبض بلس
Widget _plusBtn(String t, VoidCallback f) => Material(
      color: C.lav2,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: f,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text(t, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: C.brand)), const SizedBox(width: 8), const PlusTag()]),
        ),
      ),
    );

/// شخصيتي: صورتي واسمي وتبديل الشخص
class MeTab extends StatelessWidget {
  final VoidCallback onSwitch;
  const MeTab({super.key, required this.onSwitch});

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
            Btn('✏️ عدّل شخصيتي', onTap: () => editMe(context)),
            const SizedBox(height: 10),
            _plusBtn('🖼️ إطار صورتي', () => frameSheet(context)),
            const SizedBox(height: 8),
            _plusBtn('🫧 شكل محادثاتي', () => styleSheet(context)),
          ]),
        ),
      ),
      const SizedBox(height: 14),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Btn('🔄 تبديل الشخص', line: true, onTap: onSwitch)),
    ]);
  }
}

  /// تعديل صورتي (واسمي للوالدين) — editMe في app.js
Future<void> editMe(BuildContext context) async {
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

