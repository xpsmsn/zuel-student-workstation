/* v1.9.6 起的回归测试（v2.8.4 已按现行实现重写并清理过时区块）（对应辅导员 2026-09-23 提的 1 / 2 / 5）
   用法: node scripts/test-v196.js workstation.html

   [1] 备份提醒降频：总开关 / 7 天频率闸 / 30 天必要性闸，三层都要各自生效
       （旧版只要导入过且没备份就每次导入都弹，点"稍后再说"也没用 —— 用户反馈"太频繁"）
   [2] 无批次导入不再丢数据：批次被删光后选「新增/合并」，
       旧版把名单只写进内存（save 存的是批次）→ 重开「全部学生」为空。
       新版自动建批次并挂上去，结果页明说。
   [3] 导入时勾选排除字段：取消勾选的列不参与合并，学号永远保留；
       名册排除「政治面貌」时小结里要有醒目提醒。
   [4] 导入方式三卡紧凑化（静态断言）：一行三卡 + 窄屏落一列，防止"新建批次"被挤出可视区。

   沙盒沿用 test-import.js 的骨架。 */
const fs = require('fs'), vm = require('vm');
const html = fs.readFileSync(process.argv[2] || 'shared/workstation.html', 'utf8');

let failN = 0;
const fail = m => { console.error('  ✗ ' + m); failN++; };
const pass = m => console.log('  ✓ ' + m);
const eq = (got, want, label) =>
  got === want ? pass(`${label} = ${JSON.stringify(got)}`) : fail(`${label} = ${JSON.stringify(got)}，应为 ${JSON.stringify(want)}`);
const ok = (cond, label) => cond ? pass(label) : fail(label);

/* ── 沙盒骨架（同 test-import.js） ── */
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
  const sandbox = {
    console, setTimeout, clearTimeout,
    addEventListener(){}, removeEventListener(){},
    setInterval:(fn, ms)=>1, clearInterval(){},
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
    /* ⚠️ 浏览器天然有、vm 沙盒没有的全局对象要按需补齐（TextEncoder / atob / btoa …）。
       缺了不会"报错给测试看"：函数内部若包了 try/catch，报错会被吞掉，
       测试只看到"文件头不对 / 字节为 0"这类与真因无关的现象。 */
    atob: s => Buffer.from(String(s), 'base64').toString('binary'),
    btoa: s => Buffer.from(String(s), 'binary').toString('base64'),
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
    __store: store
  };
  sandbox.window = sandbox;
  return { sandbox, store, opened };
}

const blocks = [...html.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script>/gi)].map(m => m[1]);
const appSrc = blocks.filter(s => s.includes('function doImport')).sort((a,b)=>b.length-a.length)[0];
if(!appSrc){ console.error('找不到应用脚本块'); process.exit(1); }

const storageSrc = blocks.find(s => s.includes('window.lsGet'));

const { sandbox } = fresh();
vm.createContext(sandbox);
try{
  if(storageSrc) vm.runInContext(storageSrc, sandbox, { filename:'storage.js' });
  vm.runInContext(appSrc, sandbox, { filename:'app.js' });
  pass('应用脚本编译通过');
}catch(e){ fail('应用脚本编译失败：' + e.message); process.exit(1); }

const R = k => vm.runInContext(k, sandbox);
const DAY = 86400000;

/* ════════ [1] 备份提醒降频 ════════ */
console.log('\n[1] 备份提醒：三层闸门');
R(`
  S.backupRemindEnabled = true;
  S.backupRemindSnoozeUntil = 0;
  S.lastBackupAt = '';
`);
eq(R('backupRemindDue()'), true, '从没备份过 → 该提醒');

R('showBackupRemind();');
ok(R('S.backupRemindSnoozeUntil') > Date.now(), '弹出后进入 7 天静默期');
eq(R('backupRemindDue()'), false, '静默期内不再提醒');

R(`S.backupRemindSnoozeUntil = Date.now() - 8 * ${DAY};`);   // 8 天前弹过
eq(R('backupRemindDue()'), true, '静默期过了 8 天 → 又该提醒（但最多每 7 天一次）');

R(`S.lastBackupAt = new Date(Date.now() - 10 * ${DAY}).toLocaleString('zh-CN', {hour12:false});
   S.backupRemindSnoozeUntil = 0;`);
eq(R('backupRemindDue()'), false, '10 天前备份过 → 不提醒（30 天内都算新鲜）');

R(`S.lastBackupAt = new Date(Date.now() - 40 * ${DAY}).toLocaleString('zh-CN', {hour12:false});`);
eq(R('backupRemindDue()'), true, '40 天没备份 → 该提醒了');

R('S.backupRemindEnabled = false;');
eq(R('backupRemindDue()'), false, '总开关关掉 → 永不提醒');
R('S.backupRemindEnabled = true;');
eq(R('backupRemindDue()'), true, '总开关再打开 → 恢复判断');

R(`S.lastBackupAt=''; S.backupRemindSnoozeUntil=0;`);
R('toggleBackupRemind();');      // 开 → 关
eq(R('S.backupRemindEnabled'), false, '设置页开关：第一次点 = 关');
eq(R('backupRemindDue()'), false, '关掉后 due() 恒为 false');
R('toggleBackupRemind();');      // 关 → 开
eq(R('S.backupRemindEnabled'), true, '再点一次 = 开');

/* ════════ [2] 无批次导入自动建批次（丢数据 bug） ════════ */
console.log('\n[2] 无批次导入：自动建批次，数据必须落进批次');
R(`
  S.batches = []; S.activeBatchId = null; S.students = []; S.grades = [];
  importState = { step:2, fileName:'2026级新生名册.xlsx', header:[], cols:[], emptyCols:[],
    rows:[], mode:'append', headerIdx:0, rowNos:null, kind:'student', skipCols:new Set() };
`);
const rows2 = [
  { '学号':'2026001', '姓名':'张三', '民族':'汉族', '政治面貌':'共青团员' },
  { '学号':'2026002', '姓名':'李四', '民族':'回族', '政治面貌':'群众' }
];
sandbox.__rows2 = rows2;
R(`doImportMerge(window.__rows2, ['学号','姓名','民族','政治面貌'], 'append', null, '', 0, null);`);

eq(R('S.batches.length'), 1, '导入后自动建了 1 个批次');
eq(R('activeBatch().students.length'), 2, '2 人都写进了批次');
eq(R('S.students.length'), 2, '内存镜像同步');
eq(R('importState.result.autoBatchName'), '2026级新生名册', '结果页标明自动新建的批次名（用文件名）');
ok(R('buildSavePayload().batches[0].students.length') === 2,
   '★ 关键回归：save 载荷里批次真的带着这 2 人（旧版这里是 0，重开即丢）');
eq(R('buildSavePayload().activeBatchId'), R('S.activeBatchId'), '当前批次也一并持久化');

/* ════════ [3] 勾选排除字段 ════════ */
console.log('\n[3] 导入时勾选排除字段');
R(`
  S.batches = []; S.activeBatchId = null; S.students = [];
  S.batches.push(makeBatch('已有批次','demo',[
    { '学号':'2026001', '姓名':'张三', '民族':'汉族', '政治面貌':'共青团员' }
  ]));
  attachBatch(S.batches[0].id);
  importState = { step:2, fileName:'补充表.xlsx', header:[], cols:[], emptyCols:[],
    rows:[], mode:'append', headerIdx:0, rowNos:null, kind:'student', skipCols:new Set(['民族']) };
`);
sandbox.__rows3 = [
  { '学号':'2026001', '姓名':'张三改', '民族':'回族', '政治面貌':'中共预备党员' },
  { '学号':'2026003', '姓名':'王五', '民族':'壮族', '政治面貌':'群众' }
];
R(`doImportMerge(window.__rows3, ['学号','姓名','民族','政治面貌'], 'append', null, '', 0, null);`);
eq(R(`S.students.find(s=>String(s['学号'])==='2026001')['民族']`), '汉族',
   '被排除的「民族」列没有进来：张三原有民族原样保留');
eq(R(`S.students.find(s=>String(s['学号'])==='2026001')['政治面貌']`), '中共预备党员',
   '未排除的「政治面貌」正常更新');
const w5 = R(`S.students.find(s=>String(s['学号'])==='2026003')`);
ok(w5 && (w5['民族'] == null || w5['民族'] === ''), '新进的王五也没有民族（该列被排除）');
ok(w5 && w5['姓名'] === '王五', '新进的王五其他字段正常');

R(`S.batches=[]; S.activeBatchId=null; S.students=[];
   importState.skipCols = new Set(['学号']);`);      // 直接把学号塞进排除集（模拟乱来）
sandbox.__rows4 = [{ '学号':'2026009', '姓名':'赵六' }];
R(`doImportMerge(window.__rows4, ['学号','姓名'], 'append', null, '', 0, null);`);
eq(R('S.students.length'), 1, '即使有人把「学号」塞进排除集，导入仍按学号正常落库（代码里强制保留）');

/* ⚠️ v2.1.x 修：勾选排除原先只在 doImportMerge 里生效，而「新建批次」走的是 doImport 的
   独立分支、在过滤之前就 return 了 —— 同一个勾选框在「新建批次」下完全无效。
   这里刻意走 doImport() 的真实路径（不是直调 doImportMerge），否则挡不住这条 bug。 */
