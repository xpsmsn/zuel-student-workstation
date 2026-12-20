/* 周次与校准回归测试（v2.8.4 当前实现）
   用法: node scripts/test/test-week-calib.js shared/workstation.html

   旧版测的 weekMonday / weekAnchor / calibrateWeek / clearWeekCalibration / ensureSemesterObj
   在现行实现里已经不存在（改为「反推开学日」模型）。本脚本按现行源码重写，覆盖：
     [1] semesterWeek：默认周日翻页、firstDay 可配置、未开学/假期中/缺开学日
     [2] syncFirstWeekStart：选定日期自动对齐到那一周周日
     [3] openWeekCalibrate / saveWeekCalib：弹窗 + 「今天是第 N 周」反推开学日 + 手动改开学日
     [4] calWeekRange：校历页周次区间
     [5] renderTopbarWeek：第 N 周 / 未开学 / 假期中 / 不显示学期名
   抽取当前源码里的函数片段到 vm 里跑，只替换保存与渲染的最小桩，不测旧函数名。 */
const fs = require('fs');
const vm = require('vm');
const html = fs.readFileSync(process.argv[2] || 'shared/workstation.html', 'utf8');
const scripts = [...html.matchAll(/<script[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]);
const big = scripts.sort((a, b) => b.length - a.length)[0].replace(/\r\n/g, '\n');

function grabFn(src, name){
  const key = 'function ' + name + '(';
  const start = src.indexOf(key);
  if (start < 0) return '';
  const end = src.indexOf('\n}', start);
  if (end < 0) return '';
  return src.slice(start, end + 2);
}
const names = ['weekFirstDay', '_weekStartOf', 'semesterWeek', 'syncFirstWeekStart',
  'weekFirstHintText', 'openWeekCalibrate', 'saveWeekCalib', 'calWeekRange', 'renderTopbarWeek'];
const snippets = [];
const missed = [];
names.forEach(n => {
  const s = grabFn(big, n);
  if (s) snippets.push(s); else missed.push(n);
});
if (missed.length) { console.error('未抓到: ' + missed.join(', ')); process.exit(2); }

let pass = 0, fail = 0;
const ok = (label, cond, extra) => {
  if (cond) { pass++; console.log('  ✓ ' + label + (extra ? '  ' + extra : '')); }
  else { fail++; console.log('  ✗ ' + label + (extra ? '  ' + extra : '')); }
};
const escHtml = s => String(s == null ? '' : s)
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const els = {};
const sandbox = {
  console, Date, Number, String, Math, JSON, isNaN, Array, Object, Set, Map,
  WEEK_CN: ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'],
  esc: escHtml,
  fmtDate: () => '2026-12-20 10:00',
  S: {},
  saved: 0,
  __toast: '',
  save(){ sandbox.saved++; },
  toast(m){ sandbox.__toast = String(m); },
  closeModal(){},
  renderSettings(){},
  renderBatchBar(){},
  syncThemeUI(){},
  $: id => els[id] || (els[id] = { innerHTML: '', value: '', textContent: '' })
};
sandbox.window = sandbox;
sandbox.document = {
  getElementById: id => sandbox.$(id),
  querySelector: () => null,
  querySelectorAll: () => []
};
sandbox.localStorage = { getItem(){ return null; }, setItem(){}, removeItem(){} };
vm.createContext(sandbox);
try {
  vm.runInContext(snippets.join('\n') + '\nlet _calibWeek = 1;\nlet _calibDateTouched = false;', sandbox, { filename: 'week-calib.js' });
  pass++;
  console.log('  ✓ 周次相关函数已从当前源码抽取并编译');
} catch (e) {
  console.error('  ✗ 抽取的周次代码编译失败：' + e.message);
  process.exit(2);
}
const R = k => vm.runInContext(k, sandbox);
const wk = iso => {
  const j = R('(function(){ var w = semesterWeek(new Date(' + JSON.stringify(iso + 'T00:00:00') + ')); return w ? JSON.stringify(w) : "null"; })()');
  return j === 'null' ? null : JSON.parse(j);
};
const ymd = d => d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');

console.log('');
console.log('[1] 基础推算：默认周日为每周第一天');
R("S.semester = { name:'测试学期', start:'2026-09-06', weeks:18, firstDay:0 };");
ok('默认 firstDay = 0（周日）', R('weekFirstDay()') === 0);
ok('开学当天（周日 9/6）是第 1 周', wk('2026-09-06').raw === 1);
ok('同一周周六 9/12 仍是第 1 周', wk('2026-09-12').raw === 1);
ok('周日 9/13 翻到第 2 周', wk('2026-09-13').raw === 2);
ok('10/3（周六）落在第 4 周（校历口径）', wk('2026-10-03').raw === 4, 'got=' + wk('2026-10-03').raw);
ok('10/4（周日）翻到第 5 周', wk('2026-10-04').raw === 5);
ok('开学前 9/1 推回第 0 周（页面显示「未开学」）', wk('2026-09-01').raw === 0, 'got=' + wk('2026-09-01').raw);
R("S.semester.firstDay = 1;");
ok('firstDay=1（周一为界）时 9/6 周日仍算第 1 周', wk('2026-09-06').raw === 1);
ok('firstDay=1 时 9/7 周一翻到第 2 周', wk('2026-09-07').raw === 2);
R("S.semester = { name:'T', start:'', weeks:18 };");
ok('没填开学日 → semesterWeek() 返回 null', R('semesterWeek(new Date()) === null') === true);
R("S.semester = { name:'T', start:'bad-date', weeks:18 };");
ok('开学日非法 → 返回 null（不崩）', R('semesterWeek(new Date()) === null') === true);
R("S.semester = { name:'T', start:'2026-09-06' };");
ok('缺 weeks 时按 18 周兜底', wk('2026-09-06').weeks === 18);
ok('超出总周数时仍返回数字（页面显示「假期中」）', wk('2027-03-01').raw > 18, 'got=' + wk('2027-03-01').raw);
ok('_weekStartOf：周日口径 → 2026-08-30',
  R("(function(){ var d = _weekStartOf(new Date('2026-09-02T00:00:00'), 0); return d.getFullYear() + '-' + String(d.getMonth()+1).padStart(2,'0') + '-' + String(d.getDate()).padStart(2,'0'); })()") === '2026-08-30');
ok('_weekStartOf：周一口径 → 2026-08-31',
  R("(function(){ var d = _weekStartOf(new Date('2026-09-02T00:00:00'), 1); return d.getFullYear() + '-' + String(d.getMonth()+1).padStart(2,'0') + '-' + String(d.getDate()).padStart(2,'0'); })()") === '2026-08-31');

console.log('');
console.log('[2] 选定第 1 周开始日期：自动对齐到那一周周日');
sandbox.__toast = ''; sandbox.saved = 0;
R("S.semester = { name:'', start:'', weeks:18 };");
R("syncFirstWeekStart('2026-09-09');");
ok('选周三 9/9 → 存成所在周的周日 9/6', R('S.semester.start') === '2026-09-06', R('S.semester.start'));
ok('firstDay 固定为 0', R('S.semester.firstDay') === 0);
ok('保存并提示原始日期', sandbox.saved === 1 && sandbox.__toast.indexOf('2026-09-09') >= 0, sandbox.__toast);
ok('提示语说明第 1 周从哪天开始（周日 9/6）', R('weekFirstHintText()').indexOf('第 1 周从 2026-09-06（星期日）开始') === 0, R('weekFirstHintText()'));
sandbox.__toast = '';
R("syncFirstWeekStart('');");
ok('清空开始日期 → start 为空并提示已清空', R('S.semester.start') === '' && sandbox.__toast.indexOf('已清空') >= 0);

console.log('');
console.log('[3] 校准周次：今天是第 N 周 → 反推开学日');
R("S.semester = { name:'测试学期', start:'2026-09-06', weeks:18, firstDay:0 };");
R("openWeekCalibrate(4);");
const modal = R("$('modalRoot').innerHTML");
ok('弹窗含标题 / 今天是 / 日期输入 / 加减按钮 / 保存',
  modal.indexOf('校准周次') >= 0 && modal.indexOf('今天是') >= 0 && modal.indexOf('id="semStart"') >= 0
  && modal.indexOf('bumpWeek(-1)') >= 0 && modal.indexOf('bumpWeek(1)') >= 0 && modal.indexOf('saveWeekCalib()') >= 0);
ok('打开时预选第 4 周', R('_calibWeek') === 4);
const now = new Date();
const tod = new Date(now.getFullYear(), now.getMonth(), now.getDate());
const target = new Date(tod.getTime() - 3 * 7 * 86400000);
const backDays = (target.getDay() + 7) % 7;
target.setDate(target.getDate() - backDays);
sandbox.__toast = '';
R("S.semester = { name:'测试学期', start:'', weeks:18, firstDay:0 };");
R("_calibWeek = 4; _calibDateTouched = false; $('semStart').value = '';");
R("saveWeekCalib();");
ok('按「今天是第 4 周」反推开学日（对齐到周日）', R('S.semester.start') === ymd(target), R('S.semester.start'));
ok('保存后再算今天 = 第 4 周', wk(ymd(tod)).raw === 4, 'got=' + wk(ymd(tod)).raw);
ok('保存后 toast 报告第 4 周', sandbox.__toast.indexOf('第 4 周') >= 0, sandbox.__toast);
ok('保存后顶栏周次徽章同步显示第 4 周', R("$('weekChip').innerHTML").indexOf('第 4 周') >= 0);
sandbox.__toast = '';
R("S.semester = { name:'测试学期', start:'', weeks:18, firstDay:0 };");
R("_calibWeek = 2; _calibDateTouched = true; $('semStart').value = '2026-09-06';");
R("saveWeekCalib();");
ok('手动改了开始日期：按所选日期保存（2026-09-06）', R('S.semester.start') === '2026-09-06', R('S.semester.start'));
ok('手动保存提示周次已校准', sandbox.__toast.indexOf('周次已校准') >= 0, sandbox.__toast);

console.log('');
console.log('[4] 校历页周次区间 calWeekRange');
R("S.semester = { name:'T', start:'2026-09-06', weeks:18, firstDay:0 };");
ok('第 1 周 = 9 月 6 日 ~ 9 月 12 日', R('calWeekRange(1)') === '9 月 6 日 ~ 9 月 12 日', R('calWeekRange(1)'));
ok('第 4 周 = 9 月 27 日 ~ 10 月 3 日', R('calWeekRange(4)') === '9 月 27 日 ~ 10 月 3 日', R('calWeekRange(4)'));
R("S.semester.start = '';");
ok('未设开学日 → 空字符串', R('calWeekRange(1)') === '');
R("S.semester.start = 'bad-date';");
ok('非法开学日 → 空字符串', R('calWeekRange(1)') === '');

console.log('');
console.log('[5] 顶栏周次徽章 renderTopbarWeek');
const today = new Date();
const d0 = new Date(today.getFullYear(), today.getMonth(), today.getDate());
const sun = new Date(d0);
sun.setDate(sun.getDate() - ((d0.getDay() + 7) % 7));
R("S.semester = { name:'2026-2027 学年第一学期', start:" + JSON.stringify(ymd(sun)) + ", weeks:18, firstDay:0 };");
R('renderTopbarWeek();');
let chip = R("$('weekChip').innerHTML");
ok('顶栏显示日期 + 第 1 周', chip.indexOf('第 1 周') >= 0 && chip.indexOf('月') >= 0, chip);
ok('不再显示学期名（v2.1.2 口径，只留周次）', chip.indexOf('2026-2027 学年第一学期') < 0 && chip.indexOf('wk-sem') < 0);
const future = new Date(sun); future.setDate(future.getDate() + 21);
R("S.semester.start = " + JSON.stringify(ymd(future)) + ";");
R('renderTopbarWeek();');
ok('还没到开学日 → 显示「未开学」', R("$('weekChip').innerHTML").indexOf('未开学') >= 0, R("$('weekChip').innerHTML"));
const past = new Date(sun); past.setDate(past.getDate() - 21 * 7);
R("S.semester = { name:'测试学期', start:" + JSON.stringify(ymd(past)) + ", weeks:18, firstDay:0 };");
R('renderTopbarWeek();');
ok('超过总周数 → 显示「假期中」', R("$('weekChip').innerHTML").indexOf('假期中') >= 0, R("$('weekChip').innerHTML"));
R("S.semester.name = '';");
R('renderTopbarWeek();');
ok('没填学期名时不显示周次段（只显示日期）', R("$('weekChip').innerHTML").indexOf('｜') < 0);

console.log('');
console.log('=========================');
console.log('  通过：' + pass + ' / 失败：' + fail);
process.exit(fail === 0 ? 0 : 1);
