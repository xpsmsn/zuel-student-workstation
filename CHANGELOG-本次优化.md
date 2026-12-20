# 本次体检与优化说明（2026-12-20）

- 工作目录：`D:\Develop\Counselorworkstation\.worktrees\feat-auto-20261220-3e012254`
- 分支：`feat/auto-20261220-3e012254`（基线 commit `65dc76a`，与 `main` 同点）
- 交付状态：改动保留在工作树，**未 commit、未 push、未建 PR、未合并回主目录**
- 版本号：**`2.8.4`**（唯一来源 `apps/desktop/package.json`；第二轮由 `2.8.3` 按语义化 patch 递增）
- 说明：本文件同时记录两轮工作——**第二轮（下方）**为最新；第一轮体检修复保留在工作树，见文末。

---

## 第二轮优化（最新）

### 2.1 勾选跳动：根因与统一修复

**现象与复现**
- 列表页（1440×900）滚动到中间（`#mainArea.scrollTop=1400`），点击任一学生行复选框：修复前页面滚动位置跳到 `3072` 或 `0`（列表头），部分场景整页重绘后焦点落到别的控件。
- 用无头 Edge + CDP 真实鼠标/键盘事件复现并抓取滚动/焦点日志，确认不是某个按钮的单点问题，而是「重绘 + 焦点按旧下标还原」的通用问题。

**根因（三条叠加）**
1. `toggleSelOne` / `toggleSelAll` / `clearSel` 每次勾选都调用 `renderMain()` 整页重绘 `#mainArea`，批量条高度变化还让内容整体位移。
2. `#mainArea` 是滚动容器，`_focusPath(el)` 用 `querySelectorAll('input,select,textarea,button,[tabindex]')` 下标记录焦点；`round2-a11y` 的 `MutationObserver` 会异步给 `[onclick]` 元素补 `tabindex`，旧 DOM 与新重绘 DOM 的节点集合不一致，`_restorePos` 按旧下标找焦点就落到错误的行/按钮。
3. 旧 `_restorePos` 直接 `el.focus()`（未带 `preventScroll`），浏览器把错误焦点滚入视口，触发跳顶（3072 / 0）。
   同类风险还存在导入向导列勾选（`toggleImportCol` 重绘整表）、计划页待办（`togglePlannerTodo` 重绘整日）、评选页专业组核对（`toggleAwardChecked` 重绘整页）。

**统一修复（四层，`shared/workstation.html`）**
1. **列表选择就地更新**（`shared/workstation.html:3961`、`:3973`、`:8496`）：新增 `selBulkBarHtml()` / `refreshListSelectionUI()`；`toggleSelOne` / `toggleSelAll` / `clearSel` 不再 `renderMain()`，就地更新 `selRows`、`#listSelBar`、表头/卡片工具条复选框（含 `indeterminate`）与行复选框；`renderList` 常驻 `<div id="listSelBar">` 槽位；找不到槽位时兜底 `renderMain()`。
2. **通用焦点/滚动恢复稳定化**（`shared/workstation.html:8115` 起）：
   - `_focusPath` 采集稳定锚点：`tag/type/name/placeholder/class/title/aria-label` + 关键 `data-*`（`data-k/data-v/data-i/data-sid/data-aw-sid/data-field/data-todo-id`）+ 复选框序号 `cbIndex` + `selStart`；
   - `_focusNoScroll(el)` 优先 `focus({preventScroll:true})`（兼容不支持的环境时记录并写回滚动位）；
   - `_findFocusTarget(host,f)` 按「name/id → 复选框特征（data-* 全匹配 > 唯一 title > 复选框序号）→ placeholder → 唯一 title/aria-label → tag+class → 稳定下标（校验 tag）」查找，找不到不聚焦；
   - `_restorePos` 改用 `_findFocusTarget` + `_focusNoScroll`，聚焦后再写回 `scrollTop/scrollLeft`（保留相对比例、筛选面板 `fdTop` 与 `_pendingFocus` 还原）；`_focusSoon` 同步无滚动聚焦。
3. **CSS 防遮挡**（`shared/workstation.html:351`）：`.main input[type="checkbox"], .main input[type="radio"]{scroll-margin-top:56px; scroll-margin-bottom:24px}`，键盘 Tab 聚焦时不被粘性表头盖住；保留浏览器原生焦点环与 Space 勾选。
4. **其余重绘型复选框就地化**：
   - 导入向导 `toggleImportCol(k,on)`（`:10935`）：不再 `renderImport()`，只刷新 `#importFieldSummary`（`renderImport` 中以 `<div id="importFieldSummary">` 包裹汇总），列清单节点/滚动/焦点不丢；第一轮新增的 `filterSkippedCols` 过滤逻辑未改；
   - 计划页 `togglePlannerTodo(id)`（`:5859`）：就地更新 `.pd-row`、勾选框、`.pd-done`、`#pdCount`（行模板补 `data-todo-id`），仍调用 `renderPlannerCalendar()`；无行兜底重绘；
   - 评选页 `toggleAwardChecked(key,major,on)`（`:13114`）：就地更新组头 `tr.aw-group-row[data-aw-gk]` 的 `checked`、`.aw-gdone`、顶部 `.aw-gsum` 已核对数；无行兜底 `renderAward()`。

