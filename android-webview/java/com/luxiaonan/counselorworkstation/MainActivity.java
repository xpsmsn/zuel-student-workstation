package com.luxiaonan.counselorworkstation;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.AlertDialog;
import android.app.DownloadManager;
import android.app.KeyguardManager;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.database.Cursor;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Shader;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.MediaStore;
import android.provider.Settings;
import android.util.Base64;
import android.view.Gravity;
import android.view.View;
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
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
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
    private static final int REQ_LOCK = 1004;

    private WebView web;
    private FrameLayout root;
    private View splash;
    private View errBox;
    private boolean pageReady;

    /* 返回键：先问页面「这一下要关掉什么」，页面说没得关才轮到退出判定。 */
    private static final String BACK_JS =
            "(function(){try{var f=window.__androidBack;return !!(f&&f()===true)}catch(e){return false}})()";
    private ValueCallback<Uri[]> pendingCallback;
    private Uri captureUri;
    private PermissionRequest pendingPerm;
    private long lastBackAt = 0L;
    /* 返回判断是异步的：上一下还没回来，新的一下先忽略，防止连按穿透 */
    private boolean backInFlight = false;
    /* 桌面快捷方式 / 通知点进来时带的一个动作名，页面启动后取走 */
    private String pendingAction = "";

    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
    @Override
    protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        pendingAction = actionOf(getIntent());

        root = new FrameLayout(this);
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
        s.setTextZoom(textZoom());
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

            @Override
            public void onPageFinished(WebView view, String url) {
                if (!pageReady) hideSplashDelayed();
            }

            @Override
            public void onReceivedError(WebView view, WebResourceRequest req, android.webkit.WebResourceError err) {
                if (req != null && req.isForMainFrame()) {
                    showLoadError(describeError(err == null ? 0 : err.getErrorCode()));
                }
            }

            /* API 21/22 只回调这个旧签名 */
            @SuppressWarnings("deprecation")
            @Override
            public void onReceivedError(WebView view, int errorCode, String description, String failingUrl) {
                if (failingUrl != null && failingUrl.indexOf("workstation.html") >= 0) showLoadError(describeError(errorCode));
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

        root.addView(web, fill());
        splash = buildSplash();
        root.addView(splash, fill());
        setContentView(root);
        /* 兜底：页面 9 秒还没报到就撤掉占位，别让人一直盯着色块 */
        root.postDelayed(new Runnable() {
            @Override
            public void run() {
                hideSplash();
            }
        }, 9000);

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            getWindow().setStatusBarColor(Color.parseColor("#14434A"));
            getWindow().setNavigationBarColor(Color.parseColor("#FFFFFF"));
        }

        /* 存储权限不在启动时申请：第一次导出时由页面先解释再申请（见 Bridge.needsWritePermission）。 */

        if (saved != null && web.restoreState(saved) != null) {
            /* 从后台恢复：页面已经在内存里，占位可以立刻撤掉 */
            root.postDelayed(new Runnable() {
                @Override
                public void run() {
                    hideSplash();
                }
            }, 350);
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
        String scripts = "<script src=\"bridge.js\"></script>"
                + "<script src=\"vendor-jsqr.js\"></script>"
                + "<script src=\"sync-scan.js\"></script>"
                + "<script src=\"shell-ux.js\"></script>";

        /* 手机端界面层（mobile/）：与桌面端共用同一份 workstation.html 与同一份数据，
           只把「外壳 + 五个主页」换成手机的信息架构。

           ⚠️ 注入位置只认「文件末尾」，绝不按 </head> / </body> 查找：
           这个页面里有大段把 HTML 当字符串拼的脚本（模板、导出表格），
           里面照样出现 </head>、</body>、</script> 这些字面量。
           插到它们前面等于插进字符串，还会被字符串里的 </script> 提前截断，
           整页脚本直接报 "Unexpected end of input"（实测踩过）。
           追加到末尾最稳：浏览器会把尾部元素补进 body，且一定在页面脚本之后执行。 */
        String tail = "<link rel=\"stylesheet\" href=\"mobile/mb.css\">"
                + "<style>html.mb #appPage{display:none!important}</style>"
                + "<script>document.documentElement.classList.add('mb');"
                + "setTimeout(function(){if(!window.__MB||!window.__MB.booted)document.documentElement.classList.remove('mb');},7000);</script>"
                + "<script src=\"mobile/mb-app.js\"></script>";

        int i = indexOfIgnoreCase(html, "<head>");
        html = (i >= 0) ? html.substring(0, i + 6) + scripts + html.substring(i + 6) : scripts + html;
        return html + tail;
    }

    private static int indexOfIgnoreCase(String s, String sub) {
        return s.toLowerCase(java.util.Locale.ROOT).indexOf(sub);
    }

    private static int lastIndexOfIgnoreCase(String s, String sub) {
        return s.toLowerCase(java.util.Locale.ROOT).lastIndexOf(sub);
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
        if (requestCode == REQ_LOCK) {
            notifyJs("window.__onDeviceUnlock", resultCode == RESULT_OK);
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

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        pendingAction = actionOf(intent);
    }

    /** 系统字体/深色模式变化：字号跟着系统走，页面重绘由配置变化自动触发。 */
    @Override
    public void onConfigurationChanged(Configuration cfg) {
        super.onConfigurationChanged(cfg);
        if (web == null) return;
        web.getSettings().setTextZoom(textZoom());
        /* 系统深浅色切换：页面不重载，把新值推给移动层 */
        final String t = (cfg.uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
                ? "dark" : "light";
        web.post(new Runnable() {
            @Override
            public void run() {
                web.evaluateJavascript(
                        "(function(){try{window.__onSystemTheme&&window.__onSystemTheme('" + t + "')}catch(e){}})()",
                        null);
            }
        });
    }

    private int textZoom() {
        float f = getResources().getConfiguration().fontScale;
        if (f < 0.85f) f = 0.85f;
        if (f > 1.6f) f = 1.6f;
        return Math.round(f * 100f);
    }

    private static String actionOf(Intent i) {
        if (i == null) return "";
        String a = i.getStringExtra("action");
        return a == null ? "" : a;
    }

    private static String esc(String s) {
        if (s == null) return "";
        return s.replace("\\", "\\\\").replace("\"", "\\\"");
    }

    private File privateDownloadDir() {
        File d = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
        if (d == null) d = new File(getFilesDir(), "downloads");
        if (!d.exists()) d.mkdirs();
        return d;
    }

    // ---------------------------------------------------------------- 返回键

    @Override
    public void onBackPressed() {
        if (web == null) {
            finish();
            return;
        }
        if (backInFlight) return;
        backInFlight = true;
        web.evaluateJavascript(BACK_JS, new ValueCallback<String>() {
            @Override
            public void onReceiveValue(String value) {
                backInFlight = false;
                if ("true".equals(value)) return;          // 页面已经关掉了一层
                if (web != null && web.canGoBack()) {
                    web.goBack();
                    return;
                }
                long now = System.currentTimeMillis();
                if (now - lastBackAt < 2000L) {
                    finish();
                } else {
                    lastBackAt = now;
                    toast("再按一次退出");
                }
            }
        });
    }

    // ---------------------------------------------------------------- 启动占位与失败页

    private FrameLayout.LayoutParams fill() {
        return new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
    }

    private int dp(int v) {
        return (int) (v * getResources().getDisplayMetrics().density + 0.5f);
    }

    /* 系统当前是否深色模式：启动页图片与冷启动背景都按它选 */
    private boolean isDarkSystem() {
        return (getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK)
                == Configuration.UI_MODE_NIGHT_YES;
    }

    private View buildSplash() {
        boolean dark = isDarkSystem();
        FrameLayout box = new FrameLayout(this);
        /* 第一层：多段渐变背景，色标取自图片边缘，FIT_CENTER 留边时与图片浑然一体 */
        box.addView(new SplashBgView(this, dark ? SPLASH_DARK_COLORS : SPLASH_LIGHT_COLORS,
                SPLASH_POSITIONS), new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        /* 第二层：铺满屏（CENTER_CROP）。
           原来是 FIT_CENTER —— 图比屏窄，上下留出 200 多 px 的纯色边，
           而图片本身左右是「白 → 浅蓝」的横向渐变，单一色的渐变层怎么调
           都对不齐，留边处有一条明显的横线。改成铺满，背景层只当图片解码
           前的兜底；吉祥物和标题都在中间，裁掉的是两侧空白。 */
        ImageView img = new ImageView(this);
        img.setImageResource(dark ? R.drawable.splash_dark : R.drawable.splash_light);
        img.setScaleType(ImageView.ScaleType.CENTER_CROP);
        img.setAdjustViewBounds(false);
        box.addView(img, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        return box;
    }

    /* 渐变位置（按高度比例）：对照两张图左边缘的真实采样 */
    private static final float[] SPLASH_POSITIONS =
            {0f, 0.20f, 0.35f, 0.50f, 0.65f, 0.80f, 0.90f, 1f};
    /* 边缘色：从启动图左右两侧（避开中间吉祥物）按 8 个高度采样，
       FIT_CENTER 留边时和图片浑然一体，看不出接缝 */
    private static final int[] SPLASH_LIGHT_COLORS = {
            0xFFE9F0FB, 0xFFEDF3FB, 0xFFF4F6FC, 0xFFF9FAFC,
            0xFFFBFBFD, 0xFFF0F2FB, 0xFFE8EFFC, 0xFFECF1FE
    };
    /* 启动页是品牌图，只有一张浅色稿 —— 深色主题强行反相会毁掉吉祥物，
       所以两套色标保持一致，深色下也显示同一张（微信、支付宝都是这么做的）。 */
    private static final int[] SPLASH_DARK_COLORS = SPLASH_LIGHT_COLORS;

    /** 启动页留边背景：按图片边缘色标绘制纵向多段渐变 */
    private static class SplashBgView extends View {
        private final Paint paint = new Paint();
        private final int[] colors;
        private final float[] positions;

        SplashBgView(Context ctx, int[] colors, float[] positions) {
            super(ctx);
            this.colors = colors;
            this.positions = positions;
        }

        @Override
        protected void onDraw(Canvas canvas) {
            paint.setShader(new LinearGradient(
                    0f, 0f, 0f, getHeight(), colors, positions, Shader.TileMode.CLAMP));
            canvas.drawRect(0f, 0f, getWidth(), getHeight(), paint);
        }
    }

    private void hideSplashDelayed() {
        if (root == null) return;
        root.postDelayed(new Runnable() {
            @Override
            public void run() {
                hideSplash();
            }
        }, 120);
    }

    private void hideSplash() {
        if (splash == null || root == null) return;
        final View v = splash;
        splash = null;
        v.animate().alpha(0f).setDuration(160).withEndAction(new Runnable() {
            @Override
            public void run() {
                if (root != null) root.removeView(v);
            }
        }).start();
    }

    private static String describeError(int code) {
        if (code == -2) return "网络不可用，页面资源没能加载。请连上网络后重试。";
        if (code == -6) return "文件读取失败，可能是存储空间不足。";
        if (code == -8) return "加载超时了。点「重新加载」再试一次。";
        if (code == -10) return "页面文件不完整，请重新安装应用。";
        if (code == 0) return "页面没能打开，可能是存储空间不足。";
        return "加载失败（错误码 " + code + "）。点「重新加载」再试一次。";
    }

    private void showLoadError(String reason) {
        if (root == null) return;
        if (errBox != null) {
            root.removeView(errBox);
            errBox = null;
        }
        hideSplash();

        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setGravity(Gravity.CENTER);
        box.setBackgroundColor(Color.parseColor("#F6F8F8"));
        box.setPadding(dp(28), dp(28), dp(28), dp(28));

        TextView title = new TextView(this);
        title.setText("页面没能打开");
        title.setTextColor(Color.parseColor("#1A1A1A"));
        title.setTextSize(18);
        title.setGravity(Gravity.CENTER);
        box.addView(title);

        TextView msg = new TextView(this);
        msg.setText(reason);
        msg.setTextColor(Color.parseColor("#5A6668"));
        msg.setTextSize(13);
        msg.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.topMargin = dp(12);
        box.addView(msg, lp);

        Button retry = new Button(this);
        retry.setText("重新加载");
        retry.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (root != null && errBox != null) root.removeView(errBox);
                errBox = null;
                pageReady = false;
                if (splash == null && root != null) {
                    splash = buildSplash();
                    root.addView(splash, fill());
                }
                web.loadUrl(BASE + "workstation.html");
            }
        });
        LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        blp.topMargin = dp(18);
        box.addView(retry, blp);

        root.addView(box, fill());
        errBox = box;
    }

    // ---------------------------------------------------------------- 权限回调

    @Override
    public void onRequestPermissionsResult(int code, String[] perms, int[] res) {
        if (code == REQ_WRITE) {
            notifyJs("window.__onStoragePerm", res != null && res.length > 0
                    && res[0] == PackageManager.PERMISSION_GRANTED);
            return;
        }
        if (code == REQ_CAMERA) {
            boolean granted = res != null && res.length > 0
                    && res[0] == PackageManager.PERMISSION_GRANTED;
            if (pendingPerm != null) {
                if (granted) pendingPerm.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE});
                else pendingPerm.deny();
                pendingPerm = null;
            }
            notifyJs("window.__onCameraPerm", granted);
            return;
        }
        super.onRequestPermissionsResult(code, perms, res);
    }

    private void notifyJs(final String expr, final boolean value) {
        if (web == null) return;
        web.post(new Runnable() {
            @Override
            public void run() {
                if (web != null) {
                    web.evaluateJavascript(expr + "&&" + expr + "(" + (value ? "true" : "false") + ")", null);
                }
            }
        });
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
                /* 桌面端专有概念：安卓没有托盘 / 开机自启，礼貌忽略，不报错 */
                if ("set_tray_minimize".equals(cmd) || "hide_to_tray".equals(cmd)
                        || "set_autostart".equals(cmd)) {
                    return okNull();
                }
                if ("is_autostart".equals(cmd)) return "{\"ok\":true,\"v\":false}";
                /* 把字节文件落盘到下载目录，返回可直接打开的 content uri */
                if ("save_to_downloads".equals(cmd)) {
                    String fname = sanitize(a.optString("name"));
                    JSONArray arr = a.optJSONArray("data");
                    if (arr == null) return err("缺少文件内容");
                    byte[] bytes = new byte[arr.length()];
                    for (int i = 0; i < arr.length(); i++) bytes[i] = (byte) arr.getInt(i);
                    JSONObject saved = saveFile(fname, mimeOf(fname), bytes);
                    return ok(saved.getString("uri"));
                }
                if ("open_local_file".equals(cmd)) {
                    String p = a.optString("path", "").trim();
                    if (p.isEmpty()) return err("缺少文件路径");
                    Uri u = (p.startsWith("content://") || p.startsWith("file://"))
                            ? Uri.parse(p) : Uri.fromFile(new File(p));
                    Intent it = new Intent(Intent.ACTION_VIEW);
                    it.setDataAndType(u, mimeOf(p));
                    it.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
                    try {
                        startActivity(it);
                        return okNull();
                    } catch (Exception e) {
                        return err("没有能打开这个文件的应用");
                    }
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
                        JSONObject r = saveFile(fname, type, bytes);
                        toast("已保存到 " + r.optString("path"));
                    } catch (Exception e) {
                        toast("保存失败：" + (e.getMessage() == null ? e.toString() : e.getMessage()));
                    }
                }
            });
        }

        /* ---------------- 手机原生化（2.1）：分享 / 系统主题 / 快捷方式 ---------------- */

        /** 系统当前是深色还是浅色（跟随系统用）。 */
        @JavascriptInterface
        public String systemTheme() {
            int mode = getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK;
            return mode == Configuration.UI_MODE_NIGHT_YES ? "dark" : "light";
        }

        /** 系统字体缩放（1.0 = 默认）。 */
        @JavascriptInterface
        public String fontScale() {
            return String.valueOf(getResources().getConfiguration().fontScale);
        }

        /** 取走启动动作（shortcut / 通知），取走即清空。 */
        @JavascriptInterface
        public String takeAction() {
            String a = pendingAction == null ? "" : pendingAction;
            pendingAction = "";
            return a;
        }

        /** 把已保存的导出文件交给系统分享面板（微信 / 邮件 / WPS）。 */
        @JavascriptInterface
        public String shareFile(String name) {
            try {
                String n = sanitize(name);
                File pub = new File(downloadDir(), n);
                File priv = new File(privateDownloadDir(), n);
                boolean isPub = pub.exists();
                if (!isPub && !priv.exists()) return "{\"ok\":false,\"e\":\"找不到这个文件\"}";
                Uri uri = Uri.parse("content://" + SHARE_AUTH + (isPub ? "/pub/" : "/priv/") + Uri.encode(n));
                Intent send = new Intent(Intent.ACTION_SEND);
                send.setType(mimeOf(n));
                send.putExtra(Intent.EXTRA_STREAM, uri);
                send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                Intent chooser = Intent.createChooser(send, "发送 " + n);
                chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                startActivity(chooser);
                return "{\"ok\":true}";
            } catch (Exception e) {
                return "{\"ok\":false,\"e\":\"" + esc(e.getMessage()) + "\"}";
            }
        }

        /** 应用锁：优先用系统生物识别 / 锁屏密码（不引入任何依赖库）。 */
        @JavascriptInterface
        public void unlockDevice() {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try {
                        KeyguardManager km = (KeyguardManager) getSystemService(KEYGUARD_SERVICE);
                        if (km == null || !km.isDeviceSecure()) {
                            notifyJs("window.__onDeviceUnlock", false);
                            return;
                        }
                        Intent i = km.createConfirmDeviceCredentialIntent("解锁工作台", "验证身份后查看学生数据");
                        if (i == null) {
                            notifyJs("window.__onDeviceUnlock", false);
                            return;
                        }
                        startActivityForResult(i, REQ_LOCK);
                    } catch (Exception e) {
                        notifyJs("window.__onDeviceUnlock", false);
                    }
                }
            });
        }

        /**
         * 复制文本到系统剪贴板。
         * 为什么不用网页自带的 navigator.clipboard：WebView 里它经常被拒
         * （没有用户手势、页面被判定不安全），失败后页面会退到 execCommand，
         * 而 execCommand 在 WebView 里同样经常返回 false —— 表现就是「复制失败」。
         * 直接问系统要剪贴板最稳。
         */
        @JavascriptInterface
        public String copyText(String text) {
            try {
                ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                if (cm == null) return "{\"ok\":false,\"e\":\"剪贴板不可用\"}";
                cm.setPrimaryClip(ClipData.newPlainText("鹿晓南工作台", text == null ? "" : text));
                return "{\"ok\":true}";
            } catch (Exception e) {
                return "{\"ok\":false,\"e\":\"复制失败\"}";
            }
        }

        /**
         * 打开拨号盘（ACTION_DIAL，只填号码不拨出，不需要通话权限）。
         * 为什么不用 location.href='tel:'：WebView 对 tel: 这类自定义 scheme
         * 的拦截取决于版本，多数情况下 shouldOverrideUrlLoading 收不到，
         * 页面只会闪一下然后什么都没发生。
         */
        @JavascriptInterface
        public String dial(String phone) {
            try {
                String p = phone == null ? "" : phone.replaceAll("[^0-9+]", "");
                if (p.isEmpty()) return "{\"ok\":false,\"e\":\"号码为空\"}";
                Intent i = new Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + p));
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                startActivity(i);
                return "{\"ok\":true}";
            } catch (Exception e) {
                return "{\"ok\":false,\"e\":\"打不开拨号盘\"}";
            }
        }

        @JavascriptInterface
        public String platform() {
            return "android";
        }

        /** 页面真正画出来了 → 撤掉启动占位。 */
        @JavascriptInterface
        public void ready() {
            if (web == null) return;
            web.post(new Runnable() {
                @Override
                public void run() {
                    pageReady = true;
                    hideSplash();
                }
            });
        }

        @JavascriptInterface
        public void openAppSettings() {
            try {
                Intent i = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:" + getPackageName()));
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                startActivity(i);
            } catch (Exception e) {
                toast("打不开系统设置，请到「设置 → 应用」里找到本应用手动开启");
            }
        }

        @JavascriptInterface
        public void openDownloadsDir() {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    openDownloads();
                }
            });
        }

        /** '1' = 需要先申请存储权限（仅 Android 6~9 的老机型）。 */
        @JavascriptInterface
        public String needsWritePermission() {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M
                    || Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return "0";
            return hasWritePermission() ? "0" : "1";
        }

        @JavascriptInterface
        public void requestWritePermission() {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !hasWritePermission()) {
                        requestPermissions(new String[]{android.Manifest.permission.WRITE_EXTERNAL_STORAGE}, REQ_WRITE);
                    } else {
                        notifyJs("window.__onStoragePerm", true);
                    }
                }
            });
        }

        /** 同步保存：返回 {ok,name,path,uri,mime,shared}，让页面能画「打开 / 所在目录」。 */
        @JavascriptInterface
        public String saveBase64Sync(String name, String base64, String mime) {
            try {
                byte[] bytes = Base64.decode(base64, Base64.DEFAULT);
                String fname = sanitize(name);
                String type = (mime == null || mime.isEmpty()) ? mimeOf(fname) : mime;
                return saveFile(fname, type, bytes).toString();
            } catch (Exception e) {
                JSONObject o = new JSONObject();
                try {
                    o.put("ok", false);
                    o.put("e", e.getMessage() == null ? e.toString() : e.getMessage());
                } catch (Exception ignore) {
                }
                return o.toString();
            }
        }

        @JavascriptInterface
        public String openSaved(String uriText, String mime) {
            try {
                Uri u = Uri.parse(uriText);
                Intent i = new Intent(Intent.ACTION_VIEW);
                i.setDataAndType(u, (mime == null || mime.isEmpty()) ? "*/*" : mime);
                i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
                startActivity(i);
                return okNull();
            } catch (Exception e) {
                return err("手机上还没有能打开这种文件的应用");
            }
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

    private JSONObject saveFile(String fname, String mime, byte[] bytes) throws Exception {
        JSONObject o = new JSONObject();

        /* ① Android 10+：走 MediaStore，不需要任何权限，同名自动加序号 */
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                ContentValues cv = new ContentValues();
                cv.put(MediaStore.MediaColumns.DISPLAY_NAME, fname);
                cv.put(MediaStore.MediaColumns.MIME_TYPE, mime);
                cv.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/鹿晓南工作台");
                Uri out = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                if (out != null) {
                    OutputStream os = getContentResolver().openOutputStream(out);
                    if (os != null) {
                        os.write(bytes);
                        os.close();
                        /* 同名时系统会自动改名（foo (1).xlsx），查回真实名称：
                           否则结果条显示旧名，「分享」按旧名也会找不到文件 */
                        String realName = fname;
                        Cursor qc = getContentResolver().query(out,
                                new String[]{MediaStore.MediaColumns.DISPLAY_NAME}, null, null, null);
                        if (qc != null) {
                            if (qc.moveToFirst()) {
                                String v = qc.getString(0);
                                if (v != null && !v.isEmpty()) realName = v;
                            }
                            qc.close();
                        }
                        o.put("ok", true);
                        o.put("name", realName);
                        o.put("path", "下载/鹿晓南工作台/" + realName);
                        o.put("uri", out.toString());
                        o.put("mime", mime);
                        o.put("shared", true);
                        return o;
                    }
                }
            } catch (Exception ignore) {
                /* 落到下面的应用目录，至少不丢文件 */
            }
        } else if (hasWritePermission()) {
            /* ② Android 6~9 且已授权：写公共下载目录，同名加序号，不覆盖旧文件 */
            try {
                File dir = downloadDir();
                if (!dir.exists()) dir.mkdirs();
                File f = uniqueFile(dir, fname);
                FileOutputStream fo = new FileOutputStream(f);
                fo.write(bytes);
                fo.close();
                sendBroadcast(new Intent(Intent.ACTION_MEDIA_SCANNER_SCAN_FILE, Uri.fromFile(f)));
                o.put("ok", true);
                o.put("name", f.getName());
                o.put("path", "下载/鹿晓南工作台/" + f.getName());
                o.put("uri", Uri.parse("content://" + SHARE_AUTH + "/pub/" + Uri.encode(f.getName())).toString());
                o.put("mime", mime);
                o.put("shared", true);
                return o;
            } catch (Exception ignore) {
            }
        }

        /* ③ 兜底：应用专属目录，不需要权限，也不占公共空间 */
        File dir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
        if (dir == null) dir = new File(getFilesDir(), "downloads");
        if (!dir.exists()) dir.mkdirs();
        File f = uniqueFile(dir, fname);
        FileOutputStream fo = new FileOutputStream(f);
        fo.write(bytes);
        fo.close();
        o.put("ok", true);
        o.put("name", f.getName());
        o.put("path", "应用内文件/" + f.getName());
        o.put("uri", Uri.parse("content://" + SHARE_AUTH + "/priv/" + Uri.encode(f.getName())).toString());
        o.put("mime", mime);
        o.put("shared", false);
        return o;
    }

    /** 同名不覆盖：foo.csv → foo (1).csv（C4）。 */
    private static File uniqueFile(File dir, String name) {
        File f = new File(dir, name);
        if (!f.exists()) return f;
        int dot = name.lastIndexOf('.');
        String base = dot > 0 ? name.substring(0, dot) : name;
        String ext = dot > 0 ? name.substring(dot) : "";
        for (int i = 1; i < 1000; i++) {
            File g = new File(dir, base + " (" + i + ")" + ext);
            if (!g.exists()) return g;
        }
        return new File(dir, base + "_" + System.currentTimeMillis() + ext);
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
