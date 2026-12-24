/* v1.9.2 导入增强回归测试
   用法: node scripts/test-import.js workstation.html

   覆盖范围（随 v2.8.4 第 4 轮更新）：
     [1] 表头不在第 1 行的表（「入党积极分子名册」真实结构：前 3 行是标题带/盖章/填报日期）
         能被正确解析 —— 老代码写死 arr[0] 当表头，这类表全部错位，辅导员看到的是「导入 0 人」
     [2] 名册导入 → 政治面貌自动同步为「入党积极分子」，且不降级已是党员/发展对象的人
     [3] 班委的同义词（班干部 / 班级委员 / 班级职务 / 职务 / 担任职务）都归一到「班委」
     [4] 老样式的表（表头就在第 1 行）行为完全不变，不会因为新逻辑被改坏
     [7] 铁律①②③ 在「新增/合并」与「新建批次」两条路径下结果一致（入口统一 filterSkippedCols）
     [8] 空值哨兵：整格严格等值才当空；「无违纪记录」「暂无既往病史」「家庭无其他成员」等真实内容不被误伤
     [9] 多工作表：同类型档案表自动合并并明示表名/行数；不能合并的表显式列出表名、行数与原因
     [10] 现行列名口径：家庭电话 / 家长电话各自独立；床位 → 床位号（dormParts 优先读床位号）

   桩设计沿用 test-library.js：DOM 元素按 id 缓存，localStorage 用 Map 顶替。 */
const fs = require('fs'), vm = require('vm');
const html = fs.readFileSync(process.argv[2] || 'shared/workstation.html', 'utf8');

let failN = 0;
const fail = m => { console.error('  ✗ ' + m); failN++; };
const pass = m => console.log('  ✓ ' + m);
const eq = (got, want, label) =>
  got === want ? pass(`${label} = ${JSON.stringify(got)}`) : fail(`${label} = ${JSON.stringify(got)}，应为 ${JSON.stringify(want)}`);

/* ── 沙盒骨架（同 test-library.js，保持两套测试行为一致） ── */
function el(){ return {
  innerHTML:'', textContent:'', value:'', placeholder:'', checked:false, files:null,
  offsetWidth:0, clientWidth:0, style:{}, dataset:{}, result:'', _h:null,
  classList:{ add(){}, remove(){}, toggle(){}, contains(){ return false; } },
  setAttribute(){}, removeAttribute(){}, getAttribute(){ return null; },
  addEventListener(){}, removeEventListener(){},
  appendChild(){}, removeChild(){}, click(){}, scrollTo(){}, focus(){}, select(){}, closest(){ return null; },
  querySelector(){ return null; }, querySelectorAll(){ return []; }
};}
function fresh(){
  const store = new Map();
  const cache = new Map();
  let confirmCb = null;
  const mk = id => { const e = el(); e.id = id; cache.set(id, e); return e; };
  const opened = [];
  const timers = [];
  const sandbox = {
    console, setTimeout, clearTimeout,
    setInterval:(fn, ms)=>{ timers.push({ fn, ms }); return timers.length; },
    clearInterval(){},
    document: {
      getElementById: id => cache.has(id) ? cache.get(id) : mk(id),
      querySelector: () => el(), querySelectorAll: () => [],
      createElement: () => el(), addEventListener(){}, execCommand: () => true,
      body: mk('__body'),
      documentElement:{ setAttribute(){}, removeAttribute(){}, getAttribute(){ return null; } }
    },
    localStorage:{
      getItem:k=>store.has(k)?store.get(k):null,
      setItem:(k,v)=>store.set(k,String(v)),
      removeItem:k=>store.delete(k)
    },
    location:{ reload(){} },
    Blob:function(parts, opts){ this.parts = parts; this.type = (opts && opts.type) || ''; },
    URL:{ createObjectURL:()=> 'blob:test', revokeObjectURL(){} },
    confirm:()=>{ throw new Error('系统 confirm() 被调用 —— 应使用 askConfirm'); },
    prompt:()=>{ throw new Error('系统 prompt() 被调用'); },
    alert:()=>{},
    open:(u)=>{ opened.push(u); return null; },
    matchMedia:()=>({ matches:false, addEventListener(){}, removeEventListener(){}, addListener(){} }),
    ResizeObserver:function(){ this.observe=()=>{}; this.disconnect=()=>{}; },
    navigator:{ userAgent:'node' },
    __confirmYes(){ const cb = confirmCb; confirmCb = null; if(cb) cb(); },
    __setConfirmCb(cb){ confirmCb = cb; },
    __opened: opened,
    __timers: timers,
    __store: store
  };
  sandbox.window = sandbox;
  return { sandbox, store, opened };
}

const blocks = [...html.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script>/gi)].map(m=>m[1]);
const appSrc = blocks.filter(s=>s.includes('function doImport')).sort((a,b)=>b.length-a.length)[0];
if(!appSrc){ console.error('找不到应用脚本块'); process.exit(1); }

const hooked = appSrc
  .replace('function askConfirm(opts){',
    'function askConfirm(opts){ __setConfirmCb(opts.onOk||null); if(window.__lastAsk) window.__lastAsk(opts);');

const { sandbox, store } = fresh();
vm.createContext(sandbox);
try{
  vm.runInContext(hooked, sandbox, { filename:'app.js' });
  pass('应用脚本编译通过');
}catch(e){ fail('应用脚本编译失败：' + e.message); process.exit(1); }

const R = k => vm.runInContext(k, sandbox);

/* ── 夹具：照抄真实文件《20260706附件6 入党积极分子名册》的结构 ──
   第 1 行「附件6：」/ 第 2 行标题 / 第 3 行盖章+填报日期 / 第 4 行才是真表头 /
   第 5 行是「培养联系人 1 | 2」子表头 / 第 6 行起是数据。
   日期列确认在 Excel 里是 yyyy/m/d 格式（已核对原文件 number_format），所以这里直接写日期串。 */
const ROSTER_HEADER = ['序号','所在党支部','姓名','学号/\n职工号','性别','民族','籍贯','出生日期',
  '递交入党申请书时间','团组织推优时间','确定为入党积极分子时间','培养联系人',null,'已取得学历',
  '学生类别/人员类别','年级','学制','担任职务','党支部书记姓名','二级党委备案情况'];

/* 拿真实底库前 5 人的学号/姓名来造名册，这样"二次导入"才能真的匹配上 */
R(`if(!S.batches.length){ S.batches.push(makeBatch('测试批次','demo',SEED_DATA.map(d=>({...d})))); attachBatch(S.batches[0].id); }`);
const seeds = R(`SEED_DATA.slice(0,5).map(s=>({id:String(s['学号']), name:s['姓名']}))`);
R(`setStudents(SEED_DATA.map(d=>({...d})));`);

