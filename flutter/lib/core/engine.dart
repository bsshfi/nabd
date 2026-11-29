import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'crypt.dart';

/// محرّك الشخصيات: نفس chars.js و avatars.js من نسخة الويب بالضبط.
/// محرّك مخفي (بكسل واحد) يرسم الشخصية بالمتصفح نفسه ويرجّعها صورة PNG،
/// فتطلع مطابقة للويب ١٠٠٪ (حتى نقشة الشماغ) وتنحفظ في الذاكرة.
class Engine {
  static WebViewController? _c;
  static final _ready = Completer<void>();
  static final Map<String, Uint8List> _cache = {};
  static final Map<String, Completer<Uint8List?>> _wait = {};
  static final Map<String, dynamic> _presets = {};

  static const _glue = r'''
function __png(id, svg, px){
  var img = new Image();
  img.onload = function(){
    var c = document.createElement('canvas'); c.width = px; c.height = px;
    var g = c.getContext('2d'); g.drawImage(img, 0, 0, px, px);
    Eng.postMessage(id + '|' + c.toDataURL('image/png').split(',')[1]);
  };
  img.onerror = function(){ Eng.postMessage(id + '|'); };
  img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);
}
window.chPng = function(id, ch, px){ try { __png(id, CH.svg(ch, true).replace('<svg ', '<svg width="'+px+'" height="'+px+'" '), px); } catch(e){ Eng.postMessage(id + '|'); } };
window.anPng = function(id, a, px){ var x = AVATARS[a]; if(!x){ Eng.postMessage(id + '|'); return; } __png(id, '<svg xmlns="http://www.w3.org/2000/svg" width="'+px+'" height="'+px+'" viewBox="0 0 64 64">'+x.s+'</svg>', px); };
window.presets = function(){ return JSON.stringify({pm:CH.presetFor('parent','m'), pf:CH.presetFor('parent','f'), cm:CH.presetFor('child','m'), cf:CH.presetFor('child','f'), animals: Object.keys(AVATARS).map(function(k){return {k:k, n:AVATARS[k].n, bg:AVATARS[k].bg};}), bgs: AV_BGS, emoji: AV_EMOJI, P: CH.PRESETS, SKIN: CH.SKIN, HAIRC: CH.HAIRC, CLOTH: CH.CLOTH, HIJABC: CH.HIJABC, HAIRS: CH.HAIRS, HEADS: CH.HEADS, OUTFITS: CH.OUTFITS, FACES: CH.FACES, BEARDS: CH.BEARDS, GLASSES: CH.GLASSES}); };
''';

  /// تُستدعى مرة وحدة من جذر التطبيق
  static Widget host() {
    if (_c == null) {
      final c = WebViewController()..setJavaScriptMode(JavaScriptMode.unrestricted);
      c.addJavaScriptChannel('Eng', onMessageReceived: (m) {
        final i = m.message.indexOf('|');
        final id = m.message.substring(0, i), b = m.message.substring(i + 1);
        final w = _wait.remove(id);
        if (b.isEmpty) {
          w?.complete(null);
          return;
        }
        final bytes = base64.decode(b);
        _cache[id] = bytes;
        w?.complete(bytes);
      });
      c.setNavigationDelegate(NavigationDelegate(onPageFinished: (_) async {
        try {
          final r = await c.runJavaScriptReturningResult('presets()');
          var s = r is String ? r : r.toString();
          if (s.startsWith('"')) s = jsonDecode(s) as String;
          _presets.addAll(Map<String, dynamic>.from(jsonDecode(s) as Map));
        } catch (_) {}
        if (!_ready.isCompleted) _ready.complete();
      }));
      _c = c;
      Future.wait([rootBundle.loadString('assets/js/chars.js'), rootBundle.loadString('assets/js/avatars.js')]).then((js) {
        c.loadHtmlString('<!doctype html><html><head><meta charset="utf-8"></head><body><script>${js[0]}\n${js[1]}\n$_glue</script></body></html>');
      });
    }
    return IgnorePointer(child: SizedBox(width: 1, height: 1, child: Opacity(opacity: 0.01, child: WebViewWidget(controller: _c!))));
  }

  static Future<void> get ready => _ready.future;
  static Map get presets => _presets;

  static Uint8List? cached(String key) => _cache[key];

  static Future<Uint8List?> _png(String key, String js) async {
    final c = _cache[key];
    if (c != null) return c;
    final w = _wait[key];
    if (w != null) return w.future;
    final cm = _wait[key] = Completer<Uint8List?>();
    try {
      await _ready.future.timeout(const Duration(seconds: 12));
      await _c!.runJavaScript(js);
    } catch (_) {
      _wait.remove(key);
      cm.complete(null);
    }
    return cm.future.timeout(const Duration(seconds: 10), onTimeout: () {
      _wait.remove(key);
      return null;
    });
  }

  static String chKey(Map ch, int px) => 'ch${px}_${Crypt.hashStr(jsonEncode(ch))}';
  static String anKey(String a, int px) => 'an${px}_$a';

  /// شخصية تتركّب (av.ch) ← PNG
  static Future<Uint8List?> ch(Map ch, int px) {
    final key = chKey(ch, px);
    return _png(key, 'chPng(${jsonEncode(key)}, JSON.parse(${jsonEncode(jsonEncode(ch))}), $px)');
  }

  /// رسمة حيوان (av.a) ← PNG
  static Future<Uint8List?> animal(String a, int px) {
    final key = anKey(a, px);
    return _png(key, 'anPng(${jsonEncode(key)}, ${jsonEncode(a)}, $px)');
  }

  /// الشكل الافتراضي (ch) للأب/الأم/الطفل
  static Map? preset(bool parent, String g) {
    final p = _presets['${parent ? 'p' : 'c'}${g == 'f' ? 'f' : 'm'}'];
    return p is Map ? p : null;
  }
}
