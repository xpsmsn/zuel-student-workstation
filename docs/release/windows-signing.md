# Windows 代码签名

## 现状（v2.8.5，2026-12-20）

v2.8.5 的三个包（绿色版 exe / 安装程序 exe / 单位部署 msi）**都没有数字签名**：

```powershell
Get-AuthenticodeSignature 'release\ZUEL 辅导员工作台-v2.8.5-*.exe','release\ZUEL 辅导员工作台-v2.8.5-*.msi'
# → Status: NotSigned
```

本机核查结论（2026-12-20）：

- `Cert:\CurrentUser\My` 只有一张 `CN=localhost` 的服务器身份验证证书（EKU 1.3.6.1.5.5.7.3.1），没有代码签名证书；
- `Cert:\LocalMachine\My` 为空；
- 因此 v2.8.5 按实际状态标注为「未签名」，**没有伪造签名，也没有用自签名证书冒充正式签名**。

后果：老师在新机器上双击会被 SmartScreen 拦（「Windows 已保护你的电脑」），
火绒 / 360 / Defender 也会按「未知发布者 + 无信誉」提示危险。

> 启动期「枚举全机进程 + 隐藏窗口拉 PowerShell + 强杀进程」那一半已经在 v2.8.3 去掉 ——
> 那是行为特征触发的拦截。签名解决的是另一半：**身份与信誉**。

## 签名准备件（v2.8.5 已就绪）

- 脚本：`scripts/pack/sign-release.ps1`
- 只签 `release/` 下与 `tauri.conf.json` 版本号一致（当前 `v2.8.5`）的 exe / msi，不会误签历史版本。
- 证书来源（**口令只从环境变量读取，不写进仓库、不打印、不回显**）：

| 环境变量 | 用途 |
|---|---|
| `SIGN_CERT_THUMBPRINT` | 使用已导入本机「个人」证书库（`Cert:\CurrentUser\My`）的证书指纹；**正式 OV/EV 证书推荐用法**，口令不经过脚本 |
| `SIGN_CERT_PFX` | 含私钥的 PFX 文件路径；设置后还需设置口令 |
| `SIGN_CERT_PASSWORD` | PFX 口令（仅使用 `SIGN_CERT_PFX` 时必填） |
| `SIGN_TIMESTAMP_URL` | RFC3161 时间戳服务；不设时默认 `http://timestamp.digicert.com` |

- **缺证书 / 缺口令会明确报错并退出码 1**，不再静默跳过。
- 使用 PFX 时：脚本先临时导入当前用户证书库，再用 `/sha1` 指纹调用 `signtool.exe`
  （`/fd sha256`、`/tr <RFC3161>`、`/td sha256`），签名结束后删除临时导入的证书；口令不会出现在进程命令行。
- 证书校验：签名前检查是否带私钥、EKU 是否包含代码签名用途（`1.3.6.1.5.5.7.3.3`）。

## 证书获取路径对比

| 方案 | 费用量级 | SmartScreen / 信誉 | 私钥与用法 | 适用 |
|---|---|---|---|---|
| **OV 代码签名证书** | 约 ¥1,500–4,000 / 年（随 CA 与年限浮动，以实际报价为准） | 需要靠下载量随时间累积信誉，初期仍可能被提示 | 通常为硬件令牌 / USB Key 或可导入的证书库；用证书库指纹签名 | 学校 / 个人正式对外分发，较常见的稳妥方案 |
| **EV 代码签名证书** | 约 ¥3,000–8,000 / 年（以实际报价为准） | 通常能较快获得 SmartScreen 信誉 | 一般要求硬件令牌，私钥不易导出 | 希望尽快消除首次提示、预算充足时 |
| **Azure Trusted Signing** | 按微软订阅计费（以 Azure 官方页面 / 报价为准，待核实） | 由微软受信 CA 签名，信誉按微软规则 | 签名在云端完成，私钥由微软托管；需通过微软身份 / 组织验证 | 能接受联网签名、并符合微软申请条件的组织 |
| **自签名开发证书（内部试用）** | 免费 | **不能消除外部 SmartScreen / 杀软提示** | 证书只在本机生成；只有把证书导入「受信任的根证书颁发机构 + 受信任的发布者」的机器才认它 | 内部脚本联调、验证签名流程；**绝不能冒充正式签名分发** |

