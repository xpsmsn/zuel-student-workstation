# 本次体检与优化说明（2026-12-20）

- 工作目录：`D:\Develop\Counselorworkstation\.worktrees\feat-auto-20261220-3e012254`
- 分支：`feat/auto-20261220-3e012254`（基线 commit `65dc76a`，与 `main` 同点）
- 交付状态：前六轮提交（`9c25b98`、`1b16d66`、`77de1fa`、`b8b5a7f`、`e774529`、`63815a0`）均已快进合并回 `main` 并推送到 `origin/main`；第七轮（最新）为本文件所在提交，随后合并推送，并新建 GitHub Release `v2.8.5`
- 版本号：**`2.8.5`**（唯一来源 `apps/desktop/package.json`；第五轮按用户明确指定由 `2.8.4` 升至 `2.8.5`；第六、七轮保持 2.8.5 不变，仅重建产物、校内自签重签与发布；后续版本号仍由用户指定，不自行递增）
- 说明：本文件记录七轮工作——**第七轮（最新，紧随此标题）**、第六轮、第五轮、第四轮、第三轮、第二轮、第一轮；历史章节保留当时原文，其中未提交/待拍板事项已由后续轮次收口。

---

## 第七轮（最新）：重新构建并重新签名 2.8.5 产物，补齐 GitHub Release 附件

> 本轮按用户要求「重新打包，并把更新上传到 GitHub」执行；版本号**不变，仍为 2.8.5**（未递增）。
> 执行顺序：重新构建 → 归位产物 → 重新签名 → 校验 → 上传 GitHub。本章节数据为 2026-12-20 23:07–23:10 实际执行结果。

### 7.1 重新构建与归位

- **依赖确认**：`apps/desktop/node_modules` 已存在；`npm --prefix apps/desktop install --no-audit --no-fund` → `up to date in 736ms`，exit 0。
- **重新构建**：`npm --prefix apps/desktop run build`（sync-version + build-desktop + tauri build），exit 0；Rust release 编译耗时 **3m25s**，产出：
  - `target/release/zuel-student-workstation.exe`（绿色版源）
  - `target/release/bundle/nsis/ZUEL 辅导员工作台_2.8.5_x64-setup.exe`
  - `target/release/bundle/msi/ZUEL 辅导员工作台_2.8.5_x64_zh-CN.msi`
  构建日志：`.verify/testlogs-r7/npm-build-r7.log`（gitignore）。
- **归位**：`python scripts/pack/pack-release.py`，exit 0 → `release/` 下 2.8.5 三件套（新构建二进制为**未签名**，重签前实测 `Get-AuthenticodeSignature` = `NotSigned`），并输出 GitHub Release 英文附件名映射。
- **安装说明与启动脚本核对**（文件名不变）：
  - `release/install-notes.txt`：标题与全部文件名均为 `v2.8.5`，无 2.8.4 残留（“包含 2.8.4 的全部修复与改进”为有意说明）；签名状态描述为“校内自签已签名”。
  - `release/启动工作台.bat`：保持 GBK 编码，第 3 行 `start "" "ZUEL 辅导员工作台-v2.8.5-绿色版.exe"`，无 2.8.4 残留。
- **`release/SHA256SUMS.txt`**（本轮新生成，1231 字节，UTF-8 无 BOM）：标准 `sha256sum` 格式（`<hash>  <文件名>`，两个空格），含 5 个文件（三件套 + 根证书 + install-notes.txt）与中英文校验命令注释。校验命令：
  - Git Bash / Linux：`cd release && sha256sum -c SHA256SUMS.txt`
  - PowerShell（忽略 `#` 注释行）：`Get-Content release\SHA256SUMS.txt | Where-Object { $_ -notmatch "^(#|$)" } | ForEach-Object { $h,$n = $_ -split "\s+",2; $a=(Get-FileHash -LiteralPath (Join-Path release $n.Trim()) -Algorithm SHA256).Hash; if ($a -eq $h.Trim()) { "OK  $n" } else { "BAD $n" } }`
- `release/ZUEL-Student-Workstation-Internal-Root-CA.cer`（2150 字节）仍在位，随本轮上传。

### 7.2 重新签名（校内自签 CA）与核验输出

- 用 `.signing/sign-2.8.5-internal.ps1`（即 `scripts/pack/sign-release.ps1` 的 **PFX 分支**：`SIGN_CERT_PFX` + `SIGN_CERT_PASSWORD` + `SIGN_TIMESTAMP_URL=http://timestamp.digicert.com`；`/fd sha256`、`/tr`、`/td sha256`）对三件套重签；exit 0。
- 签名前实测三件套为 `NotSigned`；签名后逐个 `Get-AuthenticodeSignature` 核验（本机 `Cert:\CurrentUser\Root` 已含根证书公钥，故为 `Valid`）：

| 产物 | 字节数 | SHA256 | 状态 | 签名者主体 | 签名者指纹 | 时间戳 |
|---|---:|---|---|---|---|---|
| `ZUEL 辅导员工作台-v2.8.5-绿色版.exe` | 9,765,176 | `99784818B5F191F09BCB3C930B402B8F6B2D0AC079C8CDFDE814206DA6F947D5` | **Valid** | `CN=ZUEL 辅导员工作台, O=中南财经政法大学` | `A433EEF610D218C2CEB6D530B0D217E54DD55252` | DigiCert RFC3161（`51D9ABDA034973D84F4266ACA48248E6B369C439`，至 2037-11-05） |
| `ZUEL 辅导员工作台-v2.8.5-安装程序.exe` | 4,928,416 | `9FCF9AC68832AD5180F6411C9F0750EDAD2A668B55C5F156E8477F8457392F67` | **Valid** | 同上 | 同上 | 同上 |
| `ZUEL 辅导员工作台-v2.8.5-单位部署.msi` | 6,279,168 | `FF59D4B91431F959B1FB891BCCDE4C2B33E30163677B193A54000A698EFAE0CF` | **Valid** | 同上 | 同上 | 同上 |

原始字段（三份均同）：`STATUS_MESSAGE=已验证签名。`、`SIGNER_ISSUER=CN=ZUEL Student Workstation Internal Root CA, O=中南财经政法大学, O=中南财经政法大学信息安全管理中心`、`SIGNER_NOTAFTER=2028-12-20 20:38:08`、`TIMESTAMP_SUBJECT=CN=DigiCert SHA256 RSA4096 Timestamp Responder 2026 1, O="DigiCert, Inc.", C=US`。

- GitHub Release 附件采用英文名（GitHub 不支持中文附件名），与上表本地文件一一对应；`SHA256SUMS.txt` 内为中文本地文件名，下载后改名即可。
- **私钥与口令全程只存在于被 `.gitignore` 忽略的 `.signing/`，本轮上传与提交均未包含任何 PFX、口令或 `cert-info.json`**（提交前用 `git status` / `git diff --cached --name-only` 复核，上传后用 `gh release view v2.8.5 --json assets` 复核）。
- 说明：本轮是**重新构建后的第二次重签**，哈希与第六轮记录（如绿色版 `79F78711...`）不同属预期——**同名 2.8.5 包内容又变了一次，请以本轮 SHA256SUMS.txt 为准**。

### 7.3 GitHub Release

- `gh` CLI 2.102.0 可用且已认证（账号 `xpsmsn`，token scopes 含 `repo`）；`gh release list` 显示既有最新 release 为 `v2.8.3`，**v2.8.5 此前不存在** → 本轮**新建 `v2.8.5`**（tag 指向本轮第七笔提交所在的 origin/main），未删除或改写既有 release 与 tag，未 force push。
- 附件清单（6 项，GitHub 附件名用英文，GitHub 不支持中文附件名）：
  1. `ZUEL-StudentWorkstation-v2.8.5-Portable.exe`（绿色版）
  2. `ZUEL-StudentWorkstation-v2.8.5-Setup.exe`（NSIS 安装程序）
  3. `ZUEL-StudentWorkstation-v2.8.5-Deploy.msi`（单位部署）
  4. `install-notes.txt`（安装说明）
  5. `ZUEL-Student-Workstation-Internal-Root-CA.cer`（校内根证书 = 公钥，供信办部署，可上传）
  6. `SHA256SUMS.txt`（哈希校验清单，内含中文本地文件名与校验命令）
- **绝不上传**：`.signing/` 下的 `zuel-workstation-root-ca.pfx`、`zuel-workstation-codesign.pfx`、`*-password.txt`、`cert-info.json` 及任何私钥/口令；上传前后均用 `git status`、`git ls-files`、`gh release view v2.8.5 --json assets` 复核。
- 代码 push：第七笔提交 `a447b07` 已推送到 `origin/main`（不 force push、不重写历史、不删除既有 tag/release）。

**发布结果（2026-12-20 23:15–23:20 实际执行）**

- Release 已存在（23:07 由本轮流程先前步骤创建，`gh release create` 报 “a release with the same tag name already exists”），按约定**未删除重建**，改用 `gh release upload --clobber` 覆盖附件 + `gh release edit` 更新标题与说明。
- **链接**：https://github.com/xpsmsn/zuel-student-workstation/releases/tag/v2.8.5
- 标题：`ZUEL 辅导员工作台 v2.8.5`；`isDraft=false`；tag `v2.8.5` 指向 `c285899`（本轮产物由该提交对应的源码构建——`a447b07` 只改了 `.gitignore` 与本说明，不含产品代码）。
- 最终附件（7 项；前 6 项为任务要求清单，第 7 项为先前流程已上传的导入模板，非敏感、保留）：

| 附件（GitHub 名） | 字节数 | 与本地 SHA256 比对 |
|---|---:|---|
| `ZUEL-StudentWorkstation-v2.8.5-Portable.exe` | 9,765,176 | ✅ 一致（`99784818…947d5`） |
| `ZUEL-StudentWorkstation-v2.8.5-Setup.exe` | 4,928,416 | ✅ 一致（`9fcf9ac6…392f67`） |
| `ZUEL-StudentWorkstation-v2.8.5-Deploy.msi` | 6,279,168 | ✅ 一致（`ff59d4b9…ae0cf`） |
| `install-notes.txt` | 2,568 | ✅ 一致 |
| `ZUEL-Student-Workstation-Internal-Root-CA.cer` | 2,150 | ✅ 一致（`fa9f1914…68852`，仅公钥） |
| `SHA256SUMS.txt` | 1,231 | ✅ 一致 |
| `ZUEL-StudentWorkstation-Template.xlsx` | 18,424 | 先前流程上传的空白导入模板（非本轮产物，非敏感） |

- **远端复核方式**：`gh release download v2.8.5` 全量下载后逐个 `Get-FileHash -Algorithm SHA256` 与本地比对，全部 `MATCH=True`（资产 CDN 需经本机代理 `127.0.0.1:7890` 才能下载，直连 TLS handshake timeout）。
- **敏感复核**：`gh release view v2.8.5 --json assets` 输出中无 `.pfx` / `.p12` / `.key` / `.pem` / `password` / `cert-info` 任何条目；上传目录 `SensitiveCount=0`；`git ls-files` 无证书/私钥/口令文件。
- 附件名用英文（GitHub 不支持中文附件名），与本地中文文件名的对应关系写在 release 正文的对照表中；`SHA256SUMS.txt` 内为中文本地文件名。
- 过程修正：上传时根证书出现重复条目（新旧两份，内容相同），已用 REST API 删除其中一份，最终根证书资产唯一（远端哈希与本地一致）。

