/* 鹿晓南工作台 · 安卓壳交互层
 *
 * 只在壳里生效（__TAURI__.__isShell）。负责四件事：
 *   ① 系统返回键分层关闭（先问页面，页面说没得关才轮到退出）
 *   ② 导出落地后的「结果条」：打开 / 所在目录，8 秒常驻
 *   ③ 长任务的忙碌遮罩与防重复点击
 *   ④ 数据读不出来时的降级提示（不再静默换成演示数据）
 *
 * 页面本身（workstation.html）与桌面端共用，这里不改业务逻辑，只补交互。
 */
(function () {
  var T = window.__TAURI__;
  if (!T || !T.__isShell) return;
  var N = window.AndroidNative;
  if (!N) return;

  var $ = function (id) { return document.getElementById(id); };
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c];
    });
  }
  /* 页面有自己的 toast()，页面没准备好时退回自建提示 */
  function say(msg) {
    try {
      if (typeof toast === 'function') { toast(msg); return; }
    } catch (e) { }
    var t = $('toast');
    if (t) {
      t.textContent = msg;
      t.classList.add('show');
      clearTimeout(t._h);
      t._h = setTimeout(function () { t.classList.remove('show'); }, 2200);
      return;
    }
    var c = $('__ux_toast');
    if (!c) {
      c = document.createElement('div');
      c.id = '__ux_toast';
      c.style.cssText = 'position:fixed;left:50%;bottom:96px;transform:translateX(-50%);background:#22333a;' +
        'color:#fff;padding:10px 16px;border-radius:8px;font-size:13px;z-index:9997;max-width:86vw;text-align:center;';
      document.body.appendChild(c);
    }
    c.textContent = msg;
    c.style.opacity = '1';
    clearTimeout(c._h);
    c._h = setTimeout(function () { c.style.opacity = '0'; }, 2400);
  }
  window.__uxToast = say;

  /* ================================================================
     ① 返回键：从最上层往下问
     ================================================================ */
  var hist = [];
  var lastView = '';
  var suppress = false;

  function view() {
    try { return String(S.view || 'students'); } catch (e) { return 'students'; }
  }
  function has(id) {
    var el = $(id);
    return !!(el && el.innerHTML && el.innerHTML.trim().length > 0);
  }
  function sidebarOpen() {
    var sb = $('sidebar');
    return !!(sb && sb.classList.contains('open'));
  }
  function isHome(v) { return v === 'students' || v === 'list'; }

  function gotoView(v) {
    suppress = true;
    try {
      S.view = v;
      renderSidebar();
      renderMain();
    } catch (e) {
    } finally {
      suppress = false;
      lastView = v;
    }
  }

  /* 记录视图切换，供返回键回退（只记最近 12 层） */
  function trackViews() {
    var fn = window.renderMain;
    if (typeof fn !== 'function' || fn.__uxTracked) return;
    var wrapped = function () {
      if (!suppress) {
        var v = view();
        if (lastView && v !== lastView) {
          hist.push(lastView);
          if (hist.length > 12) hist.shift();
        }
        lastView = v;
      }
      return fn.apply(this, arguments);
    };
    wrapped.__uxTracked = 1;
    window.renderMain = wrapped;
    lastView = view();
  }

  window.__androidBack = function () {
    try {
      /* 移动端界面层自己有一叠状态（弹层 / 搜索 / 二级页 / 多选 / 非首屏 tab），
         它比页面更清楚「上一步是什么」，所以先问它。 */
      if (window.__MB && typeof window.__MB.back === 'function' && window.__MB.back() === true) return true;
      if (window.__scanClose && window.__scanClose() === true) return true;   // 扫码面板
      if (busyEl) return true;                                                // 正在导入/同步，先别退
      if (typeof _locked !== 'undefined' && _locked) return true;             // 锁屏：只吞掉，不退出
      if (has('confirmRoot')) { closeConfirm(); return true; }                // 确认框 / 说明框
      if (has('modalRoot')) { closeModal(); return true; }                    // 学生详情、导入向导等
      if (sidebarOpen()) { closeSidebar(); return true; }                     // 窄屏抽屉
      var v = view();
      if (!isHome(v)) {
        var prev = hist.length ? hist.pop() : 'list';
        gotoView(prev);
        return true;
      }
      return false;                                                           // 交给原生：双击退出
    } catch (e) {
      return false;
    }
  };

  /* ================================================================
     ② 导出结果条
     ================================================================ */
  var resultTimer = 0;

  function showResult(r) {
    var host = $('toastStack');
    if (!host) host = document.body;
    var old = $('__ux_result');
    if (old && old.parentNode) old.parentNode.removeChild(old);

    /* 记住这一份，供「我的 → 分享导出的文件」直接发出去 */
    try { window.__lastSaved = r.name || ''; } catch (e) {}
    var el = document.createElement('div');
    el.id = '__ux_result';
    el.className = 'undo-bar show';
    el.setAttribute('role', 'status');
    el.setAttribute('aria-live', 'polite');
    el.style.maxWidth = 'min(540px, calc(100vw - 24px))';
    el.style.flexWrap = 'wrap';
    el.style.padding = '10px 10px 10px 16px';

    var text = '<span style="flex:1 1 100%;min-width:0;line-height:1.5">' +
      '<b>已保存</b> · ' + esc(r.name) +
      (r.shared === false
        ? '<br><span style="opacity:.75;font-size:11px">系统没给存储权限，文件放在应用内，可从这里打开</span>'
        : '') +
      '</span>';

    el.innerHTML = text +
      '<button class="undo-btn" type="button" data-act="open">打开</button>' +
      '<button class="undo-btn" type="button" data-act="share">分享</button>' +
      '<button class="undo-btn" type="button" data-act="dir">所在目录</button>' +
      '<span class="undo-close" role="button" aria-label="关闭" data-act="close">×</span>';

    el.addEventListener('click', function (ev) {
      var t = ev.target;
      var act = t && t.getAttribute ? t.getAttribute('data-act') : '';
      if (act === 'open') {
        var res = null;
        try { res = N.openSaved(r.uri, r.mime); } catch (e) { res = null; }
        var good = false;
        try { good = JSON.parse(res || '').ok === true; } catch (e) { good = false; }
        if (good) {
          hideResult();
        } else {
          say('没有能打开这种文件的应用，可以从「所在目录」找到它');
        }
      } else if (act === 'share') {
        var res2 = '{"ok":false}';
        try { res2 = N.shareFile(r.name) || '{"ok":false}'; } catch (e) { }
        var okShare = false;
        try { okShare = JSON.parse(res2).ok === true; } catch (e) { okShare = false; }
        if (okShare) hideResult();
        else say('这台手机没有可分享的应用');
      } else if (act === 'dir') {
        try { N.openDownloadsDir(); } catch (e) { }
      } else if (act === 'close') {
        hideResult();
      }
    });

    if (host === document.body) {
      el.style.position = 'fixed';
      el.style.left = '12px';
      el.style.right = '12px';
      el.style.bottom = '26px';
      el.style.zIndex = '520';
      el.style.margin = '0 auto';
    } else if (host.firstChild) {
      host.insertBefore(el, host.firstChild);
    } else {
      host.appendChild(el);
    }

    clearTimeout(resultTimer);
    resultTimer = setTimeout(hideResult, 9000);
  }

  function hideResult() {
    clearTimeout(resultTimer);
    var el = $('__ux_result');
    if (el && el.parentNode) el.parentNode.removeChild(el);
  }

  /* ================================================================
     ②b 导出的权限与落盘
     ================================================================ */
  var pendingSave = null;
  var askEl = null;

  function needPermission() {
    try { return String(N.needsWritePermission()) === '1'; } catch (e) { return false; }
  }

  window.__uxDownload = function (name, b64, mime) {
    var job = { name: name || '导出文件', b64: b64, mime: mime || '' };
    if (!needPermission()) { doSave(job); return; }
    askStorage(job);
  };

  function askStorage(job) {
    pendingSave = job;
    if (askEl) return;
    askEl = document.createElement('div');
    askEl.id = '__ux_ask';
    askEl.style.cssText = 'position:fixed;left:0;top:0;right:0;bottom:0;background:rgba(0,0,0,.45);' +
      'z-index:9996;display:flex;align-items:center;justify-content:center;padding:18px;';
    askEl.innerHTML =
      '<div style="width:min(400px,94vw);background:#fff;border-radius:14px;padding:20px 18px 14px;' +
      'box-shadow:0 18px 44px rgba(0,0,0,.28);">' +
      '<div style="font-size:16px;font-weight:600;color:#1a1a1a;">导出到「下载」目录需要存储权限</div>' +
      '<div style="font-size:13px;color:#5a6668;line-height:1.8;margin:10px 0 4px;">' +
      '允许后，导出的文件会出现在手机的<b>下载/鹿晓南工作台</b>里，方便用微信或邮件发出去。<br>' +
      '不授权也能导出：文件会放在本应用自己的目录，从「所在目录」也能找到。</div>' +
      '<div style="display:flex;gap:10px;margin-top:16px;">' +
      '<button id="__ux_ask_priv" style="flex:1;min-height:44px;border:1px solid #d8dcde;background:#fff;' +
      'border-radius:10px;font-size:14px;color:#333;">不用了，存应用内</button>' +
      '<button id="__ux_ask_ok" style="flex:1;min-height:44px;border:0;background:#016766;color:#fff;' +
      'border-radius:10px;font-size:14px;font-weight:600;">允许</button></div></div>';
    document.body.appendChild(askEl);

    askEl.querySelector('#__ux_ask_ok').onclick = function () {
      closeAsk();
      pendingSave = job;
      try { N.requestWritePermission(); } catch (e) { doSave(job); }
    };
    askEl.querySelector('#__ux_ask_priv').onclick = function () {
      closeAsk();
      doSave(job);
      say('这次存到应用内，允许权限后可放进「下载」');
    };
  }

  function closeAsk() {
    if (askEl && askEl.parentNode) askEl.parentNode.removeChild(askEl);
    askEl = null;
  }

  /* 系统权限框的结果由原生回调回来 */
  window.__onStoragePerm = function (ok) {
    var job = pendingSave;
    pendingSave = null;
    if (!job) return;
    doSave(job);
    if (!ok) say('没给存储权限，文件已存到应用内');
  };

  function doSave(job) {
    var raw = null, r = null;
    try { raw = N.saveBase64Sync(job.name, job.b64, job.mime); } catch (e) { raw = null; }
    try { r = JSON.parse(raw || ''); } catch (e) { r = null; }
    if (!r || !r.ok) {
      say('没存成：' + (r && r.e ? r.e : '可能是存储空间不够'));
      return;
    }
    showResult(r);
  }

  /* ================================================================
     ③ 忙碌遮罩（导入这类同步耗时操作）
     ================================================================ */
  var busyEl = null;
  var styleDone = false;

  function ensureStyle() {
    if (styleDone) return;
    styleDone = true;
    var st = document.createElement('style');
    st.textContent =
      '@keyframes __uxspin{to{transform:rotate(360deg)}}' +
      '#__ux_busy{position:fixed;left:0;top:0;right:0;bottom:0;background:rgba(246,248,248,.82);' +
      'z-index:9998;display:flex;align-items:center;justify-content:center;}' +
      '#__ux_busy .bx{display:flex;align-items:center;gap:12px;background:#fff;border-radius:12px;' +
      'padding:16px 20px;box-shadow:0 12px 32px rgba(0,0,0,.14);font-size:14px;color:#22333a;max-width:86vw;}' +
      '#__ux_busy .sp{width:20px;height:20px;border:2.5px solid #cfe0e1;border-top-color:#016766;' +
      'border-radius:50%;animation:__uxspin .8s linear infinite;flex:none;}';
    document.head.appendChild(st);
  }

  function busy(text) {
    if (busyEl) return;
    ensureStyle();
    busyEl = document.createElement('div');
    busyEl.id = '__ux_busy';
    busyEl.setAttribute('role', 'alert');
    busyEl.innerHTML = '<div class="bx"><div class="sp"></div><div>' + esc(text || '正在处理…') + '</div></div>';
    document.body.appendChild(busyEl);
  }

  function unbusy() {
    if (busyEl && busyEl.parentNode) busyEl.parentNode.removeChild(busyEl);
    busyEl = null;
  }
  window.__busy = busy;
  window.__unbusy = unbusy;

  /* 给同步耗时的入口套一层遮罩：先让遮罩画出来，再跑原函数 */
  function wrapTask(name, label) {
    var fn = window[name];
    if (typeof fn !== 'function' || fn.__uxBusy) return false;
    var w = function () {
      if (busyEl) return undefined;                 // 已经在跑，忽略重复点击
      busy(typeof label === 'function' ? label() : label);
      var self = this, args = arguments;
      setTimeout(function () {
        try { return fn.apply(self, args); }
        finally { unbusy(); }
      }, 50);
    };
    w.__uxBusy = 1;
    window[name] = w;
    return true;
  }

  function importLabel() {
    try {
      var n = (typeof importState !== 'undefined' && importState && importState.rows)
        ? importState.rows.length : 0;
      return n ? ('正在导入 ' + n + ' 行…') : '正在导入…';
    } catch (e) { return '正在导入…'; }
  }

  function installWraps(tries) {
    var a = wrapTask('doImport', importLabel);
    var b = wrapTask('doImportGrades', '正在导入成绩…');
    if (a || b) return;
    if (tries > 0) setTimeout(function () { installWraps(tries - 1); }, 300);
  }

  /* ================================================================
     ④ 数据没读出来时的降级提示
     ================================================================ */
  function markSeen() {
    try { localStorage.setItem('cw_seen_real', '1'); } catch (e) { }
  }
  function seen() {
    try { return localStorage.getItem('cw_seen_real') === '1'; } catch (e) { return false; }
  }

  function checkDegraded() {
    try {
      var bs = (typeof S !== 'undefined' && Array.isArray(S.batches)) ? S.batches : [];
      var real = bs.some(function (b) { return b && !b.demo && b.students && b.students.length; });
      if (real) { markSeen(); return; }
      var demoOnly = bs.length === 1 && bs[0] && bs[0].demo;
      if (demoOnly && seen()) showDegraded();
    } catch (e) { }
  }

  function showDegraded() {
    if ($('__ux_degraded')) return;
    var bar = $('batchBar');
    if (!bar || !bar.parentNode) return;
    var el = document.createElement('div');
    el.id = '__ux_degraded';
    el.setAttribute('role', 'alert');
    el.style.cssText = 'display:flex;flex-wrap:wrap;align-items:center;gap:10px;padding:10px 14px;' +
      'background:#FFF6E5;border-bottom:1px solid #F0D9A8;font-size:13px;color:#7A5B12;line-height:1.6;';
    el.innerHTML =
      '<span style="flex:1 1 220px;min-width:0;">' +
      '<b>本机数据没能读出来</b>，当前显示的是演示数据。你之前的名单还在本机备份里，别在这个状态下继续录入。' +
      '</span>' +
      '<button type="button" id="__ux_deg_restore" style="min-height:36px;padding:0 14px;border:1px solid #D9BC77;' +
      'background:#fff;border-radius:8px;font-size:13px;color:#7A5B12;">从备份恢复</button>' +
      '<button type="button" id="__ux_deg_close" style="min-height:36px;padding:0 12px;border:0;background:transparent;' +
      'font-size:13px;color:#8A6A1F;text-decoration:underline;">先这样用</button>';
    bar.parentNode.insertBefore(el, bar.nextSibling);

    el.querySelector('#__ux_deg_restore').onclick = function () {
      try { S.view = 'backuphistory'; renderSidebar(); renderMain(); } catch (e) { }
    };
    el.querySelector('#__ux_deg_close').onclick = function () {
      if (el.parentNode) el.parentNode.removeChild(el);
    };
  }

  /* ================================================================
     启动：装钩子、报到位
     ================================================================ */
  function boot() {
    trackViews();
    installWraps(10);
    setTimeout(checkDegraded, 1800);
    document.addEventListener('visibilitychange', function () {
      if (!document.hidden) { checkDegraded(); trackViews(); }
    });
    /* 页面画出来了：撤掉原生启动占位 */
    setTimeout(function () {
      try { N.ready(); } catch (e) { }
    }, 260);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', function () {
      /* 页面的脚本在同一轮解析里，DOMContentLoaded 时函数都已就位 */
      setTimeout(boot, 0);
    });
  } else {
    setTimeout(boot, 0);
  }

  window.addEventListener('load', function () {
    setTimeout(function () { try { N.ready(); } catch (e) { } }, 200);
  });
})();
