import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/crypt.dart';
import '../core/engine.dart';
import '../theme.dart';
import 'av.dart';

/// نموذج فرد (إضافة أو تعديل) — memberForm في app.js:
/// الاسم، النوع، تاريخ الميلاد، والصورة الرمزية (شخصيات تتركّب · حيوانات · إيموجي)
Future<Map<String, dynamic>?> memberForm(BuildContext context, {Map<String, dynamic>? m, bool lockKind = false, bool avatarOnly = false, bool lockName = false}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _MemberForm(m: m, lockKind: lockKind, avatarOnly: avatarOnly, lockName: lockName),
  );
}

Map<String, dynamic> charAv(bool parent, String g) {
  final p = Engine.preset(parent, g);
  if (p == null) return {'ch': {'s': 1, 'h': 'short', 'hc': 0, 'hw': g == 'f' ? 'hijab' : 'shmagh', 'o': g == 'f' ? 'abaya' : 'thobe', 'e': 'smile'}, 'bg': '#DCEBFA'};
  return {'ch': jsonDecode(jsonEncode(p['ch'])), 'bg': p['bg']};
}

class _MemberForm extends StatefulWidget {
  final Map<String, dynamic>? m;
  final bool lockKind, avatarOnly, lockName;
  const _MemberForm({this.m, this.lockKind = false, this.avatarOnly = false, this.lockName = false});
  @override
  State<_MemberForm> createState() => _MemberFormState();
}

class _MemberFormState extends State<_MemberForm> {
  late Map<String, dynamic> d;
  late final TextEditingController name;
  bool touched = false;
  String tab = 'char';
  String err = '';
  Map get P => Engine.presets;

  @override
  void initState() {
    super.initState();
    d = widget.m != null ? Map<String, dynamic>.from(jsonDecode(jsonEncode(widget.m))) : {'id': rid(9), 'name': '', 'kind': null, 'g': null, 'av': null};
    touched = widget.m != null;
    d['av'] ??= charAv(d['kind'] != 'child' && d['kind'] != null, (d['g'] ?? 'm').toString());
    final a = d['av'] as Map;
    tab = a['e'] != null ? 'emoji' : a['a'] != null ? 'draw' : 'char';
    name = TextEditingController(text: d['name'] ?? '');
  }

  Map<String, dynamic> get av => Map<String, dynamic>.from(d['av'] as Map);
  Map<String, dynamic> get ch => Map<String, dynamic>.from((av['ch'] as Map?) ?? {});

  void _set(void Function() f) => setState(() {
        touched = true;
        f();
      });