**全量扫描结论**：列表行/表头/窄屏卡片/筛选面板/导入向导列/计划待办/评选行与专业组/列设置与规则弹窗/模板候选等勾选路径已逐一检查；`colToggle`、`fsToggle`、`awardToggleSel`、`awardSelectAll`、`awardSplitToggleExclude` 原本就是就地更新；列表页筛选面板 `toggleFilterValue` 仍走 `renderMain`，由第 2 层恢复焦点与 `.fd-list` 滚动；`toggleTodo` 为无 DOM 引用的旧代码未动；鸿蒙 `StudentsTab.ets` 仅有星标/筛选 chips 切换，无列表多选 checkbox，无需改动。

**验证（无头 Edge 真实鼠标/键盘，`.verify/verify-checkbox-scroll.mjs`，26/26 PASS）**
- 列表行勾选：`scrollTop 1400 → 1476`（仅批量条高度），焦点保持在被点复选框，选中 1 人，无 3072/0 跳变；取消勾选回到 1400。
- 表头全选 260/260、取消清空：1400 → 1476 → 1400；表头焦点保持；行内复选框全部同步。
- 键盘：Space 可勾选、`:focus-visible` 为真、`scroll-margin-top` 计算值 56px、滚动 1200 → 1276；Tab 连续 8 次焦点仍在 `#mainArea` 内且可见。
- 420px 窄屏卡片全选/取消：260 人全选再清空，`scrollTop=700` 不动。
- 筛选面板勾选宿舍：面板保持展开、`.fd-list.scrollTop=180` 不变、焦点在被点选项、`S.filters['宿舍']=['示例楼-107']`、列表过滤到 4 人、主滚动 0 不动。
- 导入向导取消勾选「政治面貌」：`.map-tbl` 与复选框节点未重建，焦点保持，滚动容器 `scrollTop=153` 保持，汇总变为「20 / 21 个字段（已排除：政治面貌 …）」；再勾回恢复「默认全部导入」。
- 计划页待办勾选：`.pd-row` 节点未重建，`#pdCount` 由 `2 件未完成` → `1 件未完成`，滚动 0 不变。
- 评选页候选人行勾选与专业组核对：`tr` 节点未重建、`_awSel=1` / 组头 `checked`+`.aw-gdone`、`S.awardSplitCheck` 写入、顶部汇总 0/5 → 1/5、表内/主区滚动均不变，焦点保持。
- 控制台无报错。
- 截图：`.verify/verify-checkbox-list.png`、`.verify/verify-import-cols.png`、`.verify/verify-planner-todo.png`、`.verify/verify-award-group.png`。
- 回归：`scripts/test/sortcheck.mjs` 22/22 PASS（含窄屏全选、筛选焦点恢复、多级排序）；`.verify/verify-fixes.mjs` 通过（含第一轮 `filterSkippedCols` 新建/追加模式、提示条、存储失败提示、firstDay）；`.verify/verify-theme-head.mjs` 通过。

### 2.2 演示/种子数据替换与隐私边界

**动机**：仓库公开，原先 `SEED_DATA` 的姓名/学号/电话/证件号/地址/成绩分布过于接近真实学生数据，观感上像真实数据，存在隐私误读风险。

**改法（完全重写，不是对原数据打码）**（`.verify/replace-seed.mjs` 确定性生成后回写）
- `shared/workstation.html` 三处：
  - `SEED_DATA`（3104 行）：260 条 × 32 字段全部替换为明显虚构的占位值；
  - `DEMO_AWARD_ROWS`（8363 行）：260 条评选演示数据同步替换；
  - `DEMO_AWARD_STATUS`（8364 行）：22 条拟定记录（11 个奖项 × 每项 2 人，仍从对应志愿学生中选，保持评选功能可演示）。
- 新数据形态：姓名 `示例学生001`…`示例学生260`；学号 `DEMO0001`…`DEMO0260`；考生号 `DEMO-CAND-0001`…；证件号码 `DEMO-ID-0001`…；通知书编号 90001–90260；联系电话 `000-0000-0001`…；家长电话 `000-0000-1001`…`000-0000-1260`；地址 `示例省示例市示例区演示路N号`；毕业学校 `示例中学01`…`10`；生源地 `示例市01`…`06`；出生日期 `2006-MM-DD`；性别 130 女 / 130 男；民族 汉族/回族/满族/壮族 按 3:1:1:1 循环；政治面貌 群众 87 / 共青团员 173；5 个专业（俄语 24、外国语言文学类 144、商法方向 46、法语 23、日语 23）；11 个班级（英语2401-2406、商法2401-2402 等，23/24 人）；宿舍 `示例楼-…`。
- 成绩/评优：成绩按周期 57/58/59 + 65–90 生成（29 个唯一值）、排名按成绩确定性生成；`总成绩` 60–90、`知识水平评价` 70–95、B1–B5 周期小值；评优奖项仅保留 22 条演示拟定，不再呈现真实年级分布。
- 说明与注释同步：数据块上方注释明确「全部为虚构占位值，不对应任何真实学生」；`demoDorms` 房间号改为 `示例楼-`；`decorateDemo` 邮箱改为 `学号小写@example.com`。
- 清理旧演示数据残留：`apps/android-webview/README.md` 示例床位名、`apps/android-webview/assets/mobile/mb.css` 注释学号、`scripts/test/test-library.js` 宿舍夹具中的旧演示姓名，全部换为自包含的示例名/示例舍友。
- 残留扫描：`.verify/scan-old-seed.mjs` 对 HEAD 旧 `SEED_DATA` 的姓名/学号/考生号/证件号/电话/地址在全部 tracked 文本文件中扫描，结果 `[]`（无残留）。

