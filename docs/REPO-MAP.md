# 仓库地图 · REPO-MAP

> 面向 AI 协作者与新维护者的完整目录说明。**速查约定见根目录 `AGENTS.md`；踩过的坑、命名规范、
> 发版清单与 GitHub 上传规则见 `docs/PITFALLS-AND-RULES.md`**。
> 最后更新：2026-12-24（v2.8.6 发布 + 安卓 2.4.12 + 发布脚本改造）。

## 1. 顶层目录树

```
Counselorworkstation/
├── AGENTS.md                        # AI 协作入口（红线、常用命令、维护约定）
├── README.md                        # 产品概览 / 下载 / 平台支持
├── QUICKSTART.md                    # 3 分钟上手
├── DEVELOPING.md                    # 跨校迁移 + 二次开发 + 各端构建
├── PROJECT-HANDOFF.md               # 跨会话接续状态
├── CHANGELOG.md                     # 更新日志
├── LICENSE / NOTICE / CITATION.cff  # Apache-2.0、二创署名、引用元数据
├── .gitignore                       # 隐私与生成物忽略规则
├── .github/workflows/
│   ├── build-macos.yml              # macOS 通用二进制 dmg 构建（GitHub Actions）
│   └── ios-build.yml                # iOS 模拟器包构建（ArkUI-X，macOS runner）
│
├── apps/                            # 各平台壳 / 原生工程
│   ├── desktop/                     # 桌面端 Tauri 2 壳（Windows / macOS）
│   ├── harmony/                     # 鸿蒙版 ArkTS/ArkUI 工程（含 .arkui-x）
│   └── android-webview/             # 安卓 WebView 轻量壳
│
├── shared/                          # 跨端共用的产品本体与交付物
│   ├── workstation.html             # ★ 单文件产品本体（HTML+CSS+JS）
│   ├── index.html                   # 浏览器跳转页（指向 workstation.html）
│   ├── templates/
│   │   └── student-template-full.xlsx
│   └── manual/
│       └── user-manual.docx
│
├── scripts/                         # 构建 / 测试 / 出包脚本（原 .build/）
│   ├── README.md                    # 脚本说明与调用关系
│   ├── sync/                        # 原型 → 桌面前端同步、版本号对齐
│   ├── pack/                        # 图标 / 安装包 / 发布脚本
│   ├── test/                        # 语法与回归测试
│   ├── sites.json                   # 多学校适配站点表
│   ├── manual-full.md / manual-chapters.md  # 手册 Markdown 源
│   └── release-notes.md             # 发布说明源（Release 正文）
│
├── docs/                            # 文档
│   ├── REPO-MAP.md                  # 本文件
│   ├── SOP.md                       # 标准作业流程
│   ├── design/                      # 视觉规范、设计系统、评审整改记录、样品图
│   ├── platforms/                   # 四端索引（windows / android / ios / harmony）
│   ├── requirements/                # 需求与字段规范
│   ├── reports/                     # UI 评审、整改报告、安卓端审查与优化说明
│   ├── release/                     # 发布指南、隐私政策、iOS 构建指南
│   ├── references/                  # 参考资料
│   ├── decisions/ discussions/ features/   # 决策 / 讨论 / 功能模板
│
├── assets/                          # 品牌源资源（school-badge.ico）
├── store-assets/                    # 商店图标与素材（desktop / harmony / ip）
├── release/                         # 桌面版出包输出目录（本机，不入库）
├── archive/                         # 本机归档（不入库）：旧构建、测试 exe、历史素材
├── images/                          # 本机截图素材（不入库，可能含真实数据）
├── .backup/ .scratch/ .verify/      # 本机备份 / 会话过程 / 核验产物（不入库；核验脚本在 scripts/test/）
└── .workbuddy/                      # 本机会话记忆与日志（不入库）
```

## 2. 各端工程说明

### 2.1 `apps/desktop/` —— 桌面端（Windows / macOS）
```
apps/desktop/
├── package.json              # 版本号唯一来源 + npm scripts
├── package-lock.json
├── src/
│   └── index.html            # 生成物：shared/workstation.html + 桌面适配层 + 手机同步层
└── src-tauri/
    ├── Cargo.toml            # Rust 依赖与 release profile（禁止 panic = "abort"）
    ├── tauri.conf.json       # 窗口（main 由 Tauri 按配置自动创建）、CSP、bundle 配置
    ├── capabilities/         # Tauri 权限声明
    ├── icons/                # 应用图标
    └── src/
        ├── main.rs           # 入口，调用 lib::run()
        ├── lib.rs            # 桌面命令：导出落盘 / 外链 / 托盘 / 单实例 / 自启 / 数据文件
        └── sync.rs           # 局域网手机同步 HTTP 服务（只监听局域网）
```
- 前端来源：`shared/workstation.html`，由 `scripts/sync/build-desktop.js` 注入：
  1. 桌面适配层（导出落盘、外链走系统浏览器、关右键菜单）；
  2. 手机同步层（二维码 + 同步面板）。
- 入口：`cd apps/desktop && npm run sync` / `npm run build`。

### 2.2 `apps/harmony/` —— 鸿蒙版（ArkTS / ArkUI 原生）
- 页面：`entry/src/main/ets/pages/`，数据模型：`entry/src/main/ets/model/`。
- 构建脚本：`scripts/build-and-install.sh`（真机）、`scripts/build-release.sh`（上架 .app）。
- 跨平台宿主：`.arkui-x/android`、`.arkui-x/ios`（ArkUI-X 路线，保留备查）。
- 签名材料：`signing/`（**绝不入库**）。`.app` 走 AGC 上传，不走 GitHub Release。
- 详细说明见 `apps/harmony/README.md`。

