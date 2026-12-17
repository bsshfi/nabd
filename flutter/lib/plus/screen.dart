import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/backup.dart';
import '../core/config.dart';
import '../core/remote.dart';
import '../core/state.dart';
import '../privacy.dart';
import '../screens/backup.dart' show BackupScreen;
import '../screens/chat_extras.dart' show wallSheet;
import '../theme.dart';
import '../widgets/av.dart';
import '../widgets/pin.dart';
import 'book.dart';
import 'bought.dart';
import 'effects.dart';
import 'frames.dart';
import 'lock.dart';
import 'plus.dart';
import 'report.dart';
import 'style.dart';
import 'walls.dart';

/* ✚ شاشة نبض بلس: عرض وشراء للأب والأم، ومركز المزايا بعد ما يفتح */

/// نشغّل الميزة لو بلس مفتوح. وإلا: الأب والأم يشوفون شاشة بلس، والعيال يشوفون «اطلبها من بابا أو ماما» بدون سعر ولا شراء
Future<bool> plusGate(BuildContext context, {String? focus}) async {
  if (Plus.on) return true;
  if (Plus.canBuy) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlusScreen(focus: focus)));
    return Plus.on;
  }
  await showModalBottomSheet(
    context: context,
    backgroundColor: C.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const PlusTag(size: 18, text: 'نبض بلس +'),
          const SizedBox(height: 14),
          const Text('هذي من مزايا نبض بلس', style: TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('كلّم بابا أو ماما، وإذا فتحوها تشتغل عندك لحالها 💜', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: C.muted, height: 1.7)),
          const SizedBox(height: 18),
          SizedBox(width: double.infinity, child: Btn('تمام', onTap: () => Navigator.pop(c))),
        ]),
      ),
    ),
  );
  return false;
}

Future<void> styleSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .9),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Expanded(child: Text('🫧 شكل محادثاتي', style: TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
                IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted)),
              ]),
              const Text('يتغيّر عندك بس، والباقين يشوفون شكلهم.', style: TextStyle(fontSize: 13, color: C.muted)),
              const SizedBox(height: 12),
              StyleEditor(unlock: () => plusGate(c, focus: 'style')),
            ]),
          ),
        ),
      ),
    );

/// إطار صورتي: ينحفظ مع شخصيتي ويشوفه كل من عنده التطبيق
Future<void> frameSheet(BuildContext context) async {
  final s = S.I, me = s.me;
  if (me == null) return;
  final av = Map<String, dynamic>.from((s.member(me)?['av'] as Map?) ?? {}), bare = {...av}..remove('fr');
  var cur = av['fr'] as String?, busy = false;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .9),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Expanded(child: Text('🖼️ إطار صورتي', style: TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
                IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted)),
              ]),
              const SizedBox(height: 18),
              Center(child: Framed(k: cur, size: 118, child: Av(me, size: 118, av: bare))),
              const SizedBox(height: 26),
              FramePicker(cur: cur, pic: (z) => Av(me, size: z, av: bare), onPick: (v) => set(() => cur = v)),
              const SizedBox(height: 16),
              Btn('اعتمد', busy: busy, onTap: () async {
                if (cur != null && !await plusGate(c, focus: 'frames')) return;
                set(() => busy = true);
                try {
                  await s.saveProfile(() {
                    final ms = Map<String, dynamic>.from(s.prof['members'] as Map), m = Map<String, dynamic>.from(ms[me] as Map), a = Map<String, dynamic>.from((m['av'] as Map?) ?? {});
                    cur == null ? a.remove('fr') : a['fr'] = cur;
                    m['av'] = a;
                    ms[me] = m;
                    s.prof['members'] = ms;
                  });
                  if (c.mounted) Navigator.pop(c);
                } on ApiErr catch (e) {
                  if (c.mounted) toast(c, e.network ? 'ما فيه اتصال بالإنترنت' : 'ما قدرنا نحفظ، جرّب مرة ثانية');
                  set(() => busy = false);
                }
              }),
            ]),
          ),
        ),
      ),
    ),
  );
}

