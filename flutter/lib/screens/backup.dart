import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/api.dart';
import '../core/backup.dart';
import '../core/share.dart';
import '../core/state.dart';
import '../core/store.dart';
import '../theme.dart';

/* نبض — شاشة النسخ الاحتياطي (نفس الويب: Google Drive + كود العائلة + نسخة كاملة على الجهاز + التذكير) */

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override
  State<BackupScreen> createState() => _BackupState();
}

class _BackupState extends State<BackupScreen> {
  S get s => S.I;
  final kinds = <String>{'text', 'photo', 'voice', 'draw'};
  String? busy; // gd · file · restore
  String gdMsg = '';
  int total = 0, size = 0;

  @override
  void initState() {
    super.initState();
    _size();
  }

  Future<void> _size() async {
    final all = await Store.all();
    var b = 0;
    for (final m in all) {
      final f = Store.mediaFile(m['id']);
      if (f.existsSync()) b += f.lengthSync();
      b += (((m['text'] as String?) ?? '').length * 2);
    }
    if (mounted) {
      setState(() {
        total = all.length;
        size = (b * 1.35).round();
      });
    }
  }

  String _mb(num b) => b < 1048576 ? '${arNum((b / 1024).round())} ك.ب' : '${arNum(double.parse((b / 1048576).toStringAsFixed(1)))} م.ب';

  bool get _parentT => s.isParent(s.me) && s.devTrusted.contains(s.me);
  bool get _admin => s.isAdmin(s.me) || _parentT;

  /* ----- Drive ----- */
  Future<void> _gdBackup() async {
    final o = Backup.gdOpt;
    if (o['chats'] != true && o['media'] != true) toast(context, '🔑 بننسخ الكود والأفراد بس');
    setState(() {
      busy = 'gd';
      gdMsg = 'نجهّز النسخة…';
    });
    try {
      await GDrive.signIn();
      if (mounted) setState(() => gdMsg = 'نرفعها لـ Drive…');
      final n = await Backup.toDrive();
      if (mounted) toast(context, '☁️ انحفظت في Google Drive (${arNum(n)} رسالة)', ms: 3500);
    } catch (e) {
      if (mounted) toast(context, e is BkErr ? e.msg : 'ما قدرنا ننسخ على Drive', ms: 3500);
    }
    if (mounted) setState(() => busy = null);
  }

  Future<void> _gdRestore() async {
    try {
      await GDrive.signIn();
    } catch (e) {
      if (mounted) toast(context, e is BkErr ? e.msg : 'ما تم الدخول لـ Google');
      return;
    }
    if (!mounted) return;
    final f = await pickFromDrive(context);
    if (f == null || !mounted) return;
    setState(() => busy = 'restore');
    try {
      final n = await Backup.import(f, onlyChats: Backup.deviceChats());
      if (mounted) toast(context, '☁️ رجعت ${arNum(n)} رسالة من Drive ✓', ms: 3500);
      s.refresh();
    } catch (e) {
      if (mounted) toast(context, e is BkErr ? e.msg : 'النسخة هذي ما تنفع');
    }
    if (mounted) setState(() => busy = null);
    _size();
  }

  /* ----- ملف على الجهاز ----- */
  Future<void> _export() async {
    if (kinds.isEmpty) return toast(context, 'اختر شي واحد على الأقل');
    setState(() => busy = 'file');
    try {
      final (f, n) = await Backup.build(kinds.toList());
      final r = await shareIt(context, ShareParams(files: [XFile(f.path, mimeType: 'application/json')], title: 'نسخة نبض'));
      if (r.status != ShareResultStatus.dismissed) {
        await Store.set('lastBackup', DateTime.now().millisecondsSinceEpoch);
        if (mounted) toast(context, 'انحفظت النسخة ✓ (${arNum(n)} رسالة)', ms: 3500);
      }
    } catch (_) {
      if (mounted) toast(context, 'ما قدرنا نجهز النسخة');
    }
    if (mounted) setState(() => busy = null);
  }

  Future<void> _importFile() async {
    final p = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = p?.files.single.path;
    if (path == null || !mounted) return;
    setState(() => busy = 'restore');
    try {
      final n = await Backup.import(File(path));
      if (mounted) toast(context, 'رجعت ${arNum(n)} رسالة ✓', ms: 3500);
      s.refresh();
    } catch (e) {
      if (mounted) toast(context, e is BkErr ? e.msg : 'الملف هذا ما ينفع');
    }
    if (mounted) setState(() => busy = null);
    _size();
  }

