# 踩坑与规范 · 接手必读

> 这份文件只写「不照做就会坏」的东西：前人踩过的坑、硬性的命名与流程规则、发版与 GitHub 上传的做法。
> 产品结构、目录树、命令清单不在这里（见 `AGENTS.md` 与 `docs/REPO-MAP.md`）。
>
> 推荐读法：**第 0 节 → 第 1 节 → 第 2 节（按你要改的领域挑小节）→ 第 6 节**。
> 只发版不改代码，直接读第 6、7 节。

---

## 0. 三分钟建立基线

```bash
cd <仓库根>
node scripts/test/check-syntax.js shared/workstation.html     # 8 个 script 块语法
node scripts/test/test-import.js shared/workstation.html       # 导入/合并/学号匹配
node scripts/test/test-v196.js shared/workstation.html
node scripts/test/test-library.js shared/workstation.html      # 注意：这几个要带参数
node scripts/test/test-award-filter.js shared/workstation.html
node scripts/test/test-multisort.js shared/workstation.html
node scripts/test/test-delete-backup.js shared/workstation.html
node scripts/test/test-desktop.js apps/desktop/src/index.html   # 28 项
```

全绿再动手。任何一项红了先当成自己的问题排查，不要「先改别处」。

---

## 1. 三条线，先分清在改哪一条

| 线 | 本体 | 改动影响面 |
|---|---|---|
| 产品内核 | `shared/workstation.html`（单文件 HTML + 原生 JS，约 1.2 万行） | 桌面、安卓、iOS 全部 |
| 桌面壳 | `apps/desktop/`（Tauri 2 + WebView2 / WKWebView） | 仅 Windows / macOS |
| 移动壳 | `apps/android-webview/`（免 Gradle 的 WebView 壳）、`apps/harmony/`（ArkTS） | 仅对应平台 |

两条铁律：

1. 业务逻辑、字段、导入、导出**只在 `shared/workstation.html` 改**，改完必须
   `node scripts/sync/build-desktop.js` 再构建桌面端。
2. `apps/desktop/src/index.html` 是**生成物**，禁止手改；改了会在下一次同步时被覆盖，
   更糟的是本地验证通过、发出去的包却没有那个改动。

---

## 2. 踩过的坑

### A. 导入与数据

**A1 · 学号首尾空格让「按学号匹配」全线失效（2026-12-24）**
- 现象：拿《困难生申请信息.xlsx》更新学生，49 行只匹配 27 人；老师以为是表做错了。
- 根因：本机真实名册 187 人里 **84 人学号尾部带 1 个空格**（学工系统导出遗留）。导入行的 id 走了
  `.trim()`，而合并用的 Map 键是原始 `String(s['学号'])`，两边对不上；对不上的人还会被当成"新学生"重复加入。
- 做法：新增 `cleanIdText` / `studentIdOf`（去全部空白、全角转半角、去零宽字符与 BOM、还原 `="…"`
  文本公式与前导撇号、去数字单元格的 `.0` 尾巴），`load()` 启动时对历史批次（含成绩层、评选层）
  一次性迁移并落盘；导入 / 合并 / 预览 / 成绩三处两侧统一走 `studentIdOf`。
- 自查：用真实名册副本导入该模板，应 49/49 匹配、不新增学生。

**A2 · Excel 把学号当数字：E 记法与 15 位截断**
- `2.02425E+11` 这类科学计数法在 `normalizeRow` 的 `LONG_NUM_KEYS` 里还原；
- 15 位以上会被 Excel 直接截掉尾数（真丢数据，无法还原）——导入结果页要明说
  「位数不一致 → 多半是表格把学号当数字了，把该列设成文本再导出」。
- 自查：未匹配诊断必须区分「位数一致」与「位数不一致」两种口径，别只报"未匹配"。

