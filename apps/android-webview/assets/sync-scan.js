/* 鹿晓南工作台 · 手机端「扫码同步」
 *
 * 与桌面端 .build/sync/sync-layer.js 配成一对：
 * 电脑上点「手机同步」→ 起局域网临时服务 → 画二维码（http://ip:端口/s/口令）；
 * 这里用摄像头扫码 → 取 /summary 与 /data → 覆盖手机上的名单与成绩。
 *
 * 只在安卓壳里生效（window.__TAURI__.__isShell），桌面端仍走 sync-layer。
 * 相机画面用 getUserMedia，解码用 jsQR，纯 JS、无原生库。
 */
(function () {
  var T = window.__TAURI__;
  if (!T || !T.__isShell) return;
  var N = window.AndroidNative;
  if (!N) return;

  var SCAN_SVG = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
    'stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' +
    '<path d="M4 8V5.5A1.5 1.5 0 0 1 5.5 4H8"/><path d="M16 4h2.5A1.5 1.5 0 0 1 20 5.5V8"/>' +
    '<path d="M20 16v2.5a1.5 1.5 0 0 1-1.5 1.5H16"/><path d="M8 20H5.5A1.5 1.5 0 0 1 4 18.5V16"/>' +
    '<path d="M4 12h16"/></svg>';

  var mask = null, video = null, canvas = null, stream = null, raf = 0, closed = true;

  /* ---------------- 入口：顶栏「扫码同步」图标 ---------------- */
  function mount() {
    if (document.getElementById('__scan_top')) return;
    /* 锚点优先用「锁屏」按钮，它没了就退到「显示模式」按钮 ——
       2.4.9 把锁屏整个删掉了，写死 lockBtn 会让扫码入口直接消失。 */
    var anchor = document.getElementById('lockBtn') || document.getElementById('themeCycle');
    if (!anchor || !anchor.parentNode) return;
    var b = document.createElement('button');
    b.id = '__scan_top';
    b.className = 'icon-btn';
    b.title = '扫码同步：扫电脑上「手机同步」的二维码，取最新名单';
    b.setAttribute('aria-label', '扫码同步');
    b.innerHTML = SCAN_SVG;
    b.onclick = openPanel;
    anchor.parentNode.insertBefore(b, anchor);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', mount);
  } else {
    mount();
  }

  /* ---------------- 面板 ---------------- */
  function openPanel() {
    if (mask) return;
    closed = false;
    mask = document.createElement('div');
    mask.style.cssText = 'position:fixed;left:0;top:0;right:0;bottom:0;background:rgba(0,0,0,.55);' +
      'z-index:100001;display:flex;align-items:center;justify-content:center;padding:16px;';

    var card = document.createElement('div');
    card.style.cssText = 'width:min(360px,92vw);max-height:92vh;overflow:auto;background:#fff;' +
      'border-radius:16px;padding:18px 18px 14px;box-shadow:0 20px 50px rgba(0,0,0,.3);font-family:inherit;';
    card.innerHTML =
      '<div style="font-size:17px;font-weight:600;color:#1a1a1a;">扫码同步</div>' +
      '<div style="font-size:12px;color:#777;line-height:1.7;margin:6px 0 12px;">' +
      '电脑上打开工作台 → 点「手机同步」→ 手机和电脑连同一个 Wi-Fi → 扫电脑上的二维码。' +
      '数据只在局域网里走，不经过任何服务器。</div>' +
      '<div id="__scan_stage" style="position:relative;width:100%;aspect-ratio:1;background:#111;' +
      'border-radius:12px;overflow:hidden;display:flex;align-items:center;justify-content:center;">' +
      '<div id="__scan_hint" style="color:#ccc;font-size:12px;text-align:center;padding:0 18px;line-height:1.7;">' +
      '正在打开相机…</div></div>' +
      '<div id="__scan_state" style="font-size:12px;color:#2F6BFF;text-align:center;margin-top:10px;min-height:18px;">' +
      '把二维码放进画面里</div>' +
      '<div style="display:flex;gap:8px;margin-top:10px;">' +
      '<input id="__scan_url" inputmode="url" placeholder="或手动输入 http://192.168.1.8:51234/s/…" ' +
      'style="flex:1;min-width:0;border:1px solid #d8dcde;border-radius:10px;padding:9px 10px;font-size:12px;">' +
      '<button id="__scan_go" style="flex:none;border:0;border-radius:10px;padding:9px 14px;font-size:13px;' +
      'background:#2F6BFF;color:#fff;">连接</button></div>' +
      '<div id="__scan_actions" style="display:none;gap:8px;margin-top:10px;"></div>' +
      '<div id="__scan_close" style="margin-top:10px;text-align:center;padding:10px;border-radius:10px;' +
      'background:#f2f3f5;font-size:14px;color:#333;">关闭</div>';
    mask.appendChild(card);
    document.body.appendChild(mask);
    card.querySelector('#__scan_close').onclick = closePanel;
    card.querySelector('#__scan_go').onclick = function () {
      var v = (document.getElementById('__scan_url').value || '').trim();
      if (!v) { setState('先填电脑上显示的地址', '#c0392b'); return; }
      connect(v);
    };

    startCamera();
  }

  function setState(text, color) {
    var el = document.getElementById('__scan_state');
    if (!el) return;
    el.textContent = text;
    el.style.color = color || '#2F6BFF';
  }

  /* 返回键优先关面板：壳层会先问这个（见 shell-ux.js） */
  window.__scanClose = function () {
    if (!mask) return false;
    closePanel();
    return true;
  };

  function closePanel() {
    closed = true;
    stopCamera();
    if (mask && mask.parentNode) mask.parentNode.removeChild(mask);
    mask = null;
  }

  /* ---------------- 相机 ---------------- */
  function startCamera() {
    var stage = document.getElementById('__scan_stage');
    if (!stage) return;
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      showHint('这台设备不支持调用相机，请用下面的地址连接');
      return;
    }
    navigator.mediaDevices.getUserMedia({ audio: false, video: { facingMode: { ideal: 'environment' } } })
      .then(function (s) {
        if (closed) { s.getTracks().forEach(function (t) { t.stop(); }); return; }
        stream = s;
        var hint = document.getElementById('__scan_hint');
        if (hint) hint.style.display = 'none';
        video = document.createElement('video');
        video.setAttribute('playsinline', 'true');
        video.setAttribute('muted', 'true');
        video.muted = true;
        video.style.cssText = 'width:100%;height:100%;object-fit:cover;display:block;';
        stage.appendChild(video);
        video.srcObject = s;
        var p = video.play();
        if (p && p.catch) p.catch(function () {});
        canvas = document.createElement('canvas');
        video.addEventListener('loadedmetadata', function () { tick(); });
      })
      .catch(function (e) {
        var denied = (e && e.name) === 'NotAllowedError';
        showHint(denied ? '相机没打开：本应用还没拿到相机权限' : '相机没打开：这台设备暂时用不了摄像头');
        setState('按下面的按钮处理，或直接用地址连接', '#c0392b');
        showActions(denied);
      });
  }

  /* 相机失败后的出口：去设置 / 重试，两种情况都保留「用地址连接」 */
  function showActions(denied) {
    var box = document.getElementById('__scan_actions');
    if (!box) return;
    box.style.display = 'flex';
    box.innerHTML = '';

    function mk(text, primary, fn) {
      var b = document.createElement('button');
      b.type = 'button';
      b.textContent = text;
      b.style.cssText = 'flex:1;min-height:44px;border-radius:10px;font-size:13px;' +
        (primary ? 'border:0;background:#2F6BFF;color:#fff;font-weight:600;'
                 : 'border:1px solid #d8dcde;background:#fff;color:#333;');
      b.onclick = fn;
      box.appendChild(b);
      return b;
    }

    if (denied) {
      mk('去设置开启相机', true, function () {
        try { N.openAppSettings(); }
        catch (e) { setState('打不开系统设置，请手动到「设置 → 应用」里开启', '#c0392b'); }
      });
      mk('重试相机', false, retryCamera);
    } else {
      mk('重试相机', true, retryCamera);
    }
    mk('用地址连接', false, function () {
      var i = document.getElementById('__scan_url');
      if (i) { i.focus(); setState('把电脑上显示的地址粘到这里'); }
    });
  }

  function retryCamera() {
    var stage = document.getElementById('__scan_stage');
    var box = document.getElementById('__scan_actions');
    if (box) { box.style.display = 'none'; box.innerHTML = ''; }
    if (stage) {
      var v = stage.querySelector('video');
      if (v && v.parentNode) v.parentNode.removeChild(v);
    }
    showHint('正在打开相机…');
    setState('把二维码放进画面里');
    startCamera();
  }

  /* 原生权限框的结果（onRequestPermissionsResult 回调到这里） */
  window.__onCameraPerm = function (ok) {
    if (!mask || ok) return;
    showHint('相机没打开：本应用还没拿到相机权限');
    setState('按下面的按钮处理，或直接用地址连接', '#c0392b');
    showActions(true);
  };

  function showHint(msg) {
    var h = document.getElementById('__scan_hint');
    if (h) { h.style.display = 'block'; h.textContent = msg; }
  }

  function stopCamera() {
    if (raf) { cancelAnimationFrame(raf); raf = 0; }
    if (stream) {
      stream.getTracks().forEach(function (t) { t.stop(); });
      stream = null;
    }
    video = null;
    canvas = null;
  }

  /* ---------------- 逐帧解码 ---------------- */
  var lastAt = 0;
  function tick() {
    if (closed || !video) return;
    raf = requestAnimationFrame(tick);
    var now = Date.now();
    if (now - lastAt < 120) return;          /* 约每秒 8 帧，省电 */
    lastAt = now;
    var w = video.videoWidth, h = video.videoHeight;
    if (!w || !h || !canvas) return;
    var scale = Math.min(1, 640 / Math.max(w, h));
    var cw = Math.round(w * scale), ch = Math.round(h * scale);
    if (canvas.width !== cw || canvas.height !== ch) { canvas.width = cw; canvas.height = ch; }
    var ctx = canvas.getContext('2d', { willReadFrequently: true });
    if (!ctx) return;
    ctx.drawImage(video, 0, 0, cw, ch);
    var img;
    try { img = ctx.getImageData(0, 0, cw, ch); } catch (e) { return; }
    var code = null;
    try {
      if (typeof window.jsQR === 'function') {
        code = window.jsQR(img.data, cw, ch, { inversionAttempts: 'dontInvert' });
      }
    } catch (e) { code = null; }
    if (code && code.data) {
      var text = String(code.data).trim();
      if (/^https?:\/\//i.test(text)) {
        stopCamera();
        setState('已扫到，正在取数据…');
        connect(text);
      } else {
        setState('这不是同步二维码，请扫电脑上「手机同步」那张', '#c0392b');
      }
    }
  }

  /* ---------------- 取数据 ---------------- */
  function normalizeBase(u) {
    var s = String(u || '').trim();
    if (!/^https?:\/\//i.test(s)) s = 'http://' + s;
    s = s.replace(/\/+$/, '');
    return s;
  }

  function httpGet(url) {
    return new Promise(function (resolve, reject) {
      var raw;
      try { raw = N.httpGet(url); } catch (e) { reject('取数据失败'); return; }
      var r;
      try { r = JSON.parse(raw); } catch (e) { reject('返回异常'); return; }
      if (!r.ok) { reject(r.e || '取数据失败'); return; }
      resolve(r.v || '');
    });
  }

  function connect(rawUrl) {
    var base = normalizeBase(rawUrl);
    if (!/^https?:\/\/[^\s/]+/.test(base)) { setState('地址不对，要以 http:// 开头', '#c0392b'); return; }
    setState('正在连接电脑…');
    var summary = null;
    httpGet(base + '/summary').then(function (txt) {
      try { summary = JSON.parse(txt); } catch (e) { summary = null; }
      return httpGet(base + '/data');
    }).then(function (raw) {
      closePanel();
      applyPayload(raw, summary);
    }).catch(function (e) {
      setState('连不上：' + (typeof e === 'string' ? e : '请确认电脑上的同步还开着、两台设备在同一个 Wi-Fi'),
        '#c0392b');
    });
  }

  /* ---------------- 落到界面 ---------------- */
  function applyPayload(raw, summary) {
    var d;
    try { d = JSON.parse(raw); } catch (e) {
      if (typeof toast === 'function') toast('电脑上的数据读不出来（不是有效 JSON）');
      return;
    }
    if (!d || !Array.isArray(d.batches)) {
      if (typeof toast === 'function') toast('这份数据里没有学生名单');
      return;
    }
    var nStu = d.batches.reduce(function (n, b) { return n + ((b.students && b.students.length) || 0); }, 0);
    var nGrd = d.batches.reduce(function (n, b) { return n + ((b.grades && b.grades.length) || 0); }, 0);
    var when = summary && summary.modified ? new Date(summary.modified) : null;
    var head = '<div style="font-size:13px;line-height:1.9;">' +
      '电脑上共 <b>' + d.batches.length + '</b> 个批次、<b>' + nStu + '</b> 名学生、<b>' + nGrd + '</b> 条成绩' +
      (when ? '<br>数据时间：' + when.getFullYear() + '-' + pad2(when.getMonth() + 1) + '-' + pad2(when.getDate()) +
        ' ' + pad2(when.getHours()) + ':' + pad2(when.getMinutes()) : '') +
      '<br><br><b>名单与成绩以电脑为准</b>，手机上改过的备注、关注等会按电脑上的覆盖；' +
      '手机上的待办、链接、模板不动。</div>';

    if (typeof askConfirm !== 'function' || typeof S === 'undefined') {
      if (typeof toast === 'function') toast('页面还没准备好，请重试');
      return;
    }

    askConfirm({
      title: '从电脑同步',
      danger: true,
      okText: '覆盖手机数据',
      html: head,
      onOk: function () {
        /* A4：和删除类操作同等保护 —— 覆盖前留 30 秒快照 */
        if (typeof snapshotForUndo === 'function') snapshotForUndo('从电脑同步');
        S.batches = d.batches;
        S.activeBatchId = d.activeBatchId || null;
        if (Array.isArray(d.savedFilters)) S.savedFilters = d.savedFilters;
        if (d.dormCap) S.dormCap = d.dormCap;
        if (d.listCols !== undefined) S.listCols = d.listCols;
        if (Array.isArray(d.hiddenFields)) S.hiddenFields = d.hiddenFields;
        if (Array.isArray(d.customFields)) S.customFields = d.customFields;
        if (d.awards && typeof d.awards === 'object') S.awards = d.awards;
        if (window.selRows && typeof selRows.clear === 'function') selRows.clear();
        try {
          if (S.activeBatchId && S.batches.some(function (b) { return b.id === S.activeBatchId; })) {
            attachBatch(S.activeBatchId);
          } else if (S.batches.length) {
            attachBatch(S.batches[0].id);
          } else {
            S.activeBatchId = null; S.students = []; S.grades = [];
            if (typeof invalidateGradeMap === 'function') invalidateGradeMap();
          }
        } catch (e) {}
        save();
        /* 不整页刷新：刷新会把撤销条一起冲掉，也让人以为应用重启了。
           按同步后的状态重画这三块即可。 */
        try {
          if (typeof renderBatchBar === 'function') renderBatchBar();
          if (typeof renderSidebar === 'function') renderSidebar();
          if (typeof renderMain === 'function') renderMain();
        } catch (e) { }
        if (typeof toast === 'function') toast('已同步 ' + nStu + ' 名学生，30 秒内可撤销');
      }
    });
  }

  function pad2(n) { return (n < 10 ? '0' : '') + n; }
})();
