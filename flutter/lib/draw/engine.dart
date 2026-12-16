import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:path_drawing/path_drawing.dart';

/* نبض — محرّك الرسم (نسخة من draw.js حق الويب: نفس العمليات ونفس الترميز) */

/// بيانات الرسم من الويب (tool/gen_draw.cjs)
class DData {
  static Map<String, dynamic> pages = {};
  static List<String> order = [];
  static List lessons = [];
  static List<String> colors = [];
  static List palette = [];
  static List<String> bgs = [];
  static List<String> letters = [];
  static List<String> digits = [];
  static bool _ok = false;
  static Future<void> load() async {
    if (_ok) return;
    final j = jsonDecode(await rootBundle.loadString('assets/draw/data.json')) as Map<String, dynamic>;
    pages = Map<String, dynamic>.from(j['pages']);
    order = List<String>.from(j['order']);
    lessons = j['lessons'] as List;
    colors = List<String>.from(j['colors']);
    palette = j['palette'] as List;
    bgs = List<String>.from(j['bgs']);
    letters = List<String>.from(j['letters']);
    digits = List<String>.from(j['digits']);
    _ok = true;
  }

  static final Map<String, Path> _paths = {};
  static Path path(String d) => _paths.putIfAbsent(d, () {
        try {
          return parseSvgPathData(d);
        } catch (_) {
          return Path();
        }
      });
}

const kBrushes = [
  ['pen', '✏️', 'قلم'], ['crayon', '🖍️', 'شمع'], ['glitter', '✨', 'لمعة'], ['spray', '💨', 'بخاخ'], ['water', '💧', 'مائي'], ['pattern', '⭐', 'رشّة أشكال'],
  ['rainbow', '🌈', 'قوس قزح'], ['glow', '💡', 'نيون'], ['fill', '🪣', 'تعبئة'], ['shape', '🔷', 'أشكال'], ['erase', '🧽', 'ممحاة'],
];
/// ✚ فُرش نبض بلس (اللي ما عنده بلس يشوفها في الرسمة عادي، لأن الرسمة تنرسل صورة)
const kPlusBrushes = [['sadu', '🪢', 'سدو'], ['bubble', '🫧', 'فقاعات'], ['vine', '🌷', 'أغصان']];
bool isPlusBrush(String? b) => kPlusBrushes.any((x) => x[0] == b);
const kPats = [['star', '⭐'], ['heart', '❤️'], ['flower', '🌸'], ['dot', '⚪'], ['rb', '🌈']];
const kShapes = [['circle', '⚪', 'دائرة'], ['rect', '⬜', 'مربع'], ['star', '⭐', 'نجمة'], ['heart', '❤️', 'قلب'], ['tri', '🔺', 'مثلث'], ['line', '➖', 'خط']];
const kSizes = [.012, .026, .05, .09];
const kCats = [['learn', '👣 تعلّم ترسم'], ['abc', '✏️ الحروف والأرقام'], ['h', '🐪 تراثنا'], ['a', '🐱 حيوانات'], ['v', '🚀 فضاء ومركبات'], ['n', '🌈 أشياء حلوة'], ['fam', '👨‍👩‍👧 العائلة'], ['photo', '📷 صورتك'], ['bg', '🎨 لون الورقة']];
const _spark = [Color(0xFFFFD54A), Color(0xFFFFFFFF), Color(0xFFFF8AD8), Color(0xFF8AE8FF), Color(0xFFB9F27C)];

Color hx(String? c) {
  if (c == null || c.length < 7) return const Color(0xFF1B2333);
  return Color(0xFF000000 | int.parse(c.substring(1, 7), radix: 16));
}

/// عملية رسم: s خط · sh شكل · f تعبئة · bg لون الورقة · pg صفحة
class DOp {
  String t;
  String id;
  String? b, c, pt, k;
  double w;
  int m, sd, h;
  List<Offset> p;
  Offset a, bb;
  double x, y;
  List<double>? _d; // المسافة التراكمية (رشّة أشكال)
  int _dW = 0;
  DOp(this.t, {this.id = '', this.b, this.c, this.pt, this.k, this.w = 0, this.m = 0, this.sd = 1, this.h = 0, List<Offset>? p, this.a = Offset.zero, this.bb = Offset.zero, this.x = 0, this.y = 0})
      : p = p ?? [];

