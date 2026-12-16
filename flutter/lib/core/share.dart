import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

/// المشاركة في كل التطبيق. الآيباد يحتاج مكان تطلع منه النافذة، وبدونه التطبيق ينهار
Future<ShareResult> shareIt(BuildContext context, ShareParams p) {
  final b = context.findRenderObject();
  Rect? r;
  if (b is RenderBox && b.hasSize && b.attached) {
    final full = b.localToGlobal(Offset.zero) & b.size, scr = Offset.zero & MediaQuery.sizeOf(context);
    final i = full.intersect(scr);
    r = i.width > 4 && i.height > 4 ? i : Rect.fromCenter(center: scr.center, width: 8, height: 8);
    // شاشة كاملة؟ نطلعها من تحت في النص
    if (r.width > scr.width * .9 && r.height > scr.height * .6) r = Rect.fromCenter(center: Offset(scr.center.dx, scr.bottom - 120), width: 8, height: 8);
  }
  return SharePlus.instance.share(ShareParams(text: p.text, title: p.title, subject: p.subject, files: p.files, uri: p.uri, sharePositionOrigin: r ?? const Rect.fromLTWH(100, 100, 8, 8)));
}
