/* إحصائيات ومض آرك — عدّاد استخدام مجهول، ملف مشترك بين التطبيقات والموقع (الإصدار 3).
   يرسل فقط: اسم التطبيق، معرّف عشوائي يولّده الجهاز، نوع النسخة (متصفح أو مضاف للشاشة الرئيسية)،
   نوع الجهاز وإصدار نظامه، رقم إصدار التطبيق، اللغة، وهل التطبيق مفتوح الآن.
   وإذا صار خطأ برمجي يرسل نصّه ومكانه في الكود (بدون أي بيانات من المستخدم) عشان نصلحه.
   لا أسماء ولا موقع جغرافي ولا كوكيز. الاستخدام: <script src="wamd-stats.js" data-app="nabd" defer></script> */
(function () {
  'use strict';
  var me = document.currentScript, APP = (me && me.getAttribute('data-app')) || '';
  // الخادم الافتراضي push-wamdarc، ويقدر أي تطبيق يحدد خادم ثاني بـ data-api
  var API = (me && me.getAttribute('data-api')) || 'https://push-wamdarc.bsshfi.workers.dev/hit';
  var HB = 30;   // نبضة كل ٣٠ ثانية والتطبيق قدامك، عشان «متصل الآن» يكون دقيق
  if (!APP || !window.fetch) return;
  var dev = '';
  try {
    dev = localStorage.getItem('wamd-dev') || '';
    if (!/^[a-z0-9]{8,32}$/.test(dev)) {
      var a = new Uint8Array(10); (window.crypto || window.msCrypto).getRandomValues(a);
      dev = Array.prototype.map.call(a, function (b) { return ('0' + b.toString(36)).slice(-2); }).join('');
      localStorage.setItem('wamd-dev', dev);
    }
  } catch (e) { return; }
  var ua = navigator.userAgent, m;
  var ios = /iphone|ipad|ipod/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  var plat = ios ? 'ios' : /android/i.test(ua) ? 'android' : 'desktop';
  var osv = '';
  if (ios && (m = /OS (\d+)[_.](\d+)/.exec(ua))) osv = m[1] + '.' + m[2];
  else if (ios && (m = /Version\/(\d+)(?:\.(\d+))?/.exec(ua))) osv = m[1] + (m[2] ? '.' + m[2] : '');
  else if ((m = /Android (\d+(?:\.\d+)?)/.exec(ua))) osv = m[1];
  else if (/Windows/.test(ua)) osv = 'win'; else if (/Mac OS X/.test(ua)) osv = 'mac'; else if (/Linux/.test(ua)) osv = 'linux';
  // النسخة: web = متصفح، pwa = مضاف للشاشة الرئيسية
  var inst = (window.matchMedia && matchMedia('(display-mode: standalone)').matches) || navigator.standalone === true;
  var ch = inst ? 'pwa' : 'web';
  var ver = '';
  // رقم الإصدار من اسم ذاكرة التطبيق (مثل falaq-1.9) حتى ما يحتاج تعديل مع كل تحديث
  try {
    if (window.caches) caches.keys().then(function (ks) {
      var re = new RegExp('^' + APP + '-v?(\\d+(?:\\.\\d+)*)$');
      ks.forEach(function (k) { var x = re.exec(k); if (x) ver = x[1]; });
    });
  } catch (e) {}
  function body(ev) {
    return JSON.stringify({ app: APP, dev: dev, ev: ev, ch: ch, inst: inst ? 1 : 0, plat: plat, osv: osv, ver: ver, hb: HB,
      lang: document.documentElement.lang === 'en' ? 'en' : 'ar', path: APP === 'site' ? location.pathname : '' });
  }
  function send(ev) {
    var b = body(ev);
    // عند الخروج: sendBeacon يوصل حتى لو انقفل التطبيق
    if (ev === 'bye' && navigator.sendBeacon) { try { if (navigator.sendBeacon(API, new Blob([b], { type: 'text/plain' }))) return; } catch (e) {} }
    try { fetch(API, { method: 'POST', body: b, keepalive: true, mode: 'cors', credentials: 'omit', headers: { 'Content-Type': 'text/plain' } }).catch(function () {}); } catch (e) {}
  }
  var hiddenAt = 0, gone = false, timer = 0;
  function beat() { if (document.visibilityState === 'visible') send('beat'); }
  function startBeats() { clearInterval(timer); timer = setInterval(beat, HB * 1000); }
  setTimeout(function () { send('open'); startBeats(); }, 1200);   // بعد ما يجهز رقم الإصدار
  function leave() { if (gone) return; gone = true; hiddenAt = Date.now(); clearInterval(timer); send('bye'); }
  document.addEventListener('visibilitychange', function () {
    if (document.visibilityState !== 'visible') return leave();
    // الرجوع للتطبيق بعد ٣٠ دقيقة أو أكثر يُحسب فتحة جديدة
    gone = false;
    send(hiddenAt && Date.now() - hiddenAt > 30 * 60e3 ? 'open' : 'beat');
    startBeats();
  });
  addEventListener('pagehide', leave);

  /* الأخطاء: نص الخطأ والملف والسطر فقط، بحد أعلى ١٠ في كل فتحة، ونفس الخطأ مرة وحدة */
  var ERR = API.replace(/\/hit$/, '/err'), sentErr = {}, nErr = 0;
  function report(msg, src, line, stack) {
    msg = String(msg || '').slice(0, 300);
    if (!msg || nErr >= 10 || /^Script error\.?$/i.test(msg) || /extension:\/\//.test(src || '')) return;
    var k = msg + '|' + src + '|' + line; if (sentErr[k]) return; sentErr[k] = 1; nErr++;
    var b = JSON.stringify({ app: APP, dev: dev, msg: msg, src: String(src || '').slice(0, 200), line: line || 0, stack: String(stack || '').slice(0, 1200), ver: ver, ch: ch, plat: plat, first: 1 });
    try { fetch(ERR, { method: 'POST', body: b, keepalive: true, mode: 'cors', credentials: 'omit', headers: { 'Content-Type': 'text/plain' } }).catch(function () {}); } catch (e) {}
  }
  addEventListener('error', function (e) { if (e && e.message) report(e.message, e.filename, e.lineno, e.error && e.error.stack); });
  addEventListener('unhandledrejection', function (e) {
    var r = e && e.reason; if (!r) return;
    var msg = r.message ? (r.name ? r.name + ': ' : '') + r.message : String(r);
    if (/AbortError|NetworkError|Failed to fetch|Load failed/i.test(msg)) return;   // انقطاع النت مو خطأ في الكود
    report(msg, '', 0, r.stack);
  });
})();
