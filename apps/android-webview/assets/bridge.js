/* 鹿晓南工作台 · 安卓壳桥接
 * 在页面脚本之前加载：补出桌面端 __TAURI__ 的 invoke，并接管 <a download> 的落盘。
 * 命令语义与 app/src-tauri/src/lib.rs 保持一致（数据目录、下载目录、链接白名单）。
 */
(function () {
  if (window.__TAURI__ || !window.AndroidNative) return;
  var N = window.AndroidNative;

  function invoke(cmd, args) {
    return new Promise(function (resolve, reject) {
      var raw;
      try {
        raw = N.invoke(cmd, JSON.stringify(args || {}));
      } catch (e) {
        reject('桥接调用失败');
        return;
      }
      var r;
      try {
        r = JSON.parse(raw);
      } catch (e) {
        reject('桥接返回异常');
        return;
      }
      if (!r.ok) {
        reject(r.e || '操作失败');
        return;
      }
      var v = r.v;
      if (v === null || v === undefined) {
        resolve(cmd === 'load_data_file' ? null : undefined);
        return;
      }
      resolve(v);
    });
  }

  window.__TAURI__ = { core: { invoke: invoke }, __isShell: 'android' };

  /* ---------------- 剪贴板交给系统 ----------------
     WebView 里 navigator.clipboard 常被拒（无手势 / 页面被判定不安全），
     失败后页面会退到 execCommand，而它在 WebView 里也常返回 false ——
     表现就是「复制失败」。这里直接把 writeText 换成走原生，页面代码不用改。 */
  try {
    var clip = {
      writeText: function (t) {
        return new Promise(function (res, rej) {
          var raw;
          try { raw = N.copyText(String(t == null ? '' : t)); } catch (e) { rej(e); return; }
          var r = null;
          try { r = JSON.parse(raw); } catch (e) {}
          if (r && r.ok) res(); else rej((r && r.e) || '复制失败');
        });
      },
      readText: function () { return Promise.reject('不支持'); }
    };
    /* clipboard 是 Navigator 原型上的 getter，直接改实例多数浏览器会静默失败，
       所以往原型上覆盖；两步都试，失败也不影响页面（copyPlain 里还有一条原生路径）。 */
    try { Object.defineProperty(navigator, 'clipboard', { value: clip, configurable: true, writable: true }); } catch (e1) {}
    if (!navigator.clipboard || navigator.clipboard.writeText !== clip.writeText) {
      try {
        Object.defineProperty(window.Navigator.prototype, 'clipboard', {
          get: function () { return clip; }, configurable: true
        });
      } catch (e2) { console.warn('[壳] 剪贴板接管失败', e2); }
    }
  } catch (e) { console.warn('[壳] 剪贴板接管失败', e); }

  /* ---------------- blob:/data: 下载交给原生保存到「下载/鹿晓南工作台」 ---------------- */
  function deliver(a) {
    var href = a.href || '';
    if (!/^(blob:|data:)/.test(href)) return false;
    var name = a.getAttribute('download') || '导出文件';
    fetch(href).then(function (r) {
      return r.blob();
    }).then(function (b) {
      var fr = new FileReader();
      fr.onload = function () {
        var s = String(fr.result);
        var i = s.indexOf(',');
        if (i < 0) return;
        /* 交互层（shell-ux.js）负责权限说明与「打开 / 所在目录」结果条；
           它没加载时退回最直接的保存，至少不丢文件。 */
        if (typeof window.__uxDownload === 'function') {
          window.__uxDownload(name, s.slice(i + 1), b.type || '');
        } else {
        N.saveBase64(name, s.slice(i + 1), b.type || '');
        }
      };
      fr.readAsDataURL(b);
    }).catch(function () {
      if (typeof window.__uxToast === 'function') window.__uxToast('导出没成功：没能读到要保存的内容');
    });
    return true;
  }

  var nativeClick = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    if (this.hasAttribute('download') && deliver(this)) return;
    return nativeClick.apply(this, arguments);
  };

  document.addEventListener('click', function (ev) {
    var el = ev.target;
    while (el && el.tagName !== 'A') el = el.parentNode;
    if (!el || !el.hasAttribute || !el.hasAttribute('download')) return;
    if (deliver(el)) {
      ev.preventDefault();
      ev.stopPropagation();
    }
  }, true);
})();
