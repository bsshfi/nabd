import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as imgp;
import 'package:image_picker/image_picker.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/config.dart';
import '../core/crypt.dart';
import '../core/engine.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../draw/engine.dart';
import '../plus/screen.dart';
import '../plus/style.dart' show PlusDot;
import '../theme.dart';
import '../widgets/av.dart';
import '../widgets/icons.dart';

/* نبض — شاشة الرسم (نفس draw.js حق الويب) */

class DrawScreen extends StatefulWidget {
  final String chat;
  final Uint8List? base; // نكمّل رسمة أحد
  final String? rp, cap;
  final List<String>? cmw;
  final Map? draft;
  final String? demo; // نسخة العرض: نرسم لحالنا عشان اللقطات
  final String? live; // 👥 غرفة رسم مشترك (من دعوة)
  const DrawScreen({super.key, required this.chat, this.base, this.rp, this.cap, this.cmw, this.draft, this.demo, this.live});
  @override
  State<DrawScreen> createState() => _DrawState();
}

/* ---------- الأصوات الخفيفة (نقرة لطيفة) ---------- */
class _Snd {
  static bool on = Store.get('dsnd') != false;
  static final _pl = AudioPlayer();
  static final Map<int, Uint8List> _wav = {};
  static int _last = 0;
  static Uint8List _make(int f) {
    const sr = 22050, n = sr * 14 ~/ 100;
    final b = ByteData(44 + n * 2);
    void s4(int o, String t) {
      for (var i = 0; i < 4; i++) {
        b.setUint8(o + i, t.codeUnitAt(i));
      }
    }

    s4(0, 'RIFF');
    b.setUint32(4, 36 + n * 2, Endian.little);
    s4(8, 'WAVE');
    s4(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little);
    b.setUint16(22, 1, Endian.little);
    b.setUint32(24, sr, Endian.little);
    b.setUint32(28, sr * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    s4(36, 'data');
    b.setUint32(40, n * 2, Endian.little);
    var ph = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      final fr = f * pow(1.6, min(1.0, t / .08));
      ph += 2 * pi * fr / sr;
      final env = t < .005 ? t / .005 : exp(-(t - .005) * 30);
      b.setInt16(44 + i * 2, (sin(ph) * env * .22 * 32767).round(), Endian.little);
    }
    return b.buffer.asUint8List();
  }

  static void pop([int f = 660]) {
    if (!on) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _last < 60) return;
    _last = now;
    final w = _wav.putIfAbsent(f, () => _make(f));
    _pl.stop().then((_) => _pl.play(BytesSource(w, mimeType: 'audio/wav'))).catchError((_) {});
  }
}

class _DrawState extends State<DrawScreen> {
  S get s => S.I;
  final E = DEngine();
  final repaint = ValueNotifier<int>(0);
  bool ready = false, busy = false;
  Size wrapSize = Size.zero;
  double dpr = 2;

  String tool = 'pen', color = '#E53935', pat = 'star', shape = 'circle';
  int size = 1, mirror = 0;
  final List<DOp> redo = [];
  String draftId = rid(8);
  DOp? cur;
  List<String> recent = [];
  bool cm = false;

  // التتبّع والدروس
  Map? lesson; // {i, s}
  bool traced = false;
  ui.Image? mask;
  Uint8List? _maskPx;
  int _maskW = 0;
  Uint8List? photoPng; // لمسودة صورتك/ارسم على صورة

  // حرّك رسمتك
  List<ui.Image>? frames;
  bool frDirty = false;
  ui.Image? playing;
  Timer? _playT;

  // الصوت مع الرسمة
  final _rec = AudioRecorder();
  bool recOn = false;
  int recT0 = 0;
  Timer? _recT;
  final List<double> _amps = [];
  String? _recPath;
  Uint8List? voice;
  double voiceDur = 0;
  List<double> voiceWf = [];

  // التكبير بإصبعين
  final Map<int, Offset> ptrs = {};
  Map<String, dynamic>? pinch;
  double vs = 1, vx = 0, vy = 0;

  Timer? _saveT, _trT;
  Map? resume;
  bool mirTip = false;

  @override
  void initState() {
    super.initState();
    cm = widget.cmw != null;
    recent = List<String>.from((Store.get('dcol') as List?) ?? []);
    DData.load().then((_) {
      if (!mounted) return;
      setState(() => color = DData.colors[1]);
    });
  }

  @override
  void dispose() {
    _saveT?.cancel();
    _trT?.cancel();
    _recT?.cancel();
    _playT?.cancel();
    if (recOn) _rec.stop().ignore();
    _rec.dispose();
    _liveStop();
    E.dispose();
    repaint.dispose();
    super.dispose();
  }

  void _paint() => repaint.value++;

  /* ---------- 👥 الرسم مع بعض في نفس اللحظة (نفس draw.js) ----------
     غرفة على السيرفر تمرّر رسائل الرسم، وكل رسالة مشفّرة بمفتاح العائلة */
  WebSocket? _ws;
  String? lvRoom;
  List<String> lvPeers = [];
  final Map<String, DOp> _lvRem = {};
  final Set<String> _lvR = {};
  final Map<String, int> _lvSent = {};
  bool _lvGot = false, _lvApply = false;
  int _lvLast = 0, _lvTries = 0;
  Future<void> _lvQ = Future.value(), _lvRq = Future.value();

  Map<String, dynamic> _raw(DOp o) {
    if (o.t == 's') return {'t': 's', 'id': o.id, 'b': o.b, 'c': o.c, 'w': o.w, 'm': o.m, 'sd': o.sd, 'h': o.h, 'pt': o.pt, 'p': [for (final q in o.p) [q.dx, q.dy]]};
    if (o.t == 'sh') return {'t': 'sh', 'id': o.id, 'k': o.k, 'c': o.c, 'w': o.w, 'm': o.m, 'a': [o.a.dx, o.a.dy], 'b': [o.bb.dx, o.bb.dy]};
    if (o.t == 'f') return {'t': 'f', 'id': o.id, 'x': o.x, 'y': o.y, 'c': o.c, 'm': o.m};
    if (o.t == 'bg') return {'t': 'bg', 'c': o.c};
    return {'t': 'pg', 'k': o.k};
  }

  static double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
  static Offset _o(Object? v) => v is List && v.length > 1 ? Offset(_d(v[0]), _d(v[1])) : Offset.zero;

  DOp _fromRaw(Map o) {
    final t = '${o['t']}';
    if (t == 's') return DOp('s', id: '${o['id'] ?? ''}', b: o['b'], c: o['c'], w: _d(o['w']), m: (o['m'] as num?)?.toInt() ?? 0, sd: (o['sd'] as num?)?.toInt() ?? 1, h: (o['h'] as num?)?.toInt() ?? 0, pt: o['pt'], p: [for (final q in (o['p'] as List? ?? [])) _o(q)]);
    if (t == 'sh') return DOp('sh', id: '${o['id'] ?? ''}', k: o['k'], c: o['c'], w: _d(o['w']), m: (o['m'] as num?)?.toInt() ?? 0, a: _o(o['a']), bb: _o(o['b']));
    if (t == 'f') return DOp('f', id: '${o['id'] ?? ''}', x: _d(o['x']), y: _d(o['y']), c: o['c'], m: (o['m'] as num?)?.toInt() ?? 0);
    if (t == 'bg') return DOp('bg', c: o['c']);
    return DOp('pg', k: o['k']);
  }

  void _liveStart([String? room]) {
    if (lvRoom != null) {
      _liveSheet();
      return;
    }
    final invite = room == null;
    setState(() {
      lvRoom = room ?? rid(10);
      _lvGot = invite;
      wrapSize = Size.zero; // نعيد حجم الورقة (نفس المقاس عند الكل)
    });
    if (invite) {
      S.I.send(widget.chat, 'text', text: '🎨 تعالوا نرسم مع بعض الحين!', extra: {'lv': lvRoom});
      toast(context, '👥 أرسلنا دعوة في ${S.I.chatTitle(widget.chat)}، انتظرهم يدخلون', ms: 3500);
    }
    _liveConnect();
  }

