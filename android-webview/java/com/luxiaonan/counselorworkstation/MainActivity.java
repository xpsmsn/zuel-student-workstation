package com.luxiaonan.counselorworkstation;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.AlertDialog;
import android.app.DownloadManager;
import android.content.ContentValues;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.MediaStore;
import android.util.Base64;
import android.view.ViewGroup;
import android.webkit.JavascriptInterface;
import android.webkit.PermissionRequest;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.widget.Toast;

import org.json.JSONObject;

import java.io.ByteArrayInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * 鹿晓南工作台 · 安卓 WebView 壳。
 *
 * 界面与逻辑复用仓库根目录的 workstation.html（桌面端同一份，单文件自包含），
 * 原生侧只提供桌面端 __TAURI__ 的 7 个命令：数据读写、打开外链、下载管理等。
 * 因此不需要 ArkUI 引擎，APK 不含任何 .so，任意 ABI（armv7/arm64/x86）与平板都能装。
 */
public class MainActivity extends Activity {

    private static final String HOST = "appassets.androidplatform.net";
    private static final String BASE = "https://" + HOST + "/";
    private static final String SHARE_AUTH = "com.luxiaonan.counselorworkstation.share";
    private static final int REQ_FILE = 1001;
    private static final int REQ_WRITE = 1002;
    private static final int REQ_CAMERA = 1003;

