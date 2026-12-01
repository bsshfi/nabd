import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/push.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/av.dart';
import '../widgets/icons.dart';
import 'chat.dart';

/* نبض — النبضة 💓 (نفس الويب): شاشة كاملة عند الطفل، وبطاقة متابعة عند الأب */

/// صوت نبضة قلب (دقتين خفيفة) نولّده بالكود
Uint8List _beatWav() {
  const sr = 22050, n = sr * 7 ~/ 10;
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
  for (var i = 0; i < n; i++) {
    final t = i / sr;
    var v = 0.0;
    for (final (st, g) in [(0.0, 1.0), (0.24, .75)]) {
      final u = t - st;
      if (u >= 0 && u < .2) v += sin(2 * pi * (70 - 25 * u / .2) * u) * exp(-u * 22) * g;
    }
    b.setInt16(44 + i * 2, (v * .7 * 32767).round().clamp(-32767, 32767), Endian.little);
  }
  return b.buffer.asUint8List();
}

class NudgeIn extends StatefulWidget {
  final Map<String, dynamic> d;
  const NudgeIn(this.d, {super.key});

  /// نعرضها فوق أي شاشة
  static bool _open = false;
  static String? openId;
  static void show(BuildContext context, Map<String, dynamic> d) {
    if (_open && openId == '${d['id']}') return;
    if (_open) Navigator.of(context).pop();
    _open = true;
    openId = '${d['id']}';
    Navigator.of(context).push(PageRouteBuilder(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => NudgeIn(d),
      transitionsBuilder: (_, a, __, ch) => FadeTransition(opacity: a, child: ch),
    )).then((_) {
      _open = false;
      openId = null;
    });
  }

  @override
  State<NudgeIn> createState() => _NudgeInState();
}

class _NudgeInState extends State<NudgeIn> with SingleTickerProviderStateMixin {
  S get s => S.I;
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();
  final _pl = AudioPlayer();
  Timer? _beat;
  int _k = 0;
  Map<String, dynamic>? lastV;
  bool _seen = false;
  String get from => '${widget.d['f']}';
  String get to => '${widget.d['to']}';
  String get chat => S.pairId(from, to);

  @override
  void initState() {
    super.initState();
    s.onNudgeState = _state;
    final wav = _beatWav();
    void beat() {
      if (_k++ >= 40) return _stopBeat();
      HapticFeedback.heavyImpact();
      Timer(const Duration(milliseconds: 240), HapticFeedback.mediumImpact);
      _pl.play(BytesSource(wav, mimeType: 'audio/wav')).catchError((_) {});
    }

    beat();
    _beat = Timer.periodic(const Duration(milliseconds: 1300), (_) => beat());
    Store.chat(chat).then((ms) {
      final v = ms.where((m) => m['s'] == from && m['k'] == 'voice' && Store.mediaFile(m['id']).existsSync()).toList();
      if (v.isNotEmpty && DateTime.now().millisecondsSinceEpoch - (v.last['t'] as num) < 30 * 60000 && mounted) setState(() => lastV = v.last);
    });
  }

  void _state(Map<String, dynamic> d) {
    if ('${d['id']}' != '${widget.d['id']}' || d['state'] != 'stopped' || !mounted) return;
    _stopBeat();
    toast(context, '${s.nm(from)} ${s.fem(from) ? 'وقّفت' : 'وقّف'} النبضة');
    Navigator.of(context).maybePop();
  }

  void _stopBeat() {
    _beat?.cancel();
    _beat = null;
    _a.stop();
  }

  void _markSeen() {
    if (_seen) return;
    _seen = true;
    s.nudgeSeen('${widget.d['id']}');
    Push.cancelNudge('${widget.d['id']}');
  }

  @override
  void dispose() {
    _markSeen();
    _stopBeat();
    _a.dispose();
    _pl.dispose();
    if (s.onNudgeState == _state) s.onNudgeState = null;
    super.dispose();
  }

  Future<void> _reply(String mode) async {
    _markSeen();
    final nav = Navigator.of(context);
    if (s.me != to) await s.setMe(to);
    nav.pop();
    nav.push(MaterialPageRoute(builder: (_) => ChatScreen(chat: chat, mode: mode == 'text' ? null : mode)));
  }