/// قفل المحادثات (للأب والأم)
Future<void> lockSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final s = S.I;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .8),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Expanded(child: Text('🔒 قفل المحادثات', style: TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
                  IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted)),
                ]),
                const Text('المحادثة المقفولة تنفتح ببصمتك أو وجهك، أو رمزك السري. ونص رسائلها ما يطلع في الرئيسية ولا الإشعارات.', style: TextStyle(fontSize: 13, color: C.muted, height: 1.7)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(color: const Color(0xFFFFF4DC), borderRadius: BorderRadius.circular(14)),
                  child: const Text('📱 القفل على هذا الجهاز فقط. أجهزتك الثانية تقفلها من داخلها، ونبض في الويب ما ينقفل.', style: TextStyle(fontSize: 12.5, height: 1.7)),
                ),
                const SizedBox(height: 12),
                Gl(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    for (final (i, ch) in s.chatsFor(s.me).where((x) => x != 'g').indexed) ...[
                      if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: C.line),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Row(children: [
                          Av(s.otherOf(ch), size: 40),
                          const SizedBox(width: 12),
                          Expanded(child: Text(s.chatTitle(ch), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                          Switch(
                            value: chatLocked(ch),
                            activeTrackColor: C.brand,
                            onChanged: (_) async {
                              if (!await plusGate(c, focus: 'lock')) return;
                              if (!await toggleLock(ch) && c.mounted) toast(c, 'فعّل بصمة الوجه أو الإصبع في جهازك أول');
                              if (c.mounted) set(() {});
                            },
                          ),
                        ]),
                      ),
                    ],
                  ]),
                ),
              ]),
            ),
          ),
        );
      }),
    );

class _F {
  final String k, e, t, d;
  final bool parents;
  const _F(this.k, this.e, this.t, this.d, {this.parents = false});
}

const _feats = [
  _F('size', '🏡', 'عائلة أكبر', '', parents: true), // النص من plusSizeText، وتظهر بس إذا الحد شغّال
  _F('walls', '🌌', 'خلفيات جديدة', '١٢ مشهد: ليل الصحراء، السدو، رمضان، العيد… أو صورة من جهازك'),
  _F('fx', '🎊', 'أرسلها بمؤثر', 'قصاصات وبالونات وألعاب نارية تملى شاشة اللي يستقبل'),
  _F('style', '🫧', 'فقاعات وخطوط', '١٠ ألوان و٣ أشكال و٧ خطوط عربية لمحادثاتك'),
  _F('frames', '🖼️', 'إطارات للصور', 'تاج وورد وكورة وهلال، يشوفها كل العائلة'),
  _F('brush', '🖌️', 'فُرش جديدة للرسم', 'سدو وفقاعات وأغصان ورد في استوديو الرسم'),
  _F('book', '📖', 'كتاب رسومات', 'رسومات كل طفل في كتاب PDF جاهز للطباعة'),
  _F('week', '📊', 'أسبوع عائلتنا', 'رسّام الأسبوع ونجمه، وكم سولفتوا', parents: true),
  _F('lock', '🔒', 'قفل محادثة', 'تنفتح ببصمتك أو وجهك، ونصها ينخفي من الإشعارات', parents: true),
];

String plusSizeText() => 'العادي ${arNum(Plus.free)} أفراد، ومع بلس لين ${arNum(Plus.max)}: الجد والجدة والخوال والأعمام';

/// قبل إضافة فرد: لو العائلة العادية اكتملت نعرض بلس، ويرجّع true إذا فيه مكان
Future<bool> roomForOne(BuildContext context) async {
  await Plus.loadFree();
  final n = S.I.live().length;
  if (n >= Plus.max && (Plus.on || Plus.free > 0)) {
    if (context.mounted) toast(context, 'وصلتوا أقصى عدد: ${arNum(Plus.max)} فرد');
    return false;
  }
  if (Plus.on || Plus.free == 0 || n < Plus.free) return true;
  if (context.mounted) await plusGate(context, focus: 'size');
  return Plus.on;
}

class PlusScreen extends StatefulWidget {
  final String? focus;
  const PlusScreen({super.key, this.focus});
  @override
  State<PlusScreen> createState() => _PlusState();
}

