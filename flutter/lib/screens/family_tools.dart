import 'dart:math' hide e;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ev.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/av.dart';

/* نبض — 🛒 نبي من البقالة · ✅ مهامي · 🎁 المكافآت (نفس buyScreen / tasksScreen / rewardsScreen في الويب) */

S get _s => S.I;

/// أساس الصفحات الثلاث: تتحدّث لحالها مع كل مزامنة
abstract class _EvPage<T extends StatefulWidget> extends State<T> {
  Ev? e;
  int _tick = -1;

  @override
  void initState() {
    super.initState();
    _s.addListener(_maybe);
    load();
  }

  @override
  void dispose() {
    _s.removeListener(_maybe);
    super.dispose();
  }

  void _maybe() {
    if (_s.tick != _tick) load();
  }

  Future<void> load() async {
    _tick = _s.tick;
    final x = await evState();
    if (mounted) setState(() => e = x);
  }

  Future<void> ev(Map<String, dynamic> x) async {
    await sendEv(x);
    await load();
  }

  Widget page(String title, List<Widget> children) => Scaffold(
        backgroundColor: C.bg,
        appBar: AppBar(backgroundColor: C.bg, surfaceTintColor: Colors.transparent, title: Text(title, style: const TextStyle(fontFamily: 'Baloo', fontSize: 24, fontWeight: FontWeight.w800))),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: RefreshIndicator(
            onRefresh: () async {
              _s.syncNow();
              await load();
            },
            child: ListView(padding: EdgeInsets.fromLTRB(16 + wideGap(context), 0, 16 + wideGap(context), 40), children: children),
          ),
        ),
      );
}

Widget _label(String t) => Padding(padding: const EdgeInsets.fromLTRB(6, 16, 6, 8), child: Text(t, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.muted)));

Widget _card(List<Widget> c, {EdgeInsets p = const EdgeInsets.all(12), Color? color, Color? border}) => Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: p,
      decoration: BoxDecoration(color: color ?? Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: border ?? C.line, width: border != null ? 1.5 : 1), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 14, offset: Offset(0, 5))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: c),
    );

Widget _empty(String e, String t, [String? sub]) => _card([
      Text(e, textAlign: TextAlign.center, style: const TextStyle(fontSize: 44)),
      const SizedBox(height: 4),
      Text(t, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      if (sub != null) Text(sub, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: C.muted)),
    ], p: const EdgeInsets.symmetric(vertical: 26, horizontal: 16));

Widget _quick(List<String> qs, ValueChanged<String> f) => Wrap(spacing: 6, runSpacing: 6, children: [
      for (final q in qs)
        InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => f(q),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(99), border: Border.all(color: C.line)),
            child: Text(q, style: const TextStyle(fontSize: 13.5)),
          ),
        ),
    ]);

InputDecoration _dec(String h) => InputDecoration(
      hintText: h,
      counterText: '',
      isDense: true,
      filled: true,
      fillColor: C.bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0x223C2882), width: 1.5)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.brand, width: 2)),
    );

Widget _round(String t, Color bg, Color fg, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: 40, height: 40, child: Center(child: Text(t, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: fg))))),
      ),
    );

Widget _okBtn(VoidCallback f) => _round('✓', const Color(0xFFE3F5E9), C.ok, f);
Widget _noBtn(VoidCallback f) => _round('✕', const Color(0xFFFBE9E7), C.danger, f);
Widget _delBtn(VoidCallback f) => _round('✕', C.bg, C.muted, f);

Widget _tchip(String t, {bool ok = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: ok ? const Color(0xFFE3F5E9) : C.bg, borderRadius: BorderRadius.circular(99)),
      child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ok ? C.ok : C.muted)),
    );

Future<bool> _confirm(BuildContext context, String t) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(content: Text(t), actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('احذف', style: TextStyle(color: C.danger, fontWeight: FontWeight.w700))),
      ]),
    ) ==
    true;

/* ================= 🛒 نبي من البقالة ================= */
const _buyQ = ['🥛 حليب', '🍞 خبز', '🥚 بيض', '🧃 عصير', '💧 ماء', '🍎 تفاح', '🍌 موز', '🧀 جبن', '🍪 بسكويت', '🍫 شوكولاتة', '🍦 آيسكريم', '🥤 لبن'];

