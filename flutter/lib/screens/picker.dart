import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../theme.dart';
import '../widgets/av.dart';
import '../widgets/pin.dart';

/// «مين معنا اليوم؟» — اختيار الشخص على هذا الجهاز
class Picker extends StatefulWidget {
  final bool all;
  const Picker({super.key, this.all = false});
  @override
  State<Picker> createState() => _PickerState();
}

class _PickerState extends State<Picker> {
  late bool all = widget.all;
  S get s => S.I;

  String _err(ApiErr e) {
    if (e.error == 'bad_pin' || e.error == 'bad_admin_pin') return 'رمز غلط${((e.j['left'] as num?) ?? 0) > 0 ? ' · باقي ${arNum(e.j['left'] as num)} محاولات' : ''}';
    if (e.error == 'locked') return 'انقفل مؤقتاً، جرّب بعد ${arNum((e.j['wait'] as num?) ?? 15)} دقائق';
    return e.network ? 'ما فيه اتصال' : 'صار خطأ، جرّب مرة ثانية';
  }

  Future<void> _pick(String id) async {
    if (s.devTrusted.contains(id) && s.devMembers.contains(id)) {
      if (!s.needsPin(id) || s.devMembers.length == 1) {
        await s.setMe(id);
        _done();
        return;
      }
    }
    if (!s.needsPin(id)) {
      try {
        await s.use(id);
        _done();
      } on ApiErr catch (e) {
        if (mounted) toast(context, _err(e));
      }
      return;
    }
    final r = s.role(id);
    if (r != null && r['pin'] != true) {
      final p = await setPinFlow(context, 'اختر رمز سري لـ${s.nm(id)}');
      if (p == null || !mounted) return;
      try {
        await s.use(id, pin: p);
        _done();
      } on ApiErr catch (e) {
        if (e.error != 'need_admin') {
          if (mounted) toast(context, _err(e));
          return;
        }
        if (!mounted) return;
        await showPin(context, title: 'رمز المدير', sub: 'أول مرة لـ${s.nm(id)} على هذا الجهاز — يحتاج تأكيد المدير', onDone: (a, _) async {
          try {
            await s.use(id, pin: p, adminPin: a);
            if (mounted) Navigator.pop(context);
            _done();
            return null;
          } on ApiErr catch (e2) {
            return _err(e2);
          }
        });
      }
      return;
    }
    await showPin(context, title: 'الرمز السري', sub: s.nm(id), who: id, onDone: (p, _) async {
      try {
        await s.use(id, pin: p);
        if (mounted) Navigator.pop(context);
        _done();
        return null;
      } on ApiErr catch (e) {
        return _err(e);
      }
    });
  }

  void _done() {
    if (mounted && Navigator.canPop(context)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final ids = s.live(), onDev = s.devMembers.where(ids.contains).toList();
    final list = all || onDev.isEmpty ? ids : onDev;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: Column(children: [
            SvgPicture.asset('assets/brand/logo.svg', width: 84, height: 84),
            const SizedBox(height: 8),
            const Text('نبض', style: TextStyle(fontFamily: 'Baloo', fontSize: 34, fontWeight: FontWeight.w800, height: 1.2)),
            const Text('مين معنا اليوم؟', style: TextStyle(color: C.muted, fontSize: 16)),
            const SizedBox(height: 18),
            Expanded(
              child: GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 10,
                childAspectRatio: .78,
                children: [
                  for (final id in list)
                    InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => _pick(id),
                      child: Ink(
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: C.line), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 16, offset: Offset(0, 6))]),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Av(id, size: 72),
                          const SizedBox(height: 8),
                          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Flexible(child: Text(s.nm(id), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                            if (s.needsPin(id)) const Padding(padding: EdgeInsetsDirectional.only(start: 4), child: Icon(Icons.lock_rounded, size: 14, color: C.soft)),
                          ]),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
            if (list.length < ids.length)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Btn('شخص آخر يستخدم هذا الجهاز', line: true, onTap: () {
                  final hasParent = s.devTrusted.any(s.isParent);
                  if (hasParent || s.devMembers.isEmpty) {
                    setState(() => all = true);
                  } else {
                    _parentGate();
                  }
                }),
              ),
            Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'هذا الجهاز مربوط بعائلة '),
                TextSpan(text: '${s.prof['name'] ?? ''}', style: const TextStyle(color: C.ink, fontWeight: FontWeight.w700)),
                if (s.fam['created'] != null || s.acct?['created'] != null) TextSpan(text: ' · منذ ${fmtDate(((s.fam['created'] ?? s.acct?['created']) as num).toInt())}', style: const TextStyle(color: C.soft, fontSize: 12)),
              ]),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, color: C.muted),
            ),
            const Text('ما فيه أحد من خارج العائلة يقدر يدخل', style: TextStyle(fontSize: 12, color: C.soft)),
          ]),
        ),
      ),
    );
  }

  void _parentGate() => parentGate(context, 'إضافة شخص لهذا الجهاز تحتاج رمز الأب أو الأم', () => setState(() => all = true));
}
