# 安卓轻量壳（WebView）

用仓库根目录的 `workstation.html`（与桌面端同一份单文件界面）直接出安卓包。

| 项目 | 数值 |
|---|---|
| APK 体积 | 约 **1.4 MB**（对比 ArkUI-X 版 57 MB，减重 **97.6%**） |
| 原生库 | 无（不含任何 `.so`） |
| 支持 ABI | 全部（armv7 / arm64 / x86 / x86_64 都能装） |
| 最低系统 | Android 5.0（API 21），要求系统 WebView ≥ Chrome 80，低版本会弹提示 |
| 签名 | debug 签名（本机 `~/.android/debug.keystore`），正式分发需换正式证书 |
| 数据 | 仅本机。业务数据存应用私有目录 `files/data`，导出文件存「下载/鹿晓南工作台」 |

## 为什么不是 ArkUI-X

ArkUI-X 的 iOS/安卓包里唯一的大件是引擎 `libarkui_android.so`：**100 MB（压缩后 35 MB）**，且不含调试符号，无法再瘦身。想压到 90% 以下必须换掉引擎，所以安卓/苹果端改为「原生壳 + 同一份 HTML 界面」，鸿蒙端继续用 ArkTS 版。

## 目录

```
AndroidManifest.xml                     清单（包名 com.luxiaonan.counselorworkstation，1.1.0/1001000）
assets/bridge.js                        注入到页面头部的桥：补出 __TAURI__.core.invoke、接管 <a download>
java/.../MainActivity.java              WebView 宿主：https 虚拟域名服务 assets、7 个桥命令、文件选择/拍照、返回键
java/.../ShareProvider.java             拍照临时文件出口（content://，不导出、不需要存储权限）
res/                                    图标与 strings（复用鸿蒙版同一套图标）
build.sh                                免 Gradle 构建（aapt2 + javac + d8 + zipalign + apksigner）
```

## 桥接命令（与 `app/src-tauri/src/lib.rs` 语义一致）

| 命令 | 行为 |
|---|---|
| `load_data_file` | 读 `files/data/<name>`，不存在返回 `null` |
| `save_data_file` | 写 `files/data/<name>`，返回绝对路径 |
| `delete_data_file` | 删除该文件 |
| `open_external` | 仅放行 `http/https/mailto`，交给系统应用打开 |
| `open_downloads_dir` / `reveal_in_downloads` | 打开系统「下载」界面 |
| `delete_download` | 删除「下载/鹿晓南工作台」下的同名文件 |

外加一条原生方法 `AndroidNative.saveBase64(name, base64, mime)`：`<a download>` 的 blob/data URL 由前端读出交给它落盘（API 29+ 走 MediaStore，旧系统落公共下载目录或应用私有目录）。

## 扫码同步（手机端）

与桌面版配成一对：

1. 电脑上打开工作台 → 顶栏「手机同步」→ 起一个只监听局域网的临时服务并画出二维码（形如 `http://192.168.x.x:51234/s/<口令>`）；
2. 手机上点顶栏的「扫码同步」图标 → 摄像头对着二维码；
3. 扫到后原生侧取 `/summary` 与 `/data`，弹窗确认后覆盖手机上的名单与成绩。

实现要点：

| 环节 | 做法 |
|---|---|
| 取景 | `getUserMedia`（后置优先），WebView 侧 `onPermissionRequest` 放行 + 运行时申请 CAMERA |
| 解码 | `assets/vendor-jsqr.js`（jsQR 1.4.0，纯 JS，约 56 KB 压缩后）逐帧解码，约 8 帧/秒 |
| 取数据 | 走原生 `AndroidNative.httpGet`，绕开 https 页面访问 http 局域网的混合内容限制（清单已开 `usesCleartextTraffic`） |
| 落地 | 复用页面自身的 `askConfirm` / `attachBatch` / `save`，覆盖后自动重载 |
| 退路 | 相机不可用时面板里有地址输入框，可直接粘贴电脑上显示的地址 |

前提：电脑端必须是**桌面安装版**（内置「手机同步」入口），且手机与电脑在同一 Wi-Fi。

## 构建

```bash
cd android-webview
ANDROID_HOME=D:/Android/sdk JAVA_HOME=D:/Develop/jdk-17 bash build.sh
```

产物：`android-webview/鹿晓南工作台-Android-WebView.apk`。脚本会把 `../workstation.html` 复制进 `assets/` 再打包，所以改界面只需改根目录那份 HTML。

## 已验证 / 未验证

- 已验证：页面在浏览器中完整启动、无 JS 报错；`invoke('load_data_file')` 返回 `null`；`<a download>` 的 blob 被拦截并取到正确文件名；APK 清单（包名、版本、权限、图标）、签名校验通过。
- 未验证：真机（本机无设备、无模拟器镜像）上的 WebView 渲染、拍照、文件选择、下载落盘、外链跳转。