  Future<void> _liveConnect() async {
    final room = lvRoom;
    if (room == null) return;
    final s = S.I;
    final url = '${Config.api.replaceFirst(RegExp('^http'), 'ws')}/live?r=$room&m=${Uri.encodeQueryComponent(s.me ?? '')}&t=${Uri.encodeQueryComponent('${s.acct?['token'] ?? ''}')}';
    WebSocket ws;
    try {
      ws = await WebSocket.connect(url);
    } catch (_) {
      if (lvRoom == room && _lvTries++ < 6) Timer(Duration(milliseconds: 800 * _lvTries), _liveConnect);
      return;
    }
    if (lvRoom != room) {
      ws.close();
      return;
    }
    _ws = ws;
    _lvTries = 0;
    _lvSend({'k': 'hi'});
    if (mounted) setState(() {});
    ws.listen((ev) {
      if (_ws != ws || lvRoom == null) return;
      Map j;
      try {
        j = jsonDecode(ev as String) as Map;
      } catch (_) {
        return;
      }
      if (j['k'] == 'peers') {
        final before = lvPeers.length;
        lvPeers = List<String>.from(j['who'] ?? []);
        if (lvPeers.length > before && before > 0) _Snd.pop(880);
        if (mounted) setState(() {});
        return;
      }
      if (j['k'] == 'm') {
        _lvRq = _lvRq.then((_) async {
          final o = await Crypt.decJSON('${j['d']}');
          if (o is Map) await _liveIn(o);
        }).catchError((_) {});
      }
    }, onDone: () {
      if (_ws != ws || lvRoom == null) return;
      lvPeers = [];
      if (mounted) setState(() {});
      if (_lvTries++ < 6) Timer(Duration(milliseconds: 800 * _lvTries), _liveConnect);
    }, onError: (_) {});
  }

  void _liveStop() {
    final w = _ws;
    _ws = null;
    lvRoom = null;
    lvPeers = [];
    try {
      w?.close();
    } catch (_) {}
  }

  void _lvSend(Map<String, dynamic> o) {
    if (lvRoom == null) return;
    _lvQ = _lvQ.then((_) async {
      final d = await Crypt.encJSON(o);
      final w = _ws;
      if (w != null && w.readyState == WebSocket.open) w.add(d);
    }).catchError((_) {});
  }

