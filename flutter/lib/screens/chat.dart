import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/api.dart';
import '../core/share.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../plus/effects.dart';
import '../plus/plus.dart';
import '../plus/screen.dart';
import '../plus/style.dart';
import '../plus/walls.dart';
import '../theme.dart';
import '../widgets/av.dart';
import '../widgets/icons.dart';
import 'chat_extras.dart';
import 'draw.dart';
import 'forward.dart';
import 'nudge.dart';
import 'home.dart' show Tick;

const reacts = ['❤️', '😂', '👍', '😮', '😢', '⭐', '🙏'];

/// شاشة المحادثة (openChat + renderMsgs + composer في app.js)
class ChatScreen extends StatefulWidget {
  final String chat;
  final String? mode; // voice · photo · draw
  const ChatScreen({super.key, required this.chat, this.mode});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  S get s => S.I;
  String get chat => widget.chat;
  List<Map<String, dynamic>> ms = [];
  final _scroll = ScrollController();
  // 📅 التاريخ العائم فوق المحادثة وقت التمرير (مثل واتساب)
  final _itemKeys = <String, GlobalKey>{};
  final _listKey = GlobalKey();
  String? _floatDay;
  bool _floatOn = false;
  Timer? _floatT;
  final _txt = TextEditingController();
  final _focus = FocusNode();
  bool typing = false;
  int _tick = -1;

  // التسجيل
  final _rec = AudioRecorder();
  bool recording = false;
  int recStart = 0;
  final List<double> _amps = [];
  Timer? _ampT;
  String? _recPath;
  String fx = 'none'; // 🎭 مؤثر الصوت
  bool _wav = false; // التسجيل بصيغة WAV (عشان المؤثر)
  int? _bed; // 🌙 رسالة النوم: وقت وصولها
  (RegExp, String)? _spellHit;