    private WebView web;
    private ValueCallback<Uri[]> pendingCallback;
    private Uri captureUri;
    private PermissionRequest pendingPerm;
    private long lastBackAt = 0L;

    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
    @Override
    protected void onCreate(Bundle saved) {
        super.onCreate(saved);

        FrameLayout root = new FrameLayout(this);
        root.setLayoutParams(new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        web = new WebView(this);
        web.setBackgroundColor(Color.parseColor("#F6F8F8"));

        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(true);
        s.setLoadWithOverviewMode(true);
        s.setUseWideViewPort(true);
        s.setSupportZoom(false);
        s.setBuiltInZoomControls(false);
        s.setDisplayZoomControls(false);
        s.setTextZoom(100);
        s.setJavaScriptCanOpenWindowsAutomatically(true);
        s.setSupportMultipleWindows(false);
        s.setCacheMode(WebSettings.LOAD_DEFAULT);
        s.setMediaPlaybackRequiresUserGesture(false);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        }

        web.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest req) {
                Uri u = req.getUrl();
                if (u != null && HOST.equals(u.getHost())) {
                    return serve(u.getPath());
                }
                return null;
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest req) {
                Uri u = req.getUrl();
                if (u == null) return false;
                if (HOST.equals(u.getHost())) return false;
                openUrl(u.toString());
                return true;
            }
        });

        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> cb,
                                             FileChooserParams params) {
                if (pendingCallback != null) {
                    pendingCallback.onReceiveValue(null);
                }
                pendingCallback = cb;
                captureUri = null;
                try {
                    startActivityForResult(buildChooser(params), REQ_FILE);
                } catch (Exception e) {
                    pendingCallback = null;
                    return false;
                }
                return true;
            }

            /* 扫码同步要用摄像头：WebView 的 getUserMedia 需要在这里放行。 */
            @Override
            public void onPermissionRequest(final PermissionRequest request) {
                for (String res : request.getResources()) {
                    if (PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(res)) {
                        if (hasCameraPermission()) {
                            request.grant(new String[]{res});
                        } else {
                            pendingPerm = request;
                            requestPermissions(new String[]{android.Manifest.permission.CAMERA}, REQ_CAMERA);
                        }
                        return;
                    }
                }
                request.deny();
            }
        });

        web.addJavascriptInterface(new Bridge(), "AndroidNative");

        // 部分老旧机型系统 WebView 版本很低，页面用到的现代语法无法运行：明确提示升级。
        int chromeMajor = chromeMajorVersion(s.getDefaultUserAgent(this));
        if (chromeMajor > 0 && chromeMajor < 80) {
            new AlertDialog.Builder(this)
                    .setTitle("需要更新系统 WebView")
                    .setMessage("当前系统 WebView 版本过低（Chrome/" + chromeMajor
                            + "），页面无法正常运行。请到应用商店更新「Android System WebView」或升级系统后重试。")
                    .setPositiveButton("知道了", null)
                    .show();
        }

        root.addView(web, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        setContentView(root);

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            getWindow().setStatusBarColor(Color.parseColor("#14434A"));
            getWindow().setNavigationBarColor(Color.parseColor("#FFFFFF"));
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M
                && Build.VERSION.SDK_INT < Build.VERSION_CODES.Q
                && !hasWritePermission()) {
            requestPermissions(new String[]{android.Manifest.permission.WRITE_EXTERNAL_STORAGE}, REQ_WRITE);
        }

        if (saved != null) {
            web.restoreState(saved);
        } else {
            web.loadUrl(BASE + "workstation.html");
        }
    }

    private static int chromeMajorVersion(String ua) {
        try {
            java.util.regex.Matcher m = java.util.regex.Pattern.compile("Chrome/([0-9]+)").matcher(ua == null ? "" : ua);
            if (m.find()) return Integer.parseInt(m.group(1));
        } catch (Exception ignore) {
        }
        return -1;
    }

    // ---------------------------------------------------------------- 资源服务

    private WebResourceResponse serve(String path) {
        if (path == null || path.isEmpty() || "/".equals(path)) {
            path = "/workstation.html";
        }
        String name = path.startsWith("/") ? path.substring(1) : path;
        try {
            InputStream in = getAssets().open(name);
            if (name.endsWith(".html")) {
                String html = readAll(in);
                html = injectBridge(html);
                Map<String, String> h = new HashMap<>();
                h.put("Cache-Control", "no-store");
                return new WebResourceResponse("text/html", "utf-8", 200, "OK", h,
                        new ByteArrayInputStream(html.getBytes(StandardCharsets.UTF_8)));
            }
            Map<String, String> h = new HashMap<>();
            h.put("Cache-Control", "max-age=604800");
            return new WebResourceResponse(mimeOf(name), null, 200, "OK", h, in);
        } catch (IOException e) {
            return null;
        }
    }

    /** 在页面自身脚本执行前注入桥接脚本，保证 __TAURI__ 对首屏可见。 */
    private static String injectBridge(String html) {
        String tag = "<script src=\"bridge.js\"></script>"
                + "<script src=\"vendor-jsqr.js\"></script>"
                + "<script src=\"sync-scan.js\"></script>";
        int i = indexOfIgnoreCase(html, "<head>");
        if (i >= 0) {
            return html.substring(0, i + 6) + tag + html.substring(i + 6);
        }
        return tag + html;
    }

    private static int indexOfIgnoreCase(String s, String sub) {
        return s.toLowerCase(java.util.Locale.ROOT).indexOf(sub);
    }

    private static String mimeOf(String name) {
        String n = name.toLowerCase(java.util.Locale.ROOT);
        if (n.endsWith(".html") || n.endsWith(".htm")) return "text/html";
        if (n.endsWith(".js")) return "application/javascript";
        if (n.endsWith(".css")) return "text/css";
        if (n.endsWith(".json")) return "application/json";
        if (n.endsWith(".png")) return "image/png";
        if (n.endsWith(".jpg") || n.endsWith(".jpeg")) return "image/jpeg";
        if (n.endsWith(".webp")) return "image/webp";
        if (n.endsWith(".svg")) return "image/svg+xml";
        if (n.endsWith(".woff2")) return "font/woff2";
        if (n.endsWith(".ttf")) return "font/ttf";
        if (n.endsWith(".txt")) return "text/plain";
        return "application/octet-stream";
    }

    // ---------------------------------------------------------------- 文件选择

    private Intent buildChooser(WebChromeClient.FileChooserParams params) {
        List<String> mimes = new ArrayList<>();
        boolean imageOnly = false;
        String[] accept = params == null ? null : params.getAcceptTypes();
        if (accept != null) {
            for (String a : accept) {
                if (a == null) continue;
                String t = a.trim().toLowerCase(java.util.Locale.ROOT);
                if (t.isEmpty()) continue;
                if (t.startsWith(".")) {
                    if (t.equals(".xlsx")) mimes.add("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet");
                    else if (t.equals(".xls")) mimes.add("application/vnd.ms-excel");
                    else if (t.equals(".csv")) mimes.add("text/csv");
                    else if (t.equals(".pdf")) mimes.add("application/pdf");
                    else if (t.equals(".png")) mimes.add("image/png");
                    else if (t.equals(".jpg") || t.equals(".jpeg")) mimes.add("image/jpeg");
                    else if (t.equals(".json")) mimes.add("application/json");
                    else if (t.equals(".txt")) mimes.add("text/plain");
                    continue;
                }
                mimes.add(t);
                if (t.startsWith("image/")) imageOnly = true;
            }
        }

        Intent content = new Intent(Intent.ACTION_GET_CONTENT);
        content.addCategory(Intent.CATEGORY_OPENABLE);
        if (mimes.isEmpty()) {
            content.setType("*/*");
        } else if (mimes.size() == 1) {
            content.setType(mimes.get(0));
        } else {
            content.setType("*/*");
            content.putExtra(Intent.EXTRA_MIME_TYPES, mimes.toArray(new String[0]));
        }
        if (params != null && params.getMode() == WebChromeClient.FileChooserParams.MODE_OPEN_MULTIPLE) {
            content.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
        }

        Intent chooser = Intent.createChooser(content, "选择文件");

        if (imageOnly) {
            try {
                Intent cam = new Intent(MediaStore.ACTION_IMAGE_CAPTURE);
                if (cam.resolveActivity(getPackageManager()) != null) {
                    captureUri = Uri.parse("content://" + SHARE_AUTH + "/capture_"
                            + System.currentTimeMillis() + ".jpg");
                    cam.putExtra(MediaStore.EXTRA_OUTPUT, captureUri);
                    cam.addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
                    chooser.putExtra(Intent.EXTRA_INITIAL_INTENTS, new Intent[]{cam});
                }
            } catch (Exception ignore) {
                captureUri = null;
            }
        }
        return chooser;
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode == REQ_CAMERA) {
            if (pendingPerm != null) {
                if (resultCode == RESULT_OK) {
                    pendingPerm.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE});
                } else {
                    pendingPerm.deny();
                }
                pendingPerm = null;
            }
            return;
        }
        if (requestCode == REQ_FILE) {
            if (pendingCallback == null) return;
            Uri[] result = null;
            if (resultCode == RESULT_OK) {
                if (data == null || (data.getData() == null && data.getClipData() == null)) {
                    if (captureUri != null) {
                        result = new Uri[]{captureUri};
                    }
                } else if (data.getClipData() != null) {
                    int n = data.getClipData().getItemCount();
                    result = new Uri[n];
                    for (int i = 0; i < n; i++) {
                        result[i] = data.getClipData().getItemAt(i).getUri();
                    }
                } else {
                    result = new Uri[]{data.getData()};
                }
            }
            pendingCallback.onReceiveValue(result);
            pendingCallback = null;
            return;
        }
        super.onActivityResult(requestCode, resultCode, data);
    }

    // ---------------------------------------------------------------- 返回键

    @Override
    public void onBackPressed() {
        if (web != null && web.canGoBack()) {
            web.goBack();
            return;
        }
        long now = System.currentTimeMillis();
        if (now - lastBackAt < 2000L) {
            super.onBackPressed();
        } else {
            lastBackAt = now;
            toast("再按一次退出");
        }
    }

    @Override
    protected void onSaveInstanceState(Bundle out) {
        super.onSaveInstanceState(out);
        if (web != null) web.saveState(out);
    }

    @Override
    protected void onDestroy() {
        if (web != null) {
            web.removeJavascriptInterface("AndroidNative");
            web.destroy();
            web = null;
        }
        super.onDestroy();
    }

    // ---------------------------------------------------------------- 桥接

    private final class Bridge {

        @JavascriptInterface
        public String invoke(String cmd, String argsJson) {
            try {
                JSONObject a = new JSONObject(argsJson == null || argsJson.isEmpty() ? "" : argsJson);
                if ("load_data_file".equals(cmd)) {
                    File f = dataFile(a.optString("name"));
                    if (f == null) return err("非法文件名");
                    if (!f.exists()) return okNull();
                    return ok(readAll(new FileInputStream(f)));
                }
                if ("save_data_file".equals(cmd)) {
                    File f = dataFile(a.optString("name"));
                    if (f == null) return err("非法文件名");
                    File parent = f.getParentFile();
                    if (parent != null && !parent.exists()) parent.mkdirs();
                    writeAll(f, a.optString("content", ""));
                    return ok(f.getAbsolutePath());
                }
                if ("delete_data_file".equals(cmd)) {
                    File f = dataFile(a.optString("name"));
                    if (f == null) return err("非法文件名");
                    if (f.exists()) f.delete();
                    return okNull();
                }
                if ("open_external".equals(cmd)) {
                    String url = a.optString("url", "").trim();
                    if (!(url.startsWith("http://") || url.startsWith("https://") || url.startsWith("mailto:"))) {
                        return err("不支持的链接协议：" + url);
                    }
                    openUrl(url);
                    return okNull();
                }
                if ("open_downloads_dir".equals(cmd) || "reveal_in_downloads".equals(cmd)) {
                    openDownloads();
                    return okNull();
                }
                if ("delete_download".equals(cmd)) {
                    File f = new File(downloadDir(), sanitize(a.optString("name")));
                    if (f.exists()) f.delete();
                    return okNull();
                }
                return err("未知命令：" + cmd);
            } catch (Exception e) {
                return err(e.getMessage() == null ? e.toString() : e.getMessage());
            }
        }

        @JavascriptInterface
        public void saveBase64(final String name, final String base64, final String mime) {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try {
                        byte[] bytes = Base64.decode(base64, Base64.DEFAULT);
                        String fname = sanitize(name);
                        String type = (mime == null || mime.isEmpty()) ? mimeOf(fname) : mime;
                        String where = saveToDownloads(fname, type, bytes);
                        toast(where == null ? "保存失败" : ("已保存到 " + where));
                    } catch (Exception e) {
                        toast("保存失败：" + (e.getMessage() == null ? e.toString() : e.getMessage()));
                    }
                }
            });
        }

        @JavascriptInterface
        public String platform() {
            return "android";
        }

        /** 同步用：原生侧发 HTTP GET，避开 https 页面访问 http 局域网的混合内容限制。 */
        @JavascriptInterface
        public String httpGet(final String url) {
            if (url == null
                    || !(url.startsWith("http://") || url.startsWith("https://"))) {
                return err("只支持 http/https 地址");
            }
            java.net.HttpURLConnection c = null;
            try {
                java.net.URL u = new java.net.URL(url);
                c = (java.net.HttpURLConnection) u.openConnection();
                c.setConnectTimeout(6000);
                c.setReadTimeout(20000);
                c.setRequestProperty("Accept", "application/json");
                int code = c.getResponseCode();
                java.io.InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
                String text = in == null ? "" : readAll(in);
                if (code < 200 || code >= 300) {
                    return err("电脑返回 " + code + (text.length() > 0 ? "：" + text : ""));
                }
                return ok(text);
            } catch (Exception e) {
                return err(e.getMessage() == null ? e.toString() : e.getMessage());
            } finally {
                if (c != null) c.disconnect();
            }
        }
    }

    private String saveToDownloads(String fname, String mime, byte[] bytes) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                ContentValues cv = new ContentValues();
                cv.put(MediaStore.MediaColumns.DISPLAY_NAME, fname);
                cv.put(MediaStore.MediaColumns.MIME_TYPE, mime);
                cv.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/鹿晓南工作台");
                Uri out = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                if (out == null) return null;
                OutputStream os = getContentResolver().openOutputStream(out);
                if (os == null) return null;
                os.write(bytes);
                os.close();
                return "下载/鹿晓南工作台/" + fname;
            } catch (Exception ignore) {
                // 落到应用私有目录，至少不丢文件
            }
        } else if (hasWritePermission()) {
            try {
                File dir = downloadDir();
                if (!dir.exists()) dir.mkdirs();
                File f = new File(dir, fname);
                FileOutputStream fo = new FileOutputStream(f);
                fo.write(bytes);
                fo.close();
                sendBroadcast(new Intent(Intent.ACTION_MEDIA_SCANNER_SCAN_FILE, Uri.fromFile(f)));
                return "下载/鹿晓南工作台/" + fname;
            } catch (Exception ignore) {
            }
        }
        try {
            File dir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
            if (dir == null) dir = new File(getFilesDir(), "downloads");
            if (!dir.exists()) dir.mkdirs();
            File f = new File(dir, fname);
            FileOutputStream fo = new FileOutputStream(f);
            fo.write(bytes);
            fo.close();
            return f.getAbsolutePath();
        } catch (Exception e) {
            return null;
        }
    }

    private boolean hasCameraPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true;
        return checkSelfPermission(android.Manifest.permission.CAMERA)
                == PackageManager.PERMISSION_GRANTED;
    }

    private boolean hasWritePermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true;
        return checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE)
                == PackageManager.PERMISSION_GRANTED;
    }

    private File downloadDir() {
        File d = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
        return new File(d, "鹿晓南工作台");
    }

    private void openDownloads() {
        try {
            startActivity(new Intent(DownloadManager.ACTION_VIEW_DOWNLOADS));
        } catch (Exception e) {
            toast("无法打开下载目录");
        }
    }

    private void openUrl(String url) {
        try {
            Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(i);
        } catch (Exception e) {
            toast("没有可打开该链接的应用");
        }
    }

    // ---------------------------------------------------------------- 工具

    private File dataFile(String name) {
        String raw = name == null ? "" : name.replace('\\', '/');
        int k = raw.lastIndexOf('/');
        if (k >= 0) raw = raw.substring(k + 1);
        raw = raw.trim();
        if (raw.isEmpty()) return null;
        File dir = new File(getFilesDir(), "data");
        if (!dir.exists() && !dir.mkdirs()) return null;
        return new File(dir, raw);
    }

    private static String sanitize(String name) {
        String raw = name == null ? "" : name.replace('\\', '/');
        int k = raw.lastIndexOf('/');
        if (k >= 0) raw = raw.substring(k + 1);
        raw = raw.replaceAll("[\\\\:*?\"<>|]", "_").trim();
        if (raw.isEmpty()) raw = "导出_" + System.currentTimeMillis() + ".bin";
        return raw;
    }

    private static String ok(String value) {
        try {
            JSONObject o = new JSONObject();
            o.put("ok", true);
            o.put("v", value == null ? JSONObject.NULL : value);
            return o.toString();
        } catch (Exception e) {
            return "{\"ok\":false,\"e\":\"编码失败\"}";
        }
    }

    private static String okNull() {
        return ok(null);
    }

    private static String err(String msg) {
        try {
            JSONObject o = new JSONObject();
            o.put("ok", false);
            o.put("e", msg == null ? "未知错误" : msg);
            return o.toString();
        } catch (Exception e) {
            return "{\"ok\":false,\"e\":\"编码失败\"}";
        }
    }

    private static String readAll(InputStream in) throws IOException {
        java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
        byte[] buf = new byte[8192];
        int n;
        while ((n = in.read(buf)) > 0) bo.write(buf, 0, n);
        in.close();
        return new String(bo.toByteArray(), StandardCharsets.UTF_8);
    }

    private static void writeAll(File f, String text) throws IOException {
        FileOutputStream fo = new FileOutputStream(f);
        fo.write(text.getBytes(StandardCharsets.UTF_8));
        fo.close();
    }

    private void toast(String msg) {
        Toast.makeText(this, msg, Toast.LENGTH_SHORT).show();
    }
}