**A3 · 解析失败绝不能拿演示数据顶替（v1.9.2 事故）**
- 当年 `.xls` 解析失败后静默换成内置演示数据，库里凭空多出几十个"软件模板里的人"，辅导员以为是自己导错了。
- 现在的契约：**读不了就一个字都不入库**，明说原因（加密 / 损坏 / 被 Excel 占用 / 旧格式）并给下一步。
  演示数据只走「系统设置 → 数据管理 → 恢复演示数据」这一条显式入口。
- 同理：清空全部数据后**不许**自动灌演示数据。`boot()` 判断「key 存在即已初始化」正是为这个坑留的。

**A4 · 内置 SheetJS 是精简版，不支持 `.xls`**
- 精简版没有 `parse_xlscfb` / `CFB`；换完整版后内联体积 +388,748 字符（值得，别为了瘦身换回去）。

**A5 · 表头不一定在第 1 行**
- 学校很多表第 1~3 行是「附件6：」标题、盖章栏、填报日期。程序现在自动找「同时含学号与姓名」的行当表头，
  找不到才退回第 1 行；报错行号指向原表真实行号（不要退回"下标 + 偏移"的估算）。
- 副作用：表头正下方的子表头（「培养联系人 1 | 2」）、表尾签名行要剔掉；拿不准时不过滤，宁可多报。

**A6 · 新表头只加别名，不改导入代码**
- 各校/各系统叫法不同（`评定困难等级 → 困难等级`、`手机号 → 联系电话`、`学号/职工号 → 学号`…）。
  统一在 `FIELD_ALIASES` 加一行，`normalizeKey` 负责归一，导入主流程不动。
- 原始表头与原始值另存 `raw`，永不改写。

**A7 · 空值哨兵必须严格等值**
- 只把 trim 后**完全等于**清单项的单元格当空（`n/a`、`无`、`-`…），绝不做包含匹配：
  「无违纪记录」「家庭无其他成员」是真实内容，抹掉就出事故。

**A8 · 困难生模板只更新，不新增**
- 识别为 `hardship` 表后**只按学号更新现有学生**，不创建空白档案；未匹配学号在确认页与结果页点名。
- 字段：`困难等级`（特别困难 / 一般困难，兼容「贫困」旧叫法）、`家庭突发情况`、`其他情况`，
  归在 `FIELD_GROUPS` 的「困难认定」组。

**A9 · 成绩/评选层导出列有前缀**
- 合并导出会写成 `成绩·加权平均成绩`、`评选·…`；导回来时 `EXPORT_PREFIX_RE` 要剥掉前缀，
  否则这些列会被当成学生档案字段，成绩一条都读不回来。

**A10 · `XLSX.write({type:'array'})` 返回 ArrayBuffer，直接当 binary 写会得到 0 字节文件**
- 导出链路上转成 `Uint8Array` 再交给 `Blob`。

### B. 界面与交互

**B1 · `ondrop` 指向未定义的函数（2026-12-24）**
- 现象：Windows 端拖文件进去毫无反应，只有点「打开」能用；控制台 `ReferenceError: dropFileTo is not defined`。
- 做法：补 `dropFileTo` / `dropDragOver` / `dropDragLeave`，点选与拖入共用一个入口
  （`importStudentFile` / `importGradeFile`）；且**拖到窗口任意位置**都应自动开导入向导并读文件，
  不能只认弹窗里的虚线框。
- 自查：改完在浏览器里真实拖一次（拖到侧栏、列表、统计卡各一次），不要只跑语法检查。

**B2 · `dragDropEnabled` 必须保持 `false`**
- Tauri v2 置 `true` 时 WebView2 会接管文件拖放、HTML5 `drop` 事件收不到。
  这跟 B1 是两件事，别把"拖不进去"归因到这一项。

**B3 · 横向滚动只能关在表格容器里（v2.8.2 起）**
- 历史事故：`.tbl-wrap` 曾经是 `overflow:visible`，宽表把 `#mainArea` 撑成横向滚动容器，
  横滑时统计卡、筛选卡、表头被一起带走。