### 7.4 回归验证（2026-12-20 重签后复跑，全部 exit 0）

| 检查 | 结果 | 退出码 |
|---|---|---:|
| `node scripts/sync/build-desktop.js` | 原型 2842.7 KB → 桌面 2913.1 KB | 0 |
| `node scripts/test/check-syntax.js shared/workstation.html` | 8 个 script 块通过 | 0 |
| `node scripts/test/test-desktop.js apps/desktop/src/index.html` | 28/28 | 0 |
| `node scripts/test/test-award-filter.js shared/workstation.html` | 全部通过 | 0 |
| `node scripts/test/test-multisort.js shared/workstation.html` | 全部通过 | 0 |
| `node scripts/test/test-delete-backup.js shared/workstation.html` | 全部断言通过 | 0 |
| `node scripts/test/test-library.js shared/workstation.html` | 全部通过 | 0 |
| `node scripts/test/test-v196.js shared/workstation.html` | 全部通过 | 0 |
| `node scripts/test/test-week-calib.js shared/workstation.html` | 通过 38 / 失败 0 | 0 |
| `node scripts/test/test-import.js shared/workstation.html` | 全部通过 | 0 |
| `node scripts/test/sortcheck.mjs` | 22/22 | 0 |

本轮**未改动产品代码与版本号**，仅重新构建、重新签名与发布。

### 7.5 回退方法

```powershell
# 撤掉本轮（回到第六轮 63815a0）
git reset --hard 63815a06a22e628230d81cdb2d3f94c0fde1c699
# 重新构建产物（未签名前的原始二进制）
npm --prefix apps/desktop run build
python scripts/pack/pack-release.py
# 如需撤销本次发布的 release（会丢失附件下载入口，谨慎执行）
gh release delete v2.8.5 --yes
```

> ⚠️ 根 CA 私钥与口令的**离线备份提醒依然有效**：`.signing/` 不能作为唯一备份，丢失将无法再签发新证书，也无法给新机器做受信任分发。

---

## 第六轮：建立校内自签代码签名体系与根证书部署材料

> 本轮按用户拍板「走自签 + 校内推根证书（零成本）」实施；不改产品代码、不改版本号（仍 2.8.5）。
> 第五轮记录的是当时「未签名」状态；本轮已用内部根 CA 签发的代码签名证书重新签名 release/ 下三件套（**同名包替换之前那份未签名的 2.8.5**）。

### 6.1 证书体系结构（全部自建，不碰任何公信 CA）

- 生成方式：Windows PKI `New-SelfSignedCertificate`（根 CA `-Type Custom`；叶子 `-Type CodeSigningCert -Signer $root`）；导出 PFX 与根证书后，根 CA 和叶子证书均已从 `Cert:\CurrentUser\My` 删除，只保留 PFX 文件在 `.signing/`。
- **内部根 CA**：
  - 主体：`CN=ZUEL Student Workstation Internal Root CA, O=中南财经政法大学, O=中南财经政法大学信息安全管理中心`
  - 指纹（SHA-1）：`1C3647CC5D38D54EDA8F954AC34FE9332149C265`；序列号：`11248D3DE9D5388347C1F5966A066513`
  - 有效期：2026-12-20 ~ 2036-12-20（10 年）
  - KeyUsage：`Certificate Signing, Off-line CRL Signing, CRL Signing (06)`（仅 CertSign / CRLSign，无 DigitalSignature）；BasicConstraints：`Subject Type=CA, Path Length Constraint=0`；RSA 4096 / SHA256；无 EKU
- **代码签名证书（叶子）**：
  - 主体：`CN=ZUEL 辅导员工作台, O=中南财经政法大学`；签发者：上述内部根 CA
  - 指纹：`A433EEF610D218C2CEB6D530B0D217E54DD55252`；序列号：`1C47597D518898BB4A2A3374FD9A2F87`
  - 有效期：2026-12-20 ~ 2028-12-20（2 年）
  - KeyUsage：`Digital Signature (80)`；EKU：`1.3.6.1.5.5.7.3.3`（Code Signing）；RSA 4096 / SHA256；非 CA
- 根证书文件：`.signing/zuel-workstation-root-ca.cer` 与交付副本 `release/ZUEL-Student-Workstation-Internal-Root-CA.cer`（Base64 编码，29 行，SHA256 `FA9F1914115906E854FB4D15C637D7D4D851EA8A2307D5AB6B8894FE4EA68852`）。
- 私钥文件：`.signing/zuel-workstation-root-ca.pfx`（4494 字节，根 CA）、`.signing/zuel-workstation-codesign.pfx`（6030 字节，叶子）；口令文件 `.signing/root-ca-password.txt`、`.signing/codesign-password.txt`（随机 32 字符，未写入本文件/仓库）。`.signing/` 已被 `.gitignore` 忽略，**全部不入库**。
- 诚实声明：内部自签只解决校内身份识别与受管电脑“未知发布者”硬拦截；**不解决校外/个人电脑的 SmartScreen**，不等于公信 CA 认证；不能承诺“完全不再弹窗”。

### 6.2 签名结果与核验（2026-12-20）

- 签名方式：`scripts/pack/sign-release.ps1` 的 **PFX 分支**（`SIGN_CERT_PFX` + `SIGN_CERT_PASSWORD` + `SIGN_TIMESTAMP_URL=http://timestamp.digicert.com`）签 `release/` 下 2.8.5 三件套；脚本临时导入叶子证书、以 `/sha1` 指纹调用 signtool（`/fd sha256`、`/tr http://timestamp.digicert.com`、`/td sha256`）、签完删除临时证书。
- 本机受信任根部署：为得到 Valid 复核结果，已用 `certutil -user -addstore Root` 把根证书公钥导入本机 `Cert:\CurrentUser\Root`（仅公钥，不含私钥）；`Cert:\CurrentUser\My` 无 ZUEL 证书残留。
- 原始核验输出（`Get-AuthenticodeSignature`，本机根证书已受信任）：

```
=== ZUEL 辅导员工作台-v2.8.5-安装程序.exe ===
STATUS=Valid
STATUS_MESSAGE=已验证签名。
SIGNER_SUBJECT=CN=ZUEL 辅导员工作台, O=中南财经政法大学
SIGNER_ISSUER=CN=ZUEL Student Workstation Internal Root CA, O=中南财经政法大学, O=中南财经政法大学信息安全管理中心
SIGNER_THUMBPRINT=A433EEF610D218C2CEB6D530B0D217E54DD55252
SIGNER_NOTAFTER=2028-12-20 20:38:08
TIMESTAMP_SUBJECT=CN=DigiCert SHA256 RSA4096 Timestamp Responder 2026 1, O="DigiCert, Inc.", C=US
TIMESTAMP_THUMBPRINT=51D9ABDA034973D84F4266ACA48248E6B369C439
TIMESTAMP_NOTAFTER=2037-11-05 07:59:59
SIZE=4930064
SHA256=333D182757BA81519074997F82DFF5E125990FE9042B7A679C1B09A91A7F6D52
=== ZUEL 辅导员工作台-v2.8.5-单位部署.msi ===
STATUS=Valid
STATUS_MESSAGE=已验证签名。
SIGNER_SUBJECT=CN=ZUEL 辅导员工作台, O=中南财经政法大学
SIGNER_ISSUER=CN=ZUEL Student Workstation Internal Root CA, O=中南财经政法大学, O=中南财经政法大学信息安全管理中心
SIGNER_THUMBPRINT=A433EEF610D218C2CEB6D530B0D217E54DD55252
SIGNER_NOTAFTER=2028-12-20 20:38:08
TIMESTAMP_SUBJECT=CN=DigiCert SHA256 RSA4096 Timestamp Responder 2026 1, O="DigiCert, Inc.", C=US
TIMESTAMP_THUMBPRINT=51D9ABDA034973D84F4266ACA48248E6B369C439
TIMESTAMP_NOTAFTER=2037-11-05 07:59:59
SIZE=6279168
SHA256=84C455AEE2C56A5E0004A241A984D76E3856BA9863773A693DC6F44387EC8AA2
=== ZUEL 辅导员工作台-v2.8.5-绿色版.exe ===
STATUS=Valid
STATUS_MESSAGE=已验证签名。
SIGNER_SUBJECT=CN=ZUEL 辅导员工作台, O=中南财经政法大学
SIGNER_ISSUER=CN=ZUEL Student Workstation Internal Root CA, O=中南财经政法大学, O=中南财经政法大学信息安全管理中心
SIGNER_THUMBPRINT=A433EEF610D218C2CEB6D530B0D217E54DD55252
SIGNER_NOTAFTER=2028-12-20 20:38:08
TIMESTAMP_SUBJECT=CN=DigiCert SHA256 RSA4096 Timestamp Responder 2026 1, O="DigiCert, Inc.", C=US
TIMESTAMP_THUMBPRINT=51D9ABDA034973D84F4266ACA48248E6B369C439
TIMESTAMP_NOTAFTER=2037-11-05 07:59:59
SIZE=9765176
SHA256=79F7871186B4589F2A926068956AF149D4948EAE78CC9EF14DC96F7C4C5F8B2C
```

- 时间戳：`http://timestamp.digicert.com` 可达并成功加入 DigiCert RFC3161 时间戳（**没有假装加了**）；证书到期后无时间戳的签名会失效，本版本签名带时间戳，历史签名可继续验证；新签名需在 2028-12-20 前用新叶子证书签。
- 两个分支验证：PFX 分支签 release 三件套（Valid）；证书库指纹分支在 `.verify/round6/thumb-test/` 副本上同样签名成功（Valid / TS=True，随后已从 My 删除测试导入的叶子证书）。
- 未导入根证书的机器：状态会是 `UnknownError`（根证书不受信），属预期；按 `docs/release/internal-signing.md` 部署根证书后复核即为 `Valid`。

### 6.3 部署材料清单（交给信办/网信中心）

| 材料 | 路径 | 说明 |
|---|---|---|
| 根证书（Base64 .cer） | `release/ZUEL-Student-Workstation-Internal-Root-CA.cer`（备份 `.signing/zuel-workstation-root-ca.cer`） | 导入受管电脑“受信任的根证书颁发机构”；只有公钥，可安全分发 |
| 部署与核验说明 | `docs/release/internal-signing.md`（新增） | 体系说明、SmartScreen 真实预期、单机/GPO/Intune 部署步骤、验证清单、运维轮换、私钥泄露处置 |
| 单机安装核验脚本 | `scripts/install-root-cert.ps1`（新增，UTF-8 BOM） | 管理员运行导入 `Cert:\LocalMachine\Root` 并核验三份安装包；`-VerifyOnly` 仅核验；支持 `-CertPath` / `-ReleaseDir` |
| 已签名三件套 | `release/ZUEL 辅导员工作台-v2.8.5-{绿色版.exe,安装程序.exe,单位部署.msi}` | 同名包替换此前未签名 2.8.5；SHA256 见 6.2 |

**信办需要做的两件事**：① 通过 GPO / Intune（或单机脚本）把根证书部署到校内受管电脑受信任根；② 分发带签名的 2.8.5 三件套并按文档验证清单核验 `Status=Valid`。

入口链接已补在 `README.md` 下载区、`docs/platforms/windows.md`、`docs/platforms/README.md`、`apps/desktop/README.md`、`AGENTS.md §7`、`PROJECT-HANDOFF.md`、`docs/REPO-MAP.md`、`scripts/README.md`；`docs/release/windows-signing.md`、`release/install-notes.txt`、`scripts/release-notes.md`、`CHANGELOG.md` 已同步为“校内自签已签名”现状并保留公信证书方案对比。