  bool get ink => t == 's' || t == 'f' || t == 'sh';

  static int _q(double v) => (v * 1000).round();
  Map<String, dynamic> enc() {
    if (t == 's') {
      final f = <int>[];
      for (final o in p) {
        f..add(_q(o.dx))..add(_q(o.dy));
      }
      return {'t': 's', 'id': id, 'b': b, 'c': c, 'w': _q(w), 'm': m, 'sd': sd, 'h': h, 'pt': pt, 'p': f};
    }
    if (t == 'sh') return {'t': 'sh', 'id': id, 'k': k, 'c': c, 'w': _q(w), 'm': m, 'a': [_q(a.dx), _q(a.dy)], 'b': [_q(bb.dx), _q(bb.dy)]};
    if (t == 'f') return {'t': 'f', 'id': id, 'x': _q(x), 'y': _q(y), 'c': c, 'm': m};
    if (t == 'bg') return {'t': 'bg', 'c': c};
    return {'t': 'pg', 'k': k};
  }

  static DOp dec(Map o) {
    double u(v) => (v as num) / 1000;
    final t = o['t'] as String;
    if (t == 's') {
      final f = (o['p'] as List?) ?? [];
      final p = <Offset>[];
      for (var i = 0; i + 1 < f.length; i += 2) {
        p.add(Offset(u(f[i]), u(f[i + 1])));
      }
      return DOp('s', id: o['id'] ?? '', b: o['b'], c: o['c'], w: u(o['w'] ?? 26), m: o['m'] ?? 0, sd: o['sd'] ?? 1, h: o['h'] ?? 0, pt: o['pt'], p: p);
    }
    if (t == 'sh') {
      final a = o['a'] as List, b = o['b'] as List;
      return DOp('sh', id: o['id'] ?? '', k: o['k'], c: o['c'], w: u(o['w'] ?? 18), m: o['m'] ?? 0, a: Offset(u(a[0]), u(a[1])), bb: Offset(u(b[0]), u(b[1])));
    }
    if (t == 'f') return DOp('f', id: o['id'] ?? '', x: u(o['x']), y: u(o['y']), c: o['c'], m: o['m'] ?? 0);
    if (t == 'bg') return DOp('bg', c: o['c']);
    return DOp('pg', k: o['k']);
  }
}

String encodeOps(List<DOp> ops, double aspect) => jsonEncode({'v': 1, 'r': (aspect * 1000).round() / 1000, 'o': ops.map((o) => o.enc()).toList()});
List<DOp> decodeOps(dynamic s) {
  final d = s is String ? jsonDecode(s) : s;
  final list = d is Map ? (d['o'] as List? ?? []) : d as List;
  return list.map((o) => DOp.dec(o as Map)).toList();
}

/// مولّد أرقام بنفس بذرة الويب (عشان الرسمة تطلع نفسها كل مرة)
double Function() rng(int seed) {
  var s = seed & 0xFFFFFFFF;
  if (s == 0) s = 1;
  return () {
    s = (s * 1664525 + 1013904223) & 0xFFFFFFFF;
    return s / 4294967296;
  };
}

typedef _Mf = Offset Function(double x, double y);
List<_Mf> mirrors(int m, double w, double h) {
  final cx = w / 2, cy = h / 2;
  final f = <_Mf>[(x, y) => Offset(x, y)];
  if (m == 2) {
    f.add((x, y) => Offset(2 * cx - x, y));
  } else if (m == 4) {
    f..add((x, y) => Offset(2 * cx - x, y))..add((x, y) => Offset(x, 2 * cy - y))..add((x, y) => Offset(2 * cx - x, 2 * cy - y));
  } else if (m == 8) {
    f.clear();
    for (var r = 0; r < 4; r++) {
      for (var fl = 0; fl < 2; fl++) {
        final rr = r, ff = fl;
        f.add((x, y) {
          var dx = x - cx, dy = y - cy;
          if (ff == 1) dx = -dx;
          for (var k = 0; k < rr; k++) {
            final t = dx;
            dx = -dy;
            dy = t;
          }
          return Offset(cx + dx, cy + dy);
        });
      }
    }
  }
  return f;
}

