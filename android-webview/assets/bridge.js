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
