# 校内自签代码签名与根证书部署（Windows）

> 适用对象：中南财经政法大学信息办 / 网信中心、桌面端维护者、辅导员。
> 适用版本：v2.8.5（2026-12-20 重新签名的 release 三件套）。签名仍为 2.8.5，未升版本号。

## 0. 一句话结论

从 v2.8.5 起，Windows 三件套使用**中南财经政法大学内部根 CA 签发的代码签名证书**签名，零公信 CA 费用。
校内受管电脑导入根证书后，签名链验证为 **Valid**、文件属性签名页显示
「CN=ZUEL 辅导员工作台, O=中南财经政法大学」。**它解决校内身份识别与受管电脑的“未知发布者”硬拦截，
不能替代公信 OV / EV 证书；校外 / 个人电脑仍可能触发 SmartScreen 提示。**

## 1. 为什么走内部自签、解决与不解决什么

- **为什么自建**：不向公信 CA 购买证书、不用硬件令牌；根 CA 与叶子证书私钥全部掌握在学校内部，成本为 0。
- **解决什么**：
  - 校内受管电脑导入根证书后，安装包签名链为 Valid，文件属性显示学校发布者名称；
  - 受管电脑上的“未知发布者”硬拦截 / 安全软件对未签名程序的告警会明显减少；
  - 便于信办用组策略 / Intune 统一管控与识别学校内部发布的应用。
- **明确不解决什么**：
  - **校外 / 个人电脑**（未导入本根证书）仍会显示未知发布者，SmartScreen 仍可能提示；
  - 自签证书不是公信 CA 认证，不能用于对外背书，**也绝不应把根证书放进公共信任根**；
  - 杀软的云端信誉 / SmartScreen 信誉模型不会因为自签自动变好；
  - **不能承诺“完全不再弹窗”**：SmartScreen 是否提示取决于该机器的 Windows 安全策略、SmartScreen 设置、
    杀软策略与信誉模型；若信办统一配置“受信任的发布者”策略 / SmartScreen 例外或信誉策略，效果才更彻底。

### SmartScreen 真实预期

| 项目 | 校内已导入根证书的受管电脑 | 校外 / 未导入根证书的电脑 |
|---|---|---|
| `Get-AuthenticodeSignature` | **Valid** | UnknownError / NotTrusted（根证书不在信任存储） |
| 文件属性「数字签名」 | 显示 “CN=ZUEL 辅导员工作台, O=中南财经政法大学” | 可能显示签名者，但不受信任 |
| UAC / 属性里的发布者 | 不再显示“未知发布者” | 仍可能显示“未知发布者” |
| SmartScreen | **取决于机器策略，不能保证完全不弹**；统一配置受信任发布者 / 例外策略可进一步降低 | **仍可能弹窗** |
| 防篡改 | 文件被改动后签名校验失败 | 同上 |

## 2. 证书体系（2026-12-20 建立）

| 层级 | 主体 | 指纹（SHA-1） | 有效期 | 密钥用途与约束 |
|---|---|---|---|---|
| 内部根 CA | `CN=ZUEL Student Workstation Internal Root CA, O=中南财经政法大学, O=中南财经政法大学信息安全管理中心` | `1C3647CC5D38D54EDA8F954AC34FE9332149C265` | 2026-12-20 ~ 2036-12-20（10 年） | KeyUsage：CertSign、CRLSign（无 DigitalSignature）；BasicConstraints：CA=true，pathlen=0；RSA 4096 / SHA256；无 EKU |
| 代码签名证书（叶子） | `CN=ZUEL 辅导员工作台, O=中南财经政法大学` | `A433EEF610D218C2CEB6D530B0D217E54DD55252` | 2026-12-20 ~ 2028-12-20（2 年） | KeyUsage：DigitalSignature；EKU：Code Signing（1.3.6.1.5.5.7.3.3）；由内部根 CA 签发；RSA 4096 / SHA256 |
| 时间戳（当前签名） | `CN=DigiCert SHA256 RSA4096 Timestamp Responder 2026 1, O="DigiCert, Inc.", C=US` | `51D9ABDA034973D84F4266ACA48248E6B369C439` | 至 2037-11-05 | RFC3161（`http://timestamp.digicert.com`） |

