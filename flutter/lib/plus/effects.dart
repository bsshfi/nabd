import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../draw/engine.dart' show shapePath;
import '../theme.dart';
import 'style.dart';
import 'walls.dart';

/* ✚ الإرسال بمؤثر: الرسالة توصل ومعها قصاصات أو بالونات تملى الشاشة.
   اللي يرسل يحتاج بلس، والكل يشوف المؤثر (نسخة الويب تعرض الرسالة عادي) */

const effects = [('confetti', '🎊', 'قصاصات'), ('hearts', '💜', 'قلوب'), ('balloons', '🎈', 'بالونات'), ('stars', '⭐', 'نجوم'), ('fireworks', '🎆', 'ألعاب نارية'), ('eid', '🌙', 'عيد')];
String effectE(String? k) => effects.where((x) => x.$1 == k).map((x) => x.$2).firstOrNull ?? '✨';

OverlayEntry? _cur;

void playEffect(BuildContext context, String k) {
  if (!effects.any((x) => x.$1 == k)) return;
  final ov = Overlay.maybeOf(context, rootOverlay: true) ?? Navigator.maybeOf(context, rootNavigator: true)?.overlay;
  if (ov == null) return;
  _cur?.remove();
  _cur = null;
  HapticFeedback.mediumImpact();
  late OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => _Fx(
      k: k,
      onEnd: () {
        if (_cur == e) {
          e.remove();
          _cur = null;
        }
      },
    ),
  );
  _cur = e;
  ov.insert(e);
}

class _Fx extends StatefulWidget {
  final String k;
  final VoidCallback onEnd;
  const _Fx({required this.k, required this.onEnd});
  @override
  State<_Fx> createState() => _FxState();
}

class _FxState extends State<_Fx> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600))
    ..forward().whenComplete(() => WidgetsBinding.instance.addPostFrameCallback((_) => widget.onEnd()));
  final int seed = Random().nextInt(1 << 20);
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: FxPainter(widget.k, a, seed))));
}

const _cols = [0xF7779B, 0xFFB648, 0x35C39A, 0x8A5CF5, 0x42A5F5, 0xFF7A45];

class FxPainter extends CustomPainter {
  final String k;
  final Animation<double> a;
  final int seed;
  FxPainter(this.k, this.a, this.seed) : super(repaint: a);

  @override
  bool shouldRepaint(FxPainter o) => o.k != k || o.seed != seed;