**隐私边界**
- 旧演示数据是被替换掉的「过于逼真的种子」；新数据从零合成，使用显式占位标记（`示例` / `DEMO` / `000` / `example.com`），不含任何真实学生、家长、教师信息；未对真实数据做打码后保留。
- 浏览器验证使用 `.verify/` 独立临时 profile（已被 `.gitignore` 忽略），未接触真实数据；截图只出现新虚构示例数据。
- 测试夹具使用 `T001` / `测试甲` 等虚构值；仓库内未加入任何含真实师生信息的截图或签名材料。

### 2.3 版本号、文档同步与打包

**版本号（语义化 patch：2.8.3 → 2.8.4）**
- 唯一来源 `apps/desktop/package.json`：`2.8.3` → `2.8.4`。
- 运行 `node scripts/sync/sync-version.js`：`shared/workstation.html` 的 `APP_VER` → `v2.8.4 · 2026-12-20`；`apps/desktop/src-tauri/tauri.conf.json` → `2.8.4`；`apps/desktop/src-tauri/Cargo.toml` → `2.8.4`。
- 手动同步 `apps/desktop/src-tauri/Cargo.lock` 中根包 `zuel-student-workstation` 为 `2.8.4`（`memchr` 等依赖的 `2.8.3` 未动）；`npm install` 顺带把 `apps/desktop/package-lock.json` 顶层陈旧的 `tauri-probe@0.1.0` 修正为 `zuel-student-workstation@2.8.4`。
- `README.md` 中 11 处 `2.8.3` 与 2 处 Citation/BibTeX `2.8.1` 全部改为 `2.8.4`；`CITATION.cff` version `2.8.4`、date-released `2026-12-20`。
- `CHANGELOG.md` 新增 `[v2.8.4] — 2026-12-20`；`scripts/release-notes.md` 顶部新增 `v2.8.4` 段并同步附件命名表为 `v2.8.4`；`release/install-notes.txt` 头部 `v2.8.1` → `v2.8.4`、所有安装包名同步 `v2.8.4`、更新「这一版做了什么」；`release/启动工作台.bat` 保持 GBK 编码，启动名同步为 `v2.8.4-绿色版.exe`。
- `scripts/pack/pack-release.py`：`DOCS` 移除不存在的 `中南大学生工作台_方案说明.md` 引用（`--selftest` 全部通过，`--dry` 无待同步文档）。
- `apps/desktop/src/index.html` 由 `node scripts/sync/build-desktop.js` 重新生成（生成物，未手改）。

**打包结果（按项目流程实际尝试）**
- **依赖安装**：`apps/desktop` 原先没有 `node_modules`；在 `apps/desktop/` 执行 `npm install --no-audit --no-fund`（Node v24.13.0 / npm 11.4.1）成功（新增 12 packages）；同时修正 `package-lock.json` 顶层陈旧的 `name: tauri-probe / version: 0.1.0` 为 `zuel-student-workstation / 2.8.4`（依赖解析未变）。
- **构建**：在 `apps/desktop/` 执行 `npm run build`（= `sync-version.js && build-desktop.js && tauri build`）成功（exit 0）；`cargo 1.98.1` / `rustc 1.98.1` 编译 release 约 4m46s，产出：
  - `apps/desktop/src-tauri/target/release/zuel-student-workstation.exe`
  - `apps/desktop/src-tauri/target/release/bundle/msi/ZUEL 辅导员工作台_2.8.4_x64_zh-CN.msi`
  - `apps/desktop/src-tauri/target/release/bundle/nsis/ZUEL 辅导员工作台_2.8.4_x64-setup.exe`
- **归位**：`python scripts/pack/pack-release.py` exit 0；`release/` 新增（已被 `.gitignore` 忽略，不入库）：
  - `ZUEL 辅导员工作台-v2.8.4-绿色版.exe`（9,754,624 字节；FileVersion / ProductVersion = 2.8.4；NotSigned）
  - `ZUEL 辅导员工作台-v2.8.4-安装程序.exe`（4,921,435 字节；2.8.4；NotSigned）
  - `ZUEL 辅导员工作台-v2.8.4-单位部署.msi`（6,266,880 字节；NotSigned）
  - `release/install-notes.txt`、`release/启动工作台.bat`（GBK 编码，指向 `v2.8.4-绿色版.exe`）
- **边界**：macOS `.dmg` 无法在 Windows 本机构建（由 GitHub Actions 产出），本机未产出；所有 Windows 产物未签名（沿用现状），首次运行仍可能触发 SmartScreen / 杀软提示。
- **复现命令**：`cd apps/desktop; npm install; npm run build; cd ../..; python scripts/pack/pack-release.py`；打包前可先跑 `python scripts/pack/pack-release.py --selftest` / `--dry` 校验。