- 根证书文件（Base64 X.509）：`release/ZUEL-Student-Workstation-Internal-Root-CA.cer`（与 `.signing/zuel-workstation-root-ca.cer` 相同；SHA256 `FA9F1914115906E854FB4D15C637D7D4D851EA8A2307D5AB6B8894FE4EA68852`）。
- 根 CA 的 `pathlen=0` 表示只允许直接签发终端证书，不能再签中间 CA。
- 私钥文件（仅留本地、不入库）：`.signing/zuel-workstation-root-ca.pfx`（根 CA）、`.signing/zuel-workstation-codesign.pfx`（叶子）。
- 口令文件（仅本地、不入库）：`.signing/root-ca-password.txt`、`.signing/codesign-password.txt`；口令与 PFX 必须分开离线备份，详见第 6 节。

## 3. 交付给信办的材料与要做的事

| 文件 | 位置（仓库内，除根证书外均为脚本/文档） | 用途 |
|---|---|---|
| 根证书（Base64 `.cer`） | `release/ZUEL-Student-Workstation-Internal-Root-CA.cer` | 分发给受管电脑的“受信任的根证书颁发机构”；只有公钥，可安全通过邮件 / 文件分发 |
| 单机安装与核验脚本 | `scripts/install-root-cert.ps1` | 管理员运行导入 `Cert:\LocalMachine\Root` 并核验三份安装包；也支持 `-VerifyOnly` |
| 本说明文档 | `docs/release/internal-signing.md` | 体系说明、部署步骤（GPO / Intune）、验证清单、运维与轮换、泄露处置 |
| 三份已签名安装包 | `release/ZUEL 辅导员工作台-v2.8.5-{绿色版.exe,安装程序.exe,单位部署.msi}` | 用带签名的新包替换之前未签名的 2.8.5（包名相同、内容不同，需重新分发） |

**信办需要做的两件事**：

1. **部署根证书**到校内受管电脑的“受信任的根证书颁发机构”（推荐组策略 GPO 或 Intune 批量；小范围可用本脚本单机导入）。
2. **分发带签名的 2.8.5 三件套**，并在目标机器按第 5 节核验（`Status = Valid`、桌面与安装都能显示发布者）。

### 3.1 单机手动（测试 / 临时电脑）

管理员 PowerShell：

```powershell
pwsh -ExecutionPolicy Bypass -File .\install-root-cert.ps1 -CertPath .\ZUEL-Student-Workstation-Internal-Root-CA.cer
# 或只验证（不需要管理员）：
pwsh -ExecutionPolicy Bypass -File .\install-root-cert.ps1 -VerifyOnly
```

- 脚本默认导入 `Cert:\LocalMachine\Root`（对本机所有用户生效），然后核验 `release` 下 v2.8.5 三件套签名并汇总；
  支持 `-ReleaseDir` 指定安装包目录；`-VerifyOnly` 跳过导入与管理员要求，只核验当前信任状态与签名。
- 图形界面：管理员打开 `certlm.msc` →「受信任的根证书颁发机构 → 证书」→ 右键「所有任务 → 导入」选择该 `.cer`。
- 命令行：`certutil -addstore -f Root .\ZUEL-Student-Workstation-Internal-Root-CA.cer`（管理员）。

### 3.2 批量部署：组策略 GPO（域内电脑）

1. 在「组策略管理」中新建或选择目标 OU 的 GPO（建议单独一个“工作台分发”GPO，作用对象为需要运行工作台的电脑 OU）。
2. 编辑 GPO：
   - 路径 A（推荐）：`计算机配置 → 策略 → Windows 设置 → 安全设置 → 公钥策略 → 受信任的根证书颁发机构 → 导入`，
     选择 `ZUEL-Student-Workstation-Internal-Root-CA.cer`；
   - 路径 B：`计算机配置 → 首选项 → 控制面板设置 → 证书`，目标选“计算机”，操作选“导入”，选择同一 `.cer`，
     目标存储为“受信任的根证书”。
3. 把 GPO 链接到目标 OU；确保“应用组策略”的计算机对象范围覆盖需要运行的电脑，确认无 WMI 筛选误排除。
4. 目标机执行 `gpupdate /force` 并重启（或等组策略后台刷新）；`gpresult /h gp.html` 可确认策略已应用。
5. 目标机核验：管理员 PowerShell 运行 `install-root-cert.ps1 -VerifyOnly`，输出应显示根证书在
   `Cert:\LocalMachine\Root` 且三份安装包均为 `Valid`。

