import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_drawing/path_drawing.dart';

import '../core/state.dart';
import '../core/store.dart';
import '../plus/plus.dart';
import '../plus/screen.dart';
import '../plus/style.dart' show PlusDot, PlusTag;
import '../plus/walls.dart';
import '../theme.dart';

/* نبض — إضافات المحادثة (نفس الويب app.js):
   🎭 مؤثرات الصوت · 😊 لوحة الإيموجي · ✏️ مساعدة الإملاء · ⏰ الجدولة · 🌙 رسالة النوم · 🎨 خلفية المحادثة */

S get _s => S.I;

/* ================= 🎭 المؤثرات ================= */
const fxList = [('none', '🙂 عادي'), ('chip', '🐿️ سنجاب'), ('giant', '🐻 عملاق'), ('robot', '🤖 روبوت')];

/// نطبّق المؤثر على تسجيل WAV (١٦ ألف هرتز) ونرجّع WAV جديد + شكل الموجة + المدة (نفس voiceFx في الويب)
(Uint8List, List<double>, double)? applyFx(Uint8List wav, String fx) {
  final pcm = _pcm(wav);
  if (pcm == null || pcm.$1.isEmpty) return null;
  final src = pcm.$1, sr = pcm.$2;
  final rate = fx == 'chip' ? 1.55 : fx == 'giant' ? .7 : 1.0;
  final n = min(src.length, sr * 45);
  final len = (n / rate).floor();
  final out = Float32List(len);
  for (var i = 0; i < len; i++) {
    final p = i * rate, a = p.floor(), f = p - a;
    final x0 = a < n ? src[a] : 0.0, x1 = a + 1 < n ? src[a + 1] : x0;
    var v = x0 + (x1 - x0) * f;
    if (fx == 'robot') v *= sin(2 * pi * 55 * i / sr) >= 0 ? 1 : -1;
    out[i] = v;
  }
  var mx = 0.0;
  for (final v in out) {
    mx = max(mx, v.abs());
  }
  final k = mx > 0 ? min(4.0, .95 / mx) : 1.0;
  return (_wav(out, sr, k), waveOf(out), len / sr);
}

/// شكل الموجة (٣٢ عمود) من العيّنات
List<double> waveOf(Float32List d) {
  const n = 32;
  final step = max(1, d.length ~/ n);
  final o = <double>[];
  var mx = 0.0;
  for (var i = 0; i < n; i++) {
    var pk = 0.0;
    for (var j = i * step; j < min(d.length, (i + 1) * step); j += 16) {
      pk = max(pk, d[j].abs());
    }
    o.add(pk);
    mx = max(mx, pk);
  }
  return o.map((v) => (max(.15, v / (mx == 0 ? 1 : mx)) * 100).round() / 100).toList();
}

(Float32List, int)? pcmOf(Uint8List wav) => _pcm(wav);

(Float32List, int)? _pcm(Uint8List b) {
  if (b.length < 44) return null;
  final v = ByteData.sublistView(b);
  var sr = 16000, bits = 16, ch = 1, p = 12;
  while (p + 8 <= b.length) {
    final id = String.fromCharCodes(b.sublist(p, p + 4)), size = v.getUint32(p + 4, Endian.little);
    if (id == 'fmt ') {
      ch = v.getUint16(p + 10, Endian.little);
      sr = v.getUint32(p + 12, Endian.little);
      bits = v.getUint16(p + 22, Endian.little);
    } else if (id == 'data') {
      if (bits != 16) return null;
      final end = min(b.length, p + 8 + size), cnt = (end - p - 8) ~/ (2 * ch);
      final out = Float32List(cnt);
      for (var i = 0; i < cnt; i++) {
        out[i] = v.getInt16(p + 8 + i * 2 * ch, Endian.little) / 32768;
      }
      return (out, sr);
    }
    p += 8 + size + (size & 1);
  }
  return null;
}

Uint8List _wav(Float32List d, int sr, double k) {
  final bd = ByteData(44 + d.length * 2);
  void w(int o, String t) {
    for (var j = 0; j < t.length; j++) {
      bd.setUint8(o + j, t.codeUnitAt(j));
    }
  }

  w(0, 'RIFF');
  bd.setUint32(4, 36 + d.length * 2, Endian.little);
  w(8, 'WAVE');
  w(12, 'fmt ');
  bd.setUint32(16, 16, Endian.little);
  bd.setUint16(20, 1, Endian.little);
  bd.setUint16(22, 1, Endian.little);
  bd.setUint32(24, sr, Endian.little);
  bd.setUint32(28, sr * 2, Endian.little);
  bd.setUint16(32, 2, Endian.little);
  bd.setUint16(34, 16, Endian.little);
  w(36, 'data');
  bd.setUint32(40, d.length * 2, Endian.little);
  for (var x = 0; x < d.length; x++) {
    bd.setInt16(44 + x * 2, (max(-1.0, min(1.0, d[x] * k)) * 32767).round(), Endian.little);
  }
  return bd.buffer.asUint8List();
}

