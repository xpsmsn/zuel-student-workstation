## v2.8.3

**修复桌面端启动相关的问题，并把仓库按多端规范重新整理。**

### 修复
- **不再在启动时清理进程**：删除了启动最早期枚举全机进程、隐藏窗口拉起系统脚本强杀
  `msedgewebview2.exe` 的逻辑，避免被安全软件拦截提示「危险程序」，也避免误伤其它应用的 WebView2 进程与启动卡顿。
- **启动失败不再静默闪退**：去掉 `panic = "abort"`，未捕获错误会弹出原生提示框并写入
  `%TEMP%\zuel-workstation-error.log`；托盘创建失败也不会导致进程崩溃。
- 主窗口保持 Tauri 标准自动创建流程，确保正常显示主界面。
- 版本号 2.8.3。

### 仓库整理（不影响已安装用户的数据）
- 目录重组为 `apps/`（desktop / harmony / android-webview）、`shared/`（单文件产品本体与模板、手册）、
  `scripts/`（构建与测试脚本）、`docs/`（含 `REPO-MAP.md`）、根目录 `AGENTS.md`。
- 桌面版仍为本地数据、不联网不上传；`identifier` 未变，升级不影响本机数据。

> ⚠️ 当前安装包**未做代码签名**，Windows 首次运行可能出现 SmartScreen / 杀软提示，
> 选择「仍要运行 / 信任」即可；正式分发建议后续补充代码签名证书。

---

### 附件怎么选

GitHub 不支持中文文件名，附件用英文名，下载后按下表改名即可。

| 附件（下载得到的名字） | 改名成 | 适合谁 |
|---|---|---|
| `ZUEL-StudentWorkstation-v2.8.3-Setup.exe` | `ZUEL 辅导员工作台-v2.8.3-安装程序.exe` | **多数人选这个**：双击按向导装，装完桌面 / 开始菜单可启动，不需要管理员权限 |
| `ZUEL-StudentWorkstation-v2.8.3-Portable.exe` | `ZUEL 辅导员工作台-v2.8.3-绿色版.exe` | 免安装：复制到任意文件夹双击即可 |
| `ZUEL-StudentWorkstation-v2.8.3-Deploy.msi` | `ZUEL 辅导员工作台-v2.8.3-单位部署.msi` | 学校信息办统一推送，通常需要管理员权限 |
| `ZUEL-StudentWorkstation-Template.xlsx` | `student-template-full.xlsx` | **手里没有现成的表？** 填这张：50 列，只有姓名和学号必填 |
| `install-notes.txt` | `安装说明.txt` | 打印版说明 |
| `ZUEL-StudentWorkstation-Android-v2.4.11.apk` | `鹿晓南工作台-Android-WebView.apk` | **安卓手机**：Android 5.0+，约 1.7 MB；当前为 debug 签名，覆盖安装前先卸载旧版 |
