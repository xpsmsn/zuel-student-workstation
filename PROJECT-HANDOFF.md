# 项目接续指引（PROJECT-HANDOFF）

> **给新会话的你：先读完本文再动手。** 本文件记录截至 2026-12-20 的项目状态、已定决策、未完成事项与操作约定，避免跨会话丢失上下文。项目事实以本文件 + git 历史为准；目录速查见 `AGENTS.md` 与 `docs/REPO-MAP.md`；校内政策、AGC 规则等外部信息按最新官方口径核验。

## 1. 项目是什么

「ZUEL 辅导员工作台」（界面显示名，产品曾用名「中南大学生工作台」）：面向高校辅导员的本机学生工作台。数据只存本机，不上传服务器。

| 端 | 技术 | 当前版本 | 分发渠道 |
|---|---|---|---|
| 桌面版（Windows / macOS） | 单文件 HTML + 原生 JS，Tauri 套壳 | v2.8.6 | GitHub Releases（安装包附件） |
| 鸿蒙版（HarmonyOS NEXT） | ArkTS / ArkUI 原生 | v1.0.2 | AGC 邀请测试（.app 包，**不走 GitHub**） |
| Android | WebView 轻量壳 + 独立移动界面层 + 手机原生化 + 学生详情页 | v2.4.11（约 1.7 MB，debug 签名，**未真机验证**） | 待定；构建见 `apps/android-webview/README.md` |
| iOS | ArkUI-X（同上） | 工程就绪，待 Mac 出包 | 见 docs/release/ios-build-guide.md |

- 本地仓库根目录：`D:/Develop/Counselorworkstation`（2026-12-15 由用户从「辅导员工作台」手动改名）。
- 远程：`https://github.com/xpsmsn/zuel-student-workstation`，**公开仓库**。远程仓库名与本地文件夹名无关，不要跟着改。
- 品牌色 `#1E5A63`。鸿蒙版五页签：学生、日程、宿舍、内容库、我的。
- 学生信息模板：50 列、8 组，仅姓名与学号必填。

## 2. 目录结构（2026-12-18 多端规范化重组）

> 完整地图与 AI 协作约定见根目录 `AGENTS.md` 与 `docs/REPO-MAP.md`。

```
Counselorworkstation/
├── AGENTS.md                   ← AI 入口（先读）
├── apps/
│   ├── desktop/                ← Tauri 桌面壳（原 app/）；src/index.html 由脚本生成，勿手改
│   ├── harmony/                ← 鸿蒙工程（ArkTS/ArkUI + .arkui-x 安卓/iOS 宿主）
│   └── android-webview/        ← 安卓 WebView 轻量壳（免 Gradle；复用 shared/workstation.html）
├── shared/
│   ├── workstation.html        ← 三端共用的单文件产品本体（改界面改这个）
│   ├── index.html              ← 浏览器跳转页
│   ├── templates/student-template-full.xlsx
│   └── manual/user-manual.docx
├── scripts/                    ← 构建/测试/出包脚本（原 .build；sync/ pack/ test/）
├── docs/                       ← design|requirements|reports|release + REPO-MAP.md
├── store-assets/               ← 商店图标与素材（截图不入库）
├── assets/                     ← 校徽源文件 school-badge.ico
├── release/                    ← 桌面版打包产物（不入库）
├── archive/                    ← 本地归档：旧构建、测试 exe、外部素材、历史备份（不入库）
└── .github/workflows/          ← macOS / iOS 构建工作流
```

**构建脚本的相对位置**：`scripts/sync/build-desktop.js` 自动定位仓库根，读取 `shared/workstation.html` 并生成 `apps/desktop/src/index.html`；`scripts/pack/pack-release.py` 从 `apps/desktop/src-tauri/target/release` 取产物写入 `release/`。

## 3. 历史已完成的工作（git 可查）

### 2026-12-24：v2.8.5 → v2.8.6（拖拽导入、困难认定、学号匹配）

- **拖拽导入**：`dropFileTo` / `dropDragOver` / `dropDragLeave` 补齐（此前 `ondrop` 指向未定义函数，
  拖入即报错）；拖到**窗口任意位置**自动开导入向导并读文件，弹窗内拖入＝换文件重新解析。
  桌面壳维持 `dragDropEnabled:false`。