sandbox.__rowsNew = [ { '学号':'2026011', '姓名':'钱七', '民族':'回族' } ];
R(`
  S.batches = []; S.activeBatchId = null; S.students = [];
  importState = { step:2, fileName:'新建批次.xlsx', header:[], cols:['学号','姓名','民族'],
    emptyCols:[], rows: window.__rowsNew, mode:'new', headerIdx:0, rowNos:null,
    kind:'student', skipCols:new Set(['民族']) };
  doImport();
`);
eq(R('S.students.length'), 1, '「新建批次」正常落库 1 人');
ok(R(`(S.students[0]||{})['民族'] == null`), '★ 「新建批次」也遵守取消勾选：被排除的民族没进来');
eq(R(`(S.students[0]||{})['姓名']`), '钱七', '未排除的列照常导入');
/* 静态断言：勾选排除必须两个入口都调用 —— 少一处就是这次这个 bug（定义 1 + 调用 2 = 3） */
eq((appSrc.match(/filterSkippedCols\s*\(/g) || []).length, 3, '★ filterSkippedCols：1 个定义 + 2 处入口调用');
ok(appSrc.indexOf('({ rows, cols } = filterSkippedCols(rows, cols))') >= 0, 'doImportMerge 走 filterSkippedCols');

R(`
  S.batches = []; S.activeBatchId = null; S.students = [];
  importState = { step:2, fileName:'名册.xlsx', header:[], cols:['学号','姓名','政治面貌','民族'],
    emptyCols:[], rows:[], mode:'append', headerIdx:0, rowNos:null, kind:'roster',
    skipCols:new Set(['政治面貌']) };
`);
const sum = R('importFieldSummary()');
ok(sum.includes('3 / 4 个字段'), '小结正确显示"将导入 3 / 4 个字段"');
ok(sum.indexOf('政治面貌') >= 0, '小结列出被排除的字段');
ok(sum.indexOf('不会把任何人同步为') >= 0, '★ 名册排除「政治面貌」时给出醒目警告');

R(`importState.skipCols = new Set();`);
const sum2 = R('importFieldSummary()');
ok(sum2.indexOf('默认全部导入') >= 0, '全部勾选时显示"默认全部导入"');

/* ════════ [4] 导入方式三卡紧凑化（静态断言） ════════ */
console.log('\n[4] 导入方式三卡紧凑化');
ok(html.includes('.modes{display:grid;grid-template-columns:repeat(3,1fr)'), '三卡一行排布（grid 三列）');
ok(html.includes('@media (max-width:560px)'), '窄屏媒体查询存在');
ok(/@media \(max-width:560px\)\{[^}]*\.modes\{grid-template-columns:1fr\}/.test(html.replace(/\n/g,'')),
   '窄屏时落成单列（不再挤出可视区）');
ok(html.includes('<div class="mode-tag">${tag}</div>'), '卡片改为"标题+短标签"结构');
ok(!/modeCard\('append'[\s\S]{0,80}<b>/.test(html), '卡片里不再塞长说明（长说明由 modeHint 承担）');
const mHint = R(`modeHint('append')`);
ok(mHint.indexOf('备注') >= 0 && mHint.indexOf('不会被删除') >= 0, '旧卡片里的关键规则在 modeHint 里都还在');

/* ════════ [5][6] 需要内联 SheetJS 与 tauriInvoke 桩，放异步段 ════════ */
(async () => {
  /* ── [5] 导出 Excel（维护用）：真解析回读，验证两张表与"学号是文本" ── */
  console.log('\n[5] 导出 Excel（维护用）');
  const libSrc = blocks.filter(s => s.length > 100000 && !s.includes('function doImport'))
                       .sort((a,b)=>b.length-a.length)[0];
  if(!libSrc){ fail('找不到内联 SheetJS 块'); finish(); return; }
  try{ vm.runInContext(libSrc, sandbox, { filename:'xlsx.js' }); pass('内联 SheetJS 在沙盒里加载成功'); }
  catch(e){ fail('SheetJS 加载失败：' + e.message); finish(); return; }

  R(`
    window.__saved = null;
    saveExportFile = (file, bytes) => { window.__saved = { file, bytes }; };
    S.batches = []; S.activeBatchId = null; S.students = [];
    S.batches.push(makeBatch('维护测试批次', 'demo', [
      { '学号':'2026001', '姓名':'张三', '性别':'男', '班级':'法语2401', '宿舍':'滨湖1栋101-01', '民族':'汉族' },
      { '学号':'2026002', '姓名':'李四', '性别':'女', '班级':'法语2401', '宿舍':'滨湖1栋101-02', '民族':'回族' }
    ], 'test.xlsx', [
      { '学号':'2026001', '姓名':'张三', '加权平均成绩':'88.5', '不及格门数':'0' }
    ]));
    attachBatch(S.batches[0].id);
  `);
  R(`exportBatchXlsx(activeBatch());`);
  const saved = R('window.__saved');
  ok(saved && /\.xlsx$/.test(saved.file), '导出文件名以 .xlsx 结尾：' + (saved && saved.file));
  const blen = saved && saved.bytes ? (saved.bytes.length ?? saved.bytes.byteLength) : 0;
  ok(blen > 1000, `字节非空（${blen} B，类型 ${saved && saved.bytes && saved.bytes.constructor.name}）`);
  ok(R(`new Uint8Array(window.__saved.bytes).length`) > 1000,
     '★ 落盘字节非空（ArrayBuffer 会被包成 Uint8Array，不会写出 0 字节文件）');
  R(`window.__wb = XLSX.read(window.__saved.bytes, { type:'array' });`);
  eq(R('window.__wb.SheetNames.join(",")'), '学生信息,成绩', '两个工作表：学生信息 / 成绩');
  const first = R(`XLSX.utils.sheet_to_json(window.__wb.Sheets['学生信息'])[0]`);
  ok(first && first['学号'] === '2026001', '回读第一行学号正确');
  eq(R(`typeof XLSX.utils.sheet_to_json(window.__wb.Sheets['学生信息'])[0]['学号']`), 'string',
     '★ 学号导出为文本（不会变 2.02E+11）');
  ok(first && first['宿舍'] === '滨湖1栋101-01', '宿舍列完整');
  ok(R(`Object.keys(window.__wb.Sheets['成绩']).length`) > 5, '成绩表有内容');
  ok(R(`XLSX.utils.sheet_to_json(window.__wb.Sheets['成绩'])[0]['加权平均成绩']`) === '88.5',
     '成绩表数值正确');

  /* ── [6] 常用模板 · 我的模板文件 ── */
  console.log('\n[6] 常用模板 · 我的模板文件');
  sandbox.__stubFiles = [
    { name:'a.pdf', rel:'a.pdf', path:'C:\\tpl\\a.pdf' },
    { name:'证明.docx', rel:'子\\证明.docx', path:'C:\\tpl\\子\\证明.docx' },
  ];
  R(`window.__invoked = [];
     window.__TAURI__ = { core: { invoke: (cmd, args) => {
        window.__invoked.push({ cmd, args });
        if(cmd === 'list_doc_files') return Promise.resolve(window.__stubFiles);
        return Promise.resolve('/fake/path');
     } } };`);
  eq(R('isDesktopApp()'), true, '打桩后按桌面版工作');

  R(`S.view='tpl'; renderLibPage('templates');`);
  ok(R(`document.getElementById('mainArea').innerHTML`).indexOf('我的模板文件') >= 0,
     '常用模板页出现「我的模板文件」区块');

  R(`openTplFolderModal();`);
  ok(R(`document.getElementById('modalRoot').innerHTML`).indexOf('tplDir') >= 0, '登记弹窗已打开');

  R(`document.getElementById('tplDir').value = 'C:\\tpl';`);   // 沙盒不解析 HTML，输入框得手动赋值
  R(`listTplDir();`);
  await new Promise(r => setImmediate(r));    // 冲掉微任务，让桩的 Promise 落地
  ok(R(`document.getElementById('tplDirList').innerHTML`).indexOf('证明') >= 0,
     '列出文件夹里的文档文件（含子文件夹）');

  sandbox.document.querySelectorAll = sel => sel === '.tpl-cand'
    ? [ { checked:true, dataset:{ i:'0' } }, { checked:true, dataset:{ i:'1' } } ]
    : [];
  R(`registerTplFiles();`);
  eq(R('tplFiles().length'), 2, '勾选后登记 2 个文件');
  ok(R(`tplFiles()[1].relText`) === '子\\证明.docx', '登记了相对路径（用于展示）');

  R(`openTplFile(tplFiles()[0].id);`);
  await new Promise(r => setImmediate(r));
  const inv = R('window.__invoked').filter(x => x.cmd === 'open_local_file');
  ok(inv.length >= 1 && inv[inv.length-1].args.path === 'C:\\tpl\\a.pdf', '打开时传的是登记的路径');
  ok(inv.length >= 1 && Array.isArray(inv[inv.length-1].args.extraAllowed)
     && inv[inv.length-1].args.extraAllowed.length === 2,
     '同时把整份登记清单传给白名单（extraAllowed）');

  R(`removeTplFile(tplFiles()[0].id);`);
  eq(R('tplFiles().length'), 1, '移除登记后剩 1 个');
  ok(R('buildSavePayload().templateFiles.length') === 1, '登记清单进了存档载荷');

  /* ── [7] 数据管理收敛 + 快照自动清理（v1.9.7.1） ── */
  console.log('\n[7] 数据管理收敛 & 快照自动清理');
  ok(html.includes('把数据取进来') && html.includes('备份与搬运') && html.includes('出问题回退'),
     '数据管理分三组（取数 / 备份搬运 / 出问题回退）');
  ok(html.includes('dm-auto-t') && html.includes('自动保护'), '「数据固化」降级为一行「自动保护」状态');
  ok(!html.includes('🔒 数据固化（防清缓存丢失）'), '不再有并列的「数据固化」卡片（消除重复观感）');
  ok(!/class="op"[^>]*gotoBackupHistory\(\)/.test(html), '「备份历史」不再作为平铺入口（已并入备份弹窗）');
  ok(!/class="op"[^>]*exportBackupFile\(\)/.test(html), '「完整备份」不再平铺（并入备份与恢复弹窗）');
  ok(html.includes('我导出的备份文件') && html.includes('打开备份文件夹'), '备份弹窗里补了「打开备份文件夹」与备份清单');

  // 快照清理：造 25 条历史，prune 后应只剩 20，且超出的 5 份被要求从磁盘删除
  R("window.__deleted = []; window.__TAURI__ = { core: { invoke: (cmd, args) => { window.__invoked.push({ cmd, args }); if(cmd === 'delete_data_file'){ window.__deleted.push(args.name); } return Promise.resolve(null); } } }; S.importHistory = []; for(let i = 0; i < 25; i++){ importState.kind = 'student'; S.importHistory.push({ id:'h'+i, ts:'2026-09-01 10:0'+i, type:'学生数据·合并', file:'f'+i+'.xlsx', batch:'', batchId:'', added:1, updated:0, skipped:0, snap:'disk:snap-h'+i+'.json' }); } pruneOldSnapshots();");
  eq(R('S.importHistory.length'), 20, '超过上限的快照记录被裁到 20 条');
  const deleted = R('window.__deleted');
  eq(deleted.length, 5, '★ 超出的 5 份快照文件被要求从磁盘删除（旧版永不清理，会无限堆积）');
  ok(deleted.every(n => /^snap-h\d+\.json$/.test(n)), '删的是快照文件名（不是别的数据文件）');
  ok(!deleted.includes('workstation-data.json'), '★ 绝不会误删磁盘镜像本身');
  ok(R('S.importHistory.every(r=>r.snap)') === true, '保留下来的记录快照引用完好（仍可回退）');

  // 宿舍卡片：静态断言（走 6 列响应式网格 + 窄屏两列 + 图标）
  ok(html.includes('class="stats stats-6 stats-dorm"'), '宿舍指标卡套了 6 列响应式网格（不再是单列满宽）');
  ok(html.includes('.stats-dorm .stat-lab'), '宿舍卡片标签在上、数字在下');
  ok(/@media \(max-width:640px\)\{ ?\.stats\.stats-dorm\{grid-template-columns:repeat\(2/.test(html),
     '★ 窄屏两列用的是 .stats.stats-dorm（更高优先级，压得住后段给总览页写死的列数）');
  ok(html.includes('stat-unit') && html.includes('stat-ico'), '数字带单位、标签带图标');

  /* ── [8] AI 辅导员页：去掉「在浏览器打开」 ── */
  console.log('\n[8] AI 辅导员页（企微专用链接）');
  R(`S.view='pol'; renderMain();`);
  const polHtml = R(`$('mainArea').innerHTML`);
  ok(polHtml.indexOf('在浏览器打开') < 0, '★ 不再出现「在浏览器打开」（这些链接只能在企微里打开）');
  ok(polHtml.indexOf('复制链接') >= 0, '保留「复制链接」（粘进班级群这条路径仍然在）');
  ok(polHtml.indexOf('qr-box') >= 0 && polHtml.indexOf('二维码') >= 0, '两张二维码仍在');
  ok(!/openLinkExternal\(\s*(LU_URL|BOT_URL)/.test(html.replace(/\s+/g, ' ')),
     '源码里不再用 openLinkExternal 打开这两个企微链接');

  /* ── [9] 导入指引页：改名 + 去冗余 + 修「第 ④ 步」── */
  console.log('\n[9] 导入指引页');
  /* ⚠️ 断言"某段文案不存在"只能看渲染结果：整份 HTML 里连注释都算，
     而注释里恰好会写"原先把「取数 · 导入指引」…"（自我指涉）。 */
  R(`S.sideCollapsed=false; renderSidebar(); S.batches=[]; S.activeBatchId=null; gotoGuide();`);
  const rendered9 = R(`$('sidebar').innerHTML + $('mainArea').innerHTML`);
  ok(rendered9.indexOf('取数') < 0, '渲染出来的界面上不再有"取数"字样（侧栏 + 指引页）');
  ok(rendered9.indexOf('导入指引') >= 0, '界面上叫「导入指引」');
  ok(html.indexOf('<span class="s-txt">导入指引</span>') >= 0, '侧栏条目叫「导入指引」');
  R(`S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; gotoGuide();`);
  const gEmpty = R(`$('mainArea').innerHTML`);
  ok(gEmpty.indexOf('导入指引') >= 0, '页面标题是「导入指引」');
  ok(gEmpty.indexOf('class="flow"') < 0, '去掉了与编号卡片重复的流程条');
  ok(gEmpty.indexOf('about-box') < 0, '去掉了与系统设置重复的「关于」块');
  ok(gEmpty.indexOf('继续：导入成绩单') < 0, '没数据时不显示续看按钮');
  ok(gEmpty.indexOf('新手引导') >= 0 && gEmpty.indexOf('startTour()') >= 0, '保留「新手引导」「页面导览」两个短按钮');

  /* ── [10] 关注标签（可自定义） ── */
  console.log('\n[10] 关注标签');
  R("S.focusTags = null;");
  eq(R('focusTags().length'), 15, '预置 15 个标签');
  eq(R("focusTags().map(t=>t.emoji).join('')"), '🎭😰😶👩‍👦💰🏚⛄🏠💤📚⏰👟💊🎖🌏',
     '★ 预置标签齐全且顺序稳定（心理 / 家庭经济 / 人际适应 / 学业纪律 / 特殊关怀）');
  ok(R("focusTags().every(t=>t.label)") === true, '每个标签都带名称（悬停时显示）');
  eq(R("focusTags().map(t=>t.label).join(',')"), '心理关注,焦虑倾向,沉默寡言,单亲家庭,经济困难,建档立卡,人际困难,适应不良,沉迷网络,学业预警,经常迟到,夜不归宿,身体疾病,退役大学生,少数民族',
     '标签名称与当前文案一致');
  // ZWJ 组合字符不能逐字符拆 —— 用单亲（👩‍👦 由 👩+ZWJ+👦 组成）验证
  ok(R("tagsOf({'关注标签':'👩‍👦'}).length") === 1, '★ 👩‍👦 被当成一个标签（ZWJ 组合字符没被拆开）');
  eq(R("tagsOf({'关注标签':'👩‍👦🎭'}).slice().sort().join('')"), R("['👩‍👦','🎭'].sort().join('')"),
     '多个标签都能还原（顺序固定按标签表排，不随标记先后变）');
  ok(R("tagsOf({'关注标签':''}).length") === 0 && R("tagsOf({}).length") === 0, '没标签时返回空');
  eq(R("tagTitleOf({'关注标签':'🎭⛄'})"), '🎭心理关注 ⛄人际困难', '悬停提示把 emoji 翻成名称');

  // 关注逻辑：现行口径 = 成绩不及格 / 挂科情况 / 军训备注 / 辅导员标注的标签
  ok(R("hasFocus({'关注标签':'🎭'})") === true, '★ 打了标签的学生进「需重点关注」');
  ok(R("hasFocus({})") === false, '没有任何信号的学生不算重点关注');
  ok(R("hasFocus({'军训备注':'需留意'})") === true, '★ 军训备注仍算关注信号（v2.x 现行实现）');
  ok(R("hasFocus({'挂科情况':'2'})") === true, '挂科情况算关注信号');

  R("S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; S.batches.push(makeBatch('标签测试','demo',[])); attachBatch(S.batches[0].id); setStudents([{'学号':'2026001','姓名':'张三'},{'学号':'2026002','姓名':'李四'}]);");
  R("toggleStudentTag('2026001','🎭');");
  eq(R("S.students[0]['关注标签']"), '🎭', '点一下给学生打上标签');
  R("toggleStudentTag('2026001','⛄');");
  eq(R("S.students[0]['关注标签']"), '🎭⛄', '再点一个 → 两个标签');
  R("toggleStudentTag('2026001','🎭');");
  eq(R("S.students[0]['关注标签']"), '⛄', '★ 再点同一个 → 取消该标签（不会把另一个也清掉）');
  R("toggleStudentTag('2026001','⛄');");
  ok(R("S.students[0]['关注标签'] == null") === true, '全部取消后存 null（不留空字符串）');
  // 列表显示 + 筛选
  R("S.students[0]['关注标签']='🎭'; S.students[1]['关注标签']='👩‍👦⛄';");
  ok(R('tagBadge(S.students[0])').indexOf('🎭') >= 0, '列表姓名后带标签图标');
  ok(R('tagBadge(S.students[1])').indexOf('title=') >= 0, '图标带悬停提示（名称）');
  R("S.quickView='all'; S.filters={'关注标签':['🎭']};");
  eq(R('viewList().length'), 1, '★ 按 🎭 筛选只出 1 人（一串 emoji 也能"包含"匹配）');
  R("S.filters={'关注标签':['⛄']};");
  eq(R('viewList().length'), 1, '按 ⛄ 筛选出的还是 1 人（含在 👩‍👦⛄ 里）');
  R("S.filters={}; S.quickView='tagged';");
  eq(R('viewList().length'), 2, '「带标签学生」视图列出全部带标签的人');
  R("S.quickView='focus';");
  ok(R('viewList().length') >= 2, '「需重点关注」也把带标签的人算进去了');
  R("S.quickView='all'; S.filters={};");
  ok(R("detailTagBlock('2026001')").indexOf('toggleStudentTag') >= 0, '学生详情里有可点的标签行');
  ok(R("detailTagBlock('2026001')").indexOf('自定义标签') >= 0, '详情里能进「自定义标签」');

  // 行为接缝：军训备注在当前口径下仍进「需重点关注」，三类信号各 1 人
  R("setStudents([{'学号':'2026901','姓名':'军训王','军训备注':'需留意'},{'学号':'2026902','姓名':'标签李','关注标签':'🎭'},{'学号':'2026903','姓名':'挂科张','挂科情况':'2'}]); S.filters={}; S.classFilter='all'; S._search=''; S.quickView='focus';");
  eq(R('viewList().length'), 3, '★ 三类信号（军训备注 / 关注标签 / 挂科）都进「需重点关注」');
  ok(R("viewList().some(s=>s['学号']==='2026901')") === true, '军训备注那位在名单里');
  ok(R("viewList().some(s=>s['学号']==='2026902')") === true, '带关注标签的也在名单里');
  ok(R("viewList().some(s=>s['学号']==='2026903')") === true, '有挂科记录的也在名单里');
  // 还原成上面那两位学生，别影响后续断言
  R("setStudents([{'学号':'2026001','姓名':'张三','关注标签':'🎭'},{'学号':'2026002','姓名':'李四','关注标签':'👩‍👦⛄'}]); S.quickView='all'; S.filters={};");

  /* 静态断言：仪表盘「关注提醒」里仍有「军训需关注」 */
  ok(appSrc.indexOf('军训需关注') >= 0, '★ 源码里仍有「军训需关注」提醒卡');
  ok(appSrc.indexOf("'军训备注'") >= 0, '军训备注仍作为字段保留');

  R('openTagManager();');
  ok(R("$('modalRoot').innerHTML").indexOf('addFocusTag') >= 0, '标签管理弹窗（增删改）可打开');
  ok(R('buildSavePayload().focusTags') !== undefined, '标签表进了存档载荷（持久化）');
  R("$('newTagEmoji').value='🌟'; $('newTagLabel').value='测试标签'; addFocusTag();");
  eq(R('focusTags().length'), 16, '自定义标签可新增');
  eq(R("tagLabelOf('🌟')"), '测试标签', '新标签名称正确');
  R("S.focusTags = null;");

  /* ── [11] 内置表单模板 ── */
  console.log('\n[11] 内置表单模板（随程序打包）');
  // 模板数据在独立的 <script> 块里（与应用块分开），沙盒里要单独加载一次
  const tplSrc = blocks.filter(x=>x.includes('BUILTIN_TEMPLATES') && !x.includes('function doImport'))
                       .sort((a,b)=>b.length-a.length)[0];
  if(!tplSrc){ fail('找不到内联模板数据块'); }
  else { vm.runInContext(tplSrc, sandbox, { filename:'templates.js' }); pass('内联模板数据块已载入沙盒'); }
  const tplList = R('builtinTemplates()');
  eq(tplList.length, 8, '★ 8 份模板都已内联进程序');
  const groups11 = [...new Set(tplList.map(t=>t.group))].sort();
  ok(groups11.length >= 3, `按 ${groups11.length} 个分组展示：${groups11.join(' / ')}`);
  // 解码抽查：PDF 应以 %PDF 开头，docx/xlsx 是 zip（PK）
  let magicOk = 0, sizeOk = 0;
  for(const t of tplList){
    const head = R(`(function(){ var u=b64ToBytes(builtinTemplates().find(x=>x.name===${JSON.stringify(t.name)}).b64);
      return String.fromCharCode(u[0],u[1],u[2],u[3]); })()`);
    const expectZip = /^(docx|xlsx)$/.test(t.ext);
    if(expectZip ? head.startsWith('PK') : head.startsWith('%PDF')) magicOk++;
    const realLen = R(`b64ToBytes(builtinTemplates().find(x=>x.name===${JSON.stringify(t.name)}).b64).length`);
    if(realLen === t.size) sizeOk++;
  }
  eq(magicOk, 8, '★ 8 份解码后文件头都对（PDF=%PDF / Office=PK zip）');
  eq(sizeOk, 8, '★ 解码后字节数与源文件完全一致（没有截断）');
  ok(tplList.every(t=>/\.(pdf|docx|xlsx)$/.test(t.name)), '文件名都带正确扩展名（另存后能直接双击打开）');
  R(`S.view='tpl'; renderLibPage('templates');`);
  const tplPage = R(`$('mainArea').innerHTML`);
  ok(tplPage.indexOf('表单模板（内置 8 份）') >= 0, '常用模板页出现「表单模板（内置 8 份）」区块');
  ok(tplPage.indexOf('saveBuiltinTemplate(0)') >= 0, '每份都有「另存到下载」按钮');
  ok(tplPage.indexOf('报销') >= 0, '报销那三份按分组归好');
  /* 桌面版走的是外壳落盘命令（不是浏览器下载），所以断言的是"发出的 invoke 调用"。
     ⚠️ 别去钩 saveExportFile —— 那条路径压根不走它（钩错了会看到 null 还以为是产品坏了）。 */
  R(`window.__invoked = []; saveBuiltinTemplate(0);`);
  await new Promise(r => setImmediate(r));
  const inv11 = R('window.__invoked').filter(x=>x.cmd === 'save_to_downloads');
  ok(inv11.length === 1, '「另存到下载」发出了一次落盘调用');
  ok(inv11.length && inv11[0].args.name === tplList[0].name, '文件名与模板显示名一致：' + (inv11[0] && inv11[0].args.name));
  ok(inv11.length && Array.isArray(inv11[0].args.data) && inv11[0].args.data.length > 1000,
     `落盘字节数 ${inv11.length ? inv11[0].args.data.length : 0}（不是 0 字节文件）`);

  /* ── [12] 关键不变量：内存数据必须与批次是「同一份」 ──
     v1.9.6 丢数据的根因就是这条被破坏（数据写进内存、没进批次 → 重开即丢）。
     现在除了 setStudents/setGrades 的约定，还有 save() 里的 console.warn 兜底，
     但那句警告用户看不见，所以这里用断言把它钉死：
       ① 正常路径下 S.students / S.grades 必须与当前批次是同一个数组（比 ===，不是比长度）
       ② 万一真的脱钩了（旧数据迁移等场景会造出孤儿数组），在详情页录的成绩仍必须落进批次 */
  console.log('\n[12] 不变量：内存数据与批次必须同一份');
  R(`S.batches = []; S.activeBatchId = null; S.students = []; S.grades = [];
     S.batches.push(makeBatch('不变量测试', 'demo', [{'学号':'2026001','姓名':'张三'}]));
     attachBatch(S.batches[0].id);`);
  ok(R('S.students === activeBatch().students') === true, '正常路径：S.students 与批次是同一份（身份相等）');
  ok(R('S.grades === activeBatch().grades') === true, '正常路径：S.grades 与批次是同一份（身份相等）');
  ok(R('buildSavePayload().batches[0].students === S.students') === true, '存档载荷里用的就是这一份');

  // ② 故意制造脱钩（S.grades 指向新建的空数组，不再指向 b.grades），再录一条成绩
  R(`S.grades = [];
     curStudent = S.students[0];
     detailDraft = { fields:{'学号':'2026001'}, grade:{'加权平均成绩':'88.5'} };
     saveDetailEditApply();`);
  ok(R('(activeBatch().grades||[]).length') === 1,
     '★ 脱钩状态下录的成绩仍然落进批次（不会重开就没了）');

  /* ── [13] AI 助理页三入口 + 金句框定宽（v2.1.0）── */
  console.log('\n[13] AI 助理页三入口 & 金句框定宽');
  ok(html.includes("class=\"asst-cards\""), '布局类改名为 .asst-cards（原来是 .asst-2col，两栏）');
  ok(/\.asst-cards\{display:grid;grid-template-columns:repeat\(3/.test(html), '★ 三栏并排（repeat(3,minmax(0,1fr))）');
  ok(html.includes('@media (max-width:1180px){ .asst-cards{grid-template-columns:repeat(2'), '窄屏退 2 栏');
  ok(html.includes('@media (max-width:720px){ .asst-cards{grid-template-columns:1fr'), '手机退 1 栏');
  ok(!html.includes('asst-2col'), '旧类名 .asst-2col 已无残留');
  ok(html.includes('const XSGZZL_URL') && html.includes('const QR_XSGZZL'), '新增学工工作助理的链接与二维码常量');
  const _u = R('XSGZZL_URL');
  ok(_u.indexOf('https') === 0 && _u.indexOf('/wework_admin/common/openBotProfile/') > 0
     && /^[0-9a-f]{32}$/.test(_u.slice(-32)),
     '链接与另外两个同一种格式（openBotProfile + 32 位 hash）：' + _u.slice(-12) + '…');
  ok(R('XSGZZL_URL').slice(-32) !== R('LU_URL').slice(-32) && R('XSGZZL_URL').slice(-32) !== R('BOT_URL').slice(-32),
     '★ 和另外两个不是同一个机器人（hash 不同）');
  // 金句框：定宽 + 允许收缩（两者缺一不可）
  ok(/\.quote-bar\{[\s\S]{0,420}width:min\(46vw,556px\);min-width:0;/.test(html), '★ 金句框按最长语录定宽（40 字 → 556px）');
  ok(html.includes('.topbar .quote-bar{flex:0 1 auto}'), '★ 用两个类的选择器压过 .topbar>*{flex-shrink:0}（否则撑破顶栏）');
  ok(html.indexOf('max-width:min(46vw,560px)') < 0, '旧的 max-width 写法已移除（那正是"换句就跳"的原因）');

  /* ════════ [14] 字段分组与别名（v2.8.0 学籍表口径） ════════ */
  console.log('\n[14] 字段分组与别名（v2.8.0）');
  /* 2026-12-24：新增「困难认定」分组（困难等级 / 家庭突发情况 / 其他情况）→ 9 组 */
  eq(R('FIELD_GROUPS.map(g=>g.name).join(",")'), '基本信息,联系方式,住宿,学籍与培养,家庭与户籍,困难认定,在校表现,其他信息,辅导员备注', '★ 详情页按 9 组归类展示（新增困难认定组）');
  const allGroupKeys = R('FIELD_GROUPS.reduce((a,g)=>a.concat(g.keys),[])');
  ['家长电话','家庭电话','宿舍楼','房间号','床位号','学籍状态','管理老师','预计毕业年份','入学前户口性质'].forEach(k =>
    ok(allGroupKeys.indexOf(k) >= 0, '新列有固定分组：' + k));
  eq(R("normalizeKey('住宿地址')"), '宿舍', '别名：住宿地址 → 宿舍');
  eq(R("normalizeKey('身份证件号')"), '证件号码', '别名：身份证件号 → 证件号码');
  eq(R("normalizeKey('手机号')"), '联系电话', '别名：手机号 → 联系电话');
  eq(R("normalizeKey('学生电话')"), '联系电话', '别名：学生电话 → 联系电话');
  eq(R("normalizeKey('电话')"), '联系电话', '别名：电话 → 联系电话');
  eq(R("normalizeKey('床位')"), '床位号', '★ 别名方向：床位 → 床位号（v2.8.0 新口径）');
  eq(R("normalizeKey('母亲电话')"), '家庭电话', '母亲电话 → 家庭电话');
  eq(R("normalizeKey('监护人电话')"), '家庭电话', '监护人电话 → 家庭电话');
  eq(R("normalizeKey('第二联系人电话')"), '家庭电话', '第二联系人电话 → 家庭电话');
  eq(R("normalizeKey('父亲电话')"), '家长电话', '★ 父亲电话 → 家长电话（家庭电话/家长电话两个字段并存）');
  eq(R("normalizeKey('班干部')"), '班委', '别名：班干部 → 班委');
  eq(R("normalizeKey('学号/职工号')"), '学号', '别名：学号/职工号 → 学号');
  eq(R("normalizeKey('成绩·加权平均成绩')"), '加权平均成绩', '导出前缀还原：成绩·加权平均成绩');
  eq(R("normalizeKey('评选·总成绩')"), '总成绩', '导出前缀还原：评选·总成绩');
  eq(R("normalizeRow({'床位':'01床','床位号':'02床'})['床位号']"), '01床', '同行同名冲突：先出现的非空值优先');
  eq(R("normalizeRow({'床位':'','床位号':'02床'})['床位号']"), '02床', '先出现空值则后一个非空值补上');
  eq(R("normalizeRow({'学号':'2.02425400001E+11'})['学号']"), '202425400001', '★ 长数字学号从科学计数法还原');
  ok(R("KNOWN_FIELDS.has('家庭电话') && KNOWN_FIELDS.has('家长电话') && KNOWN_FIELDS.has('床位号')"), '新旧字段名都进 KNOWN_FIELDS');

  /* ════════ [15] 筛选池 / 预设 / 侧栏降级 / 列可用性 ════════ */
  console.log('\n[15] 筛选池 / 预设 / 侧栏降级 / 列可用性');
  eq(R('FILTER_FIELDS.map(f=>f.key).join(",")'), '班级,性别,专业,政治面貌,民族,生源地,宿舍,室友,班委,挂科情况,毕业学校,院系', '★ 常用筛选字段固定 12 项');
  eq(R('PRESETS.map(p=>p.id).join(",")'), 'all,focus,tagged,fail,lowgpa,noscore,noremark,hasremark,party,cadre,hardship', '★ 预设视图 11 项（新增困难认定学生）');
  ok(R("typeof presetById('xjabnormal') === 'undefined' && typeof presetById('followdue') === 'undefined' && typeof presetById('second') === 'undefined'"), '旧版不存在的预设不再登记');
  R("S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; S.awardRows=[]; S.batches.push(makeBatch('预设测试','demo',[],'t.xlsx',[])); attachBatch(S.batches[0].id); setStudents([{'学号':'2026601','姓名':'预设甲','班级':'英语2401','政治面貌':'共青团员','挂科情况':'1'},{'学号':'2026602','姓名':'预设乙','班级':'英语2401','备注（保密）':'已谈'},{'学号':'2026603','姓名':'预设丙','班级':'英语2402','政治面貌':'群众','班委':'班长'}]); setGrades([]); invalidateGradeMap(); S.filters={}; S.classFilter='all'; S._search=''; S.quickView='all'; S.listCols=null;");
  ok(R("presetAvailable(presetById('fail'))") === false, '未导成绩：「有不及格」不可用');
  eq(R("presetMissText(presetById('fail'))"), '尚未导入成绩', '缺成绩提示：尚未导入成绩');
  ok(R("presetAvailable(presetById('lowgpa'))") === false, '未导成绩：「绩点偏低」不可用');
  ok(R("presetAvailable(presetById('noscore'))") === false, '未导成绩：「暂无成绩」不可用');
  ok(R("presetAvailable(presetById('party'))") === true, '本批有政治面貌 → 团员/党员可用');
  ok(R("presetAvailable(presetById('cadre'))") === true, '本批有班委 → 班委成员可用');
  eq(R("searchList('预设甲').length"), 1, '搜索按姓名匹配');
  eq(R("searchList('2026602').length"), 1, '搜索按学号匹配');
  R("S.view='list'; S.sideCollapsed=false; renderSidebar();");
  const sb15 = R("$('sidebar').innerHTML");
  ok(sb15.indexOf('全部学生') >= 0 && sb15.indexOf('需重点关注') >= 0, '侧栏包含全部学生与关注视图');
  ok(sb15.indexOf('class="side-item disabled"') >= 0, '不可用的关注视图置灰');
  const failPos15 = sb15.indexOf('有不及格');
  ok(failPos15 >= 0 && sb15.slice(Math.max(0, failPos15 - 260), failPos15 + 120).indexOf('disabled') >= 0, '「有不及格」在未导成绩时置灰');
  ok(sb15.indexOf('尚未导入成绩，无法统计') >= 0, '置灰项 title 说明缺失原因');
  ok(sb15.indexOf("pickPreset('focus')") >= 0, '可用视图仍可点击跳转');
  R("S.quickView='all'; gotoList({preset:'fail'});");
  eq(R("S.quickView"), 'all', '★ 缺字段的安全网：gotoList 不跳进不可用预设');
  ok(R("$('toast').textContent").indexOf('无法统计') >= 0 || R("$('toast').textContent").indexOf('尚未导入成绩') >= 0, '并 toast 说明为什么不能跳');
  R("setGrades([{'学号':'2026601','不及格门数':'2','平均学分绩点':'1.8','加权平均成绩':'55'}]); invalidateGradeMap();");
  ok(R("presetAvailable(presetById('fail'))") === true, '有成绩后「有不及格」可用');
  eq(R("presetById('fail').fn(S.students).length"), 1, '有不及格预设筛出 1 人');
  eq(R("presetById('lowgpa').fn(S.students).length"), 1, '绩点偏低预设筛出 1 人');
  eq(R("presetById('noscore').fn(S.students).length"), 2, '暂无成绩预设筛出其余 2 人');
  eq(R("DEFAULT_COLS.join(',')"), '姓名,学号,班级,成绩,性别,政治面貌,困难等级,生源地,联系电话,关注,备注（保密）', '默认列 11 项（新增困难等级；本批无该字段时自动隐藏）');
  eq(R("colMeta('备注（保密）').label"), '辅导员备注', '备注列显示名：辅导员备注');
  eq(R("activeCols()[0].key"), '', '列表首列固定为序号 #');
  ok(R("colAvailable('成绩')") === true && R("activeCols().some(c=>c.key==='成绩')") === true, '有成绩后「成绩」列可用');
  ok(R("colAvailable('管理老师')") === false, '本批没有管理老师字段 → 该列不可用');
  R("S.students[0]['管理老师']='张老师';");
  ok(R("colAvailable('管理老师')") === true, '本批出现字段后 → 该列可用');
  R("setGrades([]); invalidateGradeMap();");
  ok(R("colAvailable('成绩')") === false && R("activeCols().some(c=>c.key==='成绩')") === false, '清空成绩后「成绩」列自动隐藏');

  /* ════════ [16] 总览仪表盘（当前实现） ════════ */
  console.log('\n[16] 总览仪表盘');
  R("S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; S.awardRows=[]; S.batches.push(makeBatch('总览测试','demo',[],'t.xlsx',[])); attachBatch(S.batches[0].id); setStudents([{'学号':'2026801','姓名':'总览甲','班级':'法语2401','性别':'女','政治面貌':'共青团员','民族':'汉族','生源地':'湖北','专业':'法语','宿舍':'滨湖1栋-101','床位号':'01'},{'学号':'2026802','姓名':'总览乙','班级':'法语2401','性别':'男','政治面貌':'群众','民族':'汉族','生源地':'河南','专业':'法语','宿舍':'滨湖1栋-102','床位号':'01','军训备注':'需留意'}]); setGrades([]); invalidateGradeMap(); S.filters={}; S.classFilter='all'; S.quickView='all'; S._search=''; S.view='dashboard'; renderDashboard();");
  const dashOut16 = R("$('mainArea').innerHTML");
  ok(dashOut16.indexOf('构建中') < 0, '★ 总览渲染的是真仪表盘（不是占位版）');
  ok(dashOut16.indexOf('dashMetrics') >= 0 && dashOut16.indexOf('dashBody') >= 0 && dashOut16.indexOf('筛选条件') >= 0, '总览含指标卡区 / 看板区 / 筛选条件');
  const metrics16 = R("$('dashMetrics').innerHTML");
  eq((metrics16.match(/class="metric(?: |")/g) || []).length, 6, '★ 指标卡固定 6 张');
  ['在册学生','覆盖班级','需重点关注','有不及格','平均加权成绩','平均学分绩点'].forEach(l => ok(metrics16.indexOf(l) >= 0, '指标卡：' + l));
  ok(metrics16.indexOf('尚未导入成绩表，请先导入成绩') >= 0, '★ 未导成绩时指标卡显示缺失说明而不是 0');
  ok(metrics16.indexOf('—') >= 0, '空态数字显示 —');
  const db16 = R("$('dashBody').innerHTML");
  ['班级人数分布','性别构成','加权成绩分布','学业预警名单','关注提醒','数据完整度','班级平均加权成绩','宿舍分配概览','生源地 Top 10'].forEach(t => ok(db16.indexOf(t) >= 0, '看板卡片：' + t));
  ok(db16.indexOf('军训需关注') >= 0, '★ 关注提醒含「军训需关注」');
  ok(db16.indexOf('尚未导入成绩表，请先导入成绩') >= 0, '★ 成绩类卡片给出降级说明');
  R("$('mainArea').innerHTML = 'SENTINEL_MAIN_16'; dashSearch('总览甲');");
  eq(R("$('mainArea').innerHTML"), 'SENTINEL_MAIN_16', '★ dashSearch 只重绘 dashBody，不整页重建（输入框不失焦）');
  ok(R("$('dashBody').innerHTML").indexOf('当前 1 人') >= 0, '搜索后图表按新口径刷新（当前 1 人）');
  eq(R("S._search"), '总览甲', '搜索词写入共享状态');
  R("S._search=''; renderDashboard();");
  R("setGrades([{'学号':'2026801','加权平均成绩':'88','平均学分绩点':'3.4','不及格门数':'0'},{'学号':'2026802','加权平均成绩':'60','平均学分绩点':'1.2','不及格门数':'2'}]); invalidateGradeMap(); renderDashboard();");
  const m16g = R("$('dashMetrics').innerHTML");
  ok(m16g.indexOf('2 人有成绩') >= 0 && m16g.indexOf('2 人有绩点') >= 0, '★ 有成绩时指标卡给出样本数');
  ok(m16g.indexOf('尚未导入成绩表') < 0, '有成绩后不再显示未导成绩提示');
  const db16g = R("$('dashBody').innerHTML");
  ok(db16g.indexOf('学业预警名单') >= 0 && db16g.indexOf('总览乙') >= 0, '★ 学业预警名单点到不及格学生');
  ok(db16g.indexOf('总览甲') < 0, '成绩正常的学生不进预警名单');

  /* ════════ [17] 动效与多端断点 ════════ */
  console.log('\n[17] 动效与多端断点');
  const chart17 = R("barChart([{label:'甲',value:1},{label:'乙',value:2}], {width:400})");
  ok(chart17.indexOf('--delay:0ms') >= 0 && chart17.indexOf('--delay:45ms') >= 0, '★ 柱状图逐柱 --delay 递增');
  ok(chart17.indexOf('bar-grow') >= 0, '柱子带动效类 bar-grow');
  const css17 = (html.match(/<style[^>]*>[\s\S]*?<\/style>/gi) || []).join('');
  ok(css17.indexOf('@media(prefers-reduced-motion:reduce)') >= 0 && css17.indexOf('animation-duration:.001ms !important') >= 0, '★ 尊重系统减少动效偏好（全站降级）');
  ok(css17.indexOf('animation-delay:var(--delay,0ms)') >= 0, '动效延迟读取 --delay 变量');
  ok(css17.indexOf('@media(max-width:1180px)') >= 0 && css17.indexOf('.dash:not(.dash-metrics){grid-template-columns:repeat(6,minmax(0,1fr))}') >= 0, '≤1180 断点：看板网格退 6 列、跨列卡整行');
  R("$('dashBody').clientWidth = 1000;");
  const wNormal17 = R("chartWidth(7)");
  const prevMQ17 = sandbox.matchMedia;
  sandbox.matchMedia = q => ({ matches: String(q).indexOf('1180') >= 0, addEventListener(){}, removeEventListener(){}, addListener(){} });
  const wNarrow17 = R("chartWidth(7)");
  sandbox.matchMedia = prevMQ17;
  ok(wNormal17 > 0 && wNarrow17 > wNormal17, '★ 代码里的图表宽度与 CSS 断点同口径（≤1180 时 span-7 按整行算，宽 ' + wNormal17 + ' → ' + wNarrow17 + '）');
  R("$('dashBody').clientWidth = 0;");

  /* ════════ [18] 列设置勾选就地更新 & 字段设置就地切换 ════════ */
  console.log('\n[18] 列设置勾选就地更新 & 字段设置就地切换');
  R("S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; S.listCols=null; S.customFields=[]; S.hiddenFields=[]; S.batches.push(makeBatch('列设置测试','demo',[],'t.xlsx',[])); attachBatch(S.batches[0].id); setStudents([{'学号':'2026701','姓名':'列甲','班级':'英语2401','管理老师':'张老师'},{'学号':'2026702','姓名':'列乙','班级':'英语2401'}]); S.filters={}; S.classFilter='all'; S._search=''; S.quickView='all'; S.view='list';");
  R("openColSettings();");
  const colModal18 = R("$('modalRoot').innerHTML");
  ok(colModal18.indexOf('列设置 · 全部学生') >= 0 && colModal18.indexOf('colToggle(') >= 0, '列设置弹窗可打开');
  ok(colModal18.indexOf('colMove(') >= 0 && colModal18.indexOf('resetCols()') >= 0 && colModal18.indexOf('saveColSettings()') >= 0, '列设置具备排序 / 恢复默认 / 保存');
  const iStu18 = R("colDraft.indexOf('学号')");
  ok(iStu18 >= 0, '列设置候选包含「学号」');
  const prevQS18 = sandbox.document.querySelector;
  sandbox.__rowToggle18 = null;
  sandbox.document.querySelector = sel => sel === '.collist' ? { children: Array.from({ length: 80 }, function(){ return { classList: { toggle(c, on){ sandbox.__rowToggle18 = { c, on }; } } }; }) } : el();
  R("colToggle(" + iStu18 + ", false);");
  ok(R("colOn.has('学号')") === false, '取消勾选会更新 colOn 集合');
  eq(sandbox.__rowToggle18 && sandbox.__rowToggle18.c, 'on', '只切换该行 .on 类');
  eq(sandbox.__rowToggle18 && sandbox.__rowToggle18.on, false, '行高亮变为未选');
  eq(R("$('modalRoot').innerHTML"), colModal18, '★ 勾选不重绘列设置弹窗（滚动位置 / 焦点保持）');
  sandbox.document.querySelector = prevQS18;
  R("colOn.add('学号'); saveColSettings();");
  ok(R("S.listCols") && R("S.listCols.indexOf('学号')") >= 0, '保存后列配置写入 S.listCols');
  eq(R("$('modalRoot').innerHTML"), '', '保存后关闭弹窗');
  R("S.listCols = null; $('modalRoot').innerHTML=''; openColSettings(); resetCols();");
  eq(R("colOn.size"), R("DEFAULT_COLS.filter(colAvailable).length"), '「恢复默认」回到出厂列（按本批可用字段过滤）');
  R("$('modalRoot').innerHTML='';");
  R("fsHidden = new Set(); window.__fsT18 = null; (function(){ var el18 = { closest: function(sel){ window.__fsClosest18 = sel; return { classList: { toggle: function(c, on){ window.__fsT18 = { c: c, on: on }; } } }; } }; fsToggle('微信号', false, el18); })();");
  ok(R("fsHidden.has('微信号')") === true, 'fsToggle 更新隐藏集合');
  eq(R("window.__fsClosest18"), '.colrow', 'fsToggle 通过 closest 找到所在行');
  eq(sandbox.__fsT18 && sandbox.__fsT18.c, 'on', 'fsToggle 只切换对应行 .on 类');
  eq(sandbox.__fsT18 && sandbox.__fsT18.on, false, '隐藏行高亮关闭');

  /* ════════ [19] 详情编辑：草稿隔离 / 取消丢弃 / 保存落库 / 改学号确认 ════════ */
  console.log('\n[19] 详情编辑：草稿隔离 / 取消丢弃 / 保存落库 / 改学号确认');
  R("S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; S.batches.push(makeBatch('详情测试','demo',[],'t.xlsx',[])); attachBatch(S.batches[0].id); setStudents([{'学号':'2026801','姓名':'详情甲','班级':'法语2401','宿舍':'滨湖1栋-101'}]); setGrades([{'学号':'2026801','加权平均成绩':'82','不及格门数':'0'}]); invalidateGradeMap(); S.view='list'; S.quickView='all'; S.filters={}; S.classFilter='all'; S._search=''; openDetail('2026801', true);");
  ok(R("detailEdit") === true && R("detailDraft && detailDraft.fields['姓名'] === '详情甲'"), '进入编辑态时草稿从学生档案复制');
  R("draftSet('f','姓名','详情乙'); draftSet('g','加权平均成绩','91');");
  eq(R("S.students[0]['姓名']"), '详情甲', '★ 编辑期间只写草稿，原对象不被改动');
  eq(String(R("gradeOf(S.students[0])['加权平均成绩']")), '82', '编辑期间成绩原值也不变');
  R("closeModal();");
  ok(R("detailDraft === null && detailEdit === false"), '关闭详情清掉草稿并退出编辑态');
  eq(R("S.students[0]['姓名']"), '详情甲', '★ 取消/关闭后草稿丢弃，原数据不变');
  R("openDetail('2026801', true); draftSet('f','姓名','详情乙'); draftSet('g','加权平均成绩','91'); saveDetailEditApply();");
  eq(R("S.students[0]['姓名']"), '详情乙', '保存后档案字段落库');
  eq(String(R("gradeOf(S.students[0])['加权平均成绩']")), '91', '★ 保存后成绩指标落库');
  ok(R("detailDraft === null"), '保存后退出编辑态（草稿已清）');
  R("openDetail('2026801', true); draftSet('f','学号','2026999'); saveDetailEdit();");
  eq(R("S.students[0]['学号']"), '2026801', '★ 改学号先弹确认，不立即落库');
  ok(R("$('confirmRoot').innerHTML").indexOf('修改学号') >= 0 && R("$('confirmRoot').innerHTML").indexOf('成绩') >= 0, '确认框说明学号是成绩主键');
  R("confirmYes();");
  eq(R("S.students[0]['学号']"), '2026999', '确认后学号生效');
  eq(String(R("gradeOf(S.students[0])['学号']")), '2026999', '★ 成绩记录的学号一起搬走（不留孤儿成绩）');
  eq(String(R("gradeOf(S.students[0])['加权平均成绩']")), '91', '成绩值保持不变');

  /* ════════ [20] 列表勾选就地刷新 & 焦点/滚动恢复 ════════ */
  console.log('\n[20] 列表勾选就地刷新 & 焦点/滚动恢复');
  R("S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; S.batches.push(makeBatch('勾选测试','demo',[],'t.xlsx',[])); attachBatch(S.batches[0].id); setStudents([{'学号':'2026701','姓名':'勾选甲','班级':'英语2401'},{'学号':'2026702','姓名':'勾选乙','班级':'英语2401'},{'学号':'2026703','姓名':'勾选丙','班级':'英语2401'}]); S.view='list'; S.quickView='all'; S.classFilter='all'; S.filters={}; S._search=''; S.sort={key:'',dir:'desc',stack:[]}; renderMain();");
  const listHtml20 = R("$('mainArea').innerHTML");
  ok(listHtml20.indexOf('id="listSelBar"') >= 0, '★ 列表页保留常驻批量条槽位 #listSelBar');
  R("curList = S.students; selRows.clear();");
  eq(R("selBulkBarHtml()"), '', '未勾选时批量条为空');
  R("selRows.add(S.students[0]);");
  const barHtml20 = R("selBulkBarHtml()");
  ok(barHtml20.indexOf('已勾选 1 人') >= 0 && barHtml20.indexOf('取消勾选') >= 0 && barHtml20.indexOf('删除所选') >= 0, '勾选后批量条给出已选人数与操作');
  R("$('mainArea').innerHTML = 'SENTINEL_MAIN_20'; selRows.clear(); selRows.add(S.students[0]);");
  eq(R("refreshListSelectionUI()"), true, '槽位存在时 refreshListSelectionUI 返回 true');
  eq(R("$('mainArea').innerHTML"), 'SENTINEL_MAIN_20', '★ 勾选后不重绘 mainArea（只更新槽位）');
  ok(R("$('listSelBar').innerHTML").indexOf('已勾选 1 人') >= 0, '批量条就地更新为已勾选 1 人');
  R("toggleSelOne(1, true);");
  ok(R("$('listSelBar').innerHTML").indexOf('已勾选 2 人') >= 0, 'toggleSelOne 走就地刷新');
  eq(R("$('mainArea').innerHTML"), 'SENTINEL_MAIN_20', '★ 勾选下一行不重绘列表（页面不跳）');
  R("toggleSelAll(true);");
  ok(R("$('listSelBar').innerHTML").indexOf('已勾选 3 人') >= 0, '全选走就地刷新');
  eq(R("$('mainArea').innerHTML"), 'SENTINEL_MAIN_20', '★ 全选也不重绘列表');
  R("clearSel();");
  ok(R("selRows.size") === 0 && R("$('listSelBar').innerHTML") === '', 'clearSel 清空选中并清掉批量条');
  const refreshSrc20 = appSrc.slice(appSrc.indexOf('function refreshListSelectionUI('), appSrc.indexOf('function toggleSelOne('));
  ok(refreshSrc20.length > 0 && refreshSrc20.indexOf('renderMain') < 0, '★ refreshListSelectionUI 源码里不调用 renderMain');
  ok(R("typeof _focusPath === 'function' && typeof _findFocusTarget === 'function' && typeof _restorePos === 'function'"), '焦点与滚动恢复工具函数齐全');
  R("(function(){ window.__focusArgs = null; _focusNoScroll({ focus: function(o){ window.__focusArgs = o; } }); })();");
  eq(R("window.__focusArgs && window.__focusArgs.preventScroll"), true, '★ 重绘后找回焦点用 focus({preventScroll:true})（不再把页面滚走）');
  R("(function(){ window.__q20 = 'none'; window.__findHit20 = _findFocusTarget({ querySelector: function(sel){ window.__q20 = sel; return { hit: 1 }; }, querySelectorAll: function(){ return []; } }, { name: 'qSearch', tag: 'input', attrs: {}, cbIndex: -1 }); })();");
  ok(R("window.__findHit20 && window.__findHit20.hit === 1 && window.__q20.indexOf('qSearch') >= 0"), '★ 焦点优先按 name/id 在新 DOM 里找回');
  R("(function(){ window.__origScrollHost20 = _scrollHost; var fake = { scrollTop: 0, scrollLeft: 0, scrollHeight: 1000, clientHeight: 200 }; _scrollHost = function(){ return fake; }; _restorePos({ top: 600, left: 0, ratio: 0.75, win: 0, focus: null }); window.__topFull20 = fake.scrollTop; fake.scrollTop = 0; fake.scrollHeight = 400; _restorePos({ top: 600, left: 0, ratio: 0.5, win: 0, focus: null }); window.__topShrunk20 = fake.scrollTop; _scrollHost = window.__origScrollHost20; })();");
  eq(R("window.__topFull20"), 600, '内容长度不变时按原像素还原滚动位置');
  eq(R("window.__topShrunk20"), 100, '★ 列表变短时按比例还原（600 → 100），不会弹回顶部');

  /* ════════ [21] v2.8.4 五项修复回归（主题预载 / 导入提示 / 勾选统一过滤 / 写失败可见 / firstDay 保真） ════════ */
  console.log('\n[21] v2.8.4 五项修复回归');
  const iLsDef21 = html.indexOf('window.lsSet = function');
  const iTheme21 = html.indexOf("var t = lsGet('cw_theme')");
  const iStyle21 = html.indexOf('<style>', iTheme21);
  ok(iLsDef21 > 0 && iTheme21 > iLsDef21 && iStyle21 > iTheme21, '★ 主题预载脚本排在安全存储之后、样式之前');
  const th21 = fresh();
  th21.sandbox.localStorage.setItem('cw_theme', 'dark');
  let gotTheme21 = null;
  th21.sandbox.document.documentElement.setAttribute = (k, v) => { if(k === 'data-theme') gotTheme21 = v; };
  vm.createContext(th21.sandbox);
  vm.runInContext(storageSrc, th21.sandbox, { filename: 'storage-theme.js' });
  const thAt21 = html.indexOf("var t = lsGet('cw_theme')");
  const thStart21 = html.lastIndexOf('<script>', thAt21) + '<script>'.length;
  const thEnd21 = html.indexOf('</script>', thAt21);
  vm.runInContext(html.slice(thStart21, thEnd21), th21.sandbox, { filename: 'theme-preload.js' });
  eq(gotTheme21, 'dark', '★ 安全存储先加载后，主题预载脚本能把暗黑主题设到 documentElement');
  R("openImport('成绩表也走这个入口：测试提示');");
  ok(R("importState.hint").indexOf('成绩表也走这个入口') >= 0, '★ openImport(hint) 记录入口说明');
  ok(R("$('modalRoot').innerHTML").indexOf('成绩表也走这个入口：测试提示') >= 0, '★ 向导第 1 步顶部显示说明条');
  R("importState.step=2; importState.cols=['学号','姓名','民族']; importState.header=[{raw:'学号',norm:'学号'},{raw:'姓名',norm:'姓名'},{raw:'民族',norm:'民族'}]; importState.rows=[{'学号':'2026001','姓名':'甲','民族':'汉族'}]; importState.skipCols=new Set(); importState.kind='student'; renderImport();");
  const imp2_21 = R("$('modalRoot').innerHTML");
  ok(imp2_21.indexOf('成绩表也走这个入口：测试提示') >= 0, '第 2 步也显示说明条（hintBar）');
  ok(imp2_21.indexOf('id="importFieldSummary"') >= 0, '第 2 步含可局部刷新的字段小结槽位');
  R("$('importFieldSummary').innerHTML='OLD_SUM'; $('modalRoot').innerHTML='SENTINEL_IMPORT_21'; toggleImportCol('民族', false);");
  ok(R("importState.skipCols.has('民族')") === true, '取消勾选记入 skipCols');
  ok(R("$('importFieldSummary').innerHTML").indexOf('2 / 3') >= 0 && R("$('importFieldSummary').innerHTML").indexOf('已排除') >= 0, '★ 只更新字段小结（2 / 3 并列出已排除列）');
  eq(R("$('modalRoot').innerHTML"), 'SENTINEL_IMPORT_21', '★ 勾选不重建整个导入弹窗（滚动位置/焦点不丢）');
  R("S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; S.awardRows=[]; importState = { step:2, fileName:'带成绩.xlsx', header:[], cols:['学号','加权平均成绩','知识水平评价'], emptyCols:[], rows:[{'学号':'2026811','加权平均成绩':'95','知识水平评价':'88'}], mode:'new', headerIdx:0, rowNos:null, kind:'student', skipCols:new Set(['加权平均成绩','知识水平评价']) }; doImport();");
  eq(R("S.students.length"), 1, '新建批次正常落 1 人');
  ok(R("(S.students[0]||{})['加权平均成绩'] == null && (S.students[0]||{})['知识水平评价'] == null"), '★ 被排除的成绩/评选列没有写进学生档案');
  eq(R("(S.grades||[]).length"), 0, '★ 被排除的成绩列不落成绩层');
  eq(R("(S.awardRows||[]).length"), 0, '★ 被排除的评选列不落评选表');
  R("S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; S.awardRows=[]; importState = { step:2, fileName:'带成绩.xlsx', header:[], cols:['学号','加权平均成绩','知识水平评价'], emptyCols:[], rows:[{'学号':'2026811','加权平均成绩':'95','知识水平评价':'88'}], mode:'new', headerIdx:0, rowNos:null, kind:'student', skipCols:new Set() }; doImport();");
  eq(R("(S.grades||[]).length"), 1, '未排除时成绩列正常落库（对照）');
  eq(R("(S.grades[0]||{})['加权平均成绩']"), '95', '成绩值正确');
  eq(R("(S.awardRows||[]).length"), 1, '未排除时评选列正常落评选表（对照）');
  R("window.__toastMsgs21 = []; window.__oldToast21 = toast; toast = function(m){ window.__toastMsgs21.push(String(m)); }; save._warnAt = 0;");
  const prevSetItem21 = sandbox.localStorage.setItem;
  sandbox.localStorage.setItem = function(){ throw new Error('QuotaExceededError'); };
  eq(R("lsSet('__quota_test_21','abc')"), false, '★ lsSet 写失败返回 false（旧版返回 undefined）');
  eq(R("lsGet('__quota_test_21')"), 'abc', '写失败的值留在会话内存镜像，本次仍能读到');
  R("save();");
  ok(R("window.__toastMsgs21.some(function(m){ return m.indexOf('本地存储写入失败') >= 0; })"), '★ save 写失败弹出可见提示（不再静默丢数据）');
  sandbox.localStorage.setItem = prevSetItem21;
  R("lsDel('__quota_test_21'); save._warnAt = 0; save(); toast = window.__oldToast21; window.__oldToast21 = null; window.__toastMsgs21 = [];");
  R("S.semester = { name:'测试学期', start:'2026-09-06', weeks:18, firstDay:5 }; S.profile = { name:'张老师', dept:'外国语学院', phone:'', avatar:'' }; save(); S.semester.firstDay = 0; load();");
  eq(R("S.semester.firstDay"), 5, '★ 保存再读取：semester.firstDay 保真（旧版 load 丢掉回落 0）');
  eq(R("S.semester.start"), '2026-09-06', 'start 一并保真');
  R("S.semester = { name:'测试学期', start:'2026-09-06', weeks:18, firstDay:9 }; save(); load();");
  eq(R("S.semester.firstDay"), 0, '非法 firstDay 回落周日（0）');

  /* ════════ [22] 键盘无障碍 / 快捷键 / 搜索局部更新 ════════ */
  console.log('\n[22] 键盘无障碍 / 快捷键 / 搜索局部更新');
  const a11ySrc = blocks.find(b => b.includes('NAV_HOTKEYS') && b.includes('data-kbd'));
  ok(!!a11ySrc, '找到独立无障碍脚本块（round2-a11y）');
  if(a11ySrc){
    ok(a11ySrc.indexOf('MutationObserver') >= 0 && a11ySrc.indexOf('data-kbd') >= 0, '非原生 onclick 控件自动补 tabindex/role（MutationObserver）');
    ok(a11ySrc.indexOf('alertdialog') >= 0 && a11ySrc.indexOf('aria-modal') >= 0 && a11ySrc.indexOf('aria-labelledby') >= 0, '弹窗语义：dialog/alertdialog + aria-modal + aria-labelledby');
    ok(a11ySrc.indexOf("e.key === 'Escape'") >= 0 && a11ySrc.indexOf("e.key !== 'Tab'") >= 0 && a11ySrc.indexOf('focusables') >= 0, 'Esc 关闭 + Tab 焦点陷阱');
    ok(/NAV_HOTKEYS\s*=\s*\[[\s\S]{0,260}gotoDashboard[\s\S]{0,260}gotoSettings/.test(a11ySrc), 'Ctrl+1~8 对应侧栏 8 个页面');
    ok(a11ySrc.indexOf("k === 'f' || k === 'k'") >= 0 && a11ySrc.indexOf('focusSearchBox') >= 0, 'Ctrl+F / Ctrl+K 聚焦搜索');
    ok(/quickSearch\(\s*''\s*\)/.test(a11ySrc), 'Esc 清空搜索词（输入框里）');
  }
  R("S.batches=[]; S.activeBatchId=null; S.students=[]; S.grades=[]; S.batches.push(makeBatch('搜索测试','demo',[])); attachBatch(S.batches[0].id); setStudents([{'学号':'2026888','姓名':'搜索甲','联系电话':'13800000001'},{'学号':'2026889','姓名':'搜索乙','联系电话':'13800000002'}]); S.view='list'; S.quickView='all'; S.classFilter='all'; S.filters={}; S._search='';");
  eq(R("searchList('13800000001').length"), 1, '搜索按联系电话匹配');
  eq(R("searchList('2026889').length"), 1, '搜索按学号匹配');
  sandbox.requestAnimationFrame = fn => fn();
  R("$('mainArea').innerHTML = 'SENTINEL_QS_22'; quickSearch('搜索甲');");
  eq(R("S._search"), '搜索甲', 'quickSearch 写入搜索状态');
  eq(R("$('mainArea').innerHTML"), 'SENTINEL_QS_22', '★ quickSearch 只替换 tbody/统计条，不整页重建 mainArea');

  finish();
})().catch(e => { console.error('测试执行出错：' + (e && e.stack || e)); process.exit(1); });

function finish(){
  console.log(failN ? `\n共 ${failN} 项问题` : '\n全部通过 ✅');
  process.exit(failN ? 1 : 0);
}