### 2.4 本轮测试总表（接手时 / 上一轮后 / 本轮后）
| 检查 | 接手时 | 本轮后 | 结论 |
|---|---|---|---|
| `node scripts/test/check-syntax.js shared/workstation.html` | PASS | PASS（8 script 块） | 无退化 |
| `node scripts/sync/build-desktop.js` | PASS | PASS | 生成物重建 |
| `node scripts/test/test-desktop.js apps/desktop/src/index.html` | 28/28 PASS | 28/28 PASS | 无退化 |
| `node scripts/test/test-award-filter.js shared/workstation.html` | PASS | PASS | 无退化 |
| `node scripts/test/test-multisort.js shared/workstation.html` | PASS | PASS | 无退化 |
| `node scripts/test/test-delete-backup.js shared/workstation.html` | 基线崩溃 → 上一轮修复 PASS | PASS | 无退化 |
| `node scripts/test/test-library.js shared/workstation.html` | FAIL（4 项 + 崩溃） | FAIL（exit 1，同基线） | 无由通过转失败 |
| `node scripts/test/test-v196.js shared/workstation.html` | FAIL（崩溃） | FAIL（exit 1，同基线） | 无由通过转失败 |
| `node scripts/test/test-import.js shared/workstation.html` | FAIL（16 项） | FAIL（16 项，同基线） | 未动该功能缺口 |
| `node scripts/test/test-week-calib.js shared/workstation.html` | FAIL（exit 2） | FAIL（exit 2，同基线） | 过时测试未动 |
| `node scripts/test/sortcheck.mjs` | — | 22/22 PASS | 新增回归通过 |
| `.verify/verify-checkbox-scroll.mjs`（无头 Edge） | — | 26/26 PASS | 本轮修复实测 |
| `.verify/verify-fixes.mjs`（第一轮回归） | PASS | PASS | 无回归 |
| `.verify/verify-theme-head.mjs` | PASS | PASS | 无回归 |
| `.verify/scan-old-seed.mjs` | — | `[]` | 无旧演示数据残留 |
| `python scripts/pack/pack-release.py --selftest` | — | exit 0 | 全过 |
| `python scripts/pack/pack-release.py --dry` | exit 0（缺产物警告） | exit 0 | 见打包结果 |

### 2.5 未解决项与需要拍板
1. 旧测试改造：`test-library.js`（基线失败，现崩溃于 492 行 `dcDef.items.length` 为 undefined；属旧查寝模型残留）、`test-v196.js`、`test-week-calib.js` 仍为基线失败；是否按现行产品重写或删除旧用例。
2. `test-import.js` 的 16 项失败对应尚未实现的功能（多工作表选择、空值哨兵、同义列互补等）是否排期。
3. 版本号已按语义化 patch 定为 2.8.4；若本轮想改用 2.9.0（功能/数据变更口径）可再调整，已同步文件由 `sync-version.js` 与 `pack-release.py` 保持同源。
4. 打包产物未签名（若本机产出）：Windows 首次运行仍会出现 SmartScreen/杀软提示；正式分发需购买代码签名证书并接入流程。
5. 本轮未 commit / push / 建 PR / 合并回主目录，按要求保留工作树待吴老师确认。
6. 上一轮列出的其他待拍板项（过时测试、test-import 功能缺口、localStorage 配额失败重启仲裁）仍然有效，见文末第一轮 §4。

### 2.6 本轮回退方法
本轮改动同样未提交，基线 `65dc76a`。
- 回退版本/文档/打包脚本：`git restore -- apps/desktop/package.json apps/desktop/src-tauri/tauri.conf.json apps/desktop/src-tauri/Cargo.toml apps/desktop/src-tauri/Cargo.lock README.md CITATION.cff CHANGELOG.md scripts/release-notes.md scripts/pack/pack-release.py release/install-notes.txt release/启动工作台.bat apps/android-webview/README.md apps/android-webview/assets/mobile/mb.css`（`scripts/test/test-library.js` 含上一轮沙盒修复与第二轮宿舍夹具改动，如需保留上一轮请只手动改回宿舍夹具）。
- 回退演示数据：从 `git show HEAD:shared/workstation.html` 取回 `SEED_DATA`（原 3104 行）、`DEMO_AWARD_ROWS`/`DEMO_AWARD_STATUS`（原 8363/8364 行）替换回去；或整体 `git restore -- shared/workstation.html`（会同时回退第一轮与第二轮的产品改动，需按第一轮文档恢复第一轮修复）。
- 回退勾选修复：按 `git diff -- shared/workstation.html` 的 hunk 逐块还原（列表就地选择 / 焦点恢复 / CSS scroll-margin / 导入向导与待办与评选就地更新）；不触碰第一轮的 `filterSkippedCols` 等逻辑。
- 回退后必跑：`node scripts/sync/build-desktop.js`、`node scripts/test/check-syntax.js shared/workstation.html`、`node scripts/test/test-desktop.js apps/desktop/src/index.html`。

---

## 第一轮体检与修复（上一轮，保留在工作树）

> 以下为第一轮原文；其中「版本号仍为 2.8.3 / 未递增」「打包未执行」「待拍板版本号」等状态性表述已被第二轮更新，以第二轮为准。


## 一、现状体检

### 1.1 技术栈与产品结构

