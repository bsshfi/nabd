import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/save_copy.dart';

/* نبض بلس — بعد الشراء: نسخة احتياطية في الجهاز أو Google Drive. النسخة فيها كود العائلة، وبلس مسجّل على العائلة، فيرجع لحاله معها */

Future<void> boughtSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: C.bg,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('مبروك عليكم نبض بلس 🎉', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Baloo', fontSize: 25, fontWeight: FontWeight.w800, height: 1.4)),
            const SizedBox(height: 2),
            const Text('انفتح لكل أجهزة العائلة. سوّ نسخة احتياطية الحين، ولو انحذف التطبيق أو غيّرت جوالك ترجع عائلتك ومعها بلس لحاله.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: C.muted, height: 1.7)),
            const SizedBox(height: 16),
            const SaveCopy(),
            const SizedBox(height: 12),
            Btn('تم', line: true, onTap: () => Navigator.of(c).pop()),
          ]),
        ),
      ),
    );