class BuyScreen extends StatefulWidget {
  const BuyScreen({super.key});
  @override
  State<BuyScreen> createState() => _BuyState();
}

class _BuyState extends _EvPage<BuyScreen> {
  final _c = TextEditingController();

  void _add(String n) {
    n = n.trim();
    if (n.isEmpty) return;
    ev({'t': 'buy', 'a': 'add', 'id': evId(), 'name': n.length > 60 ? n.substring(0, 60) : n});
    _c.clear();
    HapticFeedback.lightImpact();
    toast(context, _s.isParent(_s.me) ? 'انضاف للقائمة ✓' : 'وصل طلبك لبابا وماما 👍');
  }

  @override
  Widget build(BuildContext context) {
    final p = _s.isParent(_s.me), me = _s.me;
    final all = e?.buy ?? [];
    final req = all.where((b) => b['st'] == 'req').toList(), ok = all.where((b) => b['st'] == 'ok').toList(), got = all.where((b) => b['st'] == 'got').toList();
    final no = all.where((b) => b['st'] == 'no' && (p || b['by'] == me)).toList();
    Widget who(Map b) => Row(children: [Av(b['by'], size: 22), const SizedBox(width: 5), Flexible(child: Text('${_s.nm(b['by'])} · ${whenAgo(b['t'] as int)}', style: const TextStyle(fontSize: 12, color: C.muted)))]);
    Widget del(Map b) => p || b['by'] == me ? _delBtn(() => ev({'t': 'buy', 'a': 'del', 'id': b['id'], 'name': b['name']})) : const SizedBox();
    Widget item(Map b, List<Widget> lead, List<Widget> trail, {bool dim = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Opacity(
            opacity: dim ? .55 : 1,
            child: Row(children: [
              ...lead,
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${b['name']}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, decoration: b['st'] == 'got' ? TextDecoration.lineThrough : null)), const SizedBox(height: 2), who(b)])),
              ...trail,
            ]),
          ),
        );
    Widget chk(Map b, bool on) => Padding(
          padding: const EdgeInsets.only(left: 10),
          child: InkWell(
            onTap: p && !on
                ? () {
                    HapticFeedback.selectionClick();
                    ev({'t': 'buy', 'a': 'got', 'id': b['id'], 'name': b['name'], 'by': b['by']});
                  }
                : null,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: on ? C.ok : Colors.white, borderRadius: BorderRadius.circular(9), border: Border.all(color: on ? C.ok : const Color(0x553C2882), width: 2)),
              child: on ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
            ),
          ),
        );
    return page('🛒 نبي من البقالة', [
      Text('${p ? 'العيال يطلبون من البقالة وأنت توافق أو ترفض. اللي توافق عليه ينضاف للقائمة، ولما تجيبه حط عليه ✓.' : 'اكتب وش تبي من البقالة، ولما يوافق بابا أو ماما ينضاف للقائمة.'} كل شي يختفي بعد يوم.',
          style: const TextStyle(fontSize: 13.5, color: C.muted, height: 1.6)),
      const SizedBox(height: 10),
      _card([
        Row(children: [
          Expanded(child: TextField(controller: _c, maxLength: 60, textInputAction: TextInputAction.send, onSubmitted: _add, decoration: _dec('وش ${_s.fem(me) ? 'تبين' : 'تبي'}؟ مثلاً: حليب'))),
          const SizedBox(width: 8),
          SizedBox(width: 78, child: Btn(p ? 'أضف' : 'اطلب', small: true, onTap: () => _add(_c.text))),
        ]),
        const SizedBox(height: 10),
        _quick(_buyQ, _add),
      ]),
      if (e == null) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: C.brand))),
      if (e != null) ...[
        if (req.isNotEmpty) ...[
          _label('⏳ ${p ? 'تنتظر موافقتك' : 'تنتظر الموافقة'}'),
          _card([
            for (final b in req)
              item(b, [], p ? [_okBtn(() => ev({'t': 'buy', 'a': 'ok', 'id': b['id'], 'name': b['name'], 'by': b['by']})), _noBtn(() => ev({'t': 'buy', 'a': 'no', 'id': b['id'], 'name': b['name'], 'by': b['by']}))] : [del(b)]),
          ]),
        ],
        _label('🛒 القائمة'),
        ok.isEmpty ? _card([const Text('القائمة فاضية', textAlign: TextAlign.center, style: TextStyle(color: C.muted))], p: const EdgeInsets.all(16)) : _card([for (final b in ok) item(b, [chk(b, false)], [del(b)])]),
        if (got.isNotEmpty) ...[_label('✅ انجابت'), _card([for (final b in got) item(b, [chk(b, true)], [], dim: true)])],
        if (no.isNotEmpty) ...[_label('ما انوافق عليها'), _card([for (final b in no) item(b, [], [del(b)], dim: true)])],
      ],
    ]);
  }
}

