import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:share_plus/share_plus.dart';

import '../core/config.dart';
import '../core/crypt.dart';
import '../core/share.dart';
import '../core/state.dart';
import '../plus/plus.dart';
import '../theme.dart';
import '../widgets/av.dart';
import '../widgets/member_form.dart';
import '../widgets/pin.dart';
import '../widgets/save_copy.dart';

/// إنشاء عائلة جديدة (createFlow في app.js): خطوتين، وبعدها كود العائلة
class CreateFamily extends StatefulWidget {
  const CreateFamily({super.key});
  @override
  State<CreateFamily> createState() => _CreateFamilyState();
}

class _CreateFamilyState extends State<CreateFamily> {
  int step = 1;
  final fam = TextEditingController();
  late final meName = TextEditingController(text: 'بابا');
  late Map<String, dynamic> me = {'id': rid(9), 'name': 'بابا', 'kind': 'parent', 'g': 'm', 'av': charAv(true, 'm')};
  final List<Map<String, dynamic>> list = [];
  String err = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Plus.loadFree().then((_) => mounted ? setState(() {}) : null);
  }

  /// العائلة العادية اكتملت؟ (الباقي ينضاف بعد الإنشاء مع بلس)
  bool get full => Plus.free > 0 && list.length + 1 >= Plus.free;

  String kindLabel(Map m) => m['kind'] == 'parent' ? (m['g'] == 'f' ? 'أم' : 'أب') : (m['g'] == 'f' ? 'بنت' : 'ولد');

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        counterText: '',
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0x223C2882), width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: C.brand, width: 2)),
      );

  Widget _head(String t, String pill) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          Material(
            color: Colors.white,
            shape: const CircleBorder(side: BorderSide(color: C.line)),
            child: InkWell(customBorder: const CircleBorder(), onTap: () => step == 2 ? setState(() => step = 1) : Navigator.pop(context), child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_forward_rounded))),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(99)), child: Text(pill, style: const TextStyle(color: C.brand, fontWeight: FontWeight.w700))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16 + wideGap(context, 520), 16, 16 + wideGap(context, 520), 16),
          child: step == 1 ? _step1() : _step2(),
        ),
      ),
    );
  }

  Widget _step1() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _head('عائلة جديدة', '١ من ٢'),
        Gl(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('اسم العائلة', style: TextStyle(fontSize: 14, color: C.muted)),
            const SizedBox(height: 6),
            TextField(controller: fam, maxLength: 30, decoration: _dec('مثلاً: آل باسل')),
            const SizedBox(height: 14),
            const Text('اسمك في التطبيق', style: TextStyle(fontSize: 14, color: C.muted)),
            const SizedBox(height: 6),
            TextField(controller: meName, maxLength: 20, decoration: _dec('')),
            const SizedBox(height: 14),
            const Text('أنت', style: TextStyle(fontSize: 14, color: C.muted)),
            const SizedBox(height: 6),
            Row(children: [
              for (final g in const [('m', 'الأب'), ('f', 'الأم')])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Material(
                      color: me['g'] == g.$1 ? C.brand : Colors.white,
                      shape: StadiumBorder(side: BorderSide(color: me['g'] == g.$1 ? C.brand : const Color(0x223C2882))),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => setState(() {
                          me['g'] = g.$1;
                          if (['بابا', 'ماما', ''].contains(meName.text)) meName.text = g.$1 == 'f' ? 'ماما' : 'بابا';
                          me['av'] = charAv(true, g.$1);
                        }),
                        child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(g.$2, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: me['g'] == g.$1 ? Colors.white : C.ink))),
                      ),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(18)),
          child: const Row(children: [
            Icon(Icons.shield_rounded, color: C.brand),
            SizedBox(width: 10),
            Expanded(child: Text('أنت مدير المجموعة الدائم. تقدر تعطي الإشراف لغيرك وتشيله، وما أحد يقدر يشيله منك.', style: TextStyle(fontSize: 13.5, height: 1.6))),
          ]),
        ),
        const Spacer(),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(err, textAlign: TextAlign.center, style: const TextStyle(color: C.danger, fontWeight: FontWeight.w600))),
        Btn('التالي', onTap: () {
          if (fam.text.trim().isEmpty) return setState(() => err = 'اكتب اسم العائلة');
          if (meName.text.trim().isEmpty) return setState(() => err = 'اكتب اسمك');
          me['name'] = meName.text.trim();
          if (list.isEmpty) {
            final g2 = me['g'] == 'f' ? 'm' : 'f';
            list.add({'id': rid(9), 'name': g2 == 'f' ? 'ماما' : 'بابا', 'kind': 'parent', 'g': g2, 'av': charAv(true, g2)});
          }
          setState(() {
            err = '';
            step = 2;
          });
        }),
      ]);

  Widget _memberRow(Map<String, dynamic> m, {String? sub, Widget? trail}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Av(null, size: 44, av: m['av'] as Map, name: m['name']),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m['name'], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              Text(sub ?? kindLabel(m), style: const TextStyle(fontSize: 12.5, color: C.muted)),
            ]),
          ),
          if (trail != null) trail,
        ]),
      );

  Widget _step2() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _head('أفراد العائلة', '٢ من ٢'),
        Expanded(
          child: ListView(children: [
            Gl(
              child: Column(children: [
                _memberRow(me,
                    sub: 'مدير المجموعة',
                    trail: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(99)), child: const Text('أنت', style: TextStyle(color: C.brand, fontWeight: FontWeight.w700)))),
                for (var i = 0; i < list.length; i++) ...[
                  const Divider(height: 1, color: C.line),
                  InkWell(
                    onTap: () async {
                      final r = await memberForm(context, m: list[i]);
                      if (r != null) setState(() => list[i] = r);
                    },
                    child: _memberRow(list[i], trail: IconButton(onPressed: () => setState(() => list.removeAt(i)), icon: const Icon(Icons.delete_outline_rounded, color: C.muted))),
                  ),
                ],
              ]),
            ),
            const SizedBox(height: 12),
            if (full)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(16)),
                child: Text('العائلة العادية ${arNum(Plus.free)} أفراد. عائلتكم أكبر؟ أنشئها الحين، وضيف الباقي مع نبض بلس.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: C.brand, fontWeight: FontWeight.w600, height: 1.6)),
              )
            else
              Btn('＋ أضف فرد', line: true, onTap: () async {
              final r = await memberForm(context);
              if (r != null) setState(() => list.add(r));
            }),
            const SizedBox(height: 10),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text('الأطفال يتكلمون مع الأب والأم فقط، وكل العائلة مع بعض في محادثة «العائلة». تقدر تضيف وتعدّل بعدين.', style: TextStyle(fontSize: 13.5, color: C.muted, height: 1.6)),
            ),
          ]),
        ),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(err, textAlign: TextAlign.center, style: const TextStyle(color: C.danger, fontWeight: FontWeight.w600))),
        Btn(busy ? 'نجهّز عائلتك…' : 'أنشئ العائلة', busy: busy, onTap: () async {
          final pin = await setPinFlow(context, 'اختر رمز سري من ٤ أرقام لحسابك');
          if (pin == null || !mounted) return;
          setState(() {
            busy = true;
            err = '';
          });
          final e = await S.I.createFamily(fam.text.trim(), me, list, pin);
          if (!mounted) return;
          if (e != null) {
            setState(() {
              busy = false;
              err = e;
            });
            return;
          }
          Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const CodeScreen(first: true)));
        }),
      ]);
}