  @override
  Widget build(BuildContext context) {
    final f = s.fem(from), many = s.devMembers.length > 1 && s.me != to;
    const ink2 = Color(0xFFD8DEFA);
    Widget rb(Widget ic, String t, String mode) => Expanded(
          child: Material(
            color: Colors.white.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _reply(mode),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Column(children: [ic, const SizedBox(height: 6), Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15))]),
              ),
            ),
          ),
        );
    return PopScope(
      onPopInvokedWithResult: (_, __) => _markSeen(),
      child: Scaffold(
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2B1D5C), Color(0xFF4A2A8F), Color(0xFFB4513A)])),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: const [
                  LineIcon('pulse', color: Color(0xFFF9A66C), size: 18, stroke: 2.4),
                  SizedBox(width: 6),
                  Text('نبضة من نبض', style: TextStyle(color: ink2, fontSize: 14)),
                ]),
                const Spacer(),
                SizedBox(
                  width: 260,
                  height: 260,
                  child: AnimatedBuilder(
                    animation: _a,
                    builder: (_, __) => Stack(alignment: Alignment.center, children: [
                      for (final off in [0.0, .5])
                        Builder(builder: (_) {
                          final t = (_a.value + off) % 1;
                          return Container(
                            width: 140 + 120 * t,
                            height: 140 + 120 * t,
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFF9A66C).withValues(alpha: (1 - t) * .7), width: 3)),
                          );
                        }),
                      Transform.scale(
                        scale: 1 + .06 * sin(_a.value * 2 * pi) * (_beat != null ? 1 : 0),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                          child: Av(from, size: 120),
                        ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '${s.nm(from)} ${many ? '${f ? 'تنادي ' : 'ينادي '}${s.nm(to)}' : (f ? 'تناديك' : 'يناديك')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'Baloo', fontSize: 38, fontWeight: FontWeight.w800, color: Colors.white, height: 1.25),
                ),
                const SizedBox(height: 6),
                Text('${f ? 'تنتظر' : 'ينتظر'} ردّك', style: const TextStyle(color: ink2, fontSize: 16)),
                if (lastV != null) ...[
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.brand, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                    onPressed: () {
                      _stopBeat();
                      _markSeen();
                      _pl.play(DeviceFileSource(Store.mediaFile(lastV!['id']).path));
                    },
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text('اسمع الرسالة · ${fmtDurS(((lastV!['dur'] as num?) ?? 0).toDouble())}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
                const Spacer(),
                Text('رد على ${s.nm(from)}', style: const TextStyle(color: ink2, fontSize: 14)),
                const SizedBox(height: 10),
                Row(children: [
                  rb(const LineIcon('mic', color: Colors.white, size: 28, stroke: 2), 'صوت', 'voice'),
                  const SizedBox(width: 8),
                  rb(const Icon(Icons.chat_bubble_outline_rounded, color: Colors.white, size: 28), 'كتابة', 'text'),
                  const SizedBox(width: 8),
                  rb(const LineIcon('cam', color: Colors.white, size: 28, stroke: 2), 'صورة', 'photo'),
                  const SizedBox(width: 8),
                  rb(const LineIcon('pen', color: Colors.white, size: 28, stroke: 2), 'رسم', 'draw'),
                ]),
                TextButton(
                  onPressed: () {
                    _markSeen();
                    Navigator.of(context).pop();
                  },
                  child: const Padding(padding: EdgeInsets.all(6), child: Text('بعدين', style: TextStyle(color: Color(0xFFFFD9C2), fontSize: 15))),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

String fmtDurS(double s) => '${s ~/ 60}:${(s.floor() % 60).toString().padLeft(2, '0')}';

/// بطاقة «أرسلت نبضة» عند الأب داخل المحادثة
class NudgeCard extends StatelessWidget {
  final String to;
  const NudgeCard(this.to, {super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.I, n = s.lastNudge(to);
    if (n == null) return const SizedBox.shrink();
    final st = n['state'], done = st == 'seen', exp = st == 'expired', f = s.fem(to), nn = min(((n['n'] as num?) ?? 1).toInt(), 3);
    final txt = done
        ? '✓ ${f ? 'شافتها' : 'شافها'} وفتح${f ? 'ت' : ''} نبض'
        : exp
            ? '${f ? 'ما فتحت' : 'ما فتح'} بعد، جرّب مرة ثانية بعدين'
            : st == 'delivered'
                ? '${f ? 'وصلت لجهازها' : 'وصلت لجهازه'} · بانتظار ما ${f ? 'تفتح' : 'يفتح'}…'
                : 'نرسلها…';
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: C.orangeSoft, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0x33F07A2B))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 40, height: 40, decoration: const BoxDecoration(color: C.orange, shape: BoxShape.circle), child: const Center(child: LineIcon('pulse', color: Colors.white, size: 22, stroke: 2.2))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('أرسلت نبضة لـ${s.nm(to)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              Text('${fmtTime((n['at'] as num).toInt())}${done || exp ? '' : ' · تتكرر كل دقيقة'}', style: const TextStyle(fontSize: 12, color: C.muted)),
            ]),
          ),
          if (!done && !exp)
            TextButton(
              onPressed: () => s.stopNudge('${n['id']}').catchError((_) {
                if (context.mounted) toast(context, 'ما قدرنا نوقفها، تأكد من النت');
              }),
              child: const Text('إيقاف', style: TextStyle(color: Color(0xFFB4513A), fontWeight: FontWeight.w700)),
            ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          for (var i = 1; i <= 3; i++)
            Container(width: 26, height: 6, margin: const EdgeInsetsDirectional.only(end: 4), decoration: BoxDecoration(color: i <= nn ? C.orange : const Color(0x33F07A2B), borderRadius: BorderRadius.circular(9))),
          const SizedBox(width: 6),
          Text('${arNum(nn)} من ٣', style: const TextStyle(fontSize: 12, color: C.muted)),
        ]),
        const SizedBox(height: 6),
        Text(txt, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}