Path shapePath(String? k, double x, double y, double r) {
  final p = Path();
  if (k == 'star') {
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5, rr = i.isOdd ? r * .45 : r;
      final px = x + rr * cos(a), py = y + rr * sin(a);
      i == 0 ? p.moveTo(px, py) : p.lineTo(px, py);
    }
    p.close();
  } else if (k == 'heart') {
    final s = r / 12;
    p.moveTo(x, y + 10 * s);
    p.cubicTo(x - 14 * s, y, x - 12 * s, y - 12 * s, x, y - 5 * s);
    p.cubicTo(x + 12 * s, y - 12 * s, x + 14 * s, y, x, y + 10 * s);
    p.close();
  } else if (k == 'flower') {
    for (var j = 0; j < 5; j++) {
      final b = j * pi * 2 / 5;
      p.addOval(Rect.fromCircle(center: Offset(x + r * .55 * cos(b), y + r * .55 * sin(b)), radius: r * .42));
    }
  } else if (k == 'tri') {
    p.moveTo(x, y - r);
    p.lineTo(x + r * .87, y + r * .5);
    p.lineTo(x - r * .87, y + r * .5);
    p.close();
  } else {
    p.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
  }
  return p;
}

Color _hsl(num h, double s, double l) => HSLColor.fromAHSL(1, (h % 360).toDouble(), s, l).toColor();

/// المحرّك: كل الرسم بإحداثيات البكسل (W×H)، والعمليات بإحداثيات ٠..١
class DEngine {
  int W = 2, H = 2;
  List<DOp> ops = [];
  ui.Image? base; // صورة تحت الرسم (صورتك، تعبئة الحرف، رسمة نكمّلها)
  double baseK = 1;
  ui.Image? lines; // خطوط صفحة من صورة (صورتك/العائلة/الحروف)
  ui.Image? img; // الرسمة الحالية (كل العمليات المعتمدة)
  ui.Image? view; // أثناء الخط: img + جزء من الخط
  int bakedTo = 0;
  int ver = 0;

  String bg() {
    for (var i = ops.length - 1; i >= 0; i--) {
      if (ops[i].t == 'bg') return ops[i].c ?? '#FFFFFF';
    }
    return '#FFFFFF';
  }

  String? page() {
    for (var i = ops.length - 1; i >= 0; i--) {
      if (ops[i].t == 'pg') return ops[i].k;
    }
    return null;
  }

  bool get hasInk => ops.any((o) => o.ink);