- 现在：`.tbl-wrap { overflow-x:auto; overflow-y:clip }`（clip 不生成纵向滚动容器，
  `thead` sticky 仍然相对 `#mainArea` 贴顶）；`.tbl-wrap.as-cards` 才 `overflow:visible`；
  评选表首列勾选在横滚时 `sticky` 相对容器生效。
- 自查：1920/1440/1366/1280/1024/900 六档下 `mainArea.scrollWidth == clientWidth`。

**B4 · hover 不许位移**
- 列表行 hover 右移会跟"居中位移"的样式打架，两条提示还会互相遮挡（`docs/design/visual-design-spec.md`
  第 06 章「禁止一切 hover 位移」）。状态用背景/描边表达，不要动 `transform`。

**B5 · Tauri 会改写 CSP，把内联 `onclick` 拦掉（v1.0 事故）**
- Tauri 把 `script-src` 的 `'unsafe-inline'` 换成静态脚本 hash，运行时 `innerHTML` 生成的内联
  `onclick`（131 处）一律被拦，表现为"只有顶栏金句能点"。
- 现在 `tauri.conf.json` 关闭这项改写；本应用纯本地、不加载远程内容，风险可接受。**不要重新打开。**

**B6 · `<a download>` 在 WebView 里静默失效**
- 桌面走 `save_to_downloads`（重名自动加 `(1)`）；安卓走 `AndroidNative.saveBase64`；
  `<a target="_blank">` 会把窗口自己导航走，一律走 `open_external`（只放行 http/https/mailto）。

### C. 桌面壳与启动

**C1 · 启动路径禁止任何系统级侵入（2026-12-18 事故）**
- 禁止枚举全机进程、禁止隐藏窗口拉起 `powershell.exe` / `cmd.exe`、禁止 `Stop-Process` / `taskkill`。
  这些会触发火绒 / 360 / Defender 的「危险程序」拦截，也会误伤别人的应用。

**C2 · 「进程驻留托盘但没有界面」的真因是 WebView2 环境创建失败**
- `CreateCoreWebView2EnvironmentWithOptions` 返回 `HRESULT(0x800700AA)`，主窗口建后即销毁。
  排查先看错误日志与 `webview2` 子进程，**不要**改进窗口创建顺序来"修"（曾经误判成
  `create:false` 的问题，那个配置从来不存在）。
- 详见 `docs/reports/startup-webview2-errorbusy-2026-12-19.md`。

**C3 · `Cargo.toml` 不许加回 `panic = "abort"`**
- 启动失败由 panic hook 弹原生 `MessageBox` 并写 `%TEMP%\zuel-workstation-error.log`，不静默退出。

**C4 · `identifier` 永远不改**
- `cn.edu.zuel.studentworkstation` 决定用户数据目录，改了 = 老师的数据"消失"。

### D. 移动端（安卓 WebView 壳）

**D1 · 注入脚本只认「文件末尾」**
- `MainActivity.java` 把 `bridge.js` / `shell-ux.js` / `mobile/mb-app.js` 注入页面时，插入位置只按
  文件开头（`<head>`）与末尾追加，**绝不能按 `</head>` / `</body>` 查找**：正文里有大段把 HTML
  当字符串拼的脚本，里面有这些字面量，插进去会被提前截断，整页报 `Unexpected end of input`。

**D2 · `S` 是词法绑定，`window.S` 是 `undefined`**
- 页面里 `let S` / `const S` 在全局词法作用域，裸名可见，但不会挂到 `window`。
  移动层要读状态用裸名 `S`；页面里 `function foo(){}` 这类函数声明才会成为 `window.foo`。

**D3 · 桌面专有概念在安卓是空操作，不报错**
- `set_tray_minimize` / `hide_to_tray` / `set_autostart` / `is_autostart` 由 `bridge.js` 直接返回，
  移动层不要为此加分支。

**D4 · 移动层不重写业务**
- 导入、导出、备份、批次、设置全部复用页面实现；`mb-app.js` 只做信息架构（五个页签、弹层、返回栈）。
  重复造一套的后果是两端口径漂移（学号清洗就是这么漏掉的）。