class _PlusState extends State<PlusScreen> with SingleTickerProviderStateMixin {
  final p = Plus.I;
  S get s => S.I;
  late bool _was = Plus.on;
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 6));
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (!Config.demo) _a.repeat();
    p.addListener(_r);
    s.addListener(_r);
    p.load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => mounted && p.offer != null ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _t?.cancel();
    _a.dispose();
    p.removeListener(_r);
    s.removeListener(_r);
    super.dispose();
  }

  void _r() {
    if (!mounted) return;
    if (!_was && Plus.on) {
      _was = true;
      HapticFeedback.heavyImpact();
      playEffect(context, 'confetti');
    }
    final n = p.note;
    if (n != null) {
      p.note = null;
      if (n == 'welcome') {
        playEffect(context, 'confetti');
        boughtSheet(context);
      } else {
        toast(context, n, ms: 4200);
      }
    }
    setState(() {});
  }

  /// لو الجهاز عليه أطفال نتأكد برمز الأب أو الأم قبل أي شراء
  void _buy() {
    final kids = s.devMembers.any((x) => !s.isParent(x));
    if (kids) return pinGate(context, 'الشراء يحتاج رمز الأب أو الأم', p.buy);
    p.buy();
  }

  Future<void> _open(String k) async {
    switch (k) {
      case 'size':
        toast(context, Plus.on ? 'أضف أي فرد من الإعدادات ← «إضافة»' : plusSizeText());
      case 'walls':
        await wallSheet(context, 'g');
      case 'fx':
        playEffect(context, effects[Random().nextInt(effects.length)].$1);
      case 'style':
        await styleSheet(context);
      case 'frames':
        await frameSheet(context);
      case 'brush':
        if (mounted) toast(context, 'تلقاها في «ارسم للعائلة» آخر الفُرش، عليها علامة +');
      case 'book':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => BookScreen(unlock: () => plusGate(context, focus: 'book'))));
      case 'week':
        if (!Plus.on) return toast(context, 'ينفتح مع نبض بلس');
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeekScreen()));
      case 'lock':
        await lockSheet(context);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final on = Plus.on, parent = Plus.canBuy, mq = MediaQuery.of(context);
    final fs = [..._feats.where((f) => (parent || !f.parents) && (f.k != 'size' || Plus.free > 0))];
    final i = fs.indexWhere((f) => f.k == widget.focus);
    if (i > 0) fs.insert(0, fs.removeAt(i));
    final sell = !on && parent;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: C.bg,
        body: Column(children: [
          Expanded(
            child: ListView(padding: EdgeInsets.only(bottom: 20 + (sell ? 0 : mq.padding.bottom)), children: [
              _hero(mq, on),
              if (!on && p.offer != null) _offer(),
              if (on && parent) _backupRow(),
              Padding(
                padding: EdgeInsets.fromLTRB(16 + wideGap(context), 18, 16 + wideGap(context), 0),
                child: Column(children: [for (final f in fs) Padding(padding: const EdgeInsets.only(bottom: 10), child: _row(f, f.k == widget.focus))]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                child: Text(on ? 'أي ميزة جديدة تنضاف لنبض بلس توصلكم بدون دفع زيادة.' : 'المحادثات والصوت والرسم والصور تبقى مجانية للكل. وأي ميزة جديدة تنضاف لبلس توصلكم بدون دفع زيادة.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: C.muted, height: 1.8)),
              ),
              if (parent && p.sid != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: p.sid!));
                      toast(context, 'انتسخ رقم العائلة ✓');
                    },
                    child: Text('رقم العائلة للدعم: \u2066${p.sid}\u2069', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: C.soft)),
                  ),
                ),
            ]),
          ),
          if (sell) _bar(mq),
        ]),
      ),
    );
  }

  /// نسخة احتياطية: في الجهاز أو Google Drive، وبلس يرجع مع العائلة لحاله
  Widget _backupRow() => Padding(
        padding: EdgeInsets.fromLTRB(16 + wideGap(context), 16, 16 + wideGap(context), 0),
        child: GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BackupScreen())),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              const Text('💾', style: TextStyle(fontSize: 24)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('نسخة احتياطية', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                  Text('في جهازك${GDrive.ready ? ' أو Google Drive' : ''}. ترجع عائلتك ويرجع معها بلس', style: const TextStyle(fontSize: 12.5, color: C.muted, height: 1.6)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: C.soft),
            ]),
          ),
        ),
      );

  /* ----- الرأس: العائلة بإطاراتها وسط الليل ----- */
  Widget _hero(MediaQueryData mq, bool on) {
    final ids = s.live().take(5).toList(), fr = ['crown', 'flowers', 'stars', 'ball', 'rainbow'];
    final top = mq.padding.top;
    return Container(
      height: 316 + top,
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF3A1D86), Color(0xFF7A3FD6), Color(0xFFC452C4), Color(0xFFFF8F52)], stops: [0, .42, .76, 1]),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned.fill(child: AnimatedBuilder(animation: _a, builder: (_, __) => CustomPaint(painter: _Glow(_a.value)))),
        Positioned(
          top: top + 6,
          right: 10,
          child: IconButton(onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28)),
        ),
        Positioned(
          top: top + 46,
          left: wideGap(context, 460),
          right: wideGap(context, 460),
          child: SizedBox(
            height: 118,
            child: Stack(alignment: Alignment.center, children: [
              for (var i = 0; i < ids.length; i++)
                Align(
                  alignment: Alignment((i - (ids.length - 1) / 2) * (ids.length > 3 ? .42 : .5), [.2, -.5, .5, -.35, .3][i]),
                  child: Builder(builder: (_) {
                    final a = Map<String, dynamic>.from((s.member(ids[i])?['av'] as Map?) ?? {}), own = a.remove('fr') as String?, z = i == 1 ? 72.0 : 62.0;
                    return Framed(k: own ?? fr[i], size: z, child: Av(ids[i], size: z, av: a));
                  }),
                ),
            ]),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 24,
          child: Column(children: [
            const Text('نبض بلس', style: TextStyle(fontFamily: 'Baloo', fontSize: 44, fontWeight: FontWeight.w800, color: Colors.white, height: 1.15)),
            const SizedBox(height: 4),
            Text(
              on ? (Plus.info['src'] == 'gift' ? 'هدية لعائلتكم، ومفتوح على كل أجهزتكم 🎁' : 'مفتوح على كل أجهزة العائلة ✓') : 'يشتريه واحد منكم، وينفتح لكل العائلة',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white, height: 1.5),
            ),
            if (on && ((Plus.info['until'] as num?) ?? 0) > 0) Text('لين ${fmtDate((Plus.info['until'] as num).toInt())}', style: const TextStyle(fontSize: 13, color: Color(0xDDFFFFFF))),
          ]),
        ),
      ]),
    );
  }

  String _left(int to) {
    final d = DateTime.fromMillisecondsSinceEpoch(to).difference(DateTime.now());
    if (d.inMinutes <= 0) return '';
    if (d.inHours < 1) return 'باقي ${arNum(d.inMinutes)} دقيقة';
    if (d.inHours < 48) return 'باقي ${arNum(d.inHours)} ساعة';
    return d.inDays <= 10 ? 'باقي ${arNum(d.inDays)} أيام' : 'لين ${fmtDate(to)}';
  }

  Widget _offer() {
    final o = p.offer!, l = o.to > 0 ? _left(o.to) : '', off = p.discount?.off;
    return Padding(
      padding: EdgeInsets.fromLTRB(16 + wideGap(context), 16, 16 + wideGap(context), 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(color: const Color(0xFFFFF4DC), borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFF2C763), width: 1.5)),
        child: Row(children: [
          Text(o.e.isEmpty ? '🎉' : o.e, style: const TextStyle(fontSize: 34)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Color(0xFF5B3A00))),
              if (o.sub.isNotEmpty || l.isNotEmpty) Text([if (o.sub.isNotEmpty) o.sub, if (l.isNotEmpty) l].join(' · '), style: const TextStyle(fontSize: 13, color: Color(0xFF8A6420))),
            ]),
          ),
          if (off != null && off >= 5)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(14)),
              child: Text('خصم ${arNum(off)}٪', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
            ),
        ]),
      ),
    );
  }

  Widget _row(_F f, bool hot) => Gl(
        radius: 22,
        padding: const EdgeInsets.all(12),
        onTap: () => _open(f.k),
        child: Row(children: [
          SizedBox(width: 76, height: 64, child: ClipRRect(borderRadius: BorderRadius.circular(16), child: _thumb(f.k))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 1),
              Text(f.k == 'size' ? plusSizeText() : f.d, style: const TextStyle(fontSize: 12.5, color: C.muted, height: 1.55)),
            ]),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_left_rounded, color: C.soft),
        ]),
      );

  Widget _thumb(String k) {
    switch (k) {
      case 'size':
        return ColoredBox(
          color: const Color(0xFFFFF4E3),
          child: Stack(children: [
            for (final (i, x) in const [('🏡', 24.0, 8.0, 26.0), ('👴🏻', 4.0, 34.0, 20.0), ('👵🏻', 52.0, 34.0, 20.0), ('👶🏻', 29.0, 41.0, 17.0)].indexed) Positioned(key: ValueKey(i), left: x.$2, top: x.$3, child: Text(x.$1, style: TextStyle(fontSize: x.$4, height: 1))),
          ]),
        );
      case 'walls':
        return Row(children: [for (final w in const ['sahra', 'shuruq', 'ramadan']) Expanded(child: CustomPaint(size: Size.infinite, painter: ScenePainter(w)))]);
      case 'fx':
        return ColoredBox(color: const Color(0xFFFFF1F6), child: CustomPaint(painter: FxPainter('confetti', const AlwaysStoppedAnimation(.34), 7)));
      case 'style':
        return ColoredBox(
          color: C.lav2,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final x in [('olive', 10.0), ('sunset', 22.0), ('sea', 4.0)]) Container(height: 12, margin: EdgeInsetsDirectional.only(start: x.$2, end: 14 - x.$2 * .4), decoration: myBub(color: x.$1, shape: 'pill')),
            ]),
          ),
        );
      case 'frames':
        return ColoredBox(
          color: const Color(0xFFEFF7FF),
          child: Center(child: Builder(builder: (_) {
            final a = Map<String, dynamic>.from((s.member(s.me)?['av'] as Map?) ?? {})..remove('fr');
            return Framed(k: 'flowers', size: 42, child: Av(s.me, size: 42, av: a));
          })),
        );
      case 'brush':
        return const ColoredBox(color: Color(0xFFFFFBF2), child: CustomPaint(size: Size.infinite, painter: _BrushThumb()));
      case 'book':
        return ColoredBox(
          color: const Color(0xFFF1EBFF),
          child: Center(
            child: Transform.rotate(
              angle: -.08,
              child: Container(
                width: 38,
                height: 52,
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF8A5CF5), Color(0xFF5B2FC4)], begin: Alignment.topCenter, end: Alignment.bottomCenter), borderRadius: BorderRadius.circular(7), boxShadow: const [BoxShadow(color: Color(0x445B2FC4), blurRadius: 8, offset: Offset(2, 4))]),
                child: const Center(child: Text('🎨', style: TextStyle(fontSize: 22))),
              ),
            ),
          ),
        );
      case 'week':
        return ColoredBox(
          color: const Color(0xFF5B2FC4),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 12, 9, 9),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final h in [.4, .65, .5, .85, .6, 1.0]) Expanded(child: FractionallySizedBox(heightFactor: h, child: Container(margin: const EdgeInsets.symmetric(horizontal: 1.8), decoration: BoxDecoration(color: h == 1 ? const Color(0xFFFFC04D) : Colors.white.withValues(alpha: .55), borderRadius: BorderRadius.circular(4))))),
            ]),
          ),
        );
      default:
        return const ColoredBox(color: Color(0xFFE9F6EF), child: Center(child: Icon(Icons.fingerprint_rounded, size: 40, color: Color(0xFF2E8C5C))));
    }
  }

  /* ----- شريط الشراء ----- */
  Widget _bar(MediaQueryData mq) {
    final d = p.discount, price = p.price;
    const link = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: C.muted);
    Widget tap(String t, VoidCallback f) => InkWell(onTap: f, borderRadius: BorderRadius.circular(8), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10), child: Text(t, style: link)));
    return Container(
      padding: EdgeInsets.fromLTRB(16 + wideGap(context), 14, 16 + wideGap(context), 4 + mq.padding.bottom),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28)), boxShadow: [BoxShadow(color: Color(0x225A3CB4), blurRadius: 24, offset: Offset(0, -6))]),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!Plus.hasStore) ...[
          const Text('الشراء من نسخة Google Play. وإذا اشتراه أحد من العائلة، ينفتح هنا لحاله.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: C.muted, height: 1.7)),
          const SizedBox(height: 8),
          Btn('افتح نبض في Google Play', line: true, onTap: () => launchUrl(Uri.parse(Remote.store), mode: LaunchMode.externalApplication)),
        ] else ...[
          Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            if (d != null) ...[Text(d.was, style: const TextStyle(fontSize: 17, color: C.soft, decoration: TextDecoration.lineThrough, decorationColor: C.red, decorationThickness: 2)), const SizedBox(width: 8)],
            Text(price ?? (p.loading ? '…' : ''), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            if (price != null) const Text('  مرة وحدة، بدون اشتراك', style: TextStyle(fontSize: 13, color: C.muted)),
          ]),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: p.busy ? null : _buy,
            child: Container(
              height: 56,
              decoration: BoxDecoration(gradient: plusGrad, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x55A847D0), blurRadius: 18, offset: Offset(0, 8))]),
              child: Center(
                child: p.busy
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white))
                    : const Text('افتحه لكل العائلة', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        ],
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (Plus.hasStore) tap('استرجاع الشراء', p.restore),
          tap('الخصوصية', () => _doc(context)),
          if (Config.demo || Platform.isIOS) tap('شروط الاستخدام', () => launchUrl(Uri.parse('https://www.apple.com/legal/internet-services/itunes/dev/stdeula/'), mode: LaunchMode.externalApplication)),
        ]),
      ]),
    );
  }

  void _doc(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: C.bg,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .9),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Align(alignment: Alignment.centerLeft, child: IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted))),
                const PrivacyBody(site: Config.site, en: false, appName: 'نبض | NABD', st: PrivacyStyle(text: C.ink, muted: C.muted, card: C.card, accent: C.brand, font: 'Plex')),
              ]),
            ),
          ),
        ),
      );
}