  void drawLines(Canvas c) {
    final k = page();
    if (k == null) return;
    final pg = DData.pages[k];
    if (pg != null) {
      final sc = min(W, H) / 100 * .92, ox = (W - 100 * sc) / 2, oy = (H - 100 * sc) / 2;
      c.save();
      c.translate(ox, oy);
      c.scale(sc, sc);
      final pa = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF1B2333)
        ..isAntiAlias = true;
      for (final d in (pg['p'] as List)) {
        c.drawPath(DData.path(d as String), pa);
      }
      c.restore();
    } else if (lines != null) {
      final im = lines!;
      final s2 = min(W / im.width, H / im.height) * (k == 'photo' ? 1 : .92), w2 = im.width * s2, h2 = im.height * s2;
      c.drawImageRect(im, Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()), Rect.fromLTWH((W - w2) / 2, (H - h2) / 2, w2, h2), Paint()..filterQuality = FilterQuality.medium);
    }
  }

  void drawBase(Canvas c) {
    final bi = base;
    if (bi == null) return;
    final k0 = min(W / bi.width, H / bi.height) * baseK, w = bi.width * k0, h = bi.height * k0;
    c.drawImageRect(bi, Rect.fromLTWH(0, 0, bi.width.toDouble(), bi.height.toDouble()), Rect.fromLTWH((W - w) / 2, (H - h) / 2, w, h), Paint()..filterQuality = FilterQuality.medium);
  }

  void clear(Canvas c) {
    c.drawRect(Rect.fromLTWH(0, 0, W.toDouble(), H.toDouble()), Paint()..color = hx(bg()));
    drawBase(c);
    drawLines(c);
  }

  /// قطعة من الخط (نفس E.seg في الويب)
  void seg(Canvas ctx, DOp o, int i) {
    final w = W.toDouble(), h = H.toDouble(), P = o.p;
    if (P.isEmpty || i >= P.length) return;
    final lw = max(1.0, o.w * w), fs = mirrors(o.m, w, h);
    final a = P[max(0, i - 1)], b = P[i];
    final ax = a.dx * w, ay = a.dy * h, bx = b.dx * w, by = b.dy * h;
    final R = rng(o.sd * 7919 + i * 104729);
    final dist = sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
    final col = hx(o.c);
    for (final f in fs) {
      final A1 = f(ax, ay), B1 = f(bx, by);
      final x0 = A1.dx, y0 = A1.dy, x1 = B1.dx, y1 = B1.dy;
      void line(Color cl, double lw2, {MaskFilter? mf}) {
        final pa = Paint()
          ..color = cl
          ..strokeWidth = lw2
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..maskFilter = mf;
        ctx.drawLine(Offset(x0, y0), Offset(x1 + (dist > 0 ? 0 : .1), y1), pa);
      }

      void steps(double gap, void Function(double x, double y) fn) {
        final n = max(1, (dist / gap).ceil());
        for (var s = 0; s < n; s++) {
          final t = (s + R()) / n;
          fn(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t);
        }
      }

      final b2 = o.b;
      if (b2 == 'erase') {
        line(hx(bg()), lw);
      } else if (b2 == 'rainbow') {
        line(_hsl(o.h + i * 7, .9, .55), lw);
      } else if (b2 == 'glow') {
        line(col, lw, mf: MaskFilter.blur(BlurStyle.normal, lw * .65));
        line(col, lw);
        line(const Color(0xCCFFFFFF), max(1.5, lw * .35));
      } else if (b2 == 'crayon') {
        final pa = Paint();
        final d = max(1.0, lw * .09);
        steps(max(1.0, lw * .22), (x, y) {
          for (var k = 0; k < 7; k++) {
            final an = R() * 6.283, rr = sqrt(R()) * lw * .5;
            pa.color = col.withValues(alpha: .35 + R() * .45);
            ctx.drawRect(Rect.fromLTWH(x + cos(an) * rr, y + sin(an) * rr, d, d), pa);
          }
        });
      } else if (b2 == 'spray') {
        final pa = Paint();
        steps(max(1.0, lw * .35), (x, y) {
          for (var k = 0; k < 9; k++) {
            final an = R() * 6.283, rr = sqrt(R()) * lw * 1.3, d = max(1.0, lw * .06);
            pa.color = col.withValues(alpha: .55 + R() * .45);
            ctx.drawRect(Rect.fromLTWH(x + cos(an) * rr, y + sin(an) * rr, d, d), pa);
          }
        });
      } else if (b2 == 'water') {
        steps(max(1.0, lw * .3), (x, y) {
          final r = lw * .7 * (.85 + R() * .3);
          final pa = Paint()
            ..shader = ui.Gradient.radial(Offset(x, y), r, [col.withValues(alpha: .1), col.withValues(alpha: .07), col.withValues(alpha: 0)], [0, .7, 1]);
          ctx.drawCircle(Offset(x, y), r, pa);
        });
      } else if (b2 == 'glitter') {
        line(col.withValues(alpha: .35), lw * .7);
        final pa = Paint();
        steps(max(1.0, lw * .5), (x, y) {
          if (R() < .45) return;
          final an = R() * 6.283, rr = R() * lw * .9, sx = x + cos(an) * rr, sy = y + sin(an) * rr, z = lw * (.18 + R() * .35);
          pa.color = R() < .4 ? col : _spark[(R() * _spark.length).floor()];
          final p = Path()
            ..moveTo(sx, sy - z)
            ..quadraticBezierTo(sx, sy, sx + z, sy)
            ..quadraticBezierTo(sx, sy, sx, sy + z)
            ..quadraticBezierTo(sx, sy, sx - z, sy)
            ..quadraticBezierTo(sx, sy, sx, sy - z);
          ctx.drawPath(p, pa);
        });
      } else if (b2 == 'pattern' || isPlusBrush(b2)) {
        if (b2 == 'sadu') {
          line(Color.lerp(col, const Color(0xFF1A1010), .62)!, lw);
          line(col, lw * .78);
        } else if (b2 == 'vine') {
          line(const Color(0xFF58A14E), max(1.5, lw * .2));
        }
        if (o._d == null || o._dW != W) {
          o._d = [0];
          o._dW = W;
        }
        final dd = o._d!;
        for (var q = dd.length; q < P.length; q++) {
          dd.add(dd[q - 1] + sqrt(pow((P[q].dx - P[q - 1].dx) * w, 2) + pow((P[q].dy - P[q - 1].dy) * h, 2)));
        }
        final gap = lw * (b2 == 'sadu' ? .92 : b2 == 'bubble' ? 1.15 : b2 == 'vine' ? 1.35 : 2.6), d0 = i > 0 ? dd[i - 1] : 0.0, d1 = dd[i];
        for (var n = i > 0 ? (d0 / gap).floor() + 1 : 0; n * gap <= d1 && (i > 0 ? d1 > d0 : n == 0); n++) {
          final t = i > 0 ? (n * gap - d0) / (d1 - d0) : 0.0, x = x0 + (x1 - x0) * t, y = y0 + (y1 - y0) * t, R2 = rng(n * 31 + o.sd);
          final cl = o.pt == 'rb' ? _hsl((n * 47 + o.sd) % 360, .9, .58) : col, z = lw * (.8 + R2() * .5);
          if (b2 != 'pattern') {
            _plusStamp(ctx, b2!, n, Offset(x, y), lw, col, atan2(y1 - y0, x1 - x0), R2);
            continue;
          }
          ctx.save();
          ctx.translate(x, y);
          ctx.rotate((R2() - .5) * 1.2);
          ctx.drawPath(shapePath(o.pt == 'rb' ? ['star', 'heart', 'flower'][n % 3] : o.pt, 0, 0, z), Paint()..color = cl);
          ctx.restore();
        }
      } else {
        line(col, lw);
      }
    }
  }

  /// ختم فُرش بلس على طول الخط: معيّنات السدو · فقاعات · أوراق وورد
  static void _plusStamp(Canvas c, String b, int n, Offset o, double lw, Color col, double ang, double Function() r) {
    c.save();
    c.translate(o.dx, o.dy);
    if (b == 'sadu') {
      c.rotate(ang);
      final z = lw * .34;
      Path dia(double k) => Path()..moveTo(-z * k * 1.15, 0)..lineTo(0, -z * k)..lineTo(z * k * 1.15, 0)..lineTo(0, z * k)..close();
      c.drawPath(dia(1), Paint()..color = const Color(0xFFFFF6EA));
      c.drawPath(dia(.5), Paint()..color = n.isEven ? const Color(0xFFE08A2C) : const Color(0xFF241515));
    } else if (b == 'bubble') {
      final z = lw * (.28 + r() * .5), q = Offset((r() - .5) * lw * .9, (r() - .5) * lw * .9);
      c.drawCircle(q, z, Paint()..color = col.withValues(alpha: .2));
      c.drawCircle(q, z, Paint()..style = PaintingStyle.stroke..strokeWidth = max(1, z * .16)..color = col.withValues(alpha: .85));
      c.drawCircle(q + Offset(-z * .36, -z * .38), z * .2, Paint()..color = const Color(0xE6FFFFFF));
    } else {
      c.rotate(ang);
      final up = n.isEven ? -1.0 : 1.0;
      if (n % 3 == 1) {
        c.drawPath(shapePath('flower', 0, up * lw * .18, lw * .52), Paint()..color = col);
        c.drawCircle(Offset(0, up * lw * .18), lw * .2, Paint()..color = const Color(0xFFFFE08A));
      } else {
        c.translate(0, up * lw * .3);
        c.rotate(up * .75);
        c.drawOval(Rect.fromCenter(center: Offset(lw * .24, 0), width: lw * .8, height: lw * .36), Paint()..color = n.isEven ? const Color(0xFF6DB860) : const Color(0xFF4C9A48));
      }
    }
    c.restore();
  }

  void shape(Canvas ctx, DOp o) {
    final w = W.toDouble(), h = H.toDouble(), lw = max(2.0, o.w * w);
    final pa = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = lw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = hx(o.c);
    for (final f in mirrors(o.m, w, h)) {
      final a = f(o.a.dx * w, o.a.dy * h), b = f(o.bb.dx * w, o.bb.dy * h), r = (b - a).distance;
      if (o.k == 'line') {
        ctx.drawLine(a, b, pa);
      } else if (o.k == 'rect') {
        ctx.drawRect(Rect.fromPoints(a, b), pa);
      } else {
        ctx.drawPath(shapePath(o.k, a.dx, a.dy, max(4, r)), pa);
      }
    }
  }

  void paintOp(Canvas c, DOp o, {int from = 0}) {
    if (o.t == 's') {
      for (var i = from; i < o.p.length; i++) {
        seg(c, o, i);
      }
    } else if (o.t == 'sh') {
      shape(c, o);
    }
  }

  ui.Image _snap(void Function(Canvas c) fn) {
    final r = ui.PictureRecorder();
    final c = Canvas(r, Rect.fromLTWH(0, 0, W.toDouble(), H.toDouble()));
    fn(c);
    final pic = r.endRecording();
    final im = pic.toImageSync(W, H);
    pic.dispose();
    return im;
  }

  /// نرسم كل شي من جديد (بعد الرجوع، تغيير الحجم، فتح مسودة)
  Future<void> redraw() async {
    for (var t = 0; t < 4; t++) {
      final snap = List.of(ops);
      final im = await _render(snap);
      if (snap.length == ops.length && List.generate(snap.length, (i) => identical(snap[i], ops[i])).every((x) => x)) {
        _setImg(im);
        return;
      }
      im.dispose();
    }
    _setImg(await _render(List.of(ops)));
  }

  Future<ui.Image> _render(List<DOp> ops) async {
    ui.Image cur = _snap(clear);
    final pend = <DOp>[];
    Future<void> flush() async {
      if (pend.isEmpty) return;
      final prev = cur;
      final list = List.of(pend);
      pend.clear();
      cur = _snap((c) {
        c.drawImage(prev, Offset.zero, Paint());
        for (final o in list) {
          paintOp(c, o);
        }
        drawLines(c);
      });
      prev.dispose();
    }

    for (final o in ops) {
      if (o.t == 'f') {
        await flush();
        final n = await _flood(cur, o);
        cur.dispose();
        cur = n;
      } else if (o.ink) {
        pend.add(o);
      }
    }
    await flush();
    return cur;
  }

  void _setImg(ui.Image im) {
    final old = img;
    img = im;
    if (view != null && view != old) view!.dispose();
    view = null;
    bakedTo = 0;
    old?.dispose();
    ver++;
  }

  /// نعتمد عملية جديدة فوق الرسمة
  Future<void> commit(DOp o) async {
    final prev = img ?? _snap(clear);
    if (o.t == 'f') {
      final n = await _flood(prev, o);
      _setImg(n);
      return;
    }
    final v = view ?? prev;
    final from = view != null ? bakedTo : 0;
    final n = _snap((c) {
      c.drawImage(v, Offset.zero, Paint());
      paintOp(c, o, from: from);
      drawLines(c);
    });
    _setImg(n);
  }

  /// أثناء الخط الطويل: نثبّت اللي انرسم في صورة عشان ما يثقل
  void bake(DOp o) {
    if (o.t != 's' || o.p.length - bakedTo < 28) return;
    final v = view ?? img;
    if (v == null) return;
    final to = o.p.length;
    final from = bakedTo;
    final n = _snap((c) {
      c.drawImage(v, Offset.zero, Paint());
      for (var i = from; i < to; i++) {
        seg(c, o, i);
      }
    });
    if (view != null) view!.dispose();
    view = n;
    bakedTo = to;
  }

  void cancelLive() {
    view?.dispose();
    view = null;
    bakedTo = 0;
  }

  Future<ui.Image> _flood(ui.Image src, DOp o) async {
    final bd = await src.toByteData(format: ui.ImageByteFormat.rawRgba);
    final d = bd!.buffer.asUint8List();
    final c = hx(o.c);
    final w = W.toDouble(), h = H.toDouble();
    for (final f in mirrors(o.m, w, h)) {
      final p = f(o.x * w, o.y * h);
      floodBytes(d, W, H, p.dx.floor(), p.dy.floor(), (c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round());
    }
    return imageFromRgba(d, W, H);
  }

  Uint8List? _bytes;
  int _bytesVer = -1;
  Future<Uint8List?> pixels() async {
    if (_bytesVer == ver && _bytes != null) return _bytes;
    final im = img;
    if (im == null) return null;
    final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
    _bytes = bd?.buffer.asUint8List();
    _bytesVer = ver;
    return _bytes;
  }

  void dispose() {
    view?.dispose();
    img?.dispose();
    view = null;
    img = null;
  }
}

