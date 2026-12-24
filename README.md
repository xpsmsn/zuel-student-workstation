# ZUEL 辅导员工作台

[![License](https://img.shields.io/badge/License-Apache%202.0-1E5A63)](LICENSE)
[![Desktop](https://img.shields.io/badge/桌面版-v2.8.5-1E5A63)](https://github.com/xpsmsn/zuel-student-workstation/releases)
[![Android](https://img.shields.io/badge/安卓版-v2.4.11-1E5A63)](#-安卓版android-50)
[![HarmonyOS](https://img.shields.io/badge/鸿蒙版-v1.0.2-1E5A63)](#-鸿蒙版harmonyos-next)
[![Platforms](https://img.shields.io/badge/平台-Windows%20%7C%20macOS%20%7C%20Android%20%7C%20HarmonyOS-1E5A63)](#-平台支持)

面向高校辅导员的**本机**学生工作台。
把教务 / 学工系统导出的表放进来，自动拼出学生画像、成绩、宿舍与学业预警；
另有一套能真正干活的**奖学金评选**流程。现在，它也在你的手机上。

> **数据只存本机，不上传任何服务器。**
> 桌面版全程离线；鸿蒙版可选「扫码局域网同步」——手机与电脑直连，同样不经服务器。

第一次用？去读 [QUICKSTART.md](QUICKSTART.md) —— 3 分钟走完一遍。
想把它改成你们学校的版本？去读 [DEVELOPING.md](DEVELOPING.md)。

---

## 🖥 平台支持

| 平台 | 当前版本 | 技术 | 获取方式 |
|---|---|---|---|
| Windows 10 / 11（64 位） | v2.8.5 | 单文件 HTML + 原生 JS，Tauri 套壳 | [GitHub Releases](https://github.com/xpsmsn/zuel-student-workstation/releases) 安装包 |
| macOS（Intel / Apple 芯片通用） | v2.8.5 | 同上 | GitHub Releases 的 .dmg |
| HarmonyOS NEXT | v1.0.2 | ArkTS / ArkUI 原生 | **已上架**华为应用市场，搜索「鹿晓南辅导员工作台」 |
| Android 5.0+ | v2.4.11 | WebView 轻量壳，复用桌面版同一份 HTML | GitHub Releases 附件 APK，约 1.7 MB（debug 签名） |
| iOS | 构建中 | 同上，GitHub Actions 云端出包 | 未发布（等开发者证书签名） |

浏览器里也能直接跑：双击 `shared/workstation.html` 即可（推荐 Chrome / Edge），数据格式与桌面版完全一致。

---

## 📥 下载（桌面版）

到 [Releases 页面](https://github.com/xpsmsn/zuel-student-workstation/releases) 挑最新版本的附件。

> GitHub 不支持中文文件名，附件用的是英文名，下载后按下表改名即可。

| 附件（下载得到的名字） | 改名成 | 适合谁 |
|---|---|---|
| `ZUEL-StudentWorkstation-v2.8.6-Setup.exe` | `ZUEL 辅导员工作台-v2.8.6-安装程序.exe` | **多数人选这个**：双击按向导装，装完桌面 / 开始菜单可启动，不需要管理员权限 |
| `ZUEL-StudentWorkstation-v2.8.6-Portable.exe` | `ZUEL 辅导员工作台-v2.8.6-绿色版.exe` | 免安装：复制到任意文件夹双击即可 |
| `ZUEL-StudentWorkstation-v2.8.6-Deploy.msi` | `ZUEL 辅导员工作台-v2.8.6-单位部署.msi` | 学校信息办统一推送，通常需要管理员权限 |
| `ZUEL-StudentWorkstation-v2.8.6-macOS.dmg` | `ZUEL 辅导员工作台-v2.8.6-macOS.dmg` | **Mac**：把程序拖进「应用程序」。Intel 与 Apple 芯片（M 系列）通用 |
| `ZUEL-StudentWorkstation-Template.xlsx` | `student-template-full.xlsx` | **手里没有现成的表？** 填这张：50 列，只有姓名和学号必填 |
| `install-notes.txt` | `安装说明.txt` | 打印版说明 |
| `ZUEL-StudentWorkstation-Android-v2.4.11.apk` | `鹿晓南工作台-Android-WebView.apk` | 安卓手机用户（debug 签名，装新版前先卸载旧版） |

**运行环境**：Windows 10 / 11（64 位）；macOS 用 .dmg。程序自带界面运行环境，无需另外安装。

> **Mac 第一次打开**：被系统拦时用「右键 → 打开」放行一次即可（临时签名，只需一次）。

> **校内统一分发**：v2.8.5 的 Windows 安装包使用校内自签证书签名（v2.8.6 重新构建时本机无证书材料，未签名；需要时按 [docs/release/internal-signing.md](docs/release/internal-signing.md) 用 `scripts/pack/sign-release.ps1` 补签）；根证书部署（GPO / Intune / 脚本）与验证方式见同一文档。

**数据在哪**：程序的本地存储里，**不联网、不上传**。
换电脑或重装系统前，记得在「⋯ → 导出备份」里导一份数据文件。

---

## 📱 鸿蒙版（HarmonyOS NEXT）

电脑版的手机端配套，ArkTS / ArkUI 原生开发，五个页签：**学生 · 日程 · 宿舍 · 内容库 · 我的**。

- **学生**：名单按班级分段，排序（班级 / 专业 / 成绩 / 学号 / 姓名拼音）+ 多选筛选面板；
  详情页成绩速览、宿舍卡、室友互跳、长按改任意字段、点电话直接进拨号盘
- **日程**：双周日历看板 + 待办（优先级 / 起止时间），内置学年校历与课堂时间表，周次可校准
- **宿舍**：按楼栋分段的房间看板，空床 / 超员 / 男女统计，查房搜人，走读外宿单独一块
- **内容库**：校务导航 87 条、常用模板 12 条、AI 助理入口，与电脑版同源
- **我的**：导入学生表、备份 / 恢复、学期设置、换设备指引

**扫码局域网同步**：电脑上打开软件点「手机同步」，手机扫它显示的二维码，数据经局域网直连传到手机。
口令每次启动随机生成、过期即失效；单向取数，不回写电脑。全程不经任何服务器。

**怎么装**：已在**华为应用市场**正式上架（v1.0.2，2026-12-15 审核通过并发布，首次发布范围为中国大陆）。
在手机「应用市场」里搜索 **「鹿晓南辅导员工作台」** 即可下载安装，安装包不放在 GitHub。

> 应用市场里的名字带作者个人昵称前缀，与仓库名「ZUEL 辅导员工作台」是**同一个产品**
> （包名 `com.luxiaonan.counselorworkstation`，功能与本仓库一致）。隐私政策见
> [docs/release/privacy-policy.html](docs/release/privacy-policy.html)。

---

## 📲 安卓版（Android 5.0+）

和鸿蒙版是同一个 App 的两套实现：界面还是 `shared/workstation.html` 那一份，装进原生壳里，
外面补一层专为手机重做的界面（`apps/android-webview/assets/mobile/`）。

- **体积**：APK **1.7 MB**，不含任何 `.so`，armv7 / arm64 / x86 全支持
- **五个页签**：学生 · 日程 · 宿舍 · 内容库 · 我的，与鸿蒙版同一套信息架构
- **学生名单**：行内只留姓名 / 班级宿舍 / 加权平均成绩，点开进完整详情页；
  电话直接进拨号盘，宿舍可跳房间，备注可长按改
- **学生详情**：除姓名和备注外，按学籍表原字段全量列出（8 组归位），每行右侧带动作图标
- **返回栈**：抽屉 → 整屏弹窗 → 确认框 → 锁屏 → 扫码面板 → 上一级视图，逐层处理，
  不会一点返回就退出
- **三套主题**：浅色 / 暗黑 / 护眼，跟随系统深色模式；字号跟随系统放大
- **扫码同步**：与鸿蒙版同一个入口——电脑上点「手机同步」出二维码，手机扫一下取数

**怎么装**：到 [Releases 页面](https://github.com/xpsmsn/zuel-student-workstation/releases) 下载
`ZUEL-StudentWorkstation-Android-v2.4.11.apk`（改名成 `鹿晓南工作台-Android-WebView.apk` 即可），
传进手机安装（需在系统里允许「安装未知来源应用」）。
手上有源码的话，`cd apps/android-webview && bash build.sh` 也能本地出包。

> 目前是 **debug 签名**——直接覆盖升级会失败，装新版前先卸载旧版。
> 正式上架应用商店前会换成正式证书。

技术细节（桥接命令、扫码协议、构建脚本、交互层 52 项回归）见
[apps/android-webview/README.md](apps/android-webview/README.md)。

---

## ✨ 桌面版能做什么

### 学生管理
- **全部学生**：按学号对齐的名册，支持任意列的显示/隐藏与排序；班级、专业、标签、备注都能筛
- **学生画像**：把教务成绩 + 学工信息 + 宿舍 + 班委任职合成一张完整档案；
  字段按学籍表分 **8 组归位**（基本信息 / 联系方式 / 住宿 / 学籍与培养 / 家庭与户籍 /
  在校表现 / 其他信息 / 辅导员备注），学籍表 44 列不再堆进「其他字段」
- **详情页快捷条**：电话 / 家长电话 / 家庭电话 / 宿舍并排一行，点一下复制号码
- **导出默认全量**：只有确实筛过才问一句「全部还是只导筛出来的这些人」，
  免得点了卡片标签再导出、名单悄悄缩水
- **学业预警**：按规则自动挑出需重点关注的学生（有不及格、绩点偏低、关键学期异常等）
- **宿舍看板**：按楼栋 / 寝室聚合，查寝打分表可导出直接打印

### 奖学金评选
一套完整的评选流程，**与学生名册彻底隔离**（评选数据不污染档案）：
- **批量拟定**：筛到某奖 → 勾选多人 → 一次「拟定「国家奖学金」」
- **自动移出**：定完一个人，自动从其他不兼得奖项的名单里移出（单项奖可兼得，仍保留）
- **按专业细分名额**：可按年级内专业人数比例细分，也可平均分或手填
- **细分与表格关联**：表格按专业分组，组头显示「分配 N 名 · 已定 N 名 · 状态」，
  逐专业打勾核对；超额、该专业没分到名额等问题当场提醒
- **导出**：含姓名 / 学号 / 专业 / **推荐奖学金名称** / 全部成绩 / 志愿

### 日常
- **导入指引**：不知道从哪导？软件内点「导入指引」，按系统一步步走；
  没有现成表可下载内置的 50 列空白模板，只有姓名和学号必填
- **多种导入口**：拖文件进来、粘贴 Excel、直接选文件
- **字段自动归并**：`姓名1 → 姓名`、`电话 / 手机号 / 学生电话 → 联系电话`、
  `床位 → 床位号`、`父亲电话 → 家长电话`、`母亲电话 / 监护人电话 / 家长联系方式 → 家庭电话`；
  归并后同一信息只留一列，两列都有值时保留第一个非空值
- **日程规划**：双周日历（课表 / 待办 / 紧急事项落在日期格子，周次自动对齐学期）；
  点开某天按时段排当天安排，待办带起止时间与优先级，录课表时大节时间自动带出
- **常用筛选**：常查的筛选组合保存成小标签，一键切回；标签可改名、可删除
- **查寝评分表**：11 列打分表，导出即可直接打印
- **周次校准**：点顶栏周次，告诉它「今天应该是第几周」，之后自动接着往后数
- **锁屏**：顶栏一把小锁，点一下挡住整个屏幕（防旁人看到学生数据），可设密码
- **备份与恢复**：一键导出 / 恢复数据文件
- **批次管理**：每学期一批，互不干扰，可随时切换
- **新手引导 & 页面导览**：支持键盘——回车 / → 翻页、← 回退、Esc 跳过，现场演示不用碰鼠标

### 无障碍与可用性
- **键盘可用**：每个输入框、按钮、表格行都有可见焦点环，Tab / Enter / 空格能走完全流程
- **对比度达标**：亮色 / 暗色 / 护眼三套主题的正文与按钮均达 WCAG AA（≥4.5:1）
- **屏幕阅读器友好**：撤销提示与 toast 带 `aria-live`，确认框是标准模态对话框（焦点不跑出框）
- **窄屏可用**：卡片模式下有「全选 + 排序」工具条，触控命中区 44×44

---

## 🏗 仓库结构

```
apps/
  desktop/                  ← 桌面端 Tauri 壳（Windows / macOS）
    src/index.html          ← 由脚本从 shared/workstation.html 生成，勿手改
    src-tauri/              ← Rust 外壳（窗口 / 托盘 / 导出 / 同步服务）
  harmony/                  ← 鸿蒙工程（ArkTS / ArkUI 原生，含 .arkui-x 宿主）
  android-webview/          ← 安卓 WebView 轻量壳（免 Gradle 构建，复用 shared/workstation.html）
shared/
  workstation.html          ← 产品本体（单文件 HTML，三端共用；改界面改这个）
  index.html                ← 浏览器跳转页，指向 workstation.html
  templates/student-template-full.xlsx  ← 学生信息模板（50 列 8 组）
  manual/user-manual.docx   ← 用户使用手册
docs/
  design/                   ← 视觉规范、评审整改记录；samples/ 为虚构数据样品图
  requirements/             ← 需求文档
  reports/                  ← UI 评审、整改报告与安卓端审查
  release/                  ← 发布指南、隐私政策
  REPO-MAP.md               ← 完整仓库地图（给 AI / 新协作者）
assets/                     ← 品牌源文件（校徽 .ico）
store-assets/               ← 商店图标与素材（上架截图不入库）
scripts/                    ← 构建 / 测试 / 出包脚本（原 .build，见 scripts/README.md）
release/                    ← 桌面版打包产物目录（安装包走 GitHub Releases，不入库）
archive/                    ← 本机归档（旧构建、测试 exe、历史资料，不入库）
AGENTS.md                   ← AI 协作入口：先读这一份
```

**隐私约定**：仓库公开，因此签名材料、真实学生数据、含真实信息的截图一律不入库
（`.gitignore` 已覆盖）；文档里的界面样品全部使用虚构数据。

**技术上的一句话**：桌面版是单文件 HTML + 原生 JS，数据存本地，Tauri 套壳注入一层适配
（导出落盘、外链走系统浏览器、关右键菜单）；鸿蒙版是 ArkTS / ArkUI 原生工程，
数据格式与桌面版对齐，扫码同步直接读桌面版的数据文件。
安卓 / iOS 是 **WebView 轻量壳**——同一份 `shared/workstation.html` 装进原生壳，外面补一层
`assets/mobile/` 移动界面（五页签、五层返回栈、手机原生化），APK 1.7 MB、不含任何 `.so`。
最初试过 ArkUI-X，光引擎 `libarkui_android.so` 就 100 MB、压完 35 MB，已放弃。

---

## 📚 更多文档

- [QUICKSTART.md](QUICKSTART.md) —— 3 分钟上手
- [DEVELOPING.md](DEVELOPING.md) —— 跨校迁移、二次开发、鸿蒙构建
- [CHANGELOG.md](CHANGELOG.md) —— 每个版本改了什么
- [docs/design/visual-design-spec.md](docs/design/visual-design-spec.md) —— 改界面前必读的设计铁律
- [apps/harmony/README.md](apps/harmony/README.md) —— 鸿蒙工程结构与构建脚本
- [apps/android-webview/README.md](apps/android-webview/README.md) —— 安卓壳：桥接命令、扫码同步、移动界面层、构建
- [scripts/README.md](scripts/README.md) —— 构建 / 测试脚本说明
- [AGENTS.md](AGENTS.md) —— AI 协作者入口（红线、常用命令、目录速查）
- [docs/REPO-MAP.md](docs/REPO-MAP.md) —— 完整仓库地图（各端工程 / 脚本 / 忽略规则）

## 📄 License

[Apache License 2.0](LICENSE) —— 你可以自由使用、修改、分发、商用，保留版权与许可证副本即可。

**二创须署名**：基于本项目二次开发并对外发布（app、网页、代码仓库均含），必须保留
[NOTICE](NOTICE) 文件，并在「关于」页面或随附文档中展示署名声明——这是 Apache 2.0
第 4 条 (d) 的协议义务，具体文字见 [NOTICE](NOTICE)。

## 📖 如何引用

在论文、报告或研究成果中使用了本项目的代码、系统设计或数据格式，请引用：

> Wu, Zhangfan (吴章凡, GitHub: xpsmsn). *ZUEL 辅导员工作台 (ZUEL Student Workstation)* [Computer software].
> Version 2.8.5, 2026. https://github.com/xpsmsn/zuel-student-workstation

BibTeX：

```bibtex
@software{zuel_student_workstation,
  author  = {Wu, Zhangfan},
  title   = {{ZUEL 辅导员工作台 (ZUEL Student Workstation)}},
  version = {2.8.5},
  year    = {2026},
  url     = {https://github.com/xpsmsn/zuel-student-workstation},
  license = {Apache-2.0}
}
```

仓库根目录的 [CITATION.cff](CITATION.cff) 支持 GitHub 页面右侧的
「Cite this repository」一键导出引用。