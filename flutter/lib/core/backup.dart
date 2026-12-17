import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'share.dart';
import 'state.dart';
import 'store.dart';

/* نبض — النسخ الاحتياطي (نفس صيغة الويب admin.js: ملف JSON واحد فيه الرسائل والوسائط base64)
   وGoogle Drive بصلاحية drive.file بس (نبض يشوف الملفات اللي سواها فقط) — نفس مجلد الويب «نبض — نسخ احتياطية» */

class BkErr implements Exception {
  final String msg;
  BkErr(this.msg);
  @override
  String toString() => msg;
}

class GDrive {
  /// معرّف Google لتطبيق الآيفون (من نفس مشروع نبض في الويب، عشان النسخ تنقرأ من كل الأجهزة). مو سر
  static const _iosId = '662418953189-lpgnar0qq0rue2j8ch7m1nkciiedjj61.apps.googleusercontent.com';
  static bool get ready => !Platform.isIOS || _iosId != '';
  static const _scope = 'https://www.googleapis.com/auth/drive.file';
  static const _folder = 'نبض — نسخ احتياطية';
  static const _api = 'https://www.googleapis.com/drive/v3/files';
  static final _gs = GoogleSignIn(scopes: const [_scope], clientId: Platform.isIOS ? _iosId : null);
  static Map<String, String>? _h;

  static String? get email => _gs.currentUser?.email ?? Store.get('gdEmail') as String?;

  /// الدخول بحساب Google (نافذة Google الأصلية في أندرويد)
  static Future<void> signIn({bool silentOnly = false}) async {
    GoogleSignInAccount? a;
    try {
      a = _gs.currentUser ?? await _gs.signInSilently();
      if (a == null && !silentOnly) a = await _gs.signIn();
    } catch (e) {
      throw BkErr('ما قدرنا نفتح دخول Google ($e)');
    }
    if (a == null) throw BkErr('ما تم الدخول لـ Google');
    final ok = await _gs.requestScopes(const [_scope]);
    if (!ok) throw BkErr('لازم توافق على صلاحية Drive');
    _h = await a.authHeaders;
    await Store.set('gdEmail', a.email);
  }

  static Future<void> signOut() async {
    _h = null;
    try {
      await _gs.disconnect();
    } catch (_) {
      await _gs.signOut();
    }
    await Store.set('gdEmail', null);
  }

  static Future<http.Response> _call(String method, String url, {Map<String, String>? headers, Object? body}) async {
    if (_h == null) await signIn();
    final rq = http.Request(method, Uri.parse(url))..headers.addAll({..._h!, ...?headers});
    if (body is String) rq.body = body;
    if (body is List<int>) rq.bodyBytes = body;
    final r = await http.Response.fromStream(await rq.send());
    if (r.statusCode == 401) {
      _h = null;
      throw BkErr('انتهى الدخول، اضغط مرة ثانية');
    }
    if (r.statusCode >= 400) throw BkErr('Google Drive رفض الطلب (${r.statusCode})');
    return r;
  }

  static Future<String> _folderId() async {
    final id = Store.get('gdFolder') as String?;
    if (id != null) {
      try {
        final f = jsonDecode((await _call('GET', '$_api/$id?fields=id,trashed')).body);
        if (f['trashed'] != true) return id;
      } catch (_) {}
    }
    final q = "name='$_folder' and mimeType='application/vnd.google-apps.folder' and trashed=false";
    final j = jsonDecode((await _call('GET', '$_api?q=${Uri.encodeQueryComponent(q)}&fields=files(id)&pageSize=1')).body);
    String fid;
    if ((j['files'] as List).isNotEmpty) {
      fid = j['files'][0]['id'];
    } else {
      final r = await _call('POST', '$_api?fields=id', headers: {'Content-Type': 'application/json'}, body: jsonEncode({'name': _folder, 'mimeType': 'application/vnd.google-apps.folder'}));
      fid = jsonDecode(r.body)['id'];
    }
    await Store.set('gdFolder', fid);
    return fid;
  }

