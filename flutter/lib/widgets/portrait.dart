import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/engine.dart';
import '../core/state.dart';
import 'av.dart';

/// صورة العائلة فوق الرئيسية — نفس famPortrait في app.js:
/// الأب والأم ورا، والعيال قدّام بطول أعمارهم (الأكبر في النص)، وحيوانات أليفة على الأطراف
class FamPortrait extends StatelessWidget {
  final double width;
  final Map? group; // معاينة (محرّر صورة العائلة)
  final double ratio;
  const FamPortrait({super.key, required this.width, this.group, this.ratio = .4});

  @override
  Widget build(BuildContext context) {
    final s = S.I;
    final g = Map<String, dynamic>.from((group ?? s.prof['group'] as Map?) ?? {});
    final W = width, H = (W * ratio).roundToDouble();
    if (g['ph'] is String && (g['ph'] as String).startsWith('data:')) {
      return ClipRRect(borderRadius: BorderRadius.circular(24), child: Image.memory(base64.decode((g['ph'] as String).split(',').last), width: W, height: H, fit: BoxFit.cover, gaplessPlayback: true));
    }
    final bg = (g['bg'] is String && fpBg.containsKey(g['bg']) && (g['bg'] as String).isNotEmpty) ? fpBg[g['bg']] : null;
    final hide = List<String>.from(g['hide'] ?? []);
    final add = List<Map>.from(g['add'] ?? []);
    final P = <Map<String, dynamic>>[], K = <Map<String, dynamic>>[], pets = <Map>[];
    for (final id in s.live().where((id) => !hide.contains(id))) {
      final m = s.member(id) ?? {};
      final bi = s.bdInfo(id);
      final f = {'id': id, 'g': m['g'], 'a': Map<String, dynamic>.from((m['av'] as Map?) ?? {}), 'age': (bi != null && bi.age > 0) ? bi.age : 9, 'par': s.isParent(id)};
      (s.isParent(id) ? P : K).add(f);
    }
    for (final x in add) {
      if (x['k'] == 'pet') {
        pets.add(x);
      } else {
        (x['k'] == 'p' ? P : K).add({'a': {'ch': x['ch']}, 'age': x['age'] ?? (x['k'] == 'p' ? 40 : 9), 'par': x['k'] == 'p'});
      }
    }
    P.sort((a, b) => (a['g'] == 'f' ? 1 : 0) - (b['g'] == 'f' ? 1 : 0));
    K.sort((a, b) => (b['age'] as num).compareTo(a['age'] as num));
    var kk = K;
    if (K.length > 1) {
      final mid = <Map<String, dynamic>>[], k2 = [...K];
      while (k2.isNotEmpty) {
        mid.add(k2.removeAt(0));
        if (k2.isNotEmpty) mid.insert(0, k2.removeAt(0));
      }
      kk = mid;
    }
    if (P.isEmpty && kk.isEmpty && pets.isEmpty) return SizedBox(height: H);
    final u = H / 172;
    double kSize(Map f) {
      final a = (f['age'] as num);
      return (a < 3 ? 76 : a < 6 ? 86 : a < 9 ? 94 : a < 12 ? 102 : 110) * u;
    }

    double widthOf(List<double> sz, double step) {
      if (sz.isEmpty) return 0;
      var w = sz[0];
      for (var i = 1; i < sz.length; i++) {
        w += (sz[i - 1] + sz[i]) / 2 * step;
      }
      return w;
    }

    final pS = P.map((_) => 122 * u).toList(), kS = kk.map(kSize).toList(), pet = 64 * u;
    final kW = widthOf(kS, .7) + pets.length * pet * .8;
    final k = min(bg != null ? .88 : 1.0, (W - (bg != null ? 24 : 0)) / max(max(widthOf(pS, .66), kW), 1));
    final figs = <(double z, Widget w)>[];

    Widget fig(Map f, double sz, double x, double bottom) {
      Widget inner;
      final a = Map<String, dynamic>.from((f['a'] as Map?) ?? {});
      if (f['pet'] != null) {
        final px = sz <= 80 ? 192 : 320;
        inner = EngImg(cacheKey: Engine.anKey(f['pet'], px), load: () => Engine.animal(f['pet'], px), size: sz);
      } else if (a['ch'] is Map) {
        inner = ChFig(a['ch'] as Map, size: sz);
      } else if (a['photo'] == null && a['e'] == null && a['a'] == null) {
        final pre = Engine.preset(f['par'] == true, (f['g'] ?? 'm').toString());
        inner = pre != null ? ChFig(pre['ch'] as Map, size: sz) : SizedBox(width: sz, height: sz);
      } else {
        inner = SizedBox(width: sz, height: sz, child: Center(child: Av(f['id'], size: (sz * .56).roundToDouble())));
      }
      return Positioned(left: (x - sz / 2).roundToDouble(), bottom: bottom, width: sz, height: sz, child: inner);
    }

    (double, double) place(List<Map<String, dynamic>> list, List<double> sz, double step, double bottom, int z0) {
      final tot = widthOf(sz.map((v) => v * k).toList(), step) - (sz.isEmpty ? 0 : sz[0] * k);
      var x = W / 2 - tot / 2;
      for (var i = 0; i < list.length; i++) {
        if (i > 0) x += (sz[i - 1] + sz[i]) / 2 * step * k;
        figs.add(((z0 + (i == list.length ~/ 2 ? 2 : 1)).toDouble(), fig(list[i], (sz[i] * k).roundToDouble(), x, bottom)));
      }
      return (W / 2 - tot / 2, x);
    }

    place(P, pS, .66, kk.isNotEmpty ? (46 * u).roundToDouble() : 0, 1);
    final ends = place(kk, kS, .7, (-6 * u).roundToDouble(), 4);
    for (var i = 0; i < pets.length; i++) {
      final left = i % 2 == 0, n = i ~/ 2, sz = (pet * k).roundToDouble();
      var cx = kk.isNotEmpty
          ? (left ? ends.$1 - (kS.isEmpty ? 0 : kS[0]) * k * .42 - sz * (.38 + n * .7) : ends.$2 + (kS.isEmpty ? 0 : kS.last) * k * .42 + sz * (.38 + n * .7))
          : W / 2 + (left ? -1 : 1) * sz * (.6 + n);
      cx = max(sz / 2 + 4, min(W - sz / 2 - 4, cx));
      figs.add((8, fig({'pet': pets[i]['a']}, sz, cx, (4 * u).roundToDouble())));
    }
    figs.sort((a, b) => a.$1.compareTo(b.$1));
    final st = SizedBox(
      width: W,
      height: H,
      child: Stack(clipBehavior: bg != null ? Clip.hardEdge : Clip.none, children: [
        if (bg != null)
          Positioned.fill(child: SvgPicture.string('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 380 200">${bg['s']}</svg>', fit: BoxFit.cover, alignment: Alignment.bottomCenter))
        else ...[
          // الزينة (قلب أصفر، قلب، لمعة) — مكانها مثل الويب
          Positioned(right: W * .07, top: H * .13, child: const I3('yheart', size: 22)),
          Positioned(left: W * .03, top: H * .5, child: const I3('heart', size: 22)),
          Positioned(left: W * .1, top: H * .19, child: const I3('sparkles', size: 22)),
        ],
        ...figs.map((f) => f.$2),
      ]),
    );
    return bg != null ? ClipRRect(borderRadius: BorderRadius.circular(24), child: st) : st;
  }
}

