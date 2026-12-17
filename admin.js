/* نبض | NABD — التطبيق (٢): الإعدادات، إدارة الأفراد، أجهزة العائلة، النسخ الاحتياطي */
(function (A) {
  'use strict';
  var S = A.S, $ = A.$, esc = A.esc, ic = A.ic, av = A.av, nm = A.nm;

  function head(title, back, pill) {
    return '<div class="row">' + (back === false ? '' : '<button class="icb" id="bk" aria-label="رجوع">' + ic('back') + '</button>') + '<h2 class="grow fd" style="font-size:' + (back === false ? 26 : 24) + 'px">' + title + '</h2>' + (pill ? '<span class="pill">' + pill + '</span>' : '') + '</div>';
  }
  function bindBack(fn) { var b = $('#bk'); if (b) b.onclick = fn; }
  function canAdmin() { return A.isAdmin(S.me); }

  /* ================= الإعدادات ================= */

  /* ----- قسم نبض في الإعدادات (مثل سهم وفلق) ----- */
  var LTI = {
    phone: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="2.5" width="12" height="19" rx="2.5"/><path d="M12 9v6M9 12h6"/></svg>',
    update: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 12a8 8 0 1 1-2.3-5.7"/><path d="M20 4v4h-4"/></svg>',
    info: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5v.5"/></svg>',
    share: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 15V3M7.5 7.5 12 3l4.5 4.5"/><path d="M5 12v6a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-6"/></svg>',
    mail: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"><rect x="3" y="5.5" width="18" height="13" rx="2.5"/><path d="m4 7.5 8 6 8-6"/></svg>',
    shield: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3 4.5 6v5.5c0 4.6 3.2 8.2 7.5 9.5 4.3-1.3 7.5-4.9 7.5-9.5V6z"/><path d="m8.8 12 2.2 2.2 4.2-4.4"/></svg>'
  };
  var CHEV = '<svg class="chev" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m15 6-6 6 6 6"/></svg>';
  function logo(link) {
    var inner = '<img class="wl" src="icons/wamdarc-light.png" alt="WAMD ARC" width="132" height="21"><img class="wd" src="icons/wamdarc-dark.png" alt="WAMD ARC" width="132" height="21"><span dir="ltr">WAMDARC.COM</span>';
    return link ? '<a class="wamdf" href="https://wamdarc.com" target="_blank" rel="noopener" aria-label="WAMD ARC">' + inner + '</a>' : '<span class="wamdf" aria-label="WAMD ARC">' + inner + '</span>';
  }
  function aboutSheet(isP) {
    var row = function (e, t, d) { return '<div><span class="abi">' + e + '</span><span class="grow col" style="gap:0"><b>' + t + '</b><span class="small muted">' + d + '</span></span></div>'; };
    var sh = A.sheet('<div class="row"><span class="grow"></span><button class="icb flat" id="x" aria-label="إغلاق">' + ic('close') + '</button></div>' +
      '<div class="col center" style="gap:4px;text-align:center;margin-top:-18px"><img src="icons/apple-touch-icon.png" alt="" width="76" height="76" style="border-radius:20px;box-shadow:0 10px 24px rgba(0,0,0,.18)"><h2 class="fd" style="font-size:28px;margin:8px 0 0">نبض | NABD</h2><span class="small muted">الإصدار ' + CONFIG.VERSION + '</span></div>' +
      '<p style="margin:4px 0;text-align:center;line-height:1.8">تطبيق تواصل خاص بعائلتك وبس: الأب والأم والعيال في مكان واحد آمن، بالصوت والكتابة والرسم والصور. بدون غرباء، وبدون إعلانات.</p>' +
      '<span class="label">💬 التواصل</span><div class="list ab">' +
        row('🎤', 'رسائل صوتية', 'بضغطة وحدة، ومع مؤثرات تغيّر الصوت للعيال') +
        row('✍️', 'كتابة وردود سريعة', 'ردود جاهزة، وإيموجي كبيرة للعيال، ومساعدة خفيفة في الإملاء') +
        row('❤️', 'تفاعلات ونجوم', 'اضغط مطوّل على أي رسالة وتفاعل، والنجمة ⭐ لها احتفال') +
        row('👨‍👩‍👧', 'قروب العائلة والخاص', 'محادثة للعائلة كلها، ومحادثة خاصة مع كل واحد') + '</div>' +
      '<span class="label">🎨 للعيال</span><div class="list ab">' +
        row('🖌️', 'استوديو الرسم', 'فُرش شمع ولمعة وبخاخ ومائي، ومرآة تعكس الرسمة، وأشكال جاهزة') +
        row('🖍️', 'صفحات تلوين', '٤٤ صفحة من تراثنا والحيوانات والفضاء، وشخصيات العائلة، وصورتك') +
        row('💾', 'رسوماتي', 'الرسمة اللي ما خلصت تنحفظ لحالها وتكمّلها بعدين') +
        row('⭐', 'معرض النجوم', 'الرسومات اللي أخذت نجمة تنحفظ للأبد') +
        row('🔥', 'سلسلة الأيام', 'كم يوم ورا بعض وأنتم تتواصلون') + '</div>' +
      '<span class="label">👨‍👩‍👧 للأب والأم</span><div class="list ab">' +
        row('🌙', 'وضع النوم', 'ما توصل تنبيهات للعيال وقت النوم') +
        row('⏰', 'رسائل مجدولة', 'تكتبها الحين وتوصل بوقتها، ورسالة النوم الصوتية') +
        row('💓', 'النبضة', 'نداء يرن عند الطفل لين يرد') +
        row('📱', 'أجهزة العائلة', 'تشوف كل جهاز، وتحدّثه أو تحذفه، وتتحكم بالصلاحيات') +
        row('🎂', 'أعياد الميلاد', 'تذكير وبطاقة تهنئة بضغطة') + '</div>' +
      '<span class="label">🔐 الخصوصية</span><div class="list ab">' +
        row('🔒', 'تشفير بين أجهزتكم', 'الرسائل تتشفّر بمفتاح العائلة، وما نقدر نقرأها') +
        row('🗑️', 'ما تبقى في السيرفر', 'تنمسح أول ما توصل، وبحد أقصى ٣ أيام') +
        row('🚫', 'بدون إعلانات ولا تتبّع', 'ولا نبيع أي بيانات') + '</div>' +
      '<p class="ab-by">من تطوير</p>' + logo(isP) + '<p class="tiny muted" style="text-align:center;margin:2px 0 0">صُنع بحب في الرياض 🇸🇦</p>');
    $('#x', sh).onclick = function () { sh.remove(); };
  }
  function homeSheet() {
    if (A.standalone()) return A.toast('نبض مضاف للشاشة الرئيسية ✓');
    var ios = A.plat() === 'ios';
    var sh = A.sheet('<div class="row"><h2 class="grow" style="font-size:22px">إضافة إلى الشاشة الرئيسية</h2><button class="icb flat" id="x" aria-label="إغلاق">' + ic('close') + '</button></div>' +
      '<p class="small muted" style="margin:0">عشان يشتغل نبض مثل التطبيق، وتوصلك التنبيهات حتى وهو مقفل.</p>' +
      (ios ? '<ol class="steps"><li>افتح نبض في <b>Safari</b></li><li>اضغط زر المشاركة <b>⬆︎</b> تحت</li><li>اختر <b>«إضافة إلى الشاشة الرئيسية»</b></li><li>افتح نبض من الأيقونة الجديدة</li></ol>'
        : A.canInstall() ? '<button class="btn block" id="inst">📲 ثبّت نبض</button>' : '<ol class="steps"><li>افتح قائمة المتصفح <b>⋮</b></li><li>اختر <b>«تثبيت التطبيق»</b> أو <b>«إضافة إلى الشاشة الرئيسية»</b></li><li>افتح نبض من الأيقونة الجديدة</li></ol>'));
    $('#x', sh).onclick = function () { sh.remove(); };
    if ($('#inst', sh)) $('#inst', sh).onclick = function () { A.installPrompt().then(function (ok) { sh.remove(); if (ok) A.toast('انضاف نبض ✓'); }); };
  }
  A.settings = function () {
    S.view = 'settings';
    var admin = canAdmin(), parent = A.isParent(S.me) && S.dev.trusted.indexOf(S.me) >= 0, isP = A.isParent(S.me);
    var ids = A.live();
    var el = A.show(head('الإعدادات', false, admin ? (A.isOwner(S.me) ? 'المدير الأساسي' : A.fem(S.me) ? 'مشرفة' : 'مشرف') : parent ? 'وليّ أمر' : '') +
      '<div class="card col" style="gap:12px"><div class="row" style="gap:10px">' + A.grpIcon(44, 14) + '<span class="grow col" style="gap:0"><span class="row" style="align-items:baseline;gap:8px;flex-wrap:wrap"><span class="fd" style="font-size:22px;font-weight:800">' + esc(S.prof.name) + '</span><span class="tiny soft">منذ ' + A.fmtDate(S.fam.created || S.acct.created) + '</span></span><span class="tiny muted">القروب: ' + esc(A.grp().name) + '</span></span>' +
      (admin ? '<button class="btn sm ghost" id="edG">' + ic('pen') + ' تعديل</button>' : '') + '</div>' +
      '<div class="row" style="flex-wrap:wrap;gap:8px">' + ids.map(function (id) { return '<button data-m="' + id + '" aria-label="' + esc(nm(id)) + '" class="col center" style="gap:2px;width:62px">' + av(id, 48) + '<span class="tiny" style="max-width:62px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">' + esc(nm(id)) + '</span></button>'; }).join('') +
      (admin ? '<button id="addM" class="col center" style="gap:2px;width:62px"><span class="av" style="width:48px;height:48px;background:var(--accent-soft);color:var(--accent-ink)">' + ic('plus') + '</span><span class="tiny">إضافة</span></button>' : '') + '</div>' +
      (admin ? '<span class="tiny muted">اضغط على أي فرد لتعديل اسمه وصورته وصلاحياته</span>' : '') + '</div>' +
      (isP && S.fam.plus && S.fam.plus.on ? '<div class="list" id="plusL"><div><span style="font-size:22px;line-height:1">💜</span><span class="grow col" style="gap:0"><span>عائلتكم مشتركة في نبض بلس</span><span class="tiny muted">مزاياه في تطبيق الآيفون والأندرويد</span></span></div></div>' : '') +
      (admin ? '<div class="list"><button id="goDev">' + ic('phone') + '<span class="grow">أجهزة العائلة</span><span class="tiny muted">التحديث والحذف والصلاحيات</span>' + ic('back', 'style="transform:scaleX(-1);color:var(--soft)"') + '</button>' +
        '<button id="goLink">' + ic('key') + '<span class="grow">ربط جهاز جديد</span>' + ic('back', 'style="transform:scaleX(-1);color:var(--soft)"') + '</button></div>' : '') +
      (parent ? '<div class="list"><button id="goFp"><img src="icons/3d/house.png" alt="" style="width:24px;height:24px"><span class="grow">صورة العائلة في الرئيسية</span><span class="tiny muted">خلفية، ومين يطلع فيها</span>' + ic('back', 'style="transform:scaleX(-1);color:var(--soft)"') + '</button><button id="goBak">' + ic('down') + '<span class="grow">النسخ الاحتياطي' + (admin ? ' وكود العائلة' : '') + '</span>' + ic('back', 'style="transform:scaleX(-1);color:var(--soft)"') + '</button></div>' : '') +
      (!parent && !admin ? '<div class="list"><button id="goBak">' + ic('down') + '<span class="grow">النسخ الاحتياطي</span><span class="soft">' + ic('lock', 'style="width:16px;height:16px"') + '</span></button></div>' : '') +
      '<span class="label">التنبيهات</span><div class="list"><div id="nrow">' + ic('bell') + '<span class="grow" id="nst">…</span></div></div>' +
      '<span class="label">التخزين</span><div class="list"><div class="col" style="align-items:stretch;gap:8px"><span class="row" style="justify-content:space-between"><span>على هذا الجهاز</span><span class="small muted" id="sz">…</span></span><span class="bar"><i id="szb" style="display:block;width:0;background:var(--accent)"></i></span></div>' +
      '<div>' + ic('shield') + '<span class="grow col" style="gap:0"><span>الرسالة في السيرفر</span><span class="tiny muted">مشفّرة، وتنحذف أول ما توصل، وبحد أقصى ٣ أيام</span></span></div>' +
      '<div>' + ic('trash') + '<span class="grow col" style="gap:0"><span>الحذف التلقائي لهذا الجهاز</span><span class="tiny muted">' + autoDelText() + '</span></span></div></div>' +
      '<span class="label">المظهر</span><div class="seg" id="thm">' + [['auto', 'تلقائي'], ['light', 'فاتح'], ['dark', 'داكن']].map(function (t) { return '<button data-th="' + t[0] + '" class="' + (A.theme() === t[0] ? 'on' : '') + '">' + t[1] + '</button>'; }).join('') + '</div>' +
      '<span class="label">' + esc(nm(S.me)) + '</span><div class="list">' +
      (admin ? '' : '<button id="myAv">' + av(S.me, 28) + '<span class="grow">' + (parent ? 'تغيير اسمي وصورتي' : 'تغيير صورتي') + '</span></button>') +
      (parent ? '<button id="chPin">' + ic('lock') + '<span class="grow">تغيير رمزي السري</span></button>' : '') +
      '<button id="swp">' + ic('swap') + '<span class="grow">تبديل الشخص</span>' + (parent ? '' : '<span class="soft">' + ic('lock', 'style="width:16px;height:16px"') + '</span>') + '</button>' +
      '<button id="out" style="color:var(--danger)">' + ic('close') + '<span class="grow">خروج ' + esc(nm(S.me)) + ' من هذا الجهاز</span>' + (parent ? '' : '<span class="soft">' + ic('lock', 'style="width:16px;height:16px"') + '</span>') + '</button></div>' +
      // نبض: الأب والأم يشوفون كل شي، والعيال «حول التطبيق» بس (ما يطلعون برّا التطبيق)
      '<span class="label">نبض | NABD</span><div class="list lt">' +
      '<button id="about"><span class="lti" style="background:linear-gradient(135deg,#7FA6C6,#4E7AA3)">' + LTI.info + '</span><span class="grow">حول التطبيق</span>' + CHEV + '</button>' +
      (isP ? '<button id="shareApp"><span class="lti" style="background:linear-gradient(135deg,#FEAE47,#F0761C)">' + LTI.share + '</span><span class="grow">مشاركة التطبيق</span>' + CHEV + '</button>' +
        '<button id="contact"><span class="lti" style="background:linear-gradient(135deg,#4FC79A,#21875F)">' + LTI.mail + '</span><span class="grow">تواصل معنا</span>' + CHEV + '</button>' +
        '<button id="privacy"><span class="lti" style="background:linear-gradient(135deg,#9D7BEA,#6A45C9)">' + LTI.shield + '</span><span class="grow">سياسة الخصوصية</span>' + CHEV + '</button>' : '') + '</div>' +
      '<span class="label">التطبيق</span><div class="list lt">' +
      (isP || !A.standalone() ? '<button id="addHome"><span class="lti" style="background:linear-gradient(135deg,#FF9A3D,#D9620C)">' + LTI.phone + '</span><span class="grow">إضافة للشاشة الرئيسية</span>' + CHEV + '</button>' : '') +
      '<button id="upd"><span class="lti" style="background:linear-gradient(135deg,#5AC8FA,#2C7FD6)">' + LTI.update + '</span><span class="grow">البحث عن تحديثات</span><span class="small muted ltr">' + CONFIG.VERSION + '</span>' + CHEV + '</button></div>' +
      '<div class="setfoot"><b>نبض | NABD — الإصدار ' + CONFIG.VERSION + '</b>' + logo(isP) + '</div>' + A.tabBar('gear'), 'v2');
    bindBack(A.home);
    el.querySelectorAll('[data-m]').forEach(function (b) { b.onclick = function () { if (admin) memberSheet(b.dataset.m); }; });
    if ($('#addM')) $('#addM').onclick = addMember;
    if ($('#goDev')) $('#goDev').onclick = A.devices;
    if ($('#goLink')) $('#goLink').onclick = linkSheet;
    if ($('#goBak')) $('#goBak').onclick = parent || admin ? function () { A.backup(); } : function () { A.parentGate(function () { A.backup(true); }, 'النسخ الاحتياطي يحتاج رمز الأب أو الأم'); };
    if ($('#goFp')) $('#goFp').onclick = portraitSheet;
    if ($('#myAv')) $('#myAv').onclick = A.editMe;
    if ($('#chPin')) $('#chPin').onclick = function () {
      A.setPin('رمزك السري الجديد', function (p) { A.api('/pin', { member: S.me, pin: p }).then(function () { A.toast('تغيّر الرمز ✓'); }, function () { A.toast('ما قدرنا نغيّره'); }); });
    };
    $('#swp').onclick = function () { A.parentGate(function () { A.picker(true); }, 'تبديل الشخص يحتاج رمز الأب أو الأم'); };
    if ($('#edG')) $('#edG').onclick = groupSheet;
    el.querySelectorAll('[data-th]').forEach(function (b) { b.onclick = function () { A.setTheme(b.dataset.th); el.querySelectorAll('[data-th]').forEach(function (x) { x.classList.toggle('on', x === b); }); }; });
    $('#out').onclick = function () { A.parentGate(leaveDevice, 'خروج الشخص من الجهاز يحتاج رمز الأب أو الأم'); };
    function leaveDevice() {
      if (!confirm('تطلّع ' + nm(S.me) + ' من هذا الجهاز؟ ما توصله رسائله هنا بعدها.')) return;
      A.api('/unuse', { member: S.me }).then(function (r) { S.dev.members = r.members; S.dev.trusted = S.dev.trusted.filter(function (x) { return x !== S.me; }); S.me = null; NB.kv.set('dev', S.dev); NB.kv.del('me'); A.picker(true); }, function () { A.toast('ما فيه اتصال'); });
    }
    $('#upd').onclick = function () {
      var b = this; b.disabled = true;
      A.checkUpdate(true).then(function (has) {
        if (has) { A.toast('نحدّث… ✨'); setTimeout(function () { A.doReload(); }, 2500); }
        else fetch('config.js?ts=' + Date.now(), { cache: 'no-store' }).then(function (r) { return r.text(); }).then(function (t) {
          var m = /VERSION:\s*'([^']+)'/.exec(t);
          if (m && m[1] !== CONFIG.VERSION) { A.toast('نحدّث إلى ' + m[1] + '…'); setTimeout(function () { A.doReload(); }, 2500); }
          else A.toast('عندك آخر نسخة ✓');
        }, function () { A.toast('عندك آخر نسخة ✓'); });
      }).then(function () { b.disabled = false; });
    };
    $('#about').onclick = function () { aboutSheet(isP); };
    if ($('#addHome')) $('#addHome').onclick = homeSheet;
    if ($('#contact')) $('#contact').onclick = function () { location.href = 'mailto:nabd@wamdarc.com?subject=' + encodeURIComponent('نبض — ملاحظة v' + CONFIG.VERSION); };
    if ($('#privacy')) $('#privacy').onclick = function () { location.href = 'privacy.html'; };
    if ($('#shareApp')) $('#shareApp').onclick = function () {
      var t = 'نبض: تطبيق تواصل خاص للعائلة، صوت وكتابة وصور ورسم، ومشفّر بين أجهزتكم 💙\nكل عائلة تسوي مجموعتها الخاصة:\n' + CONFIG.SITE + '/get';
      if (navigator.share) navigator.share({ title: 'نبض', text: t }).catch(function () {}); else A.copy(t);
    };
    paintNotif(); paintStorage();
  };
  function autoDelText() {
    if (A.deviceHasAdmin()) return 'ما ينطبق على المشرفين، رسائلك تبقى';
    var d = S.fam.auto_del;
    return d ? 'الرسائل الأقدم من ' + ({ 7: '٧ أيام', 30: '٣٠ يوم', 90: '٩٠ يوم' }[d] || d + ' يوم') + ' تنحذف من هذا الجهاز' : 'مقفل، الرسائل تبقى';
  }
  function paintNotif() {
    A.notifState().then(function (st) {
      var el = $('#nst'), row = $('#nrow'); if (!el) return;
      var txt = { on: 'شغالة ✓', off: 'مقفلة', denied: 'مقفلة من إعدادات المتصفح', 'ios-install': 'أضف نبض للشاشة الرئيسية أول', unsupported: 'غير مدعومة على هذا الجهاز' }[st];
      el.textContent = txt;
      if (st === 'off') { var b = document.createElement('button'); b.className = 'btn sm orange'; b.textContent = 'فعّل'; b.onclick = function () { A.enableNotif().then(paintNotif); }; row.appendChild(b); }
    });
  }
  function paintStorage() {
    Promise.all([navigator.storage && navigator.storage.estimate ? navigator.storage.estimate() : Promise.resolve(null), NB.msgs.all()]).then(function (r) {
      var e = r[0], n = r[1].length, el = $('#sz'); if (!el) return;
      var used = e && e.usage ? e.usage : r[1].reduce(function (t, m) { return t + NB.mediaSize(m) + ((m.text || '').length * 2); }, 0);
      el.textContent = mb(used) + ' · ' + A.num(n) + ' رسالة';
      if (e && e.quota) $('#szb').style.width = Math.max(1, Math.min(100, used / e.quota * 100 * 20)) + '%';
    });
  }
  function mb(b) { return b < 1048576 ? A.num(Math.max(1, Math.round(b / 1024))) + ' ك.ب' : A.num(Math.round(b / 104857.6) / 10) + ' م.ب'; }

  /* ----- قروب العائلة: الاسم والرمز واللون ----- */
  var GE = ['', '🏠', '🏡', '👨‍👩‍👧‍👦', '👨‍👩‍👧', '❤️', '💙', '💚', '🧡', '💜', '🌟', '🌙', '☀️', '🌴', '🐪', '🦅', '🌸', '🍉', '☕', '🎉', '⚽', '🎮', '🕌', '📚', '✈️', '🏕️', '🦁', '🐱'];
  var GC = ['#6E3FD9', '#3C5BD6', '#0F8B8D', '#A13D8F', '#C2410C', '#D4552B', '#23854D', '#1B2333'];
  function groupSheet() {
    var g = Object.assign({}, S.prof.group || {}), fam = S.prof.name;
    var sh = A.sheet('<div class="row"><h2 class="grow fd" style="font-size:22px">قروب العائلة</h2><button class="icb flat" id="x" aria-label="إغلاق">' + ic('close') + '</button></div>' +
      '<div id="gpv"></div>' +
      '<label class="field"><span>اسم القروب</span><input class="inp" id="gn" maxlength="24" placeholder="العائلة" value="' + esc(g.name || '') + '"></label>' +
      '<label class="field"><span>اسم العائلة (يظهر تحت «مين معنا؟»)</span><input class="inp" id="fn2" maxlength="30" value="' + esc(fam) + '"></label>' +
      '<div class="field"><span>الرمز</span><div class="avgrid" style="grid-template-columns:repeat(7,minmax(0,1fr));gap:8px">' + GE.map(function (e, i) {
        return '<button data-ge="' + i + '" class="' + ((g.e || '') === e ? 'on' : '') + '" style="width:44px;height:44px;font-size:24px;line-height:1;background:var(--card);box-shadow:0 1px 0 var(--line)" aria-label="' + (e || 'بيت') + '">' + (e || '<svg class="ic" viewBox="0 0 24 24">' + A.IC.home + '</svg>') + '</button>';
      }).join('') + '</div></div>' +
      '<div class="field"><span>اللون</span><div class="row" style="justify-content:space-between">' + GC.map(function (c) { return '<button data-gc="' + c + '" aria-label="لون" style="width:38px;height:38px;border-radius:50%;background:' + c + ';border:3px solid var(--card);outline:' + ((g.c || GC[0]) === c ? '3px solid var(--ink)' : '0') + '"></button>'; }).join('') + '</div></div>' +
      '<button class="btn block" id="gs">حفظ</button>');
    function pv() {
      var keep = S.prof.group; S.prof.group = g;
      $('#gpv', sh).innerHTML = '<div class="chatcard fam" style="background:' + A.grp().c + ';pointer-events:none">' + A.grpIcon(56, 20) + '<span class="grow col" style="gap:2px"><span class="nm">' + esc(A.grp().name) + '</span><span class="pv">معاينة</span></span></div>';
      S.prof.group = keep;
    }
    $('#x', sh).onclick = function () { sh.remove(); };
    $('#gn', sh).oninput = function () { g.name = this.value.trim(); pv(); };
    sh.querySelectorAll('[data-ge]').forEach(function (b) { b.onclick = function () { g.e = GE[+b.dataset.ge]; sh.querySelectorAll('[data-ge]').forEach(function (x) { x.classList.toggle('on', x === b); }); pv(); }; });
    sh.querySelectorAll('[data-gc]').forEach(function (b) { b.onclick = function () { g.c = b.dataset.gc; sh.querySelectorAll('[data-gc]').forEach(function (x) { x.style.outline = x === b ? '3px solid var(--ink)' : '0'; }); pv(); }; });
    $('#gs', sh).onclick = function () {
      var oldG = S.prof.group, oldN = S.prof.name, nn = $('#fn2', sh).value.trim();
      A.saveProfile({}, function () { S.prof.group = Object.assign({}, S.prof.group || {}, { name: g.name || '', e: g.e || '', c: g.c || '' }); if (nn) S.prof.name = nn; })
        .then(function () { sh.remove(); A.toast('انحفظ ✓'); A.settings(); }, function () { S.prof.group = oldG; S.prof.name = oldN; A.toast('ما قدرنا نحفظ'); });
    };
    pv();
  }


  /* ----- صورة العائلة في الرئيسية: خلفية، ومين يطلع، وإضافة أحد مو في التطبيق أو حيوان أليف، أو صورة حقيقية ----- */
  function portraitSheet() {
    var cur = S.prof.group || {};
    var p = { ph: cur.ph || '', bg: cur.bg || '', hide: (cur.hide || []).slice(), add: (cur.add || []).map(function (x) { return Object.assign({}, x); }) };
    var sh = A.sheet('<div class="row"><h2 class="grow fd" style="font-size:22px">صورة العائلة</h2><button class="icb flat" id="x" aria-label="إغلاق">' + ic('close') + '</button></div>' +
      '<div class="fpprev" id="fpv"></div>' +
      '<div class="row" style="gap:8px"><button class="chip" id="mA" style="flex:1">🎨 من شخصياتنا</button><button class="chip" id="mB" style="flex:1">📷 صورة من جهازك</button></div>' +
      '<input type="file" id="phF" accept="image/*" hidden>' +
      '<div id="fpo" class="col" style="gap:14px"></div>' +
      '<button class="btn block" id="fs">حفظ</button>');
    function draw() {
      $('#mA', sh).classList.toggle('on', !p.ph); $('#mB', sh).classList.toggle('on', !!p.ph);
      $('#fpv', sh).innerHTML = A.famPortrait(p, Math.min(320, window.innerWidth - 72)) || '<span class="small muted">ما فيه أحد في الصورة</span>';
      var o = $('#fpo', sh);
      if (p.ph) { o.innerHTML = '<button class="btn ghost block" id="rep">' + ic('photo') + ' غيّر الصورة</button><small class="muted">الصورة تنحفظ مشفّرة مع بيانات العائلة، وتطلع لكل أفراد العائلة.</small>'; $('#rep', o).onclick = pick; return; }
      var ids = A.live();
      o.innerHTML = '<div class="field"><span>الخلفية</span><div class="fpbgs">' + Object.keys(A.FPBG).map(function (k) { return '<button data-bg="' + k + '" class="' + (p.bg === k ? 'on' : '') + '"><i style="background:' + A.FPBG[k].sw + '"></i><small>' + A.FPBG[k].n + '</small></button>'; }).join('') + '</div></div>' +
        '<div class="field"><span>مين يطلع في الصورة؟</span><div class="fpwho">' + ids.map(function (id) { return '<button data-hm="' + id + '" class="' + (p.hide.indexOf(id) < 0 ? 'on' : '') + '">' + av(id, 30) + '<span>' + esc(nm(id)) + '</span></button>'; }).join('') + '</div></div>' +
        '<div class="field"><span>نضيف للصورة</span><div class="fpwho">' + p.add.map(function (x, i) { return '<button data-rx="' + i + '" class="on" aria-label="شيل ' + esc(x.n || '') + '"><span class="fpmini">' + mini(x) + '</span><span>' + esc(x.n || '') + '</span><b aria-hidden="true">✕</b></button>'; }).join('') +
        (p.add.length < 8 ? '<button id="addX" class="fpadd">＋ جد، جدة، بيبي، أو حيوان أليف</button>' : '') + '</div></div>';
      o.querySelectorAll('[data-bg]').forEach(function (b) { b.onclick = function () { p.bg = b.dataset.bg; draw(); }; });
      o.querySelectorAll('[data-hm]').forEach(function (b) { b.onclick = function () { var id = b.dataset.hm, i = p.hide.indexOf(id); if (i < 0) p.hide.push(id); else p.hide.splice(i, 1); draw(); }; });
      o.querySelectorAll('[data-rx]').forEach(function (b) { b.onclick = function () { p.add.splice(+b.dataset.rx, 1); draw(); }; });
      if ($('#addX', o)) $('#addX', o).onclick = addSheet;
    }
    function mini(x) { return x.k === 'pet' ? '<svg viewBox="0 0 64 64">' + (AVATARS[x.a] || AVATARS.cat).s + '</svg>' : CH.svg(x.ch); }
    function addSheet() {
      var s2 = A.sheet('<div class="row"><h2 class="grow fd" style="font-size:20px">مين نضيف للصورة؟</h2><button class="icb flat" id="x" aria-label="إغلاق">' + ic('close') + '</button></div>' +
        '<span class="label">أشخاص</span><div class="fpgrid">' + A.FPX.map(function (x, i) { return '<button data-x="' + i + '"><span class="fpmini">' + CH.svg(x.ch) + '</span><small>' + esc(x.n) + '</small></button>'; }).join('') + '</div>' +
        '<span class="label">حيوانات أليفة</span><div class="fpgrid">' + Object.keys(AVATARS).map(function (k) { return '<button data-pet="' + k + '"><span class="fpmini" style="background:' + AVATARS[k].bg + '"><svg viewBox="0 0 64 64">' + AVATARS[k].s + '</svg></span><small>' + esc(AVATARS[k].n) + '</small></button>'; }).join('') + '</div>');
      $('#x', s2).onclick = function () { s2.remove(); };
      s2.querySelectorAll('[data-x]').forEach(function (b) { b.onclick = function () { var x = A.FPX[+b.dataset.x]; p.add.push({ n: x.n, k: x.k, ch: x.ch, age: x.age }); s2.remove(); draw(); }; });
      s2.querySelectorAll('[data-pet]').forEach(function (b) { b.onclick = function () { var k = b.dataset.pet; p.add.push({ n: AVATARS[k].n, k: 'pet', a: k }); s2.remove(); draw(); }; });
    }
    function pick() { $('#phF', sh).click(); }
    $('#x', sh).onclick = function () { sh.remove(); };
    $('#mA', sh).onclick = function () { p.ph = ''; draw(); };
    $('#mB', sh).onclick = function () { if (p.ph) return; pick(); };
    $('#phF', sh).onchange = function () {
      var f = this.files[0]; this.value = ''; if (!f) return;
      var u = URL.createObjectURL(f), im = new Image();
      im.onload = function () {
        // نقصّها على مقاس مكانها في الرئيسية ونصغّرها عشان تنحفظ مع بيانات العائلة المشفّرة
        var R = 1.74, w = im.naturalWidth, h = im.naturalHeight, sw = w, sh2 = w / R;
        if (sh2 > h) { sh2 = h; sw = h * R; }
        var c = document.createElement('canvas'); c.width = 640; c.height = Math.round(640 / R);
        c.getContext('2d').drawImage(im, (w - sw) / 2, (h - sh2) / 2, sw, sh2, 0, 0, c.width, c.height);
        URL.revokeObjectURL(u);
        var q = .8, d = c.toDataURL('image/jpeg', q);
        while (d.length > 90000 && q > .4) { q -= .1; d = c.toDataURL('image/jpeg', q); }
        p.ph = d; draw();
      };
      im.onerror = function () { URL.revokeObjectURL(u); A.toast('ما قدرنا نفتح الصورة'); };
      im.src = u;
    };
    $('#fs', sh).onclick = function () {
      var before = S.prof.group;
      A.saveProfile({}, function () {
        var g = Object.assign({}, S.prof.group || {});
        ['ph', 'bg', 'hide', 'add'].forEach(function (k) { delete g[k]; });
        if (p.ph) g.ph = p.ph;
        if (p.bg) g.bg = p.bg;
        if (p.hide.length) g.hide = p.hide.filter(function (id) { return A.live().indexOf(id) >= 0; });
        if (p.add.length) g.add = p.add;
        S.prof.group = g;
      }).then(function () { sh.remove(); A.toast('انحفظت صورة العائلة ✓'); if (S.view === 'home') A.home(); else A.settings(); },
        function () { S.prof.group = before; A.toast('ما قدرنا نحفظ، جرّب مرة ثانية'); });
    };
    draw();
  }
  A.portraitSheet = portraitSheet;
  /* ----- ربط جهاز ----- */
  function linkSheet() {
    var sh = A.sheet('<h2 class="fd" style="font-size:22px">ربط جهاز جديد</h2>' +
      '<ol class="small muted" style="margin:0;padding-inline-start:20px;line-height:1.9"><li>افتح <b dir="ltr">nabd.wamdarc.com</b> على الجهاز الجديد</li><li>اكتب كود العائلة واضغط «رجّعني للعائلة»</li><li>اختار مين يستخدم الجهاز</li></ol>' +
      '<div class="inp code" style="height:auto;padding:16px;border-style:dashed;font-size:24px">' + esc(S.acct.code || '—') + '</div>' +
      '<div class="row"><button class="btn sm block" id="c1">' + ic('copy') + ' نسخ</button><button class="btn sm ghost block" id="s1">' + ic('share') + ' مشاركة الرابط</button></div>');
    $('#c1', sh).onclick = function () { A.copy(S.acct.code); };
    $('#s1', sh).onclick = A.shareCode;
  }

  /* ================= إدارة فرد ================= */
  function addMember() {
    A.memberForm(null, function (m) {
      A.saveProfile({ add: [{ id: m.id, kind: m.kind }] }, function () {
        S.prof.members[m.id] = { name: m.name, kind: m.kind, g: m.g, av: m.av, bd: m.bd || '' };
        S.prof.order = (S.prof.order || []).filter(function (x) { return x !== m.id; }).concat([m.id]);
      }).then(function () { A.toast('انضاف ' + m.name + ' ✓'); A.settings(); }, function () {
        delete S.prof.members[m.id]; A.toast('ما قدرنا نضيفه، جرّب مرة ثانية');
      });
    });
  }
  function memberSheet(id) {
    var r = A.role(id) || {}, owner = A.isOwner(id), meOwner = A.isOwner(S.me), m = A.member(id);
    var canTouch = meOwner || (!owner && !(r.admin && id !== S.me));
    var sh = A.sheet('<div class="col center" style="gap:6px">' + av(id, 96) + '<h2 class="fd" style="font-size:24px">' + esc(nm(id)) + '</h2><span class="small muted">' + A.kindLabel(m) + (owner ? ' · المدير الأساسي' : r.admin ? ' · مشرف' : '') + '</span></div>' +
      '<div class="list">' +
      '<button id="ed">' + ic('pen') + '<span class="grow">تعديل الاسم والنوع والصورة الرمزية</span></button>' +
      (meOwner && !owner ? '<button id="adm">' + ic('shield') + '<span class="grow col" style="gap:0"><span>مشرف</span><span class="tiny muted">بدونها تنطبق عليه إعدادات الإدارة مثل الأبناء</span></span><span class="tog' + (r.admin ? ' on' : '') + '"></span></button>' : '') +
      (meOwner && !owner && r.pin ? '<button id="rp">' + ic('lock') + '<span class="grow">تصفير الرمز السري</span></button>' : '') +
      (canTouch ? '<button id="wp" style="color:var(--danger)">' + ic('trash') + '<span class="grow">حذف محادثات ' + esc(nm(id)) + ' من أجهزته</span></button>' : '') +
      (!owner && canTouch && id !== S.me ? '<button id="rm" style="color:var(--danger)">' + ic('close') + '<span class="grow">حذف ' + esc(nm(id)) + ' من العائلة</span></button>' : '') +
      '</div><span class="tiny muted" style="text-align:center">' + (owner && !meOwner ? 'المدير الأساسي محمي، ما أحد يقدر يغيّر صلاحياته.' : 'الصورة الرمزية تتحدّث عند كل العائلة.') + '</span>');
    $('#ed', sh).onclick = function () {
      sh.remove();
      A.memberForm(Object.assign({ id: id }, m), function (d) {
        var old = JSON.stringify(S.prof.members[id]);
        A.saveProfile({}, function () { S.prof.members[id] = Object.assign({}, S.prof.members[id] || m, { name: d.name, av: d.av, g: d.g, bd: d.bd || '' }); }).then(function () { A.toast('انحفظ ✓'); A.settings(); }, function () { S.prof.members[id] = JSON.parse(old); A.toast('ما قدرنا نحفظ'); });
      }, { lockKind: true });
    };
    if ($('#adm', sh)) $('#adm', sh).onclick = function () {
      var on = !r.admin;
      if (on && !confirm('تعطي ' + nm(id) + ' صلاحية الإشراف؟ يقدر يدير الأجهزة والحذف والصور، لكن ما يقدر يشيل إدارتك.')) return;
      A.api('/admin/role', { member: S.me, target: id, on: on }).then(A.refreshRoles).then(function () { sh.remove(); A.toast(on ? (A.fem(id) ? 'صارت ' + nm(id) + ' مشرفة ✓' : 'صار ' + nm(id) + ' مشرف ✓') : 'انشالت الصلاحية'); A.settings(); }, function () { A.toast('ما قدرنا نغيّرها'); });
    };
    if ($('#rp', sh)) $('#rp', sh).onclick = function () {
      if (!confirm('نصفّر رمز ' + nm(id) + '؟ يختار رمز جديد أول ما يدخل.')) return;
      A.api('/pin', { member: S.me, target: id }).then(function () { A.toast('انصفّر ✓'); sh.remove(); A.refreshRoles(); }, function () { A.toast('ما قدرنا'); });
    };
    if ($('#wp', sh)) $('#wp', sh).onclick = function () { sh.remove(); wipeMember(id); };
    if ($('#rm', sh)) $('#rm', sh).onclick = function () {
      if (!confirm('تحذف ' + nm(id) + ' من العائلة؟ ما يقدر يرسل أو يستقبل بعدها.')) return;
      A.saveProfile({ remove: [id] }, function () { S.prof.order = (S.prof.order || []).filter(function (x) { return x !== id; }); }).then(function () { sh.remove(); A.toast('انحذف'); A.settings(); }, function () { A.toast('ما قدرنا نحذفه'); });
    };
  }
  function wipeMember(id) {
    if (!confirm('تحذف كل محادثات ' + nm(id) + ' من أجهزته؟ (العائلة والخاصة)\nإذا جهازه مطفي، تنحذف أول ما يتصل.')) return;
    A.api('/admin/wipe', { member: S.me, target: id }).then(function (r) {
      A.toast(r.devices ? 'انطلب الحذف من ' + A.num(r.devices) + ' جهاز ✓' : nm(id) + ' ما عنده أجهزة مربوطة', 3500);
    }, function (e) { A.toast(e && e.error === 'owner_protected' ? 'المدير الأساسي محمي' : e && e.error === 'admin_protected' ? 'ما تقدر تحذف محادثات مشرف' : 'ما قدرنا'); });
  }

  /* ================= أجهزة العائلة ================= */
  var PLN = { ios: 'آيفون', android: 'أندرويد', desktop: 'كمبيوتر', other: 'جهاز' };
  A.devices = function () {
    if (!canAdmin()) return A.settings();
    S.view = 'devices';
    var el = A.show(head('أجهزة العائلة', null, A.isOwner(S.me) ? 'المدير الأساسي' : A.fem(S.me) ? 'مشرفة' : 'مشرف') + '<div id="dv" class="col" style="gap:14px"><div class="card center">جاري التحميل…</div></div>');
    bindBack(A.settings);
    load();
    function load() {
      A.api('/admin/devices?member=' + encodeURIComponent(S.me)).then(function (j) { if (S.view === 'devices') render(j); }, function () { $('#dv').innerHTML = '<div class="notice red">ما قدرنا نجيب الأجهزة. تأكد من الاتصال.</div>'; });
    }
    function render(j) {
      S.devs = j;
      var latest = CONFIG.VERSION, devs = j.devices, upd = devs.filter(function (d) { return d.ver === latest; }).length;
      var ids = A.live(), meOwner = A.isOwner(S.me);
      var stat = function (id) {
        var ds = devs.filter(function (d) { return d.members.indexOf(id) >= 0; });
        if (!ds.length) return { on: false, txt: 'ما عنده جهاز مربوط', warn: '', ds: ds };
        var best = ds.slice().sort(function (a, b) { return b.last - a.last; })[0];
        var on = j.now - best.last < j.online_ms;
        var warn = ds.some(function (d) { return d.ver !== latest; }) ? ['var(--warn)', 'التحديث بانتظار الاتصال'] : ds.every(function (d) { return !d.push; }) ? ['var(--danger)', 'التنبيهات مقفلة على ' + (A.fem(id) ? 'جهازها' : 'جهازه')] : null;
        return { on: on, txt: (on ? (A.fem(id) ? 'متصلة' : 'متصل') : 'آخر اتصال ' + A.ago(best.last)) + ' · ' + esc(best.ver || '—'), warn: warn, ds: ds };
      };
      $('#dv').innerHTML =
        '<div style="background:var(--brand);border-radius:24px;padding:16px;color:#fff" class="col updc">' +
        '<div class="row">' + ic('refresh', 'style="width:26px;height:26px"') + '<span class="grow col" style="gap:0"><b style="font-size:17px">الإصدار ' + esc(latest) + '</b><span class="tiny" style="color:#E6DDFF">التحديث التلقائي شغال · ' + A.num(upd) + ' من ' + A.num(devs.length) + ' أجهزة محدّثة</span></span></div>' +
        '<div class="row" style="gap:6px">' + devs.map(function (d) { return '<span style="flex:1;height:8px;border-radius:99px;background:' + (d.ver === latest ? '#fff' : 'rgba(255,255,255,.32)') + '"></span>'; }).join('') + '</div>' +
        '<button class="btn wht" id="updAll">حدّث كل الأجهزة الآن</button></div>' +
        '<span class="label">الأفراد</span><div class="list">' + ids.map(function (id) {
          var s = stat(id), owner = A.isOwner(id), r = A.role(id) || {};
          var canWipe = meOwner || (!owner && !(r.admin && id !== S.me));
          return '<div><button data-d="' + id + '" class="row grow" style="gap:10px;text-align:start">' + av(id, 44) + '<span class="grow col" style="gap:1px"><b style="font-size:15px">' + esc(nm(id)) + '</b>' +
            '<span class="tiny row" style="gap:5px;color:' + (s.on ? 'var(--ok)' : 'var(--muted)') + '"><span class="dot8" style="background:' + (s.on ? '#23854D' : '#A6AFC0') + '"></span>' + s.txt + '</span>' +
            (s.warn ? '<span class="tiny" style="color:' + s.warn[0] + '">' + s.warn[1] + '</span>' : '') + '</span></button>' +
            (canWipe ? '<button class="icb flat" data-w="' + id + '" aria-label="حذف محادثات ' + esc(nm(id)) + '" style="background:var(--danger-soft);color:var(--danger)">' + ic('trash') + '</button>' : '') + '</div>';
        }).join('') + '</div>' +
        '<span class="label">الحذف التلقائي للمحادثات</span><div class="card col" style="gap:10px"><span class="small muted">تنحذف الرسائل والوسائط الأقدم من:</span>' +
        '<div class="chips" style="display:grid;grid-template-columns:repeat(4,minmax(0,1fr))">' + [[7, '٧ أيام'], [30, '٣٠ يوم'], [90, '٩٠ يوم'], [0, 'أبداً']].map(function (o) { return '<button class="chip' + (j.auto_del === o[0] ? ' on' : '') + '" data-ad="' + o[0] + '">' + o[1] + '</button>'; }).join('') + '</div>' +
        '<span class="tiny muted">ينطبق على كل الأجهزة ما عدا المشرفين. قبل ما تختار مدة قصيرة، خذ نسخة كاملة من «النسخ الاحتياطي».</span></div>' +
        quietCard(j.quiet || S.fam.quiet || {}) +
        whoTalks() +
        '<span class="label">صلاحيات الإدارة</span><div class="list">' + ids.filter(function (id) { return A.isParent(id) || (A.role(id) || {}).admin || A.isOwner(id); }).concat(ids.filter(function (id) { return !A.isParent(id) && !(A.role(id) || {}).admin && !A.isOwner(id); })).map(function (id) {
          var owner = A.isOwner(id), r = A.role(id) || {};
          return '<div>' + av(id, 36) + '<span class="grow col" style="gap:0"><b style="font-size:15px">' + esc(nm(id)) + (owner ? '' : A.fem(id) ? ' مشرفة' : ' مشرف') + '</b>' + (owner ? '' : '<span class="tiny muted">بدونها تنطبق ' + (A.fem(id) ? 'عليها' : 'عليه') + ' إعدادات الإدارة مثل الأبناء</span>') + '</span>' +
            (owner ? '<span class="pill" style="background:var(--brand-soft);color:var(--brand-ink);font-weight:600">المدير الأساسي</span>' : meOwner ? '<button class="tog' + (r.admin ? ' on' : '') + '" data-ad2="' + id + '" role="switch" aria-checked="' + !!r.admin + '" aria-label="' + esc(nm(id)) + ' مشرف"></button>' : '<span class="tiny muted">' + (r.admin ? (A.fem(id) ? 'مشرفة' : 'مشرف') : '—') + '</span>') + '</div>';
        }).join('') + '</div>' +
        (meOwner ? '' : '<span class="tiny muted" style="text-align:center">المدير الأساسي بس يعطي ويشيل الإشراف.</span>');
      document.querySelectorAll('[data-lk]').forEach(function (b) {
        b.onclick = function () {
          var p = b.dataset.lk.split('|'), on = !b.classList.contains('on');
          A.api('/admin/links', { member: S.me, a: p[0], b: p[1], on: on }).then(function (r) {
            S.fam.links = r.links; b.classList.toggle('on', on); b.setAttribute('aria-checked', on);
            A.toast(on ? A.nm(p[0]) + ' و' + A.nm(p[1]) + ' يقدرون يتراسلون ✓' : 'انقفلت المحادثة بينهم');
          }, function () { A.toast('ما قدرنا'); });
        };
      });
      $('#updAll').onclick = function () {
        var b = this; b.disabled = true;
        A.api('/admin/update', { member: S.me, ver: CONFIG.VERSION }).then(function () { A.toast('الأجهزة المتصلة تتحدّث الحين، والباقي أول ما تتصل ✓', 3500); setTimeout(load, 9000); }, function () { A.toast('ما قدرنا'); }).then(function () { b.disabled = false; });
      };
      document.querySelectorAll('[data-w]').forEach(function (b) { b.onclick = function () { wipeMember(b.dataset.w); }; });
      document.querySelectorAll('[data-d]').forEach(function (b) { b.onclick = function () { devSheet(b.dataset.d, stat(b.dataset.d).ds, load); }; });
      document.querySelectorAll('[data-ad]').forEach(function (b) {
        b.onclick = function () {
          var v = +b.dataset.ad;
          if (v && v < (j.auto_del || 9999) && !confirm('الرسائل الأقدم من المدة هذي تنحذف من أجهزة الأبناء وغير المشرفين. أكمل؟')) return;
          A.api('/admin/settings', { member: S.me, auto_del: v }).then(function (r) { S.fam.auto_del = r.auto_del; j.auto_del = r.auto_del; render(j); A.toast('انحفظ ✓'); }, function () { A.toast('ما قدرنا'); });
        };
      });
      var qs = function (q) { A.api('/admin/settings', { member: S.me, quiet: q }).then(function (r) { S.fam.quiet = r.quiet; j.quiet = r.quiet; render(j); A.toast(r.quiet.on ? 'وضع النوم شغّال 🌙' : 'انطفى وضع النوم'); }, function () { A.toast('ما قدرنا'); }); };
      var qt = $('#qOn'); if (qt) qt.onclick = function () { var q = j.quiet || S.fam.quiet || {}; qs({ on: !q.on, from: q.from || '21:00', to: q.to || '06:00' }); };
      ['qFrom', 'qTo'].forEach(function (k) { var e = $('#' + k); if (e) e.onchange = function () { var q = j.quiet || S.fam.quiet || {}; qs({ on: !!q.on, from: $('#qFrom').value, to: $('#qTo').value }); }; });
      document.querySelectorAll('[data-ad2]').forEach(function (b) {
        b.onclick = function () {
          var id = b.dataset.ad2, on = !(A.role(id) || {}).admin;
          if (on && !confirm('تعطي ' + nm(id) + ' صلاحية الإشراف؟ يقدر يدير الأجهزة والحذف والصور، لكن ما يقدر يشيل إدارتك.')) return;
          A.api('/admin/role', { member: S.me, target: id, on: on }).then(A.refreshRoles).then(function () { render(j); A.toast(on ? (A.fem(id) ? 'صارت ' + nm(id) + ' مشرفة ✓' : 'صار ' + nm(id) + ' مشرف ✓') : 'انشالت الصلاحية'); }, function () { A.toast('ما قدرنا'); });
        };
      });
    }
  };
  /* وضع النوم: الإشعارات تسكت عند الأبناء بوقت محدد (الرسائل توصل وتنتظرهم الصبح) */
  function quietCard(q) {
    var opts = function (sel) { var h = ''; for (var i = 0; i < 48; i++) { var t = ('0' + Math.floor(i / 2)).slice(-2) + ':' + (i % 2 ? '30' : '00'); h += '<option value="' + t + '"' + (t === sel ? ' selected' : '') + '>' + t + '</option>'; } return h; };
    return '<span class="label">وضع النوم 🌙</span><div class="card col" style="gap:10px"><div class="row"><span class="grow col" style="gap:2px"><b style="font-size:15px">إسكات تنبيهات الأبناء وقت النوم</b><span class="tiny muted">الرسائل توصل عادي وتنتظرهم الصبح. النبضة بس تقدر توصل لهم.</span></span>' +
      '<button class="tog' + (q.on ? ' on' : '') + '" id="qOn" role="switch" aria-checked="' + !!q.on + '" aria-label="وضع النوم"></button></div>' +
      '<div class="row" style="gap:10px' + (q.on ? '' : ';opacity:.5') + '"><label class="field grow"><span>من</span><select class="inp" id="qFrom" style="direction:ltr">' + opts(q.from || '21:00') + '</select></label><label class="field grow"><span>إلى</span><select class="inp" id="qTo" style="direction:ltr">' + opts(q.to || '06:00') + '</select></label></div></div>';
  }
  /* مين يكلّم مين: الأب والأم مع الكل دائماً، وبين الأبناء حسب اختيار المدير */
  function whoTalks() {
    var kids = A.live().filter(function (id) { return !A.isParent(id); }), rows = '';
    for (var i = 0; i < kids.length; i++) for (var j = i + 1; j < kids.length; j++) {
      var a = kids[i], b = kids[j], k = a < b ? a + ':' + b : b + ':' + a, on = (S.fam.links || []).indexOf(k) >= 0;
      rows += '<div>' + av(a, 34) + '<span style="color:var(--soft)">⇄</span>' + av(b, 34) + '<b class="grow" style="font-size:15px">' + esc(nm(a)) + ' و' + esc(nm(b)) + '</b>' +
        '<button class="tog' + (on ? ' on' : '') + '" data-lk="' + a + '|' + b + '" role="switch" aria-checked="' + on + '" aria-label="محادثة بين ' + esc(nm(a)) + ' و' + esc(nm(b)) + '"></button></div>';
    }
    if (!rows) return '';
    return '<span class="label">مين يكلّم مين</span><div class="list">' + rows + '</div>' +
      '<span class="tiny muted" style="margin:-6px 6px 0">الأب والأم يتكلمون مع الكل دائماً. فعّل المحادثة الخاصة بين الأبناء اللي تبيهم يتراسلون.</span>';
  }
  function devSheet(id, ds, reload) {
    var meOwner = A.isOwner(S.me);
    var sh = A.sheet('<div class="row">' + av(id, 52) + '<h2 class="grow fd" style="font-size:22px">أجهزة ' + esc(nm(id)) + '</h2><button class="icb flat" id="x" aria-label="إغلاق">' + ic('close') + '</button></div>' +
      (ds.length ? '<div class="list">' + ds.map(function (d) {
        var others = d.members.filter(function (x) { return x !== id; }).map(nm).map(esc);
        var prot = d.members.indexOf(S.fam.owner) >= 0 && !meOwner;
        return '<div class="col" style="align-items:stretch;gap:6px"><div class="row">' + ic('phone') + '<b class="grow">' + PLN[d.plat || 'other'] + (d.me ? ' · هذا الجهاز' : '') + '</b><span class="tiny muted" dir="ltr">v' + esc(d.ver || '—') + '</span></div>' +
          '<span class="tiny muted">آخر اتصال ' + A.ago(d.last) + ' · التنبيهات ' + (d.push ? 'شغالة ✓' : 'مقفلة') + (others.length ? ' · يستخدمه أيضاً: ' + others.join('، ') : '') + '</span>' +
          (d.me || prot ? '' : '<button class="btn sm danger" data-rd="' + esc(d.id) + '">فصل هذا الجهاز عن العائلة</button>') + '</div>';
      }).join('') + '</div>' : '<div class="card small muted">' + esc(nm(id)) + ' ما عنده جهاز مربوط. اربطه من «ربط جهاز جديد».</div>'));
    $('#x', sh).onclick = function () { sh.remove(); };
    sh.querySelectorAll('[data-rd]').forEach(function (b) {
      b.onclick = function () {
        if (!confirm('تفصل هذا الجهاز؟ يحتاج كود العائلة عشان يرجع.')) return;
        A.api('/admin/device/remove', { member: S.me, dev: b.dataset.rd }).then(function () { sh.remove(); A.toast('انفصل الجهاز'); reload(); }, function () { A.toast('ما قدرنا'); });
      };
    });
  }

  /* ================= النسخ الاحتياطي ================= */
  // ok = الطفل دخل برمز الأب أو الأم (نسخة ملف على جهازه بس، بدون Drive وكود العائلة)
  A.backup = function (ok) {
    var kid = !A.isParent(S.me) && !canAdmin();
    if (kid && ok !== true && S.view !== 'backup') return A.settings();
    S.view = 'backup';
    var admin = canAdmin();
    Promise.all([NB.kv.get('lastBackup'), NB.kv.get('gdLast'), gdOpt(), NB.kv.get('gdOn'), NB.kv.get('gdEmail')]).then(function (R) {
      var last = R[0], gl = R[1], go = R[2], gon = !!R[3], gem = R[4] || '', parentT = A.isParent(S.me) && S.dev.trusted.indexOf(S.me) >= 0;
      var gcard = GD.ok() && parentT ? '<div class="card col gdcard" style="gap:12px"><div class="row"><span class="gdic"><svg viewBox="0 0 48 48" width="26" height="26" aria-hidden="true"><path fill="#0F9D58" d="M16 6h16l14 24H30z"/><path fill="#FFC107" d="M16 6 2 30l8 14 14-24z"/><path fill="#4285F4" d="M10 44h28l8-14H18z"/></svg></span><span class="col grow" style="gap:0"><b style="font-size:17px">Google Drive</b><span class="tiny muted">' + (gl ? 'آخر نسخة: ' + A.fmtDate(gl.t) + ' · ' + A.num(gl.n) + ' رسالة' : 'ما فيه نسخة على Drive بعد') + '</span>' + (gem ? '<span class="tiny gdem">✓ تم الربط بإيميل: <b dir="ltr">' + esc(gem) + '</b></span>' : '') + '</span></div>' +
        '<div class="gdopts"><label><input type="checkbox" checked disabled> 🔑 كود العائلة والأفراد</label><label><input type="checkbox" id="gdC"' + (go.chats ? ' checked' : '') + '> 💬 المحادثات والصوتيات</label><label><input type="checkbox" id="gdM"' + (go.media ? ' checked' : '') + '> 🖼️ الصور والرسومات</label></div>' +
        '<div class="row" style="gap:8px"><button class="btn" id="gdB" style="flex:3">☁️ نسخ احتياطي Google Drive</button><button class="btn ghost" id="gdR" style="flex:2">استرجاع</button></div>' +
        '<button class="row gdauto" id="gdA"><span class="grow col" style="gap:0;text-align:start"><span>تذكير بالنسخة كل أسبوع</span><span class="tiny muted">يطلع لك زر في الرئيسية لما تصير النسخة أقدم من أسبوع</span></span><span class="tog' + (gon ? ' on' : '') + '" id="gdAT"></span></button>' +
        '<span class="tiny muted">النسخة تنحفظ في حسابك الشخصي في Google Drive، داخل مجلد «نبض — نسخ احتياطية»، وتروح من جوالك لـ Google مباشرة، وما تنرفع أي نسخة على خوادمنا. ونبض يقدر يشوف بس الملفات اللي سواها، ويخلي آخر ٦ نسخ. وفي النسخة كود العائلة، فلا تشارك الملف مع أحد.</span></div>' : '';
      var el = A.show(head('النسخ الاحتياطي') + gcard +
        (admin ? '<div class="card col" style="gap:12px"><div class="row"><span class="av" style="width:40px;height:40px;border-radius:12px;background:var(--accent-soft);color:var(--accent-ink)">' + ic('key') + '</span><span class="col grow" style="gap:0"><b style="font-size:17px">كود العائلة</b><span class="tiny muted">يرجّع المجموعة لأي جهاز انحذف منه التطبيق</span></span></div>' +
          '<div class="inp code" id="cd" style="height:auto;padding:14px;border-style:dashed;font-size:24px">' + esc(S.acct.code || '—') + '</div>' +
          '<div class="row" style="gap:8px"><button class="btn sm block" id="cc">نسخ الكود</button><button class="btn sm ghost block" id="cs">مشاركة</button><button class="btn sm danger block" id="cn">كود جديد</button></div>' +
          '<span class="tiny muted">يرجّع الأفراد والأسماء والصور الرمزية والإعدادات. احفظه في مكان آمن، و«كود جديد» يلغي القديم فوراً (الأجهزة المربوطة تبقى).</span></div>' : '') +
        '<div class="card col" style="gap:12px"><div class="row"><span class="av" style="width:40px;height:40px;border-radius:12px;background:var(--brand-soft);color:var(--brand)">' + ic('phone') + '</span><span class="col grow" style="gap:0"><b style="font-size:17px">نسخة في الملفات</b><span class="tiny muted">ملف واحد تحفظه في جوالك' + (codeOk() ? '، وفيه كود العائلة فلا تشاركه مع أحد' : '') + '</span></span></div>' +
        '<div style="display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px">' + [['text', 'الرسائل'], ['photo', 'الصور'], ['voice', 'الصوتيات'], ['draw', 'الرسومات']].map(function (k) {
          return '<label class="row" style="background:var(--bg);border-radius:12px;padding:10px;font-size:14px;gap:8px"><input type="checkbox" checked data-k="' + k[0] + '" style="width:20px;height:20px;accent-color:#3C5BD6">' + k[1] + '</label>';
        }).join('') + '</div>' +
        '<span class="row tiny muted" style="justify-content:space-between"><span>آخر نسخة: ' + (last ? A.fmtDate(last) : 'ما فيه') + '</span><span id="bs">…</span></span>' +
        '<div class="row" style="gap:8px"><button class="btn brand" id="bx" style="flex:3">حفظ نسخة كاملة</button><label class="btn line" style="flex:2;border-color:var(--brand);color:var(--brand-ink)">استرجاع من ملف<input type="file" id="bi" accept=".json,.nabd,application/json" hidden></label></div>' +
        '<span class="tiny muted">الرسائل ما تنحفظ في السيرفر، فهذي النسخة هي الطريقة الوحيدة لترجيعها لو انحذف التطبيق.</span></div>' +
        (kid ? '' : '<button class="card row" id="rem" style="text-align:start"><span class="grow col" style="gap:0"><span>تذكير أسبوعي بالنسخ</span><span class="tiny muted">إشعار كل جمعة الساعة ٨ مساءً</span></span><span class="tog' + (S.reminder ? ' on' : '') + '" id="remT"></span></button>'));
      bindBack(A.settings);
      if ($('#gdB')) {
        GD.preload();
        var saveO = function () { NB.kv.set('gdOpt', { chats: $('#gdC').checked, media: $('#gdM').checked }); };
        $('#gdC').onchange = saveO; $('#gdM').onchange = saveO;
        $('#gdB').onclick = function () { var b = this; if (!$('#gdC').checked && !$('#gdM').checked) A.toast('🔑 بننسخ الكود والأفراد بس'); GD.signIn('backup').then(function () { return gdBackup(b).then(function () { A.backup(); }); }, function (e) { if (e && e.msg) A.toast(e.msg); }); };
        $('#gdR').onclick = function () { GD.signIn('restore').then(gdRestoreHere, function (e) { if (e && e.msg) A.toast(e.msg); }); };
        $('#gdA').onclick = function () { var on = !$('#gdAT').classList.contains('on'); $('#gdAT').classList.toggle('on', on); NB.kv.set('gdOn', on); if (on) A.toast('🔔 بنذكرك كل أسبوع في الرئيسية'); };
      }
      NB.msgs.all().then(function (all) { var b = all.reduce(function (t, m) { return t + NB.mediaSize(m) + (m.text || '').length * 2; }, 0); var e = $('#bs'); if (e) e.textContent = 'الحجم: ' + mb(b * 1.35) + ' · ' + A.num(all.length) + ' رسالة'; });
      if (admin) {
        $('#cc').onclick = function () { A.copy(S.acct.code); };
        $('#cs').onclick = A.shareCode;
        $('#cn').onclick = function () {
          if (!confirm('نسوي كود جديد؟ القديم يتوقف فوراً، والأجهزة المربوطة الحين تبقى شغالة.')) return;
          var code = A.newCode();
          NB.kv.get('acct').then(function (acct) { return A.wrapKey(code, NB.b64d(acct.key)); }).then(function (w) {
            return A.api('/code', { member: S.me, code_id: w.code_id, wrapped: w.wrapped, salt: w.salt });
          }).then(function () { S.acct.code = code; return NB.kv.set('acct', S.acct); }).then(function () { $('#cd').textContent = code; A.toast('الكود الجديد جاهز ✓'); }, function () { A.toast('ما قدرنا نغيّره'); });
        };
      }
      $('#bx').onclick = function () {
        var kinds = [].slice.call(document.querySelectorAll('[data-k]:checked')).map(function (i) { return i.dataset.k; });
        if (!kinds.length) return A.toast('اختر شي واحد على الأقل');
        exportBackup(kinds, this);
      };
      $('#bi').onchange = function () {
        var f = this.files[0]; this.value = ''; if (!f) return;
        A.importBackup(f).then(function (n) { A.toast('رجعت ' + A.num(n) + ' رسالة ✓', 3500); A.backup(); }, function (e) { A.toast(e && e.msg || 'الملف هذا ما ينفع'); });
      };
      if ($('#rem')) $('#rem').onclick = function () {
        var on = !S.reminder;
        A.api('/reminder', { on: on }).then(function () {
          S.reminder = on; $('#remT').classList.toggle('on', on);
          if (on && A.notifPerm() !== 'granted') A.enableNotif();
        }, function () { A.toast('ما فيه اتصال'); });
      };
    });
  };

  function blobB64(b) { return new Promise(function (res) { var fr = new FileReader(); fr.onload = function () { res(String(fr.result).split(',')[1] || ''); }; fr.readAsDataURL(b); }); }
  /* نجهّز ملف النسخة (نفس الصيغة للملف وللـ Drive). withCode: نضيف كود العائلة (نسخة ولي الأمر: Drive والملف) */
  var BXTRA = ['ch', 'rp', 'cap', 'bed', 'cm', 'fr', 'lv', 'fw', 'ef'];
  function buildBackup(kinds, withCode) {
    return NB.msgs.all().then(function (all) {
      all = all.filter(function (m) { return kinds.indexOf(m.k === 'sticker' ? 'draw' : m.k) >= 0 && !m.out; }).sort(function (a, b) { return a.t - b.t; });
      var parts = ['{"app":"nabd","v":1,"fam":' + JSON.stringify(S.acct.fam) + ',"name":' + JSON.stringify(S.prof.name) + ',"exported":' + Date.now() + (withCode && S.acct.code ? ',"code":' + JSON.stringify(S.acct.code) : '') + ',"profile":' + JSON.stringify(S.prof) + ',"msgs":['];
      var i = 0;
      return all.reduce(function (p, m) {
        return p.then(function () {
          var o = { id: m.id, chat: m.chat, s: m.s, k: m.k, t: m.t, text: m.text, mime: m.mime, dur: m.dur, wf: m.wf, w: m.w, h: m.h, st: m.st, r: m.r, re: m.re };
          BXTRA.forEach(function (k) { if (m[k] != null) o[k] = m[k]; });
          return (NB.media(m) ? blobB64(NB.media(m)) : Promise.resolve(null)).then(function (d) { if (d) o.data = d; parts.push((i++ ? ',' : '') + JSON.stringify(o)); });
        });
      }, Promise.resolve()).then(function () {
        parts.push(']}');
        var day = new Date().toISOString().slice(0, 10);
        return { file: new File(parts, 'nabd-' + day + '.json', { type: 'application/json' }), n: all.length };
      });
    });
  }
  /* كود العائلة في نسخة الأب أو الأم بس، مو من جهاز الطفل */
  function codeOk() { return !!(S.acct.code && A.isParent(S.me) && S.dev.trusted.indexOf(S.me) >= 0); }
  function exportBackup(kinds, btn) {
    btn.disabled = true; btn.innerHTML = '<span class="spin"></span>';
    buildBackup(kinds, codeOk()).then(function (r) {
      var file = r.file;
      var done = function () { NB.kv.set('lastBackup', Date.now()); A.toast('انحفظت النسخة ✓ (' + A.num(r.n) + ' رسالة)', 3500); };
      if (navigator.canShare && navigator.canShare({ files: [file] }) && A.plat() !== 'desktop') {
        return navigator.share({ files: [file], title: 'نسخة نبض' }).then(done, function (e) { if (e && e.name !== 'AbortError') download(file, done); });
      }
      download(file, done);
    }).catch(function () { A.toast('ما قدرنا نجهز النسخة'); }).then(function () { btn.disabled = false; btn.textContent = 'حفظ نسخة كاملة'; });
  }

  /* ===== ☁️ Google Drive ===== */
  function gdOpt() { return NB.kv.get('gdOpt').then(function (o) { return Object.assign({ chats: true, media: true }, o || {}); }); }
  function gdBackup(btn, quiet) {
    return gdOpt().then(function (o) {
      if (btn) { btn.disabled = true; btn.innerHTML = '<span class="spin"></span> نجهّز النسخة…'; }
      return buildBackup(o.chats ? (o.media ? ['text', 'voice', 'photo', 'draw'] : ['text', 'voice']) : (o.media ? ['photo', 'draw'] : []), true).then(function (r) {
        if (btn) btn.innerHTML = '<span class="spin"></span> نرفعها لـ Drive…';
        return GD.upload(r.file, { nabd: '1', fam: String(S.acct.fam || ''), n: String(r.n), who: String(S.me || '') }).then(function () {
          var t = Date.now(); NB.kv.set('gdLast', { t: t, n: r.n, size: r.file.size }); NB.kv.set('lastBackup', t);
          GD.prune(6); GD.email().then(function (e) { if (e) NB.kv.set('gdEmail', e); });
          if (!quiet) A.toast('☁️ انحفظت في Google Drive (' + A.num(r.n) + ' رسالة)', 3500);
        });
      });
    }).catch(function (e) { A.toast((e && e.msg) || 'ما قدرنا ننسخ على Drive', 3500); throw e; }).then(function () { if (btn) { btn.disabled = false; btn.textContent = '☁️ نسخ احتياطي Google Drive'; } }, function () { if (btn) { btn.disabled = false; btn.textContent = '☁️ نسخ احتياطي Google Drive'; } });
  }
  /* قائمة النسخ في Drive، ونرجّع اللي يختاره. onPick(file, json) */
  function gdPick(onPick) {
    var sh = A.sheet('<div class="row"><h2 class="grow fd" style="font-size:22px">☁️ نسخك في Drive</h2><button class="icb flat" id="x" aria-label="إغلاق">' + ic('close') + '</button></div><div id="gdl" class="col" style="gap:8px"><span class="small muted"><span class="spin"></span> نجيب القائمة…</span></div>');
    $('#x', sh).onclick = function () { sh.remove(); };
    GD.list().then(function (l) {
      var box = $('#gdl', sh); if (!box) return;
      if (!l.length) { box.innerHTML = '<div class="small muted" style="text-align:center;padding:18px">ما فيه نسخ في Drive لحد الحين</div>'; return; }
      box.innerHTML = l.map(function (f, i) {
        var ap = f.appProperties || {};
        return '<button class="card row gdrow" data-gi="' + i + '"><span style="font-size:28px">☁️</span><span class="grow col" style="gap:0;text-align:start"><b>' + A.fmtDate(new Date(f.createdTime).getTime()) + ' · ' + A.fmtTime(new Date(f.createdTime).getTime()) + '</b><small class="muted">' + (ap.n ? A.num(+ap.n) + ' رسالة · ' : '') + mb(+f.size || 0) + (i === 0 ? ' · الأحدث' : '') + '</small></span>' + ic('back', 'style="transform:scaleX(-1);color:var(--soft)"') + '</button>';
      }).join('');
      box.querySelectorAll('[data-gi]').forEach(function (b) {
        b.onclick = function () {
          var f = l[+b.dataset.gi]; b.disabled = true; b.querySelector('b').innerHTML = '<span class="spin"></span> نحمّل النسخة…';
          GD.download(f.id).then(function (blob) { return blob.text().then(function (t) { var j = JSON.parse(t); if (j.app !== 'nabd') throw 0; sh.remove(); onPick(new File([t], f.name, { type: 'application/json' }), j); }); })
            .catch(function () { A.toast('ما قدرنا نفتح النسخة'); b.disabled = false; });
        };
      });
    }, function (e) { var box = $('#gdl', sh); if (box) box.innerHTML = '<div class="err">' + esc((e && e.msg) || 'ما قدرنا نوصل لـ Drive') + '</div>'; });
    return sh;
  }
  function gdRestoreHere() {
    gdPick(function (file) {
      A.importBackup(file, A.deviceChats()).then(function (n) { A.toast('☁️ رجعت ' + A.num(n) + ' رسالة من Drive ✓', 3500); A.backup(); }, function (e) { A.toast(e && e.msg || 'النسخة هذي ما تنفع'); });
    });
  }
  /* بعد الرجوع من صفحة Google (آيفون): نكمّل اللي كان مطلوب */
  A.gdResume = function () {
    var act = GD.takeAct(); if (!act) return;
    if (act === 'backup') { A.backup(); setTimeout(function () { gdBackup($('#gdB')); }, 400); }
    else if (act === 'restore') { A.backup(); setTimeout(gdRestoreHere, 400); }
    else if (act === 'pick') A.gdWelcomePick();
  };
  /* جهاز جديد (شاشة الترحيب): نختار نسخة من Drive، ونعبّي الكود منها، ونرجع للعائلة */
  A.gdWelcomePick = function () {
    gdPick(function (file, j) {
      S.restoreFile = file; A.welcome();
      var c = $('#code'); if (c && j.code) { c.value = j.code; A.toast('☁️ لقينا كود العائلة في النسخة، اضغط «رجّعني للعائلة»', 4000); }
    });
  };
  A.gdWelcome = function () { GD.signIn('pick').then(function () { A.gdWelcomePick(); }, function (e) { if (e && e.msg) A.toast(e.msg); }); };
  /* تذكير الرئيسية: صارت النسخة أقدم من أسبوع؟ */
  A.gdDue = function () {
    if (!GD.ok() || !A.isParent(S.me) || S.dev.trusted.indexOf(S.me) < 0) return Promise.resolve(false);
    return Promise.all([NB.kv.get('gdLast'), NB.kv.get('gdOn')]).then(function (r) { return !!r[1] && (!r[0] || Date.now() - r[0].t > 7 * 864e5); });
  };
  A.gdNow = function (btn) { GD.signIn('backup').then(function () { return gdBackup(btn); }).catch(function (e) { if (e && e.msg && !btn) A.toast(e.msg); }); };

  function download(file, done) {
    var u = URL.createObjectURL(file), a = document.createElement('a');
    a.href = u; a.download = file.name; document.body.appendChild(a); a.click(); a.remove();
    setTimeout(function () { URL.revokeObjectURL(u); }, 20000); done();
  }
  A.importBackup = function (file, onlyChats) {
    return file.text().then(function (t) {
      var j; try { j = JSON.parse(t); } catch (e) { throw { msg: 'الملف هذا مو نسخة نبض' }; }
      if (!j || j.app !== 'nabd' || !Array.isArray(j.msgs)) throw { msg: 'الملف هذا مو نسخة نبض' };
      if (S.acct && j.fam && S.acct.fam && j.fam !== S.acct.fam) throw { msg: 'النسخة هذي لعائلة ثانية' };
      var n = 0;
      return j.msgs.reduce(function (p, o) {
        return p.then(function () {
          return NB.msgs.get(o.id).then(function (old) {
            if (old) return;
            // كل جهاز ياخذ بس محادثات أصحابه
            if (onlyChats && onlyChats.indexOf(o.chat) < 0) return;
            var m = { id: o.id, chat: o.chat, s: o.s, k: o.k, t: o.t, st: o.st || {}, r: o.r || [] };
            BXTRA.forEach(function (k) { if (o[k] != null) m[k] = o[k]; });
            if (o.text != null) m.text = o.text;
            ['mime', 'dur', 'wf', 'w', 'h', 're'].forEach(function (k) { if (o[k] != null) m[k] = o[k]; });
            if (o.data) { var bin = atob(o.data), u = new Uint8Array(bin.length); for (var i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i); m.buf = u.buffer; m.mime = o.mime || ''; }
            n++; return NB.msgs.put(m);
          });
        });
      }, Promise.resolve()).then(function () { return n; });
    });
  };

  A.boot();
})(A);
