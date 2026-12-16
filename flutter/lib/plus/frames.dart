import 'dart:math';

import 'package:flutter/material.dart';

import '../draw/engine.dart' show shapePath;
import '../theme.dart';
import 'walls.dart';

/* ✚ إطارات الصور: كل فرد يختار إطاره، ويشوفه كل من عنده تطبيق نبض في العائلة */

const frames = [
  ('gold', 'ذهبي'), ('hearts', 'قلوب'), ('stars', 'نجوم'), ('flowers', 'ورد'), ('crown', 'تاج'),
  ('rainbow', 'قوس قزح'), ('ball', 'كورة'), ('moon', 'هلال'), ('sadu', 'سدو'), ('ice', 'ثلج'),
];

Color _c(int v, [double a = 1]) => Color(0xFF000000 | v).withValues(alpha: a);

class FramePainter extends CustomPainter {
  final String k;
  const FramePainter(this.k);
  @override
  bool shouldRepaint(FramePainter o) => o.k != k;

  @override
  void paint(Canvas c, Size s) {
    final d = s.width, r = d / 2, o = Offset(r, r), t = max(2.0, d * .07), ring = r + t * .28;
    void arc(Shader? sh, {Color? col, double? w, double? rad}) => c.drawCircle(
        o,
        rad ?? ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w ?? t
          ..color = col ?? Colors.black
          ..shader = sh);
    Offset at(double deg, [double k = 1]) => o + Offset(cos(deg * pi / 180), sin(deg * pi / 180)) * ring * k;
    final box = Rect.fromCircle(center: o, radius: ring + t);
    Shader sweep(List<int> l) => SweepGradient(colors: [...l, l.first].map((x) => _c(x)).toList()).createShader(box);
    final wh = Paint()..color = Colors.white;
    switch (k) {
      case 'gold':
        arc(sweep([0xF9E29A, 0xD79B22, 0xFFF3C4, 0xC98A17]));
        arc(null, col: _c(0x9A6A10, .35), w: max(1, t * .14), rad: ring + t * .5);
        for (final a in [-90.0, 30.0, 150.0]) {
          c.drawPath(ScenePainter.star5(at(a), t * 1.15, inner: .4, n: 4), wh);
          c.drawPath(ScenePainter.star5(at(a), t * .85, inner: .4, n: 4), Paint()..color = _c(0xF2B632));
        }
      case 'hearts':
        arc(sweep([0xFFB3CC, 0xF7779B, 0xFFD0DF, 0xE5598A]));
        for (var i = 0; i < 6; i++) {
          final p = at(-90 + i * 60.0);
          c.drawPath(shapePath('heart', p.dx, p.dy, t * 1.5), wh);
          c.drawPath(shapePath('heart', p.dx, p.dy, t * 1.12), Paint()..color = _c(i.isEven ? 0xE5484D : 0xF7779B));
        }
      case 'stars':
        arc(sweep([0x8A5CF5, 0x5A3CC8, 0xB59BFF, 0x6E3FD9]));
        for (var i = 0; i < 7; i++) {
          final p = at(-90 + i * 360 / 7);
          c.drawPath(shapePath('star', p.dx, p.dy, t * 1.5), wh);
          c.drawPath(shapePath('star', p.dx, p.dy, t * 1.08), Paint()..color = _c(0xFFC93C));
        }
      case 'flowers':
        arc(null, col: _c(0x7DBE6A), w: t * .55);
        const cs = [0xFF8FB1, 0xFFC94D, 0xB58CF2, 0xFF9E6B, 0x7CC9EA];
        for (var i = 0; i < 10; i++) {
          final p = at(-90 + i * 36.0);
          if (i.isEven) {
            c.drawPath(shapePath('flower', p.dx, p.dy, t * 1.25), Paint()..color = _c(cs[i ~/ 2]));
            c.drawCircle(p, t * .42, Paint()..color = _c(0xFFF2B0));
          } else {
            c.save();
            c.translate(p.dx, p.dy);
            c.rotate((-90 + i * 36.0) * pi / 180);
            c.drawOval(Rect.fromCenter(center: Offset.zero, width: t * .7, height: t * 1.6), Paint()..color = _c(0x58A14E));
            c.restore();
          }
        }
      case 'crown':
        arc(sweep([0xB59BFF, 0x8A5CF5, 0xE3D8FF, 0x6E3FD9]));
        final w = d * .5, y = r - ring - t * .1;
        Path cr(double g) => Path()
          ..moveTo(r - w / 2 - g, y + g)
          ..lineTo(r - w / 2 - t * .25 - g, y - d * .17 - g)
          ..lineTo(r - w / 4, y - d * .08 - g)
          ..lineTo(r, y - d * .23 - g)
          ..lineTo(r + w / 4, y - d * .08 - g)
          ..lineTo(r + w / 2 + t * .25 + g, y - d * .17 - g)
          ..lineTo(r + w / 2 + g, y + g)
          ..close();
        c.drawPath(cr(t * .28), wh);
        c.drawPath(cr(0), Paint()..shader = LinearGradient(colors: [_c(0xFFE08A), _c(0xEFA822)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(Rect.fromLTWH(r - w / 2, y - d * .23, w, d * .23)));
        for (final g in [(0.0, 0xE5484D), (-w * .28, 0x35C39A), (w * .28, 0x42A5F5)]) {
          c.drawCircle(Offset(r + g.$1, y - d * .035), max(1.4, d * .022), Paint()..color = _c(g.$2));
        }
      case 'rainbow':
        const cs = [0xF25F5C, 0xFF9F45, 0xFFD93D, 0x4CC38A, 0x42A5F5, 0x8A5CF5];
        arc(SweepGradient(transform: const GradientRotation(-pi / 2), colors: [...cs, cs.first].map((x) => _c(x)).toList()).createShader(box), w: t * 1.15);
      case 'ball':
        arc(null, col: _c(0x2E9E5B));
        for (var i = 0; i < 24; i++) {
          if (i.isEven) c.drawArc(Rect.fromCircle(center: o, radius: ring), i * pi / 12, pi / 12, false, Paint()..style = PaintingStyle.stroke..strokeWidth = t..color = _c(0x54C07E));
        }
        final p = at(48, 1.0), b = t * 2.1;
        c.drawCircle(p, b + t * .22, Paint()..color = _c(0x1B2333, .9));
        c.drawCircle(p, b, wh);
        c.save();
        c.clipPath(Path()..addOval(Rect.fromCircle(center: p, radius: b)));
        c.drawPath(ScenePainter.star5(p, b * .42, inner: .81, n: 5), Paint()..color = _c(0x1B2333));
        for (var i = 0; i < 5; i++) {
          final a = -pi / 2 + i * 2 * pi / 5, q = p + Offset(cos(a), sin(a)) * b * .98;
          c.drawCircle(q, b * .3, Paint()..color = _c(0x1B2333));
          c.drawLine(p + Offset(cos(a), sin(a)) * b * .4, q, Paint()..color = _c(0x1B2333)..strokeWidth = max(.8, b * .09));
        }
        c.restore();
      case 'moon':
        arc(sweep([0x3A1F78, 0x6A3AA0, 0x2A1560, 0x7C4DC4]));
        final p = at(-42);
        c.drawCircle(p, t * 2.05, Paint()..color = _c(0x2A1560));
        ScenePainter.crescent(c, p + Offset(-t * .15, t * .1), t * 1.4, _c(0xFFD97A));
        for (final a in [100.0, 150.0, 205.0, 250.0]) {
          c.drawPath(ScenePainter.star5(at(a), t * .62, inner: .36, n: 4), Paint()..color = _c(0xFFE9B0));
        }
      case 'sadu':
        arc(null, col: _c(0x9E2F28), w: t * 1.3);
        arc(null, col: _c(0x241515), w: t * .22, rad: ring + t * .62);
        arc(null, col: _c(0x241515), w: t * .22, rad: ring - t * .62);
        for (var i = 0; i < 20; i++) {
          c.save();
          c.translate(at(i * 18.0).dx, at(i * 18.0).dy);
          c.rotate(i * 18 * pi / 180);
          c.drawPath(Path()..moveTo(-t * .42, 0)..lineTo(0, -t * .5)..lineTo(t * .42, 0)..lineTo(0, t * .5)..close(), Paint()..color = i.isEven ? Colors.white : _c(0xF0A23C));
          c.restore();
        }
      case 'ice':
        arc(sweep([0xCDE9FF, 0x7CC1F2, 0xF2FAFF, 0x57A5E0]));
        for (var i = 0; i < 6; i++) {
          final p = at(-90 + i * 60.0), z = t * 1.05;
          c.drawCircle(p, z * 1.12, wh);
          for (var j = 0; j < 3; j++) {
            final v = Offset(cos(j * pi / 3), sin(j * pi / 3)) * z * .86;
            c.drawLine(p - v, p + v, Paint()..color = _c(0x3F93D6)..strokeWidth = max(1, t * .24)..strokeCap = StrokeCap.round);
          }
        }
    }
  }
}

/// يلفّ الصورة بالإطار (الإطار يطلع شوي برا الدائرة، والمقاس الأصلي ما يتغيّر)
class Framed extends StatelessWidget {
  final String? k;
  final double size;
  final Widget child;
  const Framed({super.key, required this.k, required this.size, required this.child});
  @override
  Widget build(BuildContext context) {
    if (k == null || !frames.any((x) => x.$1 == k)) return child;
    return SizedBox(width: size, height: size, child: Stack(clipBehavior: Clip.none, children: [child, Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: FramePainter(k!))))]));
  }
}

/// شبكة اختيار الإطار. pic: صورة الفرد بدون إطار
class FramePicker extends StatelessWidget {
  final String? cur;
  final Widget Function(double size) pic;
  final ValueChanged<String?> onPick;
  const FramePicker({super.key, required this.cur, required this.pic, required this.onPick});
  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 8,
        childAspectRatio: .8,
        children: [
          for (final x in <(String?, String)>[(null, 'بدون'), ...frames])
            GestureDetector(
              onTap: () => onPick(x.$1),
              child: Container(
                decoration: BoxDecoration(color: cur == x.$1 ? C.brandSoft : Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: cur == x.$1 ? C.brand : C.line, width: cur == x.$1 ? 2.5 : 1)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Framed(k: x.$1, size: 50, child: pic(50)),
                  const SizedBox(height: 8),
                  Text(x.$2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
        ],
      );
}