/* ================= أوراق (sheets) ================= */
Future<T?> _sheet<T>(BuildContext context, Widget Function(BuildContext c, StateSetter set) body) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .88),
            child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(18, 14, 18, 16 + MediaQuery.of(c).viewInsets.bottom), child: body(c, set)),
          ),
        ),
      ),
    );

Widget _head(BuildContext c, String t, {Widget? trail}) => Row(children: [
      Expanded(child: Text(t, style: const TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
      trail ?? IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted)),
    ]);

Widget _opt(String a, String b, VoidCallback f) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: C.line, width: 1.5)),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Expanded(child: Text(a, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              Text(b, style: const TextStyle(fontSize: 13, color: C.muted)),
            ]),
          ),
        ),
      ),
    );

/// ⏰ متى تنرسل؟ (للأب والأم)
Future<int?> schedSheet(BuildContext context) {
  DateTime at(int add, int h, int mi) {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + add, h, mi);
  }

  final now = DateTime.now().millisecondsSinceEpoch;
  final opts = <(String, int)>[('بعد ساعة', now + 3600000)];
  final tonight = at(0, 21, 0).millisecondsSinceEpoch;
  if (tonight > now + 600000) opts.add(('الليلة ٩ مساءً', tonight));
  opts.addAll([('بكرة الصبح ٦:٣٠', at(1, 6, 30).millisecondsSinceEpoch), ('بكرة ٧ الصبح', at(1, 7, 0).millisecondsSinceEpoch), ('بكرة الظهر ١٢', at(1, 12, 0).millisecondsSinceEpoch)]);
  return _sheet<int>(
    context,
    (c, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(c, '⏰ متى تنرسل؟'),
      const Text('مفيدة إذا كنت مسافر أو مشغول: الرسالة توصلهم بوقتها حتى لو جوالك مقفل.', style: TextStyle(fontSize: 13.5, color: C.muted)),
      const SizedBox(height: 12),
      for (final o in opts) _opt(o.$1, '${fmtDay(o.$2)} ${fmtTime(o.$2)}', () => Navigator.pop(c, o.$2)),
      const SizedBox(height: 4),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
        onPressed: () async {
          final d = await showDatePicker(context: c, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)));
          if (d == null || !c.mounted) return;
          final t = await showTimePicker(context: c, initialTime: TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 1))));
          if (t == null || !c.mounted) return;
          final v = DateTime(d.year, d.month, d.day, t.hour, t.minute).millisecondsSinceEpoch;
          if (v < DateTime.now().millisecondsSinceEpoch + 60000) {
            toast(c, 'اختر وقت بعد دقيقة على الأقل');
            return;
          }
          Navigator.pop(c, v);
        },
        icon: const Icon(Icons.event_rounded),
        label: const Text('وقت ثاني', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    ]),
  );
}

/// 🌙 رسالة النوم: تسجّلها الحين وتوصل وقت النوم
Future<int?> bedSheet(BuildContext context, String chat) {
  int at(int h, int mi) {
    final n = DateTime.now();
    var d = DateTime(n.year, n.month, n.day, h, mi);
    if (d.millisecondsSinceEpoch < n.millisecondsSinceEpoch + 120000) d = d.add(const Duration(days: 1));
    return d.millisecondsSinceEpoch;
  }

  final q = Map<String, dynamic>.from((_s.fam['quiet'] as Map?) ?? {});
  final hs = <(int, int)>[(20, 0), (20, 30), (21, 0), (21, 30)];
  if (q['on'] == true && q['from'] != null) {
    final p = '${q['from']}'.split(':');
    var h = int.tryParse(p[0]) ?? 21, mi = (int.tryParse(p.length > 1 ? p[1] : '0') ?? 0) - 10;
    if (mi < 0) {
      mi += 60;
      h = (h + 23) % 24;
    }
    hs.insert(0, (h, mi));
  }
  final seen = <String>{};
  final opts = [for (final o in hs) if (seen.add('${o.$1}:${o.$2}')) at(o.$1, o.$2)];
  return _sheet<int>(
    context,
    (c, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(c, '🌙 رسالة النوم'),
      Text('سجّل الحين (قصة قصيرة، دعاء، «تصبح على خير»)، وتوصل ${_s.chatTitle(chat)} بالوقت اللي تختاره${q['on'] == true ? '، قبل وضع النوم عشان يوصله التنبيه' : ''}.', style: const TextStyle(fontSize: 13.5, color: C.muted, height: 1.6)),
      const SizedBox(height: 12),
      for (final t in opts) _opt('🌙 ${fmtTime(t)}', fmtDay(t), () => Navigator.pop(c, t)),
    ]),
  );
}

