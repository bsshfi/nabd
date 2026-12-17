import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, FileMode, Platform;
import 'dart:ui' show ImageFilter;

import 'package:cryptography_flutter/cryptography_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/config.dart';
import 'core/crypt.dart';
import 'core/engine.dart';
import 'core/ev.dart';
import 'core/ios.dart';
import 'core/push.dart';
import 'core/remote.dart';
import 'core/backup.dart';
import 'core/state.dart';
import 'core/store.dart';
import 'plus/book.dart';
import 'plus/effects.dart';
import 'plus/bought.dart';
import 'plus/lock.dart';
import 'plus/plus.dart';
import 'plus/report.dart';
import 'plus/screen.dart';
import 'screens/backup.dart';
import 'screens/chat_extras.dart' show wallSheet;
import 'screens/chat.dart';
import 'screens/create.dart' show CodeScreen;
import 'screens/draw.dart';
import 'screens/family_tools.dart';
import 'screens/home.dart';
import 'screens/nudge.dart';
import 'screens/picker.dart';
import 'screens/settings.dart';
import 'screens/tabs.dart';
import 'screens/welcome.dart';
import 'theme.dart';
import 'widgets/av.dart';
import 'widgets/icons.dart';
import 'core/wamd_stats.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // عدّاد الاستخدام المجهول (لوحة الإدارة): متصل الآن، النسخة (APK أو Google Play)، الإصدار
  if (!const bool.fromEnvironment('DEMO')) WamdStats.start('nabd');
  FlutterCryptography.enable();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(_bars);
  // نخفي أزرار التنقل تحت (ترجع بسحبة من تحت) ونخلي شريط الساعة فوق
  hideNavBar();
  // إذا سحب من تحت وطلعت أزرار النظام، نخفيها بعد ٣ ثواني (مثل الألعاب)
  if (Platform.isAndroid) SystemChrome.setSystemUIChangeCallback((_) async {
    if (DateTime.now().millisecondsSinceEpoch - _navHidAt < 1500) return;
    _navT?.cancel();
    _navT = Timer(const Duration(seconds: 3), hideNavBar);
  });
  await Store.init();
  if (Config.demo) await _seedDemo();
  await S.I.load();
  S.I.start();
  runApp(const NabdApp());
}

const _bars = SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark, statusBarBrightness: Brightness.light, systemNavigationBarColor: Colors.transparent);

/// وقت اللقطة: في السجل (أندرويد) وفي ملف داخل التطبيق (محاكي الآيفون)
// ignore: avoid_print
void _log(String n) => print('NABDT $n');
void _mark(String n) {
  // ignore: avoid_print
  print('NABDSHOT $n');
  if (Platform.isIOS) File('${Store.mediaFile('x').parent.parent.path}/shot.txt').writeAsStringSync('$n\n', mode: FileMode.append, flush: true);
}

/// ننتظر سكربت اللقطات يكتب اسم الصورة في ack.txt (الآيفون)، وفي الأندرويد نعطيه وقت ثابت
Future<void> _shotDone(String n) async {
  if (!Platform.isIOS) return Future.delayed(const Duration(seconds: 3));
  final f = File('${Store.mediaFile('x').parent.parent.path}/ack.txt');
  for (var i = 0; i < 500; i++) {
    await Future.delayed(const Duration(milliseconds: 150));
    if (f.existsSync() && f.readAsStringSync().contains('<$n>')) return;
  }
}