### 6.4 验证结果

**签名与部署脚本验证**

| 检查 | 结果 |
|---|---|
| `scripts/pack/sign-release.ps1` PFX 分支签 release 三件套 | exit 0，三文件签名成功（带 RFC3161 时间戳） |
| `Get-AuthenticodeSignature`（根证书已受信任） | 三文件均 `Valid`（详见 6.2） |
| 证书库指纹分支（副本） | exit 0，三文件 `Valid`，TS=True；测试后清理 My 中临时叶子证书 |
| `scripts/install-root-cert.ps1 -VerifyOnly`（PowerShell 7） | exit 0，`Valid 3，非 Valid 0` |
| `scripts/install-root-cert.ps1`（非管理员） | 明确报错“需要以管理员身份运行”，exit 1（预期） |
| Windows PowerShell 5.1 解析 + `-VerifyOnly` | 解析 0 错误；`Valid 3，非 Valid 0`，exit 0 |
| 根证书 Base64 校验 | 首行 `-----BEGIN CERTIFICATE-----`，29 行，SHA256 `FA9F...8852` |
| 本机证书库 | `Cert:\CurrentUser\Root` 有根证书公钥（指纹 `1C36...C265`）；`Cert:\CurrentUser\My` 无 ZUEL 证书 |
| `scripts/install-root-cert.ps1` 的 `LocalMachine\Root` 导入分支 | 本会话非管理员，**未实际执行导入**（如实说明）；脚本解析、非管理员报错、`-VerifyOnly` 均已实测；本机 Valid 验证通过向 `CurrentUser\Root` 导入根公钥完成 |

**既有回归（2026-12-20 最终复跑，日志在 `.verify/testlogs-r6/`，被 gitignore）**

| 检查 | 结果 | 退出码 |
|---|---|---|
| `node scripts/sync/build-desktop.js` | 原型 2842.7 KB → 桌面 2913.1 KB | 0 |
| `node scripts/test/check-syntax.js shared/workstation.html` | 8 个 script 块语法通过 | 0 |
| `node scripts/test/test-desktop.js apps/desktop/src/index.html` | 28/28 | 0 |
| `node scripts/test/test-award-filter.js shared/workstation.html` | 42 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-multisort.js shared/workstation.html` | 41 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-delete-backup.js shared/workstation.html` | 32 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-library.js shared/workstation.html` | 132 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-v196.js shared/workstation.html` | 315 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-week-calib.js shared/workstation.html` | 38 通过 / 0 失败 | 0 |
| `node scripts/test/test-import.js shared/workstation.html` | 165 ✓ / 0 ✗ | 0 |
| `node scripts/test/sortcheck.mjs` | 22/22 | 0 |

无任何测试由通过转失败；本轮未改 `shared/workstation.html`、版本号与数据格式，只改脚本/文档，且 `git status` 确认无产品代码改动。

### 6.5 运维与轮换计划

- **有效期**：根 CA 2026-12-20 ~ 2036-12-20（10 年）；叶子证书 2026-12-20 ~ 2028-12-20（2 年）。
- **提醒**：建议维护者/信办在 **2028-06-20**（叶子到期前 6 个月）与 **2034-12-20**（根到期前 2 年）设置日历提醒。
- **轮换叶子**：用现有根 CA 私钥签发新代码签名证书（2 年）→ 导出 PFX 与口令 → 用 `scripts/pack/sign-release.ps1` 重新签 `release/` 当前版本 → 替换发布包（版本号不变时需明确提醒老师替换旧包）。
- **轮换根 CA**：生成新根 → 新根签新叶子 → 在 GPO/Intune 同时部署新旧根（过渡期）→ 发布新签名包 → 过渡期结束后移除旧根；旧根按泄露处置或归档。
- **私钥泄露处置**：叶子泄露立即用根重签新叶子并替换包；根私钥泄露立即通知信办从 GPO/Intune 移除该根、生成全新根与叶子、全量重签并重新部署，按学校安全事件流程上报。
- **离职交接**：交接根 CA PFX、叶子 PFX、两处口令文件、`docs/release/internal-signing.md`、GPO/Intune 配置与 release 签名包；交接后建议换口令重新导出 PFX。
- **禁止**：不要把根证书加入公共信任根/公共根证书计划；不要把私钥或口令放进 Git、群聊、公共网盘或第三方在线服务。

### 6.6 根 CA 私钥保管提醒与口令交付说明

- ⚠️ **根 CA 私钥丢失 = 无法再签发新的代码签名证书，也无法给新机器做新的受信任分发**（只能被迫换根，全校受管电脑重新部署根证书）。请务必尽快把 `.signing/zuel-workstation-root-ca.pfx` 与口令做离线备份（建议离线 U 盘 + 口令分开单独保管，例如两处离线介质/密码管理器，交由学院或学校指定责任人保管）；`.signing/` 被 gitignore 忽略，不能当作唯一备份。
- 私钥文件位置：`.signing/zuel-workstation-root-ca.pfx`（根 CA，4494 字节）、`.signing/zuel-workstation-codesign.pfx`（叶子，6030 字节）。
- 口令文件位置：`.signing/root-ca-password.txt`（根 CA PFX 口令）、`.signing/codesign-password.txt`（叶子 PFX 口令）——均为随机生成的 32 字符，**没有写入本文件、任何被提交的文件或仓库**；已在最终回复中直接交付吴老师，请按 6.5 / `docs/release/internal-signing.md` 第 6 节离线备份。
- 本地生成脚本（仅作记录、不入库）：`.signing/create-internal-ca.ps1`、`.signing/sign-2.8.5-internal.ps1` 等都在被忽略的 `.signing/` 内。

### 6.7 回退方法

```powershell
# 撤掉第六轮（回到第五轮提交 e774529；不动已推送历史）
git reset --hard e77452961e61ae6e56230ee79aec831e1ac05a6f
node scripts/sync/build-desktop.js

# 如需恢复未签名的 2.8.5 release 三件套（二进制，不入库）：从 target/release 重新整理
python scripts/pack/pack-release.py

# 如需撤销本机当前用户受信任根（本机验证时导入的）
certutil -user -delstore Root 1C3647CC5D38D54EDA8F954AC34FE9332149C265
```

- 若第六轮提交已推送且要保留历史，改用 `git revert <第六轮提交 hash>`。
- `.signing/` 含私钥与口令，不在 git 管理范围，回退 git 不会删除；如需清理请先确认离线备份完毕。

### 6.8 未解决项 / 需拍板

- 是否同时申请公信 OV / EV / SignPath Foundation 等以支持校外分发（自签体系不解决校外 SmartScreen，见 `docs/release/internal-signing.md` 第 7 节）。
- 是否把签名接入 Tauri 构建（`bundle.windows.signCommand`）或打包流程（当前为手动执行脚本，未改 `tauri.conf.json`）。
- 根 CA 私钥离线备份的负责部门/保管人（建议信办或学院指定专人），以及 2028 年叶子轮换、2034 年根轮换的提醒机制。
- 第六轮为本地提交（仅脚本与文档），**未 push、未合并回主目录、未建 PR**，待主对话核对后统一处理。

---

## 第五轮：版本升至 2.8.5、代码签名准备与分发说明

> 本轮为发布工程与分发准备，不改产品业务逻辑；版本号按用户明确指定由 2.8.4 升至 2.8.5。按用户要求：不 push、不合并回主目录、不建 PR。

### 5.1 版本号升级清单（2.8.4 → 2.8.5）

唯一来源：`apps/desktop/package.json` 的 `version` 改为 `2.8.5`。随后：

- `node scripts/sync/sync-version.js`（exit 0）输出：
  ```
  [sync-version] 唯一来源 apps/desktop/package.json = 2.8.5
    ↻ HTML APP_VER → v2.8.5 · 2026-12-20
    ↻ tauri.conf.json version → 2.8.5
    ↻ Cargo.toml version → 2.8.5
  ```
- 手动同步：
  - `apps/desktop/package-lock.json`（顶层 + `packages[""]` 两处）
  - `apps/desktop/src-tauri/Cargo.lock` 根包 `zuel-student-workstation` 一行（依赖 `memchr 2.8.3` 未动）
  - `CITATION.cff`（`version: "2.8.5"`，`date-released: "2026-12-20"`）
  - `README.md`（横幅 badge、平台表、附件表、Citation、BibTeX 共 13 处 `2.8.4` → `2.8.5`）
  - `CHANGELOG.md` 新增 `[v2.8.5] — 2026-12-20` 章节；`scripts/release-notes.md` 顶部新增 `v2.8.5` 段，并由 `pack-release.py` 同步附件表文件名
  - `release/install-notes.txt`（标题 / 文件名 / 「这一版做了什么」/ 版本号 2.8.5）；`release/启动工作台.bat` 保持 **GBK 编码**（74 字节，第 3 行指向 `ZUEL 辅导员工作台-v2.8.5-绿色版.exe`）
  - 现状文档：`docs/platforms/README.md`、`docs/platforms/windows.md`、`docs/release/windows-signing.md`、`docs/REPO-MAP.md`、`PROJECT-HANDOFF.md`、`AGENTS.md §7`、`apps/desktop/README.md`、`scripts/README.md`
- 构建产物内确认：`apps/desktop/src/index.html`（被 gitignore）的 `const APP_VER = 'v2.8.5 · 2026-12-20';`；两个 exe 的 FileVersion / ProductVersion 均为 `2.8.5`。
- **残留核对（grep 2.8.3 / 2.8.4）**：当前版本字段、README 现状描述、安装说明、启动脚本均为 2.8.5；剩余 2.8.4 仅在以下**历史记录 / 历史注释 / 有意说明**中保留：
  - `CHANGELOG.md`（新 v2.8.5 章节中的升级说明 + `[v2.8.4]` 历史章节）
  - `CHANGELOG-本次优化.md`（本文件各轮历史章节）
  - `scripts/release-notes.md` 的 `## v2.8.4` 历史段
  - `PROJECT-HANDOFF.md` 新增的「2026-12-20：v2.8.4 → v2.8.5」历史条目；`docs/release/windows-signing.md` 中「v2.8.3 去掉启动杀进程」历史说明
  - `release/install-notes.txt` 中「包含 2.8.4 的全部修复与改进」有意说明
  - 历史代码注释：`shared/workstation.html:11671,11691,12023`、`scripts/test/test-week-calib.js:1`、`scripts/test/test-v196.js:1,711,712`、`scripts/test/test-import.js:4`、`scripts/test/read-xlsx.py:60`
  - `2.8.3` 残留：`apps/desktop/src-tauri/Cargo.lock:2062` 为依赖 `memchr` 的版本号（非本项目版本）；其余均为历史 changelog / 历史条目说明。
- `python scripts/pack/pack-release.py --dry` 与 `--selftest` 均 exit 0，无遗漏同步项。

### 5.2 代码签名：现状调查、签名准备与是否真签上

**只读调查（2026-12-20 本机实测）**

