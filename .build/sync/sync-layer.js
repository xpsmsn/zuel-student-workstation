/* 手机同步 · 桌面端界面层
 *
 * 只在 Tauri 桌面壳里生效（浏览器直接打开原型不会出现这个按钮）。
 * 绿色版双击即用：点右下角「手机同步」→ 起一个只监听局域网的临时服务 → 画二维码。
 */
(function () {
  var T = window.__TAURI__;
  if (!T || !T.core || typeof T.core.invoke !== 'function') return;
  var invoke = T.core.invoke;
  if (typeof qrcode !== 'function') {
    console.warn('[同步] 二维码组件没加载，跳过');
    return;
  }

  var mask = null;
  var timer = null;
  var running = false;

  function closePanel() {
    running = false;
    if (timer) { clearTimeout(timer); timer = null; }
    try { invoke('sync_stop'); } catch (e) {}
    if (mask && mask.parentNode) mask.parentNode.removeChild(mask);
    mask = null;
  }

  function poll() {
    if (!running) return;
    invoke('sync_poll').then(function (r) {
      if (!running) return;
      if (r && r.updated) {
        var st = document.getElementById('__sync_state');
        if (st) st.textContent = '手机已经把数据送过来了，重新载入…';
        setTimeout(function () { location.reload(); }, 700);
        return;
      }
      timer = setTimeout(poll, 1500);
    }).catch(function () {
      if (!running) return;
      timer = setTimeout(poll, 2500);
    });
  }

  function setState(text, color) {
    var st = document.getElementById('__sync_state');
    if (!st) return;
    st.textContent = text;
    st.style.color = color || '#016766';
  }

  function openPanel() {
    if (mask) return;
    running = true;

    mask = document.createElement('div');
    mask.style.cssText = 'position:fixed;left:0;top:0;right:0;bottom:0;background:rgba(0,0,0,.45);' +
      'z-index:100000;display:flex;align-items:center;justify-content:center;';

    var card = document.createElement('div');
    card.style.cssText = 'width:min(340px,86vw);max-height:86vh;overflow:auto;' +
      'background:#fff;border-radius:16px;padding:22px 22px 14px;' +
      'box-shadow:0 20px 50px rgba(0,0,0,.25);font-family:inherit;';
    card.innerHTML =
      '<div style="font-size:17px;font-weight:600;color:#1a1a1a;">手机同步</div>' +
      '<div style="font-size:12px;color:#777;line-height:1.7;margin-top:6px;">' +
      '两台设备连同一个 Wi-Fi，用手机上的工作台扫下面的码。' +
      '数据只在这个 Wi-Fi 里走，不经过网络。</div>' +
      '<div id="__sync_qr" style="margin:16px auto 10px;width:min(216px,62vw);aspect-ratio:1;' +
      'display:flex;align-items:center;justify-content:center;background:#f5f6f7;' +
      'border-radius:12px;font-size:12px;color:#999;overflow:hidden;">正在准备…</div>' +
      '<div id="__sync_addr" style="font-size:11px;color:#aaa;text-align:center;word-break:break-all;"></div>' +
      '<div id="__sync_state" style="font-size:12px;color:#016766;text-align:center;margin-top:10px;min-height:18px;">' +
      '等待手机扫码…</div>' +
      '<div id="__sync_close" style="margin-top:6px;text-align:center;padding:10px;border-radius:10px;' +
      'background:#f2f3f5;font-size:14px;color:#333;cursor:pointer;">关闭</div>';
    mask.appendChild(card);
    document.body.appendChild(mask);
    card.querySelector('#__sync_close').onclick = closePanel;

    var qrBox = document.getElementById('__sync_qr');
    var addr = document.getElementById('__sync_addr');

    invoke('sync_start').then(function (res) {
      if (!running) return;
      var url = (res && res.url) || '';
      if (!url) { setState('没能启动同步，请重试', '#c0392b'); return; }
      try {
        var qr = qrcode(0, 'M');
        qr.addData(url);
        qr.make();
        qrBox.innerHTML = qr.createImgTag(5, 4);
        var qrImg = qrBox.querySelector('img');
        if (qrImg) { qrImg.style.cssText = 'width:100%;height:100%;display:block;'; }
        qrBox.style.background = 'transparent';
      } catch (e) {
        qrBox.textContent = '二维码生成失败';
      }
      addr.textContent = url;
      if ((res.item || '').length) addr.textContent = res.ip + ':' + res.port;
      poll();
    }).catch(function (e) {
      var msg = (e && (e.message || e)) || '未知错误';
      setState('启动失败：' + msg, '#c0392b');
      if (qrBox) qrBox.textContent = '启动失败';
    });
  }

  /* 入口一：顶栏图标，和锁屏按钮并排。
     不再用右下角浮标——小屏会压住表格最后一行，视觉上也突兀。 */
  var PHONE_SVG = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
    'stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' +
    '<rect x="6.5" y="2.5" width="11" height="19" rx="2.5"/>' +
    '<path d="M10.5 18.5h3"/><path d="M9 6.2h6"/></svg>';

  function mountTop() {
    if (document.getElementById('__sync_top')) return;
    /* 锚点：顶栏最后一个图标按钮右侧。
       v2.4.9 把锁屏按钮删了，这里还在找 lockBtn，
       找不到就 return，冷登登把整个顶栏入口干掉了。
       改成按优先级找现存按钮，都不在就往父容器里追加。 */
    var anchor = document.getElementById('themeCycle') ||
                 document.getElementById('sideToggle');
    var host = anchor ? anchor.parentNode : document.querySelector('.top-bar');
    if (!host) return;
    var top = document.createElement('button');
    top.id = '__sync_top';
    top.className = 'icon-btn';
    top.title = '手机同步：扫码把最新名单取到手机上';
    top.setAttribute('aria-label', '手机同步');
    top.innerHTML = PHONE_SVG;
    top.onclick = openPanel;
    if (anchor) host.insertBefore(top, anchor.nextSibling);
    else host.appendChild(top);
  }

  /* 入口二：侧栏「手机同步」。侧栏是每次重绘的，用观察器跟着补。 */
  function mountSide() {
    var sb = document.getElementById('sidebar');
    if (!sb || !sb.firstChild) return;
    if (document.getElementById('__sync_side')) return;
    var item = document.createElement('div');
    item.id = '__sync_side';
    item.className = 'side-item';
    item.title = '手机同步：扫码把最新名单取到手机上';
    item.innerHTML = PHONE_SVG + '<span class="s-txt">手机同步</span>';
    item.onclick = openPanel;
    /* 插到「系统设置」前面，而不是丢到侧栏最底下。
       侧栏是 innerHTML 整体重绘的，所以每次都要重新找一遍。 */
    var ref = null;
    var all = sb.querySelectorAll('.side-item');
    for (var i = 0; i < all.length; i++) {
      var t = all[i].querySelector('.s-txt');
      if (t && t.textContent.trim() === '系统设置') { ref = all[i]; break; }
    }
    if (ref) sb.insertBefore(item, ref);
    else sb.appendChild(item);
  }

  function mount() {
    mountTop();
    mountSide();
    var sb = document.getElementById('sidebar');
    if (sb && window.MutationObserver) {
      new MutationObserver(function () { mountSide(); }).observe(sb, { childList: true });
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', mount);
  } else {
    mount();
  }
})();