const rosterArr = [
  ['附件6：'],
  ['中南财经政法大学                  党委入党积极分子名册\n（截止时间：2026年6月30日）'],
  ['二级党委（盖章）：', null,null,null,null,null,null,null,null,null,null,null,null,null,null,'填报日期：',null,'     年     月    日'],
  ROSTER_HEADER,
  [null,null,null,null,null,null,null,null,null,null,null,'1','2'],      // 子表头行（不是人）
  ...seeds.map((s,i)=>[
    i+1, '外国语学院本科生第一党支部', s.name, s.id, '女', '汉族', '福建武平',
    '2025/1/5', '2025/10/9', '2026/1/8', '2026/1/13', '李怡奕', '李涛',
    '高中', '大学本科生', '2025级', 4, i===2 ? '组织委员' : '无', '李涛', '同意'
  ]),
  // 一行真正的"烂行"：有姓名没学号 —— 必须被点名报出来，且行号是 Excel 真实行号
  [999, '外国语学院本科生第一党支部', '缺学号的同学', null, '男', '汉族', '湖北武汉',
   '2025/1/5', '2025/10/9', '2026/1/8', '2026/1/13', '李怡奕', '李涛',
   '高中', '大学本科生', '2025级', 4, '无', '李涛', '同意']
];
/* 预期 Excel 行号：#1~#4 前四行，表头 = 第 4 行，子表头 = 第 5 行，数据从第 6 行起，
   5 条正常数据 → 第 6~10 行，最后那行烂行 → 第 11 行。 */

/* 用应用自己的三个函数走一遍「解析一张表」的全过程（与 handleFile 完全同路），
   这样测的就是真代码，而不是测试里另写一套。 */
function parseSheet(arr, fileName){
  const hIdx = R(`locateHeaderRow(${JSON.stringify(arr)})`);
  const hdr = (arr[hIdx] || []).map(h => h == null ? '' : String(h));
  R(`(function(){
    const arr = ${JSON.stringify(arr)};
    const hdr = ${JSON.stringify(hdr)};
    const p = buildRawRows(arr, ${hIdx}, hdr);
    buildImportState(hdr, p.rows, ${JSON.stringify(fileName)}, ${hIdx}, p.rowNos);
  })()`);
  return hIdx;
}

console.log('\n[1] 表头不在第 1 行：名册能被正确定位与解析');
const hIdx = parseSheet(rosterArr, '20260706附件6 入党积极分子名册.xls');
eq(hIdx, 3, 'locateHeaderRow 找到的表头下标');
eq(R('importState.kind'), 'roster', '识别为「入党积极分子名册」(kind)');
eq(R(`importState.cols.indexOf('学号') >= 0`), true, '「学号/职工号」已归一为「学号」主键');
eq(R(`importState.cols.indexOf('姓名') >= 0`), true, '姓名列已识别');
eq(R('importState.rows.length'), 6, '有效数据行数（5 条正常 + 1 条烂行；子表头行被剔掉）');
eq(R(`importState.rows.every(r=>r['学号']===undefined || String(r['学号']).length>0)`), true, '没有整行空学号的噪声行');

console.log('\n[2] Excel 行号：报错要指向原表的真实行');
eq(R('excelRowNo(5)'), 11, '第 6 条数据（烂行）对应的 Excel 行号');
eq(R('excelRowNo(0)'), 6, '第 1 条数据对应的 Excel 行号');

console.log('\n[3] 名册导入 → 政治面貌自动同步，且不降级');
/* 把第 4 个人预设成「中共预备党员」，验证闸门①不降级 */
const guard = seeds[3];
R(`S.students.find(s=>String(s['学号'])==='${guard.id}')['政治面貌'] = '中共预备党员';`);
const beforeN = R('S.students.length');
R(`importState.mode = 'append'; doImport();`);
const res = R('importState.result');
eq(R('S.students.length'), beforeN, '没有新增学生（全部按学号匹配上了）');
eq(res.rosterSynced, 4, '同步为「入党积极分子」的人数');
eq(res.rosterKept, 1, '因已是党员/预备党员而保住的 人数');
eq(res.skipped, 1, '异常行（学号为空）行数');
eq(JSON.stringify(res.badRows), JSON.stringify([11]), '异常行的 Excel 行号');
for(let i = 0; i < 5; i++){
  const s = seeds[i];
  const pol = R(`(S.students.find(x=>String(x['学号'])==='${s.id}')||{})['政治面貌']`);
  if(i === 3) eq(pol, '中共预备党员', `${s.name} 的党员身份未被降级`);
  else eq(pol, '入党积极分子', `${s.name} 的政治面貌已同步`);
}
eq(R(`(S.students.find(x=>String(x['学号'])==='${seeds[0].id}')||{})['所在党支部']`),
   '外国语学院本科生第一党支部', '名册的党支部信息写入学生档案');
eq(R(`(S.students.find(x=>String(x['学号'])==='${seeds[0].id}')||{})['确定为入党积极分子时间']`),
   '2026/1/13', '确定为积极分子的时间写入学生档案');

console.log('\n[4] 政治面貌下拉已含「入党积极分子」「发展对象」');
const presets = R(`JSON.stringify(SELECT_PRESETS['政治面貌'])`);
if(presets.includes('入党积极分子')) pass('选项含「入党积极分子」'); else fail('选项缺「入党积极分子」：' + presets);
if(presets.includes('发展对象')) pass('选项含「发展对象」'); else fail('选项缺「发展对象」');
eq(R(`isSelectField('政治面貌')`), true, '政治面貌仍走下拉选择');

console.log('\n[5] 班委同义词归一');
[['班干部','班委'], ['班级委员','班委'], ['班级职务','班委'], ['职务','班委'], ['担任职务','班委'], ['班委','班委']]
  .forEach(([raw, want])=>{
    const got = R(`normalizeKey(${JSON.stringify(raw)})`);
    got === want ? pass(`「${raw}」→「${want}」`) : fail(`「${raw}」→「${got}」，应为「${want}」`);
  });
/* 端到端：一张只写「班干部」的表，导入后应落进「班委」列，并能被「班委成员」视图筛出来 */
parseSheet([['学号','姓名','班干部'], [seeds[0].id, seeds[0].name, '班长']], '班干部表.xlsx');
eq(R(`importState.cols.indexOf('班委') >= 0`), true, '「班干部」列归一为「班委」');
eq(R('importState.kind'), 'student', '普通学生表不会被误判为名册');
R(`importState.mode='append'; doImport();`);
eq(R(`(S.students.find(x=>String(x['学号'])==='${seeds[0].id}')||{})['班委']`), '班长', '班干部值落进班委列');
eq(R(`S.students.filter(s=>s['班委']).length > 0`), true, '「班委成员」视图有数据可筛');