  @override
  Widget build(BuildContext context) {
    final types = [('parent', 'm', 'أب'), ('parent', 'f', 'أم'), ('child', 'm', 'ولد'), ('child', 'f', 'بنت')].where((t) => !widget.lockKind || t.$1 == d['kind']).toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .92,
      maxChildSize: .95,
      builder: (_, sc) => Column(children: [
        Expanded(
          child: ListView(controller: sc, padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), children: [
            Row(children: [
              Expanded(child: Text(widget.m != null ? 'تعديل ${widget.m!['name']}' : 'فرد جديد', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
            ]),
            Row(children: [
              Av(null, size: 84, av: d['av'] as Map, name: name.text),
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  controller: name,
                  readOnly: widget.lockName,
                  maxLength: 20,
                  onChanged: (_) => setState(() {}),
                  decoration: _dec('الاسم', 'مثلاً: يارا'),
                ),
              ),
            ]),
            if (!widget.avatarOnly) ...[
              const SizedBox(height: 10),
              Text(widget.lockKind ? (d['kind'] == 'parent' ? 'أب أو أم' : 'ولد أو بنت') : 'النوع', style: const TextStyle(fontSize: 14, color: C.muted)),
              const SizedBox(height: 6),
              Row(children: [
                for (final t in types)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _chip(t.$3, d['kind'] == t.$1 && d['g'] == t.$2, () {
                        setState(() {
                          d['kind'] = t.$1;
                          d['g'] = t.$2;
                          if (!touched) {
                            d['av'] = charAv(t.$1 == 'parent', t.$2);
                            tab = 'char';
                          }
                        });
                      }),
                    ),
                  ),
              ]),
              const SizedBox(height: 12),
              const Text('تاريخ الميلاد 🎂 (اختياري)', style: TextStyle(fontSize: 14, color: C.muted)),
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () async {
                  final now = DateTime.now();
                  final cur = DateTime.tryParse((d['bd'] ?? '').toString());
                  final x = await showDatePicker(context: context, firstDate: DateTime(1930), lastDate: now, initialDate: cur ?? DateTime(now.year - 8));
                  if (x != null) setState(() => d['bd'] = '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}');
                },
                child: InputDecorator(
                  decoration: _dec('', ''),
                  child: Text((d['bd'] ?? '').toString().isEmpty ? 'اختر التاريخ' : d['bd'], style: TextStyle(color: (d['bd'] ?? '').toString().isEmpty ? C.soft : C.ink)),
                ),
              ),
            ],
            const SizedBox(height: 14),
            const Text('الصورة الرمزية', style: TextStyle(fontSize: 14, color: C.muted)),
            const SizedBox(height: 6),
            Row(children: [
              for (final t in const [('char', 'شخصيات'), ('draw', 'حيوانات'), ('emoji', 'إيموجي')])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: _chip(t.$2, tab == t.$1, () {
                      setState(() {
                        tab = t.$1;
                        if (tab == 'char' && av['ch'] == null) {
                          final p0 = charAv(d['kind'] != 'child', (d['g'] ?? 'm').toString());
                          d['av'] = {'ch': p0['ch'], 'bg': av['bg'] ?? p0['bg']};
                        }
                      });
                    }),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            ..._tab(),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(children: [
              if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(err, style: const TextStyle(color: C.danger, fontWeight: FontWeight.w600))),
              SizedBox(
                width: double.infinity,
                child: Btn(widget.m != null ? 'حفظ' : 'إضافة', onTap: () {
                  d['name'] = name.text.trim();
                  if ((d['name'] as String).isEmpty) return setState(() => err = 'اكتب الاسم');
                  if (d['kind'] == null || d['g'] == null) return setState(() => err = 'اختر ${widget.lockKind ? 'النوع' : 'أب أو أم أو ولد أو بنت'}');
                  // إطار نبض بلس يبقى حتى لو تغيّرت الشخصية أو صارت إيموجي
                  final fr = (widget.m?['av'] as Map?)?['fr'];
                  if (fr != null && d['av'] is Map && d['av']['fr'] == null) d['av'] = {...d['av'] as Map, 'fr': fr};
                  Navigator.pop(context, d);
                }),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  InputDecoration _dec(String label, String hint) => InputDecoration(
        labelText: label.isEmpty ? null : label,
        hintText: hint.isEmpty ? null : hint,
        counterText: '',
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0x223C2882))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0x223C2882))),
      );

  Widget _chip(String t, bool on, VoidCallback onTap) => Material(
        color: on ? C.brand : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: on ? C.brand : const Color(0x223C2882))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : C.ink))),
        ),
      );

  Widget _row(String title, List<Widget> items) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SizedBox(height: items.isNotEmpty && items.first is _Thumb ? 88 : 40, child: ListView(scrollDirection: Axis.horizontal, children: items)),
        ]),
      );

  List<Widget> _sw(String key, List list) => [
        for (var i = 0; i < list.length; i++)
          GestureDetector(
            onTap: () => _set(() => d['av'] = {...av, 'ch': {...ch, key: i}}),
            child: Container(
              width: 34,
              height: 34,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(color: hex(list[i]), shape: BoxShape.circle, border: Border.all(color: ((ch[key] as num?) ?? 0).toInt() == i ? C.brand : const Color(0x223C2882), width: ((ch[key] as num?) ?? 0).toInt() == i ? 3 : 1)),
            ),
          ),
      ];

  Widget _th(Map<String, dynamic> patch, String label) {
    final c = {...ch, ...patch};
    final on = patch.entries.every((e) => '${ch[e.key] ?? ''}' == '${e.value}');
    return _Thumb(av: {'ch': c, 'bg': av['bg'] ?? '#DCEBFA'}, label: label, on: on, onTap: () => _set(() => d['av'] = {...av, 'ch': c}));
  }

  List<Widget> _colors() {
    final bgs = [...List<String>.from(P['bgs'] ?? []), '#FFFFFF', '#1B2333'];
    return [
      _row('الخلفية', [
        for (final c in bgs)
          GestureDetector(
            onTap: () => _set(() => d['av'] = {...av, 'bg': c}),
            child: Container(width: 34, height: 34, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: hex(c), shape: BoxShape.circle, border: Border.all(color: av['bg'] == c ? C.brand : const Color(0x223C2882), width: av['bg'] == c ? 3 : 1))),
          ),
      ]),
    ];
  }

  List<Widget> _tab() {
    if (P.isEmpty) return [const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))];
    if (tab == 'draw') {
      final an = List<Map>.from(P['animals'] ?? []);
      return [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in an)
            GestureDetector(
              onTap: () => _set(() => d['av'] = {'a': a['k'], 'bg': a['bg']}),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: av['a'] == a['k'] ? C.brand : Colors.transparent, width: 3)),
                child: Av(null, size: 56, av: {'a': a['k'], 'bg': av['a'] == a['k'] ? (av['bg'] ?? a['bg']) : a['bg']}),
              ),
            ),
        ]),
        ..._colors(),
      ];
    }
    if (tab == 'emoji') {
      final em = List<String>.from(P['emoji'] ?? []);
      return [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in em)
            GestureDetector(
              onTap: () => _set(() => d['av'] = {'e': e, 'bg': av['bg'] ?? (List.from(P['bgs'] ?? ['#FFE3B3'])).first}),
              child: Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: av['e'] == e ? C.brand : C.line, width: av['e'] == e ? 2.5 : 1)),
                child: Text(e, style: const TextStyle(fontSize: 28)),
              ),
            ),
        ]),
        ..._colors(),
      ];
    }
    // الشخصيات
    final g = d['g'];
    final hw = (ch['hw'] ?? 'none').toString();
    final covered = ['shmagh', 'ghutra', 'hijab'].contains(hw);
    List<String> only(Map m, List<String> boy, List<String> girl) => m.keys.map((k) => k.toString()).where((k) => !(g == 'm' && girl.contains(k)) && !(g == 'f' && boy.contains(k))).toList();
    final presets = List<Map>.from(P['P'] ?? []);
    final heads = Map.from(P['HEADS'] ?? {}), hairs = Map.from(P['HAIRS'] ?? {}), outfits = Map.from(P['OUTFITS'] ?? {}), faces = Map.from(P['FACES'] ?? {}), beards = Map.from(P['BEARDS'] ?? {}), glasses = Map.from(P['GLASSES'] ?? {});
    return [
      _row('جاهزة', [
        for (final p in presets)
          if (g == null || p['g'] == g) _Thumb(av: {'ch': p['ch'], 'bg': p['bg']}, label: p['n'], on: false, onTap: () => _set(() => d['av'] = {'ch': jsonDecode(jsonEncode(p['ch'])), 'bg': p['bg']})),
      ]),
      _row('البشرة', _sw('s', List.from(P['SKIN'] ?? []))),
      _row('غطاء الراس', [for (final k in only(heads, ['shmagh', 'ghutra', 'taqiya'], ['hijab', 'bow'])) _th({'hw': k}, heads[k])]),
      if (hw == 'hijab') _row('لون الحجاب', _sw('wc', List.from(P['HIJABC'] ?? []))),
      if (hw == 'cap' || hw == 'bow') _row(hw == 'cap' ? 'لون الكاب' : 'لون الفيونكة', _sw('wc', List.from(P['CLOTH'] ?? []).take(8).toList())),
      if (!covered) _row('الشعر', [for (final k in hairs.keys) _th({'h': k}, hairs[k])]),
      if (!covered || ((ch['b'] as num?) ?? 0) > 0) _row('لون الشعر', _sw('hc', List.from(P['HAIRC'] ?? []))),
      _row('اللبس', [for (final k in only(outfits, ['thobe'], ['dress', 'trad', 'abaya'])) _th({'o': k}, outfits[k])]),
      if (['tee', 'dress', 'hoodie'].contains(ch['o'])) _row('لون اللبس', _sw('oc', List.from(P['CLOTH'] ?? []))),
      _row('الوجه', [for (final k in faces.keys) _th({'e': k}, faces[k])]),
      if (g != 'f') _row('اللحية والشنب', [for (final k in beards.keys) _th({'b': int.parse('$k')}, beards[k])]),
      _row('نظارة', [for (final k in glasses.keys) _th({'gl': int.parse('$k')}, glasses[k])]),
      ..._colors(),
    ];
  }
}

class _Thumb extends StatelessWidget {
  final Map av;
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _Thumb({required this.av, required this.label, required this.on, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 72,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(color: on ? C.brandSoft : Colors.transparent, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? C.brand : Colors.transparent, width: 2)),
          child: Column(children: [
            Av(null, size: 54, av: av),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}
