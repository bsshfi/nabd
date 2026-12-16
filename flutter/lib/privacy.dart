// سياسة الخصوصية داخل التطبيق — المصدر الوحيد هو privacy.html على موقع التطبيق:
// نسخة مدمجة وقت البناء (تفتح بدون إنترنت)، ولما يكون فيه إنترنت نجيب آخر نسخة من الموقع ونحفظها.
// يعني أي تعديل في صفحة الموقع يظهر هنا بدون تحديث للتطبيق.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class PSpan {
  final String text;
  final bool bold;
  final String? href;
  const PSpan(this.text, {this.bold = false, this.href});
}

class PBlock {
  final List<PSpan> spans;
  final bool bullet;
  const PBlock(this.spans, this.bullet);
}

class PSec {
  final String emoji, title;
  final List<PBlock> body = [];
  PSec(this.emoji, this.title);
}

class PrivacyDoc {
  final String updated;
  final List<PSec> secs;
  const PrivacyDoc(this.updated, this.secs);
}

String _dec(String s) => s
    .replaceAll(RegExp(r'<br\s*/?>'), '\n')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&rsquo;', '’')
    .replaceAll('&amp;', '&');

String _strip(String s) => _dec(s.replaceAll(RegExp(r'<(?!br)[^>]+>'), '')).replaceAll(RegExp(r'[ \t\r\n]+'), ' ').trim();

/// نص فيه <b> و<a> → أجزاء
List<PSpan> _inline(String html) {
  final out = <PSpan>[];
  final re = RegExp(r'<(b|strong)[^>]*>([\s\S]*?)</\1>|<a\s[^>]*href="([^"]*)"[^>]*>([\s\S]*?)</a>');
  var i = 0;
  for (final m in re.allMatches(html)) {
    if (m.start > i) out.add(PSpan(_keepEdges(html.substring(i, m.start))));
    if (m[2] != null) out.add(PSpan(_strip(m[2]!), bold: true));
    if (m[4] != null) out.add(PSpan(_strip(m[4]!), href: m[3]));
    i = m.end;
  }
  if (i < html.length) out.add(PSpan(_keepEdges(html.substring(i))));
  return out.where((s) => s.text.isNotEmpty).toList();
}

/// يحافظ على المسافة بين الكلمات عند حواف الأجزاء
String _keepEdges(String raw) {
  final t = _strip(raw);
  if (t.isEmpty) return raw.contains(RegExp(r'\s')) ? ' ' : '';
  final lead = RegExp(r'^\s').hasMatch(_dec(raw.replaceAll(RegExp(r'<[^>]+>'), ''))) ? ' ' : '';
  final trail = RegExp(r'\s$').hasMatch(_dec(raw.replaceAll(RegExp(r'<[^>]+>'), ''))) ? ' ' : '';
  return '$lead$t$trail';
}

PrivacyDoc parsePrivacy(String html, bool en) {
  final m = RegExp('<main id="${en ? 'en' : 'ar'}"[\\s\\S]*?</main>').firstMatch(html) ?? RegExp(r'<main id="ar"[\s\S]*?</main>').firstMatch(html);
  final secs = <PSec>[];
  if (m != null) {
    final re = RegExp(r'<h2[^>]*>([\s\S]*?)</h2>|<li[^>]*>([\s\S]*?)</li>|<p[^>]*>([\s\S]*?)</p>');
    PSec? cur;
    for (final x in re.allMatches(m[0]!)) {
      if (x[1] != null) {
        final e = RegExp(r'<span[^>]*>([\s\S]*?)</span>').firstMatch(x[1]!)?[1] ?? '';
        cur = PSec(_strip(e), _strip(x[1]!.replaceFirst(RegExp(r'<span[^>]*>[\s\S]*?</span>'), '')));
        secs.add(cur);
      } else if (cur != null) {
        final sp = _inline(x[2] ?? x[3]!);
        if (sp.isNotEmpty) cur.body.add(PBlock(sp, x[2] != null));
      }
    }
  }
  final up = RegExp(en ? r'Last updated:\s*([^<"\x27\]]+)' : r'آخر تحديث:\s*([^<"\x27\]]+)').firstMatch(html)?[1]?.trim() ?? '';
  return PrivacyDoc(up, secs);
}

class Privacy {
  /// [site] مثل https://falaq.wamdarc.com/
  static Future<String> _bundled() async {
    try {
      return await rootBundle.loadString('assets/brand/privacy.html');
    } catch (_) {
      return '';
    }
  }