价格随 CA、年限与活动浮动，以上为量级参考；申请前以 CA / 微软官方口径核实最新政策与价格。

## 拿到正式证书后怎么做

1. **把证书放进当前用户证书库**（`certmgr.msc` → 个人 → 证书），或保留好含私钥的 PFX
   （建议放在仓库外，例如 `D:\cert\zuel-codesign.pfx`）。
2. **设置环境变量**（推荐证书库指纹方式；口令不要写进命令历史 / 仓库）：
   ```powershell
   $env:SIGN_CERT_THUMBPRINT = '证书指纹'
   $env:SIGN_TIMESTAMP_URL   = 'http://timestamp.digicert.com'

   # 或者使用 PFX：
   # $env:SIGN_CERT_PFX      = 'D:\cert\zuel-codesign.pfx'
   # $env:SIGN_CERT_PASSWORD = '<PFX 口令>'   # 只在当前终端会话输入，不要写进脚本 / 仓库
   ```
3. **打包并签名**：
   ```powershell
   python scripts/pack/pack-release.py      # 先把 2.8.5 三件套整理到 release/
   pwsh scripts/pack/sign-release.ps1       # 拿到证书后的那一条命令
   ```
4. **验证**：
   ```powershell
   Get-AuthenticodeSignature 'release\ZUEL 辅导员工作台-v2.8.5-*.exe','release\ZUEL 辅导员工作台-v2.8.5-*.msi' |
     Format-List Path, Status, SignerCertificate, TimeStamperCertificate
   ```
   正式受信证书应为 `Status : Valid`；签名人证书主体应为学校或你本人 / 公司；`TimeStamperCertificate` 应有值。

## 自签名开发证书（仅内部试用）

需要验证签名脚本流程、或给**内部测试机**试装时可以生成自签名开发证书。它只在主动信任它的机器上生效：

```powershell
# 只用于内部试用；主体标明 NOT FOR RELEASE
$pwd = Read-Host -AsSecureString '为 PFX 设置口令'
$cert = New-SelfSignedCertificate -Type CodeSigningCert `
  -Subject 'CN=ZUEL Workstation Dev Self-Signed (NOT FOR RELEASE)' `
  -CertStoreLocation 'Cert:\CurrentUser\My' `
  -NotAfter (Get-Date).AddYears(1)
New-Item -ItemType Directory -Force -Path '.verify\dev-signing' | Out-Null
Export-PfxCertificate -Cert $cert -FilePath '.verify\dev-signing\zuel-dev-codesign.pfx' -Password $pwd
$cert.Thumbprint
```

- 在**内部测试机**上，需要把该证书（公钥）导入「受信任的根证书颁发机构」与「受信任的发布者」，签名才显示有效；
  未导入的机器会显示未知发布者 / 不受信任。
- 自签名证书**无法消除外部机器上的 SmartScreen / 杀软提示**，也不能作为正式分发的签名。
- `New-SelfSignedCertificate` 与 PFX 必须放在仓库外 / 被 `.gitignore` 忽略的目录（`.verify/` 已忽略），
  不要提交证书与口令。

## 注意事项

- **必须加时间戳**：不加时间戳的签名在证书过期后立即失效，老师会重新被拦。脚本默认使用
  `http://timestamp.digicert.com`（RFC3161），可用 `SIGN_TIMESTAMP_URL` 换成可达的 RFC3161 服务。
- **不要手改 `release/` 里的文件名再签**：脚本按 `tauri.conf.json` 的当前版本筛选文件；
  先跑 `pack-release.py` 再跑签名脚本即可。
- **Tauri 2 支持签名挂钩**：当前 CLI 的配置 schema 支持 `bundle.windows.signCommand`
  （自定义签名命令，参数里的 `%1` 会被替换为待签二进制路径）以及 WiX / NSIS 的证书指纹配置。
  **当前仓库刻意不配置**——没有证书时配置签名会让 `tauri build` 直接失败；拿到正式证书后，
  若想「构建时自动签名」，可在 `tauri.conf.json` 的 `bundle.windows` 下接入 `signCommand`，
  例如调用本脚本或 signtool。
- 签名只管 Windows 包；macOS 走 notarize，iOS / 鸿蒙各有自己的签名体系。
