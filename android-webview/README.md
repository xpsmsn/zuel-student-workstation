# 安卓轻量壳（WebView）

用仓库根目录的 `workstation.html`（与桌面端同一份单文件界面）直接出安卓包。

| 项目 | 数值 |
|---|---|
| APK 体积 | 约 **1.50 MB**（对比 ArkUI-X 版 57 MB，减重 **97.4%**） |
| 原生库 | 无（不含任何 `.so`） |
| 支持 ABI | 全部（armv7 / arm64 / x86 / x86_64 都能装） |
| 最低系统 | Android 5.0（API 21），要求系统 WebView ≥ Chrome 80，低版本会弹提示 |
| 签名 | debug 签名（本机 `~/.android/debug.keystore`），正式分发需换正式证书 |
| 数据 | 仅本机。业务数据存应用私有目录 `files/data`，导出文件存「下载/鹿晓南工作台」 |

## 为什么不是 ArkUI-X

ArkUI-X 的 iOS/安卓包里唯一的大件是引擎 `libarkui_android.so`：**100 MB（压缩后 35 MB）**，且不含调试符号，无法再瘦身。想压到 90% 以下必须换掉引擎，所以安卓/苹果端改为「原生壳 + 同一份 HTML 界面」，鸿蒙端继续用 ArkTS 版。

## 目录