/// بيانات عرض ثابتة للقطات الشاشة الآلية (--dart-define=DEMO=true فقط)
Future<void> _seedDemo() async {
  if (Store.get('acct') != null) return;
  final now = DateTime.now().millisecondsSinceEpoch;
  await Store.set('acct', {'fam': 'f1', 'dev': 'd1', 'token': 'demo', 'key': b64e(randBytes(32)), 'code': 'NABD-AB23-CD45', 'created': now - 90 * 86400000});
  await Store.set('profile', {
    'rev': 1,
    'data': {
      'name': 'عائلة سالم',
      'members': {
        'dad': {'name': 'بابا', 'kind': 'parent', 'g': 'm', 'av': {'ch': {'s': 2, 'h': 'short', 'hc': 0, 'hw': 'shmagh', 'o': 'thobe', 'e': 'smile', 'b': 3}, 'bg': '#E3E8EF', 'fr': 'gold'}, 'bd': '1988-03-10'},
        'mom': {'name': 'ماما', 'kind': 'parent', 'g': 'f', 'av': {'ch': {'s': 1, 'h': 'long', 'hc': 0, 'hw': 'hijab', 'wc': 1, 'o': 'abaya', 'e': 'smile'}, 'bg': '#E6E0FA', 'fr': 'flowers'}},
        'k1': {'name': 'نورة', 'kind': 'child', 'g': 'f', 'av': {'ch': {'s': 1, 'h': 'long', 'hc': 1, 'hw': 'none', 'o': 'dress', 'oc': 6, 'e': 'grin'}, 'bg': '#FAD9E6', 'fr': 'crown'}, 'bd': _bdSoon()},
        'k2': {'name': 'خالد', 'kind': 'child', 'g': 'm', 'av': {'ch': {'s': 1, 'h': 'short', 'hc': 0, 'hw': 'shmagh', 'o': 'thobe', 'e': 'grin'}, 'bg': '#DCEBFA', 'fr': 'ball'}, 'bd': '2019-06-01'},
        'k3': {'name': 'فهد', 'kind': 'child', 'g': 'm', 'av': {'ch': {'s': 2, 'h': 'spiky', 'hc': 1, 'hw': 'cap', 'wc': 2, 'o': 'hoodie', 'oc': 3, 'e': 'laugh'}, 'bg': '#FFF0C2'}, 'bd': '2021-02-14'},
      },
      'order': ['dad', 'mom', 'k1', 'k2', 'k3'],
      'group': {'name': 'العائلة'},
    }
  });
  await Store.set('roles', [
    {'id': 'dad', 'kind': 'parent', 'admin': true, 'pin': true},
    {'id': 'mom', 'kind': 'parent', 'admin': false, 'pin': true},
    {'id': 'k1', 'kind': 'child'},
    {'id': 'k2', 'kind': 'child'},
    {'id': 'k3', 'kind': 'child'},
  ]);
  await Store.set('fam', {'created': now - 90 * 86400000, 'owner': 'dad', 'links': []});
  await Store.set('dev', {'members': ['dad'], 'trusted': ['dad']});
  await Store.set('me', 'dad');
  // محادثات العرض: كتابة، صوت، رسمات بنجوم، وتفاعلات
  final m0 = now - 3 * 3600000;
  final list = <Map<String, dynamic>>[
    {'chat': 'g', 's': 'mom', 'k': 'text', 'text': 'صباح الخير يا أحلى عائلة ☀️', 'dt': 0},
    {'chat': 'g', 's': 'k1', 'k': 'text', 'text': 'صباح النور ماما 💕', 'dt': 2},
    {'chat': 'g', 's': 'k3', 'k': 'draw', 'img': 'draw1', 'w': 900, 'h': 1100, 'dt': 20, 're': {'dad': '⭐', 'mom': '❤️'}},
    {'chat': 'g', 's': 'dad', 'k': 'text', 'text': 'ما شاء الله يا فهد! رسمة تجنن 🌈⭐', 'dt': 22, 're': {'k3': '😍'}},
    {'chat': 'g', 's': 'k2', 'k': 'voice', 'dur': 6.4, 'dt': 40},
    {'chat': 'g', 's': 'mom', 'k': 'text', 'text': 'الغدا جاهز 🍽️ تعالوا', 'dt': 95},
    {'chat': 'g', 's': 'k1', 'k': 'text', 'text': '🏃‍♀️🏃‍♀️', 'dt': 96},
    {'chat': 'p:dad:k1', 's': 'k1', 'k': 'text', 'text': 'بابا متى ترجع من الدوام؟', 'dt': 120},
    {'chat': 'p:dad:k1', 's': 'dad', 'k': 'voice', 'dur': 4.2, 'dt': 122},
    {'chat': 'p:dad:k1', 's': 'k1', 'k': 'text', 'text': 'تمام 👍 أنتظرك نلعب', 'dt': 124, 're': {'dad': '❤️'}},
    {'chat': 'p:dad:k1', 's': 'dad', 'k': 'text', 'text': 'أكيد يا بطلة 💪', 'dt': 125},
    {'chat': 'p:dad:k1', 's': 'dad', 'k': 'text', 'text': 'ومبروك الامتياز! 🎉', 'dt': 126, 'ef': 'confetti'},
    {'chat': 'g', 's': 'k1', 'k': 'draw', 'img': 'draw2', 'w': 900, 'h': 900, 'dt': 60, 're': {'mom': '⭐', 'dad': '⭐'}},
    {'chat': 'g', 's': 'k1', 'k': 'draw', 'img': 'draw1', 'w': 900, 'h': 1100, 'dt': 70, 're': {'dad': '⭐'}},
    {'chat': 'p:dad:k2', 's': 'k2', 'k': 'draw', 'img': 'draw2', 'w': 900, 'h': 900, 'dt': 150, 're': {'dad': '⭐'}},
    {'chat': 'p:dad:k2', 's': 'dad', 'k': 'text', 'text': 'سيارة سريعة 🏎️ شاطر', 'dt': 151},
    {'chat': 'p:dad:k2', 's': 'k2', 'k': 'text', 'text': 'شكراً بابا 😍', 'dt': 170},
    {'chat': 'p:dad:mom', 's': 'mom', 'k': 'text', 'text': 'لا تنسى الحليب والخبز 🥛🍞', 'dt': 175},
    {'chat': 'p:dad:k3', 's': 'k3', 'k': 'text', 'text': '❤️❤️❤️', 'dt': 178},
  ];
  final wf = [.3, .5, .8, .6, .9, .7, .4, .6, 1.0, .8, .5, .7, .9, .6, .4, .7, .8, .5, .3, .6, .8, .7, .5, .4, .6, .3, .5, .4];
  for (var i = 0; i < list.length; i++) {
    final x = list[i];
    final mine = x['s'] == 'dad', last = i >= list.length - 3;
    final m = <String, dynamic>{
      'id': 'm$i', 'chat': x['chat'], 's': x['s'], 'k': x['k'], 't': m0 + (x['dt'] as int) * 60000,
      'st': mine ? {for (final o in ['mom', 'k1', 'k2', 'k3']) o: 2} : {}, 'r': mine || !last ? ['dad'] : [],
      if (x['text'] != null) 'text': x['text'],
      if (x['re'] != null) 're': x['re'],
      if (x['ef'] != null) 'ef': x['ef'],
      if (x['ef'] != null) 'efp': 1,
    };
    if (x['k'] == 'voice') {
      m['dur'] = x['dur'];
      m['wf'] = wf;
      m['mime'] = 'audio/mp4';
    }
    if (x['img'] != null) {
      final b = await rootBundle.load('assets/demo/${x['img']}.png');
      await Store.saveMedia('m$i', b.buffer.asUint8List());
      m['f'] = 1;
      m['mime'] = 'image/png';
      m['w'] = x['w'];
      m['h'] = x['h'];
    }
    await Store.put(m);
  }
}

