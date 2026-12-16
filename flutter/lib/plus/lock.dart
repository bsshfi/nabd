import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../core/config.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../widgets/pin.dart';
import 'plus.dart';

/* ✚ قفل محادثة: ما تنفتح إلا ببصمتك أو وجهك (أو رمزك السري)، ونص رسائلها ينخفي من الرئيسية والإشعارات */

String _k(String chat, [String? who]) => 'lk:${who ?? S.I.me}:$chat';
bool chatLocked(String chat, [String? who]) => Plus.on && Store.get(_k(chat, who)) == true;

/// للإشعارات: مقفولة عند أي شخص على هذا الجهاز؟
bool chatLockedAny(String chat) => S.I.devMembers.any((w) => chatLocked(chat, w));

Future<bool> _bio(String why) async {
  if (Config.demo) return true;
  try {
    final a = LocalAuthentication();
    if (!await a.isDeviceSupported()) return false;
    return await a.authenticate(localizedReason: why);
  } catch (_) {
    return false;
  }
}

/// يفتح المحادثة لو مو مقفولة، أو بعد البصمة. ولو البصمة ما تشتغل: الرمز السري
Future<void> openLocked(BuildContext context, String chat, VoidCallback open) async {
  if (!chatLocked(chat)) return open();
  if (await _bio('افتح محادثة ${S.I.chatTitle(chat)}')) return open();
  if (!context.mounted) return;
  pinGate(context, 'المحادثة مقفولة', open);
}

/// قفل أو فتح القفل
Future<bool> toggleLock(String chat) async {
  final on = Store.get(_k(chat)) == true;
  if (!await _bio(on ? 'تأكيد فتح قفل المحادثة' : 'تأكيد قفل المحادثة')) return false;
  await Store.set(_k(chat), on ? null : true);
  S.I.refresh();
  return true;
}