```
AndroidManifest.xml                     清单（包名 com.luxiaonan.counselorworkstation，2.1.0/2001000）
assets/bridge.js                        注入到页面头部的桥：补出 __TAURI__.core.invoke、接管 <a download>
assets/shell-ux.js                      壳层交互层：分层返回、导出结果条、忙碌遮罩、数据降级提示
assets/mobile/mb.css                   移动端设计系统（四档圆角、七档字阶、三套主题，全部挂在 html.mb 下）
assets/mobile/mb-app.js                 移动端界面层：五个页签、弹层、接管页、五层返回栈、手机原生化
res/xml/shortcuts.xml                   长按图标的快捷方式（扫码同步 / 加待办 / 学生名单）
java/.../ReminderReceiver.java          每日提醒：AlarmManager + 通知，不常驻
java/.../MainActivity.java              WebView 宿主：https 虚拟域名服务 assets、7 个桥命令、文件选择/拍照、返回键
java/.../ShareProvider.java             文件出口（content://）：拍照临时文件、公共/私有下载目录里的导出文件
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

## 交互层（1.2.0 起）

页面与桌面端共用，安卓特有的交互缺口由 `assets/shell-ux.js` 补，不改业务逻辑：

| 能力 | 做法 | 对应问题 |
|---|---|---|
| 分层返回 | 原生 `onBackPressed` 先调 `window.__androidBack()`，页面按「扫码面板 → 忙碌中 → 锁屏 → 确认框 → 弹层 → 抽屉 → 上一级视图 → 交回原生」逐层处理 | 此前抽屉、整屏弹窗、锁屏都不吃返回键，一点返回就弹「再按一次退出」 |
| 启动占位 | 原生先铺品牌色占位层，页面 `AndroidNative.ready()` 后淡出；9 秒兜底；加载失败出中文错误页 + 「重新加载」 | 2.9 MB 单文件在低端机上白屏数秒，失败时是英文错误页 |
| 导出结果条 | 落盘改为同步接口，返回 `{name,path,uri,shared}`；底部结果条常驻 9 秒，带「打开 / 所在目录」 | 原先只有 2.2 秒 toast，用户既打不开也不知道文件在哪 |
| 权限后移 | 启动不再申请存储权限（Android 6~9）；首次导出时先解释再申请，可拒绝并改存应用内目录 | 一进应用就弹权限，没有说明 |
| 忙碌态 | 导入入口套遮罩 + 防重复点击，同步耗时操作先让遮罩画出来再执行 | 导入千行时界面卡住，用户重复点导致重复导入 |
| 数据降级提示 | 本机曾用过（`cw_seen_real`）却只读到演示数据时，顶部常驻提示条 + 「从备份恢复」 | 读不出数据会静默换成演示数据，用户误以为是自己的名单 |
| 相机恢复 | 相机失败按原因给「去设置开启相机 / 重试相机 / 用地址连接」；修复了 CAMERA 权限结果走错回调导致首次授权无效的问题 | 被拒一次只能关掉面板重开 |
| 同名不覆盖 | Android 9 及以下写公共目录前自动加 ` (1)` 序号 | 重复导出会悄悄覆盖上一份 |

以上交互（52 项断言）用 chromium 加载真实页面 + stub 原生桥做了回归，脚本在 `.scratch/<session>/wvtest2/`（未入库）。

## 构建

```bash
cd android-webview
ANDROID_HOME=D:/Android/sdk JAVA_HOME=D:/Develop/jdk-17 bash build.sh
```

产物：`android-webview/鹿晓南工作台-Android-WebView.apk`。脚本会把 `../workstation.html` 复制进 `assets/` 再打包，所以改界面只需改根目录那份 HTML。

## 已验证 / 未验证

- 已验证（chromium + stub 原生桥，52 项断言全部通过）：分层返回七层、导出结果条与「打开 / 所在目录」、老机型权限先解释再申请、拒绝后存应用内、相机被拒的三个出口、同步覆盖后可撤销且不整页刷新、导入忙碌态与防重复点击、数据降级提示与恢复入口、360px 顶栏不溢出。
- 未验证（本机无设备、无模拟器镜像）：真机上的 WebView 渲染、拍照、文件选择、MediaStore 落盘与打开、外链跳转、启动占位与错误页的实际观感。

## 移动端界面层（2.0.0）

桌面页面在窄屏上「缩一缩」不够用，因此安卓壳额外注入一层独立界面，桌面端一行未改：

| 文件 | 作用 |
|---|---|
| `assets/mobile/mb.css` | 设计系统：色板 / 字阶 / 圆角 / 间距全部走 `html.mb` 下的变量；浅色、暗黑、护眼三套主题只换变量 |
| `assets/mobile/mb-app.js` | 五个页签（学生 / 日程 / 宿舍 / 内容库 / 我的）+ 筛选弹层 + 接管页 + `window.__MB.back()` 五层返回栈 |

注入点在 `MainActivity.injectBridge()` 的**文件末尾追加**（不能按 `</head>` / `</body>` 查找——页面里有大量把 HTML 当字符串拼接的脚本，按标签找会截断脚本）。首帧渲染完成后才撤启动页；脚本异常时 7 秒后自动移除 `html.mb`，回落到原窄屏布局。

规范与实现说明见 `D:/Develop/Counselorworkstation/移动端界面设计规范.docx`；自动化回归 47 项断言（`.scratch/.../mb/test.js`）。

已实现：周次完整显示、筛选收进一行、行内只留姓名/班级宿舍/绩点、圆角与字号收口、五层返回、搜索态、多选与全选、房间弹层、三套主题、接管页文案本地化。
未做：列表分页（C1）、抽屉边缘手势（C2）——需真机与数据规模再定。

## 手机原生化（2.1.0）

桌面端有一批「Windows 才有」的能力（托盘常驻、开机自启、右键菜单、资源管理器定位、鼠标悬停），手机上没有对应物，也不该照搬。2.1.0 把它们逐个翻译成手机上的等价物：

| 桌面概念 | 手机上的做法 |
|---|---|
| 最小化到托盘 / 关闭继续运行 | 不需要：切后台自动冻结，回来在原处；状态写 localStorage |
| 开机自动启动 | 每日提醒（AlarmManager + 通知），点通知直接进待办 |
| 托盘右键菜单 | 长按桌面图标 → 扫码同步 / 加一条待办 / 学生名单（`res/xml/shortcuts.xml`） |
| 「在资源管理器中显示」 | 导出结果条的「分享」（ACTION_SEND + ContentProvider），不需要存储权限 |
| 应用内密码 | 系统生物识别 / 锁屏密码（`unlockDevice()`，无第三方依赖） |
| 手动深色开关 | 增加「跟随系统深浅色」（`onConfigurationChanged` 推给页面） |
| 固定字号 | 跟随系统字体缩放（`setTextZoom`，限制 0.85–1.6） |

同时修掉三个「入口够不着」：扫码同步原先挂在被隐藏的桌面顶栏上（现进「更多」与「我的 → 手机」）；设置页残留「最小化到系统托盘 / 开机自动启动」两块（整卡换成「手机上的常驻」）；接管页里的「鼠标停在」「在文件夹中显示（macOS 在访达里高亮）」等桌面措辞（替换表扩到 7 条）。

新增桥命令：`shareFile`、`scheduleReminder`、`cancelReminder`、`notifGranted`、`requestNotifPermission`、`unlockDevice`、`systemTheme`、`takeAction`。

测试：`mb/test.js`（47 断言）、`mb/test-and.js`（40 断言）、`mb/audit.js`（10 个接管页 × 17 个桌面词，0 残留）。改移动层请先跑 `mb/sync.sh` 再 `build.sh`。