**D5 · 手机壳注入失败要有兜底**
- 注入的第一段会加 `html.mb`，7 秒内 `window.__MB.booted` 没有置位就移除该类，退回桌面布局，
  否则用户看到的是空白页。

**D6 · 不要在移动端做"贴心"的数据动作**
- 2026-12-23 有人给 `mb-app.js` 加了「删完批次自动回填演示数据」，和页面里
  「清空全部本地数据 → 不会自动生成演示数据」的承诺直接冲突，还会把虚构学生塞进真实档案。
  已回退（补丁留在会话 scratch，未入库）。**涉及"替用户写数据"的改动，先问，再写。**

### E. 构建与发版

**E1 · 版本号唯一来源是 `apps/desktop/package.json`**
- `node scripts/sync/sync-version.js` 同步 `APP_VER`（`shared/workstation.html`）、
  `tauri.conf.json`、`Cargo.toml`；手改这三处会在下次同步时被覆盖。
- `APP_VER` 文案格式：`v2.8.6 · 2026-12-24`。

**E2 · 改完内核必须同步桌面前端并重建**
- 顺序：改 `shared/workstation.html` → `node scripts/sync/build-desktop.js` → `cd apps/desktop && npm run build`
  → `python scripts/pack/pack-release.py`。少一步就会出现"界面改了但包里没改"。

**E3 · 安卓版本线独立**
- `2.4.x`，versionCode 规则 `2|004|0NN`（2.4.11 → 2004011，2.4.12 → 2004012）。
  改版本要**同时**改 `apps/android-webview/build.sh`（`--version-code` / `--version-name`）与
  `AndroidManifest.xml`（`android:versionCode` / `android:versionName`），两处不一致会出现安装器判定混乱。
- APK 用 debug 签名（`~/.android/debug.keystore`），**覆盖安装前必须先卸旧版**；换机器构建会导致签名不同，
  用户只能卸载重装。
- APK 与 `*.idsig` 不入库（`.gitignore` 已覆盖），每次发版现构建。

**E4 · 没有证书就不要签名，也不要在文档里写"已签名"**
- `scripts/pack/sign-release.ps1` 在缺证书时会明确报错退出，这是正确行为。
  本机 2.8.6 就是因为没有 `.signing/` 而**未签名**发布，文档与 Release 正文都如实写明。
- 签名材料（根 CA / PFX / 口令）只在被忽略的 `.signing/`，绝不入库；根 CA 私钥离线备份。

**E5 · macOS 的 dmg 不在 Windows 本机产出**
- 由 CI 或另一台机器构建后补传；发布脚本找不到 dmg 只提示、不中断。

**E6 · Python 打 ✅ 会崩**
- Windows 上 Python stdout 默认 GBK，`print("✅")` 触发 `UnicodeEncodeError`，表现为"传完第一件就退出"。
  出包/发布脚本开头都显式 `sys.stdout.reconfigure(encoding="utf-8")`，新脚本照抄。

**E7 · 脚本的相对路径以仓库根为基准**
- `pack-release.py` / `publish-release.py` / `sync-version.js` 都从自身位置反推根目录；
  移动脚本目录时同步这些反推逻辑，别写成依赖当前工作目录。

### F. 测试与验证

**F1 · 有几个测试要带参数**：`test-import` / `test-v196` / `test-library` / `test-award-filter` /
`test-multisort` / `test-delete-backup` 都要 `shared/workstation.html`；`test-desktop` 要
`apps/desktop/src/index.html`。不带参数直接跑会"通过"但什么都没测。

**F2 · `check-syntax.js` 只检查 HTML 里的 `<script>` 块**
- 独立的 `.js`（`mb-app.js`、`bridge.js`、`scripts/` 里的脚本）要用 `node --check <file>`。

**F3 · 真实数据只用副本，且不入库**
- 本机数据在 `%APPDATA%\cn.edu.zuel.studentworkstation\workstation-data.json`，学校模板在桌面
  （《困难生申请信息.xlsx》《学号》等）。验证时复制到 `.scratch/<会话>/` 再读，**不要**把真实名册
  或含真实姓名/手机号的截图留在工作区、更不要提交。

