import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/state.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/av.dart';

/* نبض — ↪️ إعادة إرسال (نفس الويب 4.2.5): رسالة أو صوت أو صورة أو رسمة لمحادثة ثانية أو أكثر */

bool canForward(Map<String, dynamic>? m) {
  if (m == null || m['sched'] != null) return false;
  final k = m['k'];
  if (k == 'text') return m['lv'] == null && ((m['text'] as String?) ?? '').isNotEmpty;
  return (k == 'voice' || k == 'photo' || k == 'draw' || k == 'sticker') && Store.mediaFile(m['id']).existsSync();
}

String _dur(num s) => '${s ~/ 60}:${(s.floor() % 60).toString().padLeft(2, '0')}';

Future<void> forwardSheet(BuildContext context, Map<String, dynamic> m) async {
  final s = S.I;
  if (!canForward(m)) {
    toast(context, 'ما يمديك تعيد إرسال هذي');
    return;
  }
  final list = s.chatsFor(s.me).where((c) => c != m['chat']).toList();
  if (list.isEmpty) {
    toast(context, 'ما فيه محادثة ثانية');
    return;
  }
  final pick = <String>[];
  final k = m['k'] as String;
  final f = Store.mediaFile(m['id']);
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .85),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Expanded(child: Text('↪️ إعادة إرسال', style: TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
                IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded, color: C.muted)),
              ]),
              Text(m['s'] == s.me ? 'رسالتك' : 'من ${s.nm(m['fw'] ?? m['s'])}', style: const TextStyle(fontSize: 13, color: C.muted)),
              const SizedBox(height: 6),
              // معاينة
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
                child: Row(children: [
                  if (k == 'voice')
                    const Text('🎤', style: TextStyle(fontSize: 26))
                  else if (k != 'text')
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(f, width: 56, height: 56, fit: BoxFit.cover, alignment: ((m['fr'] as num?) ?? 0) > 1 ? Alignment.centerLeft : Alignment.center),
                    ),
                  if (k != 'text') const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      k == 'text'
                          ? (() {
                              final t = m['text'] as String;
                              return t.length > 140 ? '${t.substring(0, 140)}…' : t;
                            })()
                          : k == 'voice'
                              ? 'رسالة صوتية · ${_dur((m['dur'] as num?) ?? 0)}'
                              : k == 'draw'
                                  ? (((m['fr'] as num?) ?? 0) > 1 ? '🎞️ رسمة متحركة' : '🎨 رسمة')
                                  : k == 'sticker'
                                      ? '🧸 ملصق'
                                      : '📷 صورة',
                      style: const TextStyle(fontSize: 15, height: 1.45),
                    ),
                  ),
                ]),
              ),
              const Padding(padding: EdgeInsets.only(top: 14, bottom: 6), child: Text('لمين؟', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.muted))),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final ch in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Material(
                        color: pick.contains(ch) ? C.brandSoft : Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: pick.contains(ch) ? C.brand : C.line, width: 1.5)),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => set(() => pick.contains(ch) ? pick.remove(ch) : pick.add(ch)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            child: Row(children: [
                              ch == 'g'
                                  ? Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(13)),
                                      child: const Center(child: I3('house', size: 28)),
                                    )
                                  : Av(s.otherOf(ch) ?? '', size: 40),
                              const SizedBox(width: 12),
                              Expanded(child: Text(s.chatTitle(ch), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(shape: BoxShape.circle, color: pick.contains(ch) ? C.brand : Colors.transparent, border: Border.all(color: pick.contains(ch) ? C.brand : C.line, width: 2)),
                                child: pick.contains(ch) ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              Opacity(
                opacity: pick.isEmpty ? .5 : 1,
                child: Btn(pick.length > 1 ? '↪️ أرسل لـ ${arNum(pick.length)}' : '↪️ أرسل', onTap: pick.isEmpty ? null : () => Navigator.pop(c, true)),
              ),
            ]),
          ),
        ),
      ),
    ),
  );
  if (done != true || pick.isEmpty) return;
  final extra = <String, dynamic>{'fw': m['fw'] ?? m['s']};
  if (k != 'text') {
    for (final x in ['dur', 'wf', 'w', 'h', 'fr']) {
      if (m[x] != null) extra[x] = m[x];
    }
  }
  final bytes = k == 'text' ? null : await f.readAsBytes();
  for (final ch in pick) {
    s.send(ch, k, text: k == 'text' ? m['text'] as String : null, bytes: bytes, mime: k == 'text' ? null : (m['mime'] as String?), extra: Map.of(extra));
  }
  HapticFeedback.lightImpact();
  if (context.mounted) toast(context, '↪️ انرسلت لـ ${pick.map(s.chatTitle).join('، ')}', ms: 3000);
}