  /// رفع على دفعة وحدة (resumable) — يتحمّل الملفات الكبيرة
  static Future<void> upload(File file, String name, Map<String, String> props) async {
    final fid = await _folderId();
    final len = await file.length();
    final r = await _call('POST', 'https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&fields=id',
        headers: {'Content-Type': 'application/json; charset=UTF-8', 'X-Upload-Content-Type': 'application/json', 'X-Upload-Content-Length': '$len'},
        body: jsonEncode({'name': name, 'parents': [fid], 'mimeType': 'application/json', 'appProperties': props}));
    final loc = r.headers['location'];
    if (loc == null) throw BkErr('ما بدأ الرفع');
    final rq = http.StreamedRequest('PUT', Uri.parse(loc))
      ..headers['Content-Type'] = 'application/json'
      ..contentLength = len;
    final send = rq.send();
    await rq.sink.addStream(file.openRead());
    await rq.sink.close();
    final res = await send;
    if (res.statusCode >= 400) throw BkErr('ما كمل الرفع (${res.statusCode})');
  }

  static Future<List<Map<String, dynamic>>> list() async {
    final fid = await _folderId();
    final q = "'$fid' in parents and trashed=false";
    final j = jsonDecode((await _call('GET', '$_api?q=${Uri.encodeQueryComponent(q)}&orderBy=createdTime desc&pageSize=30&fields=files(id,name,size,createdTime,appProperties)')).body);
    return ((j['files'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<File> download(String id) async {
    final r = await _call('GET', '$_api/$id?alt=media');
    final f = File('${(await getTemporaryDirectory()).path}/nabd-drive-$id.json');
    await f.writeAsBytes(r.bodyBytes, flush: true);
    return f;
  }

  /// نخلي آخر ٦ نسخ بس
  static Future<void> prune([int keep = 6]) async {
    try {
      final l = await list();
      for (final f in l.skip(keep)) {
        await _call('DELETE', '$_api/${f['id']}').catchError((_) => http.Response('', 204));
      }
    } catch (_) {}
  }
}

class Backup {
  static const _bx = ['ch', 'rp', 'cap', 'bed', 'cm', 'fr', 'lv', 'fw', 'ef'];

  /// نسخة تنتظر نرجّعها بعد ما يدخل العائلة ويختار نفسه (من ملف أو من Drive)
  static File? pending;

  static String _day() => DateTime.now().toIso8601String().substring(0, 10);

  /// نجهّز ملف النسخة (نفس صيغة الويب). withCode: نضيف كود العائلة (نسخة Drive لولي الأمر)
  static Future<(File, int)> build(List<String> kinds, {bool withCode = false}) async {
    final s = S.I;
    final all = (await Store.all()).where((m) => kinds.contains(m['k'] == 'sticker' ? 'draw' : m['k']) && m['out'] != 1 && m['out'] != true).toList()
      ..sort((a, b) => ((a['t'] as num?) ?? 0).compareTo((b['t'] as num?) ?? 0));
    final f = File('${(await getTemporaryDirectory()).path}/nabd-${_day()}.json');
    final w = f.openWrite();
    final head = <String, dynamic>{'app': 'nabd', 'v': 1, 'fam': s.acct?['fam'], 'name': s.prof['name'], 'exported': DateTime.now().millisecondsSinceEpoch};
    if (withCode && s.acct?['code'] != null) head['code'] = s.acct!['code'];
    head['profile'] = s.prof;
    final hj = jsonEncode(head);
    w.write('${hj.substring(0, hj.length - 1)},"msgs":[');
    var i = 0;
    for (final m in all) {
      final o = <String, dynamic>{};
      for (final k in ['id', 'chat', 's', 'k', 't', 'text', 'mime', 'dur', 'wf', 'w', 'h', 'st', 'r', 're', ..._bx]) {
        if (m[k] != null) o[k] = m[k];
      }
      final mf = Store.mediaFile(m['id']);
      if (m['k'] != 'text' && m['k'] != 'ev' && mf.existsSync()) o['data'] = base64.encode(await mf.readAsBytes());
      w.write('${i++ > 0 ? ',' : ''}${jsonEncode(o)}');
    }
    w.write(']}');
    await w.flush();
    await w.close();
    return (f, all.length);
  }

  /// نقرأ النسخة ونرجّع الرسائل اللي مو موجودة. onlyChats: كل جهاز ياخذ بس محادثات أصحابه
  static Future<int> import(File file, {List<String>? onlyChats}) async {
    Map<String, dynamic> j;
    try {
      j = Map<String, dynamic>.from(jsonDecode(await file.readAsString()) as Map);
    } catch (_) {
      throw BkErr('الملف هذا مو نسخة نبض');
    }
    if (j['app'] != 'nabd' || j['msgs'] is! List) throw BkErr('الملف هذا مو نسخة نبض');
    final fam = S.I.acct?['fam'];
    if (fam != null && j['fam'] != null && j['fam'] != fam) throw BkErr('النسخة هذي لعائلة ثانية');
    var n = 0;
    for (final o0 in (j['msgs'] as List)) {
      final o = Map<String, dynamic>.from(o0 as Map);
      if (await Store.has(o['id'])) continue;
      if (onlyChats != null && !onlyChats.contains(o['chat'])) continue;
      final m = <String, dynamic>{'id': o['id'], 'chat': o['chat'], 's': o['s'], 'k': o['k'], 't': o['t'], 'st': o['st'] ?? {}, 'r': o['r'] ?? []};
      for (final k in [..._bx, 'text', 'mime', 'dur', 'wf', 'w', 'h', 're']) {
        if (o[k] != null) m[k] = o[k];
      }
      if (o['data'] is String) {
        await Store.saveMedia(m['id'], Uint8List.fromList(base64.decode(o['data'] as String)));
        m['f'] = 1;
      }
      await Store.put(m);
      n++;
    }
    return n;
  }

  /// محادثات كل الأشخاص اللي على هذا الجهاز
  static List<String> deviceChats() {
    final s = S.I;
    final out = <String>{};
    for (final id in s.devMembers.isEmpty ? [s.me] : s.devMembers) {
      out.addAll(s.chatsFor(id));
    }
    return out.toList();
  }

  /* ----- «الملفات» في الآيفون والأندرويد: النظام يفتح شاشة الحفظ ويختار المكان ----- */
  static const all = ['text', 'photo', 'voice', 'draw'];
  static num? get fileLast => Store.get('fileLast') as num?;

  /// كود العائلة ينحفظ في نسخة الأب أو الأم بس، مو من جهاز الطفل
  static bool get hasCode => S.I.isParent(S.I.me) && S.I.devTrusted.contains(S.I.me) && S.I.acct?['code'] != null;

  /// يرجّع عدد الرسائل، أو null لو قفل شاشة الحفظ
  static Future<int?> toFiles(BuildContext context, List<String> kinds) async {
    final (f, n) = await build(kinds, withCode: hasCode);
    final name = f.uri.pathSegments.last;
    var ok = false;
    if (await f.length() < 120 << 20) {
      ok = await FilePicker.platform.saveFile(fileName: name, bytes: await f.readAsBytes()) != null;
    } else if (context.mounted) {
      // نسخة كبيرة جداً ما تنقرأ كلها في الذاكرة: نرسلها من شاشة المشاركة، وفيها «حفظ في الملفات»
      ok = (await shareIt(context, ShareParams(files: [XFile(f.path, mimeType: 'application/json')], title: 'نسخة نبض'))).status != ShareResultStatus.dismissed;
    }
    if (!ok) return null;
    final t = DateTime.now().millisecondsSinceEpoch;
    await Store.set('lastBackup', t);
    await Store.set('fileLast', t);
    return n;
  }

  /* ----- Drive ----- */
  static Map<String, dynamic> get gdOpt => {'chats': true, 'media': true, ...Map<String, dynamic>.from((Store.get('gdOpt') as Map?) ?? {})};
  static Map? get gdLast => Store.get('gdLast') as Map?;

  static Future<int> toDrive() async {
    final o = gdOpt;
    final kinds = o['chats'] == true ? (o['media'] == true ? ['text', 'voice', 'photo', 'draw'] : ['text', 'voice']) : (o['media'] == true ? ['photo', 'draw'] : <String>[]);
    final (f, n) = await build(kinds, withCode: true);
    await GDrive.upload(f, 'nabd-${_day()}.json', {'nabd': '1', 'fam': '${S.I.acct?['fam'] ?? ''}', 'n': '$n', 'who': '${S.I.me ?? ''}'});
    final t = DateTime.now().millisecondsSinceEpoch;
    await Store.set('gdLast', {'t': t, 'n': n, 'size': await f.length()});
    await Store.set('lastBackup', t);
    f.delete().ignore();
    GDrive.prune();
    return n;
  }

  /// صارت نسخة Drive أقدم من أسبوع؟ (تذكير الرئيسية)
  static bool get gdDue {
    final s = S.I;
    if (!(s.isParent(s.me) && s.devTrusted.contains(s.me))) return false;
    if (Store.get('gdOn') != true || !GDrive.ready) return false;
    final l = gdLast;
    return l == null || DateTime.now().millisecondsSinceEpoch - ((l['t'] as num?) ?? 0) > 7 * 86400000;
  }
}