### 2.3 `apps/android-webview/` —— 安卓轻量壳
- 复用 `shared/workstation.html`，外挂 `assets/mobile/` 移动界面层与原生桥接。
- `bash build.sh` 一键构建（aapt2 + javac + d8 + apksigner，无需 Gradle）。
- 产物：`鹿晓南工作台-Android-WebView.apk`（本地构建，当前 debug 签名）。
- 详细说明见 `apps/android-webview/README.md`。

### 2.4 `shared/` —— 三端共用产品本体
- `workstation.html`：全部业务逻辑与界面（原生 JS，无构建步骤，可直接浏览器打开）。
- 关键搜索锚点：`字段别名表`、`APP_VER`、`downloadCsv`、`ZUEL_SYS`。
- 修改后**必须**运行：
  - `node scripts/sync/build-desktop.js`
  - `node scripts/test/check-syntax.js shared/workstation.html`
  - `node scripts/test/test-desktop.js apps/desktop/src/index.html`

## 3. 脚本清单（`scripts/`）

| 脚本 | 作用 |
|---|---|
| `sync/sync-version.js` | 以 `apps/desktop/package.json` 为准同步版本号到 HTML / tauri.conf.json / Cargo.toml |
| `sync/build-desktop.js` | 由 `shared/workstation.html` 生成 `apps/desktop/src/index.html` |
| `sync/sync-layer.js` / `sync/vendor-qrcode.js` | 手机同步面板与二维码库（被 build-desktop 注入） |
| `pack/pack-release.py` | 把 `target/release` 产物复制改名进 `release/`，并同步文档里的版本文件名 |
| `install-root-cert.ps1` | 信办单机安装内部根证书到 `Cert:\LocalMachine\Root` 并核验 v2.8.5 安装包签名（`-VerifyOnly` 仅核验；见 `docs/release/internal-signing.md`） |
| `pack/sign-release.ps1` | 给 `release/` 下当前版本 exe / msi 做 Authenticode 签名（环境变量提供证书，缺证书报错退出；见 `docs/release/windows-signing.md`） |
| `pack/publish-release.py` | 创建/更新 GitHub Release 并上传附件 |
| `pack/make-release.py` | 旧版发布脚本（保留） |
| `pack/make-icons.py` / `make-icns.py` | 由校徽生成 ico / icns 图标 |
| `test/check-syntax.js` | 校验 `shared/workstation.html` 各 `<script>` 块语法 |
| `test/test-desktop.js` | 桌面适配层回归（28 项） |
| `test/test-import.js` / `test-library.js` / `test-v196.js` 等 | 导入 / 内容库 / 历史回归测试 |
| `test/read-xlsx.py` / `embed-templates.py` | 读 Excel 模板 / 把内置模板重新内联进 HTML |
| `test/spec-check.mjs` / `survey-css.mjs` / `shot-*.mjs` 等 16 个 | 设计核验脚本（原 `.verify/`）：对比度与焦点环、字号档统计、截图、像素比对；产物写 `.verify/`（已忽略） |

> 说明：`test-library.js`、`test-v196.js`、`test-import.js` 在重组前的 HEAD 上就存在已知失败项
> （见 `PROJECT-HANDOFF.md`），与目录移动无关。

## 4. 构建与发布链路

```
shared/workstation.html
   │  scripts/sync/build-desktop.js（内部先调 sync-version.js）
   ▼
apps/desktop/src/index.html
   │  cd apps/desktop && npm run build（tauri build）
   ▼
apps/desktop/src-tauri/target/release/{exe, bundle/nsis/*.exe, bundle/msi/*.msi}
   │  python scripts/pack/pack-release.py
   ▼
release/ZUEL 辅导员工作台-v<版本>-{绿色版.exe,安装程序.exe,单位部署.msi}
```

- GitHub Release 附件用英文 ASCII 名（见 `pack-release.py` 输出）；
- macOS `.dmg` 由 `.github/workflows/build-macos.yml` 在云端 macOS 构建；
- iOS 模拟器包由 `.github/workflows/ios-build.yml` 构建。

## 5. 忽略与隐私规则（`.gitignore` 摘要）

| 规则 | 原因 |
|---|---|
| `apps/desktop/src-tauri/target/`、`node_modules/`、`apps/desktop/src/index.html` | 可重新生成的依赖与产物 |
| `release/*.exe|*.msi|*.dmg` | 二进制走 Release，不进库 |
| `archive/`、`.backup/`、`.scratch/`、`.verify/`、`images/` | 本机归档 / 过程数据 / 核验产物 / 可能含真实信息截图 |
| `apps/harmony/signing/`、`agconnect-services.json`、`release-out/` | 签名与密钥材料、AGC 产物 |
| `apps/android-webview/build/`、`*.apk`、`assets/workstation.html` | 安卓构建中间物与产物 |

## 6. 历史路径对照（旧文档可能仍用旧名）

| 旧路径 | 新路径 |
|---|---|
| `workstation.html`（根目录） | `shared/workstation.html` |
| `index.html`（根目录） | `shared/index.html` |
| `student-template-full.xlsx` | `shared/templates/student-template-full.xlsx` |
| `user-manual.docx` | `shared/manual/user-manual.docx` |
| `app/` | `apps/desktop/` |
| `harmony/` | `apps/harmony/` |
| `android-webview/` | `apps/android-webview/` |
| `.build/` | `scripts/` |
| `.verify/*.mjs` | `scripts/test/*.mjs` |

> 2026-12-15 之前的 CHANGELOG / docs/reports 等历史文档里的路径未逐一改写，按上表对照即可。