  Future<void> _reminder() async {
    final on = Store.get('reminder') != true;
    try {
      await Api.post('/reminder', {'on': on});
      await Store.set('reminder', on);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) toast(context, 'ما فيه اتصال');
    }
  }

  Widget _card(List<Widget> c) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: C.line), boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 16, offset: Offset(0, 6))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: c),
      );

  Widget _head(Widget icon, String t, String sub) => Row(children: [
        icon,
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            Text(sub, style: const TextStyle(fontSize: 12.5, color: C.muted)),
          ]),
        ),
      ]);

  Widget _tog(String t, String sub, bool on, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                Text(sub, style: const TextStyle(fontSize: 12, color: C.muted)),
              ]),
            ),
            Switch(value: on, activeColor: C.brand, onChanged: (_) => onTap()),
          ]),
        ),
      );

  Widget _chk(String t, bool v, ValueChanged<bool> on, {bool enabled = true}) => InkWell(
        onTap: enabled ? () => on(!v) : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            SizedBox(width: 26, height: 26, child: Checkbox(value: v, activeColor: C.brand, onChanged: enabled ? (x) => on(x ?? false) : null)),
            const SizedBox(width: 6),
            Expanded(child: Text(t, style: const TextStyle(fontSize: 14))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final gl = Backup.gdLast, go = Backup.gdOpt, em = GDrive.email ?? '';
    final last = Store.get('lastBackup') as num?;
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(title: const Text('النسخ الاحتياطي', style: TextStyle(fontWeight: FontWeight.w800)), backgroundColor: C.bg, surfaceTintColor: Colors.transparent),
      body: ListView(padding: EdgeInsets.fromLTRB(16 + wideGap(context), 4, 16 + wideGap(context), 32), children: [
        if (_parentT && GDrive.ready)
          _card([
            _head(
              Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFEAF4FF), borderRadius: BorderRadius.circular(14)), child: const Center(child: Text('☁️', style: TextStyle(fontSize: 24)))),
              'Google Drive',
              gl != null ? 'آخر نسخة: ${fmtDate(((gl['t'] as num?) ?? 0).toInt())} · ${arNum((gl['n'] as num?) ?? 0)} رسالة' : 'ما فيه نسخة على Drive بعد',
            ),
            if (em.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  Expanded(child: Text('✓ تم الربط بـ $em', style: const TextStyle(fontSize: 12.5, color: Color(0xFF1E8E4A), fontWeight: FontWeight.w600))),
                  GestureDetector(
                    onTap: () async {
                      await GDrive.signOut();
                      if (mounted) setState(() {});
                    },
                    child: const Text('فصل', style: TextStyle(fontSize: 12.5, color: C.muted, decoration: TextDecoration.underline)),
                  ),
                ]),
              ),
            const SizedBox(height: 10),
            _chk('🔑 كود العائلة والأفراد', true, (_) {}, enabled: false),
            const SizedBox(height: 6),
            _chk('💬 المحادثات والصوتيات', go['chats'] == true, (v) => setState(() => Store.set('gdOpt', {...go, 'chats': v}))),
            const SizedBox(height: 6),
            _chk('🖼️ الصور والرسومات', go['media'] == true, (v) => setState(() => Store.set('gdOpt', {...go, 'media': v}))),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(flex: 3, child: Btn(busy == 'gd' ? gdMsg : '☁️ نسخ احتياطي Google Drive', busy: busy == 'gd', onTap: busy != null ? null : _gdBackup)),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: Btn('استرجاع', line: true, busy: busy == 'restore', onTap: busy != null ? null : _gdRestore)),
            ]),
            const SizedBox(height: 6),
            _tog('تذكير بالنسخة كل أسبوع', 'يطلع لك زر في الرئيسية لما تصير النسخة أقدم من أسبوع', Store.get('gdOn') == true, () {
              final on = Store.get('gdOn') != true;
              Store.set('gdOn', on);
              setState(() {});
              if (on) toast(context, '🔔 بنذكرك كل أسبوع في الرئيسية');
            }),
            const Text('النسخة تنحفظ في حسابك الشخصي في Google Drive، داخل مجلد «نبض — نسخ احتياطية»، وتروح من جوالك لـ Google مباشرة، وما تنرفع أي نسخة على خوادمنا. ونبض يقدر يشوف بس الملفات اللي سواها، ويخلي آخر ٦ نسخ. وفي النسخة كود العائلة، فلا تشارك الملف مع أحد.',
                style: TextStyle(fontSize: 12, color: C.muted, height: 1.6)),
          ]),
        if (_admin)
          _card([
            _head(
              Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFFFF1D6), borderRadius: BorderRadius.circular(14)), child: const Center(child: Text('🔑', style: TextStyle(fontSize: 22)))),
              'كود العائلة',
              'يرجّع المجموعة لأي جهاز انحذف منه التطبيق',
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line, width: 1.5)),
              child: Text('${s.acct?['code'] ?? '—'}', textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Btn('نسخ الكود', small: true, onTap: () {
                  Clipboard.setData(ClipboardData(text: '${s.acct?['code'] ?? ''}'));
                  toast(context, 'انتسخ ✓');
                }),
              ),
              const SizedBox(width: 8),
              Expanded(child: Btn('مشاركة', small: true, line: true, onTap: () => shareIt(context, ShareParams(text: 'انضم لعائلتنا في نبض 💜\nالكود: ${s.acct?['code']}\nhttps://nabd.wamdarc.com')))),
            ]),
            const SizedBox(height: 8),
            const Text('يرجّع الأفراد والأسماء والصور الرمزية والإعدادات. احفظه في مكان آمن.', style: TextStyle(fontSize: 12, color: C.muted)),
          ]),
        _card([
          _head(
            Container(width: 44, height: 44, decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(14)), child: const Center(child: Text('📱', style: TextStyle(fontSize: 22)))),
            'نسخة كاملة على جهازك',
            Platform.isIOS ? 'ملف واحد: اختر «حفظ في الملفات» ثم iCloud Drive' : 'ملف واحد تحفظه في جوالك أو في الملفات',
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 3.6,
            children: [
              for (final k in const [('text', 'الرسائل'), ('photo', 'الصور'), ('voice', 'الصوتيات'), ('draw', 'الرسومات')])
                _chk(k.$2, kinds.contains(k.$1), (v) => setState(() => v ? kinds.add(k.$1) : kinds.remove(k.$1))),
            ],
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('آخر نسخة: ${last != null ? fmtDate(last.toInt()) : 'ما فيه'}', style: const TextStyle(fontSize: 12, color: C.muted))),
            Text(total > 0 ? 'الحجم: ${_mb(size)} · ${arNum(total)} رسالة' : '…', style: const TextStyle(fontSize: 12, color: C.muted)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(flex: 3, child: Btn('حفظ نسخة كاملة', busy: busy == 'file', onTap: busy != null ? null : _export)),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: Btn('استرجاع من ملف', line: true, onTap: busy != null ? null : _importFile)),
          ]),
          const SizedBox(height: 8),
          const Text('الرسائل ما تنحفظ في السيرفر، فهذي النسخة هي الطريقة الوحيدة لترجيعها لو انحذف التطبيق.', style: TextStyle(fontSize: 12, color: C.muted, height: 1.6)),
        ]),
        if (s.isParent(s.me) || _admin)
          _card([
          _tog('تذكير أسبوعي بالنسخ', 'إشعار كل جمعة الساعة ٨ مساءً', Store.get('reminder') == true, _reminder),
        ]),
      ]),
    );
  }
}