- 证书库：`Cert:\CurrentUser\My` 只有一张 `CN=localhost`、EKU `1.3.6.1.5.5.7.3.1`（服务器身份验证）、无代码签名用途的自签证书；`Cert:\LocalMachine\My` 为空。**没有可用的正式代码签名证书**。
- 工具：`signtool.exe` 存在（`C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\signtool.exe`）；Tauri WiX 工具 `WixTools314` 存在；`@tauri-apps/cli` 配置 schema 支持 `bundle.windows.signCommand`（`CustomSignCommandConfig`，`%1` 占位符）及证书指纹配置。
- 仓库原有 `scripts/pack/sign-release.ps1`，但原版用 `WS_SIGN_*` 环境变量、无证书时静默 `exit 0`，且不检查证书 EKU —— 本轮按要求改写。

**签名准备件交付**

- `scripts/pack/sign-release.ps1`：
  - 环境变量：`SIGN_CERT_PFX`、`SIGN_CERT_PASSWORD`、`SIGN_TIMESTAMP_URL`（默认 `http://timestamp.digicert.com`）；另支持 `SIGN_CERT_THUMBPRINT`（证书库指纹，正式证书推荐用法，口令不进脚本）。
  - 缺少证书 / 口令 / 证书文件时**明确报错并 exit 1**（已实测输出三行错误说明与 `EXIT=1`）；找不到当前版本包、找不到 signtool 也会报错退出。
  - 只签 `release/` 下与 `tauri.conf.json` 版本一致（`v2.8.5`）的 exe / msi，不会误签历史版本。
  - 使用 PFX 时用 `X509Certificate2` + `EphemeralKeySet` 读取指纹 → 临时导入 `Cert:\CurrentUser\My` → 用 `/sha1` 指纹调用 signtool（`/fd sha256`、`/tr ...`、`/td sha256`）→ `finally` 中删除临时导入证书；口令不写进进程命令行、不打印、不回显。
  - 签名前检查证书带私钥、EKU 含 `1.3.6.1.5.5.7.3.3`（用 localhost 服务器证书实测被拒：`证书 ... 不含代码签名用途（EKU 1.3.6.1.5.5.7.3.3），不能用于代码签名`，exit 1）。
- `.gitignore` 新增证书 / 私钥忽略规则：`*.pfx`、`*.p12`、`*.pvk`、`*.key`、`*.pem`、`*.cer`、`*.crt`、`.signing/`。
- `docs/release/windows-signing.md` 更新：2.8.5 现状与本次核查结论、签名准备件环境变量表、证书获取路径对比（OV / EV / Azure Trusted Signing / 自签名开发证书及局限）、拿到证书后的操作与一条命令、Tauri 2 `signCommand` 支持说明。
- 自签名开发证书（**仅内部试用，不冒充正式签名**）：已生成 `CN=ZUEL Workstation Dev Self-Signed (NOT FOR RELEASE)`，指纹 `9B9D1FB6E2FB1A2994E98FAF500E858A4976108D`，有效期至 `2027-12-20`；PFX 与本地口令仅存在 `.verify/dev-signing/`（被 gitignore，不入库）。它只在导入并信任它的机器上有效，**消除不了外部 SmartScreen 提示**。

**是否真签上：没有（如实）**

- 正式发布产物（`release/` 下 2.8.5 三个包）**未签名**，因为本机没有正式证书；未使用自签名证书冒充。
- 核验输出（2026-12-20 20:28 打包后）：

  ```
  ZUEL 辅导员工作台-v2.8.5-绿色版.exe   | NotSigned
  ZUEL 辅导员工作台-v2.8.5-安装程序.exe | NotSigned
  ZUEL 辅导员工作台-v2.8.5-单位部署.msi | NotSigned
  ```

- 脚本流程已用自签名开发证书在 `.verify/dev-signing/test-release*` 的副本上走通：
  - PFX 临时导入分支：3 文件签名成功、带 RFC3161 时间戳（`TS=True`），`Get-AuthenticodeSignature` 状态为 `UnknownError`（根证书不受信任，自签名预期）；结束后证书库中无残留临时证书（`IN_STORE=False`）。
  - 证书库指纹分支：3 文件同样签名成功、`TS=True`、状态 `UnknownError`。
  - 正式受信证书签出的状态应为 `Valid`。
- **接下来需要做的一件事**：购买 / 申请 OV 或 EV 代码签名证书并导入当前用户证书库（或准备外部 PFX），设好环境变量后执行：
  `pwsh scripts/pack/sign-release.ps1`
  再以 `Get-AuthenticodeSignature` 复核为 `Valid` 即可对外分发。

### 5.3 电话字段口径决定

- **拍板结论：`家庭电话` 与 `家长电话` 保持两个独立字段，不做互补合并；当前产品已符合，本轮不改代码。**
- 核对证据：
  - `shared/workstation.html:6574` 联系方式字段分组同时包含 `家长电话`、`家庭电话`；`:6599-6605` 别名表仅 `母亲电话 / 母亲手机 / 监护人电话 / 家长联系方式 / 第二联系人电话` → `家庭电话`，`父亲电话 / 父亲手机` → `家长电话`；产品无「一方为空拿另一方顶替」逻辑。
  - `scripts/test/test-import.js` `[10]`（第 484–526 行）：`家庭电话`、`家长电话` 各自独立归一；`母亲电话 → 家庭电话`、`父亲电话 → 家长电话`；`床位 → 床位号`；导入落库 `家庭电话` 列只写 `家庭电话`、`家长电话` 为空就是空（不拿家庭电话顶替），反向亦然；`dormParts` 优先读 `床位号`、回退读 `床位`。
  - 回归结果：`test-import.js` 165 ✓ / 0 ✗，exit 0。

### 5.4 打包产物（2.8.5，落 `release/`，二进制被 .gitignore 忽略不入库）

- 构建：`npm --prefix apps/desktop run build`，exit 0；Tauri 编译 + MSI / NSIS 打包，20:28 完成。
- 整理：`python scripts/pack/pack-release.py`，exit 0（复制改名 + 同步文档文件名）。
- 三件套（2026-12-20 20:28）：

| 文件 | 字节数 | SHA256 | 版本 / 签名 |
|---|---:|---|---|
| `release/ZUEL 辅导员工作台-v2.8.5-绿色版.exe` | 9,756,672 | `90D128724315A5623258383E654E7E4F94D5067ED82D62792C6541FC59748DC4` | FileVersion / ProductVersion 2.8.5；NotSigned |
| `release/ZUEL 辅导员工作台-v2.8.5-安装程序.exe` | 4,921,555 | `4D987FCE85D4EDD264F7E48CD69366E6E74FBA50965CDE67255A8AAE98B55D04` | FileVersion / ProductVersion 2.8.5；NotSigned |
| `release/ZUEL 辅导员工作台-v2.8.5-单位部署.msi` | 6,266,880 | `1E50409EB9BE05F52DE6B3C727F7EB74BF2572714C0FB0098DAAC2D466EA778C` | MSI（文件名 2.8.5）；NotSigned |

- `release/` 中同时保留 2.8.4 旧包（不同名，互不覆盖）；2.8.5 的安装路径 / 数据目录（`identifier`）未变，可直接覆盖升级。安装说明 `release/install-notes.txt` 与启动脚本 `release/启动工作台.bat`（GBK）已同步 2.8.5。
- ⚠️ 三个包**未签名**，Windows 首次运行仍可能触发 SmartScreen / 杀软提示。

### 5.5 验证总表（2026-12-20 最终复跑，日志在 `.verify/testlogs-r5/`，被 gitignore）

| 检查 | 结果 | 退出码 |
|---|---|---|
| `node scripts/sync/sync-version.js` | 三处已一致（2.8.5） | 0 |
| `node scripts/sync/build-desktop.js` | 2842.7 KB → 2913.1 KB | 0 |
| `node scripts/test/check-syntax.js shared/workstation.html` | 8 个 script 块语法通过 | 0 |
| `node scripts/test/test-desktop.js apps/desktop/src/index.html` | 28/28 | 0 |
| `node scripts/test/test-award-filter.js shared/workstation.html` | 42 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-multisort.js shared/workstation.html` | 41 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-delete-backup.js shared/workstation.html` | 32 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-library.js shared/workstation.html` | 132 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-v196.js shared/workstation.html` | 315 ✓ / 0 ✗ | 0 |
| `node scripts/test/test-week-calib.js shared/workstation.html` | 38 通过 / 0 失败 | 0 |
| `node scripts/test/test-import.js shared/workstation.html` | 165 ✓ / 0 ✗ | 0 |
| `node scripts/test/sortcheck.mjs` | 22/22 | 0 |
| `node .verify/verify-checkbox-scroll.mjs`（无头 Edge，ignored） | 26/26 | 0 |
| `python scripts/test/read-xlsx.py --selftest` | 41 ✓ / 0 ✗ | 0 |
| `node .verify/verify-round4-import.mjs`（无头 Edge，ignored） | 33/33，6 张截图 | 0 |
| `python scripts/pack/pack-release.py --dry` | 无遗漏同步项 | 0 |
| `python scripts/pack/pack-release.py --selftest` | 20/20 正则自检通过 | 0 |
| `npm --prefix apps/desktop run build` | Tauri 构建 MSI + NSIS 成功 | 0 |
| `python scripts/pack/pack-release.py` | 复制改名 + 同步文档 | 0 |
| `Get-AuthenticodeSignature`（release 2.8.5 三件套） | 均为 NotSigned | —（非脚本） |
| `pwsh scripts/pack/sign-release.ps1`（无证书） | 明确报错，exit 1（预期） | 1 |
| 自签名副本签名（PFX / 指纹分支） | 3 文件成功、TS=True、UnknownError（预期） | 0 |
| 错误 EKU 证书（localhost）被拒 | 明确报错 | 1 |

无任何测试由通过转失败；与第四轮终检计数完全一致。

### 5.6 回退方法

```powershell
# 撤掉第五轮本地提交，回到第四轮说明补全提交 b8b5a7f（不动已推送历史）
git reset --hard b8b5a7fb1dbda95d9ce039ff6483e96def904c06
node scripts/sync/build-desktop.js
# 若该提交已推送且要保留历史，改用：git revert <第五轮提交 hash>
# 如需回到 2.8.4 安装包：旧三件套仍在 release/（v2.8.4-*，未改动）
```

### 5.7 待拍板 / 后续

- 代码签名证书选型（OV / EV / Azure Trusted Signing）与采购，需吴老师决定；拿到证书后按 5.2 的一条命令完成签名并复核 `Valid`。
- 是否把签名接入 Tauri 构建（`bundle.windows.signCommand`）等拿到证书后再评估（当前未配置，避免无证书构建失败）。
- 本轮未 push、未合并回主目录、未建 PR；等待吴老师确认后再合并 / 发布。

---

## 第四轮：空值哨兵清洗、同类型多表不再静默漏导、import 测试转绿

> 本轮原由任务会话执行，因 minimax 侧模型额度用尽在收尾阶段中断，改由主对话直接完成实现复核、验证、变更说明与提交。产品代码、测试脚本与打包产物均由任务会话在中断前完成，验证结果为主对话独立复跑所得。

### 4.1 本轮改动

**① 空值哨兵清洗（对应第三轮评估中的 `[8]` 真实缺口）**

- `shared/workstation.html` 新增 `EMPTY_SENTINEL_WORDS = ['无','暂无','空','n/a','na','null','--']` 与单字符符号集 `-—/`，并新增 `sentinelToEmpty(v)`。
- 判定规则：**整格去除首尾空白后完全等于占位符**才视为空值；符号集只在整格为单个符号（`-`、`—`、`/`）时命中。
- **不做包含式匹配**，因此「无违纪记录」「暂无既往病史」「家庭无其他成员」这类真实内容不会被清洗；`test-import.js` 新增用例专门守住这一点。
- 清洗结果按既有的「空值不覆盖已有内容」铁律处理，不会用空值覆盖已有真值。

