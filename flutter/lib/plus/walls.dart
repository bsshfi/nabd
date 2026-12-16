import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/state.dart';
import '../core/store.dart';
import '../screens/chat_extras.dart';
import 'plus.dart';

/* ✚ خلفيات بلس: مشاهد مرسومة بالكود (بدون صور)، أو صورة من جهازك */

/// (الرمز، الاسم، غامقة؟)
const plusWalls = [
  ('sahra', 'ليل الصحراء', true), ('shuruq', 'شروق', false), ('bahr', 'البحر', false), ('fada', 'الفضاء', true),
  ('rawda', 'الروضة', false), ('sadu', 'السدو', false), ('najd', 'نجد', false), ('halwa', 'حلوى', false),
  ('ramadan', 'رمضان', true), ('eid', 'العيد', false), ('shafaq', 'الشفق', true), ('thalj', 'ثلج', false),
];

bool isPlusWall(String k) => k == 'photo' || plusWalls.any((w) => w.$1 == k);
String _me() => '${S.I.me}';
String wallFileId(String chat) => 'wall-${_me()}-${chat.replaceAll(':', '_')}';
double wallDim(String chat) => ((Store.get('wpd:${_me()}:$chat') as num?) ?? .18).toDouble();

/// الخلفية الفعلية: خلفيات بلس ترجع للنقاط لو بلس مو مفتوح
String realWall(String chat) {
  final k = wallOf(chat);
  return isPlusWall(k) && !Plus.on ? 'dots' : k;
}

bool wallDark(String chat) {
  final k = realWall(chat);
  return k == 'photo' || plusWalls.any((w) => w.$1 == k && w.$3);
}

bool wallBusy(String chat) => isPlusWall(realWall(chat));

class ChatWall extends StatelessWidget {
  final String chat;
  final Widget child;
  const ChatWall({super.key, required this.chat, required this.child});
  @override
  Widget build(BuildContext context) {
    final k = realWall(chat);
    if (k == 'photo') {
      final f = Store.mediaFile(wallFileId(chat));
      if (f.existsSync()) {
        return Stack(fit: StackFit.expand, children: [
          Image.file(File(f.path), key: ValueKey(f.lastModifiedSync()), fit: BoxFit.cover, gaplessPlayback: true),
          ColoredBox(color: Colors.black.withValues(alpha: wallDim(chat))),
          child,
        ]);
      }
    }
    if (isPlusWall(k) && k != 'photo') {
      return Stack(fit: StackFit.expand, children: [RepaintBoundary(child: CustomPaint(painter: ScenePainter(k))), child]);
    }
    return CustomPaint(painter: WallPainter(k == 'photo' ? 'dots' : k, wallColor(chat)), child: child);
  }
}

Color _c(int v, [double a = 1]) => Color(0xFF000000 | v).withValues(alpha: a);

class ScenePainter extends CustomPainter {
  final String k;
  const ScenePainter(this.k);

  @override
  bool shouldRepaint(ScenePainter o) => o.k != k;

