import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'api.dart';
import 'config.dart';
import 'crypt.dart';
import '../theme.dart' show arNum;
import 'store.dart';

const memberColors = ['#2F6FDB', '#A13D8F', '#B8860B', '#23854D', '#D4552B', '#6C4BD6', '#0F8B8D', '#C2410C'];
const kindLabel = {'text': 'رسالة', 'voice': '🎤 رسالة صوتية', 'photo': '📷 صورة', 'draw': '🎨 رسمة', 'sticker': '🧸 ملصق', 'react': 'تفاعل', 'ev': 'تحديث'};

/// حالة التطبيق — نفس S في app.js: الحساب، العائلة، الأفراد، الصلاحيات، الجهاز، والشخص الحالي
class S extends ChangeNotifier with WidgetsBindingObserver {
  static final S I = S._();
  S._();

  Map<String, dynamic>? acct; // {fam, dev, token, key, code, created}
  Map<String, dynamic> prof = {'name': '', 'members': {}};
  int rev = 0;
  List<Map<String, dynamic>> roles = [];
  Map<String, dynamic> fam = {};
  List<String> devMembers = [], devTrusted = [];
  String? me;
  String? openChatId; // المحادثة المفتوحة الحين
  int tick = 0; // يزيد مع كل تغيير في الرسائل (للشاشات)

  final List<String> _acks = [];
  final List<int> _evAcks = [];
  bool _syncing = false, _again = false;
  Timer? _loop;
  bool _fg = true;

  /// يُنادى لما توصل رسائل جديدة (للتنبيه داخل التطبيق)
  void Function(List<Map<String, dynamic>> fresh)? onFresh;
  void Function()? onLost;
  void Function(List<Map<String, dynamic>> evs)? onEv; // مهام/بقالة/مكافآت وصلت

  /* النبضة */
  String notif = 'default';
  final Map<String, Map<String, dynamic>> nudges = {}; // النبضات اللي أرسلتها (للبطاقة)
  final Set<String> nudgeShown = {};
  void Function(Map<String, dynamic> d)? onNudge; // نبضة وصلت (نعرض الشاشة)
  void Function(Map<String, dynamic> d)? onNudgeState;

  void refresh() => notifyListeners();

  bool get joined => acct != null && acct!['token'] != null;

