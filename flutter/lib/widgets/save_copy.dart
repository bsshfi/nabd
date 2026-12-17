import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../core/backup.dart';
import '../theme.dart';

/* حفظ نسخة احتياطية بضغطة: Google Drive أو «الملفات». نفس الودجت بعد إنشاء العائلة وبعد شراء بلس (لكل العائلات، بلس أو بدونه) */

class SaveCopy extends StatefulWidget {
  const SaveCopy({super.key});
  @override
  State<SaveCopy> createState() => _SaveCopyState();
}

class _SaveCopyState extends State<SaveCopy> {
  String? busy;
  String err = '';
  bool file = false;

  Future<void> _run(String k) async {
    setState(() {
      busy = k;
      err = '';
    });
    try {
      if (k == 'gd') {
        await GDrive.signIn();
        await Backup.toDrive();
      } else {
        final n = await Backup.toFiles(context, Backup.all);
        if (n != null) file = true;
      }
    } catch (e) {
      err = e is BkErr ? e.msg : 'ما قدرنا نحفظ النسخة، جرّب مرة ثانية';
    }
    if (mounted) setState(() => busy = null);
  }

  Widget _row(String k, String e, String t, String sub, bool done) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: busy != null ? null : () => _run(k),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: done ? const Color(0xFF8FD6AC) : C.line, width: 1.5)),
              child: Row(children: [
                Text(e, style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text(done ? 'انحفظت النسخة، وفيها كود العائلة' : sub, style: const TextStyle(fontSize: 12.5, color: C.muted, height: 1.6)),
                  ]),
                ),
                if (busy == k)
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: C.brand))
                else if (done)
                  const Icon(Icons.check_circle_rounded, color: Color(0xFF1E8E4A))
                else
                  const Text('احفظ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.brand)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (GDrive.ready) _row('gd', '☁️', 'Google Drive', 'في حسابك، وترجع منه على أي جوال', Backup.gdLast != null),
        _row('file', '📁', 'الملفات', Platform.isIOS ? 'iCloud Drive أو على الآيفون' : 'في جوالك، مثل مجلد التنزيلات', file || Backup.fileLast != null),
        if (err != '') Text(err, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: C.danger)),
      ]);
}