  @override
  void paint(Canvas c, Size s) {
    final t = a.value, r = Random(seed), w = s.width, h = s.height;
    final fade = t > .82 ? (1 - t) / .18 : 1.0;
    Color col(int v, [double o = 1]) => Color(0xFF000000 | v).withValues(alpha: (o * fade).clamp(0, 1));
    switch (k) {
      case 'confetti':
        for (var i = 0; i < 130; i++) {
          final left = i.isEven, vx = (.2 + r.nextDouble() * .85) * w * (left ? 1 : -1), vy = (.85 + r.nextDouble() * .75) * h, rot = r.nextDouble() * 6.3, sp = (r.nextDouble() - .5) * 16, cl = _cols[r.nextInt(6)], z = 5 + r.nextDouble() * 6, d = r.nextDouble() * .12;
          final tt = max(0.0, t * 1.25 - d);
          if (tt <= 0) continue;
          final x = (left ? -10 : w + 10) + vx * (1 - pow(1 - min(1, tt * 1.2), 2)), y = h * .78 - vy * tt * 1.7 + h * 1.75 * tt * tt;
          if (y > h + 20) continue;
          c.save();
          c.translate(x.toDouble() + sin(tt * 12 + i) * 8, y);
          c.rotate(rot + sp * tt);
          c.scale(1, cos(tt * 14 + i).abs() * .8 + .2);
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: z * 1.7, height: z), const Radius.circular(2)), Paint()..color = col(cl));
          c.restore();
        }
      case 'hearts':
      case 'stars':
        for (var i = 0; i < 46; i++) {
          final x0 = r.nextDouble() * w, d = r.nextDouble() * .45, sp = .75 + r.nextDouble() * .6, z = 10 + r.nextDouble() * 20, cl = k == 'hearts' ? [0xF7779B, 0xE5484D, 0x8A5CF5, 0xFF9CC2][r.nextInt(4)] : [0xFFC93C, 0xFFD97A, 0xFFB020, 0xFFE9A8][r.nextInt(4)], ph = r.nextDouble() * 6.3;
          final tt = t - d;
          if (tt <= 0) continue;
          final up = k == 'hearts', y = up ? h + 30 - tt * sp * h * 1.7 : -30 + tt * sp * h * 1.7;
          if (y < -40 || y > h + 40) continue;
          c.save();
          c.translate(x0 + sin(tt * 7 + ph) * 22, y);
          c.rotate(sin(tt * 5 + ph) * (up ? .25 : .9));
          c.drawPath(shapePath(up ? 'heart' : 'star', 0, 0, z * min(1, tt * 8)), Paint()..color = col(cl, .95));
          c.restore();
        }
      case 'balloons':
        for (var i = 0; i < 20; i++) {
          final x0 = (i + .5) / 20 * w + (r.nextDouble() - .5) * 40, d = r.nextDouble() * .32, sp = .9 + r.nextDouble() * .5, z = 22 + r.nextDouble() * 18, cl = _cols[r.nextInt(6)], ph = r.nextDouble() * 6.3;
          final tt = t - d;
          if (tt <= 0) continue;
          final y = h + 90 - tt * sp * h * 1.75;
          if (y < -120) continue;
          ScenePainter.balloon(c, Offset(x0 + sin(tt * 5 + ph) * 16, y), z, col(cl, .94));
        }
      case 'fireworks':
        c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF0B0A24).withValues(alpha: .45 * min(1, t * 6) * fade));
        for (var i = 0; i < 7; i++) {
          final o = Offset((.15 + r.nextDouble() * .7) * w, (.14 + r.nextDouble() * .42) * h), d = i * .105, cl = _cols[r.nextInt(6)], R = 80 + r.nextDouble() * 70, n = 22 + r.nextInt(8);
          final tt = (t - d) / .36;
          if (tt <= 0 || tt >= 1) continue;
          if (tt < .25) {
            final q = tt / .25, y = h + (o.dy - h) * (1 - pow(1 - q, 2));
            c.drawLine(Offset(o.dx, y + 26), Offset(o.dx, y.toDouble()), Paint()..color = col(0xFFE7A8, .9)..strokeWidth = 3..strokeCap = StrokeCap.round);
            continue;
          }
          final q = (tt - .25) / .75, e = 1 - pow(1 - q, 3).toDouble(), al = 1 - q * q;
          for (var j = 0; j < n; j++) {
            final an = j * 2 * pi / n, rr = R * e * (j.isEven ? 1 : .66), g = Offset(0, 46 * q * q);
            final p1 = o + Offset(cos(an), sin(an)) * rr + g, p0 = o + Offset(cos(an), sin(an)) * rr * .74 + g;
            c.drawLine(p0, p1, Paint()..color = col(j.isEven ? cl : 0xFFF2C9, al)..strokeWidth = 3.2 * (1 - q * .5)..strokeCap = StrokeCap.round);
          }
          if (q < .2) c.drawCircle(o, 34 * (1 - q * 5), Paint()..color = col(0xFFFFFF, .8));
        }
      case 'eid':
        final sw = sin(t * 9) * .09 * (1 - t), dy = (Curves.elasticOut.transform(min(1, t * 1.6)) - 1) * 260;
        for (final l in const [(.16, 92.0, 70.0), (.38, 66.0, 26.0), (.62, 80.0, 96.0), (.85, 70.0, 44.0)]) {
          c.save();
          c.translate(w * l.$1, dy - (t > .82 ? (t - .82) * 1400 : 0));
          c.rotate(sw * (l.$2 / 70));
          ScenePainter.lantern(c, Offset.zero, l.$2, const Color(0xFFE0A13A), cord: l.$3 + MediaQueryData.fromView(WidgetsBinding.instance.platformDispatcher.views.first).padding.top);
          c.restore();
        }
        for (var i = 0; i < 60; i++) {
          final x0 = r.nextDouble() * w, d = r.nextDouble() * .5, z = 4 + r.nextDouble() * 8, tt = t - d;
          if (tt <= 0) continue;
          final y = -20 + tt * h * 1.8;
          if (y > h + 20) continue;
          if (i % 5 == 0) {
            c.save();
            c.translate(x0, y);
            c.rotate(tt * 3 + i);
            ScenePainter.crescent(c, Offset.zero, z * 1.5, col(0xFFC93C));
            c.restore();
          } else {
            c.drawPath(ScenePainter.star5(Offset(x0 + sin(tt * 6 + i) * 10, y), z, inner: .36, n: 4, rot: tt * 2), Paint()..color = col(i.isEven ? 0xFFD97A : 0xB58CF2, .95));
          }
        }
    }
  }
}

/// اختيار المؤثر قبل الإرسال: الضغطة تعرض المؤثر، وزر «أرسل» يرسله
Future<String?> effectSheet(BuildContext context, String text) {
  String? k;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 16 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Expanded(child: Text('✨ أرسلها بمؤثر', style: TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
              IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted)),
            ]),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: myBub(),
                child: Text(text, maxLines: 4, overflow: TextOverflow.ellipsis, style: msgStyle(Colors.white)),
              ),
            ),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.25,
              children: [
                for (final x in effects)
                  GestureDetector(
                    onTap: () {
                      set(() => k = x.$1);
                      playEffect(c, x.$1);
                    },
                    child: Container(
                      decoration: BoxDecoration(color: k == x.$1 ? C.brandSoft : Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: k == x.$1 ? C.brand : C.line, width: k == x.$1 ? 2.5 : 1)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(x.$2, style: const TextStyle(fontSize: 30)), Text(x.$3, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))]),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Btn(k == null ? 'اختر مؤثر' : 'أرسل ${effectE(k)}', onTap: k == null ? null : () => Navigator.pop(c, k)),
          ]),
        ),
      ),
    ),
  );
}
