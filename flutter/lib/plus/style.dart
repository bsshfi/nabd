import 'package:flutter/material.dart';

import '../core/state.dart';
import '../core/store.dart';
import '../theme.dart';
import 'plus.dart';

/* ✚ ألوان الفقاعات وأشكالها وخط المحادثة (تتغيّر عندك بس، ولكل شخص على الجهاز اختياره) */

const bubColors = <(String, String, int, int)>[
  ('brand', 'بنفسجي', 0x8A5CF5, 0x6E3FD9),
  ('olive', 'زيتوني', 0x93A850, 0x6C7F38),
  ('sunset', 'غروب', 0xFF9A4D, 0xE8573F),
  ('sea', 'بحر', 0x34B4DE, 0x1B7FBF),
  ('mint', 'نعناع', 0x35C39A, 0x178A6C),
  ('berry', 'توت', 0xF0639C, 0xC2317A),
  ('night', 'ليل', 0x4A4E8C, 0x262A58),
  ('cocoa', 'كاكاو', 0xA9764E, 0x6E4B2C),
  ('gold', 'ذهبي', 0xE2AE3E, 0xB37F14),
  ('ruby', 'ياقوت', 0xE0525C, 0xA82A3A),
];
const bubShapes = [('classic', 'كلاسيك'), ('pill', 'مدوّرة'), ('soft', 'ناعمة')];

/// (الرمز، الاسم، العائلة، مضروب المقاس، ارتفاع السطر)
const chatFonts = <(String, String, String, double, double)>[
  ('plex', 'الأساسي', 'Plex', 1, 1.45),
  ('baloo', 'مدوّر', 'Baloo', 1.06, 1.4),
  ('messiri', 'أنيق', 'Messiri', 1.06, 1.5),
  ('lemonada', 'مرح', 'Lemonada', .92, 1.6),
  ('amiri', 'نسخ', 'Amiri', 1.14, 1.5),
  ('ruqaa', 'رقعة', 'Ruqaa', 1.14, 1.5),
  ('rakkas', 'عريض', 'Rakkas', 1.1, 1.4),
];

String _g(String k, String d) => Plus.on ? ((Store.get('$k:${S.I.me}') as String?) ?? d) : d;
Future<void> _set(String k, String v) async {
  await Store.set('$k:${S.I.me}', v);
  S.I.refresh();
}

String get bubColor => _g('bubC', 'brand');
String get bubShape => _g('bubS', 'classic');
String get fontKey => _g('chF', 'plex');
Future<void> setBubColor(String v) => _set('bubC', v);
Future<void> setBubShape(String v) => _set('bubS', v);
Future<void> setFontKey(String v) => _set('chF', v);

Color _c(int v) => Color(0xFF000000 | v);
List<Color> bubGrad([String? k]) {
  final x = bubColors.firstWhere((b) => b.$1 == (k ?? bubColor), orElse: () => bubColors.first);
  return [_c(x.$3), _c(x.$4)];
}

BorderRadius bubRadius(bool mine, [String? shape]) {
  switch (shape ?? bubShape) {
    case 'pill':
      return BorderRadius.circular(26);
    case 'soft':
      return BorderRadius.circular(12);
    default:
      const r = Radius.circular(20), t = Radius.circular(6);
      return mine ? const BorderRadius.only(topLeft: r, topRight: r, bottomRight: t, bottomLeft: r) : const BorderRadius.only(topLeft: r, topRight: r, bottomLeft: t, bottomRight: r);
  }
}

BoxDecoration myBub({String? color, String? shape}) =>
    BoxDecoration(gradient: LinearGradient(colors: bubGrad(color), begin: Alignment.topCenter, end: Alignment.bottomCenter), borderRadius: bubRadius(true, shape));

TextStyle msgStyle(Color color, [String? k]) {
  final f = chatFonts.firstWhere((x) => x.$1 == (k ?? fontKey), orElse: () => chatFonts.first);
  return TextStyle(fontFamily: f.$3, fontSize: 17 * f.$4, color: color, height: f.$5);
}