**② 同类型多表不再静默漏导（对应第三轮走查发现的 `[9]` 真实边界缺口）**

- 新增工作簿分派逻辑：同一工作簿中**类型相同**的工作表按现行合并铁律自动合并，被合并的工作表名记入 `importState.mergedSheets`。
- 类型不同、无法安全合并的工作表**不再无声丢弃**，而是连同未导入原因写入 `importState.sheets` 清单（原因文案形如「工作表类型不同（X / Y），未自动合并」）。
- 确认页与结果页新增工作表卡片（`importSheetsCard`），能直接看出本次导入了哪些表、每张表多少行、哪些表没导以及为什么。

**③ `test-import.js` 的 15 项旧断言按现行口径改写**

- 依据第三轮的分类结论，这 15 项为旧断言（旧字段名口径、旧内部契约或已废弃的选表交互），改为现行口径；**不为迁就旧断言回退产品行为**。
- 脚本由「16 项失败 / exit 1」转为 **165 ✓ / 0 ✗、exit 0**，并新增哨兵与多表两组用例。

#### 4.1.1 空值哨兵：最终清单、判定规则与防误伤证据

实现位置：`shared/workstation.html:6651`（`EMPTY_SENTINEL_WORDS`）、`:6652`（`EMPTY_SENTINEL_SYMBOLS`）、`:6653`（`sentinelToEmpty`）、`:6684`（`normalizeRow` 调用清洗）。

- **最终占位符清单（拍板口径）**：
  - 词表（大小写不敏感，整格 trim 后完全相等）：`无`、`暂无`、`空`、`n/a`、`na`、`null`、`--`；
  - 符号（仅限整格为**单个字符**）：`-`、`—`、`/`。
