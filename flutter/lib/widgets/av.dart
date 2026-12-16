import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/engine.dart';
import '../core/state.dart';
import '../plus/frames.dart';
import '../plus/plus.dart';
import '../theme.dart';

/// صورة الشخصية PNG من المحرّك (تظهر أول ما تجهز)
class EngImg extends StatelessWidget {
  final Future<Uint8List?> Function() load;
  final String cacheKey;
  final double size;
  const EngImg({super.key, required this.load, required this.cacheKey, required this.size});

  @override
  Widget build(BuildContext context) {
    final c = Engine.cached(cacheKey);
    if (c != null) return Image.memory(c, width: size, height: size, gaplessPlayback: true, filterQuality: FilterQuality.medium);
    return FutureBuilder<Uint8List?>(
      future: load(),
      builder: (_, s) => s.data == null
          ? SizedBox(width: size, height: size)
          : Image.memory(s.data!, width: size, height: size, gaplessPlayback: true, filterQuality: FilterQuality.medium),
    );
  }
}

int _px(double size) => size <= 40 ? 128 : size <= 80 ? 192 : 320;

/// رسمة شخصية (ch) بدون دائرة — للصورة العائلية والمحرّر
class ChFig extends StatelessWidget {
  final Map ch;
  final double size;
  const ChFig(this.ch, {super.key, required this.size});
  @override
  Widget build(BuildContext context) {
    final px = _px(size);
    return EngImg(cacheKey: Engine.chKey(ch, px), load: () => Engine.ch(ch, px), size: size);
  }
}

/// صورة الفرد في دائرة (av في app.js): صورة · إيموجي · شخصية · حيوان · أول حرف
class Av extends StatelessWidget {
  final String? id;
  final double size;
  final Map? av; // لو نبي نعرض av معيّن (المحرّر)
  final String? name;
  const Av(this.id, {super.key, this.size = 48, this.av, this.name});

  @override
  Widget build(BuildContext context) {
    final s = S.I;
    final m = s.member(id) ?? {};
    final a = Map<String, dynamic>.from((av ?? m['av'] ?? {}) as Map);
    Widget inner;
    Color bg;
    if (a['photo'] is String && (a['photo'] as String).startsWith('data:')) {
      bg = Colors.white;
      inner = Image.memory(base64.decode((a['photo'] as String).split(',').last), fit: BoxFit.cover, width: size, height: size);
    } else if (a['e'] is String && (a['e'] as String).isNotEmpty) {
      bg = hex(a['bg'] as String?, const Color(0xFFFFE3B3));
      inner = Center(child: Text(a['e'], style: TextStyle(fontSize: size * .56, height: 1.1)));
    } else if (a['ch'] is Map) {
      bg = hex(a['bg'] as String?, const Color(0xFFDCEBFA));
      inner = ChFig(a['ch'] as Map, size: size);
    } else if (a['a'] is String) {
      final an = a['a'] as String, px = _px(size);
      bg = hex(a['bg'] as String?, const Color(0xFFFFE3B3));
      inner = EngImg(cacheKey: Engine.anKey(an, px), load: () => Engine.animal(an, px), size: size);
    } else {
      bg = hex(s.colorOf(id));
      final n = (name ?? m['name'] ?? '؟').toString().trim();
      inner = Center(child: Text(n.isEmpty ? '؟' : n.characters.first, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * .46, height: 1.1)));
    }
    final pic = Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: inner,
    );
    // ✚ إطار الصورة (نبض بلس)
    return a['fr'] is String && size >= 30 && Plus.on ? Framed(k: a['fr'] as String, size: size, child: pic) : pic;
  }
}

/// أيقونة مجسّمة (icons/3d)
class I3 extends StatelessWidget {
  final String n;
  final double size;
  const I3(this.n, {super.key, this.size = 22});
  @override
  Widget build(BuildContext context) => Image.asset('assets/icons3d/$n.png', width: size, height: size, filterQuality: FilterQuality.medium);
}