**F4 · 无头浏览器截图是空的**
- 页面里有依赖 `document.hidden` 的逻辑，headless 下截图空白。要截图/要真实拖拽，用带窗口的浏览器。

**F5 · Playwright 走本机 chromium**
- Python 版 Playwright 自带的浏览器不一定装了；用
  `p.chromium.launch(executable_path="<本机 chromium>/chrome.exe")`，否则报
  `Executable doesn't exist at ...chromium_headless_shell`。

**F6 · 移动端验证要自己拼注入**
- `assets/workstation.html` 本身不含移动层；验证时按 `MainActivity.java` 的做法拼一个
  `index.html`（head 后插入 4 个 `<script>`，末尾追加 `mb.css` + `mb` 类 + `mb-app.js`），
  再用 390×844 视口加载，否则你看到的是桌面布局。

---

## 3. 命名规范

### 3.1 目录与文件

| 对象 | 规则 | 例子 |
|---|---|---|
| 仓库目录/脚本 | 英文、小写、连字符；脚本动词开头 | `scripts/sync/build-desktop.js`、`scripts/pack/pack-release.py`、`scripts/test/test-import.js` |
| 平台工程 | 平台名 + 形态 | `apps/desktop`、`apps/android-webview`、`apps/harmony` |
| 测试脚本 | `test-<主题>.js`，一个主题一条链 | `test-import.js`、`test-multisort.js` |
| 临时/过程产物 | 只进 `.scratch/<session_id>/` 或 `archive/`，不入库 | — |

中文只出现在**用户能看到的地方**：界面文案、报告正文、用户下载拿到的文件名、Release 正文。

### 3.2 产品与包名

- 对外产品名：**ZUEL 辅导员工作台**（README / Release / 安装包文件名）。
- 安卓与鸿蒙的应用显示名：**鹿晓南辅导员工作台**（与 AGC / 桌面图标一致）。
- 历史名（中南大学生工作台 / 鹿晓南工作台）**不再新增使用**，只出现在历史文档与附件名里。
- 包名 / `identifier` / bundle id 一律 `cn.edu.zuel.studentworkstation`（安卓是
  `com.luxiaonan.counselorworkstation`），**永不改动**。

### 3.3 版本号

| 端 | 形式 | 现状 |
|---|---|---|
| 桌面（Windows / macOS） | `vMAJOR.MINOR.PATCH`，唯一来源 `apps/desktop/package.json` | 2.8.6 |
| 安卓壳 | 独立线 `2.4.x` + versionCode `2004012` | 2.4.12 |
| 鸿蒙 | `2.0.x`（AGC 版本名） | 见 `apps/harmony/README.md` |

- 桌面小改（修 bug）递增 PATCH；有新功能递增 MINOR；数据格式不兼容才动 MAJOR（目前从未因格式动过）。
- 安卓壳的版本线跟"壳"走，不跟内核走：内核已经是 v2.8.6，APK 仍是 2.4.12 是正常的，
  Release 正文要写清楚「APK 内 `APP_VER` = v2.8.6」。

### 3.4 产物文件名

| 用途 | 命名 |
|---|---|
| 本机 `release/`（中文，用户直接双击） | `ZUEL 辅导员工作台-v2.8.6-绿色版.exe` / `-安装程序.exe` / `-单位部署.msi` |
| GitHub 附件（只能 ASCII） | `ZUEL-StudentWorkstation-v2.8.6-Portable.exe` / `-Setup.exe` / `-Deploy.msi` |
| 安卓 | 本机 `鹿晓南工作台-Android-WebView.apk`；附件 `ZUEL-StudentWorkstation-Android-v2.4.12.apk` |
| 模板 / 校验 / 说明 | `ZUEL-StudentWorkstation-Template.xlsx`、`SHA256SUMS.txt`、`install-notes.txt` |

附件名**不许**含中文、空格、括号；中文改名对照写进 Release 正文表格（GitHub 会把中文名清成 `-.exe`）。

