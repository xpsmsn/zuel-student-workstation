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

## 构建

```bash
cd android-webview
ANDROID_HOME=D:/Android/sdk JAVA_HOME=D:/Develop/jdk-17 bash build.sh
```

产物：`android-webview/鹿晓南工作台-Android-WebView.apk`。脚本会把 `../workstation.html` 复制进 `assets/` 再打包，所以改界面只需改根目录那份 HTML。

## 已验证 / 未验证

- 已验证：页面在浏览器中完整启动、无 JS 报错；`invoke('load_data_file')` 返回 `null`；`<a download>` 的 blob 被拦截并取到正确文件名；APK 清单（包名、版本、权限、图标）、签名校验通过。
- 未验证：真机（本机无设备、无模拟器镜像）上的 WebView 渲染、拍照、文件选择、下载落盘、外链跳转。