  /// يرجّع أحدث نسخة محفوظة (أو المدمجة)، ويجيب نسخة الموقع في الخلفية
  static Future<String> cached() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final c = sp.getString('privacy.html');
      if (c != null && c.contains('<main')) return c;
    } catch (_) {}
    return _bundled();
  }

  static Future<String?> fresh(String site) async {
    try {
      final base = site.endsWith('/') ? site : '$site/';
      final r = await http.get(Uri.parse('${base}privacy.html?t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}')).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final s = utf8.decode(r.bodyBytes, allowMalformed: true);
      if (!s.contains('<main id="ar"')) return null;
      final sp = await SharedPreferences.getInstance();
      await sp.setString('privacy.html', s);
      return s;
    } catch (_) {
      return null;
    }
  }
}

/// ألوان العرض من التطبيق نفسه
class PrivacyStyle {
  final Color text, muted, card, accent;
  final String? font;
  final bool links;
  const PrivacyStyle({required this.text, required this.muted, required this.card, required this.accent, this.font, this.links = true});
}

/// محتوى نافذة الخصوصية (بدون الإطار — كل تطبيق يحطه في نافذته)
class PrivacyBody extends StatefulWidget {
  final String site;
  final bool en;
  final PrivacyStyle st;
  final String appName;
  final bool header;
  const PrivacyBody({super.key, required this.site, required this.en, required this.st, required this.appName, this.header = true});
  @override
  State<PrivacyBody> createState() => _PrivacyBodyState();
}

class _PrivacyBodyState extends State<PrivacyBody> {
  PrivacyDoc? doc;
  final _taps = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    Privacy.cached().then((h) {
      if (mounted && h.isNotEmpty) setState(() => doc = parsePrivacy(h, widget.en));
      Privacy.fresh(widget.site).then((f) {
        if (f != null && mounted) setState(() => doc = parsePrivacy(f, widget.en));
      });
    });
  }

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  TextStyle _ts(double sz, {FontWeight w = FontWeight.w400, Color? c, double h = 1.75}) => TextStyle(fontFamily: widget.st.font, fontSize: sz, fontWeight: w, color: c ?? widget.st.text, height: h);

  InlineSpan _span(PSpan s) {
    if (s.href != null) {
      final h = s.href!;
      if (!widget.st.links && !h.startsWith('mailto:')) return TextSpan(text: s.text, style: _ts(14, w: FontWeight.w700));
      final r = TapGestureRecognizer()..onTap = () => launchUrl(Uri.parse(h), mode: LaunchMode.externalApplication);
      _taps.add(r);
      return TextSpan(text: s.text, style: _ts(14, w: FontWeight.w700, c: widget.st.accent), recognizer: r);
    }
    return TextSpan(text: s.text, style: s.bold ? _ts(14, w: FontWeight.w700) : null);
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st, d = doc;
    final en = widget.en;
    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (widget.header) Text(en ? 'Privacy Policy' : 'سياسة الخصوصية', textAlign: TextAlign.center, style: _ts(21, w: FontWeight.w700, h: 1.3)),
        if (widget.header) const SizedBox(height: 2),
        Text('${widget.appName}${d != null && d.updated.isNotEmpty ? (en ? ' · Last updated: ' : ' · آخر تحديث: ') + d.updated : ''}',
            textAlign: TextAlign.center, style: _ts(12.5, c: st.muted, h: 1.4)),
        const SizedBox(height: 14),
        if (d == null)
          const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else
          for (final s in d.secs)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              decoration: BoxDecoration(color: st.card, borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s.emoji.isEmpty ? '' : '${s.emoji} '}${s.title}', style: _ts(15.5, w: FontWeight.w700, h: 1.4)),
                const SizedBox(height: 4),
                for (final b in s.body)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (b.bullet) Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: Text('•', style: _ts(14, c: st.accent))),
                      Expanded(child: Text.rich(TextSpan(style: _ts(14), children: b.spans.map(_span).toList()))),
                    ]),
                  ),
              ]),
            ),
        if (st.links)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Center(
              child: TextButton(
                onPressed: () => launchUrl(Uri.parse('${widget.site.endsWith('/') ? widget.site : '${widget.site}/'}privacy.html${en ? '#en' : ''}'), mode: LaunchMode.externalApplication),
                child: Text(en ? 'Open in browser' : 'فتح في المتصفح', style: _ts(13, c: st.muted)),
              ),
            ),
          ),
      ]),
    );
  }
}