### 3.5 代码

- 函数 `camelCase`，常量 `UPPER_SNAKE`，DOM id `camelCase`（`#mainArea`），CSS 类连字符并有前缀
  （移动层 `mb-`，评选 `aw-`）。
- **业务字段名用中文字符串**，与 Excel 表头保持一致（`s['困难等级']`）；内部技术键用英文。
  想加别名 → 加 `FIELD_ALIASES` 一行，不要改字段名（改了历史数据就断）。
- 注释写「为什么」和事故日期（`/* 2026-12-24：… */`），不写"本函数用于…"这类复述。
- 新增顶层区块用分节注释：`/* ---------- 标题 ---------- */`。

### 3.6 提交信息

```
type(scope): 中文一句话，说清"改了什么/为什么"

- 细节条目（可选，逐条对应代码里的改动）
```

`type` 取 `feat` / `fix` / `chore` / `docs` / `refactor` / `test` / `perf`；`scope` 取模块名
（`workstation`、`desktop`、`android`、`import`、`release`）。一次提交只做一件事；
版本号变更、文档同步可以和代码同一个提交，但**不要**把无关目录的重构混进来。

---

## 4. 数据与字段规范

1. **新增字段要五处齐**：`FIELD_GROUPS`（分组=详情页与导出顺序）、`FIELD_ALIASES`（表头归一）、
   列表默认列、筛选/预设视图/总览卡/完整度、移动端（`tagsOf` 或筛选）。少一处就是"桌面能看见、手机看不见"。
2. **改字段先想历史数据**：字段名改了，老批次里的键就对不上；宁可加别名，不改名。
3. 数据只在 `localStorage` + `%APPDATA%` 快照镜像；不联网、不上报，任何"云同步"需求都要先问。
4. 导出/导入必须能往返：导出列多加前缀就一定要在 `EXPORT_PREFIX_RE` 里剥得掉。
5. 演示数据只能显式触发，且必须是虚构占位值（示例学生 / DEMO 学号 / 示例号码）。

---

## 5. 隐私与仓库卫生

- 不入库：真实学生数据、含真实姓名/手机号/学号/身份证的截图、`apps/harmony/signing/`、
  `agconnect-services.json`、`archive/`、`.backup/`、`.scratch/`、`.verify/`。
- 文档里的示例一律虚构；未核实的信息标「待核实」，不要编。
- 交接前清掉自己产生的调试脚本与截图；`release/` 只留当前与上一个正式版本的三件套。

---

## 6. 发版清单（照抄执行）

```bash
# 1. 基线
node scripts/test/check-syntax.js shared/workstation.html
node scripts/test/test-import.js shared/workstation.html      # 以及 F1 列出的其余五个
node scripts/test/test-desktop.js apps/desktop/src/index.html

# 2. 版本号（桌面唯一的来源）
#    改 apps/desktop/package.json 的 version
node scripts/sync/sync-version.js

# 3. 安卓（如果这版要带 APK）
#    改 apps/android-webview/build.sh 与 AndroidManifest.xml 的两处版本号
cd apps/android-webview && bash build.sh
#    核对：aapt dump badging 里 versionCode/versionName、apksigner verify 通过、
#          APK 内 assets/workstation.html 的 APP_VER 与桌面版一致

# 4. 桌面
node scripts/sync/build-desktop.js
cd apps/desktop && npm run build            # 产出 msi / nsis / exe
cd ../.. && python scripts/pack/pack-release.py   # 复制改名进 release/ 并同步文档文件名

# 5. 文档
#    CHANGELOG.md / scripts/release-notes.md / PROJECT-HANDOFF.md / README 版本引用
#    docs/platforms/*.md、apps/*/README.md 里的版本号

# 6. 提交并推送
git status --short      # 确认没有真实数据、没有 scratch
git commit -m "chore(release): 版本升至 vX.Y.Z 并重新打包"
git push origin main

# 7. 上传 Release（见第 7 节）
python scripts/pack/publish-release.py --dry     # 先看正文与附件清单
python scripts/pack/publish-release.py
```