/// خلفيات صورة العائلة (FPBG في app.js)
const fpBg = <String, Map<String, dynamic>>{
  '': {'n': 'بنفسجي', 'sw': [0xFFF4EFFE, 0xFFE6DBFC]},
  'garden': {'n': 'حديقة', 'sw': [0xFFCFE8FF, 0xFF8CCB5E], 's': '<defs><linearGradient id="fg1" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#BFE2FF"/><stop offset="1" stop-color="#EAF6FF"/></linearGradient></defs><rect width="380" height="200" fill="url(#fg1)"/><circle cx="330" cy="42" r="20" fill="#FFD45C"/><g fill="#fff" opacity=".9"><ellipse cx="70" cy="40" rx="28" ry="10"/><ellipse cx="92" cy="34" rx="18" ry="10"/><ellipse cx="230" cy="58" rx="24" ry="8"/></g><path d="M0 132 Q90 100 190 126 T380 118 V200 H0Z" fill="#A6D875"/><path d="M0 156 Q110 128 230 150 T380 144 V200 H0Z" fill="#7FC255"/>'},
  'night': {'n': 'ليل', 'sw': [0xFF1E1B4B, 0xFF4338CA], 's': '<defs><linearGradient id="fg2" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1E1B4B"/><stop offset="1" stop-color="#4C3FC4"/></linearGradient></defs><rect width="380" height="200" fill="url(#fg2)"/><path d="M332 26a20 20 0 1 0 14 34a16 16 0 1 1 -14 -34z" fill="#FFE59A"/><g fill="#fff"><circle cx="40" cy="30" r="1.8"/><circle cx="96" cy="58" r="1.4"/><circle cx="150" cy="22" r="1.6"/><circle cx="210" cy="46" r="1.2"/><circle cx="262" cy="18" r="1.6"/><circle cx="292" cy="80" r="1.3"/><circle cx="24" cy="92" r="1.2"/></g><path d="M0 160 Q190 136 380 160 V200 H0Z" fill="#2A2470"/>'},
  'sea': {'n': 'بحر', 'sw': [0xFFBDE3FF, 0xFF4FB3E8, 0xFFF3DDB0], 's': '<rect width="380" height="200" fill="#C7E8FF"/><circle cx="60" cy="44" r="18" fill="#FFD45C"/><g fill="#fff" opacity=".9"><ellipse cx="280" cy="36" rx="30" ry="10"/><ellipse cx="300" cy="30" rx="18" ry="9"/></g><rect y="96" width="380" height="60" fill="#4FB3E8"/><path d="M0 108 q20 -6 40 0 t40 0 t40 0 t40 0 t40 0 t40 0 t40 0 t40 0 t40 0 t40 0" stroke="#fff" stroke-width="2" fill="none" opacity=".6"/><path d="M0 150 Q190 132 380 150 V200 H0Z" fill="#F3DDB0"/>'},
  'desert': {'n': 'برّ', 'sw': [0xFFFFE7C2, 0xFFE8AE5E], 's': '<defs><linearGradient id="fg3" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFD9A0"/><stop offset="1" stop-color="#FFF0D6"/></linearGradient></defs><rect width="380" height="200" fill="url(#fg3)"/><circle cx="300" cy="56" r="26" fill="#FFB547" opacity=".9"/><path d="M0 128 Q120 92 240 126 T380 112 V200 H0Z" fill="#F2C27B"/><path d="M0 158 Q150 126 300 152 T380 150 V200 H0Z" fill="#E3A552"/>'},
  'home': {'n': 'البيت', 'sw': [0xFFF8E9D8, 0xFFD9B98F], 's': '<rect width="380" height="200" fill="#F8E9D8"/><rect x="40" y="24" width="64" height="74" rx="32" fill="#CFE8FF" stroke="#E2C7A6" stroke-width="6"/><path d="M72 24 V98 M40 64 H104" stroke="#E2C7A6" stroke-width="4"/><rect x="286" y="30" width="56" height="44" rx="6" fill="#FFF7EC" stroke="#D9B98F" stroke-width="5"/><circle cx="314" cy="52" r="10" fill="#F4A8B8"/><rect y="150" width="380" height="50" fill="#D9B98F"/><rect y="146" width="380" height="8" fill="#C9A57A"/>'},
};