  /* ---------------- التحميل ---------------- */
  Future<void> load() async {
    final a = Store.get('acct');
    if (a is Map) acct = Map<String, dynamic>.from(a);
    if (!joined) return;
    Api.token = acct!['token'];
    Crypt.setKey(acct!['key']);
    final p = Store.get('profile');
    if (p is Map) {
      prof = Map<String, dynamic>.from(p['data'] as Map);
      rev = (p['rev'] as num?)?.toInt() ?? 0;
    }
    roles = ((Store.get('roles') as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    fam = Map<String, dynamic>.from((Store.get('fam') as Map?) ?? {});
    final d = Store.get('dev');
    if (d is Map) {
      devMembers = List<String>.from(d['members'] ?? []);
      devTrusted = List<String>.from(d['trusted'] ?? []);
    }
    me = Store.get('me') as String?;
    if (me != null && !devMembers.contains(me)) me = null;
  }

  Future<void> _saveDev() => Store.set('dev', {'members': devMembers, 'trusted': devTrusted});

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _schedule();
    if (joined && !Config.demo) {
      loadFamily().catchError((e) {
        if (e is ApiErr && e.status == 401) onLost?.call();
      });
      retryOutbox();
      autoDelete();
    }
  }

  void _schedule() {
    _loop?.cancel();
    _loop = Timer(Duration(seconds: openChatId != null ? 3 : 5), () {
      if (_fg && joined) syncNow();
      _schedule();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    _fg = st == AppLifecycleState.resumed;
    if (_fg && joined) {
      syncNow();
      retryOutbox();
    }
  }

  /* ---------------- الأفراد والصلاحيات ---------------- */
  Map<String, dynamic> get members => Map<String, dynamic>.from((prof['members'] as Map?) ?? {});
  Map<String, dynamic>? member(String? id) {
    final m = (prof['members'] as Map?)?[id];
    return m == null ? null : Map<String, dynamic>.from(m as Map);
  }

  Map<String, dynamic>? role(String? id) {
    for (final r in roles) {
      if (r['id'] == id) return r;
    }
    return null;
  }

  String nm(String? id) => (member(id)?['name'] as String?) ?? 'أحد العائلة';
  bool fem(String? id) => member(id)?['g'] == 'f';

  List<String> live() {
    final ord = [...List<String>.from(prof['order'] ?? []), ...members.keys];
    final seen = <String>{}, out = <String>[];
    for (final id in ord) {
      if (!seen.add(id)) continue;
      final r = role(id);
      if (member(id) != null && (r == null || r['removed'] != true)) out.add(id);
    }
    return out;
  }

  bool isParent(String? id) => (role(id)?['kind'] ?? member(id)?['kind']) == 'parent';
  bool isOwner(String? id) => id != null && fam['owner'] == id;
  bool isAdmin(String? id) => role(id)?['admin'] == true && devTrusted.contains(id);
  bool needsPin(String? id) => isParent(id) || role(id)?['admin'] == true || isOwner(id);
  bool get deviceHasAdmin => devTrusted.any((id) => role(id)?['admin'] == true);
  String colorOf(String? id) {
    final c = member(id)?['c'];
    if (c is String && c.isNotEmpty) return c;
    final i = live().indexOf(id ?? '');
    return memberColors[(i < 0 ? 0 : i) % memberColors.length];
  }

  /* ---------------- المحادثات ---------------- */
  static String pairId(String a, String b) => a.compareTo(b) < 0 ? 'p:$a:$b' : 'p:$b:$a';
  static List<String>? chatParts(String chat) {
    final m = RegExp(r'^p:([^:]+):([^:]+)$').firstMatch(chat);
    return m == null ? null : [m[1]!, m[2]!];
  }

  List<String> chatMembers(String chat) => chat == 'g' ? live() : (chatParts(chat) ?? []);
  bool linked(String a, String b) => List<String>.from(fam['links'] ?? []).contains(a.compareTo(b) < 0 ? '$a:$b' : '$b:$a');
  List<String> chatsFor(String? who) {
    if (who == null) return ['g'];
    final list = ['g'];
    for (final id in live()) {
      if (id == who) continue;
      if (isParent(who) || isParent(id) || linked(who, id)) list.add(pairId(who, id));
    }
    return list;
  }

  String? otherOf(String chat) {
    final p = chatParts(chat);
    return p == null ? null : (p[0] == me ? p[1] : p[0]);
  }

  Map<String, String> get grp {
    final g = Map<String, dynamic>.from((prof['group'] as Map?) ?? {});
    return {'name': (g['name'] as String?)?.isNotEmpty == true ? g['name'] : 'العائلة', 'e': (g['e'] as String?) ?? '', 'c': (g['c'] as String?) ?? '#6E3FD9'};
  }

  String chatTitle(String chat) => chat == 'g' ? grp['name']! : nm(otherOf(chat));

  String previewOf(Map m) {
    final who = m['s'] == me ? 'أنت: ' : (m['chat'] == 'g' ? '${nm(m['s'])}: ' : '');
    if (m['k'] == 'text') {
      final t = (m['text'] as String?) ?? '';
      return who + (t.length > 60 ? t.substring(0, 60) : t);
    }
    return who + (kindLabel[m['k']] ?? '');
  }

  /* ---------------- أعياد الميلاد ---------------- */
  ({int days, int age})? bdInfo(String id) {
    final bd = member(id)?['bd'];
    if (bd == null) return null;
    final p = bd.toString().split('-');
    if (p.length < 3) return null;
    final mo = int.tryParse(p[1]), da = int.tryParse(p[2]), y = int.tryParse(p[0]) ?? 0;
    if (mo == null || da == null || da == 0) return null;
    final now = DateTime.now(), t0 = DateTime(now.year, now.month, now.day);
    var nx = DateTime(now.year, mo, da);
    if (nx.isBefore(t0)) nx = DateTime(now.year + 1, mo, da);
    return (days: nx.difference(t0).inHours ~/ 24 + (nx.difference(t0).inHours % 24 >= 12 ? 1 : 0), age: y > 0 ? nx.year - y : 0);
  }

  String greet() => DateTime.now().hour < 12 ? 'صباح الخير' : 'مساء الخير';

  /* ---------------- الدخول ---------------- */
  Map<String, dynamic> _devInfo() => {'plat': Platform.isIOS ? 'ios' : 'android', 'ver': Config.version, 'tz': DateTime.now().timeZoneOffset.inMinutes};

  /// يرجع null لو تم، أو رسالة الخطأ
  Future<String?> join(String code) async {
    final norm = Crypt.normCode(code);
    if (norm.length != 8) return 'الكود ٨ حروف وأرقام بعد NABD';
    try {
      final cid = await Crypt.sha256hex('nabd-code:$norm');
      final j = await Api.post('/join', {'code_id': cid, 'dev': _devInfo()});
      final key = await Crypt.unwrapKey(norm, j['wrapped'], j['salt']);
      acct = {'fam': j['fam'], 'dev': j['dev'], 'token': j['token'], 'key': key, 'code': Crypt.prettyCode(norm), 'created': j['created']};
      Api.token = j['token'];
      Crypt.setKey(key);
      await Store.set('acct', acct);
      roles = List<Map<String, dynamic>>.from((j['roles'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      fam = {'created': j['created'], 'owner': j['owner'], 'auto_del': j['auto_del'], 'update_req': j['update_req'], 'links': j['links'] ?? [], 'plus': j['plus']};
      devMembers = [];
      devTrusted = [];
      prof = Map<String, dynamic>.from(await Crypt.decJSON(j['blob']) as Map);
      rev = (j['rev'] as num?)?.toInt() ?? 0;
      await Future.wait([Store.set('profile', {'rev': rev, 'data': prof}), Store.set('roles', roles), Store.set('fam', fam), _saveDev()]);
      notifyListeners();
      return null;
    } on ApiErr catch (e) {
      return e.status == 404
          ? 'الكود غير صحيح. تأكد منه من جوال الأب أو الأم.'
          : e.status == 429
              ? 'محاولات كثيرة، جرّب بعد ${e.j['wait'] ?? 15} دقيقة.'
              : e.network
                  ? 'ما فيه اتصال بالإنترنت.'
                  : 'ما قدرنا نكمل، جرّب مرة ثانية.';
    } catch (_) {
      return 'ما قدرنا نكمل، جرّب مرة ثانية.';
    }
  }

  /// اختيار الشخص على هذا الجهاز (/use). يرمي ApiErr (bad_pin, locked, need_admin...)
  Future<void> use(String id, {String? pin, String? adminPin}) async {
    final r = await Api.post('/use', {'member': id, if (pin != null) 'pin': pin, if (adminPin != null) 'admin_pin': adminPin});
    devMembers = List<String>.from(r['members'] ?? []);
    devTrusted = List<String>.from(r['trusted'] ?? []);
    await setMe(id);
    await _saveDev();
    syncNow();
  }

  Future<void> setMe(String? id) async {
    me = id;
    await Store.set('me', id);
    notifyListeners();
  }

  Future<void> loadFamily() async {
    final f = await Api.get('/family');
    roles = List<Map<String, dynamic>>.from(((f['roles'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    fam = {'created': f['created'], 'owner': f['owner'], 'auto_del': f['auto_del'], 'update_req': f['update_req'], 'links': f['links'] ?? [], 'quiet': f['quiet'], 'plus': f['plus']};
    final d = Map<String, dynamic>.from((f['dev'] as Map?) ?? {});
    devMembers = List<String>.from(d['members'] ?? []);
    devTrusted = List<String>.from(d['trusted'] ?? []);
    prof = Map<String, dynamic>.from(await Crypt.decJSON(f['blob']) as Map);
    rev = (f['rev'] as num?)?.toInt() ?? 0;
    await Future.wait([Store.set('profile', {'rev': rev, 'data': prof}), Store.set('roles', roles), Store.set('fam', fam), _saveDev()]);
    notifyListeners();
  }

  /// إنشاء عائلة جديدة (createFamily في app.js). me و list: {id, name, kind, g, av, bd}
  Future<String?> createFamily(String famName, Map<String, dynamic> meM, List<Map<String, dynamic>> list, String pin) async {
    try {
      final raw = randBytes(32), code = Crypt.newCode(), keyB64 = b64e(raw);
      Crypt.setKey(keyB64);
      final p = <String, dynamic>{'name': famName, 'members': {}, 'order': [], 'created': DateTime.now().millisecondsSinceEpoch};
      for (final m in [meM, ...list]) {
        (p['members'] as Map)[m['id']] = {'name': m['name'], 'kind': m['kind'], 'g': m['g'], 'av': m['av'], 'bd': m['bd'] ?? ''};
        (p['order'] as List).add(m['id']);
      }
      final w = await Crypt.wrapKey(code, raw);
      final blob = await Crypt.encJSON(p);
      final j = await Api.post('/family/create', {
        ...w,
        'blob': blob,
        'owner': {'id': meM['id'], 'pin': pin},
        'members': list.map((m) => {'id': m['id'], 'kind': m['kind']}).toList(),
        'dev': _devInfo(),
      });
      acct = {'fam': j['fam'], 'dev': j['dev'], 'token': j['token'], 'key': keyB64, 'code': code, 'created': j['created']};
      Api.token = j['token'];
      prof = p;
      rev = 1;
      fam = {'created': j['created'], 'owner': meM['id'], 'auto_del': 30, 'update_req': 0};
      roles = [
        {'id': meM['id'], 'kind': 'parent', 'admin': true, 'pin': true},
        ...list.map((m) => {'id': m['id'], 'kind': m['kind'], 'admin': false, 'pin': false}),
      ];
      devMembers = [meM['id']];
      devTrusted = [meM['id']];
      me = meM['id'];
      await Future.wait([Store.set('acct', acct), Store.set('profile', {'rev': 1, 'data': prof}), Store.set('roles', roles), Store.set('fam', fam), _saveDev(), Store.set('me', me)]);
      notifyListeners();
      return null;
    } on ApiErr catch (e) {
      if (e.error == 'full') return 'العائلة العادية ${arNum((e.j['free'] as num?) ?? 5)} أفراد. ابدأ فيهم، والباقي تضيفهم من نبض بلس بعد ما تنشئها.';
      return e.network ? 'ما فيه اتصال بالإنترنت.' : 'ما قدرنا ننشئ العائلة، جرّب مرة ثانية.';
    } catch (_) {
      return 'ما قدرنا ننشئ العائلة، جرّب مرة ثانية.';
    }
  }

  /// حفظ بيانات العائلة المشفّرة (saveProfile): apply يعدّل prof، ويعيد المحاولة لو تغيّرت من جهاز ثاني
  Future<void> saveProfile(void Function() apply, {List<Map>? add, List<String>? remove, bool retried = false}) async {
    apply();
    final r = rev + 1;
    try {
      final blob = await Crypt.encJSON(prof);
      await Api.post('/profile', {'member': me, 'blob': blob, 'rev': r, 'add': add ?? [], 'remove': remove ?? []});
      rev = r;
      await Store.set('profile', {'rev': r, 'data': prof});
      notifyListeners();
      syncNow();
    } on ApiErr catch (e) {
      if (e.error == 'stale') {
        await loadFamily();
        if (!retried) return saveProfile(apply, add: add, remove: remove, retried: true);
      }
      rethrow;
    }
  }

  /* ---------------- المزامنة ---------------- */
  int _syncAt = 0;
  void syncNow() {
    if (Config.demo || !joined) return;
    if (_syncing && DateTime.now().millisecondsSinceEpoch - _syncAt < 4000) {
      _again = true;
      return;
    }
    _doSync();
  }

  Future<void> _doSync() async {
    _syncing = true;
    final gen = _syncAt = DateTime.now().millisecondsSinceEpoch;
    final ack = [..._acks], evAck = [..._evAcks];
    _acks.clear();
    _evAcks.clear();
    var changed = false, needFam = false;
    final fresh = <Map<String, dynamic>>[];
    try {
      final r = await Api.post('/sync', {..._devInfo(), 'notif': notif, 'ack': ack, 'evAck': evAck});
      if (r['roles'] is List) roles = List<Map<String, dynamic>>.from((r['roles'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      if (r['fam'] is Map) fam = Map<String, dynamic>.from(r['fam'] as Map);
      if (r['dev'] is Map) {
        devMembers = List<String>.from(r['dev']['members'] ?? []);
        devTrusted = List<String>.from(r['dev']['trusted'] ?? []);
      }
      Store.set('roles', roles);
      Store.set('fam', fam);
      _saveDev();
      if (((fam['rev'] as num?) ?? 0) > rev) needFam = true;
      final list = <Map<String, dynamic>>[];
      for (final m in (r['msgs'] as List? ?? [])) {
        final mm = Map<String, dynamic>.from(m as Map);
        if (await Store.has(mm['id'])) {
          _acks.add(mm['id']);
        } else {
          list.add(mm);
        }
      }
      Future<void> one(Map<String, dynamic> m) async {
        try {
          final body = m['inline'] as String? ?? await Api.call('/m/${m['id']}', text: true, timeout: const Duration(seconds: 30)) as String;
          final rec = await ingest({'id': m['id'], 'chat': m['chat'], 's': m['sender'], 'k': m['kind'], 't': m['created']}, body);
          if (rec != null) {
            changed = true;
            fresh.add(rec);
          }
          _acks.add(m['id']);
        } on ApiErr catch (e) {
          if (e.status == 404) _acks.add(m['id']);
        } catch (_) {}
      }

      final quick = list.where((m) => m['inline'] != null).toList(), slow = list.where((m) => m['inline'] == null).toList();
      for (final m in quick) {
        await one(m);
      }
      if (changed && gen == _syncAt) _bump();
      var i = 0;
      Future<void> worker() async {
        while (i < slow.length) {
          await one(slow[i++]);
        }
      }

      await Future.wait([worker(), worker(), worker(), worker()]);
      if (await _events(List.from(r['evs'] ?? []))) changed = true;
      if (needFam) {
        await loadFamily();
        changed = true;
      }
      if (changed) _bump();
      final vis = fresh.where((m) => m['k'] != 'react' && m['k'] != 'ev').toList();
      if (vis.isNotEmpty) onFresh?.call(vis);
      final evs = fresh.where((m) => m['k'] == 'ev' && m['s'] != me).toList();
      if (evs.isNotEmpty) onEv?.call(evs);
    } on ApiErr catch (e) {
      if (e.status == 401) {
        onLost?.call();
      } else {
        _acks.insertAll(0, ack);
        _evAcks.insertAll(0, evAck);
      }
    } catch (_) {
      _acks.insertAll(0, ack);
      _evAcks.insertAll(0, evAck);
    }
    if (gen != _syncAt) return;
    _syncing = false;
    if (_again || _acks.isNotEmpty || _evAcks.isNotEmpty) {
      _again = false;
      Timer(const Duration(milliseconds: 300), _doSync);
    }
  }

  void _bump() {
    tick++;
    notifyListeners();
  }

  /// رسالة واصلة: نفك تشفيرها ونحفظها (نفس NB.ingest)
  Future<Map<String, dynamic>?> ingest(Map<String, dynamic> meta, String body) async {
    if (await Store.has(meta['id'])) return null;
    final (h, data) = Crypt.unpack(await Crypt.dec(body));
    final rec = <String, dynamic>{'id': meta['id'], 'chat': meta['chat'], 's': meta['s'], 'k': meta['k'], 't': meta['t'] ?? DateTime.now().millisecondsSinceEpoch, 'st': {}, 'r': []};
    final k = meta['k'];
    if (k == 'text' || k == 'ev') {
      rec['text'] = h['text'];
    } else if (k == 'react') {
      rec['re'] = h['re'];
      rec['e'] = h['e'];
      final tm = await Store.msg(h['re']);
      if (tm != null) {
        final re = Map<String, dynamic>.from((tm['re'] as Map?) ?? {});
        if (h['e'] != null && h['e'] != '') {
          re[meta['s']] = h['e'];
        } else {
          re.remove(meta['s']);
        }
        tm['re'] = re;
        await Store.put(tm);
      }
      await Store.put(rec);
      return rec;
    } else {
      await Store.saveMedia(meta['id'], data);
      rec['mime'] = h['mime'] ?? '';
      rec['f'] = 1;
      for (final x in ['dur', 'wf', 'w', 'h']) {
        if (h[x] != null) rec[x] = h[x];
      }
    }
    for (final x in _xtra) {
      if (h[x] != null) rec[x] = h[x];
    }
    if (await Store.has(meta['id'])) return null;
    await Store.put(rec);
    return rec;
  }

  Future<bool> _events(List evs) async {
    var changed = false;
    // نبضات انتهت (وقّفها الأب أو انشافت) ما نعرضها
    final ended = <String>{};
    for (final e0 in evs) {
      final e = e0 as Map;
      final d = (e['d'] as Map?) ?? {};
      if (e['t'] == 'nudge_state' && RegExp('stopped|seen|expired').hasMatch('${d['state']}')) ended.add('${d['id']}');
    }
    for (final e0 in evs) {
      final e = Map<String, dynamic>.from(e0 as Map);
      _evAcks.add((e['id'] as num).toInt());
      final d = Map<String, dynamic>.from((e['d'] as Map?) ?? {});
      switch (e['t']) {
        case 'rcpt':
          for (final id in List.from(d['ids'] ?? [])) {
            final m = await Store.msg(id);
            if (m == null) continue;
            final st = Map<String, dynamic>.from((m['st'] as Map?) ?? {});
            for (final x in List.from(d['m'] ?? [])) {
              final cur = (st[x] as num?) ?? 0, s = (d['s'] as num?) ?? 1;
              st[x] = cur > s ? cur : s;
            }
            m['st'] = st;
            await Store.put(m);
            changed = true;
          }
        case 'settings':
          if (d['auto_del'] != null) fam['auto_del'] = d['auto_del'];
          if (d['links'] != null) fam['links'] = d['links'];
          if (d['quiet'] != null) fam['quiet'] = d['quiet'];
          changed = true;
          await autoDelete();
        case 'plus':
          fam['plus'] = d;
          await Store.set('fam', fam);
          changed = true;
        case 'nudge':
          final at = ((d['at'] ?? e['at'] ?? 0) as num).toInt();
          if (!ended.contains(d['id']) && DateTime.now().millisecondsSinceEpoch - at < 10 * 60000) showNudge(d);
        case 'nudge_state':
          final id = '${d['id']}';
          if (nudges.containsKey(id) || devMembers.contains(d['f'])) {
            final n = nudges.putIfAbsent(id, () => {'id': id, 'to': d['to'], 'at': e['at'] ?? DateTime.now().millisecondsSinceEpoch});
            if (n['state'] != 'seen' && n['state'] != 'stopped') n['state'] = d['state'];
            final nn = ((d['n'] as num?) ?? 1).toInt(), cur = ((n['n'] as num?) ?? 1).toInt();
            n['n'] = nn > cur ? nn : cur;
            changed = true;
          }
          if (d['state'] == 'stopped') nudgeShown.add(id);
          onNudgeState?.call(d);
        case 'wipe':
          final n = await wipe(d['m']);
          if (n > 0) changed = true;
        case 'profile':
        case 'roles':
          await loadFamily();
          changed = true;
      }
    }
    return changed;
  }

  /* ---------------- النبضة ---------------- */
  bool canNudge(String? other) => other != null && (isParent(me) || isAdmin(me)) && devTrusted.contains(me);

  void showNudge(Map<String, dynamic> d) {
    final id = '${d['id']}';
    if (nudgeShown.contains(id) || !devMembers.contains(d['to'])) return;
    Api.post('/nudge/state', {'id': id, 'state': 'delivered'}).ignore();
    onNudge?.call(d);
  }

  Future<void> nudgeSeen(String id) async {
    nudgeShown.add(id);
    try {
      await Api.post('/nudge/state', {'id': id, 'state': 'seen'});
    } catch (_) {}
  }

  /// يرجع عدد أجهزة الطرف الثاني، أو يرمي خطأ
  Future<int> sendNudge(String to) async {
    final r = await Api.post('/nudge', {'member': me, 'to': to});
    nudges['${r['id']}'] = {'id': r['id'], 'to': to, 'state': 'sent', 'n': 1, 'at': DateTime.now().millisecondsSinceEpoch, 'devs': r['devices']};
    notifyListeners();
    return ((r['devices'] as num?) ?? 0).toInt();
  }

  Future<void> stopNudge(String id) async {
    await Api.post('/nudge/state', {'id': id, 'state': 'stop'});
    nudges[id]?['state'] = 'stopped';
    notifyListeners();
  }

  /// آخر نبضة أرسلتها لهالشخص (خلال ٥ دقايق)
  Map<String, dynamic>? lastNudge(String to) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final l = nudges.values.where((n) => n['to'] == to && now - ((n['at'] as num?) ?? 0) < 5 * 60000).toList();
    if (l.isEmpty || l.last['state'] == 'stopped') return null;
    return l.last;
  }

  Future<int> wipe(String? m) async {
    if (m == null || !devMembers.contains(m)) return 0;
    var n = 0;
    for (final x in await Store.all()) {
      if (x['chat'] == 'g' || (chatParts(x['chat']) ?? []).contains(m)) {
        await Store.delMsg(x['id']);
        n++;
      }
    }
    return n;
  }

  static bool hasStar(Map m) => ((m['re'] as Map?) ?? {}).values.contains('⭐');

  Future<int> autoDelete() async {
    final days = (fam['auto_del'] as num?)?.toInt() ?? 0;
    if (days <= 0 || deviceHasAdmin) return 0;
    final now = DateTime.now().millisecondsSinceEpoch, cut = now - days * 864e5;
    var n = 0;
    for (final m in await Store.all()) {
      final t = (m['t'] as num).toInt();
      final keep = m['out'] != null || (['draw', 'photo', 'sticker'].contains(m['k']) && hasStar(m)) || (m['k'] == 'ev' && t > now - 32 * 864e5);
      if (t < cut && !keep) {
        await Store.delMsg(m['id']);
        n++;
      }
    }
    if (n > 0) _bump();
    return n;
  }

  /* ---------------- الإرسال ---------------- */
  static const _xtra = ['ch', 'rp', 'cap', 'bed', 'cm', 'fr', 'lv', 'fw', 'ef']; // ef = مؤثر بلس

  Future<void> send(String chat, String kind, {String? text, Uint8List? bytes, String? mime, Map<String, dynamic> extra = const {}, int? at}) async {
    final m = <String, dynamic>{
      'id': rid(12),
      'chat': chat,
      's': me,
      'k': kind,
      't': at ?? DateTime.now().millisecondsSinceEpoch,
      'st': {},
      'r': [me],
      'out': 1,
      if (at != null) 'sched': at,
      if (text != null) 'text': text,
      if (mime != null) 'mime': mime,
      ...extra,
    };
    if (bytes != null) {
      await Store.saveMedia(m['id'], bytes);
      m['f'] = 1;
    }
    await Store.put(m);
    _bump();
    await _upload(m);
  }

  Future<void> _upload(Map<String, dynamic> m) async {
    try {
      final k = m['k'];
      final head = k == 'text' || k == 'ev' ? {'text': m['text']} : {'mime': m['mime'], 'dur': m['dur'], 'wf': m['wf'], 'w': m['w'], 'h': m['h']};
      for (final x in _xtra) {
        if (m[x] != null) head[x] = m[x];
      }
      head.removeWhere((_, v) => v == null);
      final bytes = m['f'] == 1 ? await Store.media(m['id']) : null;
      final body = await Crypt.enc(Crypt.pack(head, bytes));
      String prev = '';
      if (k == 'text') {
        final t = (m['text'] as String);
        prev = await Crypt.encJSON({'x': t.length > 80 ? t.substring(0, 80) : t});
      } else if (k == 'ev' && m['nt'] != null) {
        final t = (m['nt'] as String);
        prev = await Crypt.encJSON({'x': t.length > 120 ? t.substring(0, 120) : t});
      }
      if (body.length > 1950000) throw ApiErr({'error': 'toolarge'});
      final q = '?member=${Uri.encodeComponent(m['s'])}&chat=${Uri.encodeComponent(m['chat'])}&id=${m['id']}&kind=$k'
          '${prev.isNotEmpty ? '&prev=$prev' : ''}${m['sched'] != null ? '&at=${m['sched']}' : ''}'
          '${k == 'ev' && (m['to'] as List?)?.isNotEmpty == true ? '&to=${(m['to'] as List).join(',')}' : ''}';
      final j = await Api.call('/send$q', raw: body) as Map;
      if (j['sched'] != null) {
        m['out'] = 2;
      } else {
        m.remove('out');
        m.remove('err');
        m.remove('sched');
      }
      await Store.put(m);
      _bump();
    } on ApiErr catch (e) {
      if (e.error == 'toolarge' || e.status == 413 || e.status == 403) {
        await Store.delMsg(m['id']);
        _bump();
        lastError = e.status == 403 ? 'ما تقدر ترسل في هذي المحادثة' : 'الملف كبير، جرّب أقصر أو أصغر';
        notifyListeners();
      }
    } catch (_) {}
  }

  String? lastError;

  bool _outboxBusy = false;
  Future<void> retryOutbox() async {
    if (_outboxBusy || Config.demo || !joined) return;
    _outboxBusy = true;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final m in await Store.all()) {
        if (m['out'] == 2 && ((m['sched'] as num?) ?? 0) <= now) {
          m.remove('out');
          m.remove('sched');
          await Store.put(m);
        } else if (m['out'] == 1 || m['out'] == true) {
          await _upload(m);
        }
      }
    } finally {
      _outboxBusy = false;
    }
  }

  /// شافها / سمعها
  Future<void> markRead(List<Map<String, dynamic>> ms) async {
    final items = <Map<String, dynamic>>[];
    for (final m in ms) {
      final r = List<String>.from((m['r'] as List?) ?? []);
      if (m['s'] == me || r.contains(me)) continue;
      m['r'] = [...r, me];
      items.add({'id': m['id'], 'chat': m['chat'], 's': m['s']});
      await Store.put(m);
    }
    if (items.isNotEmpty) {
      Api.post('/rcpt', {'member': me, 's': 2, 'items': items}).catchError((_) => <String, dynamic>{});
      _bump();
    }
  }

  Future<void> listened(Map<String, dynamic> m) async {
    if (m['s'] == me) return;
    Api.post('/rcpt', {'member': me, 's': 3, 'items': [{'id': m['id'], 'chat': m['chat'], 's': m['s']}]}).catchError((_) => <String, dynamic>{});
  }

  Future<void> react(Map<String, dynamic> m, String e) async {
    final re = Map<String, dynamic>.from((m['re'] as Map?) ?? {});
    final off = re[me] == e;
    if (off) {
      re.remove(me);
    } else {
      re[me!] = e;
    }
    m['re'] = re;
    await Store.put(m);
    _bump();
    final id = rid(12);
    final rec = {'id': id, 'chat': m['chat'], 's': me, 'k': 'react', 't': DateTime.now().millisecondsSinceEpoch, 're': m['id'], 'e': off ? '' : e, 'out': 1, 'st': {}, 'r': [me]};
    await Store.put(rec);
    try {
      final body = await Crypt.enc(Crypt.pack({'re': m['id'], 'e': off ? '' : e}, null));
      await Api.call('/send?member=${Uri.encodeComponent(me!)}&chat=${Uri.encodeComponent(m['chat'])}&id=$id&kind=react', raw: body);
      rec.remove('out');
      await Store.put(rec);
    } catch (_) {}
  }

  /// نجوم هالشهر: كم ⭐ جتني على رسايلي
  Future<int> starsThisMonth(String who) async {
    final now = DateTime.now(), m0 = DateTime(now.year, now.month).millisecondsSinceEpoch;
    var n = 0;
    for (final c in chatsFor(who)) {
      for (final m in await Store.chat(c)) {
        if (m['s'] == who && (m['t'] as num) >= m0) n += ((m['re'] as Map?) ?? {}).values.where((v) => v == '⭐').length;
      }
    }
    return n;
  }

  static int streakOf(List<Map<String, dynamic>> ms) {
    final days = <String>{};
    for (final m in ms) {
      final d = DateTime.fromMillisecondsSinceEpoch((m['t'] as num).toInt());
      days.add('${d.year}-${d.month}-${d.day}');
    }
    var d = DateTime.now();
    String key() => '${d.year}-${d.month}-${d.day}';
    if (!days.contains(key())) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (days.contains(key())) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  Future<void> leave({bool tell = true}) async {
    try {
      if (tell) await Api.post('/leave', {});
    } catch (_) {}
    await Store.wipeAll();
    acct = null;
    prof = {'name': '', 'members': {}};
    roles = [];
    fam = {};
    devMembers = [];
    devTrusted = [];
    me = null;
    Api.token = null;
    notifyListeners();
  }

  static String jsonStr(Object o) => jsonEncode(o);
}
