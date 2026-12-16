import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../theme.dart';
import 'av.dart';

/// لوحة الرمز السري (pinPad في app.js). onDone يرجّع رسالة خطأ (أو null = تم ويقفل)
class PinPad extends StatefulWidget {
  final String title, sub;
  final String? who;
  final Future<String?> Function(String pin, void Function(String) setSub) onDone;
  const PinPad({super.key, required this.title, this.sub = '', this.who, required this.onDone});
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String v = '', err = '';
  late String sub = widget.sub;
  bool busy = false;
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 360));

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _k(String k) async {
    if (busy) return;
    HapticFeedback.selectionClick();
    if (k == 'b') {
      if (v.isNotEmpty) setState(() => v = v.substring(0, v.length - 1));
      return;
    }
    if (v.length >= 4) return;
    setState(() => v += k);
    if (v.length == 4) {
      await Future.delayed(const Duration(milliseconds: 120));
      setState(() => busy = true);
      final e = await widget.onDone(v, (t) => setState(() => sub = t));
      if (!mounted) return;
      if (e == null) {
        if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
        return;
      }
      setState(() {
        busy = false;
        v = '';
        err = e;
      });
      if (e.isNotEmpty) {
        HapticFeedback.heavyImpact();
        _shake.forward(from: 0);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (widget.who != null) ...[Av(widget.who, size: 72), const SizedBox(height: 6)],
        Text(widget.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        Text(sub, style: const TextStyle(fontSize: 14, color: C.muted)),
        const SizedBox(height: 18),
        AnimatedBuilder(
          animation: _shake,
          builder: (_, c) => Transform.translate(offset: Offset(sin(_shake.value * pi * 6) * 9 * (1 - _shake.value), 0), child: c),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 4; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                margin: const EdgeInsets.symmetric(horizontal: 8),
                width: 16,
                height: 16,
                decoration: BoxDecoration(shape: BoxShape.circle, color: i < v.length ? C.brand : Colors.transparent, border: Border.all(color: i < v.length ? C.brand : C.soft, width: 2)),
              ),
          ]),
        ),
        SizedBox(height: 26, child: Center(child: Text(err, style: const TextStyle(color: C.danger, fontWeight: FontWeight.w600)))),
        Directionality(
          textDirection: TextDirection.ltr,
          child: GridView.count(
            shrinkWrap: true,
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 14,
            childAspectRatio: 1.6,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final k in ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'x', '0', 'b'])
                Material(
                  color: k == 'x' || k == 'b' ? Colors.transparent : C.brandSoft,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => k == 'x' ? Navigator.pop(context) : _k(k),
                    child: Center(
                      child: busy && k == '0'
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                          : Text(k == 'x' ? 'إلغاء' : k == 'b' ? '⌫' : k, style: TextStyle(fontSize: k == 'x' ? 16 : 26, fontWeight: FontWeight.w600, color: C.ink)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

Future<void> showPin(BuildContext context, {required String title, String sub = '', String? who, required Future<String?> Function(String, void Function(String)) onDone}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => SafeArea(child: PinPad(title: title, sub: sub, who: who, onDone: onDone)),
  );
}

/// رمز جديد مرتين للتأكيد ← يرجّعه، أو null لو انلغى
Future<String?> setPinFlow(BuildContext context, String title) async {
  String? first, done;
  await showPin(context, title: title, sub: 'ما يعرفه إلا أنت', onDone: (p, setSub) async {
    if (first == null) {
      first = p;
      setSub('اكتبه مرة ثانية للتأكيد');
      return '';
    }
    if (p != first) {
      first = null;
      setSub('ما يعرفه إلا أنت');
      return 'ما تطابق، اكتبه من جديد';
    }
    done = p;
    return null;
  });
  return done;
}

/// يقفل اللوحة بعد ما يتم
void closePin(BuildContext context) {
  if (Navigator.canPop(context)) Navigator.pop(context);
}

String pinErr(ApiErr e) {
  if (e.error == 'bad_pin' || e.error == 'bad_admin_pin') return 'رمز غلط${((e.j['left'] as num?) ?? 0) > 0 ? ' · باقي ${arNum(e.j['left'] as num)} محاولات' : ''}';
  if (e.error == 'locked') return 'انقفل مؤقتاً، جرّب بعد ${arNum((e.j['wait'] as num?) ?? 15)} دقائق';
  return e.network ? 'ما فيه اتصال' : 'صار خطأ، جرّب مرة ثانية';
}

/// خيار محمي برمز الأب أو الأم (parentGate في app.js)
void parentGate(BuildContext context, String why, VoidCallback fn) {
  final s = S.I;
  if (s.isParent(s.me) && s.devTrusted.contains(s.me)) return fn();
  pinGate(context, why, fn);
}

/// يطلب رمز الأب أو الأم دايماً
void pinGate(BuildContext context, String why, VoidCallback fn) {
  showPin(context, title: 'رمز وليّ الأمر', sub: why, onDone: (p, _) async {
    try {
      await Api.post('/pin/check', {'pin': p});
      Future.microtask(fn);
      return null;
    } on ApiErr catch (e) {
      return pinErr(e);
    }
  });
}
