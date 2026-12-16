import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/engine.dart';
import '../core/share.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../draw/engine.dart' show shapePath;
import '../theme.dart';
import '../widgets/av.dart';
import 'frames.dart';
import 'walls.dart';

/* ✚ كتاب الرسومات: رسومات الطفل في كتاب PDF جاهز للطباعة (A4): غلاف، صفحات مرتبة بالتاريخ والنجوم، وصفحة ختام */

const _pw = 1240.0, _ph = 1754.0; // A4 على ١٥٠ نقطة

class BookData {
  final String who, title;
  final int cover;
  final List<Map<String, dynamic>> items;
  final int stars;
  BookData(this.who, this.title, this.cover, this.items) : stars = items.fold(0, (a, m) => a + starsOf(m));
  int get pages => items.length + 2;
}

int starsOf(Map m) => ((m['re'] as Map?) ?? {}).values.where((v) => v == '⭐').length;

const covers = <(String, List<int>, int)>[
  ('بنفسجي', [0x8A5CF5, 0x5B2FC4], 0xFFD97A),
  ('غروب', [0xFFB067, 0xE8574F], 0xFFF1C9),
  ('بحر', [0x58C8EC, 0x1C6FB3], 0xFFF3B0),
  ('زيتوني', [0x9CB257, 0x5F7030], 0xFFB56B),
];
const _mo = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
Color _c(int v, [double a = 1]) => Color(0xFF000000 | v).withValues(alpha: a);

/// رسومات فرد (بدون المتحركة)، من القديم للجديد، وبدون تكرار المحوّل
Future<List<Map<String, dynamic>>> drawingsOf(String who, {int from = 0, bool starred = false}) async {
  final s = S.I, out = <Map<String, dynamic>>[], seen = <String>{};
  for (final m in await Store.all(kind: 'draw')) {
    final t = (m['t'] as num).toInt();
    if (m['s'] != who || m['fw'] != null || t < from || ((m['fr'] as num?) ?? 0) > 1) continue;
    if (!s.chatsFor(s.me).contains(m['chat'])) continue;
    if (starred && starsOf(m) == 0) continue;
    if (!Store.mediaFile(m['id']).existsSync() || !seen.add('${m['id']}')) continue;
    out.add(m);
  }
  return out;
}

void _text(Canvas c, String t, Offset center, double size, Color col, {String font = 'Baloo', FontWeight w = FontWeight.w800, double maxW = _pw - 160, double height = 1.35}) {
  final p = TextPainter(text: TextSpan(text: t, style: TextStyle(fontFamily: font, fontSize: size, fontWeight: w, color: col, height: height)), textDirection: TextDirection.rtl, textAlign: TextAlign.center, maxLines: 2, ellipsis: '…')..layout(maxWidth: maxW);
  p.paint(c, center - Offset(p.width / 2, p.height / 2));
}

Future<ui.Image?> _img(Uint8List? b) async {
  if (b == null) return null;
  try {
    return (await (await ui.instantiateImageCodec(b)).getNextFrame()).image;
  } catch (_) {
    return null;
  }
}

/// صورة الفرد الرمزية كصورة جاهزة للرسم
Future<ui.Image?> _avatar(String who) async {
  final a = Map<String, dynamic>.from((S.I.member(who)?['av'] as Map?) ?? {});
  if (a['photo'] is String && (a['photo'] as String).startsWith('data:')) return _img(base64.decode((a['photo'] as String).split(',').last));
  if (a['ch'] is Map) return _img(await Engine.ch(a['ch'] as Map, 320));
  if (a['a'] is String) return _img(await Engine.animal(a['a'] as String, 320));
  return null;
}

