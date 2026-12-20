# Windows 端

| 项 | 内容 |
|---|---|
| 代码 | `apps/desktop/`（Tauri 2 壳）+ `shared/workstation.html`（产品本体） |
| 构建 | `cd apps/desktop && npm run build` |
| 产物 | `release/ZUEL 辅导员工作台-v<版本>-{绿色版.exe,安装程序.exe,单位部署.msi}` |
| 发布 | GitHub Releases（安装包不入库） |
| 现状 | v2.8.5；已用**校内自签代码签名证书**签名（根证书需校内受信部署；校外/未信任机器仍可能触发 SmartScreen / 杀软提示）；部署说明见 `docs/release/internal-signing.md` |

## 三个包怎么选

- **绿色版**：复制到任意文件夹双击即用，不用安装
- **安装程序**：按当前 Windows 用户安装，不需要管理员权限
- **单位部署 .msi**：学校信息办统一推送，通常需要管理员权限

## 运行环境

Windows 10 / 11 64 位 + Microsoft Edge WebView2 运行时
（Win11 与多数 Win10 已有；安装器内嵌引导程序，缺的机器会自动装）。不需要 Node.js / Rust / .NET。

## 启动失败怎么查

程序会弹原生 MessageBox 写明原因，同时把原因追加到 `%TEMP%\zuel-workstation-error.log`。

## 相关文档

- 壳层说明与红线：`apps/desktop/README.md`
- 校内自签根证书部署（GPO / Intune / 单机脚本）：`docs/release/internal-signing.md`
- 签名步骤与公信证书选型：`docs/release/windows-signing.md`
- 根证书安装核验脚本：`scripts/install-root-cert.ps1`
- 设计规范：`docs/design/windows-design-system.md`、`docs/design/visual-design-spec.md`
- 出包脚本：`scripts/pack/pack-release.py`、`scripts/pack/publish-release.py`
- macOS 版由 `.github/workflows/build-macos.yml` 云端出 dmg（临时签名）