console.log('\n[6] 老样式的表（表头第 1 行）行为不变');
const legacy = [['学号','姓名','政治面貌','备注（保密）'], [seeds[1].id, seeds[1].name, '共青团员', '这是辅导员备注']];
const lIdx = parseSheet(legacy, '老表.xlsx');
eq(lIdx, 0, '表头就在第 1 行 → 仍取第 1 行');
eq(R('importState.kind'), 'student', '老表不会被误判为名册');
eq(R('excelRowNo(0)'), 2, '老表行号仍从第 2 行起');
R(`S.students.find(x=>String(x['学号'])==='${seeds[1].id}')['备注（保密）'] = '原来的备注';`);
R(`importState.mode='append'; doImport();`);
eq(R(`(S.students.find(x=>String(x['学号'])==='${seeds[1].id}')||{})['备注（保密）']`),
   '原来的备注', '铁律①：备注仍不被覆盖');

const ok = (cond, label) => cond ? pass(label) : fail(label);

console.log('\n[7] 铁律①②③：「新增/合并」与「新建批次」必须给出同一套结果');
/* 背景：doImport 的 new 分支与 doImportMerge 原先各写一份「按列合并」。
   现行实现里两段循环仍然各管一条路径，但入口统一走 filterSkippedCols，
   且「备注永不覆盖 / 空值不覆盖 / 本次没出现的列原样保留」三条铁律必须同时成立。
   这里用**真实形状的表**（parseSheet 产出 rows/cols，不再手工拼一份与 cols 不一致的假数据）
   走两条路径逐条断言。 */
const IRON_ID = String(seeds[2].id);
const ironRowsAoa = [
  ['学号', '姓名', '民族', '班委', '备注（保密）'],
  [IRON_ID, '甲', '汉族', '班长', '表内第一行备注'],
  [IRON_ID, '乙', '', '', '表内第二行备注']
];
const ironResult = {};
['append', 'new'].forEach(mode=>{
  R("S.batches = []; S.activeBatchId = null; S.students = [];" +
    "S.batches.push(makeBatch('铁律测试','demo',[{'学号':'" + IRON_ID + "','姓名':'原始','备注（保密）':'辅导员原备注','民族':'汉族','班委':'原班委','宿舍':'滨湖1栋-601'}]));" +
    "attachBatch(S.batches[0].id);");
  parseSheet(ironRowsAoa, '铁律表.xlsx');
  R("importState.mode='" + mode + "'; doImport();");
  ironResult[mode] = R("(function(){" +
    "const s = S.students.find(x=>String(x['学号'])==='" + IRON_ID + "') || {};" +
    "return { remark:s['备注（保密）'], nation:s['民族'], committe:s['班委'], dorm:s['宿舍']," +
    " n:S.students.length, internalMerged:(importState.result||{}).internalMerged };" +
    "})()");
});
[['append','新增/合并'], ['new','新建批次']].forEach(([mode, tag])=>{
  const r = ironResult[mode] || {};
  ok(r.remark !== '表内第二行备注', '[' + tag + '] 铁律①：备注不被后一行覆盖');
  ok(r.committe === '班长', '[' + tag + '] 铁律②：空值不覆盖（班委保持「班长」，没被空值清掉）');
  ok(r.nation === '汉族', '[' + tag + '] 空值不覆盖（民族保持「汉族」）');
  eq(r.n, 1, '[' + tag + '] 同一学号只留一条记录');
  eq(r.internalMerged, 1, '[' + tag + '] 表内同学号合并计数 internalMerged');
});
/* ── 逐路径的具体期望 ── */
eq(ironResult.append && ironResult.append.remark, '辅导员原备注', '[新增/合并] 备注恒为辅导员原有的那条');
eq(ironResult.append && ironResult.append.committe, '班长', '[新增/合并] 非空字段更新到新值，空值不回退');
eq(ironResult.append && ironResult.append.dorm, '滨湖1栋-601', '[新增/合并] 铁律③：不在本次表里的列不动（宿舍保留）');
eq(ironResult.new && ironResult.new.remark, '表内第一行备注', '[新建批次] 备注取本表首次出现的值');
eq(ironResult.new && ironResult.new.committe, '班长', '[新建批次] 第二行的空值不覆盖');
eq(ironResult.new && ironResult.new.dorm, undefined, '[新建批次] 新批次只含本次表的列（宿舍未出现在表里）');

/* ── 勾选排除（skipCols）：两条路径同口径过滤（入口统一走 filterSkippedCols） ── */
const skipResult = {};
['append', 'new'].forEach(mode=>{
  R("S.batches = []; S.activeBatchId = null; S.students = [];" +
    "S.batches.push(makeBatch('排除列测试','demo',[{'学号':'" + IRON_ID + "','姓名':'原始','备注（保密）':'辅导员原备注','民族':'汉族','班委':'原班委'}]));" +
    "attachBatch(S.batches[0].id);");
  parseSheet(ironRowsAoa, '排除列表.xlsx');
  R("importState.skipCols = new Set(['班委']); importState.mode='" + mode + "'; doImport();");
  skipResult[mode] = R("(function(){" +
    "const s = S.students.find(x=>String(x['学号'])==='" + IRON_ID + "') || {};" +
    "return { committe:s['班委'], hasCommitte:Object.prototype.hasOwnProperty.call(s,'班委') };" +
    "})()");
});
eq(skipResult.append && skipResult.append.committe, '原班委', '[新增/合并] 取消勾选的列不参与导入（班委保留原值）');
eq(skipResult.append && skipResult.append.hasCommitte, true, '[新增/合并] 取消勾选的列不会被删掉');
eq(skipResult.new && skipResult.new.hasCommitte, false, '[新建批次] 取消勾选的列不写入新记录');