  // التشغيل
  static final AudioPlayer player = AudioPlayer();
  String? playing;
  Duration pos = Duration.zero, total = Duration.zero;
  StreamSubscription? _ps, _pd, _pc;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.openChatId = chat;
    s.addListener(_load);
    _load();
    s.syncNow();
    _txt.addListener(() {
      final t = _txt.text.trim().isNotEmpty;
      if (t != typing) setState(() => typing = t);
      if (!s.isParent(s.me)) {
        final h = spellHit(_txt.text);
        if (h?.$2 != _spellHit?.$2) setState(() => _spellHit = h);
      }
    });
    _ps = player.onPositionChanged.listen((p) => mounted ? setState(() => pos = p) : null);
    _pd = player.onDurationChanged.listen((d) => mounted ? setState(() => total = d) : null);
    _pc = player.onPlayerComplete.listen((_) => mounted ? setState(() => playing = null) : null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.mode == 'voice') _startRec();
      if (widget.mode == 'photo') _photo();
      if (widget.mode == 'draw') _draw();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st != AppLifecycleState.resumed) {
      player.stop();
      if (mounted) setState(() => playing = null);
    } else {
      _runFx();
      _markRead();
    }
  }

  @override
  void dispose() {
    _floatT?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(_load);
    if (s.openChatId == chat) s.openChatId = null;
    player.stop();
    _ps?.cancel();
    _pd?.cancel();
    _pc?.cancel();
    _ampT?.cancel();
    _rec.dispose();
    _scroll.dispose();
    _txt.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_tick == s.tick) {
      if (mounted) setState(() {});
      return;
    }
    _tick = s.tick;
    final l = await Store.chat(chat);
    if (!mounted) return;
    final grew = l.length != ms.length;
    setState(() => ms = l);
    if (s.lastError != null) {
      toast(context, s.lastError!);
      s.lastError = null;
    }
    if (grew) _toBottom();
    _runFx();
    _markRead();
  }

  /// ✚ آخر رسالة وصلت بمؤثر وما انشافت: نشغّله مرة وحدة
  void _runFx() {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    String? k;
    for (final m in ms) {
      if (m['ef'] == null || m['s'] == s.me || m['efp'] != null) continue;
      m['efp'] = 1;
      Store.put(m);
      if (DateTime.now().millisecondsSinceEpoch - ((m['t'] as num?) ?? 0) < 7 * 86400000) k = '${m['ef']}';
    }
    if (k == null) return;
    final e = k;
    Future.delayed(const Duration(milliseconds: 450), () => mounted ? playEffect(context, e) : null);
  }

  void _markRead() {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    s.markRead(ms);
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  /* ---------------- الإرسال ---------------- */
  void _sendText([String? q, String? ef]) {
    final v = (q ?? _txt.text).trim();
    if (v.isEmpty) return;
    if (q == null) _txt.clear();
    HapticFeedback.selectionClick();
    s.send(chat, 'text', text: v, extra: {if (ef != null) 'ef': ef});
    if (ef != null) playEffect(context, ef);
  }

  /// ✚ نختار المؤثر ونشوفه، وبعدين نرسل
  Future<void> _sendFx() async {
    final v = _txt.text.trim();
    if (v.isEmpty) return;
    _focus.unfocus();
    final k = await effectSheet(context, v);
    if (k == null || !mounted || !await plusGate(context, focus: 'fx') || !mounted) return;
    _sendText(null, k);
  }

  Future<void> _photo() async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: C.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(child: Btn('📷 الكاميرا', onTap: () => Navigator.pop(c, ImageSource.camera))),
            const SizedBox(width: 10),
            Expanded(child: Btn('🖼️ الصور', line: true, onTap: () => Navigator.pop(c, ImageSource.gallery))),
          ]),
        ),
      ),
    );
    if (src == null) return;
    // الآيفون يعطي HEIC، فنطلبها مصغّرة عشان تجينا JPEG
    final x = await ImagePicker().pickImage(source: src, maxWidth: 2400, maxHeight: 2400, imageQuality: 92);
    if (x == null || !mounted) return;
    final r = await compute(_compress, await x.readAsBytes());
    if (r == null) {
      if (mounted) toast(context, 'ما قدرنا نفتح الصورة');
      return;
    }
    if (!mounted) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('إرسال صورة لـ${s.chatTitle(chat)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .55),
              child: ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.memory(r.$1, fit: BoxFit.contain)),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Btn('إلغاء', line: true, onTap: () => Navigator.pop(c, false))),
              const SizedBox(width: 10),
              Expanded(child: Btn('إرسال', onTap: () => Navigator.pop(c, true))),
            ]),
          ]),
        ),
      ),
    );
    if (ok == true) s.send(chat, 'photo', bytes: r.$1, mime: 'image/jpeg', extra: {'w': r.$2, 'h': r.$3});
  }

  /* ---------------- التسجيل ---------------- */
  Future<void> _startRec({int? bed, bool wav = false}) async {
    if (recording) return;
    _bed = bed;
    _wav = wav;
    if (!wav) fx = 'none';
    if (!await _rec.hasPermission()) {
      if (mounted) toast(context, 'اسمح لنبض يستخدم الميكروفون من إعدادات الجهاز');
      return;
    }
    await player.stop();
    final dir = await getTemporaryDirectory();
    _recPath = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.${wav ? 'wav' : 'm4a'}';
    await _rec.start(
        wav ? const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1) : const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 48000, sampleRate: 22050, numChannels: 1),
        path: _recPath!);
    HapticFeedback.mediumImpact();
    _amps.clear();
    _ampT = Timer.periodic(const Duration(milliseconds: 100), (_) async {
      final a = await _rec.getAmplitude();
      _amps.add(pow(10, (a.current.clamp(-60.0, 0.0)) / 20).toDouble());
      if (mounted) setState(() {});
      if (DateTime.now().millisecondsSinceEpoch - recStart > (_wav ? 45000 : 5 * 60000)) _stopRec(true);
    });
    setState(() {
      recording = true;
      recStart = DateTime.now().millisecondsSinceEpoch;
    });
  }

  /// 🎭 اختيار مؤثر وقت التسجيل: نبدأ التسجيل من جديد بصيغة تقدر تتعدّل
  Future<void> _pickFx(String f) async {
    HapticFeedback.selectionClick();
    setState(() => fx = f);
    if (f == 'none' || _wav) return;
    final bed = _bed;
    _ampT?.cancel();
    final p = await _rec.stop();
    if (p != null) File(p).delete().ignore();
    setState(() => recording = false);
    await _startRec(bed: bed, wav: true);
    fx = f;
    if (mounted) toast(context, '🎭 تكلّم الحين ${fxList.firstWhere((x) => x.$1 == f).$2.split(' ').last}!');
  }

  Future<void> _stopRec(bool send) async {
    _ampT?.cancel();
    final path = await _rec.stop();
    var dur = (DateTime.now().millisecondsSinceEpoch - recStart) / 1000;
    final bed = _bed, wav = _wav, f0 = fx;
    _bed = null;
    _wav = false;
    fx = 'none';
    setState(() => recording = false);
    if (!send || path == null) return;
    if (dur < .8) {
      if (mounted) toast(context, 'اضغط وسجّل أطول شوي 🎤');
      return;
    }
    final f = File(path);
    var bytes = await f.readAsBytes();
    f.delete().ignore();
    var mime = 'audio/mp4';
    var wf = _shrink(_amps, 32);
    if (wav) {
      mime = 'audio/wav';
      final r = f0 != 'none' ? applyFx(bytes, f0) : null;
      if (r != null) {
        bytes = r.$1;
        wf = r.$2;
        dur = r.$3;
      } else if (f0 != 'none' && mounted) {
        toast(context, 'ما قدرنا نطبّق المؤثر، انرسل بصوتك العادي');
      }
    }
    final silent = _amps.isEmpty || _amps.reduce(max) < 0.012;
    if (silent && mounted) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('التسجيل طلع بدون صوت', textAlign: TextAlign.center),
          content: const Text('يمكن الميكروفون مقفل أو مستخدَم في تطبيق ثاني. جرّب مرة ثانية.', textAlign: TextAlign.center),
          actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('سجّل من جديد')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('أرسله كذا'))],
        ),
      );
      if (go != true) return;
    }
    s.send(chat, 'voice', bytes: bytes, mime: mime, at: bed, extra: {'dur': (dur * 10).round() / 10, 'wf': wf, if (bed != null) 'bed': 1});
    if (bed != null && mounted) toast(context, '🌙 توصل ${fmtDay(bed)} الساعة ${fmtTime(bed)}', ms: 3500);
  }

  static List<double> _shrink(List<double> a, int n) {
    if (a.isEmpty) return [];
    final out = <double>[];
    for (var i = 0; i < n; i++) {
      final st = i * a.length ~/ n, e = max(st + 1, (i + 1) * a.length ~/ n);
      var mx = 0.0;
      for (var j = st; j < e && j < a.length; j++) {
        mx = max(mx, a[j]);
      }
      out.add(mx);
    }
    final top = out.reduce(max);
    return out.map((v) => (max(.15, v / (top == 0 ? 1 : top)) * 100).round() / 100).toList();
  }

  /* ---------------- التشغيل ---------------- */
  Future<void> _play(Map<String, dynamic> m) async {
    if (playing == m['id']) {
      await player.stop();
      setState(() => playing = null);
      return;
    }
    final f = Store.mediaFile(m['id']);
    if (!f.existsSync()) return;
    await player.stop();
    setState(() {
      playing = m['id'];
      pos = Duration.zero;
      total = Duration(milliseconds: (((m['dur'] as num?) ?? 0) * 1000).round());
    });
    try {
      await player.play(DeviceFileSource(await _audioPath(f, '${m['mime'] ?? ''}'), mimeType: (m['mime'] as String?)?.split(';').first));
    } catch (_) {
      if (mounted) {
        setState(() => playing = null);
        toast(context, 'ما قدرنا نشغّل هذا الصوت على جهازك');
      }
      return;
    }
    s.listened(m);
  }

  /// الآيفون ما يشغّل ملف صوت بدون امتداد، فنجهّز له نسخة بامتدادها الصحيح
  static Future<String> _audioPath(File f, String mime) async {
    if (!Platform.isIOS) return f.path;
    final ext = mime.contains('wav') ? 'wav' : mime.contains('mpeg') ? 'mp3' : mime.contains('webm') || mime.contains('ogg') ? 'webm' : 'm4a';
    final o = File('${(await getTemporaryDirectory()).path}/v_${f.uri.pathSegments.last}.$ext');
    if (!o.existsSync() || o.lengthSync() != f.lengthSync()) await f.copy(o.path);
    return o.path;
  }

  /* ---------------- الواجهة ---------------- */
  @override
  Widget build(BuildContext context) {
    final grp = chat == 'g';
    final other = s.otherOf(chat);
    final sub = grp ? s.live().map(s.nm).join('، ') : (s.isParent(other) ? (s.fem(other) ? 'ماما' : 'بابا') : '');
    return Scaffold(
      backgroundColor: C.bg,
      body: Column(children: [
        // الرأس
        Container(
          padding: EdgeInsets.fromLTRB(10, MediaQuery.of(context).padding.top + 8, 10, 8),
          decoration: const BoxDecoration(color: C.bg, border: Border(bottom: BorderSide(color: C.line))),
          child: Row(children: [
            _circleBtn(const LineIcon('back', color: C.ink, size: 22, stroke: 2.2), () => Navigator.pop(context)),
            const SizedBox(width: 10),
            grp
                ? Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: hex(s.grp['c']), borderRadius: BorderRadius.circular(14)),
                    child: Center(child: s.grp['e']!.isNotEmpty ? Text(s.grp['e']!, style: const TextStyle(fontSize: 24)) : const LineIcon('home2', color: Colors.white, size: 24, stroke: 2)),
                  )
                : Av(other, size: 44),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(s.chatTitle(chat), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Baloo', fontSize: 20, fontWeight: FontWeight.w800, height: 1.2))),
                  if (grp && s.fam['created'] != null) Text('  منذ ${fmtDate((s.fam['created'] as num).toInt())}', style: const TextStyle(fontSize: 12, color: C.muted)),
                ]),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: C.muted)),
              ]),
            ),
            IconButton(onPressed: () async {
              await wallSheet(context, chat);
              if (mounted) setState(() {});
            }, icon: const Text('🎨', style: TextStyle(fontSize: 20))),
            if (!grp && s.canNudge(other))
              Material(
                color: C.orange,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => _nudge(other!),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      LineIcon('pulse', color: Colors.white, size: 18, stroke: 2.4),
                      SizedBox(width: 4),
                      Text('نبضة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        if (!grp && other != null) NudgeCard(other),
        // الرسائل
        Expanded(
          child: ChatWall(
            chat: chat,
            child: ms.isEmpty
                ? Center(child: Text('ابدأوا السوالف 👋', style: TextStyle(color: _dark ? Colors.white : C.muted, fontSize: 16)))
                : NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n is ScrollUpdateNotification) _onScrollDay();
                    return false;
                  },
                  child: Stack(key: _listKey, children: [
                  ListView.builder(
                    controller: _scroll,
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                    itemCount: ms.length,
                    itemBuilder: (_, i) {
                      final m = ms[i];
                      final day = fmtDay((m['t'] as num).toInt());
                      final showDay = i == 0 || fmtDay((ms[i - 1]['t'] as num).toInt()) != day;
                      return Column(key: _itemKeys.putIfAbsent('${m['id'] ?? i}', () => GlobalKey()), children: [
                        if (showDay)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: C.line)),
                              child: Text(day, style: const TextStyle(fontSize: 12.5, color: C.muted)),
                            ),
                          ),
                        _msg(m, i),
                      ]);
                    },
                  ),
                  // التاريخ العائم
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: AnimatedOpacity(
                          opacity: _floatOn && _floatDay != null ? 1 : 0,
                          duration: const Duration(milliseconds: 220),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: C.line),
                              boxShadow: const [BoxShadow(color: Color(0x1A3C2A78), blurRadius: 10, offset: Offset(0, 3))],
                            ),
                            child: Text(_floatDay ?? '', style: const TextStyle(fontSize: 12.5, color: C.muted, fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
                ),
          ),
        ),
        _composer(),
      ]),
    );
  }

  /// يحدد تاريخ أعلى رسالة ظاهرة، ويظهره فوق المحادثة، ويختفي بعد ثانية ونص من وقف التمرير
  void _onScrollDay() {
    final lb = _listKey.currentContext?.findRenderObject() as RenderBox?;
    if (lb == null || !lb.attached) return;
    final top = lb.localToGlobal(Offset.zero).dy + 6;
    String? day;
    double best = -1e9;
    for (var i = 0; i < ms.length; i++) {
      final k = _itemKeys['${ms[i]['id'] ?? i}'];
      final ro = k?.currentContext?.findRenderObject() as RenderBox?;
      if (ro == null || !ro.attached) continue;
      final y = ro.localToGlobal(Offset.zero).dy;
      if (y <= top && y > best) {
        best = y;
        day = fmtDay((ms[i]['t'] as num).toInt());
      }
    }
    if (day == null) return;
    if (day != _floatDay || !_floatOn) setState(() {
      _floatDay = day;
      _floatOn = true;
    });
    _floatT?.cancel();
    _floatT = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _floatOn = false);
    });
  }

  Widget _circleBtn(Widget child, VoidCallback onTap) => Material(
        color: Colors.white,
        shape: const CircleBorder(side: BorderSide(color: C.line)),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: 44, height: 44, child: Center(child: child))),
      );

  /// خلفية غامقة (بلس)؟ نخلي الأسماء والأوقات فاتحة
  bool get _dark => wallDark(chat);
  Color get _metaC => _dark ? const Color(0xE6FFFFFF) : wallBusy(chat) ? const Color(0xFF5C5574) : C.soft;

  Widget _msg(Map<String, dynamic> m, int i) {
    final mine = m['s'] == s.me, group = chat == 'g';
    final sc = hex(s.colorOf(m['s']));
    final prevSame = i > 0 && ms[i - 1]['s'] == m['s'] && (m['t'] as num) - (ms[i - 1]['t'] as num) < 5 * 60000;
    Widget body = _body(m, mine, sc);
    final re = Map<String, dynamic>.from((m['re'] as Map?) ?? {});
    if (re.isNotEmpty) {
      final cnt = <String, int>{};
      for (final e in re.values) {
        cnt['$e'] = (cnt['$e'] ?? 0) + 1;
      }
      body = Stack(clipBehavior: Clip.none, children: [
        Padding(padding: const EdgeInsets.only(bottom: 12), child: body),
        Positioned(
          bottom: 0,
          left: mine ? null : 8,
          right: mine ? 8 : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: C.line), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 6, offset: Offset(0, 2))]),
            child: Text(cnt.entries.map((e) => e.value > 1 ? '${e.key}${arNum(e.value)}' : e.key).join(' '), style: const TextStyle(fontSize: 13)),
          ),
        ),
      ]);
    }
    final sched = m['sched'] != null && m['out'] != null;
    final meta = Row(mainAxisSize: MainAxisSize.min, children: [
      Text(sched ? '⏰ تنرسل ${fmtDay((m['sched'] as num).toInt())} ${fmtTime((m['sched'] as num).toInt())}' : fmtTime((m['t'] as num).toInt()), style: TextStyle(fontSize: 11, color: _metaC)),
      if (mine && !sched) ...[const SizedBox(width: 4), Tick(m: m, light: _dark), Text(_voiceNote(m), style: TextStyle(fontSize: 11, color: _metaC))],
      if (m['ef'] != null)
        GestureDetector(
          onTap: () => playEffect(context, '${m['ef']}'),
          child: Padding(padding: const EdgeInsetsDirectional.only(start: 8), child: Text('${effectE('${m['ef']}')} إعادة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _dark ? Colors.white : C.brand))),
        ),
    ]);
    final col = Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
      if (!mine && group && !prevSame) Padding(padding: const EdgeInsets.only(bottom: 2, right: 4), child: Text(s.nm(m['s']), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _dark ? Color.lerp(sc, Colors.white, .72) : sc))),
      // ↪️ رسالة محوّلة
      if (m['fw'] != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 2),
          child: Text('↪️ ${m['fw'] == s.me ? 'محوّلة' : 'من ${s.nm(m['fw'])}'}', style: TextStyle(fontSize: 12, color: _dark ? Colors.white70 : C.muted, fontStyle: FontStyle.italic)),
        ),
      GestureDetector(onLongPress: () => _menu(m), child: body),
      Padding(padding: const EdgeInsets.only(top: 2, left: 4, right: 4), child: meta),
    ]);
    return Padding(
      padding: EdgeInsets.only(top: prevSame ? 2 : 8),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        textDirection: mine ? TextDirection.ltr : TextDirection.rtl,
        children: [
          if (!mine && group) ...[Padding(padding: const EdgeInsets.only(bottom: 18), child: prevSame ? const SizedBox(width: 32) : Av(m['s'], size: 32)), const SizedBox(width: 6)],
          Flexible(child: Directionality(textDirection: TextDirection.rtl, child: col)),
          const SizedBox(width: 40),
        ],
      ),
    );
  }

  String _voiceNote(Map m) {
    if (m['k'] != 'voice' || m['out'] != null) return '';
    final rec = s.chatMembers(m['chat']).where((x) => x != m['s']).toList();
    final st = Map<String, dynamic>.from((m['st'] as Map?) ?? {});
    if (rec.isNotEmpty && rec.every((x) => ((st[x] as num?) ?? 0) >= 3)) return ' · انسمعت';
    if (rec.any((x) => ((st[x] as num?) ?? 0) >= 1)) return ' · وصلت${rec.any((x) => ((st[x] as num?) ?? 0) >= 3) ? '' : '، ما انسمعت'}';
    return '';
  }

  BoxDecoration _bub(bool mine, Color sc) => mine
      ? myBub()
      : BoxDecoration(
          color: Color.lerp(Colors.white, sc, .13),
          borderRadius: bubRadius(false),
          boxShadow: [BoxShadow(color: Color.lerp(sc, Colors.black, .2)!.withValues(alpha: .37), offset: const Offset(0, 1))],
        );

  Widget _body(Map<String, dynamic> m, bool mine, Color sc) {
    final k = m['k'];
    if (k == 'text' && m['lv'] != null) {
      // 👥 دعوة رسم مشترك
      final fresh = DateTime.now().millisecondsSinceEpoch - ((m['t'] as num?) ?? 0) < 3 * 3600000;
      return Container(
        width: 230,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.brand.withValues(alpha: .35), width: 1.5)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('👥🎨', style: TextStyle(fontSize: 30)),
          Text('${m['text'] ?? ''}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: C.ink)),
          const SizedBox(height: 8),
          fresh
              ? FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: C.brand),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DrawScreen(chat: chat, live: '${m['lv']}'))),
                  child: Text(mine ? 'ارجع للرسم' : 'انضم للرسم', style: const TextStyle(fontWeight: FontWeight.w800)),
                )
              : const Text('انتهت الجلسة', style: TextStyle(fontSize: 12.5, color: C.muted)),
        ]),
      );
    }
    if (k == 'text') {
      final t = (m['text'] as String?) ?? '';
      final en = _emojiOnly(t);
      if (en > 0) return Text(t.trim(), style: TextStyle(fontSize: en <= 3 ? 52 : en <= 6 ? 40 : 32, height: 1.25));
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: _bub(mine, sc),
        child: Text(t, style: msgStyle(mine ? Colors.white : C.ink)),
      );
    }
    if (k == 'photo' || k == 'draw' || k == 'sticker') {
      final f = Store.mediaFile(m['id']);
      final w = (m['w'] as num?)?.toDouble(), h = (m['h'] as num?)?.toDouble();
      final bw = w != null && h != null && h > 0 ? min(240.0, 240 * min(1.0, (w / h) / .75)) : 240.0;
      final maxW = MediaQuery.of(context).size.width * .62;
      final double width = min(bw, maxW).toDouble();
      final fr = ((m['fr'] as num?) ?? 0).toInt();
      final child = !f.existsSync()
          ? const Padding(padding: EdgeInsets.all(20), child: Text('جاري التحميل…', style: TextStyle(fontSize: 13, color: C.muted)))
          : fr > 1 && w != null && h != null
              ? FlipImg(file: f, fr: fr, width: width, aspect: w / h)
              : Image.file(f, width: width, fit: BoxFit.cover, gaplessPlayback: true);
      final cap = m['cap'] as String?;
      final cmL = k == 'draw' ? List<String>.from((m['cm'] as List?) ?? []) : <String>[];
      final fg = mine ? Colors.white : C.ink;
      return GestureDetector(
        onTap: f.existsSync() ? () => _view(f, m) : null,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: _bub(mine, sc),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (cap != null && cap.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 6), child: Text(cap, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg))),
            ClipRRect(borderRadius: BorderRadius.circular(16), child: child),
            if (cmL.isNotEmpty && f.existsSync())
              SizedBox(
                width: width,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
                  child: Row(children: [
                    for (final id in cmL.reversed.take(5).toList().reversed) Padding(padding: const EdgeInsetsDirectional.only(end: 2), child: Av(id, size: 22)),
                    const SizedBox(width: 4),
                    Expanded(child: Text(cmL.length > 1 ? '🤝 رسمة مشتركة' : '🤝 تنتظر أحد يكمّلها', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg))),
                    if (!mine)
                      GestureDetector(
                        onTap: () => _complete(m, f),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: C.brand, borderRadius: BorderRadius.circular(99)),
                          child: const Text('🖍️ كمّلها', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                  ]),
                ),
              ),
          ]),
        ),
      );
    }
    if (k == 'voice') {
      final wf = ((m['wf'] as List?) ?? List.filled(28, .4)).map((v) => (v as num).toDouble()).toList();
      final on = playing == m['id'];
      final dur = ((m['dur'] as num?) ?? 0).toDouble();
      final prog = on && total.inMilliseconds > 0 ? pos.inMilliseconds / total.inMilliseconds : 0.0;
      final fg = mine ? Colors.white : C.ink;
      return Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
        decoration: _bub(mine, sc),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (m['bed'] != null) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('🌙 رسالة النوم${mine ? '' : ' من ${s.nm(m['s'])}'}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg))),
          Row(mainAxisSize: MainAxisSize.min, children: [
            GestureDetector(
              onTap: () => _play(m),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(shape: BoxShape.circle, color: mine ? Colors.white : sc),
                child: Icon(on ? Icons.pause_rounded : Icons.play_arrow_rounded, color: mine ? bubGrad().last : Colors.white, size: 24),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 30,
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                for (var i = 0; i < wf.length; i++)
                  Container(
                    width: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    height: max(4.0, wf[i] * 28),
                    decoration: BoxDecoration(color: fg.withValues(alpha: i / wf.length <= prog ? 1 : .45), borderRadius: BorderRadius.circular(2)),
                  ),
              ]),
            ),
            const SizedBox(width: 8),
            Text(_fmtDur(on && pos.inSeconds > 0 ? pos.inMilliseconds / 1000 : dur), style: TextStyle(fontSize: 12, color: fg.withValues(alpha: .85))),
          ]),
        ]),
      );
    }
    return const SizedBox();
  }

  static String _fmtDur(double s) {
    final r = s.round();
    return '${r ~/ 60}:${(r % 60).toString().padLeft(2, '0')}';
  }

  static final _emoRe = RegExp(r'^(?:\p{Extended_Pictographic}|\p{Emoji_Component}|\p{Emoji_Modifier}|‍|️|\s)+$', unicode: true);
  static int _emojiOnly(String t) {
    t = t.trim();
    if (t.isEmpty || !_emoRe.hasMatch(t) || RegExp(r'^[\d\s#*]+$').hasMatch(t)) return 0;
    final n = t.replaceAll(RegExp(r'\s+'), '').characters.length;
    return n <= 12 ? n : 0;
  }

  void _view(File f, [Map<String, dynamic>? m]) {
    final canDraw = m != null && (m['k'] == 'draw' || m['k'] == 'photo') && ((m['fr'] as num?) ?? 0) <= 1;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (c) => Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          Positioned.fill(child: InteractiveViewer(maxScale: 5, child: Center(child: Image.file(f)))),
          Positioned(
            top: MediaQuery.of(c).padding.top + 8,
            right: 12,
            child: IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: Colors.white, size: 30)),
          ),
          Positioned(
            bottom: MediaQuery.of(c).padding.bottom + 24,
            left: 16,
            right: 16,
            child: Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
              if (canDraw)
                Btn('🖍️ كمّل الرسمة', onTap: () {
                  Navigator.pop(c);
                  _complete(m!, f);
                }),
              if (m != null && canForward(m))
                Btn('↪️ إعادة إرسال', onTap: () {
                  Navigator.pop(c);
                  forwardSheet(context, m!);
                }),
              Btn('حفظ', line: true, onTap: () => shareIt(c, ShareParams(files: [XFile(f.path, mimeType: (m?['mime'] as String?) ?? 'image/jpeg', name: 'nabd-${f.uri.pathSegments.last}.${'${m?['mime']}'.contains('png') ? 'png' : 'jpg'}')]))),
            ]),
          ),
        ]),
      ),
    ));
  }

  /* ---------------- النبضة ---------------- */
  Future<void> _nudge(String to) async {
    HapticFeedback.mediumImpact();
    try {
      final n = await s.sendNudge(to);
      if (n == 0 && mounted) toast(context, '${s.nm(to)} ما عنده جهاز مربوط بعد', ms: 3500);
    } catch (_) {
      if (mounted) toast(context, 'ما قدرنا نرسل النبضة، تأكد من النت');
    }
  }

  /* ---------------- الرسم ---------------- */
  Future<void> _draw({Uint8List? base, String? rp, String? cap, List<String>? cmw}) async {
    await player.stop();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DrawScreen(chat: chat, base: base, rp: rp, cap: cap, cmw: cmw)));
    _load();
  }

  Future<void> _complete(Map<String, dynamic> m, File f) async {
    final b = await f.readAsBytes();
    final cm = List<String>.from((m['cm'] as List?) ?? []);
    _draw(base: b, rp: m['id'], cap: '🖍️ ${s.fem(s.me) ? 'كمّلت' : 'كمّل'} رسمة ${s.nm(m['s'])}', cmw: cm.isNotEmpty ? cm : null);
  }

  void _menu(Map<String, dynamic> m) {
    HapticFeedback.mediumImpact();
    if (m['sched'] != null && m['out'] != null) {
      _schedMenu(m);
      return;
    }
    final my = ((m['re'] as Map?) ?? {})[s.me];
    showModalBottomSheet(
      context: context,
      backgroundColor: C.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final e in reacts)
                GestureDetector(
                  onTap: () {
                    Navigator.pop(c);
                    s.react(m, e);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: my == e ? C.brandSoft : Colors.transparent),
                    child: Text(e, style: const TextStyle(fontSize: 30)),
                  ),
                ),
            ]),
            if (canForward(m)) ...[
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.reply_rounded, color: C.brand, textDirection: TextDirection.ltr),
                title: const Text('↪️ إعادة إرسال'),
                onTap: () {
                  Navigator.pop(c);
                  forwardSheet(context, m);
                },
              ),
            ],
            if (m['k'] == 'text') ...[
              if (!canForward(m)) const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: C.brand),
                title: const Text('نسخ'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: (m['text'] as String?) ?? ''));
                  Navigator.pop(c);
                  toast(context, 'انتسخت ✓');
                },
              ),
            ],
          ]),
        ),
      ),
    );
  }

  /* ---------------- الكتابة والأدوات ---------------- */
  /// رسالة مجدولة: تنلغي قبل وقتها
  void _schedMenu(Map<String, dynamic> m) {
    final at = (m['sched'] as num).toInt();
    showModalBottomSheet(
      context: context,
      backgroundColor: C.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('⏰', style: TextStyle(fontSize: 44)),
            Text(m['bed'] != null ? 'رسالة النوم' : 'رسالة مجدولة', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Text('تنرسل ${fmtDay(at)} الساعة ${fmtTime(at)}', style: const TextStyle(color: C.muted)),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: C.danger, padding: const EdgeInsets.symmetric(vertical: 14)),
                onPressed: () async {
                  Navigator.pop(c);
                  try {
                    await Api.post('/sched/cancel', {'id': m['id']});
                    await Store.delMsg(m['id']);
                    if (mounted) setState(() => ms.removeWhere((x) => x['id'] == m['id']));
                    if (mounted) toast(context, 'انلغت ✓');
                  } catch (_) {
                    if (mounted) toast(context, 'ما فيه اتصال');
                  }
                },
                child: const Text('إلغاء الرسالة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('رجوع')),
          ]),
        ),
      ),
    );
  }

  Widget _composer() {
    final parent = s.isParent(s.me);
    final qr = parent ? ['❤️', 'شاطر 👏', 'أحبك 💕', 'تعال 🏃', 'الأكل جاهز 🍽️', 'نام بدري 🌙', 'أنا جاي 🚗', 'شكراً 🙏'] : ['❤️', '😂', 'تم 👍', 'أحبك 💕', 'جاي 🏃', 'وينك؟', 'اشتقت لك 🥺', 'تصبح على خير 🌙'];
    final bottom = MediaQuery.of(context).padding.bottom;
    if (recording) {
      final secs = (DateTime.now().millisecondsSinceEpoch - recStart) ~/ 1000;
      final lvl = _amps.isEmpty ? 0.0 : _amps.last;
      return Container(
        padding: EdgeInsets.fromLTRB(10, 8, 10, 12 + bottom),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: C.line))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 6, children: [
            const Text('🎭 غيّر صوتك:', style: TextStyle(fontSize: 13, color: C.muted)),
            for (final x in fxList)
              GestureDetector(
                onTap: () => _pickFx(x.$1),
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: fx == x.$1 ? C.ink : C.bg, borderRadius: BorderRadius.circular(99)),
                  child: Text(x.$2, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fx == x.$1 ? Colors.white : C.muted)),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
          IconButton(onPressed: () => _stopRec(false), icon: const Icon(Icons.delete_outline_rounded, color: C.danger, size: 30)),
          const SizedBox(width: 6),
          AnimatedContainer(duration: const Duration(milliseconds: 100), width: 12 + lvl * 14, height: 12 + lvl * 14, decoration: const BoxDecoration(color: C.red, shape: BoxShape.circle)),
          const SizedBox(width: 10),
          Text('${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          Expanded(child: Text(_bed != null ? '🌙 رسالة النوم · ${fmtTime(_bed!)}' : s.isParent(s.me) ? 'يسجّل… 🎤' : 'تكلّم الحين… 🎤', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted))),
          GestureDetector(
            onTap: () => _stopRec(true),
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(colors: [C.brand2, C.brand], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                boxShadow: [BoxShadow(color: C.brand.withValues(alpha: .25), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: const Center(child: RotatedBox(quarterTurns: 0, child: _SendIcon())),
            ),
          ),
        ]),
        ]),
      );
    }
    return Container(
      padding: EdgeInsets.fromLTRB(10, 8, 10, 10 + bottom),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: C.line))),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (!typing)
          SizedBox(
            height: 36,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final q in qr)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Material(
                    color: Colors.white,
                    shape: StadiumBorder(side: BorderSide(color: C.brand.withValues(alpha: .18))),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => _sendText(q),
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), child: Text(q, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                    ),
                  ),
                ),
            ]),
          ),
        if (!typing) const SizedBox(height: 8),
        if (!typing)
          Row(children: [
            Expanded(child: _tool('pen', 'رسم', const Color(0xFFFFF1E6), const Color(0xFF8A3A10), _draw)),
            const SizedBox(width: 8),
            Expanded(child: _tool('cam', 'صورة', const Color(0xFFEAF1FC), const Color(0xFF1F4F9E), _photo)),
            if (parent && chat != 'g' && !s.isParent(s.otherOf(chat))) ...[
              const SizedBox(width: 8),
              Expanded(
                  child: _tool('', '🌙 رسالة النوم', const Color(0xFFE6E9FB), const Color(0xFF3340A0), () async {
                final at = await bedSheet(context, chat);
                if (at != null) _startRec(bed: at);
              })),
            ],
            if (!parent) ...[
              const SizedBox(width: 8),
              Expanded(child: _tool('', '😊 إيموجي', const Color(0xFFFFF4CC), const Color(0xFF7A5600), () => emojiSheet(context, _txt))),
            ],
          ]),
        if (!typing) const SizedBox(height: 8),
        if (_spellHit != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
            decoration: BoxDecoration(color: const Color(0xFFE7F5EC), borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Expanded(child: Text('✏️ تقصد «${_spellHit!.$2}»؟', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1D6B3E)))),
              TextButton(
                style: TextButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF1D6B3E)),
                onPressed: () {
                  _txt.text = spellFix(_txt.text, _spellHit!);
                  _txt.selection = TextSelection.collapsed(offset: _txt.text.length);
                  setState(() => _spellHit = null);
                },
                child: const Text('إيه', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              controller: _txt,
              focusNode: _focus,
              minLines: 1,
              maxLines: 5,
              maxLength: 4000,
              textInputAction: TextInputAction.newline,
              style: const TextStyle(fontSize: 17),
              decoration: InputDecoration(
                counterText: '',
                hintText: 'اكتب هنا…',
                hintStyle: const TextStyle(color: C.soft),
                filled: true,
                fillColor: C.bg,
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(27), borderSide: const BorderSide(color: Color(0x1A3C2882))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(27), borderSide: const BorderSide(color: C.brand, width: 1.5)),
              ),
            ),
          ),
          if (typing && (parent || Plus.on)) IconButton(onPressed: _sendFx, tooltip: 'أرسلها بمؤثر', icon: const Text('✨', style: TextStyle(fontSize: 22))),
          if (typing && parent)
            IconButton(
              onPressed: () async {
                final v = _txt.text.trim();
                final at = await schedSheet(context);
                if (at == null || v.isEmpty) return;
                _txt.clear();
                s.send(chat, 'text', text: v, at: at);
                if (mounted) toast(context, '⏰ تنرسل ${fmtDay(at)} ${fmtTime(at)}', ms: 3000);
              },
              icon: const Text('⏰', style: TextStyle(fontSize: 22)),
            ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => typing ? _sendText() : _startRec(),
            onLongPress: typing && (parent || Plus.on) ? _sendFx : null,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(colors: [C.brand2, C.brand], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                boxShadow: [BoxShadow(color: C.brand.withValues(alpha: .25), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: Center(child: typing ? const _SendIcon() : const LineIcon('mic', color: Colors.white, size: 26, stroke: 2.2)),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _tool(String ic, String t, Color bg, Color fg, VoidCallback onTap) => Material(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (ic.isNotEmpty) ...[LineIcon(ic, color: fg, size: 22, stroke: 2.2), const SizedBox(width: 6)],
              Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: fg)),
            ]),
          ),
        ),
      );
}

