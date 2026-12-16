import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/ev.dart';
import '../core/share.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/av.dart';

/* ✚ أسبوع عائلتنا: ملخص للأب والأم يُحسب على الجهاز نفسه (ما يروح أي شي للسيرفر) */

class _P {
  int text = 0, voice = 0, draw = 0, photo = 0, stars = 0, prev = 0;
  double secs = 0;
  int get all => text + voice + draw + photo;
}

class Week {
  final Map<String, _P> by = {};
  final List<int> days = List.filled(7, 0); // من أقدم يوم لليوم
  int tasks = 0;
  int get total => by.values.fold(0, (a, p) => a + p.all);
  int get prev => by.values.fold(0, (a, p) => a + p.prev);
}

Future<Week> weekOf() async {
  final s = S.I, w = Week(), n = DateTime.now(), d0 = DateTime(n.year, n.month, n.day - 6), a = d0.millisecondsSinceEpoch, b = DateTime(n.year, n.month, n.day - 13).millisecondsSinceEpoch;
  for (final id in s.live()) {
    w.by[id] = _P();
  }
  final mine = s.chatsFor(s.me).toSet();
  for (final m in await Store.all()) {
    final t = (m['t'] as num).toInt(), k = m['k'], p = w.by[m['s']];
    if (p == null || t < b || k == 'react' || k == 'ev' || !mine.contains(m['chat'])) continue;
    if (t < a) {
      p.prev++;
      continue;
    }
    final x = DateTime.fromMillisecondsSinceEpoch(t), i = DateTime(x.year, x.month, x.day).difference(d0).inHours ~/ 23;
    w.days[i.clamp(0, 6)]++;
    if (k == 'text') p.text++;
    if (k == 'voice') {
      p.voice++;
      p.secs += ((m['dur'] as num?) ?? 0).toDouble();
    }
    if (k == 'draw') p.draw++;
    if (k == 'photo') p.photo++;
    p.stars += ((m['re'] as Map?) ?? {}).values.where((v) => v == '⭐').length;
  }
  final e = await evState();
  w.tasks = e.tasks.fold(0, (x, k) => x + (k['ok'] as Map).length);
  return w;
}

class WeekScreen extends StatefulWidget {
  const WeekScreen({super.key});
  @override
  State<WeekScreen> createState() => _WeekState();
}

class _WeekState extends State<WeekScreen> {
  Week? w;
  final _key = GlobalKey();
  @override
  void initState() {
    super.initState();
    weekOf().then((x) => mounted ? setState(() => w = x) : null);
  }