### 3.3 批量部署：Microsoft Intune

1. Intune 管理中心 →「设备 → 配置 → 创建策略」→ 平台选 Windows 10 及以上 → 配置文件类型选
   「受信任证书」（Trusted certificate，模板里的“受信任的根证书颁发机构”）；上传 Base64 编码的
   `ZUEL-Student-Workstation-Internal-Root-CA.cer`。
2. 分配到受管 Windows 设备组；在「设备 → 监视 → 配置」查看部署成功状态。
3. 目标机确认：`certlm.msc` →「受信任的根证书颁发机构 → 证书」中出现指纹
   `1C3647CC5D38D54EDA8F954AC34FE9332149C265`；或运行 `install-root-cert.ps1 -VerifyOnly`。
4. 若同时通过 Intune 推送工作台安装包（Win32 / MSI）：建议**先完成根证书策略并确认生效，再推送应用**，避免首次安装仍出现“未知发布者”。
5. Intune 无法自动改善 SmartScreen 信誉；如需更严格管控，由信办按学校策略评估受信任的发布者规则、SmartScreen 例外或 AppLocker/WDAC 发布者规则。

## 4. 签名与验证方法（维护者）

1. 签名前确认 `release/` 下的 2.8.5 三件套是待签的未签名版本（由 `python scripts/pack/pack-release.py` 整理）。
2. 用内部代码签名证书 PFX 签名（口令只从环境变量读取，脚本不打印；PFX 先临时导入、签完删除）：

   ```powershell
   $env:SIGN_CERT_PFX = '.signing\zuel-workstation-codesign.pfx'
   $env:SIGN_CERT_PASSWORD = (Get-Content '.signing\codesign-password.txt' -Raw).Trim()
   $env:SIGN_TIMESTAMP_URL = 'http://timestamp.digicert.com'
   pwsh scripts/pack/sign-release.ps1
   ```

   也可把叶子证书导入 `Cert:\CurrentUser\My`，设置 `SIGN_CERT_THUMBPRINT` 使用证书库指纹分支签名（本轮两分支均已实测通过）。
3. 校验（本机需先信任根证书：本轮验证机已把根证书公钥导入 `Cert:\CurrentUser\Root`；目标机器是 `LocalMachine\Root`）：

   ```powershell
   Get-AuthenticodeSignature 'release\ZUEL 辅导员工作台-v2.8.5-*.exe','release\ZUEL 辅导员工作台-v2.8.5-*.msi' |
     Format-List Path, Status, SignerCertificate, TimeStamperCertificate
   ```

   预期：`Status = Valid`、`SignerCertificate.Subject = CN=ZUEL 辅导员工作台, O=中南财经政法大学`、
   `SignerCertificate.Thumbprint = A433EEF610D218C2CEB6D530B0D217E54DD55252`、`TimeStamperCertificate` 非空。

## 5. 验证清单

- [ ] 根证书已部署到目标机受信任根存储（`LocalMachine\Root` 或当前用户 `Root`），指纹匹配
      `1C3647CC5D38D54EDA8F954AC34FE9332149C265`。
- [ ] `Get-AuthenticodeSignature` 对三份 2.8.5 产物显示 `Status : Valid`。
- [ ] 文件属性 →「数字签名」页显示签名者「CN=ZUEL 辅导员工作台, O=中南财经政法大学」。
- [ ] 双击安装包不再出现“Windows 已保护你的电脑”/“未知发布者”硬拦截（SmartScreen 以机器策略为准，见第 1 节）。
- [ ] `pwsh -ExecutionPolicy Bypass -File .\install-root-cert.ps1 -VerifyOnly` 汇总为 `Valid 3，非 Valid 0`。
- [ ] 每个安装包 SHA256 与发布记录一致（见 `CHANGELOG-本次优化.md` 第六轮）。

## 6. 运维、轮换与安全

### 6.1 有效期与轮换计划

- 根 CA：**2026-12-20 至 2036-12-20（10 年）** → 建议 **2034 年下半年**启动根证书轮换（提前约 2 年，给信办更新 GPO/Intune 留时间）。
- 叶子代码签名证书：**2026-12-20 至 2028-12-20（2 年）** → 建议 **2028 年 6 月前**（到期前 6 个月）用根 CA 签发新叶子（同根 CA）并重新签名发布；
  本版本签名已加 DigiCert RFC3161 时间戳，证书过期后签名仍可借助时间戳验证，但过期后新签名将失败，故必须按期轮换。