/// نجوم وقلوب خفيفة تطلع فوق في الرأس
class _Glow extends CustomPainter {
  final double t;
  _Glow(this.t);
  @override
  void paint(Canvas c, Size s) {
    final r = Random(12);
    for (var i = 0; i < 26; i++) {
      final x = r.nextDouble() * s.width, y0 = r.nextDouble(), z = 3 + r.nextDouble() * 6, y = ((y0 - t) % 1) * (s.height + 40) - 20, a = .16 + r.nextDouble() * .34;
      c.drawPath(ScenePainter.star5(Offset(x, y), z, inner: .34, n: 4), Paint()..color = Colors.white.withValues(alpha: a));
    }
  }

  @override
  bool shouldRepaint(_Glow o) => o.t != t;
}

class _BrushThumb extends CustomPainter {
  const _BrushThumb();
  @override
  void paint(Canvas c, Size s) {
    final p = Path()..moveTo(6, s.height * .7);
    p.cubicTo(s.width * .3, -4, s.width * .6, s.height * 1.2, s.width - 6, s.height * .25);
    c.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round..color = const Color(0xFF58A14E));
    for (final m in p.computeMetrics()) {
      for (var d = 4.0, i = 0; d < m.length; d += 13, i++) {
        final o = m.getTangentForOffset(d)!.position;
        for (var j = 0; j < 5; j++) {
          c.drawCircle(o + Offset(cos(j * pi * .4) * 3.4, sin(j * pi * .4) * 3.4), 2.6, Paint()..color = Color([0xFFFF8FB1, 0xFFFFC94D, 0xFFB58CF2][i % 3]));
        }
        c.drawCircle(o, 1.9, Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(_BrushThumb o) => false;
}

/// بطاقة نبض بلس في الإعدادات
class PlusCard extends StatelessWidget {
  const PlusCard({super.key});
  @override
  Widget build(BuildContext context) {
    final on = Plus.on, o = Plus.I.offer;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlusScreen())),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, colors: [Color(0xFF5B2FC4), Color(0xFFB64BCB), Color(0xFFFF8F52)]), borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x448A3FD0), blurRadius: 18, offset: Offset(0, 8))]),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .2), borderRadius: BorderRadius.circular(15)),
            child: const Icon(Icons.add_rounded, color: Colors.white, size: 32),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('نبض بلس', style: TextStyle(fontFamily: 'Baloo', color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, height: 1.3)),
              Text(on ? 'مفتوح لعائلتكم · كل المزايا هنا' : o != null ? '${o.e} ${o.title}' : 'خلفيات ومؤثرات وإطارات وكتاب رسومات', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xF2FFFFFF), fontSize: 13, fontWeight: FontWeight.w500)),
            ]),
          ),
          const Icon(Icons.chevron_left_rounded, color: Colors.white),
        ]),
      ),
    );
  }
}