- **判定规则**：只把整格 `trim()` 后**完全等于**清单项的单元格当空值；**绝不做包含式匹配**；非字符串值（如数字 `0`）不参与判定原样保留。
- **刻意未纳入（拿不准 / 有真实语义，留待拍板）**：旧 `read-xlsx.py` 曾收的 `未定`、`待定`、`none`，以及旧符号集的 `–`、`－`、`~`、`～`、`\`、`|`；还有明显可能为有效值的 `否`、`0`、`A-1`、`-3` 等。清单宁可保守，不擅自扩大范围。
- **防误伤证据**（`scripts/test/test-import.js` [8] 与无头实测）：
  - 正向 18 个变体（`-`、`—`、`/`、`--`、`无`、`暂无`、`空`、`N/A`、`n/a`、`NA`、`na`、`null`、`NULL`、`  -  `、` n/a `、` NULL `、``、空白）→ 全部清空；
  - 反向 13 个真实内容/有效值：`无违纪记录`、`暂无既往病史`、`家庭无其他成员`、`否`、`0`、`A-1`、`-3`、`滨湖1栋634-03`、`-/`、`——`、`none`、`未定`、`待定` → **全部原样保留**；
  - 端到端：整列占位符归一为空并落库为空（不再出现名叫「-」的宿舍）；真实内容（`无违纪记录` / `暂无既往病史` / `暂无处分`）原样入库；
  - 铁律②：已有学生的真值（宿舍 `滨湖1栋-601`、家庭地址 `湖北省武汉市`）不被哨兵/空值覆盖；无头实测中 DEMO0001 的已有宿舍/联系电话保持不变；
  - 一致性：`scripts/test/read-xlsx.py:63-64` 同步同一份词表/符号，`:67` 改为严格等值判定，`:81` 的 `check_sentinel_parity()` 做 JS/Python 防漂移核对；自检 41 ✓ / 0 ✗（顺手修正 `parse_known_fields` 未含 `学号` 的陈旧自检项，`known.add("学号")` 在 `:145`）。

#### 4.1.2 同类型多表：策略、合并语义与提示文案

实现位置：`shared/workstation.html:11674`（`parseImportWorkbook` 逐表解析）、`:11701`（`processImportWorkbook` 工作簿分派）、`:10968`（`importSheetsCard` 确认页/完成页卡片）、`:11075`（`buildImportState` 写入 sheets/mergedSheets/rowSheets/renamedPairs）、`:11859`（`handleFile` 只做读文件）。

- **分派策略**（沿用 v2.5.2 三类互斥判据，不改变单表/成绩表/评选表既有行为）：
  1. 纯档案列最多的表当**档案表**（并列时成绩列少者优先）；
  2. 同类型（同为普通学生名单 `student` / 同为入党积极分子名册 `roster`）且不含成绩列的其余档案表 → **自动合并**：列名归一后取并集（同名别名只保留一列并记录 `renamedPairs`），逐表转归一记录按并集列对齐，逐行记录来源表名（`rowSheets`，报错行号显示「表名 第 N 行」）；同一学号跨表出现时交给既有 `doImport` / `doImportMerge` 铁律合并（**空值不覆盖、备注不覆盖**）；
  3. 评选列 ≥2 且 ≥ 纯档案列 → 评选表，落评选数据区；其余含成绩列 → 成绩表，落成绩层（判据、调用与旧版一致）；
  4. 其余工作表**不静默丢弃**，进入 `importState.sheets` 清单并标明 `imported:false` 与原因：空表 / 只有表头 →「没有可导入的数据行」；缺学号 →「缺少「学号」列，无法按学号导入/合并」；异类型 →「工作表类型不同（入党积极分子名册 / 普通学生名单），未自动合并」；
  5. 只有成绩表、无档案表时保留原兜底（首张有内容表当档案表并标注，其余表列为未导入）。
- **提示文案**（确认页与完成页共用同一份 `importSheetsCard`；单表不显示，老界面不变）：
  - 「本次读取到 N 张工作表」；
  - 合并时高亮：「已合并 N 张同类型表（表名1、表名2）」+「· 表名A X 行 + 表名B Y 行，共 Z 行 → 列名归一后按学号逐列合并（空值不覆盖、备注不覆盖）」；
  - 逐表清单：「表名：X 行 → 档案表 · 已合并导入 / 档案表 · 已导入 / 成绩表 · 已导入成绩层 / 评选表 · 已导入评选区 / 未导入（原因）」；
  - 未导入警示（红色）：「⚠ 有 N 张工作表未导入：表名（原因）；……」+「未导入的工作表没有写入任何数据；若需要导入，请单独核对后处理。」；
  - 结果对象同步带 `sheets` 与 `mergedSheets`（`doImport` `:12023-12024`、`doImportMerge` `:12189-12190`），测试与导出可核。

#### 4.1.3 新增 / 改写用例清单

`scripts/test/test-import.js`（CRLF；[1]–[6] 原样保留）：
- **[7] 重写**：废弃 `mergeRowInto` 静态断言与手工拼 `cols` 的合成场景；改为经 `parseSheet` 的真实形状表走 `doImport()` 的追加/新建两条路径，断言铁律①②③、`internalMerged=1`、新建批次不含表外列；新增 `skipCols` 两条路径同口径测试；静态断言改为 `filterSkippedCols` 只有 1 个定义且入口 2 处调用（1 定义 + 2 调用 ≥3）。
- **[8] 扩展**：哨兵常量精确匹配拍板清单；18 正向变体 / 13 反向保护 / `null` 与数字 `0`；两张虚构学生表的端到端清洗与落库；真实内容保留；铁律②已有真值不被覆盖。
- **[9] 重写**：沙盒加载内联 SheetJS 块后现造 workbook；场景 A 双同类型表（学生名单A 3 行 + 学生名单B 2 行，共 5 行；列并集 6 列、`住宿地址→宿舍`、`rowSheets`、`excelRowNo(3)=="学生名单B 第 2 行"`、确认/完成页含「已合并 2 张同类型表（学生名单A、学生名单B）」与逐表行数、同号学生合并后 4 人、B 表补值、备注保留 A 表、哨兵清空）；场景 B 4 张表（1 导入 + 3 未导入，核对原因/行数/确认及完成页警示、名册未同步、缺学号表学生未入库）；场景 C 单表不显示多表卡。
- **[10] 重写**：现行列名口径（`家庭电话`/`家长电话` 独立、`母亲电话→家庭电话`、`父亲电话→家长电话`、`床位→床位号`）；3 名虚构学生的家庭电话/家长电话/床位号落位；`dormParts` 优先读 `床位号` 并兼容旧键 `床位`。
- **结果**：`165 ✓ / 0 ✗`，exit 0。

`scripts/test/read-xlsx.py`：哨兵自检新增 `空`、`NA`、`null`、`-/`、`——`、`无违纪记录`、`暂无既往病史`、`家庭无其他成员` 等正反向用例；JS/Python 哨兵清单一致性核对通过；自检 41 ✓ / 0 ✗。

无头 Edge 实走（`.verify/verify-round4-import.mjs`，独立临时 profile、全程虚构数据）：**33 项检查全部通过**、控制台无报错；夹具 `.verify/r4-sentinel.xlsx` / `r4-multi-same.xlsx` / `r4-multi-unimported.xlsx`；截图 `r4-sentinel-confirm.png`、`r4-sentinel-result.png`、`r4-multi-same-confirm.png`、`r4-multi-same-result.png`、`r4-multi-unimported-confirm.png`、`r4-multi-unimported-result.png`（均在被 gitignore 的 `.verify/`）。

#### 4.1.4 15 项旧断言逐条对照（旧断言 → 现行口径 → 依据）

| # | 旧断言（原文要点） | 现行口径 / 改写后断言 | 依据（代码位置或文档） |
|---|---|---|---|
| 1 | [新建批次] 铁律③：班委没被改成副班长（合成 `cols` 缺 `班委`） | 真实导入中 `rows` 的键来自同一表头、是 `cols` 的子集；改用真实形状表断言追加/新建两条路径铁律①②③ + `skipCols` 统一过滤，不再手工拼不一致的 `cols` | `shared/workstation.html:11925`（`filterSkippedCols`）、`:11939`（`doImport`）、`:12076`（`doImportMerge`） |
| 2 | `★ mergeRowInto 只有一个定义 = 0，应为 1` | 现行代码无 `mergeRowInto` 函数；合并循环内联在 `doImport` 内部重复合并与 `doImportMerge` 两处，改为断言 `filterSkippedCols` 单一定义 + 入口两处调用 + 两路径行为一致 | `shared/workstation.html:11925`、`:11982`、`:12126` |
| 3 | `★ 铁律①的合并循环全仓库只写一处 = 2，应为 1` | 两段循环分别服务「新建批次内部重复」与「追加/覆盖合并」；不要求唯一实现，由两条路径的铁律行为断言守住（备注永不覆盖两处均有） | `shared/workstation.html:11982`、`:12126` |
| 4 | `doImport 的 CSV 内合并走 mergeRowInto` | 同上：该重构函数不存在；断言改为行为测试（新建批次同号两行合并为 1 条、备注取首行、空值不覆盖） | `shared/workstation.html:11939-12017`、`test-import.js` [7] |
| 5 | `doImportMerge 的合并走 mergeRowInto` | 同上：断言改为行为测试（追加模式同号两行合并、备注保原值、空值不覆盖） | `shared/workstation.html:12076-12157`、`test-import.js` [7] |
| 6 | `多表选表还没实现（sheetChoices 不存在）` | 交互已改为自动多表分派：同类型档案表自动合并并提示表名/行数；异类型/缺学号/空表显式列出表名、行数、原因；不再有手动选表步骤 | `shared/workstation.html:11674-11923`（`parseImportWorkbook` / `processImportWorkbook`）、`:10968-11025`（`importSheetsCard`）；`test-import.js` [9] |
| 7 | `家庭电话 → 归一到「家长电话」` | 现行 `家庭电话` 与 `家长电话` 是两个独立字段（各自单独落位）；别名只把 `母亲电话/母亲手机/监护人电话/家长联系方式/第二联系人电话` 归到家庭电话、`父亲电话/父亲手机` 归到家长电话 | `shared/workstation.html:6589-6615`（`FIELD_ALIASES`）；`test-import.js:491` 起 [10] |
| 8 | `床位号 → 归一到「床位」` | 现行方向相反：`床位 → 床位号`，规范字段为 `床位号`（学校学籍表 44 列口径） | `shared/workstation.html:6596`、`FIELD_GROUPS` 住宿组；`test-import.js` [10] |
| 9 | `原有叫法不受影响`（断言 `normalizeKey('床位') === '床位'`） | `normalizeKey('床位') === '床位号'`；`normalizeKey('床位号') === '床位号'` | `shared/workstation.html:6596`、`:6640-6668`（`normalizeKey`） |
| 10 | `★ 家长电话为空 → 用家庭电话补上（互补，不是丢弃）` | 不做跨字段互补：`家长电话` 为空保持为空，`家庭电话` 单独写入；两键并存，不丢值 | `shared/workstation.html:6589-6615` + `normalizeRow` `:6684`；`test-import.js` [10] 2026801 断言 |
| 11 | `★ 合并成一个内部字段，不会同时留两个键` | 现行保留 `家庭电话`、`家长电话` 两个键（2026803 两列都有时各自保留 `139-333` / `0273-333`） | `shared/workstation.html:6589-6615`；`test-import.js` [10] |
| 12 | `★ 床位为空 → 用床位号补上` | `床位` 与 `床位号` 同归一到 `床位号` 后按同行冲突「取非空」：2026801 的 `床位号=01`，不再存在 `床位` 键 | `shared/workstation.html:6596`、`:6684-6694`（`normalizeRow` 冲突取非空） |
| 13 | `★ 床位号为空 → 用床位` | 同上归一化：2026802 的 `床位=02床` 落入 `床位号=02床` | `shared/workstation.html:6596`、`:6684` |
| 14 | `两列都有 → 取靠前的`（旧版期待 `床位=03床`） | 两列归一到同一字段 `床位号` 后，先出现的非空值胜出：2026803 `床位号=03床`（值为 `04` 的规范列不覆盖已有非空） | `shared/workstation.html:6684-6694`；`test-import.js` [10] |
| 15 | `床位号 不再是独立字段`（旧版床位列在 `床位号`，期待 `床位号` 为空） | 现行相反：`床位号` 是规范字段，优先读取；`dormParts` 先读 `床位号`、缺失时回退旧键 `床位` 兼容历史数据 | `shared/workstation.html:9337-9340`（`dormParts`）、`:6573-6583`（`FIELD_GROUPS`）；`test-import.js` [10] `dormParts` 断言 |

### 4.2 本轮验证（提交前在仓库根复跑）

| 检查 | 结果 | 退出码 |
|---|---|---|
| `node scripts/sync/build-desktop.js` | 原型 2842.7 KB → 桌面 2913.1 KB，注入适配层与手机同步层 | 0 |
| `node scripts/test/check-syntax.js shared/workstation.html` | 8/8 script 块语法通过，按钮类名均有定义 | 0 |
| `node scripts/test/test-desktop.js apps/desktop/src/index.html` | 28/28 项通过 | 0 |
| `node scripts/test/test-award-filter.js shared/workstation.html` | 42 ✓ / 0 ✗，全部通过 | 0 |
| `node scripts/test/test-multisort.js shared/workstation.html` | 41 ✓ / 0 ✗，全部通过 | 0 |
| `node scripts/test/test-delete-backup.js shared/workstation.html` | 32 ✓ / 0 ✗，全部断言通过 | 0 |
| `node scripts/test/test-library.js shared/workstation.html` | 132 ✓ / 0 ✗，全部通过 | 0 |
| `node scripts/test/test-v196.js shared/workstation.html` | 315 ✓ / 0 ✗，全部通过 | 0 |
| `node scripts/test/test-week-calib.js shared/workstation.html` | 38 ✓ / 0 ✗（通过 38 / 失败 0） | 0 |
| `node scripts/test/test-import.js shared/workstation.html` | **165 ✓ / 0 ✗，全部通过**（第三轮基线 16 项失败） | 0 |
| `node scripts/test/sortcheck.mjs` | 22/22 通过 | 0 |
| `node .verify/verify-checkbox-scroll.mjs` | 26/26 通过（勾选不跳顶回归网，控制台无报错） | 0 |
| `python scripts/test/read-xlsx.py --selftest` | 41 ✓ / 0 ✗，全部通过（含哨兵清单 JS/Python 一致性） | 0 |
| `node .verify/verify-round4-import.mjs`（无头 Edge） | 33/33 通过（哨兵表 / 双表合并 / 含未导入表；6 张截图） | 0 |

无任何测试由通过转失败；上一轮的勾选修复与 5 项缺陷修复仍由 `test-v196.js`、勾选验证脚本与无头 Edge 用例守着。日志在 `.verify/testlogs-r4-final/`（被 gitignore，不进提交）。
### 4.3 重新打包与替换提醒

- 版本号按用户要求**仍为 2.8.4**，未递增。`release/` 下三件套于 2026-12-20 16:53 重新构建并替换：绿色版 9,756,672 字节、NSIS 安装程序 4,920,221 字节、单位部署 MSI 6,266,880 字节。
- ⚠️ **版本号未变 ⇒ 新旧安装包同名但内容不同**。已把旧包发给同事的，需要重新下载替换，否则对方手上的仍是修复前的版本。
- 产物**仍未签名**，Windows 首次运行可能触发 SmartScreen / 杀软提示；正式对外分发需代码签名证书。

### 4.4 提交与合并

- 本轮第三笔提交：`77de1fa1ec065e5ec9914d5bd2a0d6586ff6a359`（`fix(workstation): 清洗导入空值哨兵并合并同类型多表，import 测试转绿`），内容：`shared/workstation.html`、`scripts/test/test-import.js`、`scripts/test/read-xlsx.py`、本说明文件。
- 合并方式：主目录 `main` 由 `1b16d66` 快进合并到 `77de1fa`，并推送至 `origin/main`（未强推、未重写历史）。
- 说明补全：`77de1fa` 之后工作树追加一个仅修改本文件的文档补全提交（补齐 4.1.1–4.1.4 的哨兵清单、多表策略、新增用例与 15 项旧断言逐条对照，以及终检计数）；不改产品代码，未推送、未合并回主目录。

### 4.5 回退方法

```powershell
# 撤掉本轮（回到第三轮结束状态 1b16d66）
git reset --hard 1b16d66df7d579ebff050c0c333dc19b62d367ce
node scripts/sync/build-desktop.js
# 若已推送且要保留历史，改用：git revert <第三笔 hash>
```

---

## 第三轮：测试清理、导入向导评估与两笔本地提交

> 说明：下方第一、二轮章节保留当时原文；其中「未提交 / 待拍板」事项已在本轮收口——第一笔 `9c25b98` 已提交产品修复与 2.8.4 版本；本轮完成第二笔测试清理提交。

### 3.1 两笔提交记录（均只在本地，未 push、未建 PR、未合并回主目录）

| 顺序 | 提交 | 信息 | 内容 |
|---|---|---|---|
| 第一笔 | `9c25b98e7c4b1aeb9ca6e65327caea4551ae3694` | `fix(workstation): 修复勾选跳顶并替换为虚构演示数据，版本升至 2.8.4` | 19 个文件：`shared/workstation.html`（第二轮 5 项修复 + 演示数据替换为虚构「示例学生001…」）、版本号 2.8.4 相关文件、三份测试脚本的沙盒桩小修、`CHANGELOG-本次优化.md`（第一、二轮记录）等 |
| 第二笔 | 本文件所在提交，`git log -1 --format=%H -- CHANGELOG-本次优化.md` 可查 | `test(scripts): 清理并重写三份过时回归测试并记录导入向导评估（v2.8.4）` | `scripts/test/test-library.js`、`scripts/test/test-week-calib.js`、`scripts/test/test-v196.js`、`CHANGELOG-本次优化.md`；不改产品、不改版本号 |

- 版本号锁定 **`2.8.4`**，未重新打包；`apps/desktop/src/index.html` 是 gitignore 的生成物（本地已由原型重新生成并含 v2.8.4，不入库）。
- 三份测试脚本为 CRLF；本文件为 LF。
- 新增测试导入的演示数据全部为虚构（示例学生001、测试甲/乙/丙/丁、DEMO0001、TEST9001 等），不含任何真实师生信息。

### 3.2 三份过时测试清理清单（第二笔提交）

| 文件 | 接手时 | 清理后 | 改法 |
|---|---|---|---|
| `scripts/test/test-week-calib.js` | 未抓到 `weekMonday, todayStrOf, weekAnchor, calibrateWeek, clearWeekCalibration, ensureSemesterObj`（exit 2） | **38 通过 / 0 失败** | 整文件重写为轻量 vm harness |
| `scripts/test/test-library.js` | 103 ✓ / 3 ✗，随后 TypeError 崩溃（exit 1） | **全部通过 ✅** | 保留其余用例，改写 5 处过时段落 + 1 处隐私改名 |
| `scripts/test/test-v196.js` | 162 ✓ / 74 ✗，随后 TypeError 崩溃（exit 1） | **315 ✓ / 0 ✗** | 保留 [1]–[13]，删除 [14]–[33]，按现行功能重写为 [14]–[22] |

#### 3.2.1 `test-week-calib.js`：整文件重写
- 旧文件依赖的 6 个函数（`weekMonday`、`todayStrOf`、`weekAnchor`、`calibrateWeek`、`clearWeekCalibration`、`ensureSemesterObj`）已从现行代码移除；现行周次模型用 `semesterWeek`、`syncFirstWeekStart`、`openWeekCalibrate` / `saveWeekCalib`、`calWeekRange`、`renderTopbarWeek`，且默认**周日**为每周第一天。旧断言整体作废。
- 新覆盖（5 组，38 条）：
  1. 基础推算：默认周日起始、周一开学对齐、`semesterWeek` 跨学期/假期边界；
  2. 选定第 1 周开始日期：`syncFirstWeekStart` 自动对齐到那一周周日；
  3. 校准周次：`openWeekCalibrate` / `saveWeekCalib` 由「今天是第 N 周」反推开学日，非法回落；
  4. 校历页周次区间 `calWeekRange`；
  5. 顶栏周次徽章 `renderTopbarWeek`：只显示日期 + 第 N 周，不显示学期名。

#### 3.2.2 `test-library.js`：5 处过时段落改写 + 隐私改名
1. 周次徽章：旧断言要求 `wk-sem` 标记 → 改为断言只显示日期 + 第 N 周，且不含学期名与 `wk-sem`（v2.1.2 口径）。
2. 引导第 ④ 步：旧按钮 `openGradeImport()` → 改为断言统一入口 `openImport(`、文案「现在导入成绩单」「成绩表也走这个入口」。
3. 自动弹引导：旧断言要求进入应用自动弹 → 改为断言 `enterApp` 不调用 `openOnboarding`（v2.1.1 起入口常驻侧栏 / 个人中心）。
4. `[6.95]` 宿舍查寝：旧 A4 横版 8 项打分 → 按 v2.6.2 学校统一格式重写（A4 竖版 11 列：学校统一 10 列 + 宿舍成员列；标题/满分 100/检查人/学院；自然序；姓名不可断开标签；`doDormCheckExport`、浏览器 blob 导出、桌面落盘链路）。
5. `[6.97]` 演示房间数：旧断言 15–40 间 → 改为 260 人编成 80 间（每间 2–4 人），保留编组、室友、床位校验。
6. 隐私：把测试里的真实感姓名「吴章凡」全部换成「张老师」；新增的 4 名虚拟舍友用「测试甲/乙/丙/丁」。

#### 3.2.3 `test-v196.js`：删除 [14]–[33]，按现行功能重写为 [14]–[22]
保留原 [1]–[6]、[8]、[9]、[11]–[13]；[7] 更新为现行「数据管理收敛 & 快照清理」；[10] 更新为 15 个预置关注标签与军训备注口径。

**旧 [14]–[33] 逐条去向**（删除原因是这些用例断言的函数、DOM 或字段模型在 v2.8.x 已不存在/已改口径）：

| 旧章节 | 旧断言内容 | 处置与现覆盖 |
|---|---|---|
| [14] | 总览渲染入口唯一（源码里 `renderDashboard` 只定义一次） | 删除；现保留两处定义但行为唯一，由新 [16] 总览仪表盘行为断言覆盖 |
| [15] | 详情页字段分组（旧 32 列模板的新列） | 重写进新 [14] 字段分组与别名（v2.8.0：8 组、44 列口径、别名方向、前缀还原、冲突取非空、科学计数法学号还原、`KNOWN_FIELDS`） |
| [16] | 新列可用于筛选与列表列 | 重写进新 [15] 筛选池 12 项 / 预设 10 项 / 旧预设未登记 / 无成绩置灰与 `gotoList` 安全网 / 侧栏 disabled / 列可用性与默认列 |
| [17] | 新增看板预设（xjabnormal、nodorm、earlygrad、followdue 等） | 删除；这些预设与自选入口已移除，总览卡片由新 [16] 的当前 9 类卡片与名单筛选覆盖 |
| [18] | 交互动画（减少动效 / 入场只播一次 / 不拖尾） | 重写进新 [17]：`--delay:0ms/45ms`、reduced-motion、`.dash` 1180 断点、`chartWidth` 同口径 |
| [19] | 总览卡片空转合并 / 6→4 指标卡 | 删除；现总览固定 6 张指标卡（含无成绩提示）由新 [16] 覆盖 |
| [20] | 卡片尺寸 `spanFor` | 删除；函数已不存在，响应式与卡片尺寸由新 [17] 覆盖 |
| [21] | 多端断点（≤1180 两列） | 改写进新 [17] |
| [22][23] | 旧看板卡（学籍异常 / 户口性质 / 宿舍楼分布 / 学制毕业 / 管理老师） | 删除；看板卡由新 [16] 总览仪表盘覆盖 |
| [24] | 侧栏关注视图可自选（`togglePresetVisible` / `hiddenPresets`） | 删除；现为固定展示 + 无数据置灰，由新 [15] 侧栏 disabled 断言覆盖 |
| [25] | 列设置勾选不跳回首行 | 重写进新 [18] 列设置就地更新 + 新 [20] 列表勾选就地刷新 / 焦点滚动恢复 |
| [26] | 详情页编辑 dirty 守门 + 离开前确认 | 重写进新 [19] 草稿隔离 / 关闭丢弃 / 保存落库 / 改学号确认并搬成绩（现 `closeModal` 直接清草稿） |
| [27] | 弹窗键盘可用性 `modalKeydown` / `initModalKeyboard` | 重写进新 [22] 独立无障碍脚本块：MutationObserver、dialog/alertdialog/aria-modal、Esc+Tab 焦点陷阱、快捷键、搜索局部更新 |
| [28] | 批量操作：打标签 + 导出所选 | 删除；现批量条只有取消勾选 / 删除所选，无批量打标签和导出所选，由新 [20] 覆盖 |
| [29] | 搜索防抖 + `runPendingDashSearch` 等 | 删除；现为 `dashSearch` / `quickSearch` 局部更新，由新 [16] 与 [22] 覆盖 |
| [30] | 保存后「撤销这次修改」 | 删除；详情保存本无撤销，删除/批删/删批次/评选撤销由 `test-delete-backup.js` 覆盖 |
| [31] | 指标卡一致性 + `jumpByClass` / `jumpByScore` / `jumpToLowGpa` / `showAllCols` | 删除；函数不存在，指标卡与列设置由新 [16][18] 覆盖 |
| [32][33] | 跟进记录解析/追加/删除/到期判定 + 到期提醒 | 删除；相关函数、预设、侧栏入口均已移除 |

**新 [14]–[22] 覆盖内容**：
- [14] 字段分组与别名（v2.8.0）：8 组、新列归组、别名方向、前缀还原、冲突取非空、科学计数法学号还原、`KNOWN_FIELDS`。
- [15] 筛选池 12 项 / 预设 10 项 / 旧预设未登记 / 无成绩置灰与 `gotoList` 安全网 / 侧栏 disabled / 列可用性与默认列。
- [16] 总览仪表盘：6 张指标卡、无成绩提示与 `—`、当前 9 类卡片、军训需关注、`dashSearch` 局部刷新不整页重建、有成绩样本数、学业预警名单。
- [17] 动效与多端断点：`--delay:0ms/45ms`、reduced-motion、`.dash` 1180 断点、`chartWidth` 同口径。
- [18] 列设置勾选就地更新 + 字段设置就地切换：`colToggle` 不重绘弹窗、`saveColSettings`、`resetCols`、`fsToggle`。
- [19] 详情编辑：草稿隔离、关闭丢弃、保存落库、改学号确认并搬成绩。
- [20] 列表勾选就地刷新 & 焦点/滚动恢复：`refreshListSelectionUI` 不调 `renderMain`、`toggleSelOne` / `toggleSelAll` / `clearSel`、`_focusNoScroll`（preventScroll）、`_findFocusTarget`、`_restorePos` 600→100 比例还原。
- [21] v2.8.4 五项修复回归：主题预载顺序 + 独立沙盒行为、`openImport(hint)`、`toggleImportCol` 只更新 `importFieldSummary`、成绩/评选列随勾选统一过滤、`lsSet` 失败返回 false + 内存镜像 + toast、`semester.firstDay` 5 保真与非法回落 0。
- [22] 无障碍独立脚本块：MutationObserver、dialog/alertdialog/aria-modal、Esc+Tab 焦点陷阱、`NAV_HOTKEYS` 8 项、Ctrl+F / Ctrl+K、Esc 清搜索；当前搜索匹配与 `quickSearch` 局部更新。

### 3.3 全量回归测试结果（清理后，均在仓库根执行）

| 命令 | 结果 | 退出码 | 基线对照 |
|---|---|---|---|
| `node scripts/test/check-syntax.js shared/workstation.html` | 8/8 script 块语法通过，按钮类名均有定义 | 0 | 通过 |
| `node scripts/test/test-desktop.js apps/desktop/src/index.html` | 28/28 项通过 | 0 | 通过 |
| `node scripts/test/test-award-filter.js shared/workstation.html` | 全部通过 | 0 | 通过 |
| `node scripts/test/test-multisort.js shared/workstation.html` | 全部通过（多级排序） | 0 | 通过 |
| `node scripts/test/test-delete-backup.js shared/workstation.html` | 全部断言通过 | 0 | 通过 |
| `node scripts/test/test-library.js shared/workstation.html` | 全部通过 ✅ | 0 | 3 ✗ 后 TypeError 崩溃 |
| `node scripts/test/test-v196.js shared/workstation.html` | 315 ✓ / 0 ✗，全部通过 ✅ | 0 | 162 ✓ / 74 ✗ 后 TypeError 崩溃 |
| `node scripts/test/test-week-calib.js shared/workstation.html` | 通过 38 / 失败 0 | 0 | 未抓到函数，exit 2 |
| `node scripts/test/sortcheck.mjs` | 22/22 通过 | 0 | 通过 |
| `node scripts/test/test-import.js shared/workstation.html` | 共 16 项失败（未修，仅分析） | 1 | 同为 16 项失败，无新增 |

- 清理后没有脚本从通过转为失败；基线日志在 `.verify/testlogs-final/`，清理后日志在 `.verify/testlogs-cleaned/`（两者均被 `.gitignore` 忽略）。

### 3.4 导入向导：辅导员视角用途与无头 Edge 实走

#### 3.4.1 它能帮辅导员干什么（大白话版）
统一入口：列表页右上角「**+ 导入数据**」（导入指引 / 设置页也有入口）。学校系统导出的表格不用预处理，拖进去就行：
1. **选文件**：支持 `.xlsx / .xls / .csv`（含 Excel 97-2003 旧格式）；表头不在第 1 行也能自动找到表头行。
2. **确认导入**：
   - 各系统五花八门的列名自动归一（如 住宿地址→宿舍、手机号→联系电话、床位→床位号、班干部→班委），不认识的列原样保留；
   - 一个工作簿里多张表会自动分流：档案表 → 学生名册；成绩表 → 成绩层（按学号挂接，不污染档案）；评选表 → 评选数据区；
   - 每一列右侧有「导入」勾选框，**不想导入的列（如涉敏电话、杂项列）取消勾选即可**，本机已有数据不受影响；
   - 下方提前显示「本次将导入 X / Y 个字段」「匹配更新多少人 / 新增多少人」和合并规则。
3. **完成**：结果页给四项数字（新增学生 / 更新学生 / 异常行（学号为空，附原表行号）/ 本次未覆盖（仍保留）），并列出列名归一映射、新字段、全空列、自动合并的重复行。

三种导入方式：
- **新增 / 合并**（日常默认）：重复导入按学号合并；四条铁律——已有备注永不覆盖、空值不覆盖已有内容、本次表里没出现的列原样保留、新表没出现的学生不会被删除（只提示「本次未覆盖」）。
- **覆盖当前批次**：整批替换，删前自动导出 CSV 备份，辅导员备注按学号搬回；匹配不上的备注会点名列出。
- **新建批次**：另起一份与现有数据并存，导入后自动切换，原批次不受影响。

#### 3.4.2 无头 Edge 实走记录（`.verify/verify-import-wizard.mjs`）
用本机 Edge headless（CDP）打开 `apps/desktop/src/index.html`（独立临时 profile，初始 260 名演示学生），真实鼠标点击入口与按钮，上传虚构 CSV `.verify/import-demo-roster.csv`（6 行 × 17 列：DEMO0001–DEMO0004 为已有学生，TEST9001/9002 为新增；含别名列 住宿地址/手机号/床位/班干部、新字段 入学行李号、全空列 专业实习单位）。**11 项检查全部通过**：
- 点击顶部「+ 导入数据」→ 第 1 步（选择文件、三种导入方式、合并规则）；
- 上传后进入第 2 步：6 行 / 17 字段；表头归一 `住宿地址→宿舍`、`手机号→联系电话`、`床位→床位号`、`班干部→班委`；`专业实习单位` 标为「本列全空」；
- 取消勾选 `家庭电话` 与 `入学行李号` → 小结变为「本次将导入 15 / 17 个字段（已排除：家庭电话、入学行李号）」；
- 点「确认导入」→ 第 3 步：新增 2 人、更新 4 人、异常行 0、本次未覆盖 256（文案明确「数据库里没有删除」）；
- 落库核对：总人数 260 → 262；DEMO0001 的 `宿舍=中原1号楼`、`联系电话=13000000001`、`床位号=1号床`、`班委=班长` 均已写入；被取消勾选的 `家庭电话` 保持原值不变、`入学行李号` 未写入；TEST9001「测试甲」已新增；
- 点「完成」关闭弹窗回到列表（后台人数 262，无弹窗残留）。

截图（均在 `.verify/`，被 gitignore，不进提交）：
- `import-wizard-step1.png`：导入向导第 1 步（选文件 + 导入方式 + 合并规则）；
- `import-wizard-step2.png`：第 2 步表头识别结果（主键/保留/新字段 + 导入勾选）；
- `import-wizard-step2-unchecked.png`：取消勾选「家庭电话」「入学行李号」后，小结变为 15 / 17 并点名排除项（可见第 14–17 行）；
- `import-wizard-step3.png`：第 3 步完成页（新增 2 / 更新 4 / 异常 0 / 未覆盖 256 + 列名归一 / 新字段 / 全空列说明）；
- `import-wizard-after-list.png`：点完成后回到列表。

#### 3.4.3 走查附带观察（不计入 16 项失败）
- 完成页的「识别到 4 个新字段：学号、学院、入学行李号、专业实习单位 —— 已原样入库」有两处措辞偏松：一是 `学号` 与 `学院` 不在 `KNOWN_FIELDS`（字段分组用的是「院系」，`学号` 本就不在分组），被算成「新字段」；二是已取消勾选的 `入学行李号` 和全空列 `专业实习单位` 也列在「已原样入库」提示中（实际按勾选过滤，未写入）。属低优先级文案整理。
- 另：`学院` 目前没有别名归一到「院系」，若学校表格两种叫法混用，会在详情页「其他信息」另起一列；建议后续确认口径。

### 3.5 `test-import.js` 保留的 16 项失败：逐条分类、影响与价值分档

先给结论：**16 项中，真实功能缺口 1 项（[8] 空值哨兵）；其余 15 项为旧断言或合成场景（[7] 5 项、[9] 1 项、[10] 9 项）**。本轮不修改 `test-import.js`、不改产品；16 项失败与接手基线完全一致，未新增。

#### 3.5.1 逐条分类表

| # | 失败断言（原文） | 分类 | 用户影响 / 说明 |
|---|---|---|---|
| 1 | `[新建批次] 铁律③：不在本次列清单里的列不动（班委没被改成副班长）` | 旧断言（合成场景） | 测试手工把 `班委` 放进 `rows`，但 `cols` 不含它；真实导入的 rows 键来自同一表头（子集于 cols），正常路径不会出现。用户无感；可顺手让 new 分支也按 cols 过滤作低优先加固 |
| 2 | `★ mergeRowInto 只有一个定义 = 0，应为 1` | 旧断言（内部重构契约） | 现行代码没有 `mergeRowInto` 函数；合并逻辑仍内联在 `doImport` 与 `doImportMerge` 两处 |
| 3 | `★ 铁律①的合并循环全仓库只写一处 = 2，应为 1` | 旧断言（内部实现契约） | 现状确实有两处合并循环（new 与 append）；行为正确性由前三条铁律的行为断言保障，不影响用户 |
| 4 | `doImport 的 CSV 内合并走 mergeRowInto` | 旧断言 | `mergeRowInto` 不存在，属未发生的重构方案 |
| 5 | `doImportMerge 的合并走 mergeRowInto` | 旧断言 | 同上 |
| 6 | `sentinelToEmpty 还没实现 —— 后续哨兵断言无法进行` | **真实功能缺口** | 见下方说明：`-`、`—`、`--`、`/`、`无`、`暂无`、`N/A` 等占位符会原样入库 |
| 7 | `多表选表还没实现（sheetChoices 不存在）—— 后续断言无法进行` | 旧断言（交互已改）+ 实测边界风险 | 现为自动多表分流，常规「学生信息 + 成绩 + 评选」工作簿无需选表。**但**同类型多表（如两张名单表）只取档案列最多的一张，其余静默忽略（见 3.5.3） |
| 8 | `家庭电话 → 归一到「家长电话」` | 旧断言（v2.8.0 口径变更） | 现行 `家庭电话` 与 `家长电话` 是两个独立字段 |
| 9 | `床位号 → 归一到「床位」` | 旧断言（v2.8.0 口径变更） | 现行方向相反：`床位 → 床位号` |
| 10 | `原有叫法不受影响`（期待 `床位`） | 旧断言 | 现行规范字段就是 `床位号` |
| 11 | `★ 家长电话为空 → 用家庭电话补上（互补，不是丢弃）` | 旧断言 | 现行不做跨字段互补，两个字段各自保留，详情页同时展示，不会丢值 |
| 12 | `★ 合并成一个内部字段，不会同时留两个键` | 旧断言 | 现行就是保留 `家庭电话`、`家长电话` 两个键 |
| 13 | `★ 床位为空 → 用床位号补上` | 旧断言 | 现行统一为 `床位号`，不保留 `床位` 键 |
| 14 | `★ 床位号为空 → 用床位` | 旧断言 | `床位` 已别名归一到 `床位号`，读 `床位` 当然为空 |
| 15 | `两列都有 → 取靠前的`（床位） | 旧断言 | 值落在规范字段 `床位号`，`床位` 不再是独立字段 |
| 16 | `床位号 不再是独立字段`（实际有值 `01`） | 旧断言 | 与现行相反：`床位号` 现在是规范字段（学校学籍表 44 列口径） |

**关于 [8] 空值哨兵的准确影响**：
- 现行 `normalizeRow` 只把 `null` / `''` 当空值；学工系统导出里常用 `-` 表示「不住校 / 没有」（如住宿地址），这类占位符会被当成真值写进学生档案。
- 宿舍看板已有 `dormAssigned` 兜底（无数字的宿舍地址不进房间表，不会生成「-」假房间）；但列表、详情、导出、筛选仍会显示 `-` 这类「看着有值、其实是占位符」的脏值，统计「有电话/有家长联系方式」等也可能被误导。
- 修复成本低：在归一化层加哨兵清洗（`-`、`—`、`--`、`/`、`无`、`暂无`、`N/A`、空串 → 空），无需改数据结构。

**关于 [10] 的口径提醒**：现行字段模型按 v2.8.0 的学校学籍表 44 列口径：`床位 → 床位号`，`家庭电话`/`家长电话` 分立（母亲电话/母亲手机/监护人电话/家长联系方式/第二联系人电话 → 家庭电话；父亲电话/父亲手机 → 家长电话），同行多别名冲突取先出现的非空值。如果吴老师手上的表格确实需要「家长电话为空时拿家庭电话兜底」或相反的合并口径，那是一个新的需求确认，不应按旧测试回退。

#### 3.5.2 价值分档与先做推荐
- **高价值（先确认，命中即优先修）**：[9] 的同类型多表边界——不修可能静默漏学生（详见 3.5.3）。先确认实际表格里有没有「一个工作簿多张同类型表」。
- **中价值（建议先做，风险最低）**：[8] 空值哨兵清洗——唯一直接属于 16 项失败的真实缺口，改动小、无数据结构变化，能明显改善列表/详情/导出的数据干净度。
- **低价值（收紧测试与文案，不改产品逻辑）**：
  - 清理 `test-import.js` 的 15 项旧断言：把 [7] 改为经由 `doImport()` 的真实形状数据（或删除合成 `cols` 缺列场景与 `mergeRowInto` 静态断言）、[9] 改为覆盖自动多表分流（另补同类型多表提示的用例，若决定修）、[10] 改为现行「家庭电话/家长电话分立、床位→床位号」口径；
  - 顺手整理完成页「新字段」提示：不要把 `学号`、`学院`、已取消勾选或全空的列列进「已原样入库」；同时确认 `学院` 是否要别名归一到 `院系`。
- **推荐执行顺序**：① 先做 `[8]` 哨兵清洗（确定性最高、最省事）→ ② 确认并处理 `[9]` 同类型多表边界（提示/手动选表/按类型合并，三选一）→ ③ 改 `test-import.js` 的 15 项旧断言让测试转绿，避免长期红灯失去回归价值 → ④ 结果页文案与 `学院` 口径整理。

#### 3.5.3 [9] 边界的实测证据（`.verify/verify-import-multi.mjs`）
构造双档案工作表 `.verify/import-demo-multi.xlsx`：`学生名单A`（17 列，MULTI001–MULTI003）与 `学生名单B`（6 列，MULTI004–MULTI005），用无头 Edge 从真实导入入口上传。结果：第 2 步只显示「已识别 3 行数据 · 17 个字段」，名单B 的 2 名学生不出现在确认页，也没有任何提示。原因在 `handleFile`：按纯档案列数排序后只把第一名当作 `profileSheet`，其余表只能走评选或成绩通道（`applyAwardRows` / `applyGradeRows`），第二张档案型表就无处可去。

### 3.6 本轮未做与需要拍板的事项

**本轮未做**：未修改 `scripts/test/test-import.js`；未改任何产品逻辑与 `shared/workstation.html`；版本号保持 2.8.4，未构建/打包；未 push、未建 PR、未合并回主目录；未触碰 `identifier` 与桌面壳启动逻辑；未接触任何真实学生数据。

**需要吴老师拍板**：
1. `[8]` 空值哨兵清洗是否下一轮先做？（推荐：做）
2. 实际 Excel 里有没有「一个工作簿多张同类型表」？若有，`[9]` 边界希望怎么处理：给出未导入提示 / 手动选表 / 自动按类型合并？
3. `test-import.js` 的 15 项旧断言是否顺手按现行口径改写，让全量测试转绿？（推荐：改；不为旧断言回退产品）
4. `家庭电话` / `家长电话` 分立、`床位 → 床位号` 的现行口径是否符合学校表格要求？若需要互补合并，另立需求。
5. 两笔本地提交是否推送 / 合并回主目录？（本轮未做，等指示）

### 3.7 回退方法（本轮两笔提交）

当前分支 `feat/auto-20261220-3e012254`，两笔提交均未推送。
```powershell
# 只撤掉第二笔（测试清理 + 本说明），保留第一笔产品修复：
git reset --hard 9c25b98e7c4b1aeb9ca6e65327caea4551ae3694
# 若已推送且想保留历史，改用：git revert <第二笔 hash>

# 两笔一起回退到接手前基线（会丢弃两笔提交与全部改动，不触碰本机学生数据）：
git reset --hard 65dc76a
node scripts/sync/build-desktop.js   # 重新生成被 gitignore 的本地桌面前端
```
- 只回退三份测试而不动提交历史：`git restore --source=65dc76a -- scripts/test/test-library.js scripts/test/test-v196.js scripts/test/test-week-calib.js`。
- 回退后 `apps/desktop/src/index.html` 需重新运行 `node scripts/sync/build-desktop.js` 对齐原型版本号；`.verify/` 下的日志、截图与临时脚本本来就不入库，不影响回退。

---

## 第二轮优化（上一轮，已随第一笔提交入库）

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

## 第一轮体检与修复（首轮，已随第一笔提交入库）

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