Future<ui.Image> imageFromRgba(Uint8List d, int w, int h) {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(d, w, h, ui.PixelFormat.rgba8888, c.complete);
  return c.future;
}

/// التعبئة: نلوّن المنطقة المقفلة (نفس الويب: سماحية ٩٠)
void floodBytes(Uint8List d, int W, int H, int x0, int y0, int r, int g, int b) {
  if (x0 < 0 || y0 < 0 || x0 >= W || y0 >= H) return;
  final s0 = (y0 * W + x0) * 4;
  final sr = d[s0], sg = d[s0 + 1], sb = d[s0 + 2];
  if (sr == r && sg == g && sb == b && d[s0 + 3] == 255) return;
  const tol = 90;
  final seen = Uint8List(W * H);
  bool same(int i) {
    final j = i * 4;
    return (d[j] - sr).abs() + (d[j + 1] - sg).abs() + (d[j + 2] - sb).abs() <= tol;
  }

  void put(int i) {
    final j = i * 4;
    d[j] = r;
    d[j + 1] = g;
    d[j + 2] = b;
    d[j + 3] = 255;
  }

  final stack = <int>[x0, y0];
  while (stack.isNotEmpty) {
    final y = stack.removeLast();
    var x = stack.removeLast();
    var i = y * W + x;
    while (x >= 0 && seen[i] == 0 && same(i)) {
      x--;
      i--;
    }
    x++;
    i++;
    var up = false, dn = false;
    while (x < W && seen[i] == 0 && same(i)) {
      put(i);
      seen[i] = 1;
      if (y > 0) {
        final iu = i - W;
        if (seen[iu] == 0 && same(iu)) {
          if (!up) {
            stack..add(x)..add(y - 1);
            up = true;
          }
        } else {
          up = false;
        }
      }
      if (y < H - 1) {
        final id = i + W;
        if (seen[id] == 0 && same(id)) {
          if (!dn) {
            stack..add(x)..add(y + 1);
            dn = true;
          }
        } else {
          dn = false;
        }
      }
      x++;
      i++;
    }
  }
  // نسمّك حدود التعبئة بكسل عشان ما تبقى حواف بيضا
  final n = W * H;
  for (var k = 0; k < n; k++) {
    if (seen[k] == 1) {
      if (k % W != 0 && seen[k - 1] == 0) put(k - 1);
      if ((k + 1) % W != 0 && k + 1 < n && seen[k + 1] == 0) put(k + 1);
    }
  }
}

