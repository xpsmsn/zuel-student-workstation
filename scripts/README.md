# `scripts/` 工具脚本

> 本目录是**构建/测试工具**，**不参与运行时**。产品逻辑在
> `shared/workstation.html`（单文件原型）与 `apps/desktop/src/index.html`（桌面版，
> 由 `sync/build-desktop.js` 自动生成）。

## 目录结构

按职能分 4 个子目录：

| 子目录 | 作用 | 典型入口 |
| --- | --- | --- |
| `sync/` | 同步：把原型同步成桌面版，并对齐版本号 | `node scripts/sync/build-desktop.js` |
| `pack/` | 出包：图标 / 安装包 / 用户手册 / GitHub Release / 代码签名准备 | `python scripts/pack/pack-release.py`（签名：`pwsh scripts/pack/sign-release.ps1`） |
| `test/` | 测试：语法 / 导入 / 内容库 / 桌面适配层 / 真实数据回归 | `node scripts/test/check-syntax.js shared/workstation.html` |
| （归档） | 原 `archive/` 的历史残留 `award-fix.css` / `aw-now.png` 已移至 `archive/build-archive/`（不入库） | （不主动调用） |

- 顶层脚本 `install-root-cert.ps1`：信办单机把内部根证书导入 `Cert:\LocalMachine\Root` 并核验 v2.8.5 安装包签名（`-VerifyOnly` 仅验证）；部署说明见 `docs/release/internal-signing.md`。

顶层还留 4 个资源文件，不放脚本：

- `manual-chapters.md` / `manual-full.md` — 用户手册 Markdown 源
- `release-notes.md` — 历史发布说明存档
- `sites.json` — 出包时的镜像源配置

## 调用关系

```
[ 出包链路 ]
sync-version.js  ←── build-desktop.js ──→ apps/desktop/src/index.html
                              │
                              ├──→ tauri build  （cd apps/desktop && npx tauri build）
                              └──→ pack/pack-release.py ──→ release/

[ 改图链路 ]  （改二维码后必跑）
用户裁 PNG → test/qr-check.js 用 jsQR 解码验证可扫
            → 手工 base64 内联进 HTML

[ 改模板链路 ]  （换内置模板后必跑）
源文件 (.xlsx/.docx) → test/embed-templates.py 重新 base64 内联
                     → sync/build-desktop.js 重新同步桌面版

[ 验收链路 ]  （发版前跑一遍）
test/check-syntax.js
test/test-library.js
test/test-import.js
test/test-v196.js
test/test-delete-backup.js
test/test-desktop.js
test/test-award-filter.js
test/test-multisort.js
```

## 发布脚本怎么用

`scripts/pack/publish-release.py` 把一个版本的产物传到 GitHub Release：

```bash
python scripts/pack/publish-release.py --dry     # 先看正文与附件清单，不联网
python scripts/pack/publish-release.py           # 建（或复用）Release 并上传
python scripts/pack/publish-release.py --drop-old v2.8.5   # 顺带删旧 Release
```

- 正文由脚本拼：简介 → 本版内容（只取 `release-notes.md` 里当前版本那段）→ 附件中文改名对照表 → 校验哈希。
- 附件：Windows 三件套 + 安卓 APK（自动读 `build.sh` 的 `--version-name`）+ 模板 + 安装说明 +
  自动生成的 `SHA256SUMS.txt`；有 `*.cer` 才传根证书；没有 dmg 只提示。
- 令牌顺序：`GH_TOKEN` / `GITHUB_TOKEN` → `gh auth token` → `~/.git-credentials` → `git credential fill`。
- 完整规则（附件命名、纪律、回读校验）见 `docs/PITFALLS-AND-RULES.md` 第 7 节。

## 关键约定

- **`apps/desktop/src/index.html` 由 `sync/build-desktop.js` 自动生成，禁止手改**。
  改完原型跑一次 `node scripts/sync/build-desktop.js` 即可。
- **`build-desktop.js` 内部用 `__dirname` 调 `sync-version.js`**，目录移动后仍然自洽。
- **`test/qr-check.js` 的 require 写的是绝对路径**（指向本机 workbuddy 的 `node_modules`），
  跟它在 `scripts/` 里的位置无关，**不要改 require 路径**。
- **`test/read-real-tables.js` / `test/real-roster-check.js` 走 Playwright**，
  同样用绝对路径 require，**不要改 require 路径**。
- **`test/test-v196.js` 115 KB** 是 v1.9.6 三处修改的回归测试，保留。
- **`test/` 里 16 个 `.mjs` 是设计核验脚本**（2026-12-18 从 `.verify/` 归位）：对比度与焦点环
  （`spec-check.mjs`）、字号档统计（`survey-css.mjs`）、截图（`shot-*.mjs`）、像素比对
  （`png-diff.mjs` / `png-crop.mjs`）、构建探针（`build-probe.mjs`）。它们**不参与出包**；
  产物（截图、探针页、浏览器 profile）仍写到 `.verify/`，该目录已整体忽略。
  归位时顺手修掉了它们写死的旧路径（旧仓库根 `D:/Develop/辅导员工作台`、旧页面名
  `中南大学生工作台.html` / `app/src/index.html`），现在按仓库根自动定位。
- **`archive/build-archive/verify-real.js`**（原 `test/verify-real.js`）是真实数据回归（189 人学生表 + 162 条成绩表端到端）。
  脚本里写死了真实学号与抽样姓名，2026-12-15 起移入不入库的 `archive/`，仅本机运行。
- **`archive/build-archive/award-fix.css` / `aw-now.png`** 在主代码（`apps/desktop/src/index.html`、
  `shared/workstation.html`、其他所有脚本、README、CHANGELOG）里 grep 均 0 命中，
  按方案说明 L1036 「合并进 test-library.js」的同款先例，归档保留。
