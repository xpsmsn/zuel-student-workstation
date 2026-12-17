/* ============================================================================
   ZUEL 辅导员工作台 · 移动端界面层（安卓 WebView 壳专用）
   ----------------------------------------------------------------------------
   为什么不改 workstation.html：桌面端（Windows / macOS / 鸿蒙）共用同一份页面，
   手机上的信息架构与桌面根本不是一件事（顶栏一排按钮 + 侧栏 + 大筛选面板），
   在页面里塞一堆 @media 只会让两端互相拖累。所以这里新建一层：
     · 只接管「外壳与五个主页」：顶栏、底部导航、学生名单、日程、宿舍、内容库、我的
     · 详情弹窗、导入、导出、备份、批次、设置等全部沿用页面原有实现（不重复造）
     · 页面任何一次 renderMain() 都会回调这里刷新，数据永远只有一份
   入口：window.__MB（调试用），window.__androidBack 优先询问本层的 back()。
   ========================================================================== */
(function () {
  'use strict';
  if (!document.documentElement.classList.contains('mb')) return;   // 桌面端：本层不启动

  var API = window.__MB = window.__MB || {};
  var booted = false;

  /* 本层自己的运行状态。sel 用「学号 -> true」的字典，不用 Set，方便直接拼到 DOM 属性上 */
  var MB = { tab: 'students', selMode: false, sel: {}, pushed: null };
  /* 详情页当前定位：下标优先（学号可能缺/带空格/重复），-1 表示没开 */
  API._studentIdx = -1;

  /* ---------------------------------------------------------------- 小工具 */
  function $(id) { return document.getElementById(id); }
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function str(v) { return String(v == null ? '' : v).trim(); }
  function qs(sel, root) { return (root || document).querySelector(sel); }
  function today() { try { return window.todayStr(); } catch (e) { return ''; } }
  function weekNo() {
    try { var w = window.semesterWeek(); return w ? w.raw : 0; } catch (e) { return 0; }
  }
  function weekText() {
    var w = weekNo();
    if (!w) return '';
    if (w < 1) return '未开学';
    try { if (w > window.semesterWeek().weeks) return '假期中'; } catch (e) {}
    return '第 ' + w + ' 周';
  }
  function batch() { try { return window.activeBatch(); } catch (e) { return null; } }
  function students() { return (S && S.students) || []; }

  /* 当前这一屏学生的「地址簿」。
     为什么行定位不用学号：学号会缺（导出时没勾、老数据没录），也会带看不见的
     空格（Excel 里的全角空格、尾随空格）。学号一缺，data-id 就成了空串，
     点下去就是「找不到这名学生」—— 人明明在屏幕上，点不动，还以为数据坏了。
     下标不会缺、不会重复，所以行定位用下标，学号只当兜底。 */
  var ALL = [];
  function keyOf(s) {
    var i = ALL.indexOf(s);
    return i < 0 ? 'x' + String(s && s['学号'] == null ? '' : s['学号']).trim() : 'i' + i;
  }

  /* 头像底色：按姓名哈希固定取一个，同一个人永远同一色，滚动时不跳色 */
  function tint(name) {
    var s = String(name || ''), n = 0;
    for (var i = 0; i < s.length; i++) n = (n * 31 + s.charCodeAt(i)) % 997;
    return 't' + (n % 5 + 1);
  }

  /* ---------------------------------------------------------------- 图标 */
  var IC = {
    students: '<path d="M16 19v-1.5a3.5 3.5 0 0 0-3.5-3.5h-5A3.5 3.5 0 0 0 4 17.5V19"/><circle cx="10" cy="8" r="3.2"/><path d="M20 19v-1.4a3.4 3.4 0 0 0-2.6-3.3"/><path d="M15.5 5.2a3.2 3.2 0 0 1 0 5.6"/>',
    calendar: '<rect x="3.5" y="5" width="17" height="15.5" rx="2.5"/><path d="M3.5 9.5h17M8 3v4M16 3v4"/><path d="M7.5 13h3M7.5 16.5h3M13.5 13h3"/>',
    dorm: '<path d="M4 20V6.5A2.5 2.5 0 0 1 6.5 4h7A2.5 2.5 0 0 1 16 6.5V20"/><path d="M16 10h1.5A2.5 2.5 0 0 1 20 12.5V20"/><path d="M3 20h18"/><path d="M7.5 8h4.5M7.5 12h4.5"/>',
    library: '<rect x="3.5" y="4" width="7" height="7" rx="1.6"/><rect x="13.5" y="4" width="7" height="7" rx="1.6"/><rect x="3.5" y="14" width="7" height="6" rx="1.6"/><rect x="13.5" y="14" width="7" height="6" rx="1.6"/>',
    me: '<circle cx="12" cy="8" r="3.4"/><path d="M5 19.5c0-3.2 3.1-5.5 7-5.5s7 2.3 7 5.5"/>',
    search: '<circle cx="11" cy="11" r="6.4"/><path d="m16 16 4 4"/>',
    more: '<circle cx="6" cy="12" r="1.3"/><circle cx="12" cy="12" r="1.3"/><circle cx="18" cy="12" r="1.3"/>',
    filter: '<path d="M4 6.5h16M7 12h10M10 17.5h4"/>',
    sort: '<path d="M7 4.5v15M7 19.5 4 16.5M7 19.5l3-3M17 19.5v-15M17 4.5l-3 3M17 4.5l3 3"/>',
    chev: '<path d="m9.5 5.5 7 6.5-7 6.5"/>',
    back: '<path d="M14.5 5.5 8 12l6.5 6.5"/>',
    plus: '<path d="M12 5.5v13M5.5 12h13"/>',
    close: '<path d="m6 6 12 12M18 6 6 18"/>',
    check: '<path d="m5 12.5 4.5 4.5L19 7"/>',
    phone: '<path d="M6.5 3.8h2.2l1.6 4-2 1.4a11.5 11.5 0 0 0 5.5 5.5l1.4-2 4 1.6v2.2a2.4 2.4 0 0 1-2.6 2.4C10 19.4 4.6 14 3.9 6.4A2.4 2.4 0 0 1 6.5 3.8Z"/>',
    copy: '<rect x="8.5" y="8.5" width="11" height="11" rx="2.2"/><path d="M15.5 8.5v-2A2.5 2.5 0 0 0 13 4H6.5A2.5 2.5 0 0 0 4 6.5V13a2.5 2.5 0 0 0 2.5 2.5h2"/>',
    trash: '<path d="M4.5 7h15M9 7V5.5A1.5 1.5 0 0 1 10.5 4h3A1.5 1.5 0 0 1 15 5.5V7"/><path d="M6.5 7l.8 12A2 2 0 0 0 9.3 21h5.4a2 2 0 0 0 2-1.9L17.5 7"/><path d="M10.5 11v6M13.5 11v6"/>',
    chart: '<path d="M4 20V9.5M9.5 20V4.5M15 20v-7M20.5 20V7"/>',
    upload: '<path d="M12 16V4.5M12 4.5 7.5 9M12 4.5 16.5 9"/><path d="M4.5 15v3.5A1.5 1.5 0 0 0 6 20h12a1.5 1.5 0 0 0 1.5-1.5V15"/>',
    download: '<path d="M12 4.5V16M12 16l-4.5-4.5M12 16l4.5-4.5"/><path d="M4.5 15v3.5A1.5 1.5 0 0 0 6 20h12a1.5 1.5 0 0 0 1.5-1.5V15"/>',
    shield: '<path d="M12 3.5 5 6.2v5.3c0 4.3 2.9 7.7 7 9 4.1-1.3 7-4.7 7-9V6.2Z"/><path d="m9 12 2.2 2.2L15.5 10"/>',
    grid: '<rect x="4" y="4" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.6"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.6"/>',
    link: '<path d="M10 13.5a4 4 0 0 0 5.7 0l2.1-2.1a4 4 0 0 0-5.7-5.7L11 6.8"/><path d="M14 10.5a4 4 0 0 0-5.7 0l-2.1 2.1a4 4 0 0 0 5.7 5.7l1.1-1.1"/>',
    doc: '<path d="M6 3.5h7.5L19 9v11.5H6Z"/><path d="M13.5 3.5V9H19"/><path d="M9 13h6M9 16.5h4"/>',
    spark: '<path d="M12 3.5 13.6 9 19 10.6 13.6 12.2 12 17.7 10.4 12.2 5 10.6 10.4 9Z"/><path d="M18 16.5 18.7 18.6 20.8 19.3 18.7 20 18 22.1 17.3 20 15.2 19.3 17.3 18.6Z"/>',
    lock: '<rect x="4.5" y="10" width="15" height="10" rx="2.4"/><path d="M8 10V7.5a4 4 0 0 1 8 0V10"/>',
    batch: '<path d="M4 7.5 12 3.5l8 4-8 4Z"/><path d="M4 12 12 16l8-4M4 16.5 12 20.5l8-4"/>',
    info: '<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5.5M12 7.8v.6"/>',
    sun: '<circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M4.2 4.2l1.5 1.5M18.3 18.3l1.5 1.5M3 12h2M19 12h2M4.2 19.8l1.5-1.5M18.3 5.7l1.5-1.5"/>',
    moon: '<path d="M20 14.2A8.4 8.4 0 0 1 9.8 4 8.4 8.4 0 1 0 20 14.2Z"/>',
    eye: '<path d="M2.8 12S6.4 6.8 12 6.8 21.2 12 21.2 12 17.6 17.2 12 17.2 2.8 12 2.8 12Z"/><circle cx="12" cy="12" r="2.6"/>',
    scan: '<path d="M4 8.5V6a2 2 0 0 1 2-2h2.5M15.5 4H18a2 2 0 0 1 2 2v2.5M20 15.5V18a2 2 0 0 1-2 2h-2.5M8.5 20H6a2 2 0 0 1-2-2v-2.5"/><path d="M4.5 12h3M10.5 12h3M16.5 12h3"/>',
    bell: '<path d="M18 16.5V11a6 6 0 1 0-12 0v5.5L4.5 18.5h15Z"/><path d="M9.8 21.5h4.4"/>',
    share: '<path d="M12 15.5V3.5M12 3.5 8 7.5M12 3.5l4 4"/><path d="M5 13.5v5A2 2 0 0 0 7 20.5h10a2 2 0 0 0 2-2v-5"/>',
    star: '<path d="m12 4 2.4 4.9 5.4.8-3.9 3.8.9 5.4L12 16.4 7.2 18.9l.9-5.4L4.2 9.7l5.4-.8Z"/>',
    qr: '<rect x="4" y="4" width="6" height="6" rx="1.4"/><rect x="14" y="4" width="6" height="6" rx="1.4"/><rect x="4" y="14" width="6" height="6" rx="1.4"/><path d="M14 14h2.5v2.5H14zM19.5 14v6M14 19.5h2.5"/>'
  };
  function ico(name, size, sw) {
    var p = IC[name] || '';
    return '<svg width="' + (size || 22) + '" height="' + (size || 22) + '" viewBox="0 0 24 24" ' +
      'fill="none" stroke="currentColor" stroke-width="' + (sw || 1.8) + '" ' +
      'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + p + '</svg>';
  }

  /* ---------------------------------------------------------------- 外壳 */
  function buildShell() {
    if ($('mbRoot')) return;
    var r = document.createElement('div');
    r.className = 'mb-root';
    r.id = 'mbRoot';
    r.innerHTML = '<div class="mb-head" id="mbHead"></div>' +
      '<div id="mbFilter"></div>' +
      '<div class="mb-scroll" id="mbScroll"></div>' +
      '<div class="mb-nav" id="mbNav"></div>';
    document.body.appendChild(r);
  }

  /* ---------------------------------------------------------------- 弹层 */
  var sheetEl = null, maskEl = null;

  function closeSheet() {
    if (sheetEl && sheetEl.parentNode) sheetEl.parentNode.removeChild(sheetEl);
    if (maskEl && maskEl.parentNode) maskEl.parentNode.removeChild(maskEl);
    sheetEl = maskEl = null;
    document.documentElement.style.removeProperty('overflow');
  }

  function openSheet(opt) {
    closeSheet();
    var mask = document.createElement('div');
    mask.className = 'mb-mask';
    mask.addEventListener('click', closeSheet);
    var sh = document.createElement('div');
    sh.className = 'mb-sheet';
    sh.setAttribute('role', 'dialog');
    sh.innerHTML =
      '<div class="mb-sheet-h"><div class="mb-sheet-t">' + esc(opt.title || '') + '</div>' +
      '<button class="mb-ibtn" data-close aria-label="关闭">' + ico('close', 20) + '</button></div>' +
      '<div class="mb-sheet-b">' + (opt.body || '') + '</div>' +
      (opt.footer ? '<div class="mb-sheet-f">' + opt.footer + '</div>' : '');
    sh.addEventListener('click', function (e) {
      if (e.target.closest('[data-close]')) closeSheet();
    });
    document.body.appendChild(mask);
    document.body.appendChild(sh);
    maskEl = mask; sheetEl = sh;
    if (opt.onMount) opt.onMount(sh);
    return sh;
  }

  /* 动作菜单：一组「图标 + 文字」的行，点完自动关 */
  function openMenu(title, items) {
    var body = items.map(function (it, i) {
      return '<div class="mb-act' + (it.danger ? ' danger' : '') + '" data-i="' + i + '">' +
        '<span class="ic">' + ico(it.icon || 'chev', 19) + '</span>' +
        '<span>' + esc(it.label) + '</span>' +
        (it.sub ? '<span class="sub">' + esc(it.sub) + '</span>' : '') + '</div>';
    }).join('');
    var sh = openSheet({ title: title, body: body });
    sh.addEventListener('click', function (e) {
      var row = e.target.closest('[data-i]');
      if (!row) return;
      var it = items[+row.getAttribute('data-i')];
      closeSheet();
      setTimeout(function () { try { it.onClick && it.onClick(); } catch (err) { console.warn(err); } }, 60);
    });
  }

  /* ---------------------------------------------------------------- 顶栏 */
  function setHead(html) { $('mbHead').innerHTML = html; }
  function setFilter(html) {
    var el = $('mbFilter');
    el.innerHTML = html || '';
    el.style.display = html ? '' : 'none';
  }

  function headBase(title, sub, acts) {
    return '<div class="mb-head-t"><div class="mb-title">' + esc(title) + '</div>' +
      (sub ? '<div class="mb-sub">' + sub + '</div>' : '') + '</div>' +
      '<div class="mb-head-acts">' + (acts || '') + '</div>';
  }

  function iconBtn(act, icon, label, extra) {
    return '<button class="mb-ibtn' + (extra || '') + '" data-act="' + act + '" aria-label="' + esc(label) + '">' +
      ico(icon, 21) + '</button>';
  }

  /* 搜索态顶栏（学生名单 / 内容库共用） */
  var searchOpen = false, searchQ = '';
  function headSearch(placeholder, onInput, onClose) {
    setHead('<div class="mb-searchbar">' + ico('search', 18) +
      '<input id="mbSearchInput" type="search" enterkeyhint="search" placeholder="' + esc(placeholder) + '" value="' + esc(searchQ) + '">' +
      '<button class="mb-ibtn" style="width:28px;height:28px" data-act="search-clear" aria-label="清空">' + ico('close', 16) + '</button></div>' +
      '<button class="mb-cancel" data-act="search-close">取消</button>');
    var inp = $('mbSearchInput');
    inp.addEventListener('input', function () {
      onInput(this.value);
      /* 只重画列表体。整页 render() 会把输入框一起重建：中文输入法正在拼的
         字会被打断，光标也跳到末尾 —— 打「袁」能变成「袁袁」。 */
      try { renderBody(); } catch (e) { console.warn(e); }
    });
    inp.addEventListener('keydown', function (e) { if (e.key === 'Enter') this.blur(); });
    setTimeout(function () { try { inp.focus(); } catch (e) { console.warn(e); } }, 60);
    return { input: inp, close: onClose };
  }

  /* ---------------------------------------------------------------- 返回栈 */
  /* 「返回上一处」：跨页跳转（学生 → 宿舍、宿舍弹层 → 学生）时，
     调用方把「怎么回去」放进来。返回键先按层关（弹层 → 详情 → 搜索 → 接管页 → 多选），
     层都关完了再回到跳走的那一处，最后才退页签 —— 安卓上「返回」= 回到刚才那，
     不是「回到第一页」。 */
  API._restore = null;
  API.back = function () {
    if (sheetEl) { closeSheet(); return true; }
    /* 学生详情是独立一页，压在弹层之下、接管页之上 */
    if (typeof API.studentBack === 'function' && API.studentBack()) return true;
    if (searchOpen) { searchOpen = false; searchQ = ''; S._search = ''; render(true); return true; }
    if (API.pushed) { popPage(); return true; }
    if (MB.selMode) { MB.selMode = false; MB.sel = Object.create(null); render(true); return true; }
    if (typeof API._restore === 'function') {
      var f = API._restore;
      API._restore = null;
      try { f(); } catch (e) { console.warn('[mb] restore', e); }
      return true;
    }
    if (MB.tab !== 'students') { MB.tab = 'students'; render(true); return true; }
    return false;
  };

  /* ---------------------------------------------------------------- 页面接管 */
  /* 页面自己拥有的一堆视图（系统设置、奖学金、导入历史、统计看板…）不重写，
     直接把 #mainArea 搬进本层的外壳里渲染 —— 功能一字不动，只换外壳。 */
  var pageHost = null;

  API.pushPage = function (title, fn) {
    if (API.pushed) return;
    API._restore = null;
    var host = document.createElement('div');
    host.className = 'mb-page';
    host.innerHTML = '<div class="mb-page-bar">' +
      '<button class="mb-ibtn" data-act="page-back" aria-label="返回">' + ico('back', 22) + '</button>' +
      '<div class="mb-page-t">' + esc(title) + '</div>' +
      '<button class="mb-ibtn" data-act="page-more" aria-label="更多">' + ico('more', 20) + '</button>' +
      '</div><div class="mb-page-body" id="mbPageBody"></div>';
    document.body.appendChild(host);
    pageHost = host;
    API.pushed = { title: title, fn: fn };
    var ma = $('mainArea');
    if (ma) $('mbPageBody').appendChild(ma);
    try { fn(); } catch (e) { console.warn('[mb] page', e); }
    fixPageCopy();
    try { if (window.__MBAnd && window.__MBAnd.decoratePage) window.__MBAnd.decoratePage(); } catch (e) { console.warn(e); }
    host.addEventListener('click', function (e) {
      var b = e.target.closest('[data-act]');
      if (!b) return;
      var a = b.getAttribute('data-act');
      if (a === 'page-back') popPage();
      if (a === 'page-more') pageMenu();
    });
    var body = $('mbPageBody');
    if (body) body.scrollTop = 0;
  };

  /* 页面文案是给桌面写的：「侧栏」「顶栏」在手机上根本不存在。
     接管页里做一次最小替换，避免出现「点侧栏可以直接选」这种指不到东西的说明。 */
  var COPY_MAP = [
    ['侧栏', '列表上方'],
    ['顶栏', '顶部'],
    ['右上角', '屏幕右上角'],
    /* 手指没有「悬停」，也没有「文件夹」这个概念 */
    ['悬停可看名称', '长按可看名称'],
    ['悬停', '长按'],
    ['鼠标停在', '手指按住'],
    ['移开继续', '松手继续'],
    ['📅 ', ''], ['⏰ ', ''],
    
    ['打开文件夹', '打开下载目录'],
    ['「下载」文件夹', '「下载」目录'],
    ['打开备份文件夹', '打开备份目录'],
    ['「在文件夹中显示」会在文件资源管理器中定位到该备份文件（macOS 在访达里高亮）',
     '「打开」用其他应用查看这份备份；「分享」可以直接发给同事']
  ];
  /* 文案替换可以作用到任意容器：接管页（#mainArea）、桌面弹窗（.modal）都走这一份 */
  function fixCopyIn(host) {
    if (!host) return;
    var walker = document.createTreeWalker(host, NodeFilter.SHOW_TEXT, null);
    var nodes = [];
    while (walker.nextNode()) nodes.push(walker.currentNode);
    nodes.forEach(function (n) {
      var t = n.nodeValue;
      if (!t) return;
      var out = t;
      COPY_MAP.forEach(function (pair) { out = out.split(pair[0]).join(pair[1]); });
      if (out !== t) n.nodeValue = out;
    });
  }
  function fixPageCopy() { fixCopyIn($('mainArea')); }
  API.fixCopy = fixCopyIn;

  function popPage() {
    var ma = $('mainArea');
    var shell = document.querySelector('#appPage .shell') || document.querySelector('#appPage');
    API.pushed = null;
    if (pageHost && pageHost.parentNode) pageHost.parentNode.removeChild(pageHost);
    pageHost = null;
    if (ma && shell) {
      var mask = $('sideMask');
      if (mask && mask.parentNode === shell) shell.insertBefore(ma, mask);
      else shell.appendChild(ma);
    }
    closeSheet();
    try { S.view = 'list'; } catch (e) {}
    render(true);
  }

  function pageMenu() {
    var items = [];
    if (S.view === 'settings') {
      items.push({ icon: 'shield', label: '导出完整备份', onClick: function () { window.exportBackupFile(); } });
    }
    items.push({ icon: 'back', label: '返回上一页', onClick: popPage });
    openMenu(API.pushed ? API.pushed.title : '操作', items);
  }

  API.openPage = function (key) {
    var map = {
      dashboard: ['数据总览', function () { S.view = 'dashboard'; window.renderSidebar(); window.renderMain(); }],
      settings: ['系统设置', function () { window.gotoSettings(); }],
      guide: ['导入指引', function () { window.gotoGuide(); }],
      award: ['奖学金评选', function () { S.view = 'award'; window.renderSidebar(); window.renderMain(); }],
      importlog: ['导入历史', function () { window.gotoImportLog(); }],
      backuphistory: ['备份历史', function () { window.gotoBackupHistory(); }],
      planner: ['日程规划', function () { window.gotoPlanner(); }],
      cal: ['校历作息', function () { window.gotoCal(); }],
      nav: ['校务导航', function () { window.gotoNav(); }],
      tpl: ['常用模板', function () { window.gotoTpl(); }],
      pol: ['AI 助理', function () { window.gotoPol(); }],
      profile: ['个人中心', function () { window.gotoProfile(); }]
    };
    var m = map[key];
    if (!m) return;
    API.pushPage(m[0], m[1]);
  };

  /* ---------------------------------------------------------------- 导航 */
  var TABS = [
    { id: 'students', label: '学生', icon: 'students' },
    { id: 'schedule', label: '日程', icon: 'calendar' },
    { id: 'dorm', label: '宿舍', icon: 'dorm' },
    { id: 'library', label: '内容库', icon: 'library' },
    { id: 'mine', label: '我的', icon: 'me' }
  ];

  function renderNav() {
    var el = $('mbNav');
    if (MB.selMode) { el.style.display = 'none'; return; }
    el.style.display = '';
    el.innerHTML = TABS.map(function (t) {
      return '<button class="mb-nav-i' + (MB.tab === t.id ? ' on' : '') + '" data-tab="' + t.id + '">' +
        '<span class="ic">' + ico(t.icon, 23, MB.tab === t.id ? 2 : 1.7) + '</span>' +
        '<span>' + t.label + '</span></button>';
    }).join('');
  }

  /* ---------------------------------------------------------------- 主渲染 */

  function render(resetScroll) {
    if (!booted || API.pushed) return;
    /* 每次重画都刷一次地址簿：行下标永远对得上当前的 students() */
    try { ALL = students(); } catch (e) { ALL = []; }
    var sc = $('mbScroll');
    var y = resetScroll ? 0 : (sc ? sc.scrollTop : 0);
    if (resetScroll) searchOpen = false;
    renderHead();
    renderBody();
    renderNav();
    if (sc) sc.scrollTop = y;
    if (!API._readySent) { API._readySent = true; setTimeout(markReady, 30); }
  }

  var HEAD_MAP = { students: 'headStudents', schedule: 'headSchedule', dorm: 'headDorm', library: 'headLibrary', mine: 'headMine' };
  function renderHead() {
    setFilter('');
    var f = MB[HEAD_MAP[MB.tab]];
    if (typeof f === 'function') {
      try { f(); } catch (e) { console.warn('[mb] head', e); }
    }
  }

  function renderBody() {
    var el = $('mbScroll');
    var html = '';
    if (MB.tab === 'students') html = MB.viewStudents();
    else if (MB.tab === 'schedule') html = MB.viewSchedule();
    else if (MB.tab === 'dorm') html = MB.viewDorm();
    else if (MB.tab === 'library') html = MB.viewLibrary();
    else html = MB.viewMine();
    el.innerHTML = html;
  }

  /* 页面就绪后撤掉原生启动占位 */
  function markReady() {
    try { if (window.AndroidNative && AndroidNative.ready) AndroidNative.ready(); } catch (e) {}
  }

  /* ---------------------------------------------------------------- 事件委托 */
  function bindGlobal() {
    document.addEventListener('click', function (e) {
      var tab = e.target.closest('[data-tab]');
      if (tab) {
        var id = tab.getAttribute('data-tab');
        if (MB.tab !== id) { MB.tab = id; MB.selMode = false; searchOpen = false; searchQ = ''; API._restore = null; closeSheet(); render(true); }
        return;
      }
      var b = e.target.closest('[data-act]');
      if (!b) return;
      var act = b.getAttribute('data-act');
      if (ASSETS[act]) { ASSETS[act](b, e); }
    });
  }

  /* 全局动作表（各视图往里挂，避免在 HTML 里写一长串 onclick） */
  var ASSETS = {};

  /* ---------------------------------------------------------------- 启动 */
  function boot() {
    if (booted) return;
    booted = true;
    API.booted = true;
    buildShell();
    bindGlobal();
    render(true);
  }

  /* 页面初始化是异步的（要读本地文件 / 本地存储），先挂到 renderMain 上等它跑完 */
  function waitPage() {
    var hooked = false;
    var tryHook = function () {
      if (hooked) return;
      if (typeof window.renderMain === 'function') {
        hooked = true;
        var orig = window.renderMain;
        window.renderMain = function () {
          var r = orig.apply(this, arguments);
          try { if (!API.pushed && booted) render(); } catch (e) { console.warn(e); }
          return r;
        };
      }
      return hooked;
    };
    if (!tryHook()) {
      var n = 0;
      var t = setInterval(function () { if (tryHook() || ++n > 40) clearInterval(t); }, 100);
    }
    /* 首屏：等页面把数据灌好（主区域有内容）再画，最多等 1.2 秒 */
    var k = 0;
    var timer = setInterval(function () {
      var ma = $('mainArea');
      var ready = ma && ma.innerHTML.length > 0;
      if (ready || ++k > 24) { clearInterval(timer); boot(); }
    }, 50);
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', waitPage);
  else waitPage();

  /* 与壳层共享的几个小接口 */
  API.students = function () { return students(); };
  API.render = render;
  API.esc = esc;
  API.ico = ico;
  API.openSheet = openSheet;
  API.closeSheet = closeSheet;
  API.openMenu = openMenu;
  API.setHead = setHead;
  API.setFilter = setFilter;
  API.headBase = headBase;
  API.iconBtn = iconBtn;
  API.headSearch = headSearch;
  API.tint = tint;
  API.weekText = weekText;
  API.today = today;
  API.assets = ASSETS;
  API.state = function () { return { tab: MB.tab, searchOpen: searchOpen, q: searchQ, selMode: MB.selMode, pushed: !!API.pushed }; };
  API.closeSearch = function () { searchOpen = false; searchQ = ''; render(); };
  API.getQ = function () { return searchQ; };
  API.setQ = function (v) { searchQ = v; };
  API.openSearch = function () { searchOpen = true; render(); };
  API.setTab = function (t) { MB.tab = t; render(true); };
  /* 按班级回名单：班级是学号之外第二常用的定位方式，点一下就该看到这一班 */
  API.gotoClass = function (cls) {
    var c = String(cls == null ? '' : cls).trim();
    try {
      S.classFilter = c || 'all';
      S.quickView = 'all';
      S._search = '';
    } catch (e) { console.warn(e); }
    searchOpen = false;
    searchQ = '';
    API._restore = null;
    MB.selMode = false;
    MB.tab = 'students';
    render(true);
  };
  API.openPage = API.openPage;
  /* ==========================================================================
     学生 · 名单
     --------------------------------------------------------------------------
     信息取舍（2.3：去掉姓氏方框，一屏 11 行）：
       行 1：姓名 + 状态标签（挂科 / 关注 / 班委）—— 一眼知道这个人要不要管
       行 2：班级 · 宿舍 —— 查人、下寝室时真正会用的两个坐标
       右侧：加权平均成绩（大）+ 排名（小）—— 绩点不占位，进详情页看
     为什么去掉方框头像：一个字撑起 36×36，每行白吃 48px 宽，而「姓什么」
     这一行本来就写着。省下的宽度让「班级 · 宿舍」在 320 宽下也能完整显示。
     班级为空时不再静默省略 —— 显式写「班级未填」，让数据缺口看得见。
     学号、电话、专业、性别、民族、生源地……全部收进详情页。
     为什么右侧不是绩点：绩点在校内基本卡在 3.0~4.0 之间，一屏看下去全是 4.00，
     等于没信息；而加权平均成绩的小数位能把人拉开，评奖评优也是按它排。
     ========================================================================== */

  var EMPTY = Object.create(null);
  function flt() { return S.filters || EMPTY; }
  var A = API.assets;

  /* ---------- 顶栏 ---------- */
  MB.headStudents = function () {
    if (searchOpen) {
      headSearch('搜索姓名 / 学号 / 电话', function (v) {
        searchQ = v;
        S._search = v;                      // 与页面共用搜索词，切视图不丢
      });
      setFilter('');
      return;
    }
    var title;
    if (S.classFilter !== 'all') title = S.classFilter;
    else {
      var pv = (PRESETS || []).filter(function (p) { return p.id === S.quickView; })[0];
      title = pv && pv.id !== 'all' ? pv.label : '全部学生';
    }
    var bits = [];
    var wn = weekText();
    if (wn) bits.push(esc(wn));
    bits.push(students().length + ' 人');
    var b = batch();
    if (b) bits.push(esc(b.name || '未命名批次'));
    setHead(headBase(title, bits.join('<em style="font-style:normal;color:var(--m-t4);margin:0 5px">·</em>'),
      iconBtn('open-search', 'search', '搜索') + iconBtn('students-more', 'more', '更多')));
    MB.filterLine();
  };

  /* ---------- 筛选条（一行，横滑；右侧固定「筛选」） ---------- */
  MB.filterLine = function () {
    if (searchOpen) { setFilter(''); return; }
    var chips = [];
    if ((S.batches || []).length > 1) {
      chips.push({ id: 'batch', label: '批次：' + (batch() ? batch().name : '—'), on: true });
    }
    chips.push({
      id: 'class',
      label: S.classFilter === 'all' ? '全部班级' : S.classFilter,
      on: S.classFilter !== 'all'
    });
    var pv = (PRESETS || []).filter(function (p) { return p.id === S.quickView; })[0];
    if (pv && pv.id !== 'all') chips.push({ id: 'preset', label: pv.label, on: true });

    Object.keys(flt()).forEach(function (k) {
      filterValues(k).forEach(function (v) {
        var lab;
        if (v === '__EMPTY__') lab = '未填写';
        else if (k === '宿舍') lab = (window.dormDisplayName ? dormDisplayName(v) : v);
        else if (k === '关注标签') lab = (window.tagLabelOf ? tagLabelOf(v) : v);
        else lab = v;
        chips.push({
          id: 'f:' + k + ':' + v,
          label: (k === '关注标签' ? '' : k + '：') + lab,
          on: true, k: k, v: v
        });
      });
    });
    if (S._search) chips.push({ id: 'q', label: '“' + S._search + '”', on: true });

    var stack = (function () { try { return sortStack(); } catch (e) { return []; } })();
    if (stack.length) chips.push({ id: 'sort', label: '排序：' + (window.sortLabel ? sortLabel() : ''), on: false });

    var activeN = 0;
    if (S.classFilter !== 'all') activeN++;
    if (pv && pv.id !== 'all') activeN++;
    Object.keys(flt()).forEach(function (k) { activeN += filterValues(k).length; });
    if (S._search) activeN++;

    setFilter('<div class="mb-filterline">' +
      '<div class="mb-chips">' + chips.map(function (c) {
        return '<button class="mb-chip' + (c.on ? ' on' : '') + '" data-act="chip" data-chip="' + esc(c.id) + '">' +
          '<span>' + esc(c.label) + '</span>' +
          (c.on ? '<span class="x">' + ico('close', 11, 2.4) + '</span>' : '') + '</button>';
      }).join('') + '</div>' +
      '<button class="mb-fbtn' + (activeN ? ' on' : '') + '" data-act="open-filter">' +
      ico('filter', 15) + '筛选' + (activeN ? '<span class="n">' + activeN + '</span>' : '') + '</button>' +
      '<button class="mb-fbtn' + (stack.length ? ' on' : '') + '" data-act="open-sort" aria-label="排序">' +
      ico('sort', 15) + '</button>' +
      '</div>');
  };

  /* ---------- 主视图 ---------- */
  MB.viewStudents = function () {
    var all = students();
    if (!(S.batches || []).length) return emptyNoData();

    var list = (function () { try { return viewList(); } catch (e) { return all; } })();
    var h = '';

    var focusN = countBy(function (s) { try { return hasFocus(s); } catch (e) { return false; } });
    var failN = countBy(function (s) {
      try { var g = gradeOf(s); return !!g && gNum(g, '不及格门数') > 0; } catch (e) { return false; }
    });
    var remarkN = countBy(function (s) { return !!s['备注（保密）']; });

    /* 搜索时把概览条收起来：一屏就那么高，找人优先 */
    /* 3 格：总数在顶栏副标题里已经写了，没必要再占一格 */
    if (!searchOpen) h += '<div class="mb-stats">' +
      statCell('focus', focusN, '重点关注', S.quickView === 'focus', focusN > 0) +
      statCell('fail', failN, '有挂科', S.quickView === 'fail', failN > 0) +
      statCell('hasremark', remarkN, '有备注', S.quickView === 'hasremark') +
      '</div>';

    /* 数据体检：班级是分组的依据，也是「这个人在哪」的唯一线索。
       缺了就明说缺多少，并给一条能照着做的补法 —— 比让人自己对着一屏宿舍号猜强。 */
    var missCls = countBy(function (s) { return !str(s['班级']); });
    var missSid = countBy(function (s) { return !str(s['学号']); });
    if ((missCls || missSid) && !searchOpen) {
      var w = [];
      if (missCls) w.push(missCls + ' 人没填班级');
      if (missSid) w.push(missSid + ' 人没填学号');
      h += '<button class="mb-warn" data-act="health">' +
        ico('info', 15) + '<span>' + w.join(' · ') + '</span>' +
        '<span class="go">怎么补' + ico('chev', 14) + '</span></button>';
    }

    if (!all.length) return h + emptyNoData();

    if (!list.length) {
      return h + '<div class="mb-empty"><div class="ic">' + ico('search', 26) + '</div>' +
        '<h3>没有符合条件的学生</h3><p>当前筛选太窄，或者这批数据里确实没有符合的人。</p>' +
        '<div class="acts"><button class="mb-btn ghost" data-act="clear-filters">清除筛选</button>' +
        '<button class="mb-btn" data-act="open-search">按姓名搜索</button></div></div>';
    }

    var stacked = (function () { try { return sortStack().length > 0; } catch (e) { return false; } })();
    var grouped = S.classFilter === 'all' && (!S.quickView || S.quickView === 'all') && !S._search && !stacked;

    if (grouped) {
      var order = [], map = Object.create(null);
      list.forEach(function (s) {
        var c = str(s['班级']) || '未填班级';
        if (!map[c]) { map[c] = []; order.push(c); }
        map[c].push(s);
      });
      try {
        var named = order.filter(function (c) { return c !== '未填班级'; });
        var oc = orderClasses(named);
        if (oc && oc.length) order = oc.concat(order.filter(function (c) { return c === '未填班级'; }));
      } catch (e) { console.warn(e); }
      h += order.map(function (c) {
        var rows = map[c];
        return '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">' + esc(c) + '</span>' +
          '<span class="mb-sec-n">' + rows.length + ' 人</span>' +
          '<span class="mb-sec-a" data-act="pick-class" data-cls="' + esc(c) + '">只看这个班</span></div>' +
          '<div class="mb-list">' + rows.map(function (x) { return rowHtml(x, true); }).join('') + '</div></div>';
      }).join('');
    } else {
      h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">' +
        (S._search ? '搜索结果' : '筛选结果') + '</span><span class="mb-sec-n">' + list.length + ' 人</span>' +
        (filteredOrSorted() ? '<span class="mb-sec-a" data-act="clear-filters">清除条件</span>' : '') +
        '</div><div class="mb-list">' + list.map(rowHtml).join('') + '</div></div>';
    }

    if (MB.selMode) {
      var selN = Object.keys(MB.sel).length;
      h += '<div class="mb-selbar"><span class="t">已选 ' + selN + ' 人</span>' +
        '<button class="mb-btn sm ghost" data-act="sel-all">全选</button>' +
        '<button class="mb-btn sm danger" data-act="sel-del"' + (selN ? '' : ' disabled') + '>删除</button></div>';
    }
    return h;
  };

  function statCell(view, n, label, on, alert) {
    return '<button class="mb-stat' + (on ? ' on' : '') + (alert && !on ? ' alert' : '') +
      '" data-act="stat" data-view="' + view + '"><b>' + n + '</b><i>' + label + '</i></button>';
  }
  function countBy(fn) {
    var n = 0;
    students().forEach(function (s) { if (fn(s)) n++; });
    return n;
  }
  function activeFilterCount() {
    var n = 0;
    Object.keys(flt()).forEach(function (k) { n += filterValues(k).length; });
    return n;
  }
  function filteredOrSorted() {
    if (S.classFilter !== 'all' || S._search || activeFilterCount()) return true;
    try { return sortStack().length > 0; } catch (e) { return false; }
  }

  /* ---------- 一行学生 ---------- */
  /* 右侧只放「加权平均成绩 + 排名」。绩点在看板上才有意义（它就是 3.0~4.0 的
     粗刻度），一屏几百行全是 4.00 只会把真正要看的成绩挤掉。 */
  function scoreOf(s, g) {
    if (!g) return NaN;
    var v = g['加权平均成绩'];
    if (v === '' || v == null) v = g['平均分'];
    var n = Number(v);
    return isNaN(n) ? NaN : n;
  }
  /* 原值：导入表里写几位就显示几位。
     原来这里做 Math.round(x*10)/10 舍成一位，97.49 变 97.5、96.42 变 96.4 ——
     评奖评优卡在 0.05 分上的时候，界面把差别抹平了，等于没法核对。
     排序仍用 scoreOf 的数值，只改显示。 */
  function scoreText(s, g) {
    if (!g) return '';
    var v = g['加权平均成绩'];
    if (v === '' || v == null) v = g['平均分'];
    if (v === '' || v == null) return '';
    return String(v).trim();
  }
  function rankOf(s, g) {
    var cands = [g && g['排名'], s['专业排名'], s['年级排名']];
    for (var i = 0; i < cands.length; i++) {
      var n = Number(cands[i]);
      if (cands[i] !== '' && cands[i] != null && !isNaN(n) && n > 0) return n;
    }
    return 0;
  }
  API.scoreOf = scoreOf;
  API.scoreText = scoreText;
  API.rankOf = rankOf;

  function rowHtml(s, noClass) {
    var id = str(s['学号']);
    var nm = (function () { try { return studentName(s) || '未填姓名'; } catch (e) { return '未填姓名'; } })();
    var cls = str(s['班级']);
    var dorm = '';
    try { dorm = dormKey(s) || ''; } catch (e) { console.warn(e); }
    var g = null;
    try { g = gradeOf(s); } catch (e) { console.warn(e); }

    var badge = '';
    var fail = 0;
    try { fail = g ? (gNum(g, '不及格门数') || 0) : 0; } catch (e) { console.warn(e); }
    if (fail > 0) badge = '<span class="mb-badge red">挂 ' + fail + '</span>';
    else if (str(s['班委'])) badge = '<span class="mb-badge acc">' + esc(str(s['班委'])) + '</span>';
    else {
      var focus = false;
      try { focus = hasFocus(s); } catch (e) { console.warn(e); }
      if (focus) badge = '<span class="mb-badge amber">关注</span>';
    }

    /* 班级一直写。原来按班级分组时行里只写宿舍（靠组标题省字数），
       但组标题一滚就没了，翻到中间根本不知道这个人在哪个班。
       缺字段就明写「班级未填」—— 静默省略会让人以为是界面丢了数据。 */
    var parts = [];
    parts.push(cls ? esc(cls) : '<span class="mb-miss">班级未填</span>');
    if (dorm) parts.push(esc(dorm));
    var meta = parts.join('<em>·</em>');

    var score = scoreText(s, g);
    var rank = rankOf(s, g);
    var right = score
      ? '<div class="mb-grade"><b>' + esc(score) + '</b>' +
        (rank ? '<i>第 ' + rank + ' 名</i>' : '') + '</div>'
      : '<div class="mb-grade"><b class="ph">—</b></div>';

    var selOn = MB.selMode && MB.sel[keyOf(s)];
    return '<div class="mb-row" data-act="student" data-id="' + esc(id) + '"' +
      ' data-i="' + ALL.indexOf(s) + '">' +
      (MB.selMode ? '<span class="mb-check' + (selOn ? ' on' : '') + '">' + ico('check', 14, 2.6) + '</span>' : '') +
      '<div class="mb-main"><div class="mb-name"><span>' + esc(nm) + '</span>' + badge + '</div>' +
      '<div class="mb-meta">' + meta + '</div></div>' +
      right + '</div>';
  }

  function emptyNoData() {
    return '<div class="mb-empty"><div class="ic">' + ico('students', 26) + '</div>' +
      '<h3>还没有学生数据</h3>' +
      '<p>导入一份 Excel 名册就能开始用。数据只存在这台手机里，全程不联网。</p>' +
      '<div class="acts"><button class="mb-btn pri" data-act="import">导入学生数据</button>' +
      '<button class="mb-btn ghost" data-act="page" data-page="guide">导入指引</button></div></div>';
  }
  MB.emptyNoData = emptyNoData;

  /* ---------- 动作 ---------- */
  A['open-search'] = function () { searchOpen = true; render(); };
  A['search-close'] = function () { searchOpen = false; searchQ = ''; S._search = ''; render(); };
  A['search-clear'] = function () {
    searchQ = ''; S._search = ''; render();
    var i = $('mbSearchInput');
    if (i) { i.value = ''; i.focus(); }
  };

  A['chip'] = function (el) {
    var id = el.getAttribute('data-chip');
    if (id === 'sort') { openSortSheet(); return; }
    if (id === 'batch') { openBatchSheet(); return; }
    if (id === 'class') { openClassSheet(); return; }
    if (id === 'preset') { S.quickView = 'all'; refreshList(); return; }
    if (id === 'q') { S._search = ''; searchQ = ''; refreshList(); return; }
    if (id.indexOf('f:') === 0) {
      var p = id.split(':');
      var k = p[1], v = p.slice(2).join(':');
      var cur = filterValues(k).filter(function (x) { return x !== v; });
      if (cur.length) S.filters[k] = cur; else delete S.filters[k];
      refreshList();
    }
  };

  A['stat'] = function (el) {
    var v = el.getAttribute('data-view');
    if (v === 'all') { S.quickView = 'all'; S.classFilter = 'all'; refreshList(); return; }
    S.quickView = (S.quickView === v) ? 'all' : v;
    refreshList();
  };

  A['pick-class'] = function (el) {
    var c = el.getAttribute('data-cls');
    S.classFilter = (c === '__all__') ? 'all' : c;
    S.view = 'list';
    refreshList();
  };

  A['clear-filters'] = function () {
    try { clearFilters(); } catch (e) {
      S.filters = Object.create(null); S.quickView = 'all'; S.classFilter = 'all'; S._search = '';
      refreshList();
    }
    searchQ = '';
  };

  A['health'] = function () {
    var missCls = countBy(function (s) { return !str(s['班级']); });
    var missSid = countBy(function (s) { return !str(s['学号']); });
    var missDorm = countBy(function (s) { return !str(s['宿舍']); });
    var missTel = countBy(function (s) { return !str(s['联系电话']); });
    var total = students().length;
    openSheet({
      title: '数据体检',
      body: '<div class="mb-fg"><div class="mb-fg-t">这批数据里的空字段</div>' +
        '<div class="mb-kv"><span>缺学号</span><b>' + missSid + ' / ' + total + '</b></div>' +
        '<div class="mb-kv"><span>缺班级</span><b>' + missCls + ' / ' + total + '</b></div>' +
        '<div class="mb-kv"><span>缺宿舍</span><b>' + missDorm + ' / ' + total + '</b></div>' +
        '<div class="mb-kv"><span>缺联系电话</span><b>' + missTel + ' / ' + total + '</b></div>' +
        '</div>' +
        '<div class="mb-note" style="margin-top:12px;line-height:1.75">' +
        '这些字段都不是手机上填的，它们来自导入的那张表。缺得多，通常是：<br>' +
        '① 导出时没勾这一列；<br>' +
        '② 表头叫法不同（如「行政班」「班级名称」「学生学号」），没被识别；<br>' +
        '③ 单元格里其实是空格（全角空格最容易看走眼）。<br>' +
        '在电脑上重新导一份完整的学籍表，再扫码同步一次即可。<br>' +
        '缺学号不影响点开详情和加待办，但分享、导出时会缺这一项。</div>',
      footer: '<button class="mb-btn ghost" data-hg="1">看导入指引</button>' +
        '<button class="mb-btn pri" data-hc="1">知道了</button>'
    }).addEventListener('click', function (e) {
      if (e.target.closest('[data-hg]')) { closeSheet(); API.openPage('guide'); return; }
      if (e.target.closest('[data-hc]')) closeSheet();
    });
  };
  A['open-filter'] = function () { openFilterSheet(); };
  A['open-sort'] = function () { openSortSheet(); };
  A['import'] = function () { try { openImport(); } catch (e) { toast('暂时打不开导入'); } };
  A['page'] = function (el) { API.openPage(el.getAttribute('data-page')); };

  A['student'] = function (el) {
    var id = el.getAttribute('data-id');
    var idx = parseInt(el.getAttribute('data-i'), 10);
    if (MB.selMode) { toggleSel(idx); return; }
    /* 手机上走自己的一页，不再把桌面的宽弹窗塞进来（那个在 320 宽下会横向溢出） */
    if (typeof API.openStudentAt === 'function') { API.openStudentAt(idx, id); return; }
    if (typeof API.openStudent === 'function') { API.openStudent(id); return; }
    try { openDetail(id); } catch (e) { toast('打不开这名学生的详情'); }
  };

  A['students-more'] = function () {
    openMenu('更多操作', [
      { icon: 'chart', label: '数据总览', sub: '图表', onClick: function () { API.openPage('dashboard'); } },
      { icon: 'check', label: MB.selMode ? '退出多选' : '多选学生', onClick: toggleSelMode },
      { icon: 'sort', label: '排序方式', onClick: openSortSheet },
      { icon: 'upload', label: '导入数据', onClick: function () { A['import'](); } },
      { icon: 'download', label: '导出名单', sub: 'Excel', onClick: function () { try { exportStudentsExcel(); } catch (e) { toast('导出失败'); } } },
      { icon: 'batch', label: '批次管理', onClick: function () { try { openBatchManager(); } catch (e) { toast('暂时打不开'); } } },
      { icon: 'scan', label: '扫码同步', sub: '扫电脑上的二维码', onClick: function () { if (window.__MBAnd && window.__MBAnd.open) window.__MBAnd.open('scan'); else { var b = document.getElementById('__scan_top'); if (b) b.click(); } } },
      { icon: 'shield', label: '备份与恢复', sub: '换手机前先做', onClick: function () { try { openBackupRestore(); } catch (e) { toast('暂时打不开'); } } },
      { icon: 'grid', label: '系统设置', sub: '提醒 / 权限 / 外观', onClick: function () { API.openPage('settings'); } },
      { icon: 'info', label: '使用指引', onClick: function () { API.openPage('guide'); } }
    ]);
  };

  function refreshList() {
    S.view = 'list';
    try { renderSidebar(); } catch (e) { console.warn(e); }
    render(true);
  }
  MB.refreshList = refreshList;

  /* ---------- 多选 ---------- */
  function toggleSelMode() {
    MB.selMode = !MB.selMode;
    MB.sel = Object.create(null);
    render(true);
  }
  function toggleSel(idx) {
    var s = (idx >= 0 && idx < ALL.length) ? ALL[idx] : null;
    if (!s) return;
    var k = keyOf(s);
    if (MB.sel[k]) delete MB.sel[k]; else MB.sel[k] = true;
    render();
  }
  A['sel-all'] = function () {
    var list = (function () { try { return viewList(); } catch (e) { return []; } })();
    ALL = students();
    var allOn = list.length > 0 && list.every(function (s) { return MB.sel[keyOf(s)]; });
    MB.sel = Object.create(null);
    if (!allOn) list.forEach(function (s) { MB.sel[keyOf(s)] = true; });
    render();
  };
  A['sel-del'] = function () {
    var keys = Object.keys(MB.sel);
    if (!keys.length) { toast('先选人'); return; }
    var arr = students();
    try { selRows.clear(); } catch (e) { console.warn(e); }
    keys.forEach(function (k) {
      var s = null;
      if (k.charAt(0) === 'i') {
        s = arr[parseInt(k.slice(1), 10)] || null;
      } else {
        var sid = k.slice(1);
        s = arr.filter(function (x) {
          return String(x['学号'] == null ? '' : x['学号']).trim() === sid;
        })[0] || null;
      }
      if (s) selRows.add(s);
    });
    try { deleteSelected(); } catch (e) { toast('删除失败'); }
    MB.selMode = false;
    MB.sel = Object.create(null);
  };

  /* ---------- 弹层：班级 ---------- */
  function openClassSheet() {
    var classes = [], cnt = Object.create(null);
    students().forEach(function (s) {
      var c = str(s['班级']);
      if (!c) return;
      if (!cnt[c]) { cnt[c] = 0; classes.push(c); }
      cnt[c]++;
    });
    try { classes = orderClasses(classes); } catch (e) { console.warn(e); }
    var body = '<div class="mb-fg"><div class="mb-fwrap">' +
      '<button class="mb-opt' + (S.classFilter === 'all' ? ' on' : '') + '" data-cls="__all__">全部班级 · ' + students().length + '</button>' +
      classes.map(function (c) {
        return '<button class="mb-opt' + (S.classFilter === c ? ' on' : '') + '" data-cls="' + esc(c) + '">' +
          esc(c) + ' · ' + cnt[c] + '</button>';
      }).join('') + '</div></div>';
    var sh = openSheet({ title: '选择班级', body: body });
    sh.addEventListener('click', function (e) {
      var b = e.target.closest('[data-cls]');
      if (!b) return;
      var c = b.getAttribute('data-cls');
      S.classFilter = (c === '__all__') ? 'all' : c;
      closeSheet();
      refreshList();
    });
  }

  /* ---------- 弹层：批次 ---------- */
  function openBatchSheet() {
    var body = (S.batches || []).map(function (b) {
      var on = b.id === S.activeBatchId;
      return '<div class="mb-act" data-b="' + esc(b.id) + '">' +
        '<span class="ic">' + ico('batch', 19) + '</span>' +
        '<span style="flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">' + esc(b.name) + '</span>' +
        '<span class="sub">' + ((b.students || []).length) + ' 人' + (on ? ' · 当前' : '') + '</span>' +
        (on ? '<span style="color:var(--m-acc);display:flex">' + ico('check', 18, 2.4) + '</span>' : '') +
        '</div>';
    }).join('');
    var sh = openSheet({
      title: '切换批次',
      body: body,
      footer: '<button class="mb-btn ghost" data-bm="1">管理批次</button>' +
        '<button class="mb-btn pri" data-bi="1">导入新数据</button>'
    });
    sh.addEventListener('click', function (e) {
      if (e.target.closest('[data-bm]')) { closeSheet(); try { openBatchManager(); } catch (err) { toast('暂时打不开'); } return; }
      if (e.target.closest('[data-bi]')) { closeSheet(); A['import'](); return; }
      var row = e.target.closest('[data-b]');
      if (!row) return;
      var id = row.getAttribute('data-b');
      closeSheet();
      try { switchBatch(id); } catch (err) { console.warn(err); }
      render(true);
    });
  }

  /* ---------- 弹层：筛选 ---------- */
  var FILTER_FIELDS = [
    { k: '性别', label: '性别', fixed: ['男', '女'] },
    { k: '政治面貌', label: '政治面貌', from: '政治面貌', empty: true },
    { k: '宿舍', label: '宿舍', dorm: true },
    { k: '关注标签', label: '关注标签', tags: true }
  ];

  function filterSheetBody() {
    return FILTER_FIELDS.map(function (f) {
      var vals = [];
      if (f.fixed) {
        vals = f.fixed.map(function (v) { return { v: v, t: v }; });
      } else if (f.dorm) {
        vals = (function () { try { return dormKeyOptions(); } catch (e) { return []; } })().map(function (v) {
          return { v: v, t: (window.dormDisplayName ? dormDisplayName(v) : v) };
        });
        /* 房间动辄八九十间，全铺成 chip 会把「筛选」撑成一份通讯录。
           只留已选中的 + 前 8 间，其余走「更多房间」里的搜索选择。 */
        var picked = filterValues(f.k);
        var shown = vals.filter(function (o) { return picked.indexOf(o.v) >= 0; });
        vals.forEach(function (o) { if (shown.length < 14 && shown.indexOf(o) < 0) shown.push(o); });
        if (vals.length > shown.length) {
          return '<div class="mb-fg"><div class="mb-fg-t">' + esc(f.label) + '</div><div class="mb-fwrap">' +
            shown.map(function (o) {
              var on = picked.indexOf(o.v) >= 0;
              return '<button class="mb-opt' + (on ? ' on' : '') + '" data-fk="' + esc(f.k) + '" data-fv="' + esc(o.v) + '">' +
                (on ? ico('check', 13, 2.6) : '') + '<span>' + esc(o.t) + '</span></button>';
            }).join('') +
            '<button class="mb-opt" data-dormpick="1" style="color:var(--m-acc)">更多房间（' + vals.length + '）</button>' +
            '</div></div>';
        }
      } else if (f.tags) {
        vals = (function () { try { return focusTags(); } catch (e) { return []; } })().map(function (t) {
          return { v: t.emoji, t: t.emoji + ' ' + t.label };
        });
      } else {
        var seen = Object.create(null);
        students().forEach(function (s) {
          var v = str(s[f.from]);
          if (v && !seen[v]) { seen[v] = 1; vals.push({ v: v, t: v }); }
        });
        vals.sort(function (a, b) { return a.t.localeCompare(b.t, 'zh'); });
        if (f.empty) vals.push({ v: '__EMPTY__', t: '未填写' });
      }
      if (!vals.length) return '';
      var cur = filterValues(f.k);
      return '<div class="mb-fg"><div class="mb-fg-t">' + esc(f.label) + '</div><div class="mb-fwrap">' +
        vals.map(function (o) {
          var on = cur.indexOf(o.v) >= 0;
          return '<button class="mb-opt' + (on ? ' on' : '') + '" data-fk="' + esc(f.k) + '" data-fv="' + esc(o.v) + '">' +
            (on ? ico('check', 13, 2.6) : '') + '<span>' + esc(o.t) + '</span></button>';
        }).join('') + '</div></div>';
    }).join('');
  }

  function openFilterSheet() {
    var sh = openSheet({
      title: '筛选学生',
      body: '<div id="mbFilterBody">' + filterSheetBody() + '</div>',
      footer: '<button class="mb-btn ghost" data-fc="1">清除全部</button>' +
        '<button class="mb-btn pri" data-fo="1">查看结果</button>'
    });
    sh.addEventListener('click', function (e) {
      if (e.target.closest('[data-fc]')) {
        S.filters = Object.create(null); S.quickView = 'all'; S.classFilter = 'all'; S._search = ''; searchQ = '';
        var box = $('mbFilterBody');
        if (box) box.innerHTML = filterSheetBody();
        refreshList();
        return;
      }
      if (e.target.closest('[data-fo]')) { closeSheet(); refreshList(); return; }
      if (e.target.closest('[data-dormpick]')) { openDormPicker(); return; }
      var b = e.target.closest('[data-fk]');
      if (!b) return;
      var k = b.getAttribute('data-fk'), v = b.getAttribute('data-fv');
      var cur = filterValues(k);
      var i = cur.indexOf(v);
      if (i >= 0) cur.splice(i, 1); else cur.push(v);
      if (cur.length) S.filters[k] = cur; else delete S.filters[k];
      var box2 = $('mbFilterBody');
      if (box2) box2.innerHTML = filterSheetBody();
      refreshList();
    });
  }

  /* 房间太多，单独一页带搜索地选 */
  function openDormPicker() {
    var all = [];
    try { all = dormKeyOptions(); } catch (e) { console.warn(e); }
    function rows(q) {
      var picked = filterValues('宿舍');
      var list = all.filter(function (v) {
        if (!q) return true;
        var t = (window.dormDisplayName ? dormDisplayName(v) : v);
        return String(t + v).toLowerCase().indexOf(q) >= 0;
      });
      if (!list.length) return '<div class="mb-act" style="color:var(--m-t3)">没有匹配的房间</div>';
      return '<div class="mb-fg"><div class="mb-fwrap">' + list.map(function (v) {
        var on = picked.indexOf(v) >= 0;
        return '<button class="mb-opt' + (on ? ' on' : '') + '" data-dv="' + esc(v) + '">' +
          (on ? ico('check', 13, 2.6) : '') + '<span>' + esc(window.dormDisplayName ? dormDisplayName(v) : v) + '</span></button>';
      }).join('') + '</div></div>';
    }
    var sh = openSheet({
      title: '选择宿舍',
      body: '<div style="padding:6px 16px 8px"><input id="mbDormQ" placeholder="搜索楼栋 / 房间号" ' +
        'style="width:100%;height:40px;border-radius:12px;border:1px solid var(--m-line);background:var(--m-surface-2);' +
        'padding:0 12px;font-size:15px;color:var(--m-t1);font-family:inherit;outline:none"></div>' +
        '<div id="mbDormList">' + rows('') + '</div>',
      footer: '<button class="mb-btn pri" data-dok="1">完成</button>'
    });
    sh.addEventListener('input', function (e) {
      if (e.target.id !== 'mbDormQ') return;
      var box = $('mbDormList');
      if (box) box.innerHTML = rows(String(e.target.value || '').trim().toLowerCase());
    });
    sh.addEventListener('click', function (e) {
      if (e.target.closest('[data-dok]')) { closeSheet(); openFilterSheet(); return; }
      var b = e.target.closest('[data-dv]');
      if (!b) return;
      var v = b.getAttribute('data-dv');
      var cur = filterValues('宿舍');
      var i = cur.indexOf(v);
      if (i >= 0) cur.splice(i, 1); else cur.push(v);
      if (cur.length) S.filters['宿舍'] = cur; else delete S.filters['宿舍'];
      refreshList();
      var box = $('mbDormList');
      var q = $('mbDormQ');
      if (box) box.innerHTML = rows(String((q && q.value) || '').trim().toLowerCase());
      if (b) b.classList.toggle('on');
    });
  }

  /* ---------- 弹层：排序 ---------- */
  function openSortSheet() {
    var cur = (function () { try { return sortStack()[0] || null; } catch (e) { return null; } })();
    var opts = [
      { k: '', label: '导入顺序' },
      { k: '姓名', label: '姓名' },
      { k: '班级', label: '班级' },
      { k: '宿舍', label: '宿舍' },
      { k: '成绩', label: '加权平均成绩' }
    ];
    var body = '<div class="mb-fg"><div class="mb-fwrap" style="flex-direction:column;gap:0">' +
      opts.map(function (o) {
        var on = (!cur && !o.k) || (cur && cur.key === o.k);
        var arrow = '';
        if (on && o.k) arrow = '<span class="sub" style="color:var(--m-acc);font-weight:600">' + (cur.dir === 'asc' ? '升序 ↑' : '降序 ↓') + '</span>';
        return '<div class="mb-act" data-sort="' + esc(o.k) + '" style="' + (on ? 'color:var(--m-acc)' : '') + '">' +
          '<span style="flex:1">' + esc(o.label) + '</span>' + arrow +
          (on ? '<span style="color:var(--m-acc);display:flex;margin-left:10px">' + ico('check', 18, 2.4) + '</span>' : '') + '</div>';
      }).join('') + '</div></div>';
    var sh = openSheet({ title: '排序', body: body });
    sh.addEventListener('click', function (e) {
      var row = e.target.closest('[data-sort]');
      if (!row) return;
      var k = row.getAttribute('data-sort');
      var cur2 = (function () { try { return sortStack()[0] || null; } catch (err) { return null; } })();
      if (!k) {
        try { clearSort(); } catch (err) { S.sort = { stack: [] }; }
        closeSheet();
        refreshList();
        return;
      }
      var dir;
      if (cur2 && cur2.key === k) dir = (cur2.dir === 'asc' ? 'desc' : 'asc');
      else dir = (k === '成绩' ? 'desc' : 'asc');
      S.sort = { stack: [{ key: k, dir: dir }], key: k, dir: dir };
      try { sortSync(); } catch (err) { console.warn(err); }
      closeSheet();
      refreshList();
    });
  }
  /* ==========================================================================
     日程
     --------------------------------------------------------------------------
     辅导员看日程只要三件事：今天有没有事、这周哪天最挤、明天要准备什么。
     所以顶部是「一周日期条」（点哪天看哪天），下面按 待办 → 课程 排，
     加待办就在原地输入、回车即存，不弹窗、不换页。
     ========================================================================== */

  var DAY_CN = ['日', '一', '二', '三', '四', '五', '六'];
  var selDay = (function () { var d = new Date(); return ymdOf(d); })();

  function ymdOf(d) {
    var m = d.getMonth() + 1, dd = d.getDate();
    return d.getFullYear() + '-' + (m < 10 ? '0' + m : m) + '-' + (dd < 10 ? '0' + dd : dd);
  }
  function parseYmd(ds) {
    var p = String(ds || '').split('-');
    if (p.length !== 3) return new Date();
    return new Date(+p[0], +p[1] - 1, +p[2]);
  }
  function weekDays() {
    var base = parseYmd(selDay);
    var wd = (base.getDay() + 6) % 7;              // 周一 = 0
    var mon = new Date(base.getFullYear(), base.getMonth(), base.getDate() - wd);
    var out = [];
    for (var i = 0; i < 7; i++) {
      out.push(new Date(mon.getFullYear(), mon.getMonth(), mon.getDate() + i));
    }
    return out;
  }

  /* 周次写在标题下面。桌面端侧栏一直有「第 N 周」，手机端以前只在
     「我的 → 工具 → 系统设置」里能看到，查个周次得点四层 —— 挪到这一行。 */
  MB.headSchedule = function () {
    var ds = selDay;
    var n = 0;
    try { n = todosOfDate(ds).filter(function (t) { return !t.done; }).length; } catch (e) { console.warn(e); }
    var d = parseYmd(ds);
    var isToday = ds === ymdOf(new Date());
    var wk = '';
    try { wk = weekText() || ''; } catch (e) { console.warn(e); }
    /* 用普通文本 + 空格，不用 <span> 包「·」—— 12px 灰字里那个点会被
       行内盒挤成一根竖线，看着像打字打错了。 */
    var parts = [];
    if (wk) parts.push(wk);
    parts.push(isToday ? '今天 周' + DAY_CN[d.getDay()] : (d.getMonth() + 1) + '月' + d.getDate() + '日 周' + DAY_CN[d.getDay()]);
    parts.push(n ? n + ' 件要做' : '没有待办');
    var sub = esc(parts.join(' · '));
    /* 校历 / 课表是「现在第几周」的参照物，和日期条是同一件事，放顶栏比塞进
       底部的按钮近得多（原来要滑到「待办」空状态下面才看得见）。 */
    setHead(headBase('日程', sub,
      iconBtn('open-cal', 'calendar', '校历与课表') + iconBtn('schedule-more', 'more', '更多')));
  };

  MB.viewSchedule = function () {
    var days = weekDays();
    var todayStr = ymdOf(new Date());
    var h = '<div class="mb-days">' + days.map(function (d) {
      var ds = ymdOf(d);
      var todos = [];
      try { todos = todosOfDate(ds); } catch (e) { console.warn(e); }
      var left = todos.filter(function (t) { return !t.done; }).length;
      return '<button class="mb-day' + (ds === selDay ? ' on' : '') + (ds === todayStr ? ' today' : '') +
        '" data-act="pick-day" data-d="' + ds + '">' +
        '<u>' + DAY_CN[d.getDay()] + '</u><b>' + d.getDate() + '</b>' +
        '<em>' + (left ? left : '') + '</em></button>';
    }).join('') + '</div>';

    /* 校历 / 课表：一屏之内能点到，不用滚到页面最底下 */
    h += '<div class="mb-calbar">' +
      '<button class="mb-calb" data-act="open-cal">' + ico('calendar', 17) + '<b>校历作息</b>' +
      '<small>第几周 · 课堂时间表</small></button>' +
      '<button class="mb-calb" data-act="open-planner">' + ico('doc', 17) + '<b>日历 / 课表</b>' +
      '<small>看整月 · 录课程</small></button>' +
      '</div>';

    /* 待办 */
    var todos = [];
    try { todos = todosOfDate(selDay); } catch (e) { console.warn(e); }
    h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">待办</span>' +
      '<span class="mb-sec-n">' + (todos.length ? todos.length + ' 件' : '') + '</span>' +
      (todos.length ? '<span class="mb-sec-a" data-act="todo-clean">清理已完成</span>' : '') + '</div>';
    if (todos.length) {
      h += '<div class="mb-list">' + todos.map(function (t) {
        return '<div class="mb-todo' + (t.done ? ' done' : '') + '" data-act="todo" data-id="' + esc(t.id) + '">' +
          '<span class="mb-check' + (t.done ? ' on' : '') + '">' + ico('check', 14, 2.6) + '</span>' +
          '<div class="tx"><b>' + esc(t.text) + '</b>' +
          (t.start ? '<small>' + esc(todoTimeLabel(t)) + '</small>' : '') + '</div></div>';
      }).join('') + '</div>';
    } else {
      h += '<div class="mb-empty" style="padding:14px 24px 18px"><div class="ic">' + ico('check', 22) + '</div>' +
        '<h3 style="font-size:14px">这天还没有安排</h3><p>下面输入框直接写，回车就存下来。</p></div>';
    }
    h += '<div class="mb-add"><input id="mbTodoInput" type="text" enterkeyhint="done" placeholder="加一条待办，例如：找 3 班王同学谈一次">' +
      '<button data-act="todo-add" aria-label="添加">' + ico('plus', 20, 2.2) + '</button></div>';
    h += '</div>';

    /* 课程 */
    var wd = (parseYmd(selDay).getDay() + 6) % 7 + 1;   // 1=周一 … 7=周日
    var courses = (S.schedule || []).filter(function (c) { return Number(c.day) === wd; })
      .sort(function (a, b) { return String(a.start || '').localeCompare(String(b.start || '')); });
    if (courses.length) {
      h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">课程</span>' +
        '<span class="mb-sec-n">' + courses.length + ' 节</span>' +
        '<span class="mb-sec-a" data-act="open-planner">课表</span></div>' +
        '<div class="mb-list">' + courses.map(function (c) {
          return '<div class="mb-course"><div class="tm">' + esc(c.start || '') +
            (c.end ? '<br>' + esc(c.end) : '') + '</div><div class="tx"><b>' + esc(c.title || '') + '</b>' +
            (c.loc || c.weeks ? '<small>' + esc([c.loc, c.weeks].filter(Boolean).join(' · ')) + '</small>' : '') +
            '</div></div>';
        }).join('') + '</div></div>';
    }

    /* 没排日期的待办：老数据里很常见，单独兜住，不然会「消失」 */
    var loose = (S.todos || []).filter(function (t) { return !t.date; });
    if (loose.length) {
      h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">还没排日期</span>' +
        '<span class="mb-sec-n">' + loose.length + ' 件</span></div>' +
        '<div class="mb-list">' + loose.slice(0, 8).map(function (t) {
          return '<div class="mb-todo' + (t.done ? ' done' : '') + '" data-act="todo" data-id="' + esc(t.id) + '">' +
            '<span class="mb-check' + (t.done ? ' on' : '') + '">' + ico('check', 14, 2.6) + '</span>' +
            '<div class="tx"><b>' + esc(t.text) + '</b><small>' + esc(t.created || '') + '</small></div></div>';
        }).join('') + '</div></div>';
    }

    return h;
  };

  A['pick-day'] = function (el) { selDay = el.getAttribute('data-d'); render(); };

  A['todo'] = function (el) {
    var id = el.getAttribute('data-id');
    var t = (S.todos || []).filter(function (x) { return x.id === id; })[0];
    if (!t) return;
    t.done = !t.done;
    try { save(); } catch (e) { console.warn(e); }
    render();
  };

  A['todo-add'] = function () {
    var inp = $('mbTodoInput');
    if (!inp) return;
    var text = String(inp.value || '').trim();
    if (!text) { toast('先写点要记的事'); return; }
    S.todos = S.todos || [];
    S.todos.unshift({
      id: (window._libId ? _libId() : 't' + Date.now()),
      text: text, done: false, created: (window.todayStr ? todayStr() : selDay), date: selDay
    });
    try { save(); } catch (e) { console.warn(e); }
    inp.value = '';
    render();
    var i2 = $('mbTodoInput');
    if (i2) i2.focus();
  };

  A['todo-clean'] = function () {
    var done = (S.todos || []).filter(function (t) { return t.date === selDay && t.done; });
    if (!done.length) { toast('这天没有已完成的'); return; }
    askConfirm({
      title: '清理已完成', okText: '清理 ' + done.length + ' 件',
      html: '将把这天 <b>' + done.length + '</b> 件已完成待办移出清单。<br><br>删除后 30 秒内可撤销。',
      onOk: function () {
        try { snapshotForUndo('已清理 ' + done.length + ' 件待办'); } catch (e) { console.warn(e); }
        S.todos = (S.todos || []).filter(function (t) { return !(t.date === selDay && t.done); });
        save();
        render();
      }
    });
  };

  A['open-planner'] = function () { API.openPage('planner'); };
  A['open-cal'] = function () { API.openPage('cal'); };
  A['schedule-more'] = function () {
    openMenu('日程', [
      { icon: 'calendar', label: '日历与课表', onClick: function () { API.openPage('planner'); } },
      { icon: 'calendar', label: '校历作息', onClick: function () { API.openPage('cal'); } },
      { icon: 'info', label: '周次校准', sub: weekText(), onClick: function () { try { openWeekCalibrate(); } catch (e) { toast('暂时打不开'); } } }
    ]);
  };

  /* ==========================================================================
     宿舍
     --------------------------------------------------------------------------
     卡片只回答两个问题：这间住满没有、都有谁。点开看床位，点人进详情。
     ========================================================================== */

  function toast(msg) {
    if (typeof window.__uxToast === 'function') { window.__uxToast(msg); return; }
    try { window.toast && window.toast(msg); } catch (e) {}
  }

  MB.headDorm = function () {
    /* 查人：宿舍页最常见的用法不是「看这栋楼住谁」，而是「我记得他跟谁住，
       帮我找一下那间」。搜索框和学生页共用一套状态（searchOpen/searchQ），
       返回键、取消按钮的行为因此完全一致 —— 不用记两个规矩。 */
    if (searchOpen) {
      headSearch('搜姓名 / 学号 / 房间号', function (v) { searchQ = v; });
      setFilter('');
      return;
    }
    var rooms = [], st = null;
    try { rooms = dormView(); st = dormStats(rooms); } catch (e) { console.warn(e); }
    var sub = '';
    if (st) sub = rooms.length + ' 间<em style="font-style:normal;color:var(--m-t4);margin:0 5px">·</em>' +
      st.people + ' 人<em style="font-style:normal;color:var(--m-t4);margin:0 5px">·</em>空 ' + st.free + ' 位';
    setHead(headBase('宿舍', sub,
      iconBtn('open-search', 'search', '搜索') + iconBtn('dorm-more', 'more', '更多')));
    MB.filterLineDorm();
  };

  MB.filterLineDorm = function () {
    var d = (function () { try { return dormState(); } catch (e) { return { gender: 'all', building: 'all', onlyFree: false }; } })();
    var buildings = [];
    try {
      var seen = Object.create(null);
      dormRooms(S.students).forEach(function (r) {
        if (r.building && !seen[r.building]) { seen[r.building] = 1; buildings.push(r.building); }
      });
      buildings.sort(function (a, b) { return naturalCompare(a, b); });
    } catch (e) { console.warn(e); }

    var chips = '<button class="mb-chip' + (d.building !== 'all' ? ' on' : '') + '" data-act="dorm-building">' +
      '<span>' + (d.building === 'all' ? '全部楼栋' : esc(d.building)) + '</span>' +
      (d.building !== 'all' ? '<span class="x">' + ico('close', 11, 2.4) + '</span>' : '') + '</button>' +
      '<button class="mb-chip' + (d.gender !== 'all' ? ' on' : '') + '" data-act="dorm-gender">' +
      '<span>' + (d.gender === 'all' ? '男生 / 女生' : (d.gender === '男' ? '男生宿舍' : (d.gender === '女' ? '女生宿舍' : '男女混住'))) + '</span>' +
      (d.gender !== 'all' ? '<span class="x">' + ico('close', 11, 2.4) + '</span>' : '') + '</button>';

    setFilter('<div class="mb-filterline"><div class="mb-chips">' + chips + '</div>' +
      '<button class="mb-fbtn' + (d.onlyFree ? ' on' : '') + '" data-act="dorm-free">' +
      ico('filter', 15) + '只看空位</button></div>');
  };

  function naturalCompare(a, b) {
    try { return natCmp(a, b); } catch (e) { return String(a).localeCompare(String(b)); }
  }

  MB.viewDorm = function () {
    var rooms = [], st = null;
    try { rooms = dormView(); st = dormStats(rooms); } catch (e) { console.warn(e); }
    var q = searchOpen ? str(searchQ).toLowerCase() : '';
    if (q) return dormSearchHtml(q, rooms);
    if (!rooms.length) {
      return '<div class="mb-empty"><div class="ic">' + ico('dorm', 26) + '</div>' +
        '<h3>这批数据里没有宿舍信息</h3>' +
        '<p>导入的表里带上「宿舍楼 / 房间号 / 床位号」或「住宿地址」列，这里就会自动按房间排好。</p>' +
        '<div class="acts"><button class="mb-btn ghost" data-act="dorm-cap" >每间按 ' + (S.dormCap || 4) + ' 床算</button></div></div>';
    }
    /* 按楼栋分组：80 间房平铺下去就是一条无尽的灰带，翻三屏就不知道自己在哪栋。
       只有一栋楼时不分组（多一行标题纯属浪费）。 */
    var buildings = [], bmap = Object.create(null);
    rooms.forEach(function (r) {
      var b = r.building || '未填楼栋';
      if (!bmap[b]) { bmap[b] = []; buildings.push(b); }
      bmap[b].push(r);
    });
    buildings.sort(naturalCompare);
    var h = '';
    if (buildings.length > 1) {
      h = buildings.map(function (b) {
        return '<div class="mb-sec"><div class="mb-sec-h">' +
          '<span class="mb-sec-t">' + esc(b) + '</span>' +
          '<span class="mb-sec-n">' + bmap[b].length + ' 间</span>' +
          '<span class="mb-sec-a" data-act="dorm-pick" data-b="' + esc(b) + '">只看这栋</span>' +
          '</div><div class="mb-grid2">' + bmap[b].map(roomCardHtml).join('') + '</div></div>';
      }).join('');
    } else {
      h = '<div class="mb-grid2">' + rooms.map(roomCardHtml).join('') + '</div>';
    }

    if (st && st.unassigned) {
      h += '<div class="mb-sec" id="mbUnassigned"><div class="mb-sec-h"><span class="mb-sec-t">还没分宿舍</span>' +
        '<span class="mb-sec-n">' + st.unassigned.members.length + ' 人</span></div>' +
        '<div class="mb-list">' + st.unassigned.members.slice(0, 12).map(function (s) {
          return '<div class="mb-row" data-act="student" data-id="' + esc(str(s['学号'])) + '"' +
            ' data-i="' + students().indexOf(s) + '">' +
            '<div class="mb-av sm ' + tint(studentName(s)) + '">' + esc((studentName(s) || '?').charAt(0)) + '</div>' +
            '<div class="mb-main"><div class="mb-name"><span>' + esc(studentName(s)) + '</span></div>' +
            '<div class="mb-meta">' + esc([str(s['班级']), '未分配宿舍'].filter(Boolean).join(' · ')) + '</div></div>' +
            '<div class="mb-right"><span class="mb-chev">' + ico('chev', 18) + '</span></div></div>';
        }).join('') + '</div></div>';
    }
    return h;
  };

  function roomCardHtml(r) {
    var beds = [];
    var cap = Math.max(r.cap || 4, r.members.length);
    var all = students();
    for (var i = 0; i < cap; i++) {
      var m = r.members[i];
      /* 床位上的人名可以点：点谁进谁 —— 只有这一处能一眼看到「谁和谁住」，
         不让点反而要绕回名单里搜名字。 */
      if (m) beds.push('<span class="mb-bed" data-act="student" data-i="' + all.indexOf(m) + '">' +
        esc(studentName(m) || '?') + '</span>');
      else beds.push('<span class="mb-bed empty">空</span>');
    }
    var cls = r.over > 0 ? ' over' : (r.free > 0 ? ' free' : '');
    return '<div class="mb-room" data-act="room" data-k="' + esc(r.key) + '">' +
      '<div class="mb-room-h"><span class="mb-room-n">' + esc(roomName(r)) + '</span>' +
      '<span class="mb-room-c' + cls + '">' + r.members.length + '/' + cap + '</span></div>' +
      '<div class="mb-beds">' + beds.join('') + '</div></div>';
  }

  function shortName(s) {
    var n = studentName(s) || '?';
    return n.length >= 3 ? n.slice(-2) : n;
  }
  function roomName(r) {
    var b = r.building || '';
    var n = r.room || '';
    if (b && n) return b + ' ' + n;
    return r.key || '未命名';
  }

  A['dorm-pick'] = function (el) {
    var d = dormState();
    var b = el.getAttribute('data-b') || '';
    d.building = (d.building === b) ? 'all' : b;
    render(true);
  };
  A['dorm-free'] = function () {
    var d = dormState();
    d.onlyFree = !d.onlyFree;
    render(true);
  };
  A['dorm-gender'] = function () {
    var d = dormState();
    var seq = ['all', '男', '女', 'mixed'];
    var i = seq.indexOf(d.gender);
    d.gender = seq[(i + 1) % seq.length];
    render(true);
  };
  A['dorm-building'] = function () {
    var d = dormState();
    var buildings = [];
    var seen = Object.create(null);
    try {
      dormRooms(S.students).forEach(function (r) {
        if (r.building && !seen[r.building]) { seen[r.building] = 1; buildings.push(r.building); }
      });
    } catch (e) { console.warn(e); }
    buildings.sort(function (a, b) { return naturalCompare(a, b); });
    var body = '<div class="mb-fg"><div class="mb-fwrap">' +
      '<button class="mb-opt' + (d.building === 'all' ? ' on' : '') + '" data-b="__all__">全部楼栋</button>' +
      buildings.map(function (b) {
        return '<button class="mb-opt' + (d.building === b ? ' on' : '') + '" data-b="' + esc(b) + '">' + esc(b) + '</button>';
      }).join('') + '</div></div>';
    var sh = openSheet({ title: '选择楼栋', body: body });
    sh.addEventListener('click', function (e) {
      var b = e.target.closest('[data-b]');
      if (!b) return;
      d.building = b.getAttribute('data-b') === '__all__' ? 'all' : b.getAttribute('data-b');
      closeSheet();
      render(true);
    });
  };
  A['dorm-cap'] = function () {
    var body = '<div class="mb-fg"><div class="mb-fwrap">' +
      [2, 4, 6, 8].map(function (n) {
        return '<button class="mb-opt' + ((S.dormCap || 4) === n ? ' on' : '') + '" data-cap="' + n + '">每间 ' + n + ' 床</button>';
      }).join('') + '</div><div style="padding:10px 0 0;font-size:12.5px;color:var(--m-t3);line-height:1.6">数据里没有「容量」这一列，空位是按这个床位数推算的。</div></div>';
    var sh = openSheet({ title: '每间宿舍几床', body: body });
    sh.addEventListener('click', function (e) {
      var b = e.target.closest('[data-cap]');
      if (!b) return;
      S.dormCap = Number(b.getAttribute('data-cap'));
      try { save(); } catch (err) { console.warn(err); }
      closeSheet();
      render(true);
    });
  };
  A['dorm-more'] = function () {
    var un = 0;
    try { un = (dormStats(dormView()).unassigned || { members: [] }).members.length; } catch (e) {}
    openMenu('宿舍', [
      { icon: 'doc', label: '查寝打分表', onClick: function () { API.openPage('dormcheck'); } },
      { icon: 'grid', label: '每间几床', sub: (S.dormCap || 4) + ' 床', onClick: A['dorm-cap'] },
      /* 「回到学生名单」底部页签已经有了，重复摆一份只是占位置。
         这里放一个真正会用到、又不好找的：还没分宿舍的人。 */
      { icon: 'students', label: '还没分宿舍', sub: un ? un + ' 人' : '没有', onClick: function () {
        var el = document.getElementById('mbUnassigned');
        if (el) { try { el.scrollIntoView({ block: 'start', behavior: 'smooth' }); } catch (e) { el.scrollIntoView(); } }
        else toast('所有学生都分好宿舍了');
      } }
    ]);
  };
  /* 一间房的床位表。宿舍页点卡片、学生详情点「查宿舍」都走这里，
     只有一份实现 —— 两个入口不会各写一套、各修各的。 */
  function openRoomSheet(key) {
    var room = null;
    try { room = dormRooms(S.students).filter(function (r) { return r.key === key; })[0]; } catch (e) { console.warn(e); }
    if (!room) { toast('这间宿舍已经不在了，可能刚同步过新数据'); return; }
    var cap = Math.max(room.cap || 4, room.members.length);
    var body = '<div class="mb-fg" style="padding-bottom:0"><div class="mb-fwrap" style="flex-direction:column;gap:0">';
    for (var i = 1; i <= cap; i++) {
      var m = room.members.filter(function (x) { return bedNo(x) === i; })[0] || room.members[i - 1];
      var bedTxt = (i < 10 ? '0' + i : String(i)) + '床';
      if (m) {
        body += '<div class="mb-act" data-act="student" data-id="' + esc(str(m['学号'])) + '"' +
          ' data-i="' + students().indexOf(m) + '">' +
          '<span class="sub" style="margin-left:0;margin-right:10px;width:44px">' + esc(bedTxt) + '</span>' +
          '<span style="flex:1;min-width:0">' + esc(studentName(m)) + '</span>' +
          '<span class="sub">' + esc(str(m['班级'])) + '</span>' +
          '<span class="mb-chev" style="margin-left:6px">' + ico('chev', 16) + '</span></div>';
      } else {
        body += '<div class="mb-act dim" style="opacity:.55"><span class="sub" style="margin-left:0;margin-right:10px;width:44px">' +
          esc(bedTxt) + '</span><span style="flex:1">空床</span></div>';
      }
    }
    body += '</div></div>';
    var sh = openSheet({ title: roomName(room), body: body, footer:
      '<button class="mb-btn ghost" data-act="room-close">关闭</button>' });
    sh.addEventListener('click', function (e) {
      if (e.target.closest('[data-act="room-close"]')) { closeSheet(); return; }
      /* 点床位上的学生：打开详情（详情层会关掉弹层），返回时再把这间房弹回来。
         这一层是「看完 A 回来还能接着看 B」的关键，缺了就得每次从头找。 */
      if (e.target.closest('[data-act="student"]')) {
        API._restore = function () { openRoomSheet(key); };
      }
    });
  }
  API.openRoomSheet = openRoomSheet;

  A['room'] = function (el) { openRoomSheet(el.getAttribute('data-k')); };

  /* 从别处（学生详情）跳到这间房：先切页签、清掉会挡住它的筛选，
     等这一帧画完再弹床位表 —— 顺序反了会出现「弹层在、底下却是别的页」。 */
  API.openRoom = function (key) {
    key = str(key);
    if (!key) { toast('这名学生没有登记宿舍'); return; }
    try { closeSheet(); } catch (e) {}
    try {
      var d = dormState();
      d.gender = 'all'; d.building = 'all'; d.onlyFree = false;
    } catch (e) { console.warn(e); }
    searchOpen = false; searchQ = '';
    MB.selMode = false;
    MB.tab = 'dorm';
    render(true);
    setTimeout(function () {
      try { openRoomSheet(key); } catch (e) { console.warn(e); }
    }, 60);
  };

  /* 宿舍页搜索：房间在前（你多半是在找屋子），人在后（找不着屋子才按人找） */
  function dormSearchHtml(q, rooms) {
    var hitRooms = rooms.filter(function (r) {
      return roomName(r).toLowerCase().indexOf(q) >= 0 ||
        str(r.building).toLowerCase().indexOf(q) >= 0 ||
        str(r.room).toLowerCase().indexOf(q) >= 0;
    });
    var hitPeople = [];
    try {
      hitPeople = students().filter(function (s) {
        var k = [studentName(s), str(s['学号']), str(s['班级']),
          (function () { try { return dormDisplayName(dormKey(s)); } catch (e) { return ''; } })()]
          .join(' ').toLowerCase();
        return k.indexOf(q) >= 0;
      });
    } catch (e) { console.warn(e); }

    if (!hitRooms.length && !hitPeople.length) {
      return '<div class="mb-empty"><div class="ic">' + ico('search', 26) + '</div>' +
        '<h3>没有找到「' + esc(searchQ) + '」</h3>' +
        '<p>可以搜姓名、学号，也可以直接搜「100栋」或「116」。</p></div>';
    }
    var h = '';
    if (hitRooms.length) {
      h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">房间</span>' +
        '<span class="mb-sec-n">' + hitRooms.length + ' 间</span></div>' +
        '<div class="mb-grid2">' + hitRooms.map(roomCardHtml).join('') + '</div></div>';
    }
    if (hitPeople.length) {
      h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">学生</span>' +
        '<span class="mb-sec-n">' + hitPeople.length + ' 人</span></div>' +
        '<div class="mb-list">' + hitPeople.slice(0, 60).map(function (x) { return rowHtml(x); }).join('') + '</div>' +
        (hitPeople.length > 60 ? '<div class="mb-note" style="padding:10px 14px;font-size:12px;color:var(--m-t3)">' +
          '只显示前 60 人，输入更多字缩小范围</div>' : '') +
        '</div>';
    }
    return h;
  }
  /* ==========================================================================
     内容库
     --------------------------------------------------------------------------
     手机上「内容库」只有两种用法：找某个办事入口 / 复制一段模板文字。
     所以默认按分类平铺，点一条直接用系统浏览器打开；模板点开就是一页可复制的正文。
     ========================================================================== */

  var navCat = '';
  /* 版本号：改 build.sh 的 versionName 时同步这里（WebView 拿不到 APK 的版本信息） */
  var APP_VER = '2.4.6';

  MB.headLibrary = function () {
    if (searchOpen) {
      headSearch('搜索网站名称 / 网址 / 模板', function (v) { searchQ = v; });
      setFilter('');
      return;
    }
    var navs = S.navLinks || [], tpls = S.templates || [];
    setHead(headBase('内容库',
      navs.length + ' 个入口<em style="font-style:normal;color:var(--m-t4);margin:0 5px">·</em>' +
      tpls.length + ' 份模板',
      iconBtn('open-search', 'search', '搜索') + iconBtn('library-more', 'more', '更多')));
    MB.filterLineLibrary();
  };

  MB.filterLineLibrary = function () {
    if (searchOpen) { setFilter(''); return; }
    var cats = [];
    (S.navLinks || []).forEach(function (x) {
      var c = x.cat || '其他';
      if (cats.indexOf(c) < 0) cats.push(c);
    });
    if (!cats.length) { setFilter(''); return; }
    var chips = '<button class="mb-chip' + (navCat === '' ? ' on' : '') + '" data-act="nav-cat" data-c="">全部 · ' + (S.navLinks || []).length + '</button>' +
      cats.map(function (c) {
        var n = (S.navLinks || []).filter(function (x) { return (x.cat || '其他') === c; }).length;
        return '<button class="mb-chip' + (navCat === c ? ' on' : '') + '" data-act="nav-cat" data-c="' + esc(c) + '">' +
          esc(c) + ' · ' + n + '</button>';
      }).join('');
    setFilter('<div class="mb-filterline"><div class="mb-chips">' + chips + '</div></div>');
  };

  MB.viewLibrary = function () {
    var q = String(searchQ || '').trim().toLowerCase();
    var navs = (S.navLinks || []).filter(function (x) {
      if (navCat && (x.cat || '其他') !== navCat) return false;
      if (!q) return true;
      return (String(x.name || '') + String(x.desc || '') + String(x.url || '')).toLowerCase().indexOf(q) >= 0;
    });
    var tpls = (S.templates || []).filter(function (t) {
      if (!q) return true;
      return (String(t.title || '') + String(t.tag || '') + String(t.body || '')).toLowerCase().indexOf(q) >= 0;
    });
    var h = '';

    h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">校务导航</span>' +
      '<span class="mb-sec-n">' + navs.length + '</span>' +
      '<span class="mb-sec-a" data-act="page" data-page="nav">管理</span></div>';
    if (navs.length) {
      h += '<div class="mb-list">' + navs.slice(0, 40).map(function (x) {
        return '<div class="mb-link" data-act="nav-open" data-url="' + esc(x.url) + '">' +
          '<div class="mb-av sm t5">' + ico('link', 17) + '</div>' +
          '<div class="tx"><b>' + esc(x.name) + '</b>' +
          (x.desc ? '<small>' + esc(x.desc) + '</small>' : '<small>' + esc(hostOf(x.url)) + '</small>') +
          '</div><span class="go">' + ico('chev', 18) + '</span></div>';
      }).join('') + '</div>';
      if (navs.length > 40) {
        h += '<div style="padding:10px 16px"><button class="mb-btn ghost block" data-act="page" data-page="nav">还有 ' + (navs.length - 40) + ' 个，去完整列表</button></div>';
      }
    } else {
      h += '<div class="mb-list"><div class="mb-act" style="color:var(--m-t3)" data-act="page" data-page="nav">没有匹配的网站，去「校务导航」里加</div></div>';
    }
    h += '</div>';

    h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">常用模板</span>' +
      '<span class="mb-sec-n">' + tpls.length + '</span>' +
      '<span class="mb-sec-a" data-act="page" data-page="tpl">管理</span></div>';
    if (tpls.length) {
      h += '<div class="mb-list">' + tpls.slice(0, 30).map(function (t) {
        return '<div class="mb-link" data-act="tpl-open" data-id="' + esc(t.id) + '">' +
          '<div class="mb-av sm t3">' + ico('doc', 17) + '</div>' +
          '<div class="tx"><b>' + esc(t.title) + '</b>' +
          '<small>' + esc(t.tag || '模板') + '</small></div>' +
          '<span class="go">' + ico('chev', 18) + '</span></div>';
      }).join('') + '</div>';
    } else {
      h += '<div class="mb-list"><div class="mb-act" style="color:var(--m-t3)" data-act="page" data-page="tpl">还没有模板，去添加</div></div>';
    }
    h += '</div>';

    h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">工具</span></div>' +
      '<div class="mb-list">' +
      toolRow('spark', 'AI 助理', '写通知、改材料、问政策', 'pol') +
      toolRow('calendar', '校历作息', '作息时间与教学周', 'cal') +
      toolRow('shield', '导入指引', '第一次用先看这个', 'guide') +
      '</div></div>';
    return h;
  };

  function toolRow(icon, title, sub, page) {
    return '<div class="mb-link" data-act="page" data-page="' + page + '">' +
      '<div class="mb-av sm t1">' + ico(icon, 17) + '</div>' +
      '<div class="tx"><b>' + esc(title) + '</b><small>' + esc(sub) + '</small></div>' +
      '<span class="go">' + ico('chev', 18) + '</span></div>';
  }
  function hostOf(url) {
    try { return String(url || '').replace(/^https?:\/\//, '').split('/')[0]; } catch (e) { return ''; }
  }

  A['nav-cat'] = function (el) { navCat = el.getAttribute('data-c') || ''; render(true); };
  A['nav-open'] = function (el) {
    var url = el.getAttribute('data-url');
    try { openLinkExternal(url); } catch (e) { toast('打不开这个链接'); }
  };
  A['tpl-open'] = function (el) {
    var id = el.getAttribute('data-id');
    var t = (S.templates || []).filter(function (x) { return x.id === id; })[0];
    if (!t) return;
    var body = '<div style="padding:4px 18px 14px"><div style="font-size:12.5px;color:var(--m-t3);margin-bottom:10px">' +
      esc(t.tag || '模板') + '</div>' +
      '<div style="font-size:14.5px;line-height:1.85;white-space:pre-wrap;word-break:break-word;color:var(--m-t1)">' +
      esc(t.body || '') + '</div></div>';
    var sh = openSheet({
      title: t.title, body: body,
      footer: '<button class="mb-btn ghost" data-tc="1">复制全文</button>'
    });
    sh.addEventListener('click', function (e) {
      if (!e.target.closest('[data-tc]')) return;
      try { copyPlain(t.body || '', '模板已复制'); } catch (err) { toast('复制失败'); }
      closeSheet();
    });
  };
  A['library-more'] = function () {
    openMenu('内容库', [
      { icon: 'link', label: '校务导航完整列表', onClick: function () { API.openPage('nav'); } },
      { icon: 'doc', label: '常用模板完整列表', onClick: function () { API.openPage('tpl'); } },
      { icon: 'spark', label: 'AI 助理', onClick: function () { API.openPage('pol'); } }
    ]);
  };

  /* ==========================================================================
     我的
     --------------------------------------------------------------------------
     把「数据类」和「设置类」分开摆：上面是这个人 + 这一批数据，下面是偏好与工具。
     危险动作（换批次、清空）都不放在首屏第一眼的位置。
     ========================================================================== */

  MB.headMine = function () {
    var b = batch();
    var n = students().length;
    var wk = '';
    try { wk = weekText() || ''; } catch (e) {}
    var sub = b ? (n + ' 名学生' + (wk ? ' · ' + wk : '')) : '还没有数据批次';
    setHead(headBase('我的', esc(sub), ''));
  };

  MB.viewMine = function () {
    var p = S.profile || {};
    var name = p.name || '辅导员';
    var dept = [p.dept, p.phone].filter(Boolean).join(' · ');
    var b = batch();
    var n = students().length;
    var wk = '';
    try { wk = weekText() || ''; } catch (e) {}

    var h = '<div class="mb-hero">' +
      (p.avatar
        ? '<div class="mb-av lg"><img src="' + esc(p.avatar) + '" alt=""></div>'
        : '<div class="mb-av lg ' + tint(name) + '">' + esc(name.charAt(0)) + '</div>') +
      '<div class="tx"><b>' + esc(name) + '</b>' +
      '<small>' + (dept ? esc(dept) : '点右边补上姓名与部门') + '</small></div>' +
      '<button class="mb-btn sm ghost" data-act="page" data-page="profile">编辑</button></div>';

    if (b) {
      h += '<div class="mb-batch"><div class="tx"><b>' + esc(b.name) + '</b>' +
        '<small>' + n + ' 名学生 · 导入于 ' + esc(String(b.importedAt || '').slice(0, 10)) + '</small></div>' +
        '<button class="mb-btn sm" data-act="batch-switch">切换</button></div>';
    }

    /* 四个高频入口提到最上面。以前它们埋在「工具」组里，和「系统设置」「锁屏」
       排在一起，想查个校历得先在一屏半里找。 */
    h += '<div class="mb-quick">' +
      qk('calendar', '校历作息', wk || '学年校历 · 作息表', 'cal') +
      qk('doc', '日历 / 课表', '整月视图 · 录课程', 'planner') +
      qk('chart', '数据总览', '这一批的图表', 'dashboard') +
      qk('star', '奖学金评选', '按成绩排名', 'award') +
      '</div>';

    h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">数据</span></div><div class="mb-list">' +
      rowIc('upload', '导入学生数据', 'Excel / CSV', 'act:import') +
      rowIc('download', '导出名单', 'Excel', 'act:export') +
      rowIc('shield', '导出完整备份', '换手机 / 重装前先做', 'act:backup') +
      rowIc('batch', '批次与历史', (S.batches || []).length + ' 个批次 · ' +
        ((S.importHistory || []).length + (S.backupHistory || []).length) + ' 条记录', 'act:batch-history') +
      '</div></div>';

    h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">手机</span></div><div class="mb-list">' +
      rowAnd('scan', 'scan', '扫码同步', '扫电脑上的二维码，把最新名单取过来') +
      rowAnd('remind-open', 'bell', '每日提醒', S.remindOn ? ('每天 ' + (S.remindTime || '08:00') + ' 提醒') : '关着 · 到点弹通知') +
      /* 应用锁原来在「系统设置 → 手机上的常驻」那张卡里。2.4.5 整卡删掉（托盘/自启
         手机上没有），但「用系统指纹解锁」是真功能，跟着挪到手机组，别丢。 */
      rowAnd('device-unlock', 'lock', '应用锁', '用手机的指纹 / 面容，不用另记密码') +
      rowAnd('share', 'share', '分享导出的文件', window.__lastSaved || '先导出一份名单') +
      rowAnd('app-settings', 'shield', '系统权限', '相机 / 通知 / 电池') +
      '</div></div>';

    h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">外观</span></div>' +
      '<div class="mb-seg">' +
      segBtn('light', 'sun', '明亮', S.theme) +
      segBtn('dark', 'moon', '暗黑', S.theme) +
      segBtn('eye', 'eye', '护眼', S.theme) +
      '</div>' +
      '<div class="mb-list" style="margin-top:8px">' +
      rowAnd('follow-system', 'moon', '跟随系统深浅色', S.followSystem ? '已跟随（护眼模式下不生效）' : '当前手动选择') +
      '</div></div>';

    h += '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">其他</span></div><div class="mb-list">' +
      rowIc('grid', '系统设置', '学期 / 周次 / 数据', 'page:settings') +
      rowIc('info', '使用指引', '', 'page:guide') +
      rowIc('lock', '锁屏', '挡住学生数据', 'act:lock') +
      rowIc('info', '版本', '手机端 ' + esc(APP_VER) + ' · ' + n + ' 名学生 / ' + (S.grades || []).length + ' 条成绩', '') +
      '</div></div>';

    h += '<div style="text-align:center;padding:18px 16px 8px;font-size:12px;color:var(--m-t4);line-height:1.7">' +
      '所有数据只存在本机，不联网上传<br>换手机前记得先「导出完整备份」</div>';
    return h;
  };

  /* 宫格：图标 + 标题 + 一行说明 */
  function qk(icon, title, sub, page) {
    return '<button class="mb-qk" data-act="page" data-page="' + page + '">' +
      '<span class="ic">' + ico(icon, 18) + '</span>' +
      '<span class="tx"><b>' + esc(title) + '</b>' +
      (sub ? '<small>' + esc(sub) + '</small>' : '') + '</span></button>';
  }

  /* 只给「手机原生化」用的行：动作交给 __MBAnd 处理，不参与页面的 act 分发 */
  /* key 是 __MBAnd 的动作名，icon 是图标名 —— 以前混成一个参数，
     「每日提醒」「系统权限」「跟随系统」传进来的 remind / perm / follow 都不是图标，
     ico() 查不到就渲染出一个灰色空方块。 */
  function rowAnd(key, icon, title, sub) {
    return '<div class="mb-link" data-and="' + key + '">' +
      '<div class="mb-av sm t1" style="background:var(--m-surface-2);color:var(--m-t2)">' + ico(icon, 17) + '</div>' +
      '<div class="tx"><b>' + esc(title) + '</b>' + (sub ? '<small>' + esc(sub) + '</small>' : '') + '</div>' +
      '<span class="go">' + ico('chev', 18) + '</span></div>';
  }

  function rowIc(icon, title, sub, action) {
    var attr;
    if (action.indexOf('act:') === 0) attr = 'data-act="' + action.slice(4) + '"';
    else if (action.indexOf('page:') === 0) attr = 'data-act="page" data-page="' + action.slice(5) + '"';
    else attr = '';
    return '<div class="mb-link" ' + attr + (attr ? '' : ' style="opacity:.75"') + '>' +
      '<div class="mb-av sm t1" style="background:var(--m-surface-2);color:var(--m-t2)">' + ico(icon, 17) + '</div>' +
      '<div class="tx"><b>' + esc(title) + '</b>' + (sub ? '<small>' + esc(sub) + '</small>' : '') + '</div>' +
      (action ? '<span class="go">' + ico('chev', 18) + '</span>' : '') + '</div>';
  }
  function segBtn(v, icon, label, cur) {
    return '<button class="' + ((cur || 'light') === v ? 'on' : '') + '" data-act="theme" data-t="' + v + '">' +
      '<span style="display:inline-flex;align-items:center;gap:5px">' + ico(icon, 15) + esc(label) + '</span></button>';
  }

  A['theme'] = function (el) {
    try { setTheme(el.getAttribute('data-t')); } catch (e) { console.warn(e); }
    render();
  };
  A['export'] = function () { try { exportStudentsExcel(); } catch (e) { toast('导出失败'); } };
  A['backup'] = function () { try { exportBackupFile(); } catch (e) { toast('导出失败'); } };
  A['batch'] = function () { try { openBatchManager(); } catch (e) { toast('暂时打不开'); } };
  /* 批次 / 导入历史 / 备份历史 —— 三个都是「翻记录」，合成一行进弹层，
     别在「我的」里连着占三行。 */
  A['batch-history'] = function () {
    openMenu('批次与历史', [
      { icon: 'batch', label: '批次管理', sub: (S.batches || []).length + ' 个批次', onClick: A['batch'] },
      { icon: 'doc', label: '导入历史', sub: (S.importHistory || []).length + ' 条', onClick: function () { API.openPage('importlog'); } },
      { icon: 'shield', label: '备份历史', sub: (S.backupHistory || []).length + ' 条', onClick: function () { API.openPage('backuphistory'); } }
    ]);
  };

  A['batch-switch'] = function () {
    if ((S.batches || []).length <= 1) { A['batch'](); return; }
    openMenu('批次', (S.batches || []).map(function (b) {
      return {
        icon: 'batch', label: b.name, sub: (b.students || []).length + ' 人',
        onClick: function () { try { switchBatch(b.id); } catch (e) { console.warn(e); } render(true); }
      };
    }).concat([{ icon: 'grid', label: '批次管理', onClick: A['batch'] }]));
  };
  A['lock'] = function () { try { toggleLock(); } catch (e) { toast('暂时不可用'); } };

  /* ==========================================================================
     收口：把「每个 tab 各自的头/身」接上（p1 的 renderHead 只负责分发）
     ========================================================================== */
  API.viewStudents = MB.viewStudents;
  API.viewSchedule = MB.viewSchedule;
  API.viewDorm = MB.viewDorm;
  API.viewLibrary = MB.viewLibrary;
  API.viewMine = MB.viewMine;
})();
/* ============================================================================
   ZUEL 辅导员工作台 · 手机原生化（2.1）
   ----------------------------------------------------------------------------
   桌面端有一批「Windows 才有」的东西：系统托盘、最小化到托盘、开机自启、
   关闭窗口继续运行。手机上这些概念不存在，也不该假装存在。这里做的是**换一套
   等价物**，而不是把开关搬过来：
     · 托盘常驻   → 不需要（切后台系统自动冻结，回来就在原处）
     · 开机自启   → 不需要（点图标即开；用「每日提醒」保证到点能看到）
     · 托盘菜单   → 桌面长按快捷方式（扫码同步 / 加待办 / 学生名单）
     · 右键菜单   → 长按 → 底部弹层
     · 打开所在目录 → 系统分享面板（微信 / 邮件 / WPS）
     · 应用内密码 → 系统生物识别 / 锁屏密码
   本文件只做「桥 + 界面」，业务动作仍然调用页面原有函数。
   ========================================================================== */
(function () {
  'use strict';
  var MB = window.__MB;
  if (!MB) return;
  var N = window.AndroidNative;
  var API = window.__MBAnd = {};
  /* 页面自带的弹层（更多菜单 / 筛选）与这里各管各的 DOM，打开前先把它收掉，
     否则会出现「两个遮罩叠着、点哪都不对」 */
  var closeBase = (typeof MB.closeSheet === 'function') ? MB.closeSheet : null;

  function has(cmd) { return !!(N && typeof N[cmd] === 'function'); }
  function $(id) { return document.getElementById(id); }
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function toast(msg) {
    if (typeof window.__uxToast === 'function') { window.__uxToast(msg); return; }
    var t = document.createElement('div');
    t.textContent = msg;
    t.style.cssText = 'position:fixed;left:50%;bottom:80px;transform:translateX(-50%);z-index:9999;' +
      'background:rgba(17,24,39,.92);color:#fff;font-size:13px;padding:10px 14px;border-radius:10px;max-width:80vw';
    document.body.appendChild(t);
    setTimeout(function () { if (t.parentNode) t.parentNode.removeChild(t); }, 2200);
  }
  function savePrefs() { try { save(); } catch (e) { console.warn('[and] save', e); } }
  function callJSON(fn) {
    try { return JSON.parse(fn() || '{}'); } catch (e) { return { ok: false }; }
  }

  /* ---------------------------------------------------------------- 弹层 */
  var sheet = null, mask = null;
  function closeSheet() {
    if (sheet && sheet.parentNode) sheet.parentNode.removeChild(sheet);
    if (mask && mask.parentNode) mask.parentNode.removeChild(mask);
    sheet = mask = null;
  }
  function openSheet(title, html, onMount) {
    closeSheet();
    if (closeBase) { try { closeBase(); } catch (e) { console.warn(e); } }
    mask = document.createElement('div');
    mask.className = 'mb-mask';
    mask.addEventListener('click', closeSheet);
    document.body.appendChild(mask);

    sheet = document.createElement('div');
    sheet.className = 'mb-sheet';
    sheet.setAttribute('role', 'dialog');
    sheet.setAttribute('aria-modal', 'true');
    sheet.innerHTML = '<div class="mb-sheet-h"><div class="mb-sheet-t">' + esc(title) + '</div>' +
      '<button class="mb-ibtn" data-and="close" aria-label="关闭">' +
      '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" ' +
      'stroke-linecap="round"><path d="m6 6 12 12M18 6 6 18"/></svg></button></div>' +
      '<div class="mb-sheet-b">' + html + '</div>';
    document.body.appendChild(sheet);
    if (onMount) { try { onMount(sheet); } catch (e) { console.warn('[and] mount', e); } }
    MB.closeSheet = closeSheet;
  }
  API.closeSheet = closeSheet;

  /* ---------------------------------------------------------------- 每日提醒 */
  var REMIND_ID = 1;
  function remindOn() { return !!(S && S.remindOn); }
  function remindTime() { return (S && S.remindTime) || '08:00'; }

  function openReminder() {
    var t = remindTime().split(':');
    var hh = t[0] || '08', mm = t[1] || '00';
    var html =
      '<div class="mb-optrow"><div class="tx"><b>每天提醒我</b>' +
      '<small>到点弹一条通知，点开直接进待办。不常驻后台，也不费电。</small></div>' +
      '<button class="mb-switch ' + (remindOn() ? 'on' : '') + '" data-and="remind-toggle" role="switch" ' +
      'aria-checked="' + (remindOn() ? 'true' : 'false') + '"><i></i></button></div>' +
      '<div class="mb-optrow" style="border-top:1px solid var(--m-line)"><div class="tx"><b>提醒时间</b>' +
      '<small>手机上不需要「开机自启」——设好时间，到点会自己叫你</small></div>' +
      '<input id="mbRemindTime" class="mb-input" type="time" value="' + hh + ':' + mm + '" style="width:118px;text-align:center">' +
      '</div>' +
      (has('notifGranted') && N.notifGranted() !== '1'
        ? '<div class="mb-note warn">系统还没给通知权限，提醒发不出来。' +
          '<button class="mb-btn sm" data-and="notif-perm" style="margin-left:8px">去开启</button></div>'
        : '') +
      '<div class="mb-sheet-f"><button class="mb-btn block" data-and="remind-save">保存</button></div>';
    openSheet('每日提醒', html, function (host) {
      var inp = host.querySelector('#mbRemindTime');
      if (inp) inp.addEventListener('change', function () { host.__t = inp.value; });
    });
  }

  function saveReminder() {
    var inp = $('mbRemindTime');
    var v = (inp && inp.value) || remindTime();
    if (!/^\d{2}:\d{2}$/.test(v)) v = '08:00';
    S.remindTime = v;
    S.remindOn = remindOn();
    savePrefs();
    var ok = true;
    if (has('scheduleReminder')) {
      var p = v.split(':');
      var r = callJSON(function () {
        return N.scheduleReminder(REMIND_ID, Number(p[0]), Number(p[1]), '今天要做的几件事',
          '打开工作台看看待办和重点关注的学生');
      });
      ok = r.ok !== false;
    }
    if (remindOn()) {
      if (has('requestNotifPermission') && N.notifGranted && N.notifGranted() !== '1') N.requestNotifPermission();
      toast(ok ? '每天 ' + v + ' 提醒你' : '提醒没设上，去系统设置里允许通知');
    } else {
      if (has('cancelReminder')) N.cancelReminder(REMIND_ID);
      toast('已关闭每日提醒');
    }
    closeSheet();
    if (MB.render) MB.render(true);
  }

  /* ---------------------------------------------------------------- 分享 */
  function shareLast() {
    var name = window.__lastSaved || '';
    if (!name) { toast('先导出一份名单，再分享'); return; }
    if (!has('shareFile')) { toast('这个版本不支持分享'); return; }
    var r = callJSON(function () { return N.shareFile(name); });
    if (r.ok === false) toast(r.e || '分享失败');
  }
  API.share = shareLast;

  /* ---------------------------------------------------------------- 扫码同步 */
  function openScan() {
    var b = $('__scan_top');
    if (b) { b.click(); return; }
    toast('扫码模块没加载，请重装应用');
  }

  /* ---------------------------------------------------------------- 设置页：把 Windows 那套换掉 */
  function androidCardHTML() {
    var t = remindTime();
    return '<div class="card" style="margin-bottom:16px"><div class="card-body">' +
      '<div class="opt-t" style="margin-bottom:8px">手机上的常驻</div>' +
      '<div style="font-size:13px;color:#5a6668;line-height:1.8;margin-bottom:12px">' +
      '手机不需要常驻，也没有系统托盘：切到后台系统会自动冻结，回来还在原处。' +
      '想「到点提醒我」，用下面这一项。</div>' +
      '<div class="opt-row"><div class="opt-l"><div class="opt-t">每日待办提醒</div>' +
      '<div class="opt-d">每天 ' + esc(t) + ' 弹一条通知，点开直接进待办（不常驻、不耗电）</div></div>' +
      '<div class="opt-c"><button class="btn" data-and="remind-open">设置时间</button></div></div>' +
      '<div class="opt-row"><div class="opt-l"><div class="opt-t">桌面快捷方式</div>' +
      '<div class="opt-d">长按桌面图标，可直接「扫码同步 / 加一条待办 / 打开学生名单」</div></div>' +
      '<div class="opt-c"><span style="font-size:12px;color:#8d95a5">系统自带</span></div></div>' +
      '<div class="opt-row"><div class="opt-l"><div class="opt-t">应用锁</div>' +
      '<div class="opt-d">用手机自带的指纹 / 面容 / 锁屏密码，不用再记一个密码</div></div>' +
      '<div class="opt-c"><button class="btn" data-and="device-unlock">用系统验证</button></div></div>' +
      '<div class="opt-row"><div class="opt-l"><div class="opt-t">通知与权限</div>' +
      '<div class="opt-d">相机（扫码）、通知（提醒）、电池（后台同步）都在系统设置里</div></div>' +
      '<div class="opt-c"><button class="btn" data-and="app-settings">打开系统设置</button></div></div>' +
      '</div></div>';
  }

  /* 接管页的区块小标题（桌面用 .opt-t / .card-title）不少是纯文字，
     一屏看下去全是字，没有落点。按文案给一个图标，找不到就不加 ——
     宁可没有，也不要配错一个意思相反的图标。 */
  var SEC_ICON = [
    [/常驻|提醒|通知|闹钟/, 'bell'],
    [/外观|主题|深色|浅色|配色/, 'sun'],
    [/数据|导入|导出|名单|批次/, 'upload'],
    [/备份|恢复|固化/, 'shield'],
    [/历史|记录|日志/, 'doc'],
    [/模板|文书|文案/, 'doc'],
    [/导航|网站|链接|入口/, 'link'],
    [/成绩|绩点|统计|总览|看板|图表|构成|分布|排行|Top/i, 'chart'],
    [/安排|当天|时段|时间表/, 'calendar'],
    [/快捷方式|桌面|图标/, 'grid'],
    [/字段|筛选|显示/, 'filter'],
    [/权限|隐私|安全|锁|密码|验证/, 'lock'],
    [/账号|个人|资料|姓名|头像/, 'me'],
    [/学生|班级|关注/, 'students'],
    [/宿舍|住宿|房间|床位/, 'dorm'],
    [/日程|周|课表|校历/, 'calendar'],
    [/AI|助理|答疑|机器人/, 'spark'],
    [/关于|版本|说明|指引/, 'info']
  ];
  var EMOJI = /^[\u{1F300}-\u{1FAFF}\u2600-\u27BF\u2B00-\u2BFF\uFE0F\u2190-\u21FF]/u;
  function guessIcon(text) {
    var t = String(text || '').replace(/\s+/g, '');
    if (!t) return '';
    /* 桌面用 emoji 当图标（🎨 外观）：和这里的一套线描 SVG 混在一起很跳，
       统一换成同风格的线描。emoji 只是前缀，去掉不影响阅读。 */
    t = t.replace(/^[\u{1F300}-\u{1FAFF}\u2600-\u27BF\u2B00-\u2BFF\uFE0F]+/u, '');
    if (!t) return 'grid';
    for (var i = 0; i < SEC_ICON.length; i++) {
      if (SEC_ICON[i][0].test(t)) return SEC_ICON[i][1];
    }
    return '';
  }
  function dressTitles(body) {
    var nodes = body.querySelectorAll('.opt-t, .card-title, .mb-sec-t');
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      if (el.querySelector('svg, img')) continue;
      if (el.offsetParent === null && !el.getClientRects().length) continue;   // 已隐藏的行不装饰
      var t = (el.textContent || '').trim();
      if (!t || t.length > 14) continue;
      var ic = guessIcon(t);
      if (!ic) continue;
      /* 有 emoji 就把 emoji 摘掉，别让两种图标并排 */
      var first = el.firstChild;
      if (first && first.nodeType === 3 && EMOJI.test(first.nodeValue)) {
        first.nodeValue = first.nodeValue.replace(/^[\u{1F300}-\u{1FAFF}\u2600-\u27BF\u2B00-\u2BFF\uFE0F]+/u, '').replace(/^\s+/, '');
      }
      var span = document.createElement('span');
      span.className = 'mb-ct-ico';
      span.innerHTML = (MB.ico ? MB.ico(ic, 15) : '');
      el.insertBefore(span, el.firstChild);
    }
  }
  /* 页面里的 h1 和顶栏标题是同一句话，手机上两遍重复 */
  function dropDupTitle(body) {
    var bar = document.querySelector('.mb-page-t');
    var want = bar ? (bar.textContent || '').trim() : '';
    if (!want) return;
    var hs = body.querySelectorAll('h1, h2, .page-title, .award-title, .page-h1');
    for (var i = 0; i < hs.length; i++) {
      if ((hs[i].textContent || '').trim() === want) hs[i].style.display = 'none';
    }
  }
  /* 模板 / 导航的预览行常常只是标题的简称（「学生请假准假条」→「请假条」），
     手机上两行一模一样只是浪费高度 —— 内容相同或互相包含就收掉 */
  function dropDupPreview(body) {
    var items = body.querySelectorAll('.lib-head');
    for (var i = 0; i < items.length; i++) {
      var t = items[i].querySelector('.li-title');
      var pv = items[i].querySelector('.lib-preview');
      if (!t || !pv) continue;
      var a = (t.textContent || '').replace(/\s+/g, '');
      var b = (pv.textContent || '').replace(/\s+/g, '');
      if (b && (a.indexOf(b) >= 0 || b.indexOf(a) >= 0)) pv.style.display = 'none';
    }
  }

  /* 裸 URL 在 320 宽下要折两行，还看不清末尾 —— 只留域名，点一下复制全文 */
  function trimUrls(body) {
    var els = body.querySelectorAll('.site-url, .url, .link-url, .nc-url, code');
    for (var i = 0; i < els.length; i++) {
      var el = els[i];
      var raw = (el.textContent || '').trim();
      if (!/^https?:\/\//.test(raw) || el.getAttribute('data-full')) continue;
      var m = raw.match(/^https?:\/\/([^\/]+)/);
      if (!m) continue;
      el.setAttribute('data-full', raw);
      el.setAttribute('title', raw);
      el.textContent = m[1] + '…';
    }
  }

  var decorated = false;
  API.decoratePage = function () {
    var body = $('mbPageBody');
    if (!body) { decorated = false; return; }
    /* 校历页：图上面加一条当前周次 + 校准入口 */
    if (MB.pushed && /校历/.test(MB.pushed.title || '')) {
      hookCalib();
      try { styleCalPage(); } catch (e) { console.warn('[and] cal', e); }
      decorated = true;
      return;
    }
    /* 系统设置整页换成分组列表（桌面版 4.3 屏 → 1.3 屏） */
    if (MB.pushed && /系统设置/.test(MB.pushed.title || '')) {
      hookSettings();
      decorated = true;
      try { styleSettingsPage(); return; } catch (e) { console.warn('[and] settings', e); }
    }
    try { dressTitles(body); } catch (e) { console.warn('[and] titles', e); }
    try { dropDupTitle(body); } catch (e) { console.warn('[and] title', e); }
    try { dropDupPreview(body); } catch (e) { console.warn('[and] preview', e); }
    try { trimUrls(body); } catch (e) { console.warn('[and] url', e); }
    var cards = body.querySelectorAll('.card');
    for (var i = 0; i < cards.length; i++) {
      if (/常驻与开机启动/.test(cards[i].textContent)) {
        cards[i].outerHTML = androidCardHTML();
        decorated = true;
        try { dressTitles(body); } catch (e) { console.warn('[and] titles2', e); }
        break;
      }
    }
    /* 顶栏金句轮换是桌面专属（手机上根本没有金句），整行收掉 */
    var rows = body.querySelectorAll('.opt-row');
    for (var j = 0; j < rows.length; j++) {
      if (/顶部金句自动轮换/.test(rows[j].textContent)) rows[j].style.display = 'none';
    }
  };

  /* ---------------------------------------------------------------- 校历页：把周次核对搬过来
     用户的原话是「我一般是开着校历核对周次的」。原来校历页只有两张图，
     发现周次不对得退回「我的 → 系统设置 → 校准周次」，等于看到问题的地方
     没有解决问题的入口。现在当前周次直接写在校历图上面，旁边就是「校准」。 */
  function calWeekHTML() {
    var sem = (S && S.semester) || {};
    var w = null;
    try { w = semesterWeek(); } catch (e) { console.warn(e); }
    var wk = w ? (w.raw < 1 ? '未开学' : (w.raw > w.weeks ? '假期中' : '第 ' + w.raw + ' 周')) : '未设置';
    var weeks = w ? w.weeks : (Number(sem.weeks) || 18);
    var startTxt = sem.start ? sem.start.replace(/-/g, '/') + ' 开始' : '还没设开学日';
    var inTerm = w && w.raw >= 1 && w.raw <= w.weeks;
    return '<div class="mb-calwk" data-mbcal="1">' +
        '<div class="mb-calwk-tx">' +
          '<div class="mb-calwk-n">' + esc(wk) + '</div>' +
          '<div class="mb-calwk-d">共 ' + weeks + ' 周 · ' + esc(startTxt) + '</div>' +
        '</div>' +
        '<button class="mb-btn sm" data-set="calib">校准</button>' +
      '</div>' +
      (inTerm ? '' :
        '<div class="mb-calwk-hint" data-mbcal="1">周次和校历对不上就点「校准」，把今天定为第几周，之后自动接着数。</div>');
  }

  function styleCalPage() {
    var ma = document.getElementById('mainArea');
    if (!ma) return false;
    var prev = ma.querySelectorAll('[data-mbcal]');
    for (var i = 0; i < prev.length; i++) {
      if (prev[i].parentNode) prev[i].parentNode.removeChild(prev[i]);
    }
    var head = ma.querySelector('.page-head');
    if (head) head.insertAdjacentHTML('afterend', calWeekHTML());
    else ma.insertAdjacentHTML('afterbegin', calWeekHTML());
    return true;
  }
  API.styleCalPage = styleCalPage;

  /* 校准保存后：桌面只刷顶栏周次，不会重画校历页 —— 这里补一次 */
  function hookCalib() {
    if (typeof window.saveWeekCalib !== 'function' || window.saveWeekCalib.__mbWrapped) return;
    var orig = window.saveWeekCalib;
    var wrapped = function () {
      var r = orig.apply(this, arguments);
      setTimeout(function () {
        var t = (MB.pushed && MB.pushed.title) || '';
        if (/校历/.test(t)) styleCalPage();
        if (/系统设置/.test(t)) styleSettingsPage();
      }, 80);
      return r;
    };
    wrapped.__mbWrapped = true;
    window.saveWeekCalib = wrapped;
  }

  /* ---------------------------------------------------------------- 系统设置页重做
     桌面版是 5 张卡：外观 / 常驻与开机启动 / 学期与周次 / 数据管理 / 关于。
     「数据管理」里 7 个 op 方块 —— 桌面一排 6 个正好，手机一列就是每个 112px 高，
     整页 3429px ≈ 4.3 屏。三个问题：
       ① 桌面专属的东西还在：托盘常驻、开机自启、数据固化、应用二维码
          （手机上扫自己的码没有意义）
       ② 方块排版在窄屏退化成「一屏一个大方块」，而同样的动作在「我的」页只要 56px 一行
       ③ 说明文字是写给第一次用的人看的字典 —— 用过一次就是噪音
     这里换成分组列表：32px 图标 + 标题 + 一行值，行高 56。桌面端一行不动。 */

  var SET_VER = '2.4.6';   /* 与 p4.js 的 APP_VER、build.sh 的 versionName 三处同步 */

  function setRow(o) {
    var act = o.act ? ' data-set="' + o.act + '"' : '';
    return '<div class="mb-link"' + act + '>' +
      '<div class="mb-av sm t1" style="background:var(--m-surface-2);color:var(--m-t2)">' +
      MB.ico(o.icon, 17) + '</div>' +
      '<div class="tx"><b>' + o.t + '</b>' + (o.d ? '<small>' + o.d + '</small>' : '') + '</div>' +
      (o.v ? '<span class="mb-setv">' + o.v + '</span>' : '') +
      (o.act ? '<span class="go">' + MB.ico('chev', 18) + '</span>' : '') + '</div>';
  }

  function setSeg() {
    var list = [['light', 'sun', '明亮'], ['dark', 'moon', '暗黑'], ['eye', 'eye', '护眼']];
    return '<div class="mb-seg">' + list.map(function (x) {
      return '<button class="' + ((S.theme || 'light') === x[0] ? 'on' : '') + '" data-act="theme" data-t="' + x[0] + '">' +
        '<span style="display:inline-flex;align-items:center;gap:5px">' + MB.ico(x[1], 15) + esc(x[2]) + '</span></button>';
    }).join('') + '</div>';
  }

  function setHTML() {
    var sem = (S && S.semester) || {};
    var w = null;
    try { w = semesterWeek(); } catch (e) { console.warn(e); }
    var wk = w ? (w.raw < 1 ? '未开学' : (w.raw > w.weeks ? '假期中' : '第 ' + w.raw + ' 周')) : '未设置';
    var weeks = Number(sem.weeks) || 18;
    var nImp = (S.importHistory || []).length;
    var nBat = (S.batches || []).length;
    var remind = S.backupRemindEnabled !== false;

    return '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">外观</span></div></div>' +
      setSeg() +

      '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">学期</span></div><div class="mb-list">' +
      '<div class="mb-link"><div class="mb-av sm t1" style="background:var(--m-surface-2);color:var(--m-t2)">' +
        MB.ico('calendar', 17) + '</div>' +
        '<div class="tx"><b>第 1 周开始日</b><small>自动对齐到周日</small></div>' +
        '<input class="mb-input" type="date" id="mbSemStart" value="' + esc(sem.start || '') + '" style="width:138px;padding:0 6px">' +
        '</div>' +
      setRow({ icon: 'grid', t: '本学期总周数', d: '', v: weeks + ' 周', act: 'weeks' }) +
      setRow({ icon: 'doc', t: '学期名称', d: '', v: esc(sem.name || '未填'), act: 'semname' }) +
      '</div></div>' +

      '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">数据</span></div><div class="mb-list">' +
      setRow({ icon: 'upload', t: '导入学生', d: 'Excel / CSV 名册', act: 'import' }) +
      setRow({ icon: 'doc', t: '导入前准备', d: '不知道从哪导 · 空白模板', act: 'import-help' }) +
      setRow({ icon: 'shield', t: '备份与恢复', d: '导出 .json · 还原 · 备份清单', act: 'backup' }) +
      setRow({ icon: 'download', t: '导出名单', d: 'Excel，默认导全部', act: 'export' }) +
      setRow({ icon: 'doc', t: '导入历史', d: '可回退到导入前', v: nImp + ' 条', act: 'importhist' }) +
      setRow({ icon: 'batch', t: '批次管理', d: '', v: nBat + ' 个', act: 'batch' }) +
      '<div class="mb-link"><div class="mb-av sm t1" style="background:var(--m-surface-2);color:var(--m-t2)">' +
        MB.ico('bell', 17) + '</div>' +
        '<div class="tx"><b>导入后提醒我备份</b><small>' + (remind ? '最多每 7 天一次' : '已关，不再弹窗') + '</small></div>' +
        '<button class="mb-switch ' + (remind ? 'on' : '') + '" data-set="remind-backup" role="switch" ' +
        'aria-checked="' + (remind ? 'true' : 'false') + '"><i></i></button></div>' +
      '</div></div>' +

      '<div class="mb-sec"><div class="mb-sec-h"><span class="mb-sec-t">关于</span></div><div class="mb-list">' +
      setRow({ icon: 'info', t: '版本', d: '', v: '手机端 ' + SET_VER }) +
      setRow({ icon: 'link', t: '开源仓库', d: '', v: 'GitHub', act: 'repo' }) +
      setRow({ icon: 'me', t: '作者', d: '', v: '吴章凡' }) +
      '</div>' +
      '<div class="mb-note">数据只存在这台手机上，不上传。卸载或清除数据会丢，换机前先备份。</div>' +
      '</div>';
  }

  /* 设置页是桌面 HTML，任何一次 renderSettings() 都会把我们的列表冲掉
     （改日期、改周数都会触发）。这里包一层：桌面渲染完立刻换成列表，
     用户看到的是同一帧，不会闪。 */
  function hookSettings() {
    if (typeof window.renderSettings !== 'function' || window.renderSettings.__mbWrapped) return;
    var orig = window.renderSettings;
    var wrapped = function () {
      var r = orig.apply(this, arguments);
      if (MB.pushed && /系统设置/.test(MB.pushed.title || '')) styleSettingsPage();
      return r;
    };
    wrapped.__mbWrapped = true;
    window.renderSettings = wrapped;
  }

  function styleSettingsPage() {
    var ma = document.getElementById('mainArea');
    if (!ma) return false;
    ma.innerHTML = setHTML();
    var inp = document.getElementById('mbSemStart');
    if (inp) {
      inp.addEventListener('change', function () {
        try { window.syncFirstWeekStart(inp.value); } catch (e) { console.warn(e); toast('日期没存上'); }
      });
    }
    return true;
  }
  API.styleSettingsPage = styleSettingsPage;

  /* 数字 / 文本输入用一个弹层解决，不用 window.prompt（WebView 里常被拦） */
  function askNumber(title, cur, unit, onOk) {
    var opts = [16, 17, 18, 19, 20, 21, 22];
    var body = '<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:8px">' +
      opts.map(function (n) {
        return '<button class="mb-btn' + (n === cur ? ' on' : '') + '" data-n="' + n + '" ' +
          'style="height:44px;' + (n === cur ? 'background:var(--m-acc);color:#fff;border-color:var(--m-acc)' : '') + '">' +
          n + '</button>';
      }).join('') + '</div>' +
      '<div class="mb-note">' + esc(unit) + '</div>';
    openSheet(title, body, function (host) {
      host.addEventListener('click', function (e) {
        var b = e.target.closest('[data-n]');
        if (!b) return;
        closeSheet();
        onOk(Number(b.getAttribute('data-n')));
      });
    });
  }

  function askText(title, cur, placeholder, onOk) {
    var body = '<input class="mb-input" id="mbTxt" style="width:100%;height:44px" value="' + esc(cur) + '" ' +
      'placeholder="' + esc(placeholder) + '">' +
      '<div class="mb-sheet-f" style="margin-top:14px"><button class="mb-btn block" id="mbTxtOk">保存</button></div>';
    openSheet(title, body, function (host) {
      var inp = host.querySelector('#mbTxt');
      if (inp) setTimeout(function () { try { inp.focus(); } catch (e) {} }, 80);
      host.addEventListener('click', function (e) {
        if (!e.target.closest('#mbTxtOk')) return;
        var v = (inp && inp.value.trim()) || '';
        if (!v) { toast('别留空'); return; }
        closeSheet();
        onOk(v);
      });
    });
  }

  function saveSem(patch) {
    S.semester = Object.assign({ name: '', start: '', weeks: 18 }, S.semester || {}, patch);
    try { save(); } catch (e) { console.warn(e); }
    try { window.renderTopbarWeek && window.renderTopbarWeek(); } catch (e) {}
    styleSettingsPage();
  }

  document.addEventListener('click', function (e) {
    var el = e.target && e.target.closest ? e.target.closest('[data-set]') : null;
    if (!el) return;
    var a = el.getAttribute('data-set');
    if (a === 'calib') {
      try { window.openWeekCalibrate(); } catch (err) { toast('校准窗口打不开'); return; }
      /* 弹窗是桌面 HTML 塞进 .modal 的，文案替换（侧栏→列表上方那套）不会自动跑 */
      setTimeout(function () {
        var mo = document.querySelector('.modal');
        if (mo && API.fixCopy) { try { API.fixCopy(mo); } catch (e) { console.warn(e); } }
      }, 60);
      return;
    }
    if (a === 'week-now') { try { window.openWeekCalibrate(); } catch (err) { toast('校准窗口打不开'); } return; }
    if (a === 'weeks') {
      askNumber('本学期总周数', Number((S.semester || {}).weeks) || 18, '多数学校 18～20 周，寒暑假另算',
        function (n) { saveSem({ weeks: n }); toast('已设为 ' + n + ' 周'); });
      return;
    }
    if (a === 'semname') {
      askText('学期名称', (S.semester || {}).name || '', '如：2026-2027 学年第一学期',
        function (v) { saveSem({ name: v }); toast('学期名称已改'); });
      return;
    }
    if (a === 'import') { try { window.openImport(); } catch (err) { toast('导入打不开'); } return; }
    if (a === 'import-help') {
      openSheet('导入前准备', '<div class="mb-list" style="margin:0">' +
        '<div class="mb-act" data-help="guide"><span>先看导入指引</span><span class="sub">从教务系统导出名单的步骤</span></div>' +
        '<div class="mb-act" data-help="tpl"><span>下载空白模板</span><span class="sub">没有现成的表就填这张</span></div>' +
        '</div>', function (host) {
        host.addEventListener('click', function (ev) {
          var r = ev.target.closest('[data-help]');
          if (!r) return;
          closeSheet();
          setTimeout(function () {
            try {
              if (r.getAttribute('data-help') === 'guide') window.gotoGuide();
              else window.downloadBlankTemplate();
            } catch (err) { toast('打不开'); }
          }, 80);
        });
      });
      return;
    }
    if (a === 'backup') { try { window.openBackupRestore(); } catch (err) { toast('备份打不开'); } return; }
    if (a === 'export') { try { window.exportStudentsExcel(); } catch (err) { toast('导出失败'); } return; }
    if (a === 'importhist') { API.openPage('importlog'); return; }
    if (a === 'batch') { try { window.openBatchManager(); } catch (err) { toast('打不开'); } return; }
    if (a === 'remind-backup') {
      try { window.toggleBackupRemind(); } catch (err) {}
      styleSettingsPage();
      return;
    }
    if (a === 'repo') {
      try { window.openLinkExternal('https://github.com/xpsmsn/zuel-student-workstation'); }
      catch (err) { toast('链接打不开'); }
      return;
    }
  });

  /* ---------------------------------------------------------------- 主题跟随系统 */
  function followOn() { return !!(S && S.followSystem); }
  function applyTheme() {
    if (!followOn() || !has('systemTheme')) return;
    try {
      var t = N.systemTheme() === 'dark' ? 'dark' : 'light';
      document.documentElement.setAttribute('data-theme', t);
    } catch (e) { console.warn('[and] theme', e); }
  }
  API.toggleFollow = function () {
    S.followSystem = !followOn();
    savePrefs();
    if (S.followSystem) applyTheme();
    else { try { window.setTheme && window.setTheme(S.theme || 'light'); } catch (e) {} }
    toast(S.followSystem ? '外观跟随系统深浅色' : '外观改回手动');
    if (MB.render) MB.render(true);
  };
  /** 壳层在系统深浅色切换时回调（带上新的值，避免再去问一次）。 */
  window.__onSystemTheme = function (t) {
    if (followOn()) {
      document.documentElement.setAttribute('data-theme', t === 'dark' ? 'dark' : 'light');
      if (MB.render) MB.render();
    }
  };

  /* ---------------------------------------------------------------- 启动动作 */
  function route(action) {
    if (action === 'scan') { openScan(); return; }
    if (action === 'todo') {
      if (MB.setTab) MB.setTab('schedule');
      /* 切页签会重绘，等两帧再聚焦，避免刚聚焦就被 innerHTML 换掉 */
      var tries = 0;
      (function focusLater() {
        var i = $('mbTodoInput');
        if (i) { try { i.focus(); } catch (e) {} return; }
        if (tries++ < 12) setTimeout(focusLater, 80);
      })();
      return;
    }
    if (action === 'students' && MB.setTab) MB.setTab('students');
  }

  API.open = route;

  /* ---------------------------------------------------------------- 事件 */
  document.addEventListener('click', function (e) {
    var el = e.target && e.target.closest ? e.target.closest('[data-and]') : null;
    if (!el) return;
    var a = el.getAttribute('data-and');
    if (a === 'close') { closeSheet(); return; }
    if (a === 'scan') { openScan(); return; }
    if (a === 'remind-open') { openReminder(); return; }
    if (a === 'remind-toggle') {
      S.remindOn = !remindOn();
      el.classList.toggle('on', S.remindOn);
      el.setAttribute('aria-checked', S.remindOn ? 'true' : 'false');
      return;
    }
    if (a === 'remind-save') { saveReminder(); return; }
    if (a === 'notif-perm') {
      if (has('requestNotifPermission')) N.requestNotifPermission();
      return;
    }
    if (a === 'share') { shareLast(); return; }
    if (a === 'app-settings') {
      if (has('openAppSettings')) N.openAppSettings();
      return;
    }
    if (a === 'device-unlock') {
      if (has('unlockDevice')) N.unlockDevice();
      else toast('这个版本不支持系统验证');
      return;
    }
    if (a === 'follow-system') { API.toggleFollow(); return; }
  });

  /* 通知权限结果回来 → 重开提醒弹层，让状态变过来 */
  window.__onNotifPerm = function () {
    toast('通知权限已更新');
    closeSheet();
    openReminder();
  };

  window.__onDeviceUnlock = function (ok) {
    if (ok) { toast('验证通过'); return; }
    toast('这台手机还没设锁屏密码，请先在系统设置里设置');
  };

  /* 启动：主题 + 桌面快捷方式带来的动作 */
  function boot() {
    applyTheme();
    if (has('takeAction')) {
      var a = '';
      try { a = N.takeAction() || ''; } catch (e) { a = ''; }
      if (a) setTimeout(function () { route(a); }, 900);
    }
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else setTimeout(boot, 300);
})();
/* ============================================================================
   ZUEL 辅导员工作台 · 学生详情（手机原生页）
   ----------------------------------------------------------------------------
   2.0 的时候点一行学生，调的是桌面那个「宽弹窗」：三栏 info-grid + 一排小按钮，
   在 320~390 宽下横向溢出、字段挤成一团，等于打不开。这里重写成独立一页：
     · 顶栏：返回 + 「学生详情」+ 更多（编辑 / 加待办 / 分享）
     · 谁：大头像 + 姓名 + 学号 / 班级 / 专业 + 状态标签
     · 怎么联系：电话 / 复制学号 / 复制宿舍 / 加待办，四个大按钮
     · 学得怎么样：加权平均成绩（主）、排名、不及格门数；绩点折叠进「全部成绩」
     · 要记什么：辅导员备注（可直接改、直接存）
     · 其他字段：按 FIELD_GROUPS 分组，一行一个「标签 / 值」，长按复制
   数据仍然读页面那一份（students()/gradeOf()），本文件不持有任何副本。
   ========================================================================== */
(function () {
  'use strict';
  var MB = window.__MB;
  if (!MB) return;
  var API = MB;
  var host = null;

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function ico(n, s, w) { return MB.ico(n, s, w); }
  function toast(m) { if (typeof window.__uxToast === 'function') window.__uxToast(m); }
  function copy(text, msg) {
    if (!text) { toast('这一项是空的'); return; }
    try { window.copyPlain(String(text), msg || '已复制'); } catch (e) { toast('复制失败'); }
  }
  function sidOf(s) { return String(s && s['学号'] == null ? '' : s['学号']).trim(); }
  /* 学号只当兜底：可能缺、可能带空格、可能重复。
     两边都 trim 再比，缺学号的（空串）直接跳过 —— 否则空串会匹配到第一个没学号的人。 */
  function findStudent(sid) {
    try {
      var key = sidOf({ '学号': sid });
      if (!key) return null;
      var arr = API.students ? API.students() : [];
      for (var i = 0; i < arr.length; i++) if (sidOf(arr[i]) === key) return arr[i];
      return null;
    } catch (e) { return null; }
  }
  /* 行下标优先；下标不可用时退回学号 */
  function studentAt(idx, sid) {
    try {
      var arr = API.students ? API.students() : [];
      if (idx >= 0 && idx < arr.length && arr[idx]) return arr[idx];
    } catch (e) {}
    return sid ? findStudent(sid) : null;
  }
  /* 拨号：优先走原生（ACTION_DIAL，只填号不拨出）。
     为什么不用 location.href='tel:'：WebView 对自定义 scheme 的拦截看版本，
     多数情况 shouldOverrideUrlLoading 收不到，页面只会闪一下。 */
  function dial(tel) {
    var t = String(tel == null ? '' : tel).trim();
    if (!t) { toast('没有登记电话'); return; }
    var N = window.AndroidNative;
    if (N && typeof N.dial === 'function') {
      try {
        var raw = N.dial(t);
        var r = null;
        try { r = JSON.parse(raw); } catch (e) {}
        if (!r || r.ok) return;
        toast(r.e || '打不开拨号盘');
        return;
      } catch (e) { console.warn('[mb] dial', e); }
    }
    try { window.location.href = 'tel:' + t; } catch (e) { toast('打不开拨号盘'); }
  }
  function gradeOf(s) { try { return window.gradeOf(s); } catch (e) { return null; } }
  function nameOf(s) { try { return window.studentName(s) || '未填姓名'; } catch (e) { return '未填姓名'; } }
  function str(v) { return v == null ? '' : String(v).trim(); }

  /* 状态标签：只放「要不要管」的结论，不堆原始值 */
  function tagsOf(s, g) {
    var out = [];
    var fail = 0;
    try { fail = g ? (window.gNum(g, '不及格门数') || 0) : 0; } catch (e) {}
    if (fail > 0) out.push(['red', '挂 ' + fail + ' 门']);
    try { if (window.hasFocus && window.hasFocus(s)) out.push(['amber', '重点关注']); } catch (e) {}
    if (str(s['班委'])) out.push(['acc', str(s['班委'])]);
    if (str(s['挂科情况'])) out.push(['red', '有挂科记录']);
    if (str(s['转专业报名'])) out.push(['', '转专业报名']);
    return out.map(function (t) {
      return '<span class="stu-tag ' + t[0] + '">' + esc(t[1]) + '</span>';
    }).join('');
  }

  /* 成绩：主看加权平均，绩点收进「全部成绩」 */
  function gradeBlock(s, g) {
    if (!g) {
      return '<div class="stu-card"><div class="stu-card-h">' + ico('chart', 15) + '学业成绩</div>' +
        '<div class="stu-empty">这一批还没有导入成绩。导入后这里会出现加权平均成绩与排名。</div></div>';
    }
    /* 原值：97.49 就写 97.49，不四舍五入成 97.5 */
    var score = MB.scoreText ? MB.scoreText(s, g) : '';
    var rank = MB.rankOf ? MB.rankOf(s, g) : 0;
    var fail = 0;
    try { fail = window.gNum(g, '不及格门数') || 0; } catch (e) {}
    var cells = [
      [score || '—', '加权平均成绩', score ? 'pri' : ''],
      [rank ? String(rank) : '—', '排名', ''],
      [fail ? String(fail) : '0', '不及格门数', fail ? 'bad' : '']
    ];
    /* 上面三格已经写了的，折叠区里不再重复一遍 */
    var DUP = { '加权平均成绩': 1, '排名': 1, '不及格门数': 1, '平均分': 1 };
    var all = (GRADE_FIELDS || []).map(function (k) {
      if (DUP[k]) return '';
      var v = g[k];
      if (v === '' || v == null) return '';
      var t = (typeof v === 'number') ? (Math.round(v * 100) / 100) : v;
      return '<div class="stu-kv"><span>' + esc(k) + '</span><b>' + esc(t) + '</b></div>';
    }).join('');

    return '<div class="stu-card"><div class="stu-card-h">' + ico('chart', 15) + '学业成绩' +
      '<button class="stu-more" data-stu="grade-toggle">全部成绩' + ico('chev', 14) + '</button></div>' +
      '<div class="stu-scores">' + cells.map(function (c) {
        return '<div class="stu-score ' + c[2] + '"><b>' + esc(c[0]) + '</b><i>' + esc(c[1]) + '</i></div>';
      }).join('') + '</div>' +
      (all ? '<div class="stu-grades" id="mbStuGrades" hidden>' + all + '</div>' : '') +
      '</div>';
  }

  /* 字段分组：这里放的是**原始数据**，一行都不许省。
     上面那几个大按钮是「顺手」，这里才是「核对」—— 学生可能留了两个电话、
     电话可能已经停机，看不到原文就只能靠记忆。所以除了姓名（顶上大字写着）
     和备注（下面有独立输入框），其余字段全部按原样列出来。 */
  var SKIP = { '姓名': 1, '备注（保密）': 1 };

  /* 每个字段点一下做什么：电话拨号、宿舍跳房间、班级回名单筛这一班、其余复制 */
  function fieldKind(k) {
    if (/电话|手机|联系方式/.test(k)) return 'tel';
    if (k === '宿舍') return 'dorm';
    if (k === '班级') return 'cls';
    return 'copy';
  }
  var KIND_ICON = { tel: 'phone', dorm: 'dorm', cls: 'students', copy: 'copy' };
  var KIND_TIP = { tel: '拨打', dorm: '查看宿舍', cls: '只看这个班', copy: '复制' };
  var GROUP_ICON = {
    '基本信息': 'students', '联系方式': 'phone', '住宿': 'dorm',
    '学籍与培养': 'doc', '家庭与户籍': 'me', '在校表现': 'chart',
    '其他信息': 'info', '辅导员备注': 'doc'
  };
  function fieldsBlock(s) {
    var groups = [];
    (FIELD_GROUPS || []).forEach(function (grp) {
      var rows = '';
      (grp.keys || []).forEach(function (k) {
        if (SKIP[k]) return;
        try { if (window.isHiddenField && window.isHiddenField(k)) return; } catch (e) {}
        var v = str(s[k]);
        if (!v) return;
        var kind = fieldKind(k);
        rows += '<div class="stu-kv stu-kv-a" data-stu="field" data-k="' + esc(k) + '"' +
          ' data-v="' + esc(v) + '" data-fa="' + kind + '">' +
          '<span>' + esc(k) + '</span><b>' + esc(v) + '</b>' +
          '<i class="kv-act" aria-label="' + esc(KIND_TIP[kind]) + '">' + ico(KIND_ICON[kind], 15) + '</i></div>';
      });
      if (rows) {
        var gi = GROUP_ICON[grp.name] || 'doc';
        groups.push('<div class="stu-card"><div class="stu-card-h">' + ico(gi, 15) +
          esc(grp.name) + '</div>' + rows + '</div>');
      }
    });
    return groups.join('');
  }

  function remarkBlock(s) {
    return '<div class="stu-card"><div class="stu-card-h">' + ico('doc', 15) + '辅导员备注' +
      '<i>仅存在本机</i></div>' +
      '<textarea id="mbStuRemark" class="stu-remark" placeholder="记录该生的特殊情况、谈话要点、跟进事项…">' +
      esc(s['备注（保密）'] || '') + '</textarea>' +
      '<button class="mb-btn block" data-stu="save-remark">保存备注</button></div>';
  }

  /* 住宿：一行说清「住哪儿、几人间、还有没有空位」，点进去就是那间房的床位表。
     宿舍是辅导员每天要用的坐标（下寝室、找人、查卫生），单独给一条，
     比塞进「复制宿舍」里合理 —— 复制是低频动作，看一眼才是高频。 */
  function dormBar(s) {
    var key = '';
    try { key = window.dormKey ? (window.dormKey(s) || '') : ''; } catch (e) {}
    if (!key) {
      return '<button class="stu-dorm off" data-stu="open-dorm">' +
        '<span class="ic">' + ico('dorm', 18) + '</span>' +
        '<span class="tx"><b>还没分宿舍</b><i>导入表里带上「宿舍楼 / 房间号」就会自动排好</i></span>' +
        '</button>';
    }
    var room = null;
    try {
      room = (window.dormRooms(API.students()) || []).filter(function (r) { return r.key === key; })[0] || null;
    } catch (e) {}
    var n = room ? room.members.length : 0;
    var cap = room ? Math.max(room.cap || 4, room.members.length) : 0;
    var free = room ? room.free : 0;
    var bits = [];
    if (n) bits.push(n + ' 人住');
    if (cap) bits.push(cap + ' 床');
    if (free > 0) bits.push('空 ' + free + ' 位');
    var label = '';
    try { label = window.dormDisplayName ? window.dormDisplayName(key) : key; } catch (e) { label = key; }
    return '<button class="stu-dorm" data-stu="open-dorm" data-k="' + esc(key) + '">' +
      '<span class="ic">' + ico('dorm', 18) + '</span>' +
      '<span class="tx"><b>' + esc(label) + '</b><i>' + esc(bits.join(' · ') || '宿舍信息待补全') + '</i></span>' +
      '<span class="go">' + ico('chev', 16) + '</span></button>';
  }

  function quickBlock(s) {
    var tel = str(s['联系电话']);
    /* 传原始 key（「100栋-116」），不要 displayName —— 房间是按 key 找的，
       去掉连字符以后就对不上了。 */
    var dorm = '';
    try { dorm = window.dormKey ? (window.dormKey(s) || '') : ''; } catch (e) {}
    /* 图标名和动作名分开写：以前把图标名当动作名用（data-k="dorm" 却判断
       'room'、data-k="plus" 却判断 'todo'），结果「查宿舍」「加待办」都掉进
       复制分支，弹的是「宿舍已复制」—— 点了没反应就是这么来的。 */
    var items = [
      { ic: 'phone', label: '打电话', k: 'phone', v: tel, off: !tel },
      { ic: 'dorm', label: '查宿舍', k: 'dorm', v: dorm, off: !dorm },
      { ic: 'plus', label: '加待办', k: 'todo', v: 'todo', off: false },
      { ic: 'copy', label: '复制学号', k: 'sid', v: str(s['学号']), off: !str(s['学号']) }
    ];
    return '<div class="stu-quick">' + items.map(function (it) {
      return '<button class="stu-q' + (it.off ? ' off' : '') + '" data-stu="quick"' +
        ' data-k="' + it.k + '" data-v="' + esc(it.v) + '">' +
        '<span class="ic">' + ico(it.ic, 20) + '</span><span>' + it.label + '</span></button>';
    }).join('') + '</div>';
  }

  function body(s) {
    var g = gradeOf(s);
    var nm = nameOf(s);
    var cls = str(s['班级']);
    var major = str(s['专业']);
    /* 学号、班级各有动作：学号点一下复制，班级点一下回名单筛这一班。
       以前这两段只是印在名字下面的装饰文字，用户要操作得绕到下面的字段区去点。 */
    var sid = str(s['学号']);
    var bits = [];
    if (sid) bits.push({ t: esc(sid), k: '学号', v: sid, fa: 'copy' });
    if (cls) bits.push({ t: esc(cls), k: '班级', v: cls, fa: 'cls' });
    if (major && cls.indexOf(major) < 0) bits.push({ t: esc(major) });
    /* 分隔点放在前一段的末尾，不要单独成段：flex 换行时它会掉到第二行开头，
       屏幕上变成「· 俄语2401」—— 看着像多打了一个字。 */
    var sub = bits.map(function (x, i) {
      var sep = i < bits.length - 1 ? '<em>·</em>' : '';
      return x.k
        ? '<span data-stu="field" data-k="' + x.k + '" data-v="' + esc(x.v) + '" data-fa="' + x.fa + '">' + x.t + sep + '</span>'
        : x.t + sep;
    }).join('');
    return '<div class="stu-hero">' +
      '<div class="stu-av ' + MB.tint(nm) + '">' + esc(nm.charAt(0)) + '</div>' +
      '<div class="stu-id"><h2 data-stu="field" data-k="姓名" data-v="' + esc(nm) + '" data-fa="copy">' +
      esc(nm) + '</h2><p>' + (sub || '未填学号与班级') + '</p>' +
      '<div class="stu-tags">' + tagsOf(s, g) + '</div></div></div>' +
      dormBar(s) + quickBlock(s) + gradeBlock(s, g) + remarkBlock(s) + fieldsBlock(s) +
      '<div class="stu-foot">字段来自导入的学籍表 · 想加减字段去「系统设置 → 字段设置」</div>';
  }

  /* ---------------------------------------------------------------- 打开 / 关闭 */
  function openStudentAt(idx, sid) {
    var s = studentAt(idx, sid);
    if (!s) {
      /* 走到这儿说明这一行对应的学生已经不在了（同步/删除正在同时发生）。
         与其静默失败，不如把情况说清楚，并让列表重画一次。 */
      toast('这名学生已经不在名单里了，正在刷新');
      try { API.render(true); } catch (e) {}
      return;
    }
    if (API.pushed) { try { API.pushed.fn; } catch (e) {} }
    close();
    /* 弹层（.mb-sheet z-index 201）盖在全屏页（.mb-page z-index 150）上面。
       从「某间宿舍」的床位表里点人进来时，如果不关弹层，详情页会被压在
       下面看不见 —— 点下去像没反应，这是最容易被当成「跳转坏了」的一处。 */
    try { API.closeSheet(); } catch (e) {}
    host = document.createElement('div');
    host.className = 'mb-page stu-page';
    host.innerHTML = '<div class="mb-page-bar">' +
      '<button class="mb-ibtn" data-stu="back" aria-label="返回">' + ico('back', 22) + '</button>' +
      '<div class="mb-page-t">学生详情</div>' +
      '<button class="mb-ibtn" data-stu="menu" aria-label="更多">' + ico('more', 20) + '</button>' +
      '</div><div class="mb-page-body" id="mbStuBody">' + body(s) + '</div>';
    document.body.appendChild(host);
    API._studentIdx = (typeof idx === 'number' && idx >= 0) ? idx : -1;
    API._studentId = sidOf(s);
    var b = document.getElementById('mbStuBody');
    if (b) b.scrollTop = 0;
  }
  function close() {
    if (host && host.parentNode) host.parentNode.removeChild(host);
    host = null;
    API._studentId = null;
    API._studentIdx = -1;
  }
  MB.openStudent = function (sid) { openStudentAt(-1, sid); };
  MB.openStudentAt = openStudentAt;
  MB.closeStudent = close;
  API.openStudentAt = openStudentAt;
  API.studentBack = function () {
    /* 用 host 判断「详情页到底开没开」。原来靠 _studentIdx < 0，
       但没打开过时它是 undefined，undefined < 0 为 false，于是这里会
       返回 true 把返回键吞掉 —— 搜索结果退不出去，看着像卡死。 */
    if (!host) return false;
    close();
    /* 从某间宿舍的床位表点进来的人，返回要回到那张床位表 —— 否则看完一个人
       就被扔回一整屏房间卡，还得重新找刚才那间。 */
    var f = API._restore;
    API._restore = null;
    if (typeof f === 'function') { try { f(); } catch (e) { console.warn('[mb] restore', e); } }
    return true;
  };

  /* ---------------------------------------------------------------- 动作 */
  function act(a, el) {
    var s = studentAt(API._studentIdx, API._studentId);
    if (!s) return;
    /* 统一走 studentBack：它会顺带兑现「回到上一处」（某间房的床位表 / 某个学生），
       直接 close() 会把这一层丢掉，返回就从「那间房」掉回「整栋楼」。 */
    if (a === 'back') { API.studentBack(); return; }
    if (a === 'menu') { menu(s); return; }
    if (a === 'grade-toggle') {
      var box = document.getElementById('mbStuGrades');
      if (!box) return;
      var on = box.hasAttribute('hidden');
      if (on) box.removeAttribute('hidden'); else box.setAttribute('hidden', '');
      el.classList.toggle('on', on);
      return;
    }
    if (a === 'save-remark') {
      var ta = document.getElementById('mbStuRemark');
      if (!ta) return;
      try {
        s['备注（保密）'] = ta.value;
        if (window.save) window.save();
        toast(ta.value.trim() ? '备注已保存' : '备注已清空');
      } catch (e) { toast('保存失败'); }
      return;
    }
    if (a === 'open-dorm') { jumpDorm(s); return; }
    if (a === 'quick') {
      var k = el.getAttribute('data-k'), v = el.getAttribute('data-v') || '';
      if (k === 'phone') { dial(v); return; }
      if (k === 'dorm') { jumpDorm(s); return; }
      if (k === 'sid') { copy(v, '学号已复制'); return; }
      if (k === 'todo') {
        /* 跳日程页 + 把这条待办填好 + 光标落到输入框。
           用户要的是「记下这件事」，不是「打开一个空白页自己再敲一遍」。 */
        close();
        if (MB.setTab) MB.setTab('schedule');
        var text = '跟进 ' + nameOf(s) + '（' + (str(s['班级']) || '班级未填') + '）';
        var tries = 0;
        (function focusLater() {
          var i = document.getElementById('mbTodoInput');
          if (i) {
            try {
              i.value = text;
              i.focus();
              i.dispatchEvent(new Event('input', { bubbles: true }));
              var len = i.value.length;
              try { i.setSelectionRange(len, len); } catch (e) {}
            } catch (e) {}
            toast('已填入待办，回车就存');
            return;
          }
          if (tries++ < 20) setTimeout(focusLater, 80);
        })();
        return;
      }
      copy(v, '已复制');
      return;
    }
    if (a === 'field') {
      var fk = el.getAttribute('data-k'), fv = el.getAttribute('data-v') || '',
          fa = el.getAttribute('data-fa');
      if (!fv) { toast('这一项是空的'); return; }
      if (fa === 'tel') { dial(fv); return; }
      if (fa === 'dorm') { jumpDorm(s); return; }
      if (fa === 'cls') {
        close();
        try {
          if (typeof API.gotoClass === 'function') API.gotoClass(fv);
          else { MB.tab = 'students'; API.render(true); }
        } catch (e) { console.warn(e); }
        toast('已按班级筛选：' + fv);
        return;
      }
      copy(fv, fk + ' 已复制');
    }
  }

  /* 去这间宿舍：先切页签，再弹出床位表；返回时回到这个人 */
  function jumpDorm(s) {
    var dk = '';
    try { dk = window.dormKey ? (window.dormKey(s) || '') : ''; } catch (e) {}
    if (!dk) { toast('这名学生没有登记宿舍'); return; }
    var me = { idx: API._studentIdx, sid: API._studentId };
    API._restore = function () { openStudentAt(me.idx, me.sid); };
    close();
    try { API.openRoom(dk); } catch (e) { API._restore = null; toast('打不开宿舍'); }
  }

  function menu(s) {
    API.openMenu(nameOf(s), [
      { icon: 'doc', label: '编辑档案', sub: '改字段、传照片', onClick: function () {
        try { window.openDetail(String(s['学号']), true); } catch (e) { toast('打不开编辑'); }
        /* 桌面弹窗里还写着「悬停可看名称」—— 手机上手指没有悬停，
           弹窗不在 #mainArea 里，接管页那套替换够不着它，这里补一次。 */
        setTimeout(function () {
          try { API.fixCopy && API.fixCopy(document.querySelector('.modal')); } catch (e) {}
        }, 60);
      } },
      { icon: 'share', label: '复制全部信息', sub: '粘贴到微信 / 文档', onClick: function () {
        var out = [];
        Object.keys(s).forEach(function (k) {
          var v = str(s[k]);
          if (!v || k.charAt(0) === '_') return;
          out.push(k + '：' + v);
        });
        copy(out.join('\n'), '已复制全部信息');
      } },
      { icon: 'trash', label: '删除这名学生', sub: '会先让你确认', onClick: function () {
        try { window.deleteStudent && window.deleteStudent(String(s['学号'])); } catch (e) { toast('删除失败'); }
      } }
    ]);
  }

  document.addEventListener('click', function (e) {
    var el = e.target && e.target.closest ? e.target.closest('[data-stu]') : null;
    if (el) { act(el.getAttribute('data-stu'), el); return; }
  });
})();