/* ---------- صورة ← خطوط تلوين ---------- */
class _LA {
  final Uint8List px;
  final int w, h;
  final bool photo;
  _LA(this.px, this.w, this.h, this.photo);
}

Uint8List _lineArt(_LA a) {
  final W = a.w, H = a.h, d = a.px;
  final g = Float32List(W * H);
  for (var i = 0; i < W * H; i++) {
    // فوق أبيض (الشفاف يصير أبيض)
    final al = d[i * 4 + 3] / 255;
    double ch(int k) => d[i * 4 + k] * al + 255 * (1 - al);
    g[i] = ch(0) * .299 + ch(1) * .587 + ch(2) * .114;
  }
  if (a.photo) {
    for (var pass = 0; pass < 2; pass++) {
      final hh = Float32List.fromList(g);
      for (var y = 1; y < H - 1; y++) {
        for (var x = 1; x < W - 1; x++) {
          final p = y * W + x;
          g[p] = (hh[p] * 4 + hh[p - 1] + hh[p + 1] + hh[p - W] + hh[p + W]) / 8;
        }
      }
    }
  }
  final mag = Float32List(W * H);
  final all = <double>[];
  for (var y = 1; y < H - 1; y++) {
    for (var x = 1; x < W - 1; x++) {
      final q = y * W + x;
      final gx = -g[q - W - 1] - 2 * g[q - 1] - g[q + W - 1] + g[q - W + 1] + 2 * g[q + 1] + g[q + W + 1];
      final gy = -g[q - W - 1] - 2 * g[q - W] - g[q - W + 1] + g[q + W - 1] + 2 * g[q + W] + g[q + W + 1];
      mag[q] = sqrt(gx * gx + gy * gy);
      if (a.photo && (q & 7) == 0) all.add(mag[q]);
    }
  }
  var th = 90.0;
  if (a.photo && all.isNotEmpty) {
    all.sort();
    th = max(40, all[(all.length * .86).floor()]);
  }
  final o = Uint8List(W * H * 4);
  for (var j = 0; j < W * H; j++) {
    if (mag[j] > th) {
      for (final z in [j, j + 1, j + W]) {
        if (z < W * H) {
          o[z * 4] = 27;
          o[z * 4 + 1] = 35;
          o[z * 4 + 2] = 51;
          o[z * 4 + 3] = 255;
        }
      }
    }
  }
  return o;
}

