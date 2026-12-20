# Windows 代码签名

## 现状（2026-12-20，v2.8.5 第六轮）

v2.8.5 的三个 Windows 包（绿色版 exe / 安装程序 exe / 单位部署 msi）**已使用中南财经政法大学内部根 CA
签发的代码签名证书签名**（文件名与之前未签名的 2.8.5 相同，内容不同，需要重新分发替换）：

```powershell
Get-AuthenticodeSignature 'release\ZUEL 辅导员工作台-v2.8.5-*.exe','release\ZUEL 辅导员工作台-v2.8.5-*.msi'
# 根证书已受信任的机器（本机验证机已把根证书公钥导入 Cert:\CurrentUser\Root）：Status = Valid
# 未导入根证书的机器：Status = UnknownError（根证书不受信任）
```

- 签名者：`CN=ZUEL 辅导员工作台, O=中南财经政法大学`
- 叶子证书指纹：`A433EEF610D218C2CEB6D530B0D217E54DD55252`（有效期 2026-12-20 ~ 2028-12-20）
- 内部根 CA 指纹：`1C3647CC5D38D54EDA8F954AC34FE9332149C265`（有效期 2026-12-20 ~ 2036-12-20）
- 时间戳：DigiCert RFC3161（`http://timestamp.digicert.com`）
- **校内受管电脑的根证书部署、GPO/Intune 配置、验证清单、轮换与私钥保管**见
  [internal-signing.md](internal-signing.md)。

> 内部自签解决校内身份识别与受管电脑的“未知发布者”硬拦截；**不能替代公信 OV/EV 证书，校外/个人电脑
> 仍可能触发 SmartScreen 提示**。若将来面向校外分发，请评估下方公信方案。

## 签名准备件（scripts/pack/sign-release.ps1）

- 只签 `release/` 下与 `tauri.conf.json` 版本号一致（当前 `v2.8.5`）的 exe / msi。
- 证书来源（**口令只从环境变量读取，不写进仓库、不打印、不回显**）：

| 环境变量 | 用途 |
|---|---|
| `SIGN_CERT_THUMBPRINT` | 使用已导入本机「个人」证书库（`Cert:\CurrentUser\My`）的证书指纹；口令不经过脚本 |
| `SIGN_CERT_PFX` | 含私钥的 PFX 文件路径；设置后还需设置口令 |
| `SIGN_CERT_PASSWORD` | PFX 口令（仅使用 `SIGN_CERT_PFX` 时必填） |
| `SIGN_TIMESTAMP_URL` | RFC3161 时间戳服务；不设时默认 `http://timestamp.digicert.com` |

- **缺证书 / 缺口令会明确报错并退出码 1**，不会静默跳过。
- 使用 PFX 时：脚本先临时导入当前用户证书库，再用 `/sha1` 指纹调用 `signtool.exe`
  （`/fd sha256`、`/tr <RFC3161>`、`/td sha256`），签名结束后删除临时导入的证书；口令不会出现在进程命令行。
- 签名前检查证书带私钥、EKU 含代码签名用途（`1.3.6.1.5.5.7.3.3`）。

### 用当前内部证书重新签名的命令（维护者）

```powershell
$env:SIGN_CERT_PFX = '.signing\zuel-workstation-codesign.pfx'
$env:SIGN_CERT_PASSWORD = (Get-Content '.signing\codesign-password.txt' -Raw).Trim()
$env:SIGN_TIMESTAMP_URL = 'http://timestamp.digicert.com'
pwsh scripts/pack/sign-release.ps1
```

> 证书与口令文件在 `.signing/`（被 `.gitignore` 忽略，不入库）；根 CA 私钥必须离线备份，详见
> `docs/release/internal-signing.md` 第 6 节。

## 如果将来面向校外分发：公信证书获取路径对比

| 方案 | 费用量级 | SmartScreen / 信誉 | 私钥与用法 | 适用 |
|---|---|---|---|---|
| **OV 代码签名证书** | 约 ¥1,500–4,000 / 年（随 CA 与年限浮动，以实际报价为准） | 需要靠下载量随时间累积信誉，初期仍可能被提示 | 通常为硬件令牌 / USB Key 或可导入的证书库；用证书库指纹签名 | 学校 / 个人正式对外分发，较常见的稳妥方案 |
| **EV 代码签名证书** | 约 ¥3,000–8,000 / 年（以实际报价为准） | 通常能较快获得 SmartScreen 信誉 | 一般要求硬件令牌，私钥不易导出 | 希望尽快消除首次提示、预算充足时 |
| **Azure Trusted Signing** | 按微软订阅计费（以 Azure 官方页面 / 报价为准，待核实） | 由微软受信 CA 签名，信誉按微软规则 | 签名在云端完成，私钥由微软托管；需通过微软身份 / 组织验证 | 能接受联网签名、并符合微软申请条件的组织 |
| **SignPath Foundation** | 免费（开源项目） | 由 SignPath 受信签名，具体信誉按平台规则 | 需项目符合开源/非营利等申请条件，经其审批 | 开源项目对外分发 |

价格随 CA、年限与活动浮动，以上为量级参考；申请前以 CA / 微软 / SignPath 官方口径核实最新政策与价格。

## 注意事项

- **必须加时间戳**：不加时间戳的签名在证书过期后立即失效。本轮已为 v2.8.5 三件套加上
  `http://timestamp.digicert.com` 的 RFC3161 时间戳；可用 `SIGN_TIMESTAMP_URL` 换成可达的 RFC3161 服务。
- **不要手改 `release/` 里的文件名再签**：脚本按 `tauri.conf.json` 的当前版本筛选文件；
  先跑 `pack-release.py` 再跑签名脚本即可。
- **Tauri 2 支持签名挂钩**：当前 CLI 的配置 schema 支持 `bundle.windows.signCommand`
  （自定义签名命令，参数里的 `%1` 会被替换为待签二进制路径）以及 WiX / NSIS 的证书指纹配置。
  **当前仓库刻意不配置**——没有证书时配置签名会让 `tauri build` 直接失败；需要构建时自动签名时可另行接入。
- 签名只管 Windows 包；macOS 走 notarize，iOS / 鸿蒙各有自己的签名体系。