/// 😊 لوحة الإيموجي الكبيرة للأطفال
const _emo = [
  ('😀', 'وجوه', '😀😃😄😁😆😂🤣😊😍🥰😘😋😜🤪😎🤩🥳😴🤔🤗😮😢😭😡🥺😇🤭🙄'),
  ('❤️', 'حب', '❤️🧡💛💚💙💜🩷🤍💕💖💗💓💞💝🫶🤗😘🥰🌹💐'),
  ('🐱', 'حيوانات', '🐱🐶🐰🐻🐼🦁🐯🐵🐸🐔🐧🐦🦄🐴🐪🐫🐑🐟🐠🐬🐳🦋🐝🐞🐢🦖'),
  ('🍕', 'أكل', '🍕🍔🍟🌭🍿🍩🍪🎂🍰🧁🍦🍫🍬🍭🍎🍉🍓🍌🍇🥝🍊🥤🧃☕🍽️'),
  ('⚽', 'لعب', '⚽🏀🏈🎾🏐🎮🕹️🧸🪀🪁🎨🖍️✏️📚🎒🏆🥇🎁🎈🎉🚲🛴🚗🚀✈️'),
  ('🌙', 'طبيعة', '🌙⭐🌟✨☀️🌤️⛅🌧️⛈️❄️🌈🌊🌸🌺🌻🌷🌳🌴🌵🍀🏝️🏜️⛰️🔥💧'),
];

Future<void> emojiSheet(BuildContext context, TextEditingController t) {
  var tab = 0;
  return _sheet(
    context,
    (c, set) {
      final list = _emo[tab].$3.characters.toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _head(c, '😊 اختر إيموجي',
            trail: FilledButton(onPressed: () => Navigator.pop(c), style: FilledButton.styleFrom(backgroundColor: C.brand), child: const Text('تم', style: TextStyle(fontWeight: FontWeight.w800)))),
        SizedBox(
          height: 42,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var i = 0; i < _emo.length; i++)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: ChoiceChip(
                  label: Text('${_emo[i].$1} ${_emo[i].$2}', style: const TextStyle(fontSize: 15)),
                  selected: tab == i,
                  showCheckmark: false,
                  selectedColor: C.brandSoft,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: tab == i ? C.brand : C.line),
                  onSelected: (_) => set(() => tab = i),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 6,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          children: [
            for (final e in list)
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    t.text += e;
                    set(() {});
                  },
                  child: Center(child: Text(e, style: const TextStyle(fontSize: 30))),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: C.line)),
          child: Text(t.text, style: const TextStyle(fontSize: 22)),
        ),
      ]);
    },
  );
}

/// ✏️ مساعدة إملاء خفيفة للأطفال: (الخطأ، التصحيح)
final _spell = <(RegExp, String)>[
  for (final x in [
    (r'ان ?شا ?الله|انشاءالله|انشالله|إنشاء ?الله|انشاء ?الله', 'إن شاء الله', r'(?=\s|$|[.!؟?])'),
    (r'ما ?شا ?الله|ماشاءالله|مشالله|ماشالله', 'ما شاء الله', r'(?=\s|$|[.!؟?])'),
    (r'الحمدلله|الحمدالله|الحمد الله', 'الحمد لله', r'(?=\s|$|[.!؟?])'),
    (r'لاكن', 'لكن', r'(?=\s|$)'),
    (r'هاذا', 'هذا', r'(?=\s|$)'),
    (r'هاذي', 'هذي', r'(?=\s|$)'),
    (r'هاذه', 'هذه', r'(?=\s|$)'),
    (r'اشتقتلك', 'اشتقت لك', r'(?=\s|$)'),
    (r'جزاكالله', 'جزاك الله', r'(?=\s|$)'),
    (r'ظروري', 'ضروري', r'(?=\s|$)'),
    (r'الضهر', 'الظهر', r'(?=\s|$)'),
    (r'ممتاذ', 'ممتاز', r'(?=\s|$)'),
    (r'شكرن|شكرأ', 'شكراً', r'(?=\s|$)'),
    (r'صباحالخير', 'صباح الخير', r'(?=\s|$)'),
    (r'مساءالخير|مسائالخير', 'مساء الخير', r'(?=\s|$)'),
    (r'تصبحعلىخير|تصبحين ?على ?خير', 'تصبح على خير', r'(?=\s|$)'),
    (r'اللة', 'الله', r'(?=\s|$)'),
    (r'ليه ?ش', 'ليش', r'(?=\s|$)'),
    (r'إنتا|انتا', 'أنت', r'(?=\s|$)'),
  ])
    (RegExp('(^|\\s)(${x.$1})${x.$3}'), x.$2),
];

