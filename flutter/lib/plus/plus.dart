import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/remote.dart';
import '../core/state.dart';
import '../core/store.dart';

/* ✚ نبض بلس — شراء مرة وحدة من الأب أو الأم يفتح لكل أجهزة العائلة (آيفون وأندرويد).
   الحالة تجي من السيرفر داخل fam['plus'] وتنحفظ على الجهاز، فتشتغل بدون نت.
   السعر يُقرأ من المتجر نفسه دايماً، والعروض (العيد والمناسبات) نصها من لوحة الإدارة وسعرها من المتجر. */

class PlusOffer {
  final String title, sub, e;
  final int to;
  final double base;
  const PlusOffer(this.title, this.sub, this.e, this.to, this.base);
}

class Plus extends ChangeNotifier {
  static final Plus I = Plus._();
  Plus._();
  static const id = 'com.wamdarc.nabd.plus';

  /// نسخة عرض للقطات: نبدّل بين «مقفول» و«مفتوح»
  static bool? demoOn;
  static PlusOffer? demoOffer;
  static double demoPrice = 19.99;

  static S get _s => S.I;
  static Map<String, dynamic> get info => Map<String, dynamic>.from((_s.fam['plus'] as Map?) ?? {});
  static bool get on {
    if (Config.demo && demoOn != null) return demoOn!;
    final p = info, u = (p['until'] as num?) ?? 0;
    return p['on'] == true && (u == 0 || u > DateTime.now().millisecondsSinceEpoch);
  }

  /// الشراء متاح في نسخة App Store ونسخة Google Play فقط (نسخة الـAPK التجريبية لا)
  static bool get hasStore => Config.demo || Platform.isIOS || Remote.isPlay;

  /// اللي يشتري: الأب أو الأم أو مشرف على جهاز موثوق. العيال ما يشوفون أي زر شراء
  static bool get canBuy => (_s.isParent(_s.me) || _s.isAdmin(_s.me)) && _s.devTrusted.contains(_s.me);

  ProductDetails? product;
  PlusOffer? offer;
  String? sid; // رقم العائلة (للدعم والهدايا)

  /// عدد أفراد العائلة العادية (0 = بدون حد، والرقم من لوحة الإدارة)، ومع بلس لين [max]
  static int free = 0;
  static const max = 20;
  static Future<int> loadFree() async {
    if (Config.demo) return free;
    try {
      free = ((await Api.get('/plus/free'))['free'] as num?)?.toInt() ?? 0;
    } catch (_) {}
    return free;
  }
  bool busy = false, loading = false;
  String? note; // رسالة للشاشة
  bool _started = false;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  DateTime? _loadedAt;

