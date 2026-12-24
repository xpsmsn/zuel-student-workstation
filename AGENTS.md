# AGENTS.md · 给 AI 协作者的项目入口

> 任何 AI / 新协作者接手本仓库：**先读完本文件，再读 `docs/PITFALLS-AND-RULES.md`（踩过的坑、命名规范、
> 发版清单、GitHub 上传规则），最后按需读 `docs/REPO-MAP.md`**。
> 这里只放「必须知道、否则容易改坏」的事实；详细地图见文末。

## 1. 一句话定位

**ZUEL 辅导员工作台**（产品显示名，曾用名「中南大学生工作台 / 鹿晓南工作台」）：
面向高校辅导员的本机学生工作台。核心是一份**单文件 HTML + 原生 JS**
（`shared/workstation.html`），桌面端用 Tauri 套壳，移动端用 WebView / ArkTS 复用同一套数据格式。
**数据只存本机，全程不联网、不上报。**

## 2. 仓库地图（速查）

| 路径 | 是什么 | 改动注意 |
|---|---|---|
| `shared/workstation.html` | **产品本体**（三端共用，约 1.2 万行单文件） | 业务逻辑 / 界面只改这里；改完跑 `node scripts/sync/build-desktop.js` |
| `shared/index.html` | 浏览器跳转页 | 指向 `workstation.html` |
| `shared/templates/student-template-full.xlsx` | 学生信息模板（50 列 8 组） | 被构建脚本与界面内嵌引用 |
| `shared/manual/user-manual.docx` | 用户使用手册 | 发布时随包 |
| `apps/desktop/` | 桌面端 Tauri 壳（Windows / macOS） | `src/index.html` **自动生成、勿手改**；Rust 代码在 `src-tauri/src/` |
| `apps/desktop/src-tauri/src/lib.rs` | 桌面壳命令（导出落盘 / 外链 / 托盘 / 单实例 / 开机自启 / 手机同步服务） | 启动逻辑见 §5 红线 |
| `apps/harmony/` | 鸿蒙版（ArkTS / ArkUI 原生工程，含 `.arkui-x` 安卓/iOS 宿主） | 签名材料在 `signing/`，**绝不入库** |
| `apps/android-webview/` | 安卓 WebView 轻量壳（免 Gradle） | `build.sh` 会把 `shared/workstation.html` 复制进 `assets/` |
| `scripts/` | 构建 / 测试 / 出包脚本（原 `.build/`） | 相对路径以仓库根为基准，移动目录后需同步 |
| `docs/` | 设计规范、需求、评审报告、发布指南 | **改界面前必读 `docs/design/visual-design-spec.md`** |
| `docs/REPO-MAP.md` | 完整仓库地图与命令清单 | 目录变更后必须同步更新 |
| `docs/PITFALLS-AND-RULES.md` | 踩过的坑 + 命名/发版/GitHub 上传规范 | **动手前必读**，新坑出现时补进去 |
| `store-assets/` | 商店图标与素材 | 上架截图不入库 |
| `release/` | 桌面版打包产物（本机，不入库） | 打包脚本自动写入 |
| `archive/` | 本机归档：旧构建、测试 exe、外部素材、历史备份 | 不入库；不要从这里引用运行时资源 |

## 3. 最常用命令（在仓库根执行）

```bash
# 同步 原型 -> 桌面版前端（改完 shared/workstation.html 必跑）
node scripts/sync/build-desktop.js

# 语法 / 回归测试
node scripts/test/check-syntax.js shared/workstation.html
node scripts/test/test-desktop.js apps/desktop/src/index.html

# 桌面版构建（版本号唯一来源：apps/desktop/package.json）
cd apps/desktop && npm run build
# 打包到 release/（复制改名 + 同步文档文件名）
python scripts/pack/pack-release.py

# 安卓 WebView 壳
cd apps/android-webview && bash build.sh

# 鸿蒙（DevEco 打开 apps/harmony；或用脚本）
cd apps/harmony && bash scripts/build-and-install.sh
```

## 4. 硬性约束（违反会出事故）

1. **版本号唯一来源**：`apps/desktop/package.json` 的 `version`。
   运行 `node scripts/sync/sync-version.js` 会同步到 `shared/workstation.html` 的 `APP_VER`、
   `apps/desktop/src-tauri/tauri.conf.json`、`apps/desktop/src-tauri/Cargo.toml`。
2. **`apps/desktop/src/index.html` 是生成物，禁止手改**；改原型后跑 `scripts/sync/build-desktop.js`。
3. **`identifier`（`cn.edu.zuel.studentworkstation`）永远不要改**：它决定用户本机数据目录，改了 = 老师数据丢失。
4. **隐私红线**（仓库公开）：真实学生数据、含真实师生信息的截图、签名材料
   （`apps/harmony/signing/`、`agconnect-services.json`）、`archive/`、`.backup/`、`.scratch/`
   一律不入库。`.gitignore` 已覆盖，但新增目录前要确认。
5. **中文保留范围**：界面显示文案、报告正文、用户下载/导出拿到的文件名保持中文；
   仅开发用文件名/目录名用英文。
6. **不伪造数据**：文档/测试里的示例必须用虚构数据；未核实事实标注「待核实」。
7. **设计规范**：改界面前先读 `docs/design/visual-design-spec.md` 与
   `docs/design/windows-design-system.md`（字阶、圆角、色彩、焦点环、无障碍是硬约束）。