String _bdSoon() {
  final d = DateTime.now().add(const Duration(days: 6));
  return '2017-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

final navKey = GlobalKey<NavigatorState>();

class NabdApp extends StatelessWidget {
  const NabdApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'نبض',
      debugShowCheckedModeBanner: false,
      navigatorKey: navKey,
      theme: appTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        // الخطوط بنفس مقاسات الويب (px = dp)، ونتجاهل تكبير خط الجوال الزايد
        final sys = mq.textScaler.scale(1).clamp(.85, 1.0);
        final fit = mq.size.width < 360 ? .92 : 1.0;
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(sys * fit)),
          // لون الساعة والبطارية الافتراضي غامق (شاشة بلس لها لونها، ويرجع غامق بعدها)
          child: AnnotatedRegion<SystemUiOverlayStyle>(value: _bars, child: Stack(children: [Engine.host(), child!])),
        );
      },
      home: const Root(),
    );
  }
}

/// يقرر وش يطلع: الترحيب، أو «مين معنا»، أو التطبيق
class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  S get s => S.I;
  @override
  void initState() {
    super.initState();
    s.addListener(_r);
    s.addListener(IosBridge.sync);
    IosBridge.sync();
    s.onLost = () {
      s.leave();
      final c = navKey.currentContext;
      if (c != null) toast(c, 'هذا الجهاز انفصل عن العائلة. ادخل بالكود من جديد', ms: 4000);
    };
  }

  @override
  void dispose() {
    s.removeListener(_r);
    s.removeListener(IosBridge.sync);
    super.dispose();
  }

  void _r() => mounted ? setState(() {}) : null;

  @override
  Widget build(BuildContext context) {
    if (!s.joined) return const Welcome();
    if (s.me == null || !s.live().contains(s.me) || !s.devMembers.contains(s.me)) return const Picker();
    return const Shell();
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  S get s => S.I;

  @override
  void initState() {
    super.initState();
    s.onFresh = _fresh;
    s.onEv = _evAlert;
    s.addListener(_r);
    s.onNudge = (d) {
      final c = navKey.currentContext;
      if (c != null) NudgeIn.show(c, d);
    };
    Push.onOpen = _openPush;
    if (Backup.pending != null) WidgetsBinding.instance.addPostFrameCallback((_) => _restorePending());
    Plus.I.start();
    if (!Config.demo) Push.init().then((_) => Push.register()).then((_) => Push.ready());
    if (Config.demo) {
      _demoTour().catchError((Object e, StackTrace t) => _log('ERR $e $t'));
    } else {
      IosBridge.badge(0);
      _life = AppLifecycleListener(onResume: () {
        hideNavBar();
        IosBridge.badge(0);
        Remote.check(context);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => Remote.check(context));
    }
  }

  AppLifecycleListener? _life;

  /// نسخة اختارها من شاشة الترحيب (ملف أو Drive): نرجّع محادثات أصحاب هذا الجهاز بعد ما يختار نفسه
  Future<void> _restorePending() async {
    final f = Backup.pending;
    Backup.pending = null;
    if (f == null) return;
    try {
      final n = await Backup.import(f, onlyChats: Backup.deviceChats());
      s.refresh();
      final c = navKey.currentContext;
      if (c != null && c.mounted) toast(c, n > 0 ? 'رجعت ${arNum(n)} رسالة من النسخة ✓' : 'كل رسائل النسخة موجودة', ms: 3500);
    } catch (e) {
      final c = navKey.currentContext;
      if (c != null && c.mounted) toast(c, e is BkErr ? e.msg : 'ما قدرنا نرجّع النسخة');
    }
  }

  /// نسخة العرض فقط: يتنقّل بين الصفحات لحاله، ويكتب في السجل متى يصوّر الجهاز (لقطات المتجر)
  Future<void> _demoTour() async {
    await Future.delayed(const Duration(seconds: 14));
    Future<void> step(String n) async {
      await Future.delayed(const Duration(seconds: 4));
      _mark(n);
      await _shotDone(n);
    }

    void push(Widget w) => navKey.currentState?.push(MaterialPageRoute(builder: (_) => w));
    void pop() => navKey.currentState?.pop();
    Future<void> shot(String n, Widget w) async {
      push(w);
      await step(n);
      pop();
      await Future.delayed(const Duration(seconds: 1));
    }

    final sm = const bool.fromEnvironment('PLUS_ONLY');
    Plus.free = 5;
    // قبل الشراء: شاشة بلس بالسعر العادي، وبعرض العيد
    Plus.demoOn = false;
    s.refresh();
    await step('home');
    await shot('plus-buy', const PlusScreen());
    Plus.demoOffer = PlusOffer('عرض العيد', 'عيدكم مبارك', '🌙', DateTime.now().millisecondsSinceEpoch + 5 * 86400000, 19.99);
    Plus.demoPrice = 9.99;
    await shot('plus-offer', const PlusScreen());
    await shot('plus-size', const PlusScreen(focus: 'size'));
    if (mounted) setState(() => tab = 4);
    await step('settings');
    Plus.demoOffer = null;
    Plus.demoPrice = 19.99;
    // الطفل: بدون سعر ولا شراء
    s.me = 'k1';
    s.devMembers = ['k1'];
    s.devTrusted = ['k1'];
    s.refresh();
    await Future.delayed(const Duration(seconds: 1));
    if (navKey.currentContext case final c?) plusGate(c);
    await step('plus-kid');
    _log('1');
    pop();
    _log('2');
    s.me = 'dad';
    s.devMembers = ['dad'];
    s.devTrusted = ['dad'];
    // بعد ما يفتح
    Plus.demoOn = true;
    await Store.set('wp:dad:g', 'sahra');
    await Store.set('wp:dad:p:dad:k1', 'rawda');
    await Store.set('wp:dad:p:dad:k2', 'ramadan');
    _log('3');
    await Store.set('lk:dad:p:dad:mom', true);
    _log('4');
    s.refresh();
    _log('5');
    if (mounted) setState(() => tab = 0);
    _log('6');
    await step('home-plus');
    await shot('plus-on', const PlusScreen());
    boughtSheet(navKey.currentContext!);
    await step('plus-bought');
    pop();
    await shot('code', const CodeScreen());
    push(const ChatScreen(chat: 'g'));
    await step('chat-sahra');
    if (navKey.currentContext case final c?) {
      wallSheet(c, 'g');
      await step('walls');
      pop();
      playEffect(c, 'eid');
      await Future.delayed(const Duration(milliseconds: 700));
      _mark('fx-eid');
      await _shotDone('fx-eid');
      await Future.delayed(const Duration(seconds: 4));
    }
    pop();
    await Store.set('bubC:dad', 'olive');
    await Store.set('chF:dad', 'baloo');
    s.refresh();
    push(const ChatScreen(chat: 'p:dad:k1'));
    await step('chat-rawda');
    if (navKey.currentContext case final c?) playEffect(c, 'confetti');
    await Future.delayed(const Duration(milliseconds: 600));
    _mark('fx-confetti');
    await _shotDone('fx-confetti');
    await Future.delayed(const Duration(seconds: 4));
    pop();
    await shot('chat-ramadan', const ChatScreen(chat: 'p:dad:k2'));
    if (navKey.currentContext case final c?) {
      styleSheet(c);
      await step('style');
      pop();
      frameSheet(c);
      await step('frames');
      pop();
      lockSheet(c);
      await step('lock');
      pop();
    }
    await shot('book', BookScreen(unlock: () async => true));
    await shot('week', const WeekScreen());
    await shot('draw-page', const DrawScreen(chat: 'g', demo: 'page'));
    if (!sm) {
      for (final d in ['trace', 'lesson']) {
        await shot('draw-$d', DrawScreen(chat: 'g', demo: d));
      }
    }
    for (var i = 1; i < 5; i++) {
      if (mounted) setState(() => tab = i);
      await step('tab$i');
    }
    await shot('backup', const BackupScreen());
    if (!sm) {
      if (mounted) setState(() => tab = 4);
      await Future.delayed(const Duration(seconds: 1));
      if (navKey.currentContext case final pc?) {
        portraitSheet(pc);
        await step('portrait');
        pop();
        groupSheet(pc);
        await step('group');
        pop();
      }
      if (mounted) setState(() => tab = 0);
      for (final x in [('buy', const BuyScreen()), ('tasks', const TasksScreen()), ('rewards', const RewardsScreen())]) {
        await shot(x.$1, x.$2);
      }
    }
    if (mounted) setState(() => tab = 0);
    _mark('done');
  }

  @override
  void dispose() {
    s.removeListener(_r);
    _life?.dispose();
    super.dispose();
  }

  void _r() => mounted ? setState(() {}) : null;

  /// فتح من إشعار
  Future<void> _openPush(String p) async {
    if (p.isEmpty) return;
    if (p.startsWith('ev:')) {
      navKey.currentState?.popUntil((r) => r.isFirst);
      _openEv(p.substring(3));
      return;
    }
    if (p.startsWith('chat:')) {
      final chat = p.substring(5);
      if (!s.chatsFor(s.me).contains(chat)) {
        // المحادثة لشخص ثاني على نفس الجهاز
        final who = s.devMembers.where((x) => s.chatsFor(x).contains(chat)).toList();
        if (who.isEmpty) return;
        await s.setMe(who.first);
      }
      navKey.currentState?.popUntil((r) => r.isFirst);
      _go(chat);
    } else if (p.startsWith('nudge:')) {
      try {
        final d = Map<String, dynamic>.from(jsonDecode(p.substring(6)) as Map);
        if (s.nudgeShown.contains('${d['id']}')) return;
        final c = navKey.currentContext;
        if (c != null) NudgeIn.show(c, d);
      } catch (_) {}
    }
  }

  /// فتح محادثة (المقفولة تطلب البصمة أول)
  void _go(String chat) {
    final c = navKey.currentContext;
    if (c != null) openLocked(c, chat, () => navKey.currentState?.push(MaterialPageRoute(builder: (_) => ChatScreen(chat: chat))));
  }

  void _switch() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Picker(all: false)));

  void _openEv(String kind) => navKey.currentState?.push(MaterialPageRoute(builder: (_) => kind == 'task' ? const TasksScreen() : kind == 'rw' ? const RewardsScreen() : const BuyScreen()));

  /// تحديث مهام/بقالة/مكافآت وصل والتطبيق مفتوح (evAlert): شريط يفتح الصفحة
  void _evAlert(List<Map<String, dynamic>> list) {
    (String, String)? hit;
    for (final m in list) {
      try {
        final e = jsonDecode(m['text'] as String) as Map;
        final n = evNote(e, m['s']);
        if (n != null && n.$2.any(s.devMembers.contains)) hit = (n.$1, '${e['t']}');
      } catch (_) {}
    }
    if (hit == null || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    final h = hit;
    HapticFeedback.mediumImpact();
    SystemSound.play(SystemSoundType.alert);
    final c = navKey.currentContext;
    if (c == null) return;
    final ov = Overlay.of(c);
    late OverlayEntry e;
    e = OverlayEntry(
      builder: (_) => Positioned(
        top: MediaQuery.of(c).padding.top + 8,
        left: 12,
        right: 12,
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: () {
              e.remove();
              _openEv(h.$2);
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: C.line), boxShadow: const [BoxShadow(color: Color(0x335A3CB4), blurRadius: 24, offset: Offset(0, 8))]),
              child: Row(children: [
                Text(h.$2 == 'task' ? '✅' : h.$2 == 'rw' ? '🎁' : '🛒', style: const TextStyle(fontSize: 30)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(h.$2 == 'task' ? 'مهامي' : h.$2 == 'rw' ? 'المكافآت' : 'نبي من البقالة', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(h.$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: C.muted)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
    ov.insert(e);
    Future.delayed(const Duration(seconds: 6), () {
      if (e.mounted) e.remove();
    });
  }

  /// رسالة جديدة والتطبيق مفتوح: صوت واهتزاز وشريط واضح (inAppAlert)
  void _fresh(List<Map<String, dynamic>> list) {
    final mine = list.where((m) => m['s'] != s.me && s.devMembers.any((x) => x != m['s'] && s.chatMembers(m['chat']).contains(x))).toList();
    if (mine.isEmpty) return;
    final m = mine.last, here = s.openChatId == m['chat'];
    HapticFeedback.mediumImpact();
    SystemSound.play(SystemSoundType.alert);
    if (here) return;
    final c = navKey.currentContext;
    if (c == null) return;
    final ov = Overlay.of(c);
    late OverlayEntry e;
    e = OverlayEntry(
      builder: (_) => Positioned(
        top: MediaQuery.of(c).padding.top + 8,
        left: 12,
        right: 12,
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: () {
              e.remove();
              if (s.chatsFor(s.me).contains(m['chat'])) _go(m['chat'] as String);
            },
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: C.line), boxShadow: const [BoxShadow(color: Color(0x335A3CB4), blurRadius: 24, offset: Offset(0, 8))]),
              child: Row(children: [
                Av(m['s'], size: 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${s.nm(m['s'])}${m['chat'] == 'g' ? ' · ${s.grp['name']}' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(chatLocked(m['chat'] as String) ? 'رسالة جديدة 🔒' : m['k'] == 'text' ? ((m['text'] as String?) ?? '') : (kindLabel[m['k']] ?? ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: C.muted)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
    ov.insert(e);
    Future.delayed(const Duration(seconds: 6), () {
      if (e.mounted) e.remove();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      Home(onSwitch: _switch, onAlbum: () => setState(() => tab = 1)),
      const Gallery(),
      const Gallery(starsOnly: true),
      MeTab(onSwitch: _switch),
      SettingsTab(onSwitch: _switch),
    ];
    // زر الرجوع: من أي تبويب يرجّع للرئيسية، ومن الرئيسية يسأل قبل الخروج
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        if (tab != 0) {
          setState(() => tab = 0);
          return;
        }
        final out = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('تطلع من نبض؟', style: TextStyle(fontWeight: FontWeight.w800)),
            content: const Text('رسائل العائلة توصلك بالإشعارات حتى لو طلعت.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا، أبقى')),
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('إيه، اطلع', style: TextStyle(color: C.danger, fontWeight: FontWeight.w700))),
            ],
          ),
        );
        if (out == true) SystemNavigator.pop();
      },
      child: Scaffold(
      extendBody: true,
      backgroundColor: C.bg,
      body: IndexedStack(index: tab, children: pages),
      bottomNavigationBar: _TabBar(tab: tab, onTap: (i) => setState(() => tab = i)),
    ),
    );
  }
}

/// الشريط السفلي (.tabs2): أبيض عائم، والمختار بنفسجي
class _TabBar extends StatelessWidget {
  final int tab;
  final ValueChanged<int> onTap;
  const _TabBar({required this.tab, required this.onTap});
  static const t = [('home', 'الرئيسية'), ('album', 'الألبوم'), ('stars', 'النجوم'), ('me', 'شخصيتي'), ('gear', 'الإعدادات')];

  @override
  Widget build(BuildContext context) {
    final b = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, b - 14 > 14 ? b - 14 : 14),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 452),
        child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: 68,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: const Color(0xD1FFFFFF), borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0x14141E32))),
            child: Row(children: [
              for (var i = 0; i < t.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onTap(i);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 54,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        gradient: tab == i ? const LinearGradient(colors: [C.brand2, C.brand], begin: Alignment.topCenter, end: Alignment.bottomCenter) : null,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: tab == i ? [BoxShadow(color: C.brand.withValues(alpha: .32), blurRadius: 14, offset: const Offset(0, 6))] : null,
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        LineIcon(t[i].$1, size: 22, color: tab == i ? Colors.white : const Color(0xFF7A8291)),
                        const SizedBox(height: 3),
                        Text(t[i].$2, style: TextStyle(fontSize: 11, fontWeight: tab == i ? FontWeight.w700 : FontWeight.w500, color: tab == i ? Colors.white : const Color(0xFF7A8291), height: 1.2)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        ),
        ),
      ),
    );
  }
}

/* أزرار النظام تحت (رجوع/الرئيسية) مخفية، وشريط الساعة فوق ظاهر */
Timer? _navT;
int _navHidAt = 0;
void hideNavBar() {
  if (!Platform.isAndroid) return; // الآيفون ما فيه أزرار تنقّل
  _navHidAt = DateTime.now().millisecondsSinceEpoch;
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: [SystemUiOverlay.top]);
}
