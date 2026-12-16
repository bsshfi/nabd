import 'dart:math' show max, min;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/backup.dart';
import '../core/ev.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../plus/lock.dart';
import '../plus/plus.dart';
import '../plus/screen.dart';
import '../plus/style.dart' show plusGrad;
import '../theme.dart';
import '../widgets/av.dart';
import '../widgets/icons.dart';
import '../widgets/portrait.dart';
import 'chat.dart';
import 'family_tools.dart';

/// الرئيسية (home + renderChats في app.js)
class Home extends StatefulWidget {
  final VoidCallback onSwitch;
  final VoidCallback onAlbum;
  const Home({super.key, required this.onSwitch, required this.onAlbum});
  @override
  State<Home> createState() => _HomeState();
}

class _Item {
  final String c;
  final Map<String, dynamic>? last;
  final int unread, fire;
  _Item(this.c, this.last, this.unread, this.fire);
  int get t => (last?['t'] as num?)?.toInt() ?? 0;
}

class _HomeState extends State<Home> {
  S get s => S.I;
  List<_Item> items = [];
  int stars = 0, bal = 0;
  Ev? ev;
  int _tick = -1;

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
    if (_tick == s.tick && items.isNotEmpty) {
      if (mounted) setState(() {});
      return;
    }
    _tick = s.tick;
    final me = s.me;
    final out = <_Item>[];
    for (final c in s.chatsFor(me)) {
      final ms = await Store.chat(c);
      final unread = ms.where((m) => m['s'] != me && !((m['r'] as List?) ?? []).contains(me)).length;
      out.add(_Item(c, ms.isEmpty ? null : ms.last, unread, S.streakOf(ms)));
    }
    final st = await s.starsThisMonth(me ?? '');
    final b = await starBal(me);
    if (!mounted) return;
    setState(() {
      items = out;
      stars = st + (b.e.stars[me] ?? 0);
      ev = b.e;
      bal = b.bal;
    });
  }

  void _open(String c, [String? mode]) => openLocked(context, c, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(chat: c, mode: mode))));

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final top = MediaQuery.of(context).padding.top;
    final g = items.isEmpty ? null : items.first;
    final rest = items.length > 1 ? (items.sublist(1)..sort((a, b) => b.t.compareTo(a.t))) : <_Item>[];
    final kid = !s.isParent(s.me);
    return ColoredBox(
      color: C.bg,
      child: Stack(children: [
        // الدائرة الفاتحة فوق يسار (.v2::after)
        Positioned(top: top - 150, left: -110, child: Container(width: 240, height: 240, decoration: const BoxDecoration(color: C.lav, shape: BoxShape.circle))),
        RefreshIndicator(
          onRefresh: () async => s.syncNow(),
          child: ListView(padding: EdgeInsets.fromLTRB(0, top + 8, 0, 110 + MediaQuery.of(context).padding.bottom), children: [
            _hero(w),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: Row(children: [
                Expanded(
                  child: _chip(onTap: _rewards, Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const I3('star', size: 18),
                    const SizedBox(width: 6),
                    Text('$stars', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: C.brand)),
                    const SizedBox(width: 4),
                    Text(stars == 1 ? 'نجمة هالشهر' : 'نجوم هالشهر', style: const TextStyle(fontSize: 12.5)),
                  ])),
                ),
                const SizedBox(width: 9),
                Expanded(child: _rwChip()),
              ]),
            ),
            ..._bday(),
            if (Backup.gdDue) _gdCard(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: Row(children: [
                Expanded(child: _tile('palette', 'ارسم للعائلة', 'فُرش وتلوين', const Color(0xFFFFF1E6), () => _open('g', 'draw'))),
                const SizedBox(width: 8),
                Expanded(child: _tile('cart', 'نبي من البقالة', _buyN.$2, const Color(0xFFE8F1FF), () => _push(const BuyScreen()), n: _buyN.$1)),
                const SizedBox(width: 8),
                Expanded(child: _tile('check', 'مهامي', _taskN.$2, const Color(0xFFE5F7EC), () => _push(const TasksScreen()), n: _taskN.$1)),
              ]),
            ),
            if (g != null) Padding(padding: const EdgeInsets.fromLTRB(16, 22, 16, 0), child: _famCard(g)),
            if (rest.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Row(children: [
                  const I3('chat', size: 22),
                  const SizedBox(width: 6),
                  const Expanded(child: Text('المحادثات', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                  InkWell(
                    onTap: widget.onAlbum,
                    child: const Row(children: [
                      I3('album', size: 22),
                      SizedBox(width: 4),
                      Text('الألبوم', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.brand)),
                      Icon(Icons.chevron_left_rounded, size: 18, color: C.brand),
                    ]),
                  ),
                ]),
              ),
            for (final it in rest) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: _row(it, kid)),
          ]),
        ),
      ]),
    );
  }

  bool _gdBusy = false;

  /* ----- تذكير نسخة Drive الأسبوعية (نفس الويب) ----- */
  Widget _gdCard() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFCFE3FF), width: 1.5)),
          child: Row(children: [
            const Text('☁️', style: TextStyle(fontSize: 28)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('وقت نسخة Google Drive', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(Backup.gdLast == null ? 'ما سويت نسخة لحد الحين' : 'آخر نسخة: ${fmtDate(((Backup.gdLast!['t'] as num?) ?? 0).toInt())}', style: const TextStyle(fontSize: 12.5, color: C.muted)),
              ]),
            ),
            SizedBox(
              width: 82,
              child: Btn('انسخ', small: true, busy: _gdBusy, onTap: _gdBusy
                  ? null
                  : () async {
                      setState(() => _gdBusy = true);
                      try {
                        await GDrive.signIn();
                        final n = await Backup.toDrive();
                        if (mounted) toast(context, '☁️ انحفظت في Google Drive (${arNum(n)} رسالة)', ms: 3500);
                      } catch (e) {
                        if (mounted) toast(context, e is BkErr ? e.msg : 'ما قدرنا ننسخ على Drive', ms: 3500);
                      }
                      if (mounted) setState(() => _gdBusy = false);
                    }),
            ),
          ]),
        ),
      );

  /* ----- الرأس: نبض + صورتي + صورة العائلة ----- */
  Widget _hero(double w) {
    final bd = s.bdInfo(s.me ?? '');
    return SizedBox(
      height: 213,
      child: Stack(clipBehavior: Clip.none, children: [
        // الشريط البنفسجي الفاتح ورا الصورة (.hero4::before)
        Positioned(
          left: 0,
          right: 0,
          top: 118,
          bottom: 0,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.lav2, C.lav]),
              borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
            ),
          ),
        ),
        Positioned(left: 20, right: 20, top: 72, height: 141, child: Center(child: FamPortrait(width: max(260.0, min(352.0, w - 40))))),
        Positioned(
          right: 17,
          top: 2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('نبض', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: C.brand, height: 1.05)),
              const SizedBox(width: 6),
              SvgPicture.string(pulseSvg, width: 28, height: 28, colorFilter: const ColorFilter.mode(C.brand, BlendMode.srcIn)),
              // ✚ عائلة بلس
              if (Plus.on)
                GestureDetector(
                  onTap: () => _push(const PlusScreen()),
                  child: Container(margin: const EdgeInsetsDirectional.only(start: 5, bottom: 10), width: 22, height: 22, decoration: const BoxDecoration(gradient: plusGrad, shape: BoxShape.circle), child: const Icon(Icons.add_rounded, size: 17, color: Colors.white)),
                ),
            ]),
            const Text('مع عائلتي دائماً', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.5)),
            Text('${s.greet()} يا ${s.nm(s.me)} 👋', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: C.muted, height: 1.5)),
          ]),
        ),
        Positioned(
          left: 16,
          top: 2,
          child: GestureDetector(
            onTap: widget.onSwitch,
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 54,
                height: 54,
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [
                  BoxShadow(color: C.lav, spreadRadius: 4),
                  BoxShadow(color: C.shadow, blurRadius: 16, offset: Offset(0, 6)),
                ]),
                child: Av(s.me, size: 48),
              ),
              Positioned(
                right: -4,
                bottom: -2,
                child: bd?.days == 0
                    ? const Text('🎂', style: TextStyle(fontSize: 18))
                    : Container(
                        width: 19,
                        height: 19,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [C.brand2, C.brand], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                          boxShadow: [BoxShadow(color: Colors.white, spreadRadius: 2.5)],
                        ),
                        child: const Icon(Icons.swap_horiz_rounded, size: 13, color: Colors.white),
                      ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _chip(Widget child, {VoidCallback? onTap, bool hot = false}) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: hot ? const Color(0xFFFFF6D6) : Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: hot ? const Color(0xFFF5D76E) : C.line, width: hot ? 1.5 : 1), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 12, offset: Offset(0, 4))]),
          child: child,
        ),
      );

  void _push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
  void _rewards() => _push(const RewardsScreen());

  /// عدّاد البقالة: للأب/الأم الطلبات اللي تنتظر، وللطفل اللي بالقائمة
  (int, String) get _buyN {
    final p = s.isParent(s.me), b = ev?.buy ?? [];
    final req = b.where((x) => x['st'] == 'req').length, ok = b.where((x) => x['st'] == 'ok').length;
    if (!p) return (ok, 'اطلب اللي تبي');
    return (req, req > 0 ? '${arNum(req)} تنتظرك' : b.isNotEmpty ? '${arNum(ok)} بالقائمة' : 'طلبات العيال');
  }

  (int, String) get _taskN {
    final p = s.isParent(s.me), me = s.me, ts = ev?.tasks ?? [];
    if (p) {
      final n = ts.fold<int>(0, (a, k) => a + (k['done'] as Map).keys.where((w) => (k['ok'] as Map)[w] == null).length);
      return (n, n > 0 ? '${arNum(n)} تنتظرك' : ts.isNotEmpty ? '${arNum(ts.length)} اليوم' : 'أعطهم مهام');
    }
    final n = ts.where((k) => (k['to'] as List).contains(me) && (k['done'] as Map)[me] == null).length;
    return (n, n > 0 ? 'باقي ${arNum(n)}' : ts.any((k) => (k['to'] as List).contains(me)) ? 'خلّصتها 👏' : 'ما فيه مهام');
  }

  /// شريحة المكافآت: للطفل كم باقي للمكافأة الجاية، وللأب/الأم الطلبات اللي تنتظر
  Widget _rwChip() {
    Widget row(String e, List<InlineSpan> t, {bool hot = false}) => _chip(
          onTap: _rewards,
          hot: hot,
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(e, style: const TextStyle(fontSize: 19)),
            const SizedBox(width: 6),
            Flexible(child: Text.rich(TextSpan(children: t), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: C.ink))),
          ]),
        );
    const b = TextStyle(fontWeight: FontWeight.w800, color: C.brand, fontSize: 14.5);
    if (s.isParent(s.me)) {
      final n = (ev?.rw ?? []).where((r) => r['st'] == 'req').length;
      return n > 0 ? row('🎁', [TextSpan(text: '$n ', style: b), TextSpan(text: n == 1 ? 'طلب مكافأة' : 'طلبات مكافآت')], hot: true) : row('🎁', [const TextSpan(text: 'المكافآت')]);
    }
    final rl = rewardsList();
    if (rl.isEmpty) return row('🎁', [const TextSpan(text: 'المكافآت')]);
    final can = rl.where((w) => (w['c'] as num) <= bal).toList(), nx = rl.where((w) => (w['c'] as num) > bal).toList();
    if (can.isNotEmpty) return row('${can.last['e']}', [TextSpan(text: 'تقدر تاخذ ${can.last['n']}!')], hot: true);
    return row('${nx.first['e']}', [const TextSpan(text: 'باقي '), TextSpan(text: '${(nx.first['c'] as num) - bal}', style: b), TextSpan(text: ' ⭐ لـ${nx.first['n']}')]);
  }

  List<Widget> _bday() {
    final ids = s.live();
    final today = ids.where((id) => s.bdInfo(id)?.days == 0).toList();
    if (today.isNotEmpty) {
      final id = today.first, b = s.bdInfo(id)!, mine = id == s.me, f = s.fem(id);
      final chat = mine ? null : (s.chatsFor(s.me).contains(S.pairId(s.me!, id)) ? S.pairId(s.me!, id) : 'g');
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 0),
          child: Gl(
            radius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              const Text('🎂', style: TextStyle(fontSize: 34)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(mine ? 'كل عام وأنت${f ? 'ِ' : ''} بخير يا ${s.nm(id)}! 🎉' : 'اليوم عيد ميلاد ${s.nm(id)}!', style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                      mine
                          ? (b.age > 0 ? 'صار عمرك ${b.age} 🎈' : 'يومك سعيد 🎈')
                          : (b.age > 0 ? 'صار${f ? 'ت' : ''} ${b.age} سنين 🎈' : 'لا تنسى تهنئته${f ? 'ا' : ''} 🎈'),
                      style: const TextStyle(fontSize: 13, color: C.muted)),
                ]),
              ),
              if (!mine)
                Btn('🎉 هنّ${f ? 'ئها' : 'ئه'}', small: true, onTap: () {
                  s.send(chat!, 'text', text: 'كل عام و${f ? 'أنتِ' : 'أنت'} بخير يا ${s.nm(id)} 🎂🎉');
                  toast(context, 'انرسلت التهنئة 🎉');
                }),
            ]),
          ),
        ),
      ];
    }
    final soon = ids.map((id) => (id, s.bdInfo(id))).where((x) => x.$2 != null && x.$2!.days > 0 && x.$2!.days <= 7).toList()..sort((a, b) => a.$2!.days - b.$2!.days);
    if (soon.isEmpty) return [];
    final x = soon.first;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 0),
        child: Gl(
          radius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            const Text('🎈', style: TextStyle(fontSize: 28)),
            const SizedBox(width: 10),
            Text('عيد ميلاد ${s.nm(x.$1)} ', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Text(x.$2!.days == 1 ? 'بكرة' : 'بعد ${x.$2!.days} أيام', style: const TextStyle(fontSize: 13, color: C.muted)),
          ]),
        ),
      ),
    ];
  }

  Widget _tile(String ic, String t, String sub, Color tb, VoidCallback onTap, {int n = 0}) => Stack(clipBehavior: Clip.none, fit: StackFit.passthrough, children: [
        _tile0(ic, t, sub, tb, onTap),
        if (n > 0)
          Positioned(
            top: -4,
            left: -2,
            child: Container(
              constraints: const BoxConstraints(minWidth: 24),
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(99), border: Border.all(color: Colors.white, width: 2)),
              child: Center(child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800, height: 1.1))),
            ),
          ),
      ]);

  Widget _tile0(String ic, String t, String sub, Color tb, VoidCallback onTap) => Gl(
        radius: 20,
        blur: 20,
        dy: 8,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        onTap: onTap,
        child: Column(children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(color: tb, shape: BoxShape.circle), child: Center(child: I3(ic, size: 34))),
          const SizedBox(height: 6),
          Text(t, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.25)),
          const SizedBox(height: 2),
          Text(sub, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: const TextStyle(fontSize: 10.5, color: C.muted, height: 1.5)),
        ]),
      );

  Widget _meta(_Item it) {
    final last = it.last;
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      if (last != null) Text(whenShort((last['t'] as num).toInt()), style: const TextStyle(fontSize: 11.5, color: C.muted)),
      const SizedBox(height: 4),
      if (it.unread > 0)
        Container(
          constraints: const BoxConstraints(minWidth: 24),
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [C.red2, C.red], begin: Alignment.topCenter, end: Alignment.bottomCenter),
            borderRadius: BorderRadius.circular(99),
            boxShadow: [BoxShadow(color: C.red.withValues(alpha: .35), blurRadius: 10, offset: const Offset(0, 4))],
          ),
          child: Text('${it.unread}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
        )
      else if (last != null && last['s'] == s.me)
        Tick(m: last),
    ]);
  }

  Widget _fire(_Item it) => it.fire >= 2 ? Text(' 🔥${it.fire}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.orange)) : const SizedBox();

  /// بطاقة محادثة العائلة الكبيرة
  Widget _famCard(_Item g) {
    final fam = s.live();
    final grp = s.grp;
    // 4.2.6: لما فيه رسائل جديدة يطلع حولها إطار أحمر
    return Container(
      foregroundDecoration: g.unread > 0 ? BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: C.red, width: 2)) : null,
      child: Gl(
      radius: 22,
      blur: 24,
      dy: 10,
      gradient: const LinearGradient(begin: Alignment(1, -.35), end: Alignment(-1, .35), colors: [Colors.white, Colors.white, C.lav2], stops: [0, .35, 1]),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      onTap: () => _open('g'),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('محادثة العائلة', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: C.muted)),
              Row(children: [
                Flexible(child: Text(grp['name']!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.3))),
                const SizedBox(width: 4),
                grp['e']!.isNotEmpty ? Text(grp['e']!, style: const TextStyle(fontSize: 20)) : const I3('heart', size: 24),
                _fire(g),
              ]),
              Text(g.last == null ? 'ابدأوا السوالف 👋' : s.previewOf(g.last!),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: g.unread > 0 ? FontWeight.w700 : FontWeight.w500, color: g.unread > 0 ? C.ink : C.muted)),
            ]),
          ),
          const I3('house', size: 76),
          const SizedBox(width: 6),
          Column(children: [
            _meta(g),
            const SizedBox(height: 4),
            Visibility(
              visible: g.unread == 0,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Container(width: 28, height: 28, decoration: const BoxDecoration(color: C.brandSoft, shape: BoxShape.circle), child: const Icon(Icons.chevron_left_rounded, color: C.brand, size: 20)),
            ),
          ]),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          SizedBox(
            height: 34,
            width: 30.0 + (fam.take(7).length - 1) * 22 + 6,
            child: Stack(clipBehavior: Clip.none, children: [
              for (var i = 0; i < fam.take(7).length; i++)
                Positioned(
                  right: i * 22.0 + 2,
                  top: 2,
                  child: Container(
                    decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [const BoxShadow(color: Colors.white, spreadRadius: 2), BoxShadow(color: hex(s.colorOf(fam[i])), spreadRadius: 4)]),
                    child: Av(fam[i], size: 30),
                  ),
                ),
            ]),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(99)),
            child: Row(children: [
              const Icon(Icons.group_rounded, size: 16, color: C.brand),
              const SizedBox(width: 4),
              Text('${fam.length} في العائلة', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.brand)),
            ]),
          ),
        ]),
      ]),
      ),
    );
  }

  /// صف محادثة خاصة
  Widget _row(_Item it, bool kid) {
    final o = s.otherOf(it.c);
    final col = hex(s.colorOf(o));
    return Gl(
      radius: 20,
      blur: 16,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      onTap: () => _open(it.c),
      child: Column(children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(color: col, shape: BoxShape.circle),
            child: Container(decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.white, spreadRadius: 2)]), child: Av(o, size: 44)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Flexible(child: Text(s.nm(o), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700))), _fire(it)]),
              Text(chatLocked(it.c) ? '🔒 محادثة مقفولة' : it.last == null ? 'ابدأ السوالف 👋' : s.previewOf(it.last!),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: it.unread > 0 ? FontWeight.w700 : FontWeight.w500, color: it.unread > 0 ? C.ink : C.muted)),
            ]),
          ),
          _meta(it),
        ]),
        if (kid)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              for (final q in const [('voice', '🎤 صوت'), ('draw', '🎨 ارسم'), ('photo', '📷 صورة')])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Material(
                      color: col.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _open(it.c, q.$1),
                        child: Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Text(q.$2, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: col))),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}

/// علامة وصلت/شافها (tickSvg)
class Tick extends StatelessWidget {
  final Map m;
  final bool light;
  const Tick({super.key, required this.m, this.light = false});
  @override
  Widget build(BuildContext context) {
    final s = S.I;
    if (m['out'] == 1 || m['out'] == true) return Icon(Icons.schedule_rounded, size: 14, color: light ? Colors.white70 : C.soft);
    final rec = s.chatMembers(m['chat']).where((x) => x != m['s']).toList();
    final st = Map<String, dynamic>.from((m['st'] as Map?) ?? {});
    final read = rec.isNotEmpty && rec.every((x) => ((st[x] as num?) ?? 0) >= 2);
    final got = rec.any((x) => ((st[x] as num?) ?? 0) >= 1);
    return Icon(got || read ? Icons.done_all_rounded : Icons.done_rounded, size: 15, color: read ? (light ? Colors.white : C.brand) : (light ? Colors.white70 : const Color(0xFF8A93A6)));
  }
}
