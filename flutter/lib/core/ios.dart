import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import '../plus/lock.dart';
import 'state.dart';

/// جسر صغير للآيفون (AppDelegate): رقم الأيقونة، ومفتاح العائلة لملحق الإشعارات عشان يكتب الاسم والنص بدل «رسالة جديدة»
class IosBridge {
  static const _c = MethodChannel('nabd/ios');
  static Future<void> badge(int n) => _call('badge', n);

  static String _last = '';

  /// نحدّث نسخة الملحق كل ما تغيّرت الأسماء أو الأقفال (وتنمسح لو انفصل الجهاز)
  static void sync() {
    if (!Platform.isIOS) return;
    final s = S.I;
    if (!s.joined) {
      if (_last != '-') _call('share', null);
      _last = '-';
      return;
    }
    final chats = <String>{for (final w in s.devMembers) ...s.chatsFor(w)};
    final v = <String, dynamic>{
      'key': s.acct!['key'],
      'names': {for (final id in s.members.keys) id: s.nm(id)},
      'fem': s.members.keys.where(s.fem).toList(),
      'mine': s.devMembers,
      'locked': chats.where(chatLockedAny).toList(),
      'group': s.grp['name'],
    };
    final j = jsonEncode(v);
    if (j == _last) return;
    _last = j;
    _call('share', v);
  }

  static Future<void> _call(String m, Object? a) async {
    if (!Platform.isIOS) return;
    try {
      await _c.invokeMethod(m, a);
    } catch (_) {}
  }
}