  Future<void> _share() async {
    try {
      final b = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final im = await b.toImage(pixelRatio: 3);
      final d = (await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      final f = File('${(await getTemporaryDirectory()).path}/nabd-week.png');
      await f.writeAsBytes(d, flush: true);
      if (mounted) await shareIt(context, ShareParams(files: [XFile(f.path, mimeType: 'image/png')]));
    } catch (_) {
      if (mounted) toast(context, 'ما قدرنا نجهّز الصورة');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.I, x = w;
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(backgroundColor: C.bg, surfaceTintColor: Colors.transparent, title: const Text('📊 أسبوع عائلتنا', style: TextStyle(fontWeight: FontWeight.w800))),
      body: x == null
          ? const Center(child: CircularProgressIndicator(color: C.brand))
          : ListView(padding: EdgeInsets.fromLTRB(16 + wideGap(context), 4, 16 + wideGap(context), 24 + MediaQuery.of(context).padding.bottom), children: [
              RepaintBoundary(
                key: _key,
                child: ColoredBox(color: C.bg, child: Padding(padding: const EdgeInsets.all(4), child: _card(s, x))),
              ),
              const SizedBox(height: 14),
              Btn('مشاركة كصورة', onTap: x.total == 0 ? null : _share),
              const Padding(padding: EdgeInsets.only(top: 12), child: Text('محسوب على جوالك من المحادثات اللي أنت فيها، وما يوصلنا منه شي.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.muted))),
            ]),
    );
  }

  Widget _card(S s, Week x) {
    final n = DateTime.now(), mx = max(1, x.days.reduce(max)), ids = x.by.keys.toList()..sort((a, b) => x.by[b]!.all.compareTo(x.by[a]!.all));
    const dn = ['إث', 'ثل', 'أر', 'خم', 'جم', 'سب', 'أح'];
    final diff = x.total - x.prev;
    String? best(int Function(_P) f) {
      final l = ids.where((i) => f(x.by[i]!) > 0).toList()..sort((a, b) => f(x.by[b]!).compareTo(f(x.by[a]!)));
      return l.firstOrNull;
    }

    final art = best((p) => p.draw), voice = best((p) => p.secs.round()), star = best((p) => p.stars);
    Widget award(String e, String t, String? id, String v) => Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line)),
            child: Column(children: [
              Stack(clipBehavior: Clip.none, children: [
                id == null ? Container(width: 46, height: 46, decoration: const BoxDecoration(color: C.lav2, shape: BoxShape.circle)) : Av(id, size: 46),
                Positioned(bottom: -5, left: -6, child: Text(e, style: const TextStyle(fontSize: 20))),
              ]),
              const SizedBox(height: 8),
              Text(t, style: const TextStyle(fontSize: 11.5, color: C.muted)),
              Text(id == null ? '—' : s.nm(id), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
              Text(id == null ? '' : v, style: const TextStyle(fontSize: 11.5, color: C.brand, fontWeight: FontWeight.w600)),
            ]),
          ),
        );
    String mins(double v) => v < 60 ? arCount(v.round(), 'ثانية', 'ثانيتين', 'ثواني') : arCount((v / 60).round(), 'دقيقة', 'دقيقتين', 'دقائق');
    return Column(children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF7C4DEB), Color(0xFF4B23A8)], begin: Alignment.topRight, end: Alignment.bottomLeft), borderRadius: BorderRadius.circular(26)),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s.prof['name'] ?? s.grp['name']}', style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13, fontWeight: FontWeight.w600)),
                Text(arCount(x.total, 'رسالة', 'رسالتين', 'رسائل'), style: const TextStyle(color: Colors.white, fontFamily: 'Baloo', fontSize: 34, fontWeight: FontWeight.w800, height: 1.25)),
                Text(x.prev == 0 ? 'آخر ٧ أيام' : diff == 0 ? 'مثل الأسبوع اللي قبله' : '${diff > 0 ? 'أكثر' : 'أقل'} بـ${arNum(diff.abs())} عن الأسبوع اللي قبله', style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 12.5)),
              ]),
            ),
            const Text('💜', style: TextStyle(fontSize: 40)),
          ]),
          const SizedBox(height: 16),
          SizedBox(
            height: 92,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Text(x.days[i] == 0 ? '' : arNum(x.days[i]), style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Container(height: 5 + 48 * x.days[i] / mx, margin: const EdgeInsets.symmetric(horizontal: 5), decoration: BoxDecoration(color: i == 6 ? const Color(0xFFFFC04D) : Colors.white.withValues(alpha: .5), borderRadius: BorderRadius.circular(8))),
                    const SizedBox(height: 5),
                    Text(i == 6 ? 'اليوم' : dn[DateTime(n.year, n.month, n.day - 6 + i).weekday - 1], style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 10.5)),
                  ]),
                ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        award('🎨', 'رسّام الأسبوع', art, art == null ? '' : arCount(x.by[art]!.draw, 'رسمة', 'رسمتين', 'رسومات')),
        award('🎤', 'الأكثر سوالف', voice, voice == null ? '' : mins(x.by[voice]!.secs)),
        award('⭐', 'نجم الأسبوع', star, star == null ? '' : arCount(x.by[star]!.stars, 'نجمة', 'نجمتين', 'نجوم')),
      ]),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: C.line)),
        child: Column(children: [
          for (final (i, id) in ids.indexed) ...[
            if (i > 0) const Divider(height: 1, color: C.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(children: [
                Av(id, size: 40),
                const SizedBox(width: 12),
                Expanded(child: Text(s.nm(id), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
                for (final q in [('💬', x.by[id]!.text), ('🎤', x.by[id]!.voice), ('🎨', x.by[id]!.draw), ('📷', x.by[id]!.photo)])
                  SizedBox(width: 44, child: Column(children: [Text(q.$1, style: const TextStyle(fontSize: 14)), Text(arNum(q.$2), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: q.$2 == 0 ? C.soft : C.ink))])),
              ]),
            ),
          ],
        ]),
      ),
    ]);
  }
}
