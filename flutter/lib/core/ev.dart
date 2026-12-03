import 'dart:convert';
import 'dart:math';

import 'state.dart';
import 'store.dart';

/* نبض — 🛒 نبي من البقالة · ✅ المهام · 🎁 المكافآت (نفس الويب app.js: evNote / sendEv / evState / starBal)
   كل شي «أحداث» مشفّرة في قروب العائلة (k=ev) ما تطلع في المحادثة. الموافقة والرفض والشراء وإعطاء المهام وتأكيدها
   للأب والأم بس. وكل شي يختفي بعد يوم (المكافآت تبقى للشهر) */

const _day = 86400000;

class Ev {
  final List<Map<String, dynamic>> buy, tasks, rw;
  final Map<String, int> stars, spent;
  Ev(this.buy, this.tasks, this.rw, this.stars, this.spent);
}

S get _s => S.I;
List<String> parentsIds() => _s.live().where(_s.isParent).toList();

/// نص التنبيه ولمين يروح: [النص, [الأفراد]]
(String, List<String>)? evNote(Map e, String? from) {
  final f = _s.fem(from), n = _s.nm(from);
  switch (e['t']) {
    case 'buy':
      if (e['a'] == 'add') return _s.isParent(from) ? null : ('$n ${f ? 'تبي' : 'يبي'}: ${e['name']}', parentsIds());
      if (e['a'] == 'ok') return ('✅ $n ${f ? 'وافقت' : 'وافق'} على: ${e['name']}', ['${e['by']}']);
      if (e['a'] == 'no') return ('❌ $n ما ${f ? 'وافقت' : 'وافق'} على: ${e['name']}', ['${e['by']}']);
      return null;
    case 'rw':
      final rn = '${(e['e'] ?? '').toString().isNotEmpty ? '${e['e']} ' : ''}${e['n']}';
      if (e['a'] == 'req') return ('🎁 $n ${f ? 'تبي' : 'يبي'} مكافأة: $rn (${e['c']} ⭐)', parentsIds());
      if (e['a'] == 'ok') return ('🎉 $n ${f ? 'وافقت' : 'وافق'} على مكافأتك: $rn', ['${e['who']}']);
      if (e['a'] == 'no') return ('⏳ $n ${f ? 'أجّلت' : 'أجّل'} مكافأتك: $rn', ['${e['who']}']);
      return null;
    case 'task':
      if (e['a'] == 'new') return ('📌 مهمة من $n: ${e['text']}', List<String>.from(e['to'] ?? []));
      if (e['a'] == 'done') return ('🙌 $n ${f ? 'خلّصت' : 'خلّص'}: ${e['text']}', parentsIds());
      if (e['a'] == 'ok') return ('⭐ +${e['st']} ${e['st'] == 1 ? 'نجمة' : 'نجوم'} على: ${e['text']}', ['${e['who']}']);
  }
  return null;
}

Future<void> sendEv(Map<String, dynamic> e) async {
  final note = evNote(e, _s.me);
  await _s.send('g', 'ev', text: jsonEncode(e), extra: {
    if (note != null) 'nt': note.$1,
    'to': (note?.$2 ?? []).where((x) => x.isNotEmpty && x != _s.me).toList(),
  });
}

String evId([int n = 8]) {
  const a = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random.secure();
  return List.generate(n, (_) => a[r.nextInt(a.length)]).join();
}

int _m0() {
  final n = DateTime.now();
  return DateTime(n.year, n.month).millisecondsSinceEpoch;
}