- 产品本体：`shared/workstation.html`（单文件 HTML + 原生 JS，约 2877 KB / 约 1.4 万行，三端共用）。
- 桌面端：Tauri 壳（`apps/desktop/`，前端生成物 `apps/desktop/src/index.html` 已在 `.gitignore`，由构建脚本生成）。
- 移动端：鸿蒙 ArkTS/ArkUI 工程（`apps/harmony/`）；安卓 WebView 轻量壳（`apps/android-webview/`）。
- 存储：`localStorage` 存主数据（key `counselor_workstation_v2`），桌面端额外由 Rust 写磁盘镜像（`save_data_file` / `load_data_file`），全程离线、不联网。
- 单文件内有 8 个 `<script>` 块：LOGO、安全存储、主题预载、权益/文案、内置模板、主应用、内联 SheetJS、round2 无障碍补丁。

### 1.2 AGENTS.md 约束要点（本次均遵守）

1. 业务逻辑/界面只改 `shared/workstation.html`；改完必跑 `node scripts/sync/build-desktop.js`。
2. 版本号唯一来源 `apps/desktop/package.json`；`identifier` `cn.edu.zuel.studentworkstation` 不动。
3. `apps/desktop/src/index.html` 是生成物，禁止手改。
4. 隐私红线：真实学生数据、含真实师生信息截图、签名材料、`archive/`、`.backup/`、`.scratch/` 不入库。
5. 界面文案/报告/导出文件名保持中文；仅开发用文件名/目录名用英文。
6. 不伪造数据；未核实事实标注待核实。
7. 启动红线：启动路径禁止枚举全机进程、隐藏窗口拉起 powershell/cmd、强杀其它进程；不改窗口创建顺序；`Cargo.toml` 不加回 `panic = "abort"`。

### 1.3 必跑命令与测试脚本：接手时 vs 改后

| 检查 | 接手时（基线） | 本次完成后 | 说明 |
|---|---|---|---|
| `node scripts/test/check-syntax.js shared/workstation.html` | PASS（8 个 script 块通过，按钮类名有定义） | **PASS**（同样 8 块通过） | 无退化 |
| `node scripts/sync/build-desktop.js` | PASS（生成 2.94 MB，APP_VER 日期 12-18→12-20） | **PASS**（生成 2947.7 KB） | 生成物已忽略，非手改 |
| `node scripts/test/test-desktop.js apps/desktop/src/index.html` | 28/28 PASS | **28/28 PASS** | 无退化 |
| `node scripts/test/test-award-filter.js shared/workstation.html` | 全部通过 | **全部通过** | 无退化 |
| `node scripts/test/test-multisort.js shared/workstation.html` | 全部通过 | **全部通过** | 无退化 |
| `node scripts/test/test-delete-backup.js shared/workstation.html` | 崩溃：`ReferenceError: requestAnimationFrame is not defined`（app.js:6936） | **全部断言通过（exit 0）** | 仅修测试沙盒桩，见 §2.B |
| `node scripts/test/test-library.js shared/workstation.html` | 4 项失败 + 崩溃（沙盒缺 `lsGet/lsSet`，`load() 返回 false`、`renderProfile/renderSettings` 异常等） | 仍 FAIL（exit 1） | 修沙盒桩后原 4 项失败已过；剩余失败为过时 UI/模型断言（`周次徽章 wk-sem`、`openGradeImport`、自动弹引导、`dormCheckDefaults` 旧 8 项打分表） |
| `node scripts/test/test-v196.js shared/workstation.html` | 崩溃：`ReferenceError: lsGet is not defined`（app.js:10879） | 仍 FAIL（exit 1），但**已执行到第 958 行**；第 [3] 段「勾选排除字段」全部通过（含「新建批次也遵守取消勾选」「filterSkippedCols 1 定义 + 2 入口」等 ★ 断言） | 剩余失败为 v2.2+ 已改版的过时断言（dashboard、关注标签、presetById('second') 等约 60+ 项） |
| `node scripts/test/test-import.js shared/workstation.html` | 16 项失败 | 16 项失败（一致） | 属未实现功能缺口，本次未动，见 §4 |
| `node scripts/test/test-week-calib.js shared/workstation.html` | 抓不到函数（测试取错 script 块 + 产品 v2.4.1 已重写周次模型） | 同样失败（exit 2） | 过时测试，本次未动 |
| `python scripts/pack/pack-release.py --dry` | exit 0（提示 target/release 产物不存在） | **exit 0** | 环境无打包产物，仅预演 |
| 无头 Edge 加载 `apps/desktop/src/index.html` | 14 个视图切换全部无异常；260 学生 / 1 批次；无控制台错误 | **无控制台错误**（含深色主题刷新、导入向导等交互） | 见 §3 |

> 说明：`test-library` / `test-v196` / `test-week-calib` / `test-import` 在接手时即为失败状态，本次完成后没有任何一项从通过变为失败。`apps/desktop` 无 `node_modules`、无 `target/release` 产物，`npm run build`（Tauri 打包）与鸿蒙/安卓构建未在本机环境执行。

### 1.4 改动前存在的真实缺陷（证据）

1. **首屏主题预载永远失效，暗黑/护眼主题首屏白闪**
   - 位置：原 `shared/workstation.html` 第 14–17 行（主题预载脚本）位于第 18–50 行「安全存储」脚本之前。
   - 证据：预载脚本调用 `lsGet('cw_theme')`，但 `lsGet` 在下一个 script 块才定义 → 抛 `ReferenceError` 被 `catch` 吞掉 → `data-theme` 永远不设置；与注释「必须在样式之前执行，避免首屏白闪」直接矛盾。Node VM 按 head 脚本顺序复现：`data-theme` 为 `null`。

