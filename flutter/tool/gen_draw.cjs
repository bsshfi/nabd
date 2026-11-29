// يطلّع بيانات الرسم (صفحات التلوين، الدروس، الألوان) من draw.js حق الويب إلى assets/draw/data.json
// الاستخدام: node tool/gen_draw.cjs path/to/draw.js
const fs = require('fs'), vm = require('vm');
let src = fs.readFileSync(process.argv[2], 'utf8');
src = src.replace('return { Engine: Engine,', 'return { LESSONS: LESSONS, COLORS: COLORS, PALETTE: PALETTE, BGS: BGS, LETTERS: LETTERS, DIGITS: DIGITS, Engine: Engine,');
const ctx = { window: {}, localStorage: { getItem() { return null; } }, document: {}, navigator: {} };
vm.createContext(ctx);
vm.runInContext(src + ';this.DR = DR;', ctx);
const D = ctx.DR, pages = {};
for (const k of Object.keys(D.PAGES)) pages[k] = { c: D.PAGES[k].c, n: D.PAGES[k].n, p: D.PAGES[k].p };
const out = { pages, order: Object.keys(D.PAGES), lessons: D.LESSONS, colors: D.COLORS, palette: D.PALETTE, bgs: D.BGS, letters: D.LETTERS, digits: D.DIGITS };
fs.writeFileSync(__dirname + '/../assets/draw/data.json', JSON.stringify(out));
console.log('pages', out.order.length, 'lessons', out.lessons.length);