/* ================= ✅ مهامي ================= */
const _taskQ = ['🧹 نظّفوا الغرفة', '📚 ذاكروا', '✏️ حلّوا الواجب', '🕌 صلّوا', '🛏️ رتّبوا السرير', '🧸 رتّبوا الألعاب', '📖 اقرأوا قصة', '🦷 فرّشوا أسنانكم'];

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksState();
}

class _TasksState extends _EvPage<TasksScreen> {
  final _c = TextEditingController();
  late List<String> to = _s.live().where((id) => !_s.isParent(id)).toList();
  int stars = 1;

  @override
  Future<void> load() async {
    await super.load();
    if (_s.isParent(_s.me) || e == null) return;
    // احتفال للطفل أول ما تتأكّد مهمته
    for (final k in e!.tasks) {
      if ((k['ok'] as Map)[_s.me] == null) continue;
      final key = 'tcel:${_s.me}:${k['id']}';
      if (Store.get(key) == true) continue;
      await Store.set(key, true);
      if (mounted) starBurst(context, '⭐ +${k['st']} — ${k['text']}');
      break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _s.isParent(_s.me), me = _s.me;
    final kids = _s.live().where((id) => !_s.isParent(id)).toList();
    final list = (e?.tasks ?? []).where((k) => p || (k['to'] as List).contains(me)).toList();
    Widget starsTxt(int n) => Text('⭐' * n, style: const TextStyle(fontSize: 15));
    return page('✅ مهامي', [
      if (p)
        _card([
          const Text('مهمة جديدة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          _quick(_taskQ, (q) => setState(() => _c.text = q)),
          const SizedBox(height: 10),
          TextField(controller: _c, maxLength: 80, decoration: _dec('أو اكتب مهمة من عندك')),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final id in kids)
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => setState(() => to.contains(id) ? to.remove(id) : to.add(id)),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
                  decoration: BoxDecoration(color: to.contains(id) ? C.brandSoft : Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: to.contains(id) ? C.brand : C.line, width: 1.5)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [Av(id, size: 30), const SizedBox(width: 6), Text(_s.nm(id), style: TextStyle(fontWeight: FontWeight.w600, color: to.contains(id) ? C.brand : C.muted)), const SizedBox(width: 8)]),
                ),
              ),
          ]),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              for (final n in [1, 2, 3])
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => stars = n),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(color: stars == n ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(11), boxShadow: stars == n ? const [BoxShadow(color: C.shadow, blurRadius: 8)] : null),
                      child: Text('⭐' * n, textAlign: TextAlign.center),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          Btn('أرسل المهمة', onTap: () {
            final t = _c.text.trim();
            if (t.isEmpty) {
              toast(context, 'اختر مهمة أو اكتبها');
              return;
            }
            if (to.isEmpty) {
              toast(context, 'اختر مين يسويها');
              return;
            }
            ev({'t': 'task', 'a': 'new', 'id': evId(), 'text': t.length > 80 ? t.substring(0, 80) : t, 'to': [...to], 'st': stars});
            _c.clear();
            FocusScope.of(context).unfocus();
            toast(context, 'انرسلت المهمة 📌');
          }),
        ])
      else
        const Padding(padding: EdgeInsets.fromLTRB(2, 0, 2, 8), child: Text('خلّص مهامك واضغط «خلّصت»، ولما يأكّد بابا أو ماما تاخذ نجومك ⭐', style: TextStyle(fontSize: 13.5, color: C.muted, height: 1.6))),
      const SizedBox(height: 4),
      if (e == null)
        const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: C.brand)))
      else if (list.isEmpty)
        _empty(p ? '📌' : '🎉', p ? 'ما فيه مهام اليوم' : 'ما عندك مهام')
      else
        for (final k in list)
          () {
            final st = k['st'] as int, done = k['done'] as Map, ok = k['ok'] as Map;
            if (!p) {
              final mOk = ok[me] != null, mDone = done[me] != null;
              return _card([
                Row(children: [Expanded(child: Text('${k['text']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))), starsTxt(st)]),
                Text('من ${_s.nm(k['by'])} · ${whenAgo(k['t'] as int)}', style: const TextStyle(fontSize: 12.5, color: C.muted)),
                const SizedBox(height: 10),
                if (mOk)
                  Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFFFF6D6), borderRadius: BorderRadius.circular(14)), child: Text('⭐ +$st — أحسنت!', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF8A6100))))
                else if (mDone)
                  Row(children: [
                    Expanded(child: Text('⏳ تنتظر تأكيد ${_s.nm(k['by'])}', style: const TextStyle(color: C.muted, fontWeight: FontWeight.w600))),
                    TextButton(onPressed: () => ev({'t': 'task', 'a': 'undo', 'id': k['id'], 'text': k['text']}), child: const Text('تراجع')),
                  ])
                else
                  Btn('خلّصت ✓', onTap: () {
                    HapticFeedback.mediumImpact();
                    ev({'t': 'task', 'a': 'done', 'id': k['id'], 'text': k['text']});
                    toast(context, 'برافو! وصل لـ${_s.nm(k['by'])} 👏');
                  }),
              ], color: mOk ? const Color(0xFFFFFCF0) : null, border: mOk ? const Color(0xFFF5D76E) : null);
            }
            return _card([
              Row(children: [
                Expanded(child: Text('${k['text']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                starsTxt(st),
                _delBtn(() async {
                  if (await _confirm(context, 'تحذف المهمة؟')) ev({'t': 'task', 'a': 'del', 'id': k['id'], 'text': k['text']});
                }),
              ]),
              const SizedBox(height: 6),
              for (final id in (k['to'] as List).cast<String>())
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Av(id, size: 30),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_s.nm(id))),
                    if (ok[id] != null)
                      _tchip('⭐ +$st', ok: true)
                    else if (done[id] != null)
                      Btn('${_s.fem(id) ? 'خلّصت' : 'خلّص'} — أكّد ⭐', small: true, onTap: () => ev({'t': 'task', 'a': 'ok', 'id': k['id'], 'text': k['text'], 'who': id, 'st': st}))
                    else
                      _tchip('لسى'),
                  ]),
                ),
            ]);
          }(),
    ]);
  }
}