2. **导入向导「取消勾选列」不生效 / 不一致**
   - 位置：`toggleImportCol`/`importFieldSummary`（原行 10778 起）写 `importState.skipCols`；`doImport()`（原行 11591 起）在分模式前就调用 `applyGradeRows` / `applyAwardRows`；`mode==='new'` 分支在过滤前直接 return（完全不过滤）；`doImportOverwrite`（原行 11700 起）直接读未过滤的 `importState.rows/cols`；只有 `doImportMerge`（原行 11721 起）内部过滤。
   - 后果：新建批次时被排除的列仍落库；被排除的成绩列/评选列仍会写入成绩层/评选表；覆盖模式在用户确认之前就产生成绩/评选写入（取消也回不去）。
   - 佐证：`test-v196.js` 第 [3] 段 ★ 断言原本就是为这个缺陷写的，但产品代码里根本不存在 `filterSkippedCols`。

3. **各入口传给 `openImport()` 的提示语被忽略**
   - 位置：`function openImport(){`（原行 10880）无参数；4 处按钮传入说明：`openOnboarding` 第 ④ 步（原行 7414）、批次管理「导入成绩」（原行 7853）、`renderAward` 两处（原行 12987、13011）。点击后提示语完全消失。

4. **`lsSet` 写失败静默吞掉，用户以为已保存**
   - 位置：原安全存储块第 43–47 行 `window.lsSet = function(k,v){ if(ok){ try{ rawLS.setItem(k,v); return; }catch(e){ ok=false; } } mem[k]=String(v); };`；`save()` 原行 3628–3633 的 `catch` 注释写明「必须让问题可见」，但 `lsSet` 从不抛错且无返回值；`recordImport` 原行 5310 `try{ lsSet(...); rec.snap = 'local:...' } catch(e){ rec.snap = null; }` 同样永远认为快照已保存。配额满时还会把 `ok` 永久置 false，整个会话退化为内存态。
   - 后果：配额超限时 `save()` 的 toast 永不触发；`save()` 后的数据只在内存，重启回退到旧 localStorage；导入历史「复原」按钮指向不存在的快照。

5. **`semester.firstDay` 保存了但读取时丢失**
   - 位置：`buildSavePayload()` 原行 3547 原样保存整个 `S.semester`（含 `firstDay`），但 `load()` 原行 3692–3694 只取 `name/start/weeks`；默认学期对象（原行 3363）也没有 `firstDay`。
   - 后果：当前 UI 默认值为 0（周日）暂未显形；一旦按注释所写支持「周一开始的院校」或用户配置过周首日，重开即静默回落周日。

---

## 二、本次改动清单

### A. 真实缺陷修复（全部在 `shared/workstation.html`，共 5 项）

#### A1. 主题预载移到安全存储之后（不改逻辑，只调顺序）
- 现状行号：安全存储块 18–66；主题预载 68–76（仍在 `<style>` 之前）。
- 改法：删除原 14–17 行的预载脚本，原样移到安全存储 `</script>` 之后、`<style>` 之前；并补注释说明原因。
- 动机：最小改动修复 `lsGet` 未定义导致的必现白闪，不引入新 key、不复制读取逻辑。

#### A2. 导入勾选排除：新增统一过滤器并覆盖三种模式
- 新增 `filterSkippedCols(rows, cols)`（11638 行）：按 `importState.skipCols` 过滤行与列，强制保留「学号」，**不修改** `importState.skipCols` 本身。
- `doImport()`（11652 行起）：
  - 先判空，再在入口处统一 `({ rows, cols } = filterSkippedCols(rows, cols));`（11662 行），之后 new / overwrite / append 共用过滤后的 rows/cols；
  - 把 `applyGradeRows` / `applyAwardRows` 从「分支前无条件执行」改为：new 分支内在过滤后用 `cols` 分流落库（11672–11674 行）；append/overwrite 统一由 `doImportMerge` 落库；
  - 覆盖模式的 `askConfirm.onOk` 把过滤后的 `rows, cols` 传给 `doImportOverwrite`（11752 行），确认前不再提前写成绩/评选层。
- `doImportOverwrite(target, clearedCount, prevSnapshot, rows, cols)`（11763 行）：改用传入参数；删除重复的 `applyGradeRows`（原来 doImport、doImportOverwrite、doImportMerge 三处重复执行）。
- `doImportMerge`（11803 行）：改为调用 `filterSkippedCols`（幂等兜底，兼容直接调用本函数的测试/其它路径）。
- 验证：见 §3 Edge 实测 `skipColsNew` / `skipColsAppend`；另 `test-v196.js` 第 [3] 段全部通过。

#### A3. `openImport(hint)` 接收并在向导中展示入口提示
- `openImport(hint)`（10919 行）：`importState.hint = typeof hint === 'string' ? hint : ''`。
- `renderImport()`（11044 行）：生成 `hintBar`，在步骤 1（11056 行）与步骤 2（11091 行）顶部以 `.hint` 样式条展示（已 `esc()` 转义）。
- 验证：见 §3 Edge 实测 `openImportHint` + 截图 `.verify/verify-import-hint.png`（深色主题下可见提示条）。