- **困难认定**：`评定困难等级 → 困难等级` 等表头归一、`hardship` 表类型识别（只按学号更新现有学生）、
  新字段分组「困难认定」、列表默认列 / 筛选 / 预设「困难认定学生」/ 总览环形卡 / 「特别困难学生」提醒 /
  完整度进度条接入。真实模板 49 行全部匹配（特别困难 17 / 一般困难 32）。
- **学号匹配**：真实名册 187 人中 84 人学号尾部带空格 → 新增 `cleanIdText` / `studentIdOf`，
  `load()` 一次性迁移并落盘；合并 / 困难认定预览 / 成绩导入三处两侧统一走 `studentIdOf`；
  未匹配时结果页给「位数一致 / 不一致」的诊断。
- 验证：`check-syntax` 8 块通过；`test-import` / `test-v196` / `test-library` / `test-award-filter` /
  `test-multisort` / `test-delete-backup` / `test-desktop` 全通过；真实数据 + 真实模板端到端核验通过。
- 产物：`release/ZUEL 辅导员工作台-v2.8.6-{绿色版.exe,安装程序.exe,单位部署.msi}`，**未签名**（本机无
  `.signing/` 证书材料）；需要时用 `scripts/pack/sign-release.ps1` 补签。
- **安卓联动**：APK 升到 2.4.12 / 2004012，随同一 Release 发布；手机侧补「困难认定」筛选与卡片标签，
  三项修复随共用 HTML 自动进入 APK；回退了 12-23 未提交的「删完批次自动回填演示数据」。
- **发布脚本**：`scripts/pack/publish-release.py` 改为自拼 Release 正文（简介 + 本版内容 + 附件对照表 +
  校验），自动生成并上传 `SHA256SUMS.txt`，令牌优先取 `GH_TOKEN` / `gh auth token`。

### 2026-12-20：v2.8.4 → v2.8.5（勾选修复、演示数据脱敏、导入清洗/多表合并、签名准备）

- 2.8.4：修复勾选跳顶；演示/种子数据替换为明显虚构占位值；空值哨兵清洗；同类型多表自动合并；
  `test-import` 165 ✓ / 0 ✗；`test-library` / `test-v196` / `test-week-calib` 重写转绿。
- 2.8.5：版本号升级（`apps/desktop/package.json` → `APP_VER` / `tauri.conf.json` / `Cargo.toml`）；
  代码签名准备：`scripts/pack/sign-release.ps1` 从环境变量 `SIGN_CERT_PFX` / `SIGN_CERT_PASSWORD` /
  `SIGN_TIMESTAMP_URL`（或 `SIGN_CERT_THUMBPRINT`）读取证书，缺证书明确报错退出；
  `docs/release/windows-signing.md` 更新现状与证书获取路径对比；`.gitignore` 增加证书 / 私钥忽略规则；
  `家庭电话` 与 `家长电话` 保持独立字段、不做互补合并（产品已符合，不改代码）。
- 当前产物：`release/ZUEL 辅导员工作台-v2.8.5-{绿色版.exe,安装程序.exe,单位部署.msi}`，已用**校内自签根 CA 签发的代码签名证书**签名（2026-12-20 第六轮；根证书需校内受信，部署说明见 `docs/release/internal-signing.md`）。

### 2026-12-18：桌面端 v2.8.3 启动修复 + 多端目录重组

- **移除启动期杀进程逻辑**：删掉 `has_orphan_webview2` / `kill_orphan_webview2`（全机进程枚举 + 隐藏启动命令行强杀 `msedgewebview2`），消除杀软「危险程序」拦截源。
- **启动失败可见**：`Cargo.toml` 去掉 `panic = "abort"`；panic hook 弹原生 MessageBox 并写 `%TEMP%\zuel-workstation-error.log`；`.run()` 错误显式处理；托盘失败不再 panic。主窗口恢复 Tauri 标准自动创建（曾短暂用 `create:false` + `setup` 自建，实测只出托盘不出窗口，已回退）。
- **目录重组**：`apps/{desktop,harmony,android-webview}`、`shared/{workstation.html,index.html,templates/,manual/}`、`.build/` → `scripts/`；测试 exe / 旧版 2.8.2 包 / dist / testdir / github-profile 素材移入 `archive/`（不入库）；根目录 3 份 docx 归入 `docs/design|reports/`。
- **AI 文档**：新增 `AGENTS.md`、`docs/REPO-MAP.md`；README / DEVELOPING / QUICKSTART / scripts/README / 各子工程 README / 工作流路径同步更新。
- 产物：`release/ZUEL 辅导员工作台-v2.8.3-{绿色版.exe,安装程序.exe,单位部署.msi}`（11:17 构建，仍未签名）。
- 已知遗留：`test-library` / `test-v196` / `test-delete-backup` / `test-import` 仍有 HEAD 以来的既有失败；桌面产物无代码签名。

