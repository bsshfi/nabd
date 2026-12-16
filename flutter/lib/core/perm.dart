import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart' show FirebaseMessaging, AuthorizationStatus;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

/// حالة إذن الإشعارات بنفس الشكل للآيفون والأندرويد
enum NotifPerm { on, off, blocked }

IOSFlutterLocalNotificationsPlugin? get _ios => FlutterLocalNotificationsPlugin().resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

Future<NotifPerm> notifPerm() async {
  if (Platform.isIOS) {
    try {
      // الآيفون يسأل مرة وحدة بس: لو رفض لازم يفتحها من الإعدادات
      final st = (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus;
      if (st == AuthorizationStatus.denied) return NotifPerm.blocked;
      return st == AuthorizationStatus.notDetermined ? NotifPerm.off : NotifPerm.on;
    } catch (_) {
      final p = await _ios?.checkPermissions();
      return p?.isEnabled == true ? NotifPerm.on : NotifPerm.off;
    }
  }
  final st = await Permission.notification.status;
  return st.isGranted ? NotifPerm.on : st.isPermanentlyDenied ? NotifPerm.blocked : NotifPerm.off;
}

Future<void> askNotif() async {
  if (Platform.isIOS) {
    await _ios?.requestPermissions(alert: true, badge: true, sound: true);
  } else {
    await Permission.notification.request();
  }
}

Future<void> openDeviceSettings() async {
  if (Platform.isIOS) {
    await launchUrl(Uri.parse('app-settings:'));
  } else {
    await openAppSettings();
  }
}