#### A4. `lsSet` 写失败可见 + 快照不再假装保存
- 安全存储块（47–66 行）：
  - 新增 `window.lsPersistAvailable = function(){ return ok; }`（47 行）；
  - `lsSet` 返回 `true/false`：成功写原生存储并清掉内存镜像；失败（如配额满）把值留在本次会话的 `mem` 镜像并返回 `false`；无原生存储的受限环境返回 `false`；
  - `ok` 不再因一次写失败永久置 `false`（后续读/写仍走原生存储在，可重试）；
  - `lsGet` 优先返回 `mem` 中本次会话写失败的值；`lsDel` 同时清 `mem` 与原生存储。
- `save()`（3652–3661 行）：接收 `okLocal`；当 `okLocal === false` 且 `lsPersistAvailable()` 为真（说明本可持久化但没写进去）时 toast 提示「本地存储写入失败，可能空间已满，请到批次管理中删除历史批次」，8 秒内只提示一次避免刷屏；受限预览 iframe 不弹误导提示。原 `catch` 分支保留。
- `recordImport`（5346–5350 行）：只有 `lsSet(...) === true` 才记录 `rec.snap = 'local:…'`，否则 `null`（历史记录保留，「复原」按钮置灰）。
- 验证：见 §3 Edge 实测 `saveFailureToast`（首次弹 1 次、连续第二次被节流）与 `recordImportSnap`（`null`）。

#### A5. `semester.firstDay` 保存/读取保真
- 默认状态（3386 行）、`buildSavePayload` 兜底对象（3570 行）补 `firstDay: 0`。
- `load()`（3725–3731 行）：读取 `firstDay` 并校验为 0–6 整数，非法值回落 0；随 semester 对象一起恢复。
- 验证：见 §3 Edge 实测 `firstDayRoundtrip`（`firstDay:6` 存盘读回 6；非法值 9 读回 0）。

### B. 测试脚本修复（非产品逻辑，均为把沙盒环境补齐到能运行当前产品）

1. `scripts/test/test-delete-backup.js`：沙盒补 `addEventListener` / `removeEventListener` / `requestAnimationFrame` 桩；在 app 前载入含 `window.lsGet` 的安全存储 script 块。结果：从基线崩溃 → **全部断言通过**。
2. `scripts/test/test-library.js`：同样补 DOM/存储桩；把 4 处已明显过时的 UI 文案断言改为当前界面（`oldPw`→`系统设置`、`数据固化`→`数据管理`、`外观与主题`→`外观`、个人中心 `安全`→`重看新手引导`）。结果：原 4 项失败已过，但仍因后续过时段落（`openGradeImport`、自动弹引导、旧 8 项查寝表 `dormCheckDefaults`）失败。
3. `scripts/test/test-v196.js`：只补沙盒桩（`addEventListener` / `removeEventListener`、载入安全存储块），**未改任何断言**。结果：不再崩在 `lsGet`，第 [3] 段「勾选排除」全过，后续仍因 v2.2+ 已淘汰的断言失败。

### C. 自动生成物的连带变化
- `node scripts/sync/build-desktop.js` 重新生成 `apps/desktop/src/index.html`（2947.7 KB，已 `.gitignore`，不产生 git diff）；`sync-version.js` 将 `shared/workstation.html` 的 `APP_VER` 日期由 `2026-12-18` 同步为 `2026-12-20`（版本号仍 2.8.3）。

---

## 三、验证方式与结果

### 3.1 项目自带检查（最终状态）
见 §1.3 表格：`check-syntax` PASS、`build-desktop` PASS、`test-desktop` 28/28 PASS、`test-award-filter` 通过、`test-multisort` 通过、`test-delete-backup` 通过（较基线改善）、`pack-release --dry` exit 0；其余过时/缺口测试与基线同为 FAIL（没有新增失败）。

### 3.2 首屏主题预载顺序（Node VM，脚本 `.verify/verify-theme-head.mjs`，已被 gitignore）
按 head 中 script 块顺序执行（`cw_theme='dark'`），结果：

```json
{"headBlocks":3,"themeAttrAfterHead":"dark","orderOk":true,"lsDefAt":8523,"themeSettingAt":9339,"styleAt":9474}
```

- 3 个 script 块执行完毕后 `data-theme === 'dark'`，且主题预载位置在 `window.lsGet =` 之后、`<style>` 之前。

### 3.3 无头 Edge 端到端实测（脚本 `.verify/verify-fixes.mjs`，加载 `apps/desktop/src/index.html`）
使用本机 Edge headless（CDP）在真实页面上下文执行，关键结果：