  // الخط: نرسل النقاط الجديدة كل ٦٠ م.ث تقريباً وهو يرسم، والباقي لما يرفع إصبعه
  void _lvStroke(DOp o, bool end) {
    if (lvRoom == null || o.t != 's') return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!end && now - _lvLast < 60) return;
    _lvLast = now;
    final from = _lvSent[o.id] ?? 0;
    if (from >= o.p.length && !end) return;
    _lvSend({
      'k': 's',
      'id': o.id,
      'i': from,
      'o': {'b': o.b, 'c': o.c, 'w': o.w, 'm': o.m, 'sd': o.sd, 'h': o.h, 'pt': o.pt},
      'p': [for (final q in o.p.skip(from)) [q.dx, q.dy]],
    });
    _lvSent[o.id] = o.p.length;
  }

  Future<void> _liveIn(Map o) async {
    if (lvRoom == null || !mounted) return;
    int find(String id) => E.ops.indexWhere((x) => x.id == id);
    switch (o['k']) {
      case 'hi':
        if (E.hasInk || E.ops.isNotEmpty) _lvSend({'k': 'st', 'ops': encodeOps(E.ops, E.W / E.H)});
      case 'st':
      case 'pg':
        if (o['k'] == 'st' && (_lvGot || E.hasInk)) return;
        _lvGot = true;
        _lvApply = true;
        try {
          await _loadDraft({'id': draftId, 'ops': jsonDecode('${o['ops']}')});
        } catch (_) {}
        _lvApply = false;
      case 's':
        final id = '${o['id']}';
        var op = _lvRem[id];
        if (op == null) {
          op = _fromRaw({...Map<String, dynamic>.from((o['o'] as Map?) ?? {}), 't': 's', 'id': id, 'p': []});
          _lvRem[id] = op;
          _lvR.add(id);
          E.ops.add(op);
        }
        for (final q in (o['p'] as List? ?? [])) {
          op.p.add(_o(q));
        }
        await E.redraw();
        _remoteChanged();
      case 'op':
        final r = o['o'];
        if (r is! Map) return;
        final op = _fromRaw(r);
        if (op.id.isNotEmpty && find(op.id) >= 0) return;
        if (op.id.isNotEmpty) _lvR.add(op.id);
        E.ops.add(op);
        if (op.t == 'bg') {
          await E.redraw();
        } else {
          await E.commit(op);
        }
        _remoteChanged();
      case 'u':
        final ix = find('${o['id']}');
        if (ix >= 0) {
          E.ops.removeAt(ix);
          _lvRem.remove(o['id']);
          await E.redraw();
          _remoteChanged();
        }
    }
  }

  void _remoteChanged() {
    _paint();
    if (mounted) setState(() {});
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 2500), _autoSave);
  }

  void _liveSheet() {
    _sheet('👥 نرسم مع بعض', (c, set) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (lvPeers.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('لسى ما دخل أحد', style: TextStyle(color: C.muted))),
        for (final id in lvPeers)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Av(id, size: 34),
              const SizedBox(width: 10),
              Expanded(child: Text('${S.I.nm(id)}${id == S.I.me ? ' (أنت)' : ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFE5F7EC), borderRadius: BorderRadius.circular(99)), child: const Text('موجود', style: TextStyle(fontSize: 12, color: C.ok))),
            ]),
          ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () {
            Navigator.pop(c);
            S.I.send(widget.chat, 'text', text: '🎨 تعالوا نرسم مع بعض الحين!', extra: {'lv': lvRoom});
            toast(context, '📨 انرسلت');
          },
          child: const Text('📨 أرسل الدعوة مرة ثانية'),
        ),
        const SizedBox(height: 6),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: C.bg, foregroundColor: C.ink),
          onPressed: () {
            Navigator.pop(c);
            setState(() {
              _liveStop();
              wrapSize = Size.zero;
            });
            toast(context, 'رجعت ترسم لحالك');
          },
          child: const Text('أكمل لحالي'),
        ),
      ]);
    });
  }

  Widget _liveChip() {
    if (lvRoom == null) return const SizedBox();
    final on = _ws != null && _ws!.readyState == WebSocket.open, others = lvPeers.where((x) => x != S.I.me).toList();
    return GestureDetector(
      onTap: _liveSheet,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 10)]),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? const Color(0xFF23C16B) : C.soft)),
          const SizedBox(width: 6),
          if (others.isNotEmpty) ...[for (final id in others.take(4)) Padding(padding: const EdgeInsets.only(left: 2), child: Av(id, size: 24)), const SizedBox(width: 4), const Text('معك', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13))] else Text(on ? 'ننتظرهم يدخلون…' : 'نتصل…', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }

  /// نسخة العرض: صفحة ملوّنة وفُرش مختلفة (للتأكد إن الرسم يطلع مثل الويب)
  Future<void> _demo(String k) async {
    if (k == 'trace') {
      await _startTrace('ب');
      return;
    }
    if (k == 'lesson') {
      _startLesson(0);
      await Future.delayed(const Duration(milliseconds: 400));
      setState(() => lesson!['s'] = 2);
      final o = DOp('s', id: rid(6), b: 'pen', c: '#1B2333', w: .012, sd: 7, p: [for (var i = 0; i <= 40; i++) Offset(.5 + .2 * cos(i / 40 * 2 * pi) * E.H / E.W * .92 * 1.1, .52 + .2 * sin(i / 40 * 2 * pi) * .92 * 1.1)]);
      E.ops.add(o);
      E.commit(o);
      _paint();
      return;
    }
    await _startPage(DOp('pg', k: 'camel'));
    final sc = min(E.W, E.H) / 100 * .92, ox = (E.W - 100 * sc) / 2, oy = (E.H - 100 * sc) / 2;
    Offset pp(double x, double y) => Offset((ox + x * sc) / E.W, (oy + y * sc) / E.H);
    for (final f in [[50.0, 52.0, '#F5B62A'], [13.0, 20.0, '#FF7043'], [28.0, 75.0, '#C49A6C'], [62.0, 75.0, '#C49A6C'], [50.0, 20.0, '#9AD3F5']]) {
      final p = pp(f[0] as double, f[1] as double);
      final o = DOp('f', id: rid(6), x: p.dx, y: p.dy, c: f[2] as String);
      E.ops.add(o);
      await E.commit(o);
    }
    final brushes = ['sadu', 'bubble', 'vine', 'glitter', 'rainbow', 'glow', 'pattern'];
    final cols = ['#E53935', '#7E57C2', '#000000', '#00E5FF', '#F28AB2', '#23854D', '#2F6FDB'];
    for (var b = 0; b < brushes.length; b++) {
      final y = .79 + b * .032, pts = <Offset>[];
      for (var i = 0; i <= 30; i++) {
        pts.add(Offset(.06 + i / 30 * .88, y + sin(i / 4 + b) * .008));
      }
      final o = DOp('s', id: rid(6), b: brushes[b], c: cols[b], w: .026, sd: 100 + b, h: b * 40, pt: 'heart', p: pts);
      E.ops.add(o);
      E.commit(o);
    }
    final sh = DOp('sh', id: rid(6), k: 'star', c: '#E53935', w: .018, a: const Offset(.82, .12), bb: const Offset(.88, .17));
    E.ops.add(sh);
    E.commit(sh);
    setState(() => tool = 'glitter');
    _paint();
  }

  /* ---------- القياس ---------- */
  Future<void> _fit(Size sz) async {
    if (sz.width < 10 || sz == wrapSize) return;
    wrapSize = sz;
    dpr = min(2.0, MediaQuery.of(context).devicePixelRatio);
    E.W = (sz.width * dpr).round();
    E.H = (sz.height * dpr).round();
    _maskPx = null;
    final first = !ready;
    if (first) {
      await DData.load();
      if (widget.base != null) {
        E.base = await _decode(widget.base!);
      }
    }
    await E.redraw();
    if (!mounted) return;
    setState(() => ready = true);
    _paint();
    if (first) {
      if (widget.live != null) {
        _liveStart(widget.live);
      } else if (widget.demo != null) {
        _demo(widget.demo!);
      } else if (widget.draft != null) {
        _loadDraft(widget.draft!);
      } else if (widget.base == null) {
        final a = _drafts();
        if (a.isNotEmpty && !E.hasInk) {
          setState(() => resume = a.first);
          Timer(const Duration(seconds: 9), () {
            if (mounted) setState(() => resume = null);
          });
        }
      }
    }
  }

  static Future<ui.Image> _decode(Uint8List b, {int? maxSide}) async {
    final buf = await ui.ImmutableBuffer.fromUint8List(b);
    final desc = await ui.ImageDescriptor.encoded(buf);
    int? tw, th;
    if (maxSide != null && max(desc.width, desc.height) > maxSide) {
      final k = maxSide / max(desc.width, desc.height);
      tw = (desc.width * k).round();
      th = (desc.height * k).round();
    }
    final codec = await desc.instantiateCodec(targetWidth: tw, targetHeight: th);
    final f = await codec.getNextFrame();
    return f.image;
  }

  static Future<Uint8List> _png(ui.Image im) async => (await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();

  ui.Image _scaled(ui.Image src, double k) {
    final w = max(1, (src.width * k).round()), h = max(1, (src.height * k).round());
    final r = ui.PictureRecorder();
    Canvas(r).drawImageRect(src, Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()), Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..filterQuality = FilterQuality.high);
    final p = r.endRecording();
    final im = p.toImageSync(w, h);
    p.dispose();
    return im;
  }

  /* ---------- تغيّرت الرسمة ---------- */
  void _changed() {
    redo.clear();
    frDirty = true;
    _trT?.cancel();
    _trT = Timer(const Duration(milliseconds: 350), _checkTrace);
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 1500), _autoSave);
    if (mounted) setState(() {});
  }

  bool get canUndo => E.ops.any((o) => o.t != 'pg');

  /* ---------- رسوماتي (مسودات على الجهاز) ---------- */
  String get _dk => 'drafts:${s.me}';
  List<Map> _drafts() => List<Map>.from(((Store.get(_dk) as List?) ?? []).whereType<Map>());
  static Future<Directory> _ddir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/drafts');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  Future<void> _autoSave() async {
    if (!E.hasInk || E.img == null) return;
    final im = E.img!;
    final th = _scaled(im, 200 / max(im.width, im.height));
    final thumb = base64.encode(await _png(th));
    th.dispose();
    final d = <String, dynamic>{'id': draftId, 'chat': widget.chat, 't': DateTime.now().millisecondsSinceEpoch, 'ops': jsonDecode(encodeOps(E.ops, E.W / E.H)), 'thumb': thumb};
    final pg = E.page();
    if ((pg == 'photo' || pg == 'img') && photoPng != null) {
      final f = File('${(await _ddir()).path}/$draftId.png');
      await f.writeAsBytes(photoPng!);
      d['photo'] = f.path;
    }
    final a = _drafts()..removeWhere((x) => x['id'] == draftId);
    a.insert(0, d);
    for (final x in a.skip(10)) {
      if (x['photo'] is String) File(x['photo']).delete().ignore();
    }
    await Store.set(_dk, a.take(10).toList());
  }

  Future<void> _dropDraft(String id) async {
    final a = _drafts();
    for (final x in a.where((x) => x['id'] == id)) {
      if (x['photo'] is String) File(x['photo']).delete().ignore();
    }
    await Store.set(_dk, a.where((x) => x['id'] != id).toList());
  }

  Future<void> _loadDraft(Map d) async {
    draftId = d['id'];
    E.ops = decodeOps(d['ops']);
    E.lines = null;
    E.base = null;
    E.baseK = 1;
    photoPng = null;
    mask = null;
    traced = false;
    final k = E.page();
    if ((k == 'photo' || k == 'img') && d['photo'] is String && File(d['photo']).existsSync()) {
      photoPng = await File(d['photo']).readAsBytes();
      final im = await _decode(photoPng!);
      if (k == 'photo') {
        E.lines = im;
      } else {
        E.base = im;
      }
    } else if (k != null && k.startsWith('tr:')) {
      final t = traceArt(k.substring(3));
      E.base = t.base;
      E.baseK = .92;
      E.lines = t.lines;
      mask = t.mask;
      _maskPx = null;
    } else if (k != null && k.startsWith('av:')) {
      E.lines = await _famLines(k.substring(3));
    }
    busy = true;
    await E.redraw();
    busy = false;
    redo.clear();
    if (mounted) setState(() {});
    _paint();
  }

  /* ---------- الإدخال: رسم بإصبع، تكبير بإصبعين ---------- */
  Offset _pt(Offset local) {
    final x = (local.dx - vx) / vs / wrapSize.width, y = (local.dy - vy) / vs / wrapSize.height;
    return Offset(x.clamp(-.05, 1.05), y.clamp(-.05, 1.05));
  }

  void _applyView() {
    vs = vs.clamp(1.0, 5.0);
    vx = min(0, max(wrapSize.width * (1 - vs), vx));
    vy = min(0, max(wrapSize.height * (1 - vs), vy));
    if (vs == 1) vx = vy = 0;
    setState(() {});
  }

  void _down(PointerDownEvent e) {
    if (!ready || busy || playing != null) return;
    ptrs[e.pointer] = e.position;
    if (ptrs.length == 2) {
      // إصبعين = تكبير/تحريك، ونلغي الخط القصير اللي بدأ بالإصبع الأول
      if (cur != null && (cur!.t == 'sh' || cur!.p.length < 10)) {
        E.ops.remove(cur);
        E.cancelLive();
        if (cur!.t == 's') _lvSend({'k': 'u', 'id': cur!.id});
      } else if (cur != null) {
        _commit(cur!);
        _changed();
      }
      cur = null;
      final v = ptrs.values.toList();
      pinch = {'d': (v[0] - v[1]).distance, 'm': (v[0] + v[1]) / 2, 's': vs, 'x': vx, 'y': vy, 'org': e.localPosition - e.position};
      _paint();
      return;
    }
    if (ptrs.length > 2 || pinch != null) return;
    if (resume != null) setState(() => resume = null);
    final p = _pt(e.localPosition), sz = kSizes[size];
    if (tool == 'fill') {
      final o = DOp('f', id: rid(6), x: p.dx, y: p.dy, c: color, m: mirror);
      E.ops.add(o);
      _commit(o);
      _lvSend({'k': 'op', 'o': _raw(o)});
      _Snd.pop(520);
      HapticFeedback.lightImpact();
      _changed();
      return;
    }
    if (tool == 'shape') {
      cur = DOp('sh', id: rid(6), k: shape, c: color, w: sz * .7, m: mirror, a: p, bb: p);
      E.ops.add(cur!);
      _paint();
      return;
    }
    final r = Random();
    cur = DOp('s', id: rid(6), b: tool, c: color, w: tool == 'erase' ? max(.04, sz * 1.6) : sz, m: mirror, sd: r.nextInt(1000000), h: r.nextInt(360), pt: pat, p: [p]);
    E.ops.add(cur!);
    E.cancelLive();
    _paint();
  }

  void _move(PointerMoveEvent e) {
    if (!ptrs.containsKey(e.pointer)) return;
    ptrs[e.pointer] = e.position;
    if (pinch != null) {
      if (ptrs.length < 2) return;
      final v = ptrs.values.toList();
      final d = (v[0] - v[1]).distance, m = (v[0] + v[1]) / 2;
      final ps = pinch!['s'] as double, pm = pinch!['m'] as Offset, org = pinch!['org'] as Offset;
      final ns = (ps * d / max(1.0, pinch!['d'] as double)).clamp(1.0, 5.0);
      final c = pm + org; // النقطة اللي بين الإصبعين (محلياً)
      vx = c.dx - (c.dx - (pinch!['x'] as double)) * ns / ps + (m.dx - pm.dx);
      vy = c.dy - (c.dy - (pinch!['y'] as double)) * ns / ps + (m.dy - pm.dy);
      vs = ns;
      _applyView();
      return;
    }
    final o = cur;
    if (o == null) return;
    final p = _pt(e.localPosition);
    if (o.t == 'sh') {
      o.bb = p;
      _paint();
      return;
    }
    final lp = o.p.last;
    if ((lp.dx - p.dx).abs() + (lp.dy - p.dy).abs() < .0025) return;
    o.p.add(p);
    E.bake(o);
    _lvStroke(o, false);
    _paint();
  }

  void _up(PointerEvent e) {
    ptrs.remove(e.pointer);
    if (pinch != null) {
      if (ptrs.isEmpty) pinch = null;
      return;
    }
    final o = cur;
    if (o == null) return;
    if (o.t == 'sh') {
      if ((o.bb - o.a).distance < .01) o.bb = o.a + const Offset(.08, .08);
      _Snd.pop(760);
    }
    cur = null;
    _commit(o);
    if (o.t == 'sh') {
      _lvSend({'k': 'op', 'o': _raw(o)});
    } else {
      _lvStroke(o, true);
    }
    _changed();
  }

  Future<void> _commit(DOp o) async {
    if (o.t == 'f') {
      busy = true;
      await E.commit(o);
      busy = false;
    } else {
      E.commit(o);
    }
    _paint();
  }

  Future<void> _redraw() async {
    busy = true;
    await E.redraw();
    busy = false;
    _paint();
    if (mounted) setState(() {});
  }

  void _undo() {
    if (busy) return;
    for (var i = E.ops.length - 1; i >= 0; i--) {
      if (E.ops[i].t != 'pg' && !_lvR.contains(E.ops[i].id)) {
        final u = E.ops.removeAt(i);
        redo.add(u);
        if (u.id.isNotEmpty) _lvSend({'k': 'u', 'id': u.id});
        break;
      }
    }
    _redraw();
    _Snd.pop(400);
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 1500), _autoSave);
  }

  void _redo() {
    if (busy || redo.isEmpty) return;
    final o = redo.removeLast();
    E.ops.add(o);
    _lvSend({'k': 'op', 'o': _raw(o)});
    if (o.t == 'bg') {
      _redraw();
    } else {
      _commit(o);
    }
    _Snd.pop(500);
    setState(() {});
  }

  /* ---------- الألوان والأدوات ---------- */
  void _setColor(String c) {
    color = c;
    recent = [c, ...recent.where((x) => x != c)].take(8).toList();
    Store.set('dcol', recent);
    _Snd.pop(880);
    setState(() {});
  }

  Future<void> _setTool(String t) async {
    if (isPlusBrush(t) && !await plusGate(context, focus: 'brush')) return;
    if (!mounted) return;
    setState(() => tool = t);
    _Snd.pop(600);
  }

  /* ---------- الورقة ---------- */
  Future<void> _startPage(DOp op, {ui.Image? lines, ui.Image? base, double baseK = 1, bool keepTool = false, VoidCallback? after}) async {
    if (E.hasInk) {
      await _autoSave();
      if (mounted) toast(context, 'رسمتك السابقة انحفظت في 💾 رسوماتي');
    }
    draftId = rid(8);
    redo.clear();
    traced = false;
    mask = null;
    _maskPx = null;
    final keepBg = E.bg();
    E.ops = keepBg != '#FFFFFF' && op.t == 'pg' ? [DOp('bg', c: keepBg)] : [];
    E.lines = lines;
    E.base = base;
    E.baseK = baseK;
    E.ops.add(op);
    if (op.t == 'pg' && !keepTool) tool = 'fill';
    lesson = null;
    frames = null;
    await _redraw();
    after?.call();
    if (lvRoom != null && !_lvApply) _lvSend({'k': 'pg', 'ops': encodeOps(E.ops, E.W / E.H)});
  }

  Future<void> _startTrace(String text) async {
    final t = traceArt(text);
    await _startPage(DOp('pg', k: 'tr:$text'), lines: t.lines, base: t.base, baseK: .92, keepTool: true, after: () {
      mask = t.mask;
      tool = 'pen';
      if (size < 2) size = 2;
      setState(() {});
      toast(context, '✏️ امشِ على النقاط');
    });
  }

  Future<void> _checkTrace() async {
    final k = E.page();
    if (k == null || !k.startsWith('tr:') || traced || mask == null) return;
    final W = E.W, H = E.H;
    if (_maskPx == null || _maskW != W) {
      final m = mask!, s2 = min(W / m.width, H / m.height) * .92, w2 = m.width * s2, h2 = m.height * s2;
      final r = ui.PictureRecorder();
      Canvas(r).drawImageRect(m, Rect.fromLTWH(0, 0, m.width.toDouble(), m.height.toDouble()), Rect.fromLTWH((W - w2) / 2, (H - h2) / 2, w2, h2), Paint());
      final pic = r.endRecording();
      final im = pic.toImageSync(W, H);
      _maskPx = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
      _maskW = W;
      im.dispose();
    }
    final md = _maskPx!, cd = await E.pixels();
    if (cd == null || cd.length != md.length) return;
    final step = max(3, (4 * dpr).round());
    var tot = 0, hit = 0, outT = 0, outH = 0;
    for (var y = 0; y < H; y += step) {
      for (var x = 0; x < W; x += step) {
        final i = (y * W + x) * 4;
        if (md[i + 3] < 200) {
          outT++;
          if ((cd[i] - 255).abs() + (cd[i + 1] - 255).abs() + (cd[i + 2] - 255).abs() > 60 && (cd[i] - 236).abs() + (cd[i + 1] - 230).abs() + (cd[i + 2] - 251).abs() > 60) outH++;
          continue;
        }
        tot++;
        var ink = false;
        const dx = [0, 1, -1, 0, 0], dy = [0, 0, 0, 1, -1];
        for (var d = 0; d < 5 && !ink; d++) {
          final xx = min(W - 1, max(0, x + dx[d] * step)), yy = min(H - 1, max(0, y + dy[d] * step)), j = (yy * W + xx) * 4;
          if ((cd[j] - 236).abs() + (cd[j + 1] - 230).abs() + (cd[j + 2] - 251).abs() > 60 && (cd[j] - 255).abs() + (cd[j + 1] - 255).abs() + (cd[j + 2] - 255).abs() > 30) ink = true;
        }
        if (ink) hit++;
      }
    }
    if (outT > 0 && outH / outT > .35 && E.bg() == '#FFFFFF') return; // خربش الورقة كلها؟ ما تنحسب
    if (tot > 0 && hit / tot >= .55) {
      traced = true;
      HapticFeedback.heavyImpact();
      _Snd.pop(990);
      Timer(const Duration(milliseconds: 140), () => _Snd.pop(1320));
      if (mounted) _burst('⭐ برافو! كتبت «${k.substring(3)}»');
    }
  }

  String? burst;
  void _burst(String t) {
    setState(() => burst = t);
    Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => burst = null);
    });
  }

  static final Map<String, ui.Image> _famArt = {};
  Future<ui.Image?> _famLines(String id) async {
    if (_famArt[id] != null) return _famArt[id];
    final a = Map<String, dynamic>.from((s.member(id)?['av'] ?? {}) as Map);
    ui.Image? src;
    if (a['ch'] is Map) {
      final b = await Engine.ch(a['ch'] as Map, 512);
      if (b != null) src = await _decode(b);
    } else if (a['a'] is String) {
      final b = await Engine.animal(a['a'] as String, 512);
      if (b != null) src = await _decode(b);
    } else if (a['photo'] is String && (a['photo'] as String).startsWith('data:')) {
      src = await _decode(base64.decode((a['photo'] as String).split(',').last));
    }
    if (src == null) {
      final t = (a['e'] is String && (a['e'] as String).isNotEmpty) ? a['e'] as String : s.nm(id).characters.first;
      final r = ui.PictureRecorder();
      final c = Canvas(r);
      final tp = TextPainter(text: TextSpan(text: t, style: const TextStyle(fontFamily: 'Plex', fontSize: 380, fontWeight: FontWeight.w700, color: Color(0xFF1B2333))), textDirection: TextDirection.rtl)..layout();
      tp.paint(c, Offset((512 - tp.width) / 2, (512 - tp.height) / 2));
      final p = r.endRecording();
      src = p.toImageSync(512, 512);
    }
    final out = await lineArt(src, a['photo'] is String);
    _famArt[id] = out;
    return out;
  }

  Future<void> _photoPage(bool asLines) async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: C.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(child: _bigBtn('📷', 'الكاميرا', () => Navigator.pop(c, ImageSource.camera))),
            const SizedBox(width: 10),
            Expanded(child: _bigBtn('🖼️', 'الصور', () => Navigator.pop(c, ImageSource.gallery))),
          ]),
        ),
      ),
    );
    if (src == null) return;
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1600, maxHeight: 1600);
    if (x == null) return;
    if (!mounted) return;
    toast(context, 'نجهّز الصفحة…', ms: 1200);
    try {
      final b = await x.readAsBytes();
      final im = await _decode(b, maxSide: 1280);
      if (!asLines) {
        photoPng = await _png(im);
        await _startPage(DOp('pg', k: 'img'), base: im, keepTool: true, after: () {
          setState(() => tool = 'pen');
          toast(context, '🖌️ ارسم على الصورة!');
        });
        return;
      }
      final c = await lineArt(im, true);
      photoPng = await _png(c);
      await _startPage(DOp('pg', k: 'photo'), lines: c);
      if (mounted) toast(context, '🖍️ لوّن صورتك!');
    } catch (_) {
      if (mounted) toast(context, 'ما قدرنا نفتح الصورة');
    }
  }

  /* ---------- 👣 تعلّم ترسم ---------- */
  void _startLesson(int i) {
    _startPage(DOp('bg', c: E.bg()), keepTool: true, after: () {
      setState(() {
        tool = 'pen';
        lesson = {'i': i, 's': 0};
      });
      _Snd.pop(700);
    });
  }

  /* ---------- 🎞️ حرّك رسمتك ---------- */
  ui.Image _frameShot() {
    final im = E.img!;
    return _scaled(im, min(1.0, 540 / max(im.width, im.height)));
  }

  void _playFrames() {
    final list = [...frames!];
    if (frDirty) list.add(_frameShot());
    var i = 0, n = 0;
    setState(() => playing = list[0]);
    _playT?.cancel();
    _playT = Timer.periodic(const Duration(milliseconds: 380), (t) {
      i++;
      n++;
      if (n > list.length * 3 || !mounted) {
        t.cancel();
        if (mounted) setState(() => playing = null);
        return;
      }
      setState(() => playing = list[i % list.length]);
    });
  }

  /* ---------- 🎤 صوت مع الرسمة ---------- */
  Future<void> _voice() async {
    if (recOn) return _stopVoice();
    if (voice != null) {
      final ok = await _ask('تحذف الصوت المسجّل؟', 'احذف');
      if (ok) setState(() => voice = null);
      return;
    }
    if (!await _rec.hasPermission()) {
      if (mounted) toast(context, 'اسمح لنبض باستخدام الميكروفون', ms: 3500);
      return;
    }
    final dir = await getTemporaryDirectory();
    _recPath = '${dir.path}/dv_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 48000, sampleRate: 22050, numChannels: 1), path: _recPath!);
    HapticFeedback.mediumImpact();
    _amps.clear();
    recT0 = DateTime.now().millisecondsSinceEpoch;
    _recT = Timer.periodic(const Duration(milliseconds: 100), (_) async {
      final a = await _rec.getAmplitude();
      _amps.add(pow(10, (a.current.clamp(-60.0, 0.0)) / 20).toDouble());
      if (mounted) setState(() {});
      if (DateTime.now().millisecondsSinceEpoch - recT0 >= 60000) _stopVoice();
    });
    setState(() => recOn = true);
  }

  Future<void> _stopVoice() async {
    _recT?.cancel();
    final path = await _rec.stop();
    final dur = (DateTime.now().millisecondsSinceEpoch - recT0) / 1000;
    setState(() => recOn = false);
    if (path == null || dur < .8) return;
    final f = File(path);
    voice = await f.readAsBytes();
    f.delete().ignore();
    voiceDur = (dur * 10).round() / 10;
    voiceWf = _shrink(_amps, 32);
    if (mounted) {
      setState(() {});
      toast(context, '🎤 الصوت ينرسل مع الرسمة');
    }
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
      out.add((mx * 100).round() / 100);
    }
    return out;
  }

  String _dur(double s) => '${s ~/ 60}:${(s.floor() % 60).toString().padLeft(2, '0')}';

  /* ---------- خروج وإرسال ---------- */
  Future<void> _close() async {
    if (recOn) await _rec.stop();
    _saveT?.cancel();
    if (E.hasInk) {
      await _autoSave();
      if (mounted) toast(context, 'انحفظت في 💾 رسوماتي');
    }
    if (mounted) Navigator.pop(context);
  }

  bool sending = false;
  Future<void> _send() async {
    if (!E.hasInk || E.img == null) {
      toast(context, 'ارسم شي أول 🎨');
      return;
    }
    if (sending || busy) return;
    sending = true;
    if (recOn) await _stopVoice();
    _saveT?.cancel();
    final im = E.img!;
    ui.Image out;
    var fr = 0, fw = 0, fh = 0;
    if (frames != null && frames!.isNotEmpty) {
      final list = [...frames!];
      if (frDirty || list.length < 2) list.add(_frameShot());
      if (list.length >= 2) {
        fr = list.length;
        fw = list[0].width;
        fh = list[0].height;
        final r = ui.PictureRecorder();
        final c = Canvas(r);
        for (var i = 0; i < list.length; i++) {
          c.drawImage(list[i], Offset((i * fw).toDouble(), 0), Paint());
        }
        final p = r.endRecording();
        out = p.toImageSync(fw * fr, fh);
      } else {
        out = _scaled(im, min(1.0, 1080 / max(im.width, im.height)));
      }
    } else {
      out = _scaled(im, min(1.0, 1080 / max(im.width, im.height)));
    }
    final raw = (await out.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    final jpg = await compute(_jpg, [raw, out.width, out.height]);
    final ow = out.width, oh = out.height;
    out.dispose();
    final cmw = cm ? [...(widget.cmw ?? <String>[]).where((x) => x != s.me), s.me!].reversed.take(8).toList().reversed.toList() : null;
    final extra = <String, dynamic>{'w': fr > 0 ? fw : ow, 'h': fr > 0 ? fh : oh};
    if (fr > 0) extra['fr'] = fr;
    if (cmw != null) extra['cm'] = cmw;
    if (widget.rp != null) extra['rp'] = widget.rp;
    if (widget.cap != null) extra['cap'] = widget.cap;
    final v = voice, vd = voiceDur, vw = voiceWf, chat = widget.chat, did = draftId;
    s.send(chat, 'draw', bytes: jpg, mime: 'image/jpeg', extra: extra);
    if (v != null) {
      Timer(const Duration(milliseconds: 250), () => s.send(chat, 'voice', bytes: v, mime: 'audio/mp4', extra: {'dur': vd, 'wf': vw, 'cap': '🎤 عن الرسمة'}));
    }
    _dropDraft(did);
    _Snd.pop(990);
    if (mounted) Navigator.pop(context);
  }

  static Uint8List _jpg(List a) {
    final im = imgp.Image.fromBytes(width: a[1] as int, height: a[2] as int, bytes: (a[0] as Uint8List).buffer, numChannels: 4, order: imgp.ChannelOrder.rgba);
    return imgp.encodeJpg(im, quality: 88);
  }

  Future<bool> _ask(String t, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(t, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
          actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')), TextButton(onPressed: () => Navigator.pop(c, true), child: Text(yes, style: const TextStyle(color: C.red)))],
        ),
      ) ==
      true;

  /* ================= الواجهة ================= */
  @override
  Widget build(BuildContext context) {
    final title = widget.base != null ? '🖍️ كمّل الرسمة' : '🎨 ارسم لـ${s.chatTitle(widget.chat)}';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _close();
      },
      child: Scaffold(
        backgroundColor: C.bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(children: [
              Row(children: [
                _icb(const Icon(Icons.close_rounded, size: 24, color: C.ink), _close, 'إغلاق'),
                const SizedBox(width: 6),
                Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Baloo', fontSize: 19, fontWeight: FontWeight.w800, height: 1.2))),
                _icb(const Text('💾', style: TextStyle(fontSize: 19)), _draftSheet, 'رسوماتي'),
                const SizedBox(width: 6),
                _icb(Text(_Snd.on ? '🔊' : '🔇', style: const TextStyle(fontSize: 19)), () {
                  setState(() => _Snd.on = !_Snd.on);
                  Store.set('dsnd', _Snd.on);
                }, 'الأصوات'),
                const SizedBox(width: 6),
                _icb(const Icon(Icons.undo_rounded, size: 24, color: C.ink), canUndo ? _undo : null, 'تراجع'),
                const SizedBox(width: 6),
                _icb(const Icon(Icons.redo_rounded, size: 24, color: C.ink), redo.isNotEmpty ? _redo : null, 'إعادة'),
              ]),
              const SizedBox(height: 8),
              Expanded(child: lvRoom != null ? Stack(children: [Center(child: AspectRatio(aspectRatio: .75, child: _canvas())), Positioned(top: 8, left: 0, right: 0, child: Center(child: _liveChip()))]) : _canvas()),
              const SizedBox(height: 8),
              _panel(),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _icb(Widget child, VoidCallback? onTap, String label) => Semantics(
        button: true,
        label: label,
        child: Opacity(
          opacity: onTap == null ? .35 : 1,
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: C.line)),
            elevation: 0,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: SizedBox(width: 42, height: 42, child: Center(child: child)),
            ),
          ),
        ),
      );

  Widget _canvas() {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 18, offset: Offset(0, 6))]),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (c, box) {
        final sz = Size(box.maxWidth, box.maxHeight);
        if (sz != wrapSize) WidgetsBinding.instance.addPostFrameCallback((_) => _fit(sz));
        return Stack(children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: ClipRect(
                child: Transform(
                  transform: Matrix4.identity()
                    ..translate(vx, vy)
                    ..scale(vs, vs),
                  child: Stack(children: [
                    Positioned.fill(child: CustomPaint(painter: _Painter(this, repaint))),
                    if (mirror > 0) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Guides(mirror)))),
                    if (lesson != null) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _LessonP(lesson!)))),
                  ]),
                ),
              ),
            ),
          ),
          if (!ready) const Center(child: CircularProgressIndicator(color: C.brand)),
          if (playing != null)
            Positioned.fill(
              child: GestureDetector(
                onTap: () {
                  _playT?.cancel();
                  setState(() => playing = null);
                },
                child: Container(color: Colors.white, child: RawImage(image: playing, fit: BoxFit.contain)),
              ),
            ),
          if (vs > 1.05)
            Positioned(
              top: 10,
              right: 10,
              child: _pill('🔍 رجّع الحجم', () {
                vs = 1;
                _applyView();
              }),
            ),
          if (cm)
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(99)),
                child: const Text('🤝 يقدرون يكمّلونها', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.brand)),
              ),
            ),
          if (frames != null) Positioned(top: 8, left: 8, right: 8, child: _framesBar()),
          if (lesson != null) Positioned(left: 8, right: 8, bottom: 8, child: _stepBar()),
          if (resume != null) Positioned(left: 10, right: 10, bottom: 10, child: _resumeBar()),
          if (burst != null)
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: .6, end: 1),
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.elasticOut,
                    builder: (_, v, ch) => Transform.scale(scale: v, child: ch),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24)]),
                      child: Text(burst!, style: const TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800, color: C.brand)),
                    ),
                  ),
                ),
              ),
            ),
        ]);
      }),
    );
  }

  Widget _pill(String t, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: const Color(0xBF1B2333), borderRadius: BorderRadius.circular(99)),
          child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
        ),
      );

  BoxDecoration get _floatBox => BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 18, offset: Offset(0, 6))]);

  Widget _resumeBar() {
    final d = resume!;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: _floatBox,
      child: Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(base64.decode(d['thumb']), width: 44, height: 44, fit: BoxFit.cover)),
        const SizedBox(width: 8),
        const Expanded(child: Text('عندك رسمة ما خلصت', style: TextStyle(fontWeight: FontWeight.w600))),
        _smallBtn('كمّلها', () {
          setState(() => resume = null);
          _loadDraft(d);
        }),
        IconButton(onPressed: () => setState(() => resume = null), icon: const Icon(Icons.close_rounded, color: C.muted)),
      ]),
    );
  }

  Widget _smallBtn(String t, VoidCallback? onTap) => Material(
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [C.brand2, C.brand], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), child: Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14))),
          ),
        ),
      );

  Widget _stepBar() {
    final L = lesson!, l = DData.lessons[L['i']] as Map, n = (l['s'] as List).length, st = L['s'] as int, last = st >= n - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: _floatBox,
      child: Row(children: [
        Expanded(child: Text('${l['e']} ${l['n']} · الخطوة ${arNum(st + 1)} من ${arNum(n)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
        if (st > 0) IconButton(onPressed: () => setState(() => L['s'] = st - 1), icon: const Icon(Icons.chevron_left_rounded, color: C.ink)),
        _smallBtn(last ? 'خلصت ✓' : 'التالي', () {
          if (last) {
            setState(() => lesson = null);
            toast(context, '🎉 برافو! لوّنها وأرسلها');
            _Snd.pop(990);
            Timer(const Duration(milliseconds: 120), () => _Snd.pop(1320));
            return;
          }
          setState(() => L['s'] = st + 1);
          _Snd.pop(660 + (st + 1) * 60);
        }),
        IconButton(onPressed: () => setState(() => lesson = null), icon: const Icon(Icons.close_rounded, color: C.muted)),
      ]),
    );
  }

  Widget _framesBar() {
    final f = frames!;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: _floatBox,
      child: Row(children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (var i = 0; i < f.length; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Stack(children: [
                    Container(
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: C.line)),
                      clipBehavior: Clip.antiAlias,
                      child: RawImage(image: f[i], height: 44, fit: BoxFit.cover),
                    ),
                    Positioned(bottom: 1, right: 3, child: Text(arNum(i + 1), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: C.brand))),
                  ]),
                ),
              if (f.length < 6)
                _smallBtn('📸 لقطة', () {
                  if (!E.hasInk) {
                    toast(context, 'ارسم شي أول 🎨');
                    return;
                  }
                  setState(() {
                    f.add(_frameShot());
                    frDirty = false;
                  });
                  _Snd.pop(990);
                  toast(context, f.length == 1 ? '📸 الحين غيّر شي صغير وخذ لقطة ثانية' : '📸 لقطة ${arNum(f.length)}');
                }),
            ]),
          ),
        ),
        if (f.isNotEmpty) IconButton(onPressed: _playFrames, icon: const Text('▶️', style: TextStyle(fontSize: 20))),
        IconButton(onPressed: () => setState(() => frames = null), icon: const Icon(Icons.close_rounded, color: C.muted)),
      ]),
    );
  }

  /* ---------- اللوحة ---------- */
  Widget _panel() {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: C.line), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 18, offset: Offset(0, 6))]),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: 62,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final b in [...kBrushes, ...kPlusBrushes])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: GestureDetector(
                  onTap: () => _setTool(b[0]),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 62,
                    transform: Matrix4.translationValues(0, tool == b[0] ? -1 : 0, 0),
                    decoration: BoxDecoration(color: tool == b[0] ? C.brandSoft : C.bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: tool == b[0] ? C.brand : Colors.transparent, width: 2)),
                    child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                      if (isPlusBrush(b[0])) const Positioned(top: -3, left: -3, child: PlusDot(size: 17)),
                      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(b[1], style: const TextStyle(fontSize: 23, height: 1.15)),
                      Text(b[2], maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tool == b[0] ? C.ink : C.muted)),
                    ])]),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: _ctx()),
        const SizedBox(height: 6),
        Row(children: [
          _d2b(
            Container(width: [6.0, 11.0, 17.0, 24.0][size], height: [6.0, 11.0, 17.0, 24.0][size], margin: const EdgeInsets.only(bottom: 2), decoration: BoxDecoration(shape: BoxShape.circle, color: tool == 'erase' ? C.muted : hx(color))),
            'الحجم',
            () {
              setState(() => size = (size + 1) % kSizes.length);
              _Snd.pop(460 + size * 90);
            },
          ),
          const SizedBox(width: 6),
          _d2b(const Text('🪞', style: TextStyle(fontSize: 18)), mirror == 0 ? 'لا' : (mirror == 2 ? '٢' : mirror == 4 ? '٤' : '٨'), () {
            setState(() => mirror = {0: 2, 2: 4, 4: 8, 8: 0}[mirror]!);
            _Snd.pop(700);
            if (mirror == 2 && !mirTip) {
              mirTip = true;
              toast(context, '🪞 ارسم بجهة وتنعكس على الثانية!');
            }
          }, on: mirror > 0),
          const SizedBox(width: 6),
          _d2b(const Text('📄', style: TextStyle(fontSize: 18)), 'ورقة', () => _pageSheet('h')),
          const SizedBox(width: 6),
          _d2b(const Text('✨', style: TextStyle(fontSize: 18)), 'المزيد', _moreSheet),
          const SizedBox(width: 6),
          _d2b(
            const Text('🎤', style: TextStyle(fontSize: 18)),
            recOn ? '⏹ ${_dur((DateTime.now().millisecondsSinceEpoch - recT0) / 1000)}' : voice != null ? '${_dur(voiceDur)} ✓' : 'صوت',
            _voice,
            on: voice != null,
            rec: recOn,
          ),
          const Spacer(),
          GestureDetector(
            onTap: _send,
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(colors: [C.brand2, C.brand], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                boxShadow: [BoxShadow(color: C.brand.withValues(alpha: .25), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: Center(child: Transform.flip(flipX: true, child: const LineIcon('send', color: Colors.white, size: 24, stroke: 2.2))),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _d2b(Widget icon, String label, VoidCallback onTap, {bool on = false, bool rec = false}) => GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 46),
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: rec ? const Color(0xFFFFE2E0) : on ? C.brandSoft : C.bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: rec ? const Color(0xFFE53935) : on ? C.brand : Colors.transparent, width: 2),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            icon,
            Text(label, maxLines: 1, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: rec ? const Color(0xFFC62828) : C.muted, height: 1.2)),
          ]),
        ),
      );

  Widget _ctx() {
    if (tool == 'pattern') {
      return Column(children: [
        _chips([for (final p in kPats) (p[0], p[1])], pat, (v) => setState(() => pat = v)),
        if (pat != 'rb') _colorRow(),
      ]);
    }
    if (tool == 'shape') {
      return Column(children: [
        _chips([for (final p in kShapes) (p[0], '${p[1]} ${p[2]}')], shape, (v) => setState(() => shape = v)),
        _colorRow(),
      ]);
    }
    if (tool == 'rainbow') return _hint('🌈 ارسم وتطلع الألوان لحالها!');
    if (tool == 'erase') return _hint('🧽 امسح بإصبعك · الحجم من تحت');
    return Column(children: [
      _colorRow(),
      if (tool == 'fill') _hint('اضغط داخل أي شكل يتلوّن كله 🪣', top: 4),
    ]);
  }

  Widget _hint(String t, {double top = 10}) => Padding(
        padding: EdgeInsets.fromLTRB(4, top, 4, top == 10 ? 10 : 0),
        child: Align(alignment: AlignmentDirectional.centerStart, child: Text(t, style: const TextStyle(fontSize: 14, color: C.muted))),
      );

  Widget _chips(List<(String, String)> items, String sel, void Function(String) on) => SizedBox(
        height: 42,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final it in items)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
              child: GestureDetector(
                onTap: () {
                  on(it.$1);
                  _Snd.pop(640);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: sel == it.$1 ? C.brandSoft : C.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: sel == it.$1 ? C.brand : Colors.transparent, width: 2)),
                  child: Text(it.$2, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
        ]),
      );

  Widget _sw(String c, {double sz = 36}) => GestureDetector(
        onTap: () => _setColor(c),
        child: Container(
          width: sz,
          height: sz,
          margin: const EdgeInsets.symmetric(horizontal: 3.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: hx(c),
            border: Border.all(color: const Color(0x1F000000)),
            boxShadow: c == color ? const [BoxShadow(color: Colors.white, spreadRadius: 3), BoxShadow(color: C.brand, spreadRadius: 5)] : null,
          ),
        ),
      );

  Widget _colorRow() {
    final rec = recent.where((c) => !DData.colors.contains(c)).take(6).toList();
    return SizedBox(
      height: 46,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5), children: [
        GestureDetector(
          onTap: _paletteSheet,
          child: Container(
            width: 46,
            height: 36,
            margin: const EdgeInsets.only(left: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const SweepGradient(colors: [Color(0xFFFF1744), Color(0xFFFFEA00), Color(0xFF00E676), Color(0xFF00E5FF), Color(0xFF2979FF), Color(0xFFD500F9), Color(0xFFFF1744)]),
            ),
            child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('🎨', style: TextStyle(fontSize: 14, height: 1)),
              Text('ألوان', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white, height: 1.2, shadows: [Shadow(color: Color(0x80000000), blurRadius: 2)])),
            ]),
          ),
        ),
        for (final c in rec) _sw(c),
        if (rec.isNotEmpty) Container(width: 1, height: 28, margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4), color: C.line),
        for (final c in DData.colors) _sw(c),
      ]),
    );
  }

  /* ---------- الأوراق (sheets) ---------- */
  Future<void> _sheet(String title, Widget Function(BuildContext c, StateSetter set) body) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: C.bg,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (c) => StatefulBuilder(
          builder: (c, set) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .82),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text(title, style: const TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
                    IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted)),
                  ]),
                  const SizedBox(height: 6),
                  Flexible(child: body(c, set)),
                ]),
              ),
            ),
          ),
        ),
      );

  void _paletteSheet() {
    _sheet('🎨 كل الألوان', (c, set) => SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final g in DData.palette) ...[
              Padding(padding: const EdgeInsets.only(top: 8, bottom: 6), child: Text(g[0], style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted))),
              GridView.count(
                crossAxisCount: 8,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 7,
                crossAxisSpacing: 7,
                children: [
                  for (final col in (g[1] as List).cast<String>())
                    GestureDetector(
                      onTap: () {
                        Navigator.pop(c);
                        _setColor(col);
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: hx(col),
                          border: Border.all(color: const Color(0x1F000000)),
                          boxShadow: col == color ? const [BoxShadow(color: C.bg, spreadRadius: 3), BoxShadow(color: C.brand, spreadRadius: 5)] : null,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ]),
        ));
  }

  Widget _grid(List<Widget> items) => GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: .86,
        children: items,
      );

  Widget _pageBtn(Widget art, String label, VoidCallback onTap) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            child: Column(children: [
              Expanded(child: Center(child: art)),
              const SizedBox(height: 4),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );

  Widget _bigBtn(String e, String t, VoidCallback onTap) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
            child: Column(children: [Text(e, style: const TextStyle(fontSize: 34)), const SizedBox(height: 4), Text(t, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))]),
          ),
        ),
      );

  Widget _abcBtn(String t, VoidCallback onTap, {bool wide = false}) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minWidth: wide ? 70 : 46),
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            child: Text(t, style: TextStyle(fontSize: wide ? 17 : 22, fontWeight: FontWeight.w700)),
          ),
        ),
      );

  void _pageSheet(String t0) {
    var tab = t0;
    _sheet('📄 ورقة جديدة', (c, set) {
      Widget body;
      void go(VoidCallback f) {
        Navigator.pop(c);
        f();
      }

      if (tab == 'fam') {
        body = Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: _grid([
              for (final id in s.live())
                _pageBtn(Av(id, size: 64), s.nm(id), () => go(() async {
                      toast(context, 'نجهّز الصفحة…', ms: 1200);
                      final l = await _famLines(id);
                      if (l != null) _startPage(DOp('pg', k: 'av:$id'), lines: l);
                    })),
            ]),
          ),
          const Padding(padding: EdgeInsets.only(top: 8), child: Text('شخصية أي واحد من العائلة تصير صفحة تلوين 🖍️', style: TextStyle(fontSize: 13, color: C.muted))),
        ]);
      } else if (tab == 'photo') {
        body = SingleChildScrollView(
          child: Column(children: [
            const SizedBox(height: 8),
            const Text('📷', style: TextStyle(fontSize: 52)),
            const Text('صوّر أي شي وتصير صفحة تلوين', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const Text('وجهك، لعبتك، قطوتك… وبعدين لوّنها', style: TextStyle(fontSize: 13, color: C.muted)),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: Btn('🖍️ صفحة تلوين من صورة', onTap: () => go(() => _photoPage(true)))),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: Btn('🖌️ ارسم على الصورة نفسها', line: true, onTap: () => go(() => _photoPage(false)))),
            const SizedBox(height: 6),
            const Text('شنب، نظارة، تاج… على صورة أخوك 😄', style: TextStyle(fontSize: 13, color: C.muted)),
          ]),
        );
      } else if (tab == 'bg') {
        body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final bc in DData.bgs)
              GestureDetector(
                onTap: () => go(() {
                  if (bc != E.bg()) {
                    E.ops.add(DOp('bg', c: bc));
                    _lvSend({'k': 'op', 'o': {'t': 'bg', 'c': bc}});
                    _redraw();
                    _changed();
                  }
                }),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hx(bc),
                    border: Border.all(color: const Color(0x1F000000)),
                    boxShadow: bc == E.bg() ? const [BoxShadow(color: C.bg, spreadRadius: 3), BoxShadow(color: C.brand, spreadRadius: 5)] : null,
                  ),
                ),
              ),
          ]),
          const Padding(padding: EdgeInsets.only(top: 10), child: Text('لون الورقة يتغيّر ورسمتك تبقى فوقه', style: TextStyle(fontSize: 13, color: C.muted))),
        ]);
      } else if (tab == 'learn') {
        body = Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: _grid([
              for (var i = 0; i < DData.lessons.length; i++)
                _pageBtn(
                  CustomPaint(size: const Size(80, 80), painter: _Thumb([for (final st in (DData.lessons[i]['s'] as List)) ...(st as List).cast<String>()], lesson: true)),
                  '${DData.lessons[i]['e']} ${DData.lessons[i]['n']}',
                  () => go(() => _startLesson(i)),
                ),
            ]),
          ),
          const Padding(padding: EdgeInsets.only(top: 8), child: Text('نرسمها مع بعض خطوة خطوة 👣', style: TextStyle(fontSize: 13, color: C.muted))),
        ]);
      } else if (tab == 'abc') {
        Widget lbl(String t) => Padding(padding: const EdgeInsets.only(top: 10, bottom: 6), child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted)));
        body = SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            lbl('✍️ الأسماء'),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final id in s.live()) _abcBtn(s.nm(id), () => go(() => _startTrace(s.nm(id))), wide: true)]),
            lbl('الحروف'),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final l in DData.letters) _abcBtn(l, () => go(() => _startTrace(l)))]),
            lbl('الأرقام'),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final l in DData.digits) _abcBtn(l, () => go(() => _startTrace(l)))]),
          ]),
        );
      } else {
        body = _grid([
          for (final k in DData.order.where((k) => DData.pages[k]['c'] == tab))
            _pageBtn(CustomPaint(size: const Size(80, 80), painter: _Thumb((DData.pages[k]['p'] as List).cast<String>())), DData.pages[k]['n'], () => go(() {
                  _startPage(DOp('pg', k: k));
                  _Snd.pop(700);
                })),
        ]);
      }
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final ct in kCats)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: ChoiceChip(
                  label: Text(ct[1]),
                  selected: tab == ct[0],
                  onSelected: (_) => set(() => tab = ct[0]),
                  showCheckmark: false,
                  selectedColor: C.brandSoft,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: tab == ct[0] ? C.brand : C.line),
                  shape: const StadiumBorder(),
                  labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: C.ink),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Flexible(child: body),
      ]);
    });
  }

  void _moreSheet() {
    Widget item(String e, String t, String sub, VoidCallback onTap, {bool on = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: on ? C.brandSoft : Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Text(e, style: const TextStyle(fontSize: 28)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      Text(sub, style: const TextStyle(fontSize: 13, color: C.muted)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        );
    _sheet('✨ المزيد', (c, set) {
      void go(VoidCallback f) {
        Navigator.pop(c);
        f();
      }

      return SingleChildScrollView(
        child: Column(children: [
          item('🎞️', 'حرّك رسمتك', 'لقطات ورا بعض تصير رسمة تتحرك', () => go(() {
                setState(() => frames ??= []);
                toast(context, '🎞️ ارسم وخذ لقطة، وبعدين غيّر شي وخذ لقطة ثانية');
              })),
          item('🤝', 'خلّهم يكمّلونها', cm ? 'شغّال ✓' : 'ترسل نص رسمة والباقين يكمّلونها', () => go(() {
                setState(() => cm = !cm);
                toast(context, cm ? '🤝 بعد الإرسال يقدرون يكمّلونها' : 'رجعت رسمة عادية');
              }), on: cm),
          item('👥', 'ارسم مع أحد الحين', lvRoom != null ? 'شغّال ✓' : 'نفس الورقة، كل واحد من جهازه', () => go(_liveStart), on: lvRoom != null),
          item('👣', 'تعلّم ترسم', 'قطة، بيت، فراشة… خطوة خطوة', () => go(() => _pageSheet('learn'))),
          item('✏️', 'تتبّع الحروف', 'الحروف والأرقام واسمك', () => go(() => _pageSheet('abc'))),
          item('📷', 'ارسم على صورة', 'شنب ونظارة على صورة 😄', () => go(() => _pageSheet('photo'))),
        ]),
      );
    });
  }

  void _draftSheet() {
    _sheet('💾 رسوماتي', (c, set) {
      final a = _drafts();
      if (a.isEmpty) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('💾', style: TextStyle(fontSize: 46)),
            Text('ما فيه رسومات محفوظة', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text('إذا طلعت قبل ما ترسل، رسمتك تنحفظ هنا.', style: TextStyle(fontSize: 13, color: C.muted)),
          ]),
        );
      }
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('الرسومات اللي ما خلصت تنحفظ هنا لحالها. اختر وحدة وكمّلها.', style: TextStyle(fontSize: 13, color: C.muted)),
        const SizedBox(height: 10),
        Flexible(
          child: GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: .75,
            children: [
              for (final d in a)
                Stack(children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: () async {
                        Navigator.pop(c);
                        if (E.hasInk && draftId != d['id']) await _autoSave();
                        _loadDraft(d);
                      },
                      child: Container(
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 12, offset: Offset(0, 4))]),
                        clipBehavior: Clip.antiAlias,
                        child: Image.memory(base64.decode(d['thumb']), fit: BoxFit.cover),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    left: 4,
                    child: GestureDetector(
                      onTap: () async {
                        if (!await _ask('تحذف هالرسمة؟', 'احذف')) return;
                        await _dropDraft(d['id']);
                        set(() {});
                      },
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xB31B2333)),
                        child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                      ),
                    ),
                  ),
                ]),
            ],
          ),
        ),
      ]);
    });
  }
}