void _avatarAt(Canvas c, Offset o, double r, String who, ui.Image? im) {
  final a = Map<String, dynamic>.from((S.I.member(who)?['av'] as Map?) ?? {});
  c.drawCircle(o, r + 14, Paint()..color = Colors.white);
  c.drawCircle(o, r, Paint()..color = hex(a['bg'] as String?, const Color(0xFFDCEBFA)));
  if (im != null) {
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: r)));
    c.drawImageRect(im, Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()), Rect.fromCircle(center: o, radius: r), Paint()..filterQuality = FilterQuality.high);
    c.restore();
  } else {
    _text(c, (a['e'] as String?)?.isNotEmpty == true ? a['e'] as String : S.I.nm(who).characters.first, o, r, Colors.white);
  }
  if (a['fr'] is String && frames.any((f) => f.$1 == a['fr'])) {
    c.save();
    c.translate(o.dx - r, o.dy - r);
    FramePainter(a['fr'] as String).paint(c, Size(r * 2, r * 2));
    c.restore();
  }
}

/// نرسم صفحة وحدة (0 = الغلاف، الأخيرة = الختام)
Future<ui.Image> bookPage(BookData b, int i, {double scale = 1}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)..scale(scale);
  final page = Offset.zero & const Size(_pw, _ph), cv = covers[b.cover % covers.length], s = S.I;
  final name = s.nm(b.who), fem = s.fem(b.who);
  if (i == 0 || i == b.pages - 1) {
    c.drawRect(page, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: cv.$2.map(_c).toList()).createShader(page));
    final r = Random(b.who.hashCode), sh = ['star', 'heart', 'flower', 'dot'];
    for (var k = 0; k < 46; k++) {
      final o = Offset(r.nextDouble() * _pw, r.nextDouble() * _ph);
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(r.nextDouble() * 2);
      c.drawPath(shapePath(sh[r.nextInt(4)], 0, 0, 14 + r.nextDouble() * 34), Paint()..color = Colors.white.withValues(alpha: .08 + r.nextDouble() * .1));
      c.restore();
    }
    final av = await _avatar(b.who);
    if (i == 0) {
      _text(c, 'كتاب رسومات', const Offset(_pw / 2, 220), 84, Colors.white.withValues(alpha: .92));
      _text(c, name, const Offset(_pw / 2, 365), 168, _c(cv.$3));
      _avatarAt(c, const Offset(_pw / 2, 862), 232, b.who, av);
      // أحدث ثلاث رسومات تحت الغلاف
      final pv = b.items.reversed.take(3).toList();
      for (var k = 0; k < pv.length; k++) {
        final im = await _img(await Store.media(pv[k]['id']));
        if (im == null) continue;
        c.save();
        c.translate(_pw / 2 + (k - (pv.length - 1) / 2) * 350, 1335);
        c.rotate((k - (pv.length - 1) / 2) * .09);
        final bx = Rect.fromCenter(center: Offset.zero, width: 320, height: 360);
        c.drawRRect(RRect.fromRectAndRadius(bx.shift(const Offset(0, 10)), const Radius.circular(26)), Paint()..color = Colors.black.withValues(alpha: .16)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
        c.drawRRect(RRect.fromRectAndRadius(bx, const Radius.circular(26)), Paint()..color = Colors.white);
        _fit(c, im, bx.deflate(20), 14);
        c.restore();
      }
      _text(c, b.title, const Offset(_pw / 2, 1590), 50, Colors.white, font: 'Plex', w: FontWeight.w700);
      _text(c, '${arCount(b.items.length, 'رسمة', 'رسمتين', 'رسومات')}${b.stars > 0 ? '  ·  ${arCount(b.stars, 'نجمة', 'نجمتين', 'نجوم')}' : ''}', const Offset(_pw / 2, 1662), 38, Colors.white.withValues(alpha: .85), font: 'Plex', w: FontWeight.w500);
    } else {
      _avatarAt(c, const Offset(_pw / 2, 560), 190, b.who, av);
      _text(c, 'شاطر${fem ? 'ة' : ''} يا $name!', const Offset(_pw / 2, 890), 110, _c(cv.$3));
      _text(c, '${arCount(b.items.length, 'رسمة', 'رسمتين', 'رسومات')} من القلب', const Offset(_pw / 2, 1040), 62, Colors.white);
      if (b.stars > 0) {
        _text(c, '${fem ? 'وأخذت' : 'وأخذ'} ${arCount(b.stars, 'نجمة', 'نجمتين', 'نجوم')} من ${fem ? 'عائلتها' : 'عائلته'}', const Offset(_pw / 2, 1130), 50, Colors.white.withValues(alpha: .9), font: 'Plex', w: FontWeight.w600);
        for (var k = 0; k < min(5, b.stars); k++) {
          c.drawPath(ScenePainter.star5(Offset(_pw / 2 + (k - (min(5, b.stars) - 1) / 2) * 120, 1260), 48), Paint()..color = _c(0xFFD54A));
        }
      }
      _text(c, '${s.prof['name'] ?? ''}', const Offset(_pw / 2, 1500), 46, Colors.white, font: 'Plex', w: FontWeight.w700);
      _text(c, 'صُنع بحب في نبض', const Offset(_pw / 2, 1650), 32, Colors.white.withValues(alpha: .7), font: 'Plex', w: FontWeight.w500);
    }
  } else {
    final m = b.items[i - 1], d = DateTime.fromMillisecondsSinceEpoch((m['t'] as num).toInt()), n = starsOf(m);
    c.drawRect(page, Paint()..color = _c(0xFFFDF8));
    final bd = RRect.fromRectAndRadius(page.deflate(46), const Radius.circular(44));
    c.drawRRect(bd, Paint()..style = PaintingStyle.stroke..strokeWidth = 7..color = _c(cv.$2[0], .55));
    c.drawRRect(bd.deflate(16), Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = _c(cv.$2[0], .35));
    for (final q in [const Offset(62, 62), const Offset(_pw - 62, 62), const Offset(62, _ph - 62), const Offset(_pw - 62, _ph - 62)]) {
      c.drawCircle(q, 40, Paint()..color = _c(0xFFFDF8));
      c.drawPath(shapePath(['star', 'heart', 'flower'][i % 3], q.dx, q.dy, 24), Paint()..color = _c(cv.$2[0], .8));
    }
    final im = await _img(await Store.media(m['id']));
    const box = Rect.fromLTWH(120, 150, _pw - 240, 1330);
    if (im != null) _fit(c, im, box, 30, shadow: true);
    _text(c, '${arNum(d.day)} ${_mo[d.month - 1]} ${arNum(d.year)}', const Offset(_pw / 2, 1560), 46, _c(0x3B3358), font: 'Plex', w: FontWeight.w700);
    for (var k = 0; k < min(5, n); k++) {
      c.drawPath(ScenePainter.star5(Offset(_pw / 2 + (k - (min(5, n) - 1) / 2) * 62, 1632), 24), Paint()..color = _c(0xFFC22E));
    }
    _text(c, arNum(i), const Offset(_pw / 2, _ph - 62), 30, _c(0x9A93B0), font: 'Plex', w: FontWeight.w600);
  }
  final pic = rec.endRecording();
  final out = await pic.toImage((_pw * scale).round(), (_ph * scale).round());
  pic.dispose();
  return out;
}