/// أشكال جاهزة لإضافة أحد مو في التطبيق (FPX في app.js)
const fpExtra = <Map<String, dynamic>>[
  {'n': 'جد', 'k': 'p', 'ch': {'s': 1, 'h': 'short', 'hc': 5, 'hw': 'shmagh', 'o': 'thobe', 'e': 'smile', 'b': 3}},
  {'n': 'جد بغترة', 'k': 'p', 'ch': {'s': 2, 'h': 'short', 'hc': 5, 'hw': 'ghutra', 'o': 'thobe', 'e': 'calm', 'b': 3, 'gl': 1}},
  {'n': 'جدة', 'k': 'p', 'ch': {'s': 1, 'h': 'long', 'hc': 5, 'hw': 'hijab', 'wc': 1, 'o': 'abaya', 'e': 'smile', 'gl': 1}},
  {'n': 'جدة بأبيض', 'k': 'p', 'ch': {'s': 2, 'h': 'long', 'hc': 5, 'hw': 'hijab', 'wc': 0, 'o': 'trad', 'e': 'smile'}},
  {'n': 'عم / خال', 'k': 'p', 'ch': {'s': 1, 'h': 'short', 'hc': 0, 'hw': 'shmagh', 'o': 'thobe', 'e': 'grin', 'b': 2}},
  {'n': 'عمة / خالة', 'k': 'p', 'ch': {'s': 1, 'h': 'long', 'hc': 0, 'hw': 'hijab', 'wc': 4, 'o': 'trad', 'e': 'grin'}},
  {'n': 'بيبي ولد', 'k': 'c', 'age': 1, 'ch': {'s': 1, 'h': 'short', 'hc': 2, 'hw': 'none', 'o': 'tee', 'oc': 6, 'e': 'laugh'}},
  {'n': 'بيبي بنت', 'k': 'c', 'age': 1, 'ch': {'s': 1, 'h': 'pigtails', 'hc': 2, 'hw': 'bow', 'wc': 5, 'o': 'dress', 'oc': 5, 'e': 'laugh'}},
];