### 2026-12-15：多端整合 + 路径英文化 + 隐私清理（git 可查）

原 5 个未推送提交（3af4ca6 / efd861e / 3626788 / 76ef4f8 / dfe1cf4，含隐私截图）已重写为干净提交：

| 提交 | 内容 |
|---|---|
| `57d9621` | 多端重组 + 路径英文化 + 隐私清理（合并自上述 5 个提交，隐私文件不再出现在任何待推送历史中） |
| 后续提交 | README 重写为双平台版、DEVELOPING 补鸿蒙构建章节、CHANGELOG 补重组记录、本文件更新 |

隐私清理明细（原件均本地留档于 `archive/privacy-removed-20261215/` 与 `archive/build-archive/`）：
- comparisons/ 5 张真机截图 → archive/privacy-removed-20261215/comparisons/
- visual-refactor-plan.docx 两张含真实师生信息的内嵌图 → 占位图（原件同目录留档）；
  redesign-review-issues.docx 内嵌图经逐张核验为虚构样品与空日程页，未动
- verify-real.js（写死真实学号/姓名/成绩）→ archive/build-archive/verify-real.js
- workstation.html 注释中 2 处真实学号、test-v196.js 中真实同事姓名 → 虚构示例
- docs/design/assets/ 与 samples/ 全部图片逐张核验为虚构演示数据，可公开

**2026-12-15 已经用户确认并推送**（origin/main = dc75ea9）。远程终验：comparisons/ 与 verify-real.js 均 404，README 为新版。
仓库简介已改为双平台表述，topics 已加 harmonyos/arkts/arkui/tauri/offline-first/student-management。
个人主页仓库 xpsmsn/xpsmsn 已同步改版（pin 展板 + 数字面板 + 贪吃蛇），snake.yml 工作流已部署并跑通，动画每日自动刷新。

验证过的链路：`node scripts/sync/build-desktop.js` 正常生成桌面版；`scripts/test/read-xlsx.py` 正常读模板；鸿蒙构建脚本全用相对路径，DevEco 装在 `D:/Develop/DevEco Studio`。
注意：test-v196 / test-library / test-import 在 HEAD 上本就有失败项与 lsGet 报错（脱敏前后一致，非本次改动引入），待修。

## 4. 已定决策与约定（不要推翻重来）

1. **多端路线 = ArkUI-X**：复用现有 ArkTS/ArkUI 代码，安卓/iOS 宿主工程自动生成在 apps/harmony/.arkui-x/ 下。不选 Flutter（重写成本不划算）。iOS 出包必须有 macOS + Xcode + Apple 开发者账号；安卓 APK 可在 Windows 构建。迁移第一步是 `ace modify` + `ace analysis` 量化不支持的 API。
2. **隐私红线**（仓库公开）：signing/（密钥密码）、agconnect-services.json、release-out/、images/、上架截图、商店原图、archive/、.backup/、.scratch/ 一律不入库，.gitignore 已覆盖。真实学生数据绝不进 git。
3. **中文保留范围**：界面显示名、报告正文、用户下载/导出拿到的文件名（应用内导出模板仍叫「学生信息模板（全量版）.xlsx」，见 workstation.html 的 TPL_XLSX_NAME 与 MineTab.ets 的 newFileNames）——这些是给人看的文案，不是开发路径，**不要英文化**。
4. **鸿蒙分发**：.app 上传 AGC「软件包管理」，走邀请测试；GitHub Releases 只放桌面版安装包。
5. **不伪造数据**：演示/样品用虚构数据（samples/ 已是虚构）；未核实的事实标「待核实」。
6. **备份习惯已改**：鸿蒙工程有 git 历史后不再手工复制 backup 文件夹；archive/harmony-manual-backups/ 里的 7 个旧备份确认无用后可清理（需用户点头）。
7. 旧空壳目录 `D:/Develop/辅导员工作台` 是客户端自动重建的会话脚手架，无项目文件，可删（需用户点头）；工作区应绑定 Counselorworkstation。