/* ================= 🎁 المكافآت ================= */
const _rwQ = [('🍦', 'آيسكريم', 10), ('📺', 'فيلم مع العائلة', 12), ('🎮', 'ساعة ألعاب', 15), ('🍕', 'بيتزا', 25), ('🏞️', 'طلعة', 30), ('🧸', 'لعبة جديدة', 40)];

class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});
  @override
  State<RewardsScreen> createState() => _RewardsState();
}

class _RewardsState extends _EvPage<RewardsScreen> {
  int bal = 0;
  final kidBal = <String, int>{};
  final _e = TextEditingController(), _n = TextEditingController(), _cst = TextEditingController();

  @override
  Future<void> load() async {
    _tick = _s.tick;
    final b = await starBal(_s.me);
    final kb = <String, int>{};
    if (_s.isParent(_s.me)) {
      for (final id in _s.live().where((id) => !_s.isParent(id))) {
        kb[id] = (await starBal(id)).bal;
      }
    }
    if (!mounted) return;
    setState(() {
      e = b.e;
      bal = b.bal;
      kidBal
        ..clear()
        ..addAll(kb);
    });
  }

  Future<void> _saveRw(void Function(List<Map<String, dynamic>>) f, String ok) async {
    try {
      await _s.saveProfile(() {
        final a = List<Map<String, dynamic>>.from(((_s.prof['rw'] as List?) ?? []).map((x) => Map<String, dynamic>.from(x as Map)));
        f(a);
        _s.prof['rw'] = a;
      });
      if (mounted) toast(context, ok);
      setState(() {});
    } catch (_) {
      await _s.loadFamily().catchError((_) {});
      if (mounted) toast(context, 'ما قدرنا نحفظ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _s.isParent(_s.me), canEdit = p && _s.devTrusted.contains(_s.me), me = _s.me, list = rewardsList();
    final rw = e?.rw ?? [];
    final children = <Widget>[];
    if (e == null) {
      children.add(const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: C.brand))));
    } else if (!p) {
      final mine = rw.where((r) => r['who'] == me).toList(), pend = mine.where((r) => r['st'] == 'req').toList();
      children.add(Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
        decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFFE9A8), Color(0xFFFFD25E)]), borderRadius: BorderRadius.circular(24), boxShadow: const [BoxShadow(color: Color(0x33E0A800), blurRadius: 18, offset: Offset(0, 6))]),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const I3('star', size: 54),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$bal', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, height: 1.1, color: Color(0xFF5C3D00))),
            Text('${bal == 1 ? 'نجمة' : 'نجوم'} عندك هالشهر', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF7A5300))),
          ]),
        ]),
      ));
      if (list.isEmpty) children.add(_empty('🎁', 'لسى ما فيه مكافآت', 'قول لبابا أو ماما يضيفون مكافآت'));
      for (final w in list) {
        final c = (w['c'] as num).toInt(), ok = bal >= c, wait = pend.any((r) => r['n'] == w['n']);
        children.add(_card([
          Row(children: [
            Text('${w['e']}', style: const TextStyle(fontSize: 34)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${w['n']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: min(1.0, bal / c), minHeight: 8, backgroundColor: C.bg, color: ok ? C.ok : const Color(0xFFF5B82E))),
                const SizedBox(height: 4),
                Text(ok ? 'تقدر تاخذها! 🎉' : 'باقي ${c - bal} ⭐', style: const TextStyle(fontSize: 12.5, color: C.muted)),
              ]),
            ),
            const SizedBox(width: 10),
            Column(children: [
              Text('$c ⭐', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              if (wait)
                _tchip('⏳ تنتظر')
              else if (ok)
                SizedBox(
                  width: 78,
                  child: Btn('أبيها!', small: true, onTap: () {
                    HapticFeedback.mediumImpact();
                    ev({'t': 'rw', 'a': 'req', 'id': evId(), 'n': w['n'], 'e': w['e'], 'c': c});
                    toast(context, 'وصل طلبك لبابا وماما 🎁');
                  }),
                ),
            ]),
          ]),
        ], border: ok ? const Color(0xFF8FD3A6) : null));
      }
      final done = mine.where((r) => r['st'] != 'req').toList();
      if (done.isNotEmpty) {
        children.add(_label('هالشهر'));
        for (final r in done) {
          children.add(_card([
            Row(children: [
              Text('${r['e']}', style: const TextStyle(fontSize: 26)),
              const SizedBox(width: 10),
              Expanded(child: Text('${r['n']}')),
              r['st'] == 'ok' ? _tchip('🎉 وافق${_s.fem(r['by']) ? 'ت' : ''} ${_s.nm(r['by'])}', ok: true) : _tchip('⏳ بعدين'),
            ]),
          ]));
        }
      }
    } else {
      final req = rw.where((r) => r['st'] == 'req').toList();
      if (req.isNotEmpty) {
        children.add(_label('⏳ طلبات تنتظرك'));
        for (final r in req) {
          children.add(_card([
            Row(children: [
              Av(r['who'], size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${_s.nm(r['who'])} ${_s.fem(r['who']) ? 'تبي' : 'يبي'} ${r['e']} ${r['n']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${r['c']} ⭐ · ${whenAgo(r['t'] as int)}', style: const TextStyle(fontSize: 12.5, color: C.muted)),
                ]),
              ),
              if (canEdit) ...[
                _okBtn(() {
                  ev({'t': 'rw', 'a': 'ok', 'id': r['id'], 'who': r['who'], 'n': r['n'], 'e': r['e'], 'c': r['c']});
                  toast(context, '🎉 وافقت');
                }),
                _noBtn(() => ev({'t': 'rw', 'a': 'no', 'id': r['id'], 'who': r['who'], 'n': r['n'], 'e': r['e'], 'c': r['c']})),
              ],
            ]),
          ]));
        }
      }
      final kids = _s.live().where((id) => !_s.isParent(id)).toList();
      children.add(_label('⭐ نجوم العيال هالشهر'));
      children.add(_card([
        for (final id in kids)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [Av(id, size: 32), const SizedBox(width: 10), Expanded(child: Text(_s.nm(id))), Text(kidBal[id] == null ? '…' : '${kidBal[id]} ⭐', style: const TextStyle(fontWeight: FontWeight.w800))]),
          ),
      ]));
      children.add(_label('🎁 المكافآت'));
      if (list.isEmpty) children.add(_card([const Text('ما فيه مكافآت — أضف أول وحدة 👇', textAlign: TextAlign.center, style: TextStyle(color: C.muted))], p: const EdgeInsets.all(14)));
      for (final w in list) {
        children.add(_card([
          Row(children: [
            Text('${w['e']}', style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 10),
            Expanded(child: Text('${w['n']}', style: const TextStyle(fontSize: 15.5))),
            Text('${w['c']} ⭐', style: const TextStyle(fontWeight: FontWeight.w800)),
            if (canEdit)
              _delBtn(() async {
                if (await _confirm(context, 'تحذف المكافأة؟')) _saveRw((a) => a.removeWhere((x) => x['id'] == w['id']), 'انحذفت');
              }),
          ]),
        ], p: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)));
      }
      if (canEdit) {
        children.add(const SizedBox(height: 4));
        children.add(_card([
          const Text('أضف مكافأة', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 10),
          _quick([for (final q in _rwQ) '${q.$1} ${q.$2} · ${q.$3}⭐'], (s) {
            final q = _rwQ.firstWhere((q) => s.startsWith('${q.$1} ${q.$2}'));
            setState(() {
              _e.text = q.$1;
              _n.text = q.$2;
              _cst.text = '${q.$3}';
            });
          }),
          const SizedBox(height: 10),
          Row(children: [
            SizedBox(width: 62, child: TextField(controller: _e, maxLength: 4, textAlign: TextAlign.center, decoration: _dec('🎁'))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _n, maxLength: 40, decoration: _dec('اسم المكافأة'))),
            const SizedBox(width: 8),
            SizedBox(width: 76, child: TextField(controller: _cst, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 3, textAlign: TextAlign.center, decoration: _dec('⭐'))),
          ]),
          const SizedBox(height: 10),
          Btn('أضف', onTap: () {
            final n = _n.text.trim(), c = int.tryParse(_cst.text) ?? 0, em = _e.text.trim().isEmpty ? '🎁' : _e.text.trim();
            if (n.isEmpty) {
              toast(context, 'اكتب اسم المكافأة');
              return;
            }
            if (c <= 0) {
              toast(context, 'كم نجمة تحتاج؟');
              return;
            }
            if (rewardsList().length >= 12) {
              toast(context, 'أقصى شي ١٢ مكافأة');
              return;
            }
            FocusScope.of(context).unfocus();
            _saveRw((a) => a.add({'id': evId(6), 'n': n.length > 40 ? n.substring(0, 40) : n, 'e': em, 'c': min(500, c)}), 'انضافت 🎁');
            _e.clear();
            _n.clear();
            _cst.clear();
          }),
        ]));
      }
    }
    return page('🎁 المكافآت', children);
  }
}

