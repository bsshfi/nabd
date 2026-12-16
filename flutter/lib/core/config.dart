/// نبض | NABD — الإعدادات العامة (نفس config.js في نسخة الويب)
class Config {
  static const version = '6.0.0';
  static const site = 'https://nabd.wamdarc.com';
  static const api = 'https://nabd-api.bsshfi.workers.dev';
  static const mail = 'nabd@wamdarc.com';
  /// رابط المشاركة الذكي: يودّي كل جهاز لمتجره
  static const get = '$site/get';
  /// نسخة عرض للقطات الشاشة الآلية (بدون سيرفر)
  static const demo = bool.fromEnvironment('DEMO');
}