/// صورة ← صفحة تلوين (خطوط غامقة على شفاف)
Future<ui.Image> lineArt(ui.Image src, bool photo) async {
  const M = 640;
  final k = min(1.0, M / max(src.width, src.height));
  final w = max(2, (src.width * k).round()), h = max(2, (src.height * k).round());
  final r = ui.PictureRecorder();
  final c = Canvas(r);
  c.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = const Color(0xFFFFFFFF));
  c.drawImageRect(src, Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()), Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..filterQuality = FilterQuality.medium);
  final pic = r.endRecording();
  final im = pic.toImageSync(w, h);
  final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
  im.dispose();
  final out = await compute(_lineArt, _LA(bd!.buffer.asUint8List(), w, h, photo));
  return imageFromRgba(out, w, h);
}

/* ---------- تتبّع الحروف: تعبئة فاتحة (base) + حدود منقّطة (lines) + قناع للتحقق ---------- */
class TraceArt {
  final ui.Image base, lines, mask;
  TraceArt(this.base, this.lines, this.mask);
}

TraceArt traceArt(String text) {
  final big = text.runes.length <= 2;
  final double fs = big ? 640 : 300;
  TextPainter tp(Paint? fg, Color? col) => TextPainter(
        text: TextSpan(text: text, style: TextStyle(fontFamily: 'Plex', fontWeight: FontWeight.w700, fontSize: fs, height: 1.0, color: fg == null ? col : null, foreground: fg)),
        textDirection: TextDirection.rtl,
      )..layout();
  final m = tp(null, const Color(0xFF000000));
  final W = max(big ? 900 : 600, m.width.ceil() + 160), H = big ? 900 : 520;
  ui.Image mk(TextPainter p) {
    final r = ui.PictureRecorder();
    final c = Canvas(r);
    p.paint(c, Offset((W - p.width) / 2, H / 2 + fs * .06 - p.height / 2));
    final pic = r.endRecording();
    return pic.toImageSync(W, H);
  }

  final period = fs / 26 + fs / 34;
  final dash = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(5, fs / 70)
    ..strokeJoin = StrokeJoin.round
    ..shader = ui.Gradient.linear(Offset.zero, Offset(period * .8, period * .6), const [Color(0xFF8E7BD6), Color(0xFF8E7BD6), Color(0x008E7BD6), Color(0x008E7BD6)], const [0, .56, .56, 1], TileMode.repeated);
  return TraceArt(mk(tp(null, const Color(0xFFECE6FB))), mk(tp(dash, null)), mk(m));
}