发版必须同时改的文档：`CHANGELOG.md`、`scripts/release-notes.md`（正文来源）、`PROJECT-HANDOFF.md`、
`README.md`、`docs/platforms/{README,windows,android}.md`、受影响端的 `README.md`。

---

## 7. GitHub 上传规则

**统一走脚本，不手点网页**：`python scripts/pack/publish-release.py`（`--dry` 先看，`--drop-old vX` 删旧版）。

### 7.1 令牌

顺序：`GH_TOKEN` / `GITHUB_TOKEN` 环境变量 → `gh auth token`（本机已 `gh auth login` 最省事）
→ `~/.git-credentials` → `git credential fill`（最后兜底，GCM 刷新令牌时可能卡十几分钟）。
脚本会自己按这个顺序找，**不要**把令牌写进代码或日志。

### 7.2 Release 正文结构（脚本自动生成）

1. 标题 `## ZUEL 辅导员工作台 vX.Y.Z`
2. 一句话定位 + 「数据只存本机，全程不联网」
3. `### 本版内容` —— 从 `scripts/release-notes.md` 里**只取当前版本那一段**（不要整份文件，
   否则历史版本会一起铺进 Release）
4. `### 附件怎么选` —— 附件英文名 ↔ 中文改名对照表 + 一句"谁该下哪个"
5. `### 校验哈希` —— 改名后 `sha256sum -c SHA256SUMS.txt` 的用法

签名状态必须如实写：签了写签名者与指纹，没签就写「未签名 + 会触发 SmartScreen + 如何补签」。

### 7.3 附件清单（一次传齐）

| 附件 | 说明 |
|---|---|
| `ZUEL-StudentWorkstation-vX.Y.Z-Setup.exe` | 安装程序（多数人选） |
| `ZUEL-StudentWorkstation-vX.Y.Z-Portable.exe` | 绿色版 |
| `ZUEL-StudentWorkstation-vX.Y.Z-Deploy.msi` | 单位部署 |
| `ZUEL-StudentWorkstation-Android-vA.BB.apk` | 有 APK 就一定带上（自动读 `build.sh` 的版本） |
| `ZUEL-StudentWorkstation-Template.xlsx` | 导入模板 |
| `install-notes.txt` | 安装说明 |
| `SHA256SUMS.txt` | 校验清单，文件名用**用户改名后的中文名** |
| `*.cer` | 只有确实签名并需要部署根证书时才传 |

### 7.4 纪律

- 只上传**本机验证过**的产物：版本资源、哈希、APK 的 `badging` 与签名、内嵌资源都要核过。
- 重传同名附件会 422：脚本先删同名再传；中断后直接重跑即可（幂等）。
- 传完**回读校验**：下载 APK 与便携版各一件，比对本地 `sha256`。
- 新版本会被 GitHub 自动标为 Latest；旧版本用 `--drop-old` 显式删除，删之前确认没有人在用。
- 不发 draft、不发 prerelease（当前流程）；macOS 的 dmg 后补时直接再跑一次脚本即可（脚本会复用 Release）。

---

## 8. 交接给下一个 agent 的 30 分钟

1. 读 `AGENTS.md`（硬性约束）→ 本文件（坑与规则）→ `docs/REPO-MAP.md`（目录）→
   `PROJECT-HANDOFF.md` 最新小节（做到哪了）。
2. 跑第 0 节的测试基线，确认全绿。
3. `git status --short` 看有没有别人没提交的改动：
   - 与本任务无关 → 不碰、不提交、不清理，交接时说明；
   - 与事实/规范冲突（例如往真实数据里塞演示数据）→ 先备份成 `.patch` 到 `.scratch/`，再回退，并写进 CHANGELOG。
4. 动手前先确认"改的是哪条线"（第 1 节），内核改动一律走"原型 → 同步 → 构建"。
5. 交付时说清：改了什么、怎么验证的、哪些没验证、还剩什么需要人拍板。