/// شعار «بلس»: متدرّج بنفسجي ← برتقالي (هوية ومض آرك)
const plusGrad = LinearGradient(colors: [Color(0xFF6E3FD9), Color(0xFFC04BD0), Color(0xFFFF8A3D)], begin: Alignment.centerRight, end: Alignment.centerLeft);

class PlusTag extends StatelessWidget {
  final double size;
  final String text;
  const PlusTag({super.key, this.size = 11, this.text = 'بلس +'});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: size * .75, vertical: size * .2),
        decoration: BoxDecoration(gradient: plusGrad, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(color: Colors.white, fontSize: size, fontWeight: FontWeight.w800, height: 1.5)),
      );
}

/// علامة + صغيرة على الخيارات المقفولة
class PlusDot extends StatelessWidget {
  final double size;
  const PlusDot({super.key, this.size = 20});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(gradient: plusGrad, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.6)),
        child: Icon(Icons.add_rounded, size: size * .68, color: Colors.white),
      );
}

/// اختيار لون الفقاعة وشكلها وخط المحادثة
class StyleEditor extends StatefulWidget {
  final Future<bool> Function() unlock; // true لو بلس مفتوح (أو انفتح)
  const StyleEditor({super.key, required this.unlock});
  @override
  State<StyleEditor> createState() => _StyleEditorState();
}

class _StyleEditorState extends State<StyleEditor> {
  late String c = bubColor, sh = bubShape, f = fontKey;

  @override
  Widget build(BuildContext context) {
    Widget head(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 8), child: Text(t, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.muted)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // المعاينة
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: C.lav2, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9), decoration: BoxDecoration(color: Colors.white, borderRadius: bubRadius(false, sh)), child: Text('وش رايكم نطلع نتعشى؟ 🍕', style: msgStyle(C.ink, f))),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9), decoration: myBub(color: c, shape: sh), child: Text('إيه يلا! أنا جاهز 💪', style: msgStyle(Colors.white, f))),
          ),
        ]),
      ),
      head('لون فقاعتي'),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final x in bubColors)
          GestureDetector(
            onTap: () => setState(() => c = x.$1),
            child: SizedBox(
              width: 56,
              child: Column(children: [
                Container(
                  width: 46,
                  height: 46,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c == x.$1 ? C.ink : Colors.transparent, width: 2.5)),
                  child: Container(decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: bubGrad(x.$1), begin: Alignment.topCenter, end: Alignment.bottomCenter))),
                ),
                Text(x.$2, style: TextStyle(fontSize: 11.5, fontWeight: c == x.$1 ? FontWeight.w700 : FontWeight.w500)),
              ]),
            ),
          ),
      ]),
      head('شكلها'),
      Row(children: [
        for (final x in bubShapes)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: GestureDetector(
                onTap: () => setState(() => sh = x.$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: sh == x.$1 ? C.brand : C.line, width: sh == x.$1 ? 2.5 : 1)),
                  child: Column(children: [
                    Container(width: 54, height: 26, decoration: myBub(color: c, shape: x.$1)),
                    const SizedBox(height: 6),
                    Text(x.$2, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ),
          ),
      ]),
      head('خط الرسائل'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final x in chatFonts)
          GestureDetector(
            onTap: () => setState(() => f = x.$1),
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(color: f == x.$1 ? C.brandSoft : Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: f == x.$1 ? C.brand : C.line, width: f == x.$1 ? 2 : 1)),
              child: Center(widthFactor: 1, child: Text(x.$2, style: msgStyle(C.ink, x.$1).copyWith(height: 1.3))),
            ),
          ),
      ]),
      const SizedBox(height: 18),
      Btn('اعتمد', onTap: () async {
        if (!await widget.unlock()) return;
        await setBubColor(c);
        await setBubShape(sh);
        await setFontKey(f);
        if (context.mounted) Navigator.pop(context);
      }),
    ]);
  }
}