/// أول تصحيح مقترح: (النمط، التصحيح)
(RegExp, String)? spellHit(String v) {
  for (final x in _spell) {
    final m = x.$1.firstMatch(v);
    if (m != null && m.group(2) != x.$2) return x;
  }
  return null;
}

String spellFix(String v, (RegExp, String) h) => v.replaceFirstMapped(h.$1, (m) => '${m.group(1)}${h.$2}');

/* ================= 🎨 خلفية المحادثة ================= */
const walls = [('dots', 'نقاط'), ('hearts', 'قلوب'), ('stars', 'نجوم'), ('clouds', 'غيوم'), ('flowers', 'ورود'), ('plain', 'سادة')];

String wallOf(String chat) => (Store.get('wp:${_s.me}:$chat') as String?) ?? 'dots';
Color wallColor(String chat) => hex(chat == 'g' ? _s.grp['c'] : _s.colorOf(_s.otherOf(chat)));

final _paths = <String, (Path, double, double)>{
  'hearts': (parseSvgPathData('M12 20c-5-3.6-7-5.8-7-8.4A3.4 3.4 0 0 1 12 10a3.4 3.4 0 0 1 7 1.6c0 2.6-2 4.8-7 8.4zM35 42c-3.6-2.6-5-4.2-5-6a2.4 2.4 0 0 1 5-1.2 2.4 2.4 0 0 1 5 1.2c0 1.8-1.4 3.4-5 6z'), 46, 46),
  'stars': (parseSvgPathData('m12 4 2.2 4.6 5 .7-3.6 3.5.9 5L12 15.4l-4.5 2.4.9-5L4.8 9.3l5-.7zM37 30l1.4 2.9 3.1.4-2.2 2.2.5 3.1-2.8-1.5-2.8 1.5.5-3.1-2.2-2.2 3.1-.4z')..addOval(Rect.fromCircle(center: const Offset(40, 10), radius: 1.6))..addOval(Rect.fromCircle(center: const Offset(10, 38), radius: 1.3)), 50, 50),
  'clouds': (parseSvgPathData('M12 24h20a6 6 0 0 0 0-12 8 8 0 0 0-15-2 5.5 5.5 0 0 0-5 14zM44 52h14a4.5 4.5 0 0 0 0-9 6 6 0 0 0-11-1.5 4 4 0 0 0-3 10.5z'), 70, 60),
  'flowers': (
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(14, 14), radius: 3))
      ..addOval(Rect.fromCircle(center: const Offset(14, 8), radius: 3.4))
      ..addOval(Rect.fromCircle(center: const Offset(14, 20), radius: 3.4))
      ..addOval(Rect.fromCircle(center: const Offset(8, 14), radius: 3.4))
      ..addOval(Rect.fromCircle(center: const Offset(20, 14), radius: 3.4))
      ..addOval(Rect.fromCircle(center: const Offset(40, 40), radius: 3)),
    52,
    52
  ),
};

class WallPainter extends CustomPainter {
  final String kind;
  final Color color;
  WallPainter(this.kind, this.color);
  @override
  void paint(Canvas c, Size s) {
    if (kind == 'plain') return;
    final p = Paint()..color = color.withValues(alpha: .16);
    final t = _paths[kind];
    if (t == null) {
      for (var y = 11.0; y < s.height; y += 22) {
        for (var x = 11.0; x < s.width; x += 22) {
          c.drawCircle(Offset(x, y), 1.8, p);
        }
      }
      return;
    }
    for (var y = 0.0; y < s.height; y += t.$3) {
      for (var x = 0.0; x < s.width; x += t.$2) {
        c.drawPath(t.$1.shift(Offset(x, y)), p);
      }
    }
  }