- 轮换叶子步骤：用根 CA 私钥签发新代码签名证书（2 年）→ 导出 PFX 与口令 → 用 `scripts/pack/sign-release.ps1` 重新签 `release/` 当前版本 → 替换发布包（若版本号不变，需明确告知老师用新包替换旧包）。
- 轮换根 CA 步骤：生成新根 CA → 新根签发新叶子 → 在 GPO / Intune 同时部署新旧根证书作为过渡 → 发布新签名包 → 过渡期结束后移除旧根；旧根私钥按“泄露处置”或归档处理。
- 到期提醒：建议维护者/信办在 2028-06-20、2034-12-20 设置日历提醒。

### 6.2 根 CA 私钥离线备份与保管（重要）

- **根 CA 私钥一旦丢失，就无法再签发新的代码签名证书，也无法给新机器做新的受信任分发**；如果被迫更换根，全校受管电脑还要重新部署新根。
- 当前私钥只以 PFX 文件存在：
  - 根 CA 私钥：`.signing/zuel-workstation-root-ca.pfx`（口令：`.signing/root-ca-password.txt`）
  - 叶子私钥：`.signing/zuel-workstation-codesign.pfx`（口令：`.signing/codesign-password.txt`）
- **请尽快把根 CA PFX 与口令分别备份到离线介质**：例如两只离线 U 盘分别保存根 CA PFX 与叶子 PFX，口令单独保存（纸质密封/密码管理器），PFX 与口令分开放；
  交由学院/学校指定责任人保管。`.signing/` 被 `.gitignore` 忽略，不能作为唯一备份。
- 绝不把 PFX、口令提交进 Git、发到群聊、放公共网盘或邮件；不放到任何第三方在线服务。
- 离职 / 交接清单：根 CA PFX 与口令、叶子 PFX 与口令、本说明文档、GPO/Intune 配置、本仓库提交记录与 `release/` 签名包；交接后建议更换 PFX 口令重新导出。

### 6.3 私钥泄露后的处置

- **叶子私钥泄露**：用根 CA 立即签发新叶子（新指纹）并重新签名发布；如旧叶子仍被信任，可通过 AppLocker/WDAC 发布者规则或信办策略限制旧签名发布者，并评估根 CA 是否同机暴露。
- **根 CA 私钥泄露**：风险最高（攻击者可签发任意被校内信任的代码签名证书）——立即通知信办从 GPO/Intune 与目标机移除该根证书，生成全新根 CA 与叶子，重新签名发布并全量重新部署新根，按学校安全事件流程上报。
- **不要把根证书放进公共信任根 / 公共根证书计划**；仅在校内受管电脑和需要测试的设备上受信任。
- 需要移除某台机器上的根证书（管理员）：`certutil -delstore Root 1C3647CC5D38D54EDA8F954AC34FE9332149C265`（本机所有用户）或 `certutil -user -delstore Root <指纹>`（当前用户）。

### 6.4 私钥与口令卫生

- `.gitignore` 已忽略 `.signing/` 以及 `*.pfx` / `*.p12` / `*.pvk` / `*.key` / `*.pem` / `*.cer` / `*.crt`；每次提交前用 `git status` 与 `git ls-files` 确认没有证书、私钥或口令文件入库。
- 签名脚本只从环境变量读取 PFX 与口令，不打印口令；使用 PFX 时临时导入并在结束后删除证书。
- 不要把口令写进脚本、文档、README、提交信息或命令行历史。

## 7. 面向校外分发（待决策）

校内自签不解决校外 SmartScreen 提示。若将来要面向校外 / 个人电脑分发，可另行评估：

1. 公信 OV / EV 代码签名证书（费用与信誉对比见 `docs/release/windows-signing.md`）；
2. Azure Trusted Signing（微软云端签名，需资格验证）；
3. SignPath Foundation（开源项目免费代码签名，需符合其要求）；
4. 若只在校内分发，保持现有自签体系即可：每次发版用现有根 CA 签发的新叶子签名，校内电脑已信任根无需再次导入。