| 用例 | 结果 |
|---|---|
| 初始加载 | 标题 `ZUEL 辅导员工作台`、260 学生、`mainLen` 241162、无报错 |
| 切换深色并刷新 | `theme: "dark"`, `STheme: "dark"`, `cwTheme: "dark"`（主题预载生效） |
| `openImport('测试提示：…')` | `hasHint: true`，文案完整显示；截图 `.verify/verify-import-hint.png` |
| 模拟 `lsSet` 失败后 `save()` | `firstToast: 1`，连续第二次 `afterSecond: 1`（8 秒节流），提示文案正确 |
| 模拟 `lsSet` 失败后 `recordImport` | `snap: null`（不再假装保存） |
| 新建批次 + 排除民族/加权平均成绩/总成绩 | `count:1, minzu:null, name:"测试甲", gradeCount:0`；`awardHasSkippedScore:false`（评选表只保留姓名，被排除的总成绩未进去） |
| 追加模式排除民族 + 强行把学号放排除集 | 已有学生民族保持「汉族」、姓名更新为「张三改」、政治面貌更新；新学生无民族；学号强制保留（`forcedCount:1, forcedId:"T009"`） |
| firstDay 往返 | 存盘 `firstDay:6` → 读回 6；非法值 9 → 0 |
| 全流程控制台错误 | `errors: []` |

> 说明：浏览器测试在 `.verify/prof-verify` 独立临时 profile 中进行，不接触任何真实学生数据；测试数据均为虚构（T001/T002/T003/T009 等）。`.verify/` 已被 `.gitignore` 忽略。

---

## 四、未解决项、残留风险与需拍板事项

### 4.1 本次未做（建议后续处理）
1. **过时测试重写**：`test-library.js`、`test-v196.js`、`test-week-calib.js` 大量断言仍停留在 v2.1/v2.2 旧界面与旧模型（例如旧 8 项横版查寝表、旧关注标签 emoji、`presetById`、旧周次模型），与当前 v2.8.3 不匹配。需要决定：按现行产品重写，还是删除已废弃用例/整文件。本次只做了沙盒环境桩修复，未重写。
2. **`test-import.js` 的 16 项失败 = 产品功能缺口**：多工作表选择（`sheetChoices/useSheet/chooseSheet/sheetsNeedingPick`）、空值哨兵（`sentinelToEmpty`）、同义列互补（`家庭电话 ↔ 家长电话`、`床位号 ↔ 床位`）、`mergeRowInto` 收口等尚未实现或字段模型已演进；本次未擅自补功能。
3. **桌面端配额失败后的重启仲裁**：本次已让写失败当场可见（toast），且 `mirrorToDisk()` 仍会写磁盘镜像；但若 localStorage 配额满后重启，`load()` 仍会优先读到旧 localStorage（磁盘镜像只在 localStorage 为空时恢复）。建议后续在 payload 里加保存时间/序列号做新旧仲裁，属数据结构变更，需拍板。
4. **文档漂移（低风险，未改）**：`README.md` 引用版本仍写 2.8.1（当前 2.8.3）；`scripts/pack/pack-release.py` 的 `DOCS` 列表仍引用不存在的 `中南大学生工作台_方案说明.md`（存在性检查会跳过，`--dry` 正常）。建议单独做一次文档同步。
5. **未在本机执行的构建/打包**：`apps/desktop` 无 `node_modules` 与 Rust 发布产物，`npm run build`（Tauri 打包）未执行；鸿蒙 DevEco 构建、安卓 WebView `build.sh` 未执行；桌面版代码签名状态未变（仍为未签名，见 AGENTS §7）。

### 4.2 需要吴老师拍板
- 过时测试（`test-library` / `test-v196` / `test-week-calib`）是重写还是移除？
- 是否把 `test-import` 对应的功能缺口（多工作表选择、空值哨兵、字段互补等）排入下一轮迭代？
- 本次改动是否需要我执行 `git commit` / 推送 / 建 PR（目前未做，保留在工作树）？
- 是否要把版本号从 2.8.3 递增（本次未动 `package.json`，只由构建脚本更新了 `APP_VER` 日期）？

---

## 五、回退方法

本次全部改动未提交，基线为 `65dc76a`。

### 整体回退（一次性恢复到接手时）
```powershell
git restore -- shared/workstation.html scripts/test/test-delete-backup.js scripts/test/test-library.js scripts/test/test-v196.js
node scripts/sync/build-desktop.js
```
- 恢复后 `apps/desktop/src/index.html` 会重新由原型生成（生成物被 gitignore），`APP_VER` 日期也会随之回到 `2026-12-18`。

### 只回退某一项修复
- 用 `git diff -- shared/workstation.html` 查看对应 hunk，逐块还原：
  - A1 主题预载：把 68–76 行的主题预载 `<script>` 移回安全存储块之前（原 14–17 行位置）。
  - A2 勾选过滤：删除 11638–11650 的 `filterSkippedCols`，恢复 `doImport` 顶部直接 `const rows/cols` 与提前调用 `applyGradeRows/applyAwardRows`；恢复 `doImportOverwrite` 三参数签名与内部取 `importState`；`doImportMerge` 恢复原内联 skip 过滤。
  - A3 入口提示：`openImport()` 去掉 `hint` 参数与 `importState.hint`；`renderImport` 去掉 `hintBar` 及两处插值。
  - A4 存储写失败：安全存储恢复原 `lsGet/lsSet/lsDel` 三行实现；`save()` 恢复单行 `lsSet(...)`；`recordImport` 恢复原 `try{ lsSet(...); rec.snap=... }`。
  - A5 firstDay：去掉三处对象里的 `firstDay` 与 `load()` 中校验代码即可。
- 测试脚本如需单独回退：`git restore -- scripts/test/test-delete-backup.js scripts/test/test-library.js scripts/test/test-v196.js`（不会影响产品文件）。