  @override
  bool shouldRepaint(WallPainter o) => o.kind != kind || o.color != color;
}

Future<void> wallSheet(BuildContext context, String chat) {
  final col = wallColor(chat), key = 'wp:${_s.me}:$chat', file = Store.mediaFile(wallFileId(chat));
  Future<void> put(String k) => Store.set(key, k);
  return _sheet(
    context,
    (c, set) {
      final cur = realWall(chat);
      Widget tile(String k, String n, CustomPainter p, {bool plus = false, bool dark = false}) => InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () async {
              if (plus && !await plusGate(c, focus: 'walls')) return;
              await put(k);
              if (c.mounted) Navigator.pop(c);
            },
            child: Container(
              decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: k == cur ? C.brand : C.line, width: k == cur ? 2.5 : 1)),
              child: Stack(fit: StackFit.expand, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(17),
                  child: CustomPaint(
                    painter: p,
                    child: plus
                        ? Align(alignment: const Alignment(0, .82), child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2), decoration: BoxDecoration(color: dark ? const Color(0x80000000) : const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(99)), child: Text(n, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: dark ? Colors.white : C.ink))))
                        : Center(child: Text(n, style: const TextStyle(fontWeight: FontWeight.w700))),
                  ),
                ),
                if (plus && !Plus.on) const Positioned(top: 7, left: 7, child: PlusDot(size: 19)),
              ]),
            ),
          );
      Widget grid(double ar, List<Widget> l) => GridView.count(crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: ar, children: l);
      Future<void> pick() async {
        if (!await plusGate(c, focus: 'walls')) return;
        final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 2400, imageQuality: 88);
        if (x == null) return;
        final b = await compute(_wallJpg, await x.readAsBytes());
        if (b == null) {
          if (c.mounted) toast(c, 'ما قدرنا نفتح الصورة');
          return;
        }
        await file.writeAsBytes(b, flush: true);
        await put('photo');
        if (c.mounted) set(() {});
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _head(c, '🎨 خلفية المحادثة'),
        Text('لونها من لون ${_s.chatTitle(chat)}، وتتغيّر عندك بس.', style: const TextStyle(fontSize: 13.5, color: C.muted)),
        const SizedBox(height: 12),
        grid(1.1, [for (final w in walls) tile(w.$1, w.$2, WallPainter(w.$1, col))]),
        const SizedBox(height: 18),
        const Row(children: [Text('خلفيات بلس', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)), SizedBox(width: 8), PlusTag()]),
        const SizedBox(height: 10),
        // صورة من الجهاز + التعتيم
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: cur == 'photo' ? C.brand : C.line, width: cur == 'photo' ? 2.5 : 1)),
          child: Column(children: [
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: file.existsSync() && Plus.on ? Image.file(file, key: ValueKey(file.lastModifiedSync()), width: 48, height: 48, fit: BoxFit.cover) : Container(width: 48, height: 48, color: C.lav, child: const Icon(Icons.add_photo_alternate_rounded, color: C.brand)),
              ),
              const SizedBox(width: 12),
              const Expanded(child: Text('صورة من جهازك', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
              SizedBox(width: 92, child: Btn(file.existsSync() && Plus.on ? 'غيّرها' : 'اختر', small: true, line: true, onTap: pick)),
            ]),
            if (cur == 'photo') ...[
              Row(children: [
                const Text('التعتيم', style: TextStyle(fontSize: 13, color: C.muted)),
                Expanded(child: Slider(value: wallDim(chat).clamp(0, .6), max: .6, activeColor: C.brand, onChanged: (v) => set(() => Store.set('wpd:${_s.me}:$chat', (v * 100).round() / 100)))),
              ]),
            ] else if (file.existsSync() && Plus.on)
              TextButton(
                onPressed: () async {
                  await put('photo');
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('استخدمها', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        grid(.72, [for (final w in plusWalls) tile(w.$1, w.$2, ScenePainter(w.$1), plus: true, dark: w.$3)]),
      ]);
    },
  );
}

/// صورة الخلفية: أطول ضلع ١٦٠٠ عشان تبقى خفيفة
Uint8List? _wallJpg(Uint8List b) {
  var im = img.decodeImage(b);
  if (im == null) return null;
  im = img.bakeOrientation(im);
  final k = min(1.0, 1600 / max(im.width, im.height));
  if (k < 1) im = img.copyResize(im, width: (im.width * k).round(), interpolation: img.Interpolation.average);
  return img.encodeJpg(im, quality: 84);
}