## 5. 未完成事项（按优先级）

### 5.1 GitHub 推送（已完成，2026-12-15）
- 用户过目 README 与主页草稿后确认推送；项目仓库与主页仓库均已上线，简介/topics 已配套更新。
- 不动：桌面版 Releases 附件、版本号、CI 配置。
- **新发现的遗留风险（待用户决定）**：已推送的公开历史中，`中南大学生工作台.html`（workstation.html 旧名）注释含 2 处真实学号，`.build/test/verify-real.js` 含真实学号、1 个真实姓名与真实成绩。当前 HEAD 已脱敏，但旧历史仍可公开访问。彻底清除需重写公开历史 + force push（或转私有重建），影响面大，未征得同意前不动。

### 5.2 鸿蒙 1.0.2 发布遗留（详见 docs/release/harmony-beta-release-guide.docx）
- AGC 实际提交的是 1.0.2 还是旧 1.0.1，待确认。
- 托管隐私弹窗在**全新安装**下是否触发，未验证。
- 隐私政策页首次返回曾退至桌面，原因未定位。
- 三级灰对比度 2.6:1，低于 4.5:1，有驳回风险；以 AGC 提交页实测为准。
- 邀测流程未走完：实名 → AGC 建应用 → 证书 Profile → 传 .app。

### 5.3 多端开发（2026-12-15 已启动，详见 docs/reports/arkui-x-android-ios-report.md）
- 鸿蒙 APK 构建脚本仍保留：`cd apps/harmony && bash scripts/build-android.sh`（产物在 `apps/harmony/release-out/`，未入库）。
- 环境：ArkUI-X SDK 6.1.1.100（API 24）在 `C:/Users/xpsms/AppData/Local/ArkUI-X/Sdk/24`；JDK17 `D:/Develop/jdk-17`；Android SDK `D:/Android/sdk`；ace 配置与坑位见报告第 2 节。
- 代码适配：新增 `common/Platform.ets`（桥接 + 剪贴板），UiHelper/三个 Tab/MineTab 小改；鸿蒙回归构建已通过。安卓原生桥 `WorkstationBridge.java` 已实现（复制/打开链接/拨号）。
- **iOS**：宿主工程已定制（Bundle ID/应用名/图标/版本），Windows 无法编译；脚本 `scripts/build-ios.sh` + 指南 `docs/release/ios-build-guide.md` 已备好，OC 版桥接待补。
- **路线变更（2026-12-15 夜）**：ArkUI-X 安卓包 57 MB、相机/浏览器打不开，已改走「WebView 轻量壳」——`apps/android-webview/`，APK **1.46 MB（减重 97.4%）**，界面与桌面端共用 `shared/workstation.html`。ArkUI-X 路线保留在 `apps/harmony/` 备查，安卓不再用它出包。
- 安卓 1.2.0 已补交互：分层返回、启动占位与失败页、导出结果条（打开/所在目录）、存储权限后移、导入忙碌态、数据降级提示、相机失败恢复路径、同步覆盖可撤销、同名导出不覆盖。回归 52 项断言通过（chromium + stub 原生桥），**真机仍未验证**。
- 待办：安卓真机验证（优先）、正式签名（当前 debug）、iOS 出包（CI 第 6 轮为平台侧失败，需重跑）。安卓/iOS 暂无首启隐私弹窗，上架前按渠道要求补。

## 6. 新会话操作清单

1. 读本文件 → `git log --oneline -8` 与 `git status` 核对现状。
2. 涉及推送：先过 5.1 隐私门禁，推送=公开，必须用户明确同意。
3. 改桌面界面：先读 `docs/design/visual-design-spec.md`（字阶/圆角/色彩/焦点硬约束）；只改 `shared/workstation.html`，改完跑 `node scripts/sync/build-desktop.js`。
4. 改鸿蒙：DevEco 打开 apps/harmony/；真机安装用 `bash apps/harmony/scripts/build-and-install.sh`；出上架包用 `bash apps/harmony/scripts/build-release.sh`（签名材料在 apps/harmony/signing/release/，勿提交勿外传）。
5. 用户偏好：反馈意见口语化、不用专业词汇、不加标题；交付物给可点击的文件链接；用户可能移动文件，处理前先确认实际位置。