/* ---------- الرسّامين ---------- */
class _Painter extends CustomPainter {
  final _DrawState st;
  _Painter(this.st, Listenable rep) : super(repaint: rep);
  @override
  void paint(Canvas canvas, Size size) {
    final E = st.E;
    if (E.W < 4) return;
    canvas.save();
    canvas.scale(size.width / E.W, size.height / E.H);
    final v = E.view ?? E.img;
    if (v != null) {
      canvas.drawImage(v, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
    } else {
      E.clear(canvas);
    }
    final o = st.cur;
    if (o != null) {
      if (o.t == 's') {
        E.paintOp(canvas, o, from: E.view != null ? E.bakedTo : 0);
      } else {
        E.shape(canvas, o);
      }
      E.drawLines(canvas);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Painter old) => true;
}

class _Guides extends CustomPainter {
  final int m;
  _Guides(this.m);
  @override
  void paint(Canvas c, Size s) {
    final pa = Paint()
      ..color = const Color(0x806E3FD9)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    void dl(Offset a, Offset b) {
      final p = dashPath(Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy), dashArray: CircularIntervalList<double>([6, 6]));
      c.drawPath(p, pa);
    }

    final cx = s.width / 2, cy = s.height / 2;
    if (m >= 2) dl(Offset(cx, 0), Offset(cx, s.height));
    if (m >= 4) dl(Offset(0, cy), Offset(s.width, cy));
    if (m == 8) {
      dl(Offset(cx - s.height / 2, 0), Offset(cx + s.height / 2, s.height));
      dl(Offset(cx + s.height / 2, 0), Offset(cx - s.height / 2, s.height));
    }
  }

  @override
  bool shouldRepaint(covariant _Guides o) => o.m != m;
}

/// الدرس: الخطوات اللي خلصت باهتة، والحالية منقّطة (viewBox -4 -4 108 108)
class _LessonP extends CustomPainter {
  final Map L;
  _LessonP(this.L);
  @override
  void paint(Canvas c, Size s) {
    final l = DData.lessons[L['i']] as Map, steps = l['s'] as List, st = L['s'] as int;
    final k = min(s.width, s.height) / 108;
    c.save();
    c.translate((s.width - 108 * k) / 2 + 4 * k, (s.height - 108 * k) / 2 + 4 * k);
    c.scale(k, k);
    final done = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0x387864C8);
    final now = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF7C4DFF);
    for (var i = 0; i < st && i < steps.length; i++) {
      for (final d in (steps[i] as List)) {
        c.drawPath(DData.path(d), done);
      }
    }
    if (st < steps.length) {
      for (final d in (steps[st] as List)) {
        c.drawPath(dashPath(DData.path(d), dashArray: CircularIntervalList<double>([3, 3])), now);
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _LessonP o) => true;
}

class _Thumb extends CustomPainter {
  final List<String> paths;
  final bool lesson;
  _Thumb(this.paths, {this.lesson = false});
  @override
  void paint(Canvas c, Size s) {
    final vb = lesson ? 108.0 : 100.0, k = min(s.width, s.height) / vb;
    c.save();
    c.translate(lesson ? 4 * k : 0, lesson ? 4 * k : 0);
    c.scale(k, k);
    final pa = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = C.ink;
    for (final d in paths) {
      c.drawPath(DData.path(d), pa);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _Thumb o) => false;
}