Future<Ev> evState() async {
  final now = DateTime.now().millisecondsSinceEpoch, m0 = _m0();
  final buy = <String, Map<String, dynamic>>{}, tasks = <String, Map<String, dynamic>>{}, rw = <String, Map<String, dynamic>>{};
  final stars = <String, int>{}, spent = <String, int>{};
  final all = (await Store.all()).where((m) => m['k'] == 'ev' && ((m['t'] as num?) ?? 0) > now - 32 * _day).toList()
    ..sort((a, b) => (a['t'] as num).compareTo(b['t'] as num));
  for (final m in all) {
    Map e;
    try {
      e = jsonDecode(m['text'] as String) as Map;
    } catch (_) {
      continue;
    }
    final par = _s.isParent(m['s']), t = (m['t'] as num).toInt(), id = '${e['id']}', a = e['a'];
    if (e['t'] == 'buy') {
      final b = buy[id];
      if (a == 'add') {
        if (b == null) buy[id] = {'id': id, 'name': _cut('${e['name'] ?? ''}', 60), 'by': m['s'], 't': t, 'st': par ? 'ok' : 'req'};
      } else if (b != null && par && (a == 'ok' || a == 'no' || a == 'got')) {
        b['st'] = a;
        b['who'] = m['s'];
        b['at'] = t;
      } else if (b != null && a == 'del' && (par || b['by'] == m['s'])) {
        buy.remove(id);
      }
    } else if (e['t'] == 'task') {
      final k = tasks[id];
      if (a == 'new' && par && k == null) {
        tasks[id] = {'id': id, 'text': _cut('${e['text'] ?? ''}', 80), 'by': m['s'], 't': t, 'to': List<String>.from(e['to'] ?? []), 'st': max(1, min(3, (e['st'] as num?)?.toInt() ?? 1)), 'done': <String, int>{}, 'ok': <String, int>{}};
      } else if (k != null) {
        final to = k['to'] as List<String>, done = k['done'] as Map<String, int>, ok = k['ok'] as Map<String, int>;
        if (a == 'done' && to.contains(m['s'])) {
          done[m['s']] = t;
        } else if (a == 'undo' && to.contains(m['s']) && ok[m['s']] == null) {
          done.remove(m['s']);
        } else if (a == 'ok' && par && done[e['who']] != null && ok[e['who']] == null) {
          ok['${e['who']}'] = t;
          if (t >= m0) stars['${e['who']}'] = (stars['${e['who']}'] ?? 0) + (k['st'] as int);
        } else if (a == 'del' && par) {
          tasks.remove(id);
        }
      }
    } else if (e['t'] == 'rw') {
      final r = rw[id];
      if (a == 'req' && !par && r == null) {
        rw[id] = {'id': id, 'who': m['s'], 'n': _cut('${e['n'] ?? ''}', 40), 'e': _cut('${e['e'] ?? ''}', 8), 'c': max(1, (e['c'] as num?)?.toInt() ?? 1), 't': t, 'st': 'req'};
      } else if (r != null && par && r['st'] == 'req' && (a == 'ok' || a == 'no')) {
        r['st'] = a;
        r['by'] = m['s'];
        r['at'] = t;
        if (a == 'ok' && (r['t'] as int) >= m0) spent['${r['who']}'] = (spent['${r['who']}'] ?? 0) + (r['c'] as int);
      }
    }
  }
  int byT(Map a, Map b) => (b['t'] as int).compareTo(a['t'] as int);
  return Ev(
    buy.values.where((b) => (b['t'] as int) > now - _day).toList()..sort(byT),
    tasks.values.where((k) => (k['t'] as int) > now - _day).toList()..sort(byT),
    rw.values.where((r) => (r['t'] as int) >= m0 || r['st'] == 'req').toList()..sort(byT),
    stars,
    spent,
  );
}

String _cut(String s, int n) => s.runes.length > n ? String.fromCharCodes(s.runes.take(n)) : s;

/// نجوم الشهر لفرد: ⭐ على رسايله + نجوم المهام − اللي صرفها
Future<({int earned, int spent, int bal, Ev e})> starBal(String? id) async {
  final m0 = _m0();
  var msg = 0;
  for (final m in await Store.all()) {
    if (m['s'] == id && ((m['t'] as num?) ?? 0) >= m0 && m['k'] != 'react' && m['k'] != 'ev') {
      msg += ((m['re'] as Map?) ?? {}).values.where((v) => v == '⭐').length;
    }
  }
  final e = await evState();
  final earned = msg + (e.stars[id] ?? 0), sp = e.spent[id] ?? 0;
  return (earned: earned, spent: sp, bal: max(0, earned - sp), e: e);
}

List<Map<String, dynamic>> rewardsList() => List<Map<String, dynamic>>.from(((_s.prof['rw'] as List?) ?? []).map((x) => Map<String, dynamic>.from(x as Map)))
  ..sort((a, b) => ((a['c'] as num?) ?? 0).compareTo((b['c'] as num?) ?? 0));

String whenAgo(int t) {
  final d = (DateTime.now().millisecondsSinceEpoch - t) / 60000;
  return d < 1 ? 'الحين' : d < 60 ? 'قبل ${d.round()} د' : 'قبل ${(d / 60).round()} س';
}