/// قائمة النسخ في Drive، ونرجّع ملف اللي يختاره
Future<File?> pickFromDrive(BuildContext context) => showModalBottomSheet<File>(
      context: context,
      backgroundColor: C.bg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => const _DrivePick(),
    );

class _DrivePick extends StatefulWidget {
  const _DrivePick();
  @override
  State<_DrivePick> createState() => _DrivePickState();
}

class _DrivePickState extends State<_DrivePick> {
  List<Map<String, dynamic>>? l;
  String? err;
  int? loading;

  @override
  void initState() {
    super.initState();
    GDrive.list().then((x) {
      if (mounted) setState(() => l = x);
    }, onError: (e) {
      if (mounted) setState(() => err = e is BkErr ? e.msg : 'ما قدرنا نوصل لـ Drive');
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Expanded(child: Text('☁️ نسخك في Drive', style: TextStyle(fontFamily: 'Baloo', fontSize: 22, fontWeight: FontWeight.w800))),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: C.muted)),
            ]),
            if (err != null)
              Padding(padding: const EdgeInsets.all(16), child: Text(err!, textAlign: TextAlign.center, style: const TextStyle(color: C.danger)))
            else if (l == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: C.brand)))
            else if (l!.isEmpty)
              const Padding(padding: EdgeInsets.all(24), child: Text('ما فيه نسخ في Drive لحد الحين', textAlign: TextAlign.center, style: TextStyle(color: C.muted)))
            else
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (var i = 0; i < l!.length; i++)
                    () {
                      final f = l![i], ap = Map<String, dynamic>.from((f['appProperties'] as Map?) ?? {});
                      final t = DateTime.tryParse('${f['createdTime']}')?.millisecondsSinceEpoch ?? 0;
                      final sz = int.tryParse('${f['size'] ?? 0}') ?? 0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: loading != null
                                ? null
                                : () async {
                                    setState(() => loading = i);
                                    try {
                                      final file = await GDrive.download(f['id']);
                                      if (context.mounted) Navigator.pop(context, file);
                                    } catch (_) {
                                      if (mounted) setState(() => loading = null);
                                      if (context.mounted) toast(context, 'ما قدرنا نفتح النسخة');
                                    }
                                  },
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(children: [
                                const Text('☁️', style: TextStyle(fontSize: 28)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(loading == i ? 'نحمّل النسخة…' : '${fmtDate(t)} · ${fmtTime(t)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text('${ap['n'] != null ? '${arNum(int.tryParse('${ap['n']}') ?? 0)} رسالة · ' : ''}${sz < 1048576 ? '${arNum((sz / 1024).round())} ك.ب' : '${(sz / 1048576).toStringAsFixed(1)} م.ب'}${i == 0 ? ' · الأحدث' : ''}',
                                        style: const TextStyle(fontSize: 12.5, color: C.muted)),
                                  ]),
                                ),
                                const Icon(Icons.chevron_left_rounded, color: C.soft),
                              ]),
                            ),
                          ),
                        ),
                      );
                    }(),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}
