import 'package:flutter/material.dart';

/// ألوان نبض 4.x (الفاتح) — نفس متغيرات index.html
class C {
  static const bg = Color(0xFFFAF7FE);
  static const card = Colors.white;
  static const ink = Color(0xFF231E3A);
  static const muted = Color(0xFF7A7391);
  static const soft = Color(0xFFA7A1BA);
  static const brand = Color(0xFF6E3FD9);
  static const brand2 = Color(0xFF8A5CF5);
  static const brandSoft = Color(0xFFF0EAFE);
  static const lav = Color(0xFFEDE5FD);
  static const lav2 = Color(0xFFF4EFFE);
  static const line = Color(0x123C2882); // rgba(60,40,130,.07)
  static const shadow = Color(0x1A5A3CB4); // rgba(90,60,180,.1)
  static const red = Color(0xFFE5484D);
  static const red2 = Color(0xFFF2707A);
  static const orange = Color(0xFFF07A2B);
  static const orangeSoft = Color(0xFFFFF1E6);
  static const danger = Color(0xFFA3261B);
  static const ok = Color(0xFF1F7A45);
}

Color hex(String? s, [Color fb = C.brand]) {
  if (s == null || s.isEmpty) return fb;
  var h = s.replaceAll('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  final v = int.tryParse(h, radix: 16);
  return v == null ? fb : Color(0xFF000000 | v);
}

ThemeData appTheme() => ThemeData(
      useMaterial3: true,
      fontFamily: 'Plex',
      scaffoldBackgroundColor: C.bg,
      colorScheme: ColorScheme.fromSeed(seedColor: C.brand, primary: C.brand, surface: C.bg),
      textTheme: const TextTheme().apply(bodyColor: C.ink, displayColor: C.ink),
      splashFactory: InkRipple.splashFactory,
    );

/// بطاقة بيضاء ناعمة (.gl2 / .card)
class Gl extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final double blur, dy;
  const Gl({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.radius = 22, this.onTap, this.gradient, this.blur = 18, this.dy = 6});

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        color: gradient == null ? Colors.white : null,
        gradient: gradient,
        borderRadius: r,
        border: Border.all(color: C.line),
        boxShadow: [BoxShadow(color: C.shadow, blurRadius: blur, offset: Offset(0, dy))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(borderRadius: r, onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

/// زر أساسي بنفسجي (.btn)
class Btn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool line, busy, small;
  final Color? color;
  final IconData? icon;
  const Btn(this.label, {super.key, this.onTap, this.line = false, this.busy = false, this.small = false, this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.brand;
    final r = BorderRadius.circular(small ? 12 : 16);
    return Opacity(
      opacity: onTap == null && !busy ? .5 : 1,
      child: Container(
        decoration: BoxDecoration(
          gradient: line ? null : LinearGradient(colors: [Color.lerp(c, Colors.white, .15)!, c], begin: Alignment.topCenter, end: Alignment.bottomCenter),
          color: line ? Colors.white : null,
          borderRadius: r,
          border: line ? Border.all(color: C.line, width: 1.5) : null,
          boxShadow: line ? null : [BoxShadow(color: c.withValues(alpha: .28), blurRadius: 14, offset: const Offset(0, 6))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: r,
            onTap: busy ? null : onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: small ? 14 : 18, vertical: small ? 8 : 14),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (busy)
                  SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: line ? c : Colors.white))
                else ...[
                  if (icon != null) ...[Icon(icon, size: 20, color: line ? c : Colors.white), const SizedBox(width: 6)],
                  Flexible(child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: small ? 14 : 16, color: line ? c : Colors.white))),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

void toast(BuildContext context, String t, {int ms = 2600}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(t, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Plex', fontWeight: FontWeight.w600)),
    behavior: SnackBarBehavior.floating,
    backgroundColor: C.ink.withValues(alpha: .92),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    margin: const EdgeInsets.fromLTRB(24, 0, 24, 100),
    duration: Duration(milliseconds: ms),
  ));
}

/// العدد مع المعدود: نجمة · نجمتين · ٣ نجوم · ١١ نجمة
String arCount(num n, String one, String two, String few) {
  final x = n.round(), m = x % 100;
  return x == 1 ? one : x == 2 ? two : '${arNum(x)} ${m >= 3 && m <= 10 ? few : one}';
}

/// الآيباد: هامش جانبي يخلي صفحات القوائم بعرض مريح في الوسط (صفر في الجوال)
double wideGap(BuildContext c, [double max = 680]) {
  final w = MediaQuery.sizeOf(c).width;
  return w > max + 60 ? (w - max) / 2 : 0;
}

String arNum(num n) => n.toString().replaceAllMapped(RegExp(r'\d'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)]);

String fmtTime(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${arNum(h)}:${arNum(d.minute).padLeft(2, '٠')} ${d.hour < 12 ? 'ص' : 'م'}';
}

const _days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

String fmtDate(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  return '${arNum(d.day)} ${_months[d.month - 1]} ${arNum(d.year)}';
}

String whenShort(int t) {
  final now = DateTime.now(), d = now.millisecondsSinceEpoch - t, x = DateTime.fromMillisecondsSinceEpoch(t);
  if (d < 60000) return 'الحين';
  if (d < 3600000) return 'قبل ${arNum(d ~/ 60000)} د';
  if (x.year == now.year && x.month == now.month && x.day == now.day) return fmtTime(t);
  if (d < 7 * 86400000) return _days[x.weekday - 1];
  return '${arNum(x.day)} ${_months[x.month - 1]}';
}

String fmtDay(int t) {
  final now = DateTime.now(), x = DateTime.fromMillisecondsSinceEpoch(t);
  final a = DateTime(now.year, now.month, now.day), b = DateTime(x.year, x.month, x.day);
  final diff = a.difference(b).inDays;
  if (diff == 0) return 'اليوم';
  if (diff == 1) return 'أمس';
  return '${_days[x.weekday - 1]} ${arNum(x.day)} ${_months[x.month - 1]}';
}