/// احتفال نجوم (starBurst في الويب)
void starBurst(BuildContext context, String text) {
  final ov = Overlay.maybeOf(context);
  if (ov == null) return;
  HapticFeedback.heavyImpact();
  late OverlayEntry en;
  en = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 2600),
        onEnd: () => en.remove(),
        builder: (_, v, __) {
          final op = v < .15 ? v / .15 : v > .8 ? (1 - v) / .2 : 1.0;
          final r = Random(7);
          return Opacity(
            opacity: op.clamp(0, 1),
            child: Stack(children: [
              Positioned.fill(child: Container(color: Colors.black.withValues(alpha: .18))),
              for (var i = 0; i < 14; i++)
                Align(
                  alignment: Alignment(cos(i / 14 * 2 * pi) * v * (.6 + r.nextDouble() * .4), sin(i / 14 * 2 * pi) * v * (.5 + r.nextDouble() * .3) - .1),
                  child: Text('⭐', style: TextStyle(fontSize: 22 + r.nextDouble() * 18)),
                ),
              Center(
                child: Transform.scale(
                  scale: .6 + min(1.0, v * 4) * .4,
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 30),
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 30)]),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const I3('star', size: 70),
                      const SizedBox(height: 6),
                      Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.ink, decoration: TextDecoration.none, fontFamily: 'Plex')),
                    ]),
                  ),
                ),
              ),
            ]),
          );
        },
      ),
    ),
  );
  ov.insert(en);
}