  void start() {
    if (_started || Config.demo || !hasStore) return;
    _started = true;
    _sub = InAppPurchase.instance.purchaseStream.listen(_onPurchases, onError: (_) => _done('صار خطأ في المتجر، جرّب مرة ثانية'));
    _retry();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  /* ---------- السعر والعرض ---------- */
  Future<void> load({bool force = false}) async {
    if (Config.demo) {
      offer = demoOffer;
      sid ??= 'A1B2-C3D4';
      notifyListeners();
      return;
    }
    if (loading || (!force && _loadedAt != null && DateTime.now().difference(_loadedAt!).inMinutes < 10 && (product != null || !hasStore))) return;
    loading = true;
    notifyListeners();
    await Future.wait([_info(), if (hasStore) _price()]);
    loading = false;
    _loadedAt = DateTime.now();
    notifyListeners();
  }

  Future<void> _info() async {
    try {
      final r = await Api.get('/plus');
      sid = r['sid'] as String?;
      free = ((r['free'] as num?) ?? 0).toInt();
      final o = r['offer'] as Map?;
      offer = o == null ? null : PlusOffer('${o['title'] ?? ''}', '${o['sub'] ?? ''}', '${o['e'] ?? ''}', ((o['to'] as num?) ?? 0).toInt(), ((o['base'] as num?) ?? 0).toDouble());
      if (r['plus'] is Map) await _apply(Map<String, dynamic>.from(r['plus'] as Map));
    } catch (_) {}
  }

  Future<void> _price() async {
    try {
      if (!await InAppPurchase.instance.isAvailable()) return;
      final r = await InAppPurchase.instance.queryProductDetails({id});
      if (r.productDetails.isNotEmpty) product = r.productDetails.first;
    } catch (e) {
      debugPrint('plus price: $e');
    }
  }

  String? get price => Config.demo ? '${demoPrice.toStringAsFixed(2)} ر.س' : product?.price;

  /// السعر العادي مشطوب: يطلع بس إذا سعر المتجر الحين أقل منه فعلاً (وبالريال، لأن السعر العادي المحفوظ بالريال)
  ({String was, int off})? get discount {
    final base = offer?.base ?? 0, cur = Config.demo ? 'SAR' : product?.currencyCode, raw = Config.demo ? demoPrice : product?.rawPrice;
    if (base <= 0 || raw == null || cur != 'SAR' || raw >= base - .01) return null;
    return (was: base.toStringAsFixed(2), off: ((1 - raw / base) * 100).round());
  }

  /* ---------- الشراء ---------- */
  Future<void> buy() async {
    if (busy || Config.demo || !canBuy) return;
    if (product == null) await load(force: true);
    final p = product;
    if (p == null) return _done('المتجر ما رد علينا. تأكد من النت وجرّب مرة ثانية');
    busy = true;
    note = null;
    notifyListeners();
    try {
      await InAppPurchase.instance.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: p));
    } catch (e) {
      _done('ما كمل الشراء، جرّب مرة ثانية');
    }
  }

  Timer? _restoreT;
  Future<void> restore() async {
    if (busy || Config.demo || !canBuy) return;
    busy = true;
    note = null;
    notifyListeners();
    _restoreT?.cancel();
    _restoreT = Timer(const Duration(seconds: 9), () {
      if (busy) _done('ما لقينا شراء سابق بحساب المتجر هذا');
    });
    try {
      await InAppPurchase.instance.restorePurchases();
    } catch (_) {
      _done('ما قدرنا نوصل للمتجر');
    }
  }

  void _done([String? m]) {
    _restoreT?.cancel();
    busy = false;
    note = m;
    notifyListeners();
  }

  Future<void> _onPurchases(List<PurchaseDetails> l) async {
    for (final p in l) {
      if (p.productID != id) {
        if (p.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(p);
        continue;
      }
      switch (p.status) {
        case PurchaseStatus.pending:
          note = 'الشراء ينتظر الموافقة من المتجر ⏳';
          notifyListeners();
        case PurchaseStatus.canceled:
          if (p.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(p);
          _done();
        case PurchaseStatus.error:
          if (p.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(p);
          _done('ما كمل الشراء، وما انخصم منك شي');
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final c = <String, dynamic>{'store': Platform.isIOS ? 'apple' : 'google', 'data': Platform.isIOS ? p.verificationData.serverVerificationData : p.verificationData.localVerificationData};
          if (p is GooglePlayPurchaseDetails) c['sig'] = p.billingClientPurchase.signature;
          // نحفظ الإيصال أول، عشان لو انقطع النت نفعّله بعدين وما يضيع على المشتري
          await Store.set('plusClaim', c);
          final r = await _claim(c);
          if (r != 'net' && p.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(p);
      }
    }
  }

  /// يرجّع: ok · net (نعيد المحاولة) · no (مرفوض)
  Future<String> _claim(Map<String, dynamic> c) async {
    final who = canBuy ? _s.me : _s.devTrusted.where((x) => _s.isParent(x)).firstOrNull;
    if (who == null || !_s.joined) return 'net';
    try {
      final r = await Api.post('/plus/claim', {'member': who, ...c});
      await Store.del('plusClaim');
      await _apply(Map<String, dynamic>.from(r['plus'] as Map));
      _done(on ? 'welcome' : null);
      return 'ok';
    } on ApiErr catch (e) {
      if (e.network || e.status >= 500 || e.error == 'nokey' || e.status == 401 || e.status == 404) {
        _done('تم الشراء ✓ وننتظر الاتصال عشان نفتحه للعائلة');
        return 'net';
      }
      await Store.del('plusClaim');
      _done(e.error == 'refunded'
          ? 'هذا الشراء رجع مبلغه من المتجر'
          : e.error == 'moved'
              ? 'هذا الشراء مستخدم في عائلة ثانية. راسلنا ونساعدك'
              : 'ما قدرنا نتأكد من الشراء. راسلنا على ${Config.mail}');
      return 'no';
    } catch (_) {
      _done('تم الشراء ✓ وننتظر الاتصال عشان نفتحه للعائلة');
      return 'net';
    }
  }

  Future<void> _retry() async {
    final c = Store.get('plusClaim');
    if (c is Map && _s.joined) await _claim(Map<String, dynamic>.from(c));
  }

  Future<void> _apply(Map<String, dynamic> p) async {
    _s.fam['plus'] = p;
    await Store.set('fam', _s.fam);
    _s.refresh();
  }
}