  static void _grad(Canvas c, Size s, List<int> cs, [List<double>? st]) {
    final r = Offset.zero & s;
    c.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: cs.map(_c).toList(), stops: st).createShader(r));
  }

  /// تلال ناعمة: y0 ارتفاع الخط، amp التموّج
  static void _hill(Canvas c, Size s, double y0, double amp, double ph, Color col, {double freq = 1.3}) {
    final p = Path()..moveTo(0, s.height);
    for (var i = 0; i <= 40; i++) {
      final x = s.width * i / 40;
      p.lineTo(x, y0 + sin(i / 40 * pi * 2 * freq + ph) * amp + sin(i / 40 * pi * 2 * freq * 2.1 + ph * 2) * amp * .3);
    }
    p
      ..lineTo(s.width, s.height)
      ..close();
    c.drawPath(p, Paint()..color = col);
  }

  static void _stars(Canvas c, Size s, int n, int seed, {double to = .7, double a = .9}) {
    final r = Random(seed), p = Paint();
    for (var i = 0; i < n; i++) {
      p.color = Colors.white.withValues(alpha: a * (.35 + r.nextDouble() * .65));
      c.drawCircle(Offset(r.nextDouble() * s.width, r.nextDouble() * s.height * to), .6 + r.nextDouble() * 1.3, p);
    }
  }

  static void crescent(Canvas c, Offset o, double r, Color col, {Color? glow}) {
    if (glow != null) c.drawCircle(o, r * 2.1, Paint()..shader = RadialGradient(colors: [glow, glow.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: r * 2.1)));
    final a = Path()..addOval(Rect.fromCircle(center: o, radius: r)), b = Path()..addOval(Rect.fromCircle(center: o + Offset(r * .46, -r * .2), radius: r * .86));
    c.drawPath(Path.combine(PathOperation.difference, a, b), Paint()..color = col);
  }

  static Path star5(Offset o, double r, {double inner = .45, int n = 5, double rot = 0}) {
    final p = Path();
    for (var i = 0; i < n * 2; i++) {
      final a = -pi / 2 + rot + i * pi / n, rr = i.isOdd ? r * inner : r;
      final q = o + Offset(cos(a) * rr, sin(a) * rr);
      i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
    }
    return p..close();
  }

  static void _cloud(Canvas c, Offset o, double w, Color col) {
    final p = Paint()..color = col, h = w * .36;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: w, height: h * .62), Radius.circular(h)), p);
    c.drawCircle(o + Offset(-w * .18, -h * .28), h * .42, p);
    c.drawCircle(o + Offset(w * .1, -h * .42), h * .56, p);
  }

  static void lantern(Canvas c, Offset top, double h, Color body, {double cord = 60}) {
    final w = h * .46, x = top.dx, y = top.dy + cord;
    c.drawLine(top, Offset(x, y), Paint()..color = body.withValues(alpha: .7)..strokeWidth = 1.2);
    final glow = Offset(x, y + h * .52);
    c.drawCircle(glow, h * .75, Paint()..shader = RadialGradient(colors: [_c(0xFFD36B, .38), _c(0xFFD36B, 0)]).createShader(Rect.fromCircle(center: glow, radius: h * .75)));
    final p = Paint()..color = body;
    c.drawPath(Path()..moveTo(x - w * .5, y + h * .24)..quadraticBezierTo(x, y - h * .02, x + w * .5, y + h * .24)..close(), p);
    final g = Rect.fromLTWH(x - w * .42, y + h * .26, w * .84, h * .5);
    c.drawRRect(RRect.fromRectAndRadius(g, Radius.circular(w * .16)), Paint()..shader = LinearGradient(colors: [_c(0xFFF0B8), _c(0xFFC24D)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(g));
    final l = Paint()..color = body..strokeWidth = 1.4..style = PaintingStyle.stroke;
    c.drawRRect(RRect.fromRectAndRadius(g, Radius.circular(w * .16)), l);
    c.drawLine(Offset(x, g.top), Offset(x, g.bottom), l);
    c.drawLine(Offset(g.left, g.center.dy), Offset(g.right, g.center.dy), l);
    c.drawPath(Path()..moveTo(x - w * .46, y + h * .78)..lineTo(x + w * .46, y + h * .78)..lineTo(x + w * .26, y + h * .92)..lineTo(x - w * .26, y + h * .92)..close(), p);
  }

  static void balloon(Canvas c, Offset o, double r, Color col) {
    c.drawPath(Path()..moveTo(o.dx, o.dy + r * 1.2)..quadraticBezierTo(o.dx + r * .4, o.dy + r * 2, o.dx - r * .1, o.dy + r * 2.9), Paint()..color = col.withValues(alpha: .55)..style = PaintingStyle.stroke..strokeWidth = 1.2);
    final b = Rect.fromCenter(center: o, width: r * 1.8, height: r * 2.2);
    c.drawOval(b, Paint()..color = col);
    c.drawPath(Path()..moveTo(o.dx, o.dy + r * 1.05)..lineTo(o.dx - r * .16, o.dy + r * 1.28)..lineTo(o.dx + r * .16, o.dy + r * 1.28)..close(), Paint()..color = col);
    c.drawOval(Rect.fromCenter(center: o + Offset(-r * .36, -r * .46), width: r * .34, height: r * .58), Paint()..color = Colors.white.withValues(alpha: .4));
  }

  @override
  void paint(Canvas c, Size s) {
    c.save();
    c.clipRect(Offset.zero & s);
    final w = s.width, h = s.height, u = w / 390;
    switch (k) {
      case 'sahra':
        _grad(c, s, [0x14123A, 0x2E2266, 0x6B3F86, 0xC46A6A], [0, .42, .72, 1]);
        _stars(c, s, 90, 7);
        crescent(c, Offset(w * .78, h * .14), 24 * u, _c(0xFFEFC9), glow: _c(0xFFE7B0, .25));
        _hill(c, s, h * .80, 20 * u, .4, _c(0x5A3468));
        _hill(c, s, h * .87, 18 * u, 2.2, _c(0x442755), freq: 1);
        // بيت شعر ونار
        final t = Offset(w * .25, h * .875);
        c.drawPath(Path()..moveTo(t.dx - 46 * u, t.dy + 22 * u)..lineTo(t.dx - 30 * u, t.dy - 2 * u)..lineTo(t.dx - 8 * u, t.dy - 12 * u)..lineTo(t.dx + 16 * u, t.dy - 10 * u)..lineTo(t.dx + 46 * u, t.dy + 22 * u)..close(), Paint()..color = _c(0x1B1030));
        c.drawPath(Path()..moveTo(t.dx - 6 * u, t.dy + 22 * u)..lineTo(t.dx + 3 * u, t.dy + 2 * u)..lineTo(t.dx + 14 * u, t.dy + 22 * u)..close(), Paint()..color = _c(0xFFB45C));
        final f = Offset(w * .46, h * .905);
        c.drawCircle(f, 34 * u, Paint()..shader = RadialGradient(colors: [_c(0xFFA94D, .45), _c(0xFFA94D, 0)]).createShader(Rect.fromCircle(center: f, radius: 34 * u)));
        c.drawPath(Path()..moveTo(f.dx, f.dy - 13 * u)..quadraticBezierTo(f.dx + 10 * u, f.dy, f.dx, f.dy + 6 * u)..quadraticBezierTo(f.dx - 10 * u, f.dy, f.dx, f.dy - 13 * u), Paint()..color = _c(0xFFC566));
        _hill(c, s, h * .95, 12 * u, 4, _c(0x2C1840), freq: .8);
      case 'shuruq':
        _grad(c, s, [0xFFE9D6, 0xFFD3B8, 0xFFB79B, 0xF79C86], [0, .4, .75, 1]);
        final o = Offset(w * .5, h * .70);
        c.drawCircle(o, 130 * u, Paint()..shader = RadialGradient(colors: [_c(0xFFF6D8, .95), _c(0xFFF6D8, 0)]).createShader(Rect.fromCircle(center: o, radius: 130 * u)));
        c.drawCircle(o, 44 * u, Paint()..color = _c(0xFFF3CF));
        _cloud(c, Offset(w * .22, h * .16), 90 * u, _c(0xFFFFFF, .55));
        _cloud(c, Offset(w * .8, h * .28), 70 * u, _c(0xFFFFFF, .45));
        _hill(c, s, h * .78, 16 * u, 1, _c(0xF08E73));
        _hill(c, s, h * .85, 18 * u, 2.6, _c(0xDD7462), freq: 1);
        _hill(c, s, h * .93, 12 * u, 4.4, _c(0xC45E58), freq: .9);
      case 'bahr':
        _grad(c, s, [0xE4F7FF, 0xB9E6F8, 0x7CC9EA, 0x3E97CB], [0, .45, .78, 1]);
        final r = Random(3);
        for (var i = 0; i < 26; i++) {
          final b = Offset(r.nextDouble() * w, h * (.2 + r.nextDouble() * .75)), rr = (3 + r.nextDouble() * 9) * u;
          c.drawCircle(b, rr, Paint()..color = Colors.white.withValues(alpha: .32)..style = PaintingStyle.stroke..strokeWidth = 1.4);
          c.drawCircle(b + Offset(-rr * .3, -rr * .3), rr * .2, Paint()..color = Colors.white.withValues(alpha: .6));
        }
        void fish(Offset o, double z, Color col, bool flip) {
          c.save();
          c.translate(o.dx, o.dy);
          c.scale(flip ? -z : z, z);
          c.drawOval(Rect.fromCenter(center: Offset.zero, width: 30, height: 17), Paint()..color = col);
          c.drawPath(Path()..moveTo(13, 0)..lineTo(24, -8)..lineTo(24, 8)..close(), Paint()..color = col);
          c.drawCircle(const Offset(-8, -2), 2, Paint()..color = Colors.white);
          c.drawCircle(const Offset(-8.4, -2), 1, Paint()..color = _c(0x1B2333));
          c.restore();
        }
        fish(Offset(w * .2, h * .34), u, _c(0xFF9B5C, .85), false);
        fish(Offset(w * .76, h * .52), u * 1.2, _c(0xFFD15C, .85), true);
        fish(Offset(w * .34, h * .7), u * .9, _c(0xF27FA4, .8), true);
        _hill(c, s, h * .86, 9 * u, 0, _c(0x2F86BD, .55), freq: 2.4);
        _hill(c, s, h * .92, 9 * u, 2, _c(0x2575AC, .7), freq: 2.1);
      case 'fada':
        _grad(c, s, [0x0B1030, 0x171A4A, 0x2A1F63]);
        for (final n in [(.15, .3, 0x7A4BE0), (.9, .62, 0x2F7BD6), (.3, .92, 0xC247A8)]) {
          final o = Offset(w * n.$1, h * n.$2);
          c.drawCircle(o, 170 * u, Paint()..shader = RadialGradient(colors: [_c(n.$3, .30), _c(n.$3, 0)]).createShader(Rect.fromCircle(center: o, radius: 170 * u)));
        }
        _stars(c, s, 150, 11, to: 1);
        final pl = Offset(w * .78, h * .2);
        c.drawCircle(pl, 34 * u, Paint()..shader = LinearGradient(colors: [_c(0xFFC98A), _c(0xE0766B)]).createShader(Rect.fromCircle(center: pl, radius: 34 * u)));
        c.save();
        c.translate(pl.dx, pl.dy);
        c.rotate(-.35);
        c.drawArc(Rect.fromCenter(center: Offset.zero, width: 112 * u, height: 26 * u), -.15, pi + .3, false, Paint()..color = _c(0xFFE7C2, .85)..style = PaintingStyle.stroke..strokeWidth = 5 * u);
        c.restore();
        final p2 = Offset(w * .16, h * .7);
        c.drawCircle(p2, 20 * u, Paint()..shader = LinearGradient(colors: [_c(0x8FE3D6), _c(0x3C8FB8)]).createShader(Rect.fromCircle(center: p2, radius: 20 * u)));
        c.drawPath(star5(Offset(w * .5, h * .44), 7 * u, inner: .3, n: 4), Paint()..color = Colors.white.withValues(alpha: .9));
        c.drawPath(star5(Offset(w * .3, h * .12), 5 * u, inner: .3, n: 4), Paint()..color = Colors.white.withValues(alpha: .8));
      case 'rawda':
        _grad(c, s, [0xE6F6FF, 0xE9FBEA, 0xC9EFC0]);
        _cloud(c, Offset(w * .24, h * .12), 100 * u, _c(0xFFFFFF, .9));
        _cloud(c, Offset(w * .8, h * .24), 80 * u, _c(0xFFFFFF, .8));
        _hill(c, s, h * .76, 22 * u, .6, _c(0xB5E2A4));
        _hill(c, s, h * .84, 18 * u, 2.4, _c(0x94D184), freq: 1);
        _hill(c, s, h * .92, 14 * u, 4, _c(0x74BD69), freq: .9);
        final r = Random(21), cs = [0xFF8FB1, 0xFFC94D, 0xFFFFFF, 0xB58CF2, 0xFF9E6B];
        for (var i = 0; i < 24; i++) {
          final o = Offset(r.nextDouble() * w, h * (.83 + r.nextDouble() * .16)), z = (3 + r.nextDouble() * 2.4) * u, col = _c(cs[r.nextInt(cs.length)]);
          c.drawLine(o, o + Offset(0, z * 3.2), Paint()..color = _c(0x4C9A48)..strokeWidth = 1.5);
          for (var j = 0; j < 5; j++) {
            c.drawCircle(o + Offset(cos(j * pi * .4) * z, sin(j * pi * .4) * z), z * .72, Paint()..color = col);
          }
          c.drawCircle(o, z * .6, Paint()..color = _c(0xFFB300));
        }
      case 'sadu':
        _grad(c, s, [0xFBF1EA, 0xF7E7DD]);
        final band = 74 * u, red = _c(0xB3392F, .20), blk = _c(0x2A1A1A, .16), org = _c(0xE08A3C, .22);
        for (var y = -10 * u; y < h; y += band * 2) {
          c.drawRect(Rect.fromLTWH(0, y, w, 3 * u), Paint()..color = blk);
          c.drawRect(Rect.fromLTWH(0, y + band - 3 * u, w, 3 * u), Paint()..color = blk);
          final z = 26 * u, cy = y + band / 2;
          for (var x = 0.0; x < w + z; x += z * 1.5) {
            c.drawPath(Path()..moveTo(x, cy - z * .9)..lineTo(x + z * .7, cy)..lineTo(x, cy + z * .9)..lineTo(x - z * .7, cy)..close(), Paint()..color = red);
            c.drawPath(Path()..moveTo(x, cy - z * .42)..lineTo(x + z * .33, cy)..lineTo(x, cy + z * .42)..lineTo(x - z * .33, cy)..close(), Paint()..color = _c(0xFFFFFF, .75));
          }
          final y2 = y + band + band / 2;
          for (var x = 0.0; x < w + 14 * u; x += 14 * u) {
            c.drawPath(Path()..moveTo(x, y2 + 8 * u)..lineTo(x + 7 * u, y2 - 8 * u)..lineTo(x + 14 * u, y2 + 8 * u)..close(), Paint()..color = org);
          }
        }
      case 'najd':
        _grad(c, s, [0xF9E9D2, 0xF1D6B4, 0xE4BE94]);
        final p = Paint()..color = _c(0xFFFFFF, .55), q = Paint()..color = _c(0xA86B3C, .16);
        for (var row = 0; row * 92 * u < h; row++) {
          final y = 26 * u + row * 92 * u;
          if (row.isEven) {
            for (var x = 8 * u; x < w; x += 22 * u) {
              c.drawPath(Path()..moveTo(x, y + 16 * u)..lineTo(x + 8 * u, y)..lineTo(x + 16 * u, y + 16 * u)..close(), q);
            }
          } else {
            for (var x = 30 * u; x < w; x += 66 * u) {
              c.drawPath(Path()..moveTo(x - 10 * u, y + 26 * u)..lineTo(x - 10 * u, y + 6 * u)..quadraticBezierTo(x, y - 10 * u, x + 10 * u, y + 6 * u)..lineTo(x + 10 * u, y + 26 * u)..close(), q);
              c.drawCircle(Offset(x + 33 * u, y + 12 * u), 4 * u, p);
            }
          }
        }
        // شرفات القصر
        final by = h - 64 * u, col = _c(0xC08A57, .55);
        c.drawRect(Rect.fromLTWH(0, by + 22 * u, w, 60 * u), Paint()..color = col);
        for (var x = 0.0; x < w; x += 30 * u) {
          c.drawPath(Path()..moveTo(x, by + 22 * u)..lineTo(x + 6 * u, by + 10 * u)..lineTo(x + 11 * u, by + 10 * u)..lineTo(x + 15 * u, by)..lineTo(x + 19 * u, by + 10 * u)..lineTo(x + 24 * u, by + 10 * u)..lineTo(x + 30 * u, by + 22 * u)..close(), Paint()..color = col);
        }
      case 'halwa':
        _grad(c, s, [0xFFF0F6, 0xF3ECFF, 0xE8F7FF]);
        final r = Random(5), cs = [0xFF9CC2, 0xFFD36E, 0x9BE0C8, 0xB9A2F5, 0x8EC9FF];
        var i = 0;
        for (var y = 34 * u; y < h + 40 * u; y += 78 * u) {
          for (var x = (i.isEven ? 40 : 84) * u; x < w + 30 * u; x += 96 * u) {
            final o = Offset(x + (r.nextDouble() - .5) * 18 * u, y + (r.nextDouble() - .5) * 14 * u), col = _c(cs[r.nextInt(5)], .55), t = r.nextInt(4);
            c.save();
            c.translate(o.dx, o.dy);
            c.rotate((r.nextDouble() - .5) * .8);
            c.scale(u);
            final pa = Paint()..color = col, wh = Paint()..color = Colors.white.withValues(alpha: .7)..style = PaintingStyle.stroke..strokeWidth = 2.4;
            if (t == 0) {
              c.drawLine(const Offset(0, 8), const Offset(0, 30), Paint()..color = _c(0xFFFFFF, .9)..strokeWidth = 3.4);
              c.drawCircle(Offset.zero, 13, pa);
              c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 7), 0, 4.4, false, wh);
            } else if (t == 1) {
              c.drawPath(Path()..moveTo(-9, 2)..lineTo(0, 26)..lineTo(9, 2)..close(), Paint()..color = _c(0xF2C28B, .7));
              c.drawCircle(const Offset(0, -4), 11.5, pa);
            } else if (t == 2) {
              c.drawPath(Path()..moveTo(-11, 0)..lineTo(-22, -8)..lineTo(-22, 8)..close(), pa);
              c.drawPath(Path()..moveTo(11, 0)..lineTo(22, -8)..lineTo(22, 8)..close(), pa);
              c.drawCircle(Offset.zero, 12, pa);
              c.drawLine(const Offset(-5, -9), const Offset(5, 9), wh);
            } else {
              c.drawCircle(Offset.zero, 13, Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = 9);
            }
            c.restore();
          }
          i++;
        }
      case 'ramadan':
        _grad(c, s, [0x1C1147, 0x3A1F78, 0x6A3AA0]);
        _stars(c, s, 70, 33, to: .95, a: .7);
        crescent(c, Offset(w * .22, h * .2), 34 * u, _c(0xFFDD93), glow: _c(0xFFDD93, .28));
        lantern(c, Offset(w * .62, 0), 62 * u, _c(0xE7A93F), cord: 46 * u);
        lantern(c, Offset(w * .84, 0), 50 * u, _c(0xD98C3A), cord: 112 * u);
        lantern(c, Offset(w * .42, 0), 40 * u, _c(0xF0BE5E), cord: 24 * u);
        // مآذن وقباب
        final col = _c(0x24104F), by = h * .93;
        final p = Path()..addRect(Rect.fromLTWH(0, by, w, h - by));
        void dome(double x, double r) => p..addArc(Rect.fromCircle(center: Offset(x, by + 2), radius: r), pi, pi)..addRect(Rect.fromLTWH(x - 1.4 * u, by - r - 12 * u, 2.8 * u, 14 * u));
        void minaret(double x, double ht) => p..addRect(Rect.fromLTWH(x - 6 * u, by - ht, 12 * u, ht + 4))..addRect(Rect.fromLTWH(x - 9 * u, by - ht * .72, 18 * u, 5 * u))..addPath(Path()..moveTo(x - 7 * u, by - ht)..lineTo(x, by - ht - 20 * u)..lineTo(x + 7 * u, by - ht)..close(), Offset.zero);
        dome(w * .3, 44 * u);
        dome(w * .5, 28 * u);
        dome(w * .78, 36 * u);
        minaret(w * .1, 92 * u);
        minaret(w * .62, 76 * u);
        minaret(w * .94, 100 * u);
        c.drawPath(p, Paint()..color = col);
      case 'eid':
        _grad(c, s, [0xFFF6E3, 0xFFE9EF, 0xEDE7FF]);
        final cs = [0xF7779B, 0xFFB648, 0x6CC7B8, 0x9B7BF0, 0x62A8F2];
        final bl = [(.12, .16, 22), (.28, .08, 16), (.86, .13, 24), (.7, .2, 17), (.08, .52, 15), (.93, .46, 17)];
        for (var i = 0; i < bl.length; i++) {
          balloon(c, Offset(w * bl[i].$1, h * bl[i].$2), bl[i].$3 * u, _c(cs[i % 5], .62));
        }
        final r = Random(9);
        for (var i = 0; i < 80; i++) {
          c.save();
          c.translate(r.nextDouble() * w, r.nextDouble() * h);
          c.rotate(r.nextDouble() * pi);
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 7 * u, height: 3.4 * u), const Radius.circular(2)), Paint()..color = _c(cs[r.nextInt(5)], .42));
          c.restore();
        }
        crescent(c, Offset(w * .5, h * .9), 26 * u, _c(0xF5B83D, .5));
      case 'shafaq':
        _grad(c, s, [0x071B33, 0x0E2F4A, 0x14364A]);
        _stars(c, s, 80, 17, to: .9, a: .75);
        for (final b in [(0.26, 0x4DF0B0, .34, .2), (.36, 0x5AC8FF, .26, 1.6), (.46, 0xB07BFF, .28, 3.1)]) {
          final p = Path()..moveTo(0, h * b.$1);
          for (var i = 0; i <= 30; i++) {
            p.lineTo(w * i / 30, h * b.$1 + sin(i / 30 * pi * 2.2 + b.$4) * 46 * u);
          }
          for (var i = 30; i >= 0; i--) {
            p.lineTo(w * i / 30, h * (b.$1 + .26) + sin(i / 30 * pi * 2.2 + b.$4) * 60 * u);
          }
          final r = Rect.fromLTWH(0, h * b.$1 - 50 * u, w, h * .34);
          c.drawPath(p..close(), Paint()..maskFilter = MaskFilter.blur(BlurStyle.normal, 16 * u)..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_c(b.$2, b.$3), _c(b.$2, 0)]).createShader(r));
        }
        void mt(double y, double z, int seed, int col) {
          final r = Random(seed), p = Path()..moveTo(0, h);
          var x = -20 * u;
          p.lineTo(0, y);
          while (x < w + 40 * u) {
            x += (30 + r.nextDouble() * 34) * u;
            p.lineTo(x, y - (z * (.4 + r.nextDouble() * .6)));
            x += (26 + r.nextDouble() * 30) * u;
            p.lineTo(x, y);
          }
          c.drawPath(p..lineTo(w + 60 * u, h)..close(), Paint()..color = _c(col));
        }
        mt(h * .88, 74 * u, 4, 0x0C2438);
        mt(h * .95, 52 * u, 8, 0x081827);
      case 'thalj':
        _grad(c, s, [0xEAF4FF, 0xDCEBFB, 0xF4F9FF]);
        final r = Random(14);
        for (var i = 0; i < 34; i++) {
          final o = Offset(r.nextDouble() * w, r.nextDouble() * h * .9), z = (4 + r.nextDouble() * 9) * u;
          final p = Paint()..color = _c(0x7FB2E6, .42)..strokeWidth = 1.5..strokeCap = StrokeCap.round;
          for (var j = 0; j < 3; j++) {
            final d = Offset(cos(j * pi / 3) * z, sin(j * pi / 3) * z);
            c.drawLine(o - d, o + d, p);
            for (final g in [.6, -.6]) {
              final m = o + d * g, n = Offset(-d.dy, d.dx) * .22;
              c.drawLine(m, m + d * (g > 0 ? .25 : -.25) + n, p);
              c.drawLine(m, m + d * (g > 0 ? .25 : -.25) - n, p);
            }
          }
        }
        _hill(c, s, h * .88, 14 * u, 1.4, _c(0xFFFFFF, .9));
        _hill(c, s, h * .94, 12 * u, 3.4, _c(0xFFFFFF), freq: .9);
    }
    c.restore();
  }
}