void _fit(Canvas c, ui.Image im, Rect box, double rad, {bool shadow = false}) {
  final k = min(box.width / im.width, box.height / im.height), r = Rect.fromCenter(center: box.center, width: im.width * k, height: im.height * k), rr = RRect.fromRectAndRadius(r, Radius.circular(rad));
  if (shadow) {
    c.drawRRect(rr.shift(const Offset(0, 8)), Paint()..color = const Color(0x22301E60)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    c.drawRRect(rr, Paint()..color = Colors.white);
  }
  c.save();
  c.clipRRect(rr);
  c.drawImageRect(im, Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()), r, Paint()..filterQuality = FilterQuality.high);
  c.restore();
  if (shadow) c.drawRRect(rr, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0x22301E60));
}

Uint8List _jpg((Uint8List, int, int) x) => img.encodeJpg(img.Image.fromBytes(width: x.$2, height: x.$3, bytes: x.$1.buffer, numChannels: 4), quality: 86);

/// ملف PDF صغير مكتوب مباشرة: كل صفحة صورة JPEG على مقاس A4
class PdfWriter {
  final BytesBuilder _b = BytesBuilder();
  final List<int> _off = [];
  final List<int> _kids = [];
  PdfWriter() {
    _b.add(ascii.encode('%PDF-1.4\n'));
    _b.add([0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
    _off.addAll([0, 0]); // 1: الفهرس، 2: الصفحات (في الآخر)
  }
  int _obj(String head, [List<int>? stream]) {
    _off.add(_b.length);
    final n = _off.length;
    _b.add(ascii.encode('$n 0 obj\n$head'));
    if (stream != null) {
      _b.add(ascii.encode('\nstream\n'));
      _b.add(stream);
      _b.add(ascii.encode('\nendstream'));
    }
    _b.add(ascii.encode('\nendobj\n'));
    return n;
  }

  void page(Uint8List jpg, int w, int h) {
    final im = _obj('<< /Type /XObject /Subtype /Image /Width $w /Height $h /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${jpg.length} >>', jpg);
    final ct = ascii.encode('q 595.28 0 0 841.89 0 0 cm /I Do Q');
    final cs = _obj('<< /Length ${ct.length} >>', ct);
    _kids.add(_obj('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] /Resources << /XObject << /I $im 0 R >> >> /Contents $cs 0 R >>'));
  }

  Uint8List done() {
    _off[0] = _b.length;
    _b.add(ascii.encode('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n'));
    _off[1] = _b.length;
    _b.add(ascii.encode('2 0 obj\n<< /Type /Pages /Count ${_kids.length} /Kids [${_kids.map((k) => '$k 0 R').join(' ')}] >>\nendobj\n'));
    final x = _b.length;
    _b.add(ascii.encode('xref\n0 ${_off.length + 1}\n0000000000 65535 f \n${_off.map((o) => '${o.toString().padLeft(10, '0')} 00000 n \n').join()}'));
    _b.add(ascii.encode('trailer\n<< /Size ${_off.length + 1} /Root 1 0 R >>\nstartxref\n$x\n%%EOF\n'));
    return _b.toBytes();
  }
}

Future<File> buildBook(BookData b, void Function(int done) onPage) async {
  final w = PdfWriter();
  for (var i = 0; i < b.pages; i++) {
    final im = await bookPage(b, i);
    final raw = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    w.page(await compute(_jpg, (raw, im.width, im.height)), im.width, im.height);
    im.dispose();
    onPage(i + 1);
  }
  final f = File('${(await getTemporaryDirectory()).path}/nabd-book-${DateTime.now().millisecondsSinceEpoch}.pdf');
  await f.writeAsBytes(w.done(), flush: true);
  return f;
}

class BookScreen extends StatefulWidget {
  final Future<bool> Function() unlock;
  const BookScreen({super.key, required this.unlock});
  @override
  State<BookScreen> createState() => _BookState();
}

class _BookState extends State<BookScreen> {
  S get s => S.I;
  String? who;
  int period = 0, cover = 0; // 0 كل الرسومات · 1 هالشهر · 2 آخر ٣ شهور
  bool starred = false, busy = false;
  int done = 0;
  BookData? data;
  final _pv = PageController(viewportFraction: .72);
  final Map<int, Future<ui.Image>> _img = {};
  Map<String, int> counts = {};

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _pv.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final kid = !s.isParent(s.me), ids = kid ? [s.me!] : s.live();
    for (final id in ids) {
      counts[id] = (await drawingsOf(id)).length;
    }
    ids.sort((a, b) => counts[b]!.compareTo(counts[a]!));
    who = ids.firstOrNull;
    await _load();
  }

  Future<void> _load() async {
    final n = DateTime.now();
    final from = period == 1 ? DateTime(n.year, n.month) : period == 2 ? DateTime(n.year, n.month - 2) : DateTime(2000);
    final l = await drawingsOf(who!, from: from.millisecondsSinceEpoch, starred: starred);
    String mo(int t) {
      final d = DateTime.fromMillisecondsSinceEpoch(t);
      return '${_mo[d.month - 1]} ${arNum(d.year)}';
    }

    final a = l.isEmpty ? '' : mo((l.first['t'] as num).toInt()), z = l.isEmpty ? '' : mo((l.last['t'] as num).toInt());
    // الكتاب بحد أقصى ٦٠ رسمة (الأحدث)
    final items = l.length > 60 ? l.sublist(l.length - 60) : l;
    _img.clear();
    if (mounted) setState(() => data = BookData(who!, a == z ? a : '$a – $z', cover, items));
  }

  Future<void> _make() async {
    if (!await widget.unlock() || !mounted) return;
    setState(() {
      busy = true;
      done = 0;
    });
    try {
      final f = await buildBook(data!, (n) => mounted ? setState(() => done = n) : null);
      if (mounted) await shareIt(context, ShareParams(files: [XFile(f.path, mimeType: 'application/pdf', name: 'كتاب رسومات ${s.nm(who)}.pdf')]));
    } catch (_) {
      if (mounted) toast(context, 'ما قدرنا نجهّز الكتاب، جرّب مرة ثانية');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _chip(String t, bool on, VoidCallback f, {Widget? lead}) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: GestureDetector(
          onTap: busy ? null : f,
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: on ? C.brand : Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: on ? C.brand : C.line)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [if (lead != null) ...[lead, const SizedBox(width: 6)], Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: on ? Colors.white : C.ink))]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final d = data, kids = counts.keys.where((k) => counts[k]! > 0).toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(backgroundColor: C.bg, surfaceTintColor: Colors.transparent, title: const Text('📖 كتاب الرسومات', style: TextStyle(fontWeight: FontWeight.w800))),
      body: d == null
          ? const Center(child: CircularProgressIndicator(color: C.brand))
          : d.items.isEmpty && period == 0 && !starred
              ? const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('🎨\nلسى ما فيه رسومات على هذا الجهاز.\nأول ما يرسل العيال رسوماتهم، تقدر تجمعها في كتاب.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.8, color: C.muted))))
              : Column(children: [
                  if (kids.length > 1) SizedBox(height: 42, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                    for (final id in kids) _chip('${s.nm(id)} ${arNum(counts[id]!)}', who == id, () {
                      who = id;
                      _load();
                    }, lead: Av(id, size: 26)),
                  ])),
                  const SizedBox(height: 10),
                  SizedBox(height: 42, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                    for (final (i, t) in const ['كل الرسومات', 'هالشهر', 'آخر ٣ شهور'].indexed) _chip(t, period == i, () {
                      period = i;
                      _load();
                    }),
                    _chip('⭐ اللي أخذت نجوم', starred, () {
                      starred = !starred;
                      _load();
                    }),
                  ])),
                  Expanded(
                    child: d.items.isEmpty
                        ? const Center(child: Text('ما فيه رسومات بهذا الاختيار', style: TextStyle(color: C.muted)))
                        : PageView.builder(
                            controller: _pv,
                            itemCount: d.pages,
                            itemBuilder: (_, i) => Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 18),
                              child: Center(
                                child: AspectRatio(
                                  aspectRatio: _pw / _ph,
                                  child: FutureBuilder<ui.Image>(
                                    future: _img.putIfAbsent(i, () => bookPage(d, i, scale: .6)),
                                    builder: (_, x) => Container(
                                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x335A3CB4), blurRadius: 22, offset: Offset(0, 10))]),
                                      clipBehavior: Clip.antiAlias,
                                      child: x.data == null ? const Center(child: CircularProgressIndicator(color: C.brand, strokeWidth: 2.4)) : RawImage(image: x.data, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Text('لون الغلاف  ', style: TextStyle(fontSize: 13, color: C.muted)),
                    for (var i = 0; i < covers.length; i++)
                      GestureDetector(
                        onTap: () {
                          cover = i;
                          _load();
                        },
                        child: Container(width: 34, height: 34, margin: const EdgeInsets.symmetric(horizontal: 5), decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: covers[i].$2.map(_c).toList(), begin: Alignment.topCenter, end: Alignment.bottomCenter), border: Border.all(color: cover == i ? C.ink : Colors.white, width: 3))),
                      ),
                  ]),
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).padding.bottom),
                    child: SizedBox(width: double.infinity, child: busy ? Btn('جاري التجهيز ${arNum(done)} من ${arNum(d.pages)}', onTap: null) : Btn('جهّز الكتاب PDF (${arCount(d.pages, 'صفحة', 'صفحتين', 'صفحات')})', onTap: d.items.isEmpty ? null : _make)),
                  ),
                ]),
    );
  }
}