## 5. 桌面壳启动红线（2026-12-18 事故后新增）

**禁止在启动路径里做任何「系统级侵入」行为**：

- 禁止枚举全机进程、禁止在隐藏窗口里拉起 `powershell.exe` / `cmd.exe`、
  禁止 `Stop-Process` / `taskkill` / 强杀其它进程（哪怕只杀「孤儿」 webview2）。
  这些行为会触发杀软（火绒 / 360 / Defender）的「危险程序」拦截，也会误伤其它应用。
- 主窗口沿用 Tauri 标准启动流程：按 `tauri.conf.json` 的 `apps.desktop.src-tauri.app.windows`
  自动创建（`setup` 只做兜底检查 + 托盘）。
  ⚠️ 2026-12-19 更正：本条原先写的「`create:false` + setup 自建会返回 Ok 但不产生可用窗口」是误判——
  仓库里从来没有 `create:false` 的实现。「进程驻留托盘却没有界面」的真实根因是 **WebView2 环境创建失败**
  （`CreateCoreWebView2EnvironmentWithOptions` 返回 `HRESULT(0x800700AA)`，主窗口建后即销毁、webview2 子进程不起），
  且与 exe 所在目录强相关，详见 `docs/reports/startup-webview2-errorbusy-2026-12-19.md`。
  排查这类问题先看错误日志与 webview2 子进程，**不要**改窗口创建顺序来「修」。
- `Cargo.toml` **不要**加回 `panic = "abort"`；启动失败时由 panic hook 弹原生
  `MessageBox` 并写日志（`%TEMP%\zuel-workstation-error.log`），不静默退出。
- 发布产物未签名或未部署受信任根证书会被 SmartScreen / 杀软提示；签名与部署见 §7。
- 可执行文件允许中文文件名，内部及外部调用一律用 Unicode API；
  批处理启动器（`release/启动工作台.bat`）需保存为 GBK/ANSI 编码（cmd 默认代码页 936），
  或在脚本首行加 `chcp 65001 >nul` 后存为 UTF-8。

## 6. 数据与同步架构（一句话版）

- 数据存 WebView 的 `localStorage` + `localStorage` 快照镜像到
  `%APPDATA%\cn.edu.zuel.studentworkstation\`（`apps/desktop/src-tauri/src/lib.rs` 的
  `save_data_file` / `load_data_file` / `data_dir`）。
- 桌面「手机同步」：Rust 起一个**只监听局域网**的临时 HTTP 服务（`src-tauri/src/sync.rs`），
  手机扫码取数（单向，不回写电脑），口令每次启动随机生成、过期失效。
- 鸿蒙 / 安卓 / iOS 复用同一数据格式；改字段需三端同步考虑。

## 7. 发布与签名

- 桌面版安装包走 GitHub Releases（`release/*.exe|msi|dmg` 不入库，`.gitignore` 已忽略）。
- 鸿蒙 `.app` 走 AppGallery Connect「软件包管理」，**不走 GitHub Releases**。
- 桌面版 **v2.8.5 已签名**（校内自签根 CA 签发；校内受管电脑导入根证书后 `Get-AuthenticodeSignature`
  = Valid，校外/未信任机器仍可能 SmartScreen 提示）；**v2.8.6 因本机没有 `.signing/` 证书材料而重新构建为
  未签名**，需要签名时用 `scripts/pack/sign-release.ps1` 补签后重传附件。部署与运维见
  `docs/release/internal-signing.md`，公信 OV/EV 等校外方案对比见 `docs/release/windows-signing.md`。
  签名脚本为 `scripts/pack/sign-release.ps1`（从环境变量 `SIGN_CERT_PFX` / `SIGN_CERT_PASSWORD` /
  `SIGN_TIMESTAMP_URL` 或证书库指纹 `SIGN_CERT_THUMBPRINT` 读取，缺证书明确报错退出）；
  根 CA / 叶子证书 PFX 与口令只在被忽略的 `.signing/`，**绝不入库**，根 CA 私钥需离线备份。
  删掉启动期杀进程逻辑只是消除「像恶意软件」的行为特征。

## 8. 目录变更后怎么维护本文档

新增 / 移动顶层目录、脚本入口或关键文件时，同步更新：
1. 本文件 §2 表格；
2. `docs/REPO-MAP.md` 的目录树与命令表；
3. `README.md` 的「仓库结构」；
4. `scripts/README.md`（若涉及脚本）。

## 9. 延伸阅读

- `docs/PITFALLS-AND-RULES.md` —— 踩坑清单、命名规范、发版清单、GitHub 上传规则（接手第一份读这个）
- `docs/REPO-MAP.md` —— 完整目录树（含每个子目录的作用、关键文件、忽略规则）
- `README.md` —— 产品概览与下载
- `QUICKSTART.md` —— 3 分钟上手
- `DEVELOPING.md` —— 跨校迁移、二次开发、鸿蒙/安卓/iOS 构建
- `PROJECT-HANDOFF.md` —— 跨会话接续状态
- `CHANGELOG.md` —— 版本变更历史
- `docs/design/visual-design-spec.md` —— 界面硬性规范