class _SendIcon extends StatelessWidget {
  const _SendIcon();
  @override
  Widget build(BuildContext context) => Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(-1, 1, 1), child: const LineIcon('send', color: Colors.white, size: 24, stroke: 2.2));
}

/// خلفية المحادثة المنقّطة
class _Dots extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = const Color(0x266E3FD9);
    for (var y = 11.0; y < s.height; y += 22) {
      for (var x = 11.0; x < s.width; x += 22) {
        c.drawCircle(Offset(x, y), 1.6, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

/// ضغط الصورة (compress في app.js): أطول ضلع ١٦٠٠، وأقل من ٩٠٠ كيلو
(Uint8List, int, int)? _compress(Uint8List b) {
  var im = img.decodeImage(b);
  if (im == null) return null;
  im = img.bakeOrientation(im);
  final k = min(1.0, 1600 / max(im.width, im.height));
  if (k < 1) im = img.copyResize(im, width: (im.width * k).round(), height: (im.height * k).round(), interpolation: img.Interpolation.average);
  var q = 82;
  var out = img.encodeJpg(im, quality: q);
  while (out.length > 900000 && q > 45) {
    q -= 12;
    out = img.encodeJpg(im, quality: q);
  }
  while (out.length > 900000 && im!.width > 640) {
    im = img.copyResize(im, width: (im.width * .75).round());
    out = img.encodeJpg(im, quality: 75);
  }
  return (out, im!.width, im.height);
}


/// رسمة متحركة (لقطات جنب بعض في صورة وحدة)
class FlipImg extends StatefulWidget {
  final File file;
  final int fr;
  final double width, aspect;
  const FlipImg({super.key, required this.file, required this.fr, required this.width, required this.aspect});
  @override
  State<FlipImg> createState() => _FlipImgState();
}

class _FlipImgState extends State<FlipImg> {
  ui.Image? im;
  int i = 0;
  Timer? t;
  @override
  void initState() {
    super.initState();
    widget.file.readAsBytes().then((b) => ui.instantiateImageCodec(b)).then((c) => c.getNextFrame()).then((f) {
      if (!mounted) return;
      setState(() => im = f.image);
      t = Timer.periodic(const Duration(milliseconds: 400), (_) => mounted ? setState(() => i = (i + 1) % widget.fr) : null);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.width,
        height: widget.width / widget.aspect,
        child: im == null ? const SizedBox() : CustomPaint(painter: _FlipP(im!, i, widget.fr)),
      );
}

class _FlipP extends CustomPainter {
  final ui.Image im;
  final int i, n;
  _FlipP(this.im, this.i, this.n);
  @override
  void paint(Canvas c, Size s) {
    final fw = im.width / n;
    c.drawImageRect(im, Rect.fromLTWH(fw * i, 0, fw, im.height.toDouble()), Offset.zero & s, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(covariant _FlipP o) => o.i != i || o.im != im;
}
