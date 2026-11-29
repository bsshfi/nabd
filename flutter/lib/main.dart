import 'dart:ui' show ImageFilter;

import 'package:cryptography_flutter/cryptography_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/config.dart';
import 'core/crypt.dart';
import 'core/engine.dart';
import 'core/remote.dart';
import 'core/state.dart';
import 'core/store.dart';
import 'screens/chat.dart';
import 'screens/home.dart';
import 'screens/picker.dart';
import 'screens/tabs.dart';
import 'screens/welcome.dart';
import 'theme.dart';
import 'widgets/av.dart';
import 'widgets/icons.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterCryptography.enable();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark, systemNavigationBarColor: Colors.transparent));
  // نخفي أزرار التنقل تحت (ترجع بسحبة من تحت) ونخلي شريط الساعة فوق
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: [SystemUiOverlay.top]);
  await Store.init();
  if (Config.demo) await _seedDemo();
  await S.I.load();
  S.I.start();
  runApp(const NabdApp());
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
        'dad': {'name': 'بابا', 'kind': 'parent', 'g': 'm', 'av': {'ch': {'s': 2, 'h': 'short', 'hc': 0, 'hw': 'shmagh', 'o': 'thobe', 'e': 'smile', 'b': 3}, 'bg': '#E3E8EF'}, 'bd': '1988-03-10'},
        'mom': {'name': 'ماما', 'kind': 'parent', 'g': 'f', 'av': {'ch': {'s': 1, 'h': 'long', 'hc': 0, 'hw': 'hijab', 'wc': 1, 'o': 'abaya', 'e': 'smile'}, 'bg': '#E6E0FA'}},
        'k1': {'name': 'نورة', 'kind': 'child', 'g': 'f', 'av': {'ch': {'s': 1, 'h': 'long', 'hc': 1, 'hw': 'none', 'o': 'dress', 'oc': 6, 'e': 'grin'}, 'bg': '#FAD9E6'}, 'bd': _bdSoon()},
        'k2': {'name': 'خالد', 'kind': 'child', 'g': 'm', 'av': {'ch': {'s': 1, 'h': 'short', 'hc': 0, 'hw': 'shmagh', 'o': 'thobe', 'e': 'grin'}, 'bg': '#DCEBFA'}, 'bd': '2019-06-01'},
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
  const msgs = [
    ['g', 'k1', 'صباح الخير بابا ☀️', -50],
    ['g', 'dad', 'صباح النور يا نورة 💛', -48],
    ['g', 'k2', 'بابا متى ترجع؟', -30],
    ['g', 'mom', 'الغدا جاهز 🍽️', -20],
    ['p:dad:k1', 'k1', 'بابا شفت رسمتي؟', -15],
    ['p:dad:k1', 'dad', 'حلوة مرة! ⭐', -10],
    ['p:dad:k2', 'k2', '🚗🚗', -5],
  ];
  for (var i = 0; i < msgs.length; i++) {
    final m = msgs[i];
    await Store.put({'id': 'm$i', 'chat': m[0], 's': m[1], 'k': 'text', 'text': m[2], 't': now + (m[3] as int) * 60000, 'st': {}, 'r': m[1] == 'dad' ? ['dad'] : []});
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
          child: Stack(children: [Engine.host(), child!]),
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
    s.onLost = () {
      s.leave();
      final c = navKey.currentContext;
      if (c != null) toast(c, 'هذا الجهاز انفصل عن العائلة. ادخل بالكود من جديد', ms: 4000);
    };
  }

  @override
  void dispose() {
    s.removeListener(_r);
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
    s.addListener(_r);
    _life = AppLifecycleListener(onResume: () => Remote.check(context));
    WidgetsBinding.instance.addPostFrameCallback((_) => Remote.check(context));
  }

  late final AppLifecycleListener _life;

  @override
  void dispose() {
    s.removeListener(_r);
    _life.dispose();
    super.dispose();
  }

  void _r() => mounted ? setState(() {}) : null;

  void _switch() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Picker(all: false)));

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
              if (s.chatsFor(s.me).contains(m['chat'])) navKey.currentState?.push(MaterialPageRoute(builder: (_) => ChatScreen(chat: m['chat'])));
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
                    Text(m['k'] == 'text' ? ((m['text'] as String?) ?? '') : (kindLabel[m['k']] ?? ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: C.muted)),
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
    return Scaffold(
      extendBody: true,
      backgroundColor: C.bg,
      body: IndexedStack(index: tab, children: pages),
      bottomNavigationBar: _TabBar(tab: tab, onTap: (i) => setState(() => tab = i)),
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
    );
  }
}