/* ── 静态断言：入口统一过滤，不许某一模式绕过 ── */
eq((appSrc.match(/function filterSkippedCols\s*\(/g) || []).length, 1, '★ filterSkippedCols 只有一个定义');
ok((appSrc.match(/filterSkippedCols\s*\(/g) || []).length >= 3, '★ 导入入口统一走 filterSkippedCols（1 定义 + doImport / doImportMerge 两处调用）');

console.log('\n[8] 空值哨兵：整格严格等值才算占位符（防误伤真实内容）');
/* 学工系统导出的真实模板（189 行）里，住宿地址出现过 "-"（2 行，走读/不住校）。
   若把它当真值：宿舍看板会出现一个叫「-」的房间，查寝打分表也会带上它。
   哨兵判定必须**整格 trim 后完全等于清单项**：绝不做包含式匹配 ——
   「无违纪记录」「暂无既往病史」「家庭无其他成员」等真实内容必须原样保留。 */
if(R('typeof sentinelToEmpty') !== 'function'){
  fail('sentinelToEmpty 还没实现 —— 后续哨兵断言无法进行');
} else {
  const sent = v => R("JSON.stringify(sentinelToEmpty(" + JSON.stringify(v) + "))");
  eq(R('JSON.stringify(EMPTY_SENTINEL_WORDS)'), JSON.stringify(['无', '暂无', '空', 'n/a', 'na', 'null', '--']),
     '哨兵词表与拍板清单一致（无/暂无/空/n/a/na/null/--）');
  eq(R('EMPTY_SENTINEL_SYMBOLS'), '-—/', '哨兵符号只收单字符 - — /');
  /* 正向：整格 trim 后完全等于清单项 → 当空 */
  [['-', 'null'], ['—', 'null'], ['/', 'null'], ['--', 'null'], ['无', 'null'], ['暂无', 'null'],
   ['空', 'null'], ['N/A', 'null'], ['n/a', 'null'], ['NA', 'null'], ['na', 'null'],
   ['null', 'null'], ['NULL', 'null'], ['  -  ', 'null'], [' n/a ', 'null'], [' NULL ', 'null'],
   ['', 'null'], ['   ', 'null']].forEach(([v, w]) =>
    eq(sent(v), w, '哨兵 ' + JSON.stringify(v) + ' → 空'));
  /* 反向保护：看着像空的真实内容 / 有效取值，绝不能清掉 */
  [['无违纪记录', '"无违纪记录"'], ['暂无既往病史', '"暂无既往病史"'],
   ['家庭无其他成员', '"家庭无其他成员"'], ['否', '"否"'], ['0', '"0"'],
   ['A-1', '"A-1"'], ['-3', '"-3"'], ['滨湖1栋634-03', '"滨湖1栋634-03"'],
   ['-/', '"-/"'], ['——', '"——"'], ['none', '"none"'], ['未定', '"未定"'], ['待定', '"待定"']]
    .forEach(([v, w]) => eq(sent(v), w, '★ 不被误清：' + JSON.stringify(v)));
  eq(sent(null), 'null', 'null 仍是 null');
  eq(R('sentinelToEmpty(0)'), 0, '数字 0 原样保留（非字符串不参与哨兵判定）');

  /* 走真实路径：占位符归一为空，真实内容原样保留 */
  parseSheet([
    ['学号', '姓名', '宿舍', '联系电话', '家庭地址', '违纪情况'],
    ['2026999', '占位生', '-', 'N/A', '无', '无违纪记录'],
    ['2026998', '半占位生', '  —  ', '暂无', '暂无既往病史', '暂无处分']
  ], '占位符表.xlsx');
  eq(R("importState.rows[0]['宿舍'] == null && importState.rows[0]['联系电话'] == null && importState.rows[0]['家庭地址'] == null"),
     true, '★ 归一后占位符列均为空（宿舍 / 联系电话 / 家庭地址）');
  eq(R("importState.rows[0]['违纪情况']"), '无违纪记录', '★「无违纪记录」是真实内容，不被当空清掉');
  eq(R("importState.rows[1]['家庭地址']"), '暂无既往病史', '★「暂无既往病史」不被包含式误伤');
  eq(R("importState.rows[1]['违纪情况']"), '暂无处分', '★「暂无处分」原样保留');
  eq(R("importState.rows[1]['联系电话']"), null, '「暂无」整格命中哨兵 → 空');
  R("S.batches = []; S.activeBatchId = null; S.students = [];" +
    "S.batches.push(makeBatch('哨兵测试','demo',[])); attachBatch(S.batches[0].id);");
  R("importState.mode='new'; doImport();");
  eq(R("(S.students.find(x=>String(x['学号'])==='2026999')||{})['宿舍'] == null"),
     true, '★ 落库后仍是空（不再是 "-"，否则宿舍看板会多出一个叫「-」的房间）');
  eq(R("(S.students.find(x=>String(x['学号'])==='2026999')||{})['违纪情况']"),
     '无违纪记录', '★ 落库后真实内容仍在');

  /* 铁律②：已有真值不被哨兵 / 空值覆盖 */
  R("setStudents([{'学号':'2026997','姓名':'已有学生','宿舍':'滨湖1栋-601','家庭地址':'湖北省武汉市'}]);");
  parseSheet([
    ['学号', '姓名', '宿舍', '家庭地址'],
    ['2026997', '已有学生', '-', '无']
  ], '占位符覆盖测试.xlsx');
  R("importState.mode='append'; doImport();");
  eq(R("(S.students.find(x=>String(x['学号'])==='2026997')||{})['宿舍']"), '滨湖1栋-601',
     '★ 已有真值（宿舍）不被哨兵清掉，原样保留');
  eq(R("(S.students.find(x=>String(x['学号'])==='2026997')||{})['家庭地址']"), '湖北省武汉市',
     '★ 已有真值（家庭地址）不被空值覆盖');

  ok(appSrc.indexOf('EMPTY_SENTINEL_WORDS') >= 0 && appSrc.indexOf('EMPTY_SENTINEL_SYMBOLS') >= 0,
     '哨兵词表/符号表是具名常量（scripts/test/read-xlsx.py 会读它们做一致性核对）');
}

console.log('\n[9] 多工作表：同类型表自动合并，不能合并的表显式列出（绝不静默丢表）');
/* 真实文件实证：同一份导出里常有多张表（主表 + 班委名册 / 成绩 / 评选）。
   现行口径：纯档案列最多的当档案表；同类型（同为普通学生名单 / 同为入党积极分子名册）的档案表
   自动合并（列名归一取并集，逐列合并，空值不覆盖、备注不覆盖）；评选表进评选区、含成绩列的表进成绩层；
   其余（空表 / 缺学号 / 异类型档案表）不导入，但在确认页与完成页逐张列出「表名 + 行数 + 原因」。 */
if(R('typeof processImportWorkbook') !== 'function'){
  fail('多表分派 processImportWorkbook 还没实现 —— 后续断言无法进行');
} else {
  /* 内置的 SheetJS 在**独立的 script 块**里（与应用块分开）——沙盒只加载了应用块，
     所以这里要单独加载一次，才能在测试里用 XLSX.utils 现造 workbook。 */
  if(R('typeof XLSX') === 'undefined'){
    const xlsxSrc = blocks.filter(x => x.includes('sheet_to_json') && !x.includes('function doImport'))
                          .sort((a, b) => b.length - a.length)[0];
    if(!xlsxSrc) fail('找不到内联的 SheetJS 块');
    else {
      vm.runInContext(xlsxSrc, sandbox, { filename:'xlsx.js' });
      pass('内联 SheetJS 块已载入沙盒（多表测试要用它现造 workbook）');
    }
  }
  if(R('typeof XLSX') !== 'undefined'){
    const mkBook = sheets => R("(function(){" +
      "const wb = XLSX.utils.book_new();" +
      sheets.map(function(pair){
        return "XLSX.utils.book_append_sheet(wb, XLSX.utils.aoa_to_sheet(" +
          JSON.stringify(pair[1]) + "), " + JSON.stringify(pair[0]) + ");";
      }).join("") +
      "window.__wb = wb; return true; })()");

    /* ── 场景 A：两张同类型档案表（列集合不同、含别名与哨兵）→ 自动合并 ── */
    mkBook([
      ['学生名单A', [
        ['学号', '姓名', '班级', '宿舍', '备注（保密）'],
        ['MULTI001', '甲', '英语2401', '滨湖1栋-601', 'A表备注1'],
        ['MULTI002', '乙', '英语2401', '-', 'A表备注2'],
        ['MULTI003', '丙', '英语2402', '滨湖1栋-602', '']
      ]],
      ['学生名单B', [
        ['学号', '姓名', '住宿地址', '联系电话', '备注（保密）'],
        ['MULTI002', '乙', '滨湖1栋-603', '13800000002', 'B表备注2'],
        ['MULTI004', '丁', '-', '13800000004', '']
      ]]
    ]);
    R("S.batches = []; S.activeBatchId = null; S.students = []; S.grades = []; S.awardRows = [];" +
      "S.batches.push(makeBatch('多表合并','demo',[])); attachBatch(S.batches[0].id);" +
      "processImportWorkbook(window.__wb, '同类型双表.xlsx'); true;");
    eq(R('importState.rows.length'), 5, '两张同类型表合并后共 5 行（3 + 2）');
    eq(R('JSON.stringify(importState.mergedSheets)'), JSON.stringify(['学生名单A', '学生名单B']),
       'mergedSheets 记录合并了哪两张表');
    eq(R('importState.sheets.length'), 2, '工作表清单 2 张');
    eq(R("importState.sheets.every(s=>s.imported && s.role==='profile')"), true,
       '两张表都标记为已导入的档案表');
    eq(R("importState.sheets.map(s=>s.name+':'+s.rows).join(',')"), '学生名单A:3,学生名单B:2',
       '每张表的行数分别记对');
    eq(R('importState.cols.join("/")'), '学号/姓名/班级/宿舍/备注（保密）/联系电话',
       '★ 列名归一后取并集（住宿地址→宿舍）');
    ok(R("importState.renamedPairs.indexOf('住宿地址 → 宿舍') >= 0"),
       '别名归一明细里保留「住宿地址 → 宿舍」');
    eq(R('importState.rowSheets.join(",")'), '学生名单A,学生名单A,学生名单A,学生名单B,学生名单B',
       '逐行记录来源表（报错行号能带上表名）');
    eq(R('excelRowNo(3)'), '学生名单B 第 2 行', '★ 多表导入的行号带表名（B 表第 1 条数据）');
    const confirmHtml = R("document.getElementById('modalRoot').innerHTML");
    ok(confirmHtml.indexOf('已合并 2 张同类型表（学生名单A、学生名单B）') >= 0,
       '★ 确认页提示：已合并 2 张同类型表（表名）');
    ok(confirmHtml.indexOf('学生名单A：3 行') >= 0 && confirmHtml.indexOf('学生名单B：2 行') >= 0,
       '★ 确认页逐表列出「表名：行数」');

    R("importState.mode='append'; doImport();");
    eq(R('S.students.length'), 4, '合并后 4 名学生（MULTI002 同号合并为一条）');
    eq(R("(S.students.find(x=>String(x['学号'])==='MULTI001')||{})['宿舍']"), '滨湖1栋-601',
       'A 表学生的宿舍导入成功');
    eq(R("(S.students.find(x=>String(x['学号'])==='MULTI002')||{})['宿舍']"), '滨湖1栋-603',
       'B 表非空值补进同一学号（A 表该格是哨兵「-」，归一为空 → 可补）');
    eq(R("(S.students.find(x=>String(x['学号'])==='MULTI002')||{})['联系电话']"), '13800000002',
       'B 表独有的「联系电话」列写进合并后的学生档案');
    eq(R("(S.students.find(x=>String(x['学号'])==='MULTI002')||{})['备注（保密）']"), 'A表备注2',
       '★ 合并两表备注不覆盖（保留先出现的 A 表备注）');
    eq(R("(S.students.find(x=>String(x['学号'])==='MULTI004')||{})['宿舍'] == null"), true,
       'B 表学生「-」哨兵归一为空（不是真值）');
    eq(R("(S.students.find(x=>String(x['学号'])==='MULTI004')||{})['联系电话']"), '13800000004',
       'B 表学生导入成功（没被静默丢掉）');
    const doneHtml = R("document.getElementById('modalRoot').innerHTML");
    ok(doneHtml.indexOf('已合并 2 张同类型表（学生名单A、学生名单B）') >= 0,
       '★ 完成页同样明确提示合并了哪两张表');
    ok(doneHtml.indexOf('学生名单A：3 行') >= 0 && doneHtml.indexOf('学生名单B：2 行') >= 0,
       '★ 完成页逐表列出「表名：行数」');
    eq(R("((importState.result && importState.result.mergedSheets) || []).length"), 2,
       '结果对象带上 mergedSheets（测试 / 导出可核）');

    /* ── 场景 B：有不能合并的表 → 必须显式列出表名、行数与原因 ── */
    mkBook([
      ['学生名单', [
        ['学号', '姓名', '班级', '专业'],
        ['MULTI101', '戊', '英语2401', '英语'],
        ['MULTI102', '己', '英语2402', '英语']
      ]],
      ['入党积极分子名册', [
        ['学号', '姓名', '所在党支部'],
        ['MULTI101', '戊', '本科生第一党支部']
      ]],
      ['无学号表', [
        ['姓名', '专业'],
        ['庚', '俄语']
      ]],
      ['空白名单', [
        ['学号', '姓名']
      ]]
    ]);
    R("S.batches = []; S.activeBatchId = null; S.students = []; S.grades = []; S.awardRows = [];" +
      "S.batches.push(makeBatch('多表未导入','demo',[])); attachBatch(S.batches[0].id);" +
      "processImportWorkbook(window.__wb, '多表含未导入.xlsx'); true;");
    eq(R('importState.sheets.length'), 4, '4 张工作表全部进入清单（一张都没遗漏）');
    eq(R("importState.sheets.map(s=>s.name+':'+s.imported).join(',')"),
       '学生名单:true,入党积极分子名册:false,无学号表:false,空白名单:false',
       '只有档案表被导入，其余 3 张标为未导入');
    const rosterMeta = JSON.parse(R("JSON.stringify(importState.sheets.find(s=>s.name==='入党积极分子名册'))"));
    ok(rosterMeta.reason.indexOf('工作表类型不同') >= 0, '异类型名册给出未导入原因：工作表类型不同');
    eq(rosterMeta.rows, 1, '异类型名册行数记录正确');
    const noIdMeta = JSON.parse(R("JSON.stringify(importState.sheets.find(s=>s.name==='无学号表'))"));
    ok(noIdMeta.reason.indexOf('缺少「学号」列') >= 0, '缺学号表给出原因：缺少「学号」列');
    eq(noIdMeta.rows, 1, '无学号表行数记录正确');
    const emptyMeta = JSON.parse(R("JSON.stringify(importState.sheets.find(s=>s.name==='空白名单'))"));
    ok(emptyMeta.reason.indexOf('没有可导入的数据行') >= 0, '只有表头的表给出原因：没有可导入的数据行');
    eq(emptyMeta.rows, 0, '空白名单行数 0');
    const unHtml = R("document.getElementById('modalRoot').innerHTML");
    ok(unHtml.indexOf('⚠ 有 3 张工作表未导入') >= 0, '★ 确认页明确提示有 3 张工作表未导入');
    ['入党积极分子名册', '无学号表', '空白名单'].forEach(n=>{
      ok(unHtml.indexOf(n) >= 0, '确认页列出未导入表名：' + n);
    });
    ok(unHtml.indexOf('工作表类型不同') >= 0 && unHtml.indexOf('缺少「学号」列') >= 0
       && unHtml.indexOf('没有可导入的数据行') >= 0, '确认页列出每张未导入表的原因');
    ok(unHtml.indexOf('入党积极分子名册：1 行') >= 0
       && unHtml.indexOf('无学号表：1 行') >= 0
       && unHtml.indexOf('空白名单：0 行') >= 0, '★ 确认页列出未导入表的行数');
    R("importState.mode='new'; doImport();");
    eq(R('S.students.length'), 2, '只导入了学生名单那 2 人');
    const unDoneHtml = R("document.getElementById('modalRoot').innerHTML");
    ok(unDoneHtml.indexOf('⚠ 有 3 张工作表未导入') >= 0,
       '★ 完成页仍然明确提示 3 张未导入表（不是导完就忘）');
    ok(unDoneHtml.indexOf('未导入的工作表') >= 0, '完成页说明未导入表没有写入任何数据');

    /* ── 场景 C：单表界面保持原样（不显示多表清单卡） ── */
    mkBook([['单表', [['学号', '姓名'], ['SOLO001', '单表生']]]]);
    R("processImportWorkbook(window.__wb, '单表.xlsx'); true;");
    eq(R('importState.sheets.length'), 1, '单表也记录 1 条清单');
    ok(R("document.getElementById('modalRoot').innerHTML").indexOf('本次读取到') < 0,
       '单表确认页不显示多表提示卡（老界面不变）');
  }
}

console.log('\n[10] 现行列名口径：家庭电话 / 家长电话各自独立；床位 → 床位号');
/* 依据（shared/workstation.html 的 FIELD_ALIASES 与 dormParts）：
     · 家庭电话、家长电话是两个独立字段：只有「母亲电话 / 母亲手机 / 监护人电话 / 家长联系方式 /
       第二联系人电话」归一为家庭电话；「父亲电话 / 父亲手机」归一为家长电话。
       上一版口径把家庭电话并进家长电话，现行字段表已经分开，本机原值与导入值都按字段各自落位。
     · 「床位」归一到「床位号」（新表叫床位号）；dormParts 优先读床位号，床位号缺失时回退读床位。
   旧断言（家庭电话→家长电话、床位号→床位）按现行口径改写。 */
eq(R("normalizeKey('家庭电话')"), '家庭电话', '家庭电话是独立字段（不再归到家长电话）');
eq(R("normalizeKey('家长电话')"), '家长电话', '现有叫法不受影响');
eq(R("normalizeKey('母亲电话')"), '家庭电话', '母亲电话 → 家庭电话（别名表）');
eq(R("normalizeKey('父亲电话')"), '家长电话', '父亲电话 → 家长电话（别名表）');
eq(R("normalizeKey('床位')"), '床位号', '床位 → 床位号（新表叫床位号）');
eq(R("normalizeKey('床位号')"), '床位号', '床位号原样保留');

R("S.batches = []; S.activeBatchId = null; S.students = []; S.grades = []; S.awardRows = [];" +
  "S.batches.push(makeBatch('现行列名口径','demo',[])); attachBatch(S.batches[0].id);" +
  "setStudents([{'学号':'2026801','姓名':'甲'},{'学号':'2026802','姓名':'乙'},{'学号':'2026803','姓名':'丙'}]);");
parseSheet([
  ['学号', '姓名', '家长电话', '家庭电话', '床位', '床位号'],
  ['2026801', '甲', null,       '0271-111', null,    '01'],
  ['2026802', '乙', '138-222',  null,       '02床',  null],
  ['2026803', '丙', '139-333',  '0273-333', '03床',  '04']
], '两列并存.xlsx');
eq(R('importState.cols.join("/")'), '学号/姓名/家长电话/家庭电话/床位号',
   '★ 家庭电话与家长电话各自独立；床位 / 床位号归一为床位号');
R("importState.mode='append'; doImport();");
const val = (id, k) => R("(function(){" +
  "const s = S.students.find(x => String(x['学号']) === " + JSON.stringify(id) + ");" +
  "return s ? String(s[" + JSON.stringify(k) + "] == null ? '' : s[" + JSON.stringify(k) + "]) : 'NO-STUDENT';" +
  "})()");
eq(val('2026801', '家庭电话'), '0271-111', '家庭电话列写入家庭电话');
eq(val('2026801', '家长电话'), '', '家长电话为空就是空（不再拿家庭电话顶替）');
eq(val('2026802', '家长电话'), '138-222', '家长电话列写入家长电话');
eq(val('2026802', '家庭电话'), '', '家庭电话为空就是空');
eq(val('2026803', '家长电话'), '139-333', '两列都有 → 各自保留（家长电话）');
eq(val('2026803', '家庭电话'), '0273-333', '两列都有 → 各自保留（家庭电话）');
eq(val('2026801', '床位号'), '01', '『床位』为空 → 用同行床位号');
eq(val('2026802', '床位号'), '02床', '『床位号』为空 → 用同行床位（都归到床位号）');
eq(val('2026803', '床位号'), '03床', '两列都有 → 取先出现的非空值（床位）');
eq(val('2026801', '床位'), '', '床位不再是独立字段');
/* 宿舍看板：dormParts 优先读床位号，床位号缺失时回退读床位 */
eq(R("dormParts({'宿舍楼':'滨湖1栋','房间号':'634','床位号':'03'}).key"), '滨湖1栋-634', '房间身份仍按 dormParts 归一');
eq(R("dormParts({'宿舍楼':'滨湖1栋','房间号':'634','床位号':'03'}).bed"), 3, '★ 位次从「床位号」读到');
eq(R("dormParts({'宿舍楼':'滨湖1栋','房间号':'634','床位':'03'}).bed"), 3, '旧键「床位」仍兼容（回退读取）');

console.log('\n[11] 困难认定表（困难生申请信息）：字段识别、按学号匹配、总览展示');
/* 2026-12-24：学校「困难生申请信息」模板结构（单表、第 1 行表头、无姓名列）：
     学号 / 评定困难等级 / 手机号 / 联系电话 / 微信号 / 家庭突发情况及造成的损失 / 其他情况
   要求：困难等级必须识别为内部字段「困难等级」，按学号匹配现有学生；
        一般困难 / 特别困难要在总览有展示；未匹配学号不新增为空白学生。 */
eq(R("normalizeKey('评定困难等级')"), '困难等级', '★「评定困难等级」归一为「困难等级」');
eq(R("normalizeKey('困难等级')"), '困难等级', '「困难等级」原样保留');
eq(R("normalizeKey('困难认定等级')"), '困难等级', '「困难认定等级」也归一');
eq(R("normalizeKey('家庭突发情况及造成的损失')"), '家庭突发情况', '长表头归一为「家庭突发情况」');
eq(R("normalizeHardshipLevel(' 特别困难 ')"), '特别困难', '等级取值去空白');
eq(R("hardshipOf({'困难等级':'一般困难'})"), '一般困难', 'hardshipOf 读取等级');
eq(R("JSON.stringify(SELECT_PRESETS['困难等级']||[]).indexOf('特别困难') >= 0"), true,
   '详情编辑「困难等级」走下拉（含特别困难 / 一般困难）');

const H_HEADER = ['学号','评定困难等级','手机号','联系电话','微信号','家庭突发情况及造成的损失','其他情况'];
const H_IDS = seeds.map(s=>s.id);
R("S.batches = []; S.activeBatchId = null; S.students = []; S.grades = []; S.awardRows = [];" +
  "S.batches.push(makeBatch('困难认定测试','demo',[])); attachBatch(S.batches[0].id);" +
  "setStudents(" + JSON.stringify(seeds.map((s,i)=>({'学号':s.id,'姓名':s.name,'班级':'英语240'+(i+1)}))) + ");");
const hardshipArr = [
  H_HEADER,
  [H_IDS[0], '特别困难', '13800000001', '13800000001', 'wx_a', '家中突发疾病', '无'],
  [H_IDS[1], '一般困难', '13800000002', '13800000002', '', '无', '家庭收入较低'],
  [H_IDS[2], '一般困难', '13800000003', '13800000003', 'wx_c', '暂无', '无。'],
  ['209900000001', '特别困难', '13800000099', '13800000099', '', '无', '不在当前批次']
];
parseSheet(hardshipArr, '困难生申请信息.xlsx');
eq(R('importState.kind'), 'hardship', '★ 识别为困难认定表（kind=hardship）');
eq(R('importState.mode'), 'append', '★ 困难认定表自动切为「新增 / 合并」');
eq(R("importState.cols.indexOf('困难等级') >= 0"), true, '困难等级列已识别');
eq(R("importState.cols.indexOf('家庭突发情况') >= 0"), true, '家庭突发情况列已识别');
eq(R("importState.cols.indexOf('其他情况') >= 0"), true, '其他情况列已识别');
eq(R("importState.header.some(h=>h.raw==='评定困难等级' && h.norm==='困难等级' && h.renamed)"), true,
   '确认页表头映射：评定困难等级 → 困难等级');
const hConfirm = R("document.getElementById('modalRoot').innerHTML");
ok(hConfirm.indexOf('已识别为「困难认定」数据') >= 0, '★ 确认页提示已识别为困难认定数据');
ok(hConfirm.indexOf('当前批次匹配到 <b>3</b> 人') >= 0, '★ 确认页显示按学号匹配 3 人');
ok(hConfirm.indexOf('特别困难 1 人') >= 0 && hConfirm.indexOf('一般困难 2 人') >= 0,
   '★ 确认页显示困难等级分布');

const beforeH = R('S.students.length');
R("doImport();");
eq(R('S.students.length'), beforeH, '★ 未匹配学号不新增空白学生（人数不变）');
eq(val(H_IDS[0], '困难等级'), '特别困难', '★ 学号匹配 → 写入特别困难');
eq(val(H_IDS[1], '困难等级'), '一般困难', '★ 学号匹配 → 写入一般困难');
eq(val(H_IDS[2], '困难等级'), '一般困难', '★ 学号匹配 → 写入一般困难');
eq(val(H_IDS[0], '家庭突发情况'), '家中突发疾病', '家庭突发情况写入档案');
eq(val(H_IDS[1], '其他情况'), '家庭收入较低', '其他情况写入档案');
eq(val(H_IDS[0], '微信号'), 'wx_a', '微信号写入档案');
eq(val(H_IDS[0], '联系电话'), '13800000001', '手机号 / 联系电话归一写入');
eq(val('209900000001', '姓名'), 'NO-STUDENT', '未匹配学号确实没有入库');
const hRes = R('importState.result');
eq(hRes.kind, 'hardship', '结果 kind=hardship');
eq(hRes.hardship.matched, 3, '结果：匹配 3 人');
eq(hRes.hardship.unmatched.length, 1, '结果：未匹配 1 人');
eq(hRes.hardship.levels['特别困难'], 1, '结果：特别困难 1 人');
eq(hRes.hardship.levels['一般困难'], 2, '结果：一般困难 2 人');
const hDone = R("document.getElementById('modalRoot').innerHTML");
ok(hDone.indexOf('困难认定数据已按学号匹配') >= 0, '★ 结果页显示困难认定匹配结果');
ok(hDone.indexOf('209900000001') >= 0, '★ 结果页点名未匹配学号');

/* 总览：有困难认定数据时展示「困难认定情况」与特别困难提醒 */
R("S.view='dashboard'; renderDashboard();");
const dashH = R("document.getElementById('dashBody').innerHTML");
ok(dashH.indexOf('困难认定情况') >= 0, '★ 数据总览出现「困难认定情况」卡片');
ok(dashH.indexOf('特别困难') >= 0 && dashH.indexOf('一般困难') >= 0, '总览图例含特别困难 / 一般困难');
ok(dashH.indexOf('已认定 3 /') >= 0, '总览显示已认定人数');
ok(dashH.indexOf('特别困难学生') >= 0, '关注提醒含「特别困难学生」');
ok(R("document.getElementById('mainArea').innerHTML").indexOf('困难认定') >= 0
   || dashH.indexOf('困难认定') >= 0, '总览区域包含困难认定信息');
eq(R("presetAvailable(presetById('hardship'))"), true, '预设视图「困难认定学生」可用');
eq(R("(function(){ S.quickView='hardship'; S.classFilter='all'; S.filters={}; S._search=''; return applyAll().length; })()"),
   3, '预设视图「困难认定学生」筛出 3 人');
eq(R("(function(){ S.quickView='all'; S.filters={'困难等级':['特别困难']}; return applyAll().length; })()"),
   1, '按「困难等级 = 特别困难」筛选筛出 1 人');

/* 拖拽导入入口必须存在（此前 ondrop 指向未定义函数，拖文件毫无反应） */
eq(R("typeof dropFileTo"), 'function', '★ dropFileTo 已定义（拖拽导入可用）');
eq(R("typeof importStudentFile"), 'function', 'importStudentFile 已定义（点选 / 拖入共用）');
eq(R("typeof importGradeFile"), 'function', 'importGradeFile 已定义（成绩表拖入可用）');
let dropErr = '';
try{
  R("dropFileTo('student', {preventDefault(){},stopPropagation(){},target:null,dataTransfer:{files:[{name:'不是表格.txt'}]}}); true;");
}catch(e){ dropErr = e.message; }
eq(dropErr, '', '拖入非表格文件不抛错（给出提示而不是静默失败）');

console.log('\n[12] 学号清洗：首尾空格 / 全角 / 文本公式 / 历史数据迁移（2026-12-24）');
/* 真实数据 187 人里 84 人的学号尾部带空格；按学号匹配时干净学号 vs 带空格学号对不上，
   导致成绩 / 评选 / 困难认定反复出现「部分学生匹配失败」。 */
eq(R("normalizeRow({'学号':'202425400001 '})['学号']"), '202425400001', '★ 学号尾部空格在归一化时被清掉');
eq(R("normalizeRow({'学号':' 202425400001'})['学号']"), '202425400001', '学号前导空格被清掉');
eq(R("normalizeRow({'学号':'２０２４２５４００００１'})['学号']"), '202425400001', '全角数字学号转半角');
eq(R("normalizeRow({'学号':'2024\\u200B25400001'})['学号']"), '202425400001', '零宽空格被清掉');
eq(R("cleanIdText('=\\\"202425400001\\\"')"), '202425400001', 'Excel 文本公式 ="..." 被拆掉');
eq(R("cleanIdText(\"'202425400001\")"), '202425400001', '前导撇号被清掉');
eq(R("cleanIdText('202425400001.0')"), '202425400001', '数字单元格 .0 尾巴被清掉');
eq(R("studentIdOf({'学号':'202425400001 '})"), '202425400001', 'studentIdOf 取干净学号');

/* 模拟老数据：学生档案里学号带尾部空格；新表学号干净 → 必须匹配上（不再新增重复学生） */
R("S.batches = []; S.activeBatchId = null; S.students = []; S.grades = []; S.awardRows = [];" +
  "S.batches.push(makeBatch('空格学号','demo',[])); attachBatch(S.batches[0].id);" +
  "setStudents([{'学号':'202425400001 ','姓名':'甲'},{'学号':'202425400002 ','姓名':'乙'}]);");
eq(R("countSame([{'学号':'202425400001'},{'学号':'202425400002'}])"), 2,
   '★ 匹配预览：老数据学号带空格也能与干净学号算作同一人');
parseSheet([['学号','姓名','班级'], ['202425400001','甲','英语2401'], ['202425400002','乙','英语2402']], '干净学号.xlsx');
R("importState.mode='append'; doImport();");
eq(R('S.students.length'), 2, '★ 带空格老数据 + 干净学号新表 → 匹配更新，不新增重复学生');
eq(R("importState.result.added"), 0, '结果 added=0');
eq(R("importState.result.updated"), 2, '结果 updated=2');
eq(R("studentIdOf(S.students[0])"), '202425400001', '更新后学号已清洗为干净值');
eq(R("S.students.every(s=>s['学号']===s['学号'].trim())"), true, '★ 档案里的学号不再带首尾空格');

/* 困难认定预览同样按干净学号匹配 */
R("setStudents([{'学号':'202425400001 ','姓名':'甲'}]);");
eq(R("hardshipImportPreview([{'学号':'202425400001','困难等级':'特别困难'}]).matched"), 1,
   '★ 困难认定预览：老数据学号带空格也能匹配');

/* 历史数据迁移：repairStudentIds 把已存批次 / 成绩层 / 评选区里的学号都洗干净 */
R("S.batches = []; S.activeBatchId = null; S.awardRows = [];" +
  "const _b = makeBatch('迁移','demo',[{'学号':'202425400001 ','姓名':'甲'},{'学号':'202425400002','姓名':'乙'}],'',[{'学号':'202425400001 ','加权平均成绩':88}]);" +
  "_b.grades = [{'学号':'202425400001 ','加权平均成绩':88}];" +
  "S.batches.push(_b); S.awardRows = [{'学号':'202425400002 ','总成绩':90}];" +
  "window.__fixed = repairStudentIds();");
eq(R("window.__fixed"), 3, 'repairStudentIds 清洗 3 条（1 学生 + 1 成绩 + 1 评选）');
eq(R("S.batches[0].students[0]['学号']"), '202425400001', '迁移后学生学号已干净');
eq(R("S.batches[0].grades[0]['学号']"), '202425400001', '迁移后成绩学号已干净');
eq(R("S.awardRows[0]['学号']"), '202425400002', '迁移后评选学号已干净');
eq(R("repairStudentIds()"), 0, '再次迁移幂等（已干净则不再改动）');

console.log(failN ? `\n共 ${failN} 项失败` : '\n全部通过 ✅');
process.exit(failN ? 1 : 0);
