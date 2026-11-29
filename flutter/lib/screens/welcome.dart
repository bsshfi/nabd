import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/state.dart';
import '../theme.dart';
import 'create.dart';

/// شاشة الترحيب: الدخول بكود العائلة
class Welcome extends StatefulWidget {
  const Welcome({super.key});
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  final _c = TextEditingController();
  String err = '';
  bool busy = false;

  Future<void> _join() async {
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      err = '';
    });
    final e = await S.I.join(_c.text);
    if (!mounted) return;
    setState(() {
      busy = false;
      err = e ?? '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 24), children: [
          Center(child: SvgPicture.asset('assets/brand/logo.svg', width: 74, height: 74)),
          const SizedBox(height: 6),
          const Text('أهلاً بك في نبض', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Baloo', fontSize: 30, fontWeight: FontWeight.w800, height: 1.3)),
          const Text('ارجع لعائلتك أو ابدأ عائلة جديدة', textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 16)),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(25), border: Border.all(color: C.red, width: 3)),
            child: Gl(
              radius: 22,
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('عندي كود العائلة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                const Text('اكتب الكود اللي عند الأب أو الأم', style: TextStyle(fontSize: 14, color: C.muted)),
                const SizedBox(height: 6),
                TextField(
                  controller: _c,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  inputFormatters: [_CodeFormatter()],
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: 3),
                  decoration: InputDecoration(
                    hintText: 'NABD-XXXX-XXXX',
                    hintStyle: const TextStyle(color: C.soft, letterSpacing: 3),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0x223C2882), width: 1.5)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: C.brand, width: 2)),
                  ),
                  onSubmitted: (_) => _join(),
                ),
                const SizedBox(height: 12),
                Btn('رجّعني للعائلة', busy: busy, onTap: _join),
                if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err, textAlign: TextAlign.center, style: const TextStyle(color: C.danger, fontWeight: FontWeight.w600))),
                const SizedBox(height: 8),
                const Text('بعدها تختار مين أنت من الأفراد', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: C.muted)),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          const Gl(
            child: Row(children: [
              Text('🔒', style: TextStyle(fontSize: 24)),
              SizedBox(width: 12),
              Expanded(child: Text('عائلتك فقط. الأسماء والرسائل والصور تتشفّر على جهازك، وما أحد يقدر يقراها غيركم.', style: TextStyle(fontSize: 13.5, color: C.muted, height: 1.6))),
            ]),
          ),
          const SizedBox(height: 22),
          const Text('أول مرة تستخدم نبض؟', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: C.muted)),
          const SizedBox(height: 8),
          Btn('أنشئ عائلة جديدة', line: true, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreateFamily()))),
        ]),
      ),
    );
  }
}

/// يكتب الشرطات تلقائيًا: NABD-XXXX-XXXX
class _CodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue o, TextEditingValue n) {
    var s = n.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9٠-٩]'), '');
    if (s.startsWith('NABD')) s = s.substring(4);
    if (s.length > 8) s = s.substring(0, 8);
    if (s.isEmpty) return const TextEditingValue();
    final out = 'NABD-${s.length > 4 ? '${s.substring(0, 4)}-${s.substring(4)}' : s}';
    return TextEditingValue(text: out, selection: TextSelection.collapsed(offset: out.length));
  }
}
