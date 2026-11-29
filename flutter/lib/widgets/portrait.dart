import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/engine.dart';
import '../core/state.dart';
import 'av.dart';

/// صورة العائلة فوق الرئيسية — نفس famPortrait في app.js:
/// الأب والأم ورا، والعيال قدّام بطول أعمارهم (الأكبر في النص)، وحيوانات أليفة على الأطراف
class FamPortrait extends StatelessWidget {
  final double width;
  const FamPortrait({super.key, required this.width});

  @override
  Widget build(BuildContext context) {
    final s = S.I;
    final g = Map<String, dynamic>.from((s.prof['group'] as Map?) ?? {});
    final W = width, H = (W * .4).roundToDouble();
    if (g['ph'] is String && (g['ph'] as String).startsWith('data:')) {
      return ClipRRect(borderRadius: BorderRadius.circular(24), child: Image.memory(base64.decode((g['ph'] as String).split(',').last), width: W, height: H, fit: BoxFit.cover));
    }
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
    final k = min(1.0, W / max(max(widthOf(pS, .66), kW), 1));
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
    return SizedBox(
      width: W,
      height: H,
      child: Stack(clipBehavior: Clip.none, children: [
        // الزينة (قلب أصفر، قلب، لمعة) — مكانها مثل الويب
        Positioned(right: W * .07, top: H * .13, child: const I3('yheart', size: 22)),
        Positioned(left: W * .03, top: H * .5, child: const I3('heart', size: 22)),
        Positioned(left: W * .1, top: H * .19, child: const I3('sparkles', size: 22)),
        ...figs.map((f) => f.$2),
      ]),
    );
  }
}
