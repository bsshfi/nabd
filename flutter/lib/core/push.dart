import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:cryptography_flutter/cryptography_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../plus/lock.dart';
import 'api.dart';
import 'config.dart';
import 'crypt.dart';
import 'state.dart';
import 'store.dart';

/* نبض — الإشعارات (Firebase). السيرفر يرسل بيانات بدون نص مقروء، والجهاز يفك التشفير ويكتب الإشعار بنفسه (نفس sw.js) */

final _ln = FlutterLocalNotificationsPlugin();
const _chMsg = AndroidNotificationChannel('msgs', 'الرسائل', description: 'رسائل العائلة', importance: Importance.high);
final _chNudge = AndroidNotificationChannel('nudge', 'النبضة', description: 'لما أحد من أهلك يناديك', importance: Importance.max, vibrationPattern: Int64List.fromList([0, 600, 200, 600, 200, 900]), enableVibration: true);
const _chOther = AndroidNotificationChannel('other', 'تنبيهات أخرى', description: 'النسخة الاحتياطية والإعلانات', importance: Importance.defaultImportance);

int _nid(String tag) => tag.hashCode & 0x7FFFFFFF;

Future<void> _initLocal({void Function(NotificationResponse)? onTap}) async {
  await _ln.initialize(const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_nabd'),
          // الإذن نطلبه لحالنا بعد ما يدخل العائلة، مو أول ما يفتح
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false)), onDidReceiveNotificationResponse: onTap);
  final a = _ln.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await a?.createNotificationChannel(_chMsg);
  await a?.createNotificationChannel(_chNudge);
  await a?.createNotificationChannel(_chOther);
}

/// يشتغل لما يوصل إشعار والتطبيق بالخلفية أو مقفول
@pragma('vm:entry-point')
Future<void> nabdBackground(RemoteMessage msg) async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterCryptography.enable();
  await Firebase.initializeApp();
  await Store.init();
  await S.I.load();
  await _initLocal();
  await Push.show(msg.data, visible: false);
}

class Push {
  static bool _ok = false;
  static String? _token;

  /// فتح من إشعار: chat:<id> أو nudge:<json>
  static void Function(String payload)? onOpen;
  static String? _launch;