/// كود العائلة بعد الإنشاء (showCode)
class CodeScreen extends StatelessWidget {
  final bool first;
  const CodeScreen({super.key, this.first = false});

  @override
  Widget build(BuildContext context) {
    final s = S.I;
    final code = (s.acct?['code'] as String?) ?? '';
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(child: ListView(padding: EdgeInsets.fromLTRB(16 + wideGap(context, 520), 16, 16 + wideGap(context, 520), 8), children: [
            const SizedBox(height: 10),
            Center(child: SvgPicture.asset('assets/brand/logo.svg', width: 74)),
            const SizedBox(height: 8),
            Text('جاهزة ${'${s.prof['name']}'.startsWith('عائلة') ? '' : 'عائلة '}${s.prof['name']} 🎉', textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Baloo', fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            Gl(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Row(children: [Text('🔑', style: TextStyle(fontSize: 20)), SizedBox(width: 8), Text('كود العائلة', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))]),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: C.brand.withValues(alpha: .4), width: 1.5)),
                  child: Text(code, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: 2)),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: Btn('نسخ', small: true, onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    toast(context, 'انتسخ ✓');
                  })),
                  const SizedBox(width: 8),
                  Expanded(child: Btn('مشاركة', small: true, line: true, onTap: () => shareIt(context, ShareParams(text: 'انضم لعائلة ${s.prof['name']} في نبض 💜\nالكود: $code\n${Config.site}/#j=$code')))),
                ]),
                const SizedBox(height: 10),
                const Text('اكتبه على تابلت الأطفال وجوال الأم عشان ينضمون. وإذا انحذف التطبيق من أي جهاز، هذا الكود يرجّعه للعائلة. احفظه في مكان آمن.', style: TextStyle(fontSize: 13.5, color: C.muted, height: 1.6)),
              ]),
            ),
            const SizedBox(height: 16),
            const Text('أو احفظ نسخة فيها الكود', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const SaveCopy(),
          ])),
          Padding(
            padding: EdgeInsets.fromLTRB(16 + wideGap(context, 520), 4, 16 + wideGap(context, 520), 16),
            child: SizedBox(
              width: double.infinity,
              child: Btn(first ? 'يلا نبدأ' : 'تم', onTap: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
              }),
            ),
          ),
        ]),
      ),
    );
  }
}