  static Future<void> init() async {
    if (Config.demo || _ok) return;
    try {
      await Firebase.initializeApp();
      _ok = true;
      await _initLocal(onTap: (r) => _open(r.payload));
      final l = await _ln.getNotificationAppLaunchDetails();
      if (l != null && l.didNotificationLaunchApp) _launch = l.notificationResponse?.payload;
      if (Platform.isIOS) {
        // الآيفون: النظام يعرض الإشعار بنفسه والتطبيق مقفل، وهنا نستقبل الضغطة عليه
        FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(payloadOf(m.data)));
        final m = await FirebaseMessaging.instance.getInitialMessage();
        if (m != null) _launch = payloadOf(m.data);
      } else {
        FirebaseMessaging.onBackgroundMessage(nabdBackground);
      }
      FirebaseMessaging.onMessage.listen((m) {
        final vis = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
        S.I.syncNow();
        if (!Platform.isIOS || vis) show(m.data, visible: vis);
      });
      FirebaseMessaging.instance.onTokenRefresh.listen(_send);
      await register();
    } catch (e) {
      debugPrint('push init: $e');
    }
  }

  /// نطلب الإذن (أندرويد ١٣+) ونرسل رمز الجهاز للسيرفر
  static Future<void> register() async {
    if (!_ok || !S.I.joined) return;
    try {
      final st = await FirebaseMessaging.instance.requestPermission();
      S.I.notif = st.authorizationStatus == AuthorizationStatus.denied ? 'denied' : 'granted';
      if (Platform.isIOS && await FirebaseMessaging.instance.getAPNSToken() == null) {
        await Future.delayed(const Duration(seconds: 3)); // رمز أبل يتأخر شوي أول مرة
        if (await FirebaseMessaging.instance.getAPNSToken() == null) return;
      }
      final t = await FirebaseMessaging.instance.getToken();
      if (t != null) await _send(t);
    } catch (e) {
      debugPrint('push token: $e');
    }
  }

  static Future<void> _send(String t) async {
    if (!S.I.joined) return;
    final key = 'fcm:${S.I.acct?['dev']}';
    if (_token == t && Store.get('fcmSent') == key) return;
    try {
      await Api.post('/sub', {'fcm': t, if (Platform.isIOS) 'ios': 1});
      _token = t;
      await Store.set('fcmSent', key);
    } catch (_) {}
  }

  /// نبلّغ الشاشات بالفتح اللي جا من إشعار (بعد ما يجهز التطبيق)
  static void ready() {
    final p = _launch;
    _launch = null;
    if (p != null) _open(p);
  }

  static void _open(String? p) {
    if (p == null || p.isEmpty) return;
    if (onOpen != null) {
      onOpen!(p);
    } else {
      _launch = p;
    }
  }

  /// وين نروح لو ضغط على إشعار الآيفون
  static String payloadOf(Map<String, dynamic> data) {
    try {
      final it = jsonDecode(data['j'] as String) as Map;
      if (it['t'] == 'm' && it['k'] != 'ev') return 'chat:${it['chat'] ?? 'g'}';
      if (it['t'] == 'n') return 'nudge:${jsonEncode({'id': it['id'], 'f': it['f'], 'to': it['to'], 'n': it['n']})}';
    } catch (_) {}
    return '';
  }

  static Future<void> cancelNudge(String id) async {
    if (_ok) await _ln.cancel(_nid('nudge-$id'));
  }

  /// نكتب الإشعار من البيانات (نفس onPush في sw.js)
  static Future<void> show(Map<String, dynamic> data, {required bool visible}) async {
    Map<String, dynamic> it;
    try {
      it = Map<String, dynamic>.from(jsonDecode(data['j'] as String) as Map);
    } catch (_) {
      return;
    }
    final s = S.I;
    if (!s.joined) return;
    String title = 'نبض', body = '', tag = 'nabd', payload = '';
    var ch = _chOther;
    var big = false;
    switch (it['t']) {
      case 'm':
        if (visible) return; // التطبيق مفتوح: يطلع الشريط داخل التطبيق
        final from = s.nm(it['s']), chat = it['chat'] as String? ?? 'g', parts = S.chatParts(chat);
        if (parts == null) {
          title = '$from · ${(s.prof['group'] as Map?)?['name'] ?? 'العائلة'}';
        } else {
          final to = parts.firstWhere((x) => x != it['s'], orElse: () => '');
          title = s.devMembers.length > 1 && to.isNotEmpty ? '$from ← ${s.nm(to)}' : from;
        }
        final k = it['k'] as String? ?? 'text';
        body = kindLabel[k] ?? 'رسالة';
        if (k == 'text' && (it['p'] as String? ?? '').isNotEmpty) {
          try {
            body = ((await Crypt.decJSON(it['p']))['x'] as String?) ?? body;
          } catch (_) {}
        }
        if (k == 'ev') {
          var x = '', kind = 'buy';
          try {
            x = ((await Crypt.decJSON(it['p']))['x'] as String?) ?? '';
          } catch (_) {}
          try {
            final t = jsonDecode(Crypt.unpack(await Crypt.dec(it['b'])).$1['text'])['t'];
            kind = t == 'task' || t == 'rw' ? t : 'buy';
          } catch (_) {}
          if (x.isEmpty) return;
          title = kind == 'task' ? '✅ مهامي' : kind == 'rw' ? '🎁 المكافآت' : '🛒 نبي من البقالة';
          body = x;
          tag = 'ev-$kind';
          payload = 'ev:$kind';
          ch = _chMsg;
          break;
        }
        if (k == 'react') {
          var e = '';
          try {
            e = (Crypt.unpack(await Crypt.dec(it['b'])).$1['e'] as String?) ?? '';
          } catch (_) {}
          if (e.isEmpty) return;
          final f = s.fem(it['s']);
          title = from;
          body = e == '⭐' ? '${f ? 'عطتك' : 'عطاك'} نجمة ⭐ على رسالتك' : '${f ? 'تفاعلت ' : 'تفاعل '}$e على رسالتك';
          tag = 'react-$chat';
          payload = 'chat:$chat';
          ch = _chMsg;
          break;
        }
        // 🔒 محادثة مقفولة (بلس): بدون نص
        if (chatLockedAny(chat)) body = 'رسالة جديدة 🔒';
        tag = 'chat-$chat';
        payload = 'chat:$chat';
        ch = _chMsg;
        big = true;
      case 'n':
        final from = s.nm(it['f']), f = s.fem(it['f']), many = s.devMembers.length > 1;
        title = '💓 $from ${many ? '${f ? 'تنادي ' : 'ينادي '}${s.nm(it['to'])}' : (f ? 'تناديك' : 'يناديك')}';
        body = 'افتح نبض ورد ${f ? 'عليها' : 'عليه'} بصوت أو كتابة أو صورة أو رسمة';
        tag = 'nudge-${it['id']}';
        payload = 'nudge:${jsonEncode({'id': it['id'], 'f': it['f'], 'to': it['to'], 'n': it['n']})}';
        ch = _chNudge;
        // وصلت للجهاز ← «وصلت» عند الأب
        Api.post('/nudge/state', {'id': it['id'], 'state': 'delivered'}).ignore();
      case 'ns':
        final from = s.nm(it['f']), f = s.fem(it['f']), id = _nid('nudge-${it['id']}');
        await _ln.cancel(id);
        await _ln.show(id, 'نبض', '$from ${f ? 'وقّفت' : 'وقّف'} النبضة', NotificationDetails(android: AndroidNotificationDetails(_chOther.id, _chOther.name, importance: Importance.low, priority: Priority.low, silent: true, timeoutAfter: 4000)));
        return;
      case 'b':
        title = '💾 وقت النسخة الاحتياطية';
        body = 'احفظ نسخة كاملة من رسائل العائلة وصورها على جهازك';
        tag = 'backup';
      case 'x':
        title = (it['title'] as String?) ?? 'نبض';
        body = (it['body'] as String?) ?? '';
        tag = 'bcast-${DateTime.now().millisecondsSinceEpoch}';
      default:
        return;
    }
    final nudge = ch.id == 'nudge';
    await _ln.show(
      _nid(tag),
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          ch.id,
          ch.name,
          channelDescription: ch.description,
          importance: ch.importance,
          priority: nudge ? Priority.max : Priority.high,
          category: nudge ? AndroidNotificationCategory.call : AndroidNotificationCategory.message,
          fullScreenIntent: false,
          vibrationPattern: nudge ? _chNudge.vibrationPattern : null,
          styleInformation: big ? BigTextStyleInformation(body) : null,
          color: const Color(0xFF6E3FD9),
          when: DateTime.now().millisecondsSinceEpoch,
          autoCancel: true,
          ongoing: false,
        ),
        iOS: DarwinNotificationDetails(threadIdentifier: tag, interruptionLevel: nudge ? InterruptionLevel.timeSensitive : InterruptionLevel.active),
      ),
      payload: payload,
    );
  }
}
