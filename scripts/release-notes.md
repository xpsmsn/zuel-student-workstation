## v2.8.5

**发布工程更新：版本号升至 2.8.5，并补齐 Windows 代码签名准备与分发说明。**

### 变更
- 版本号升至 **2.8.5**（唯一来源 `apps/desktop/package.json`），同步桌面端安装包、应用内版本号、引用信息与发布文档。
- 完善 Windows 代码签名准备：`scripts/pack/sign-release.ps1` 从环境变量
  `SIGN_CERT_PFX` / `SIGN_CERT_PASSWORD` / `SIGN_TIMESTAMP_URL`（或证书库指纹 `SIGN_CERT_THUMBPRINT`）
  读取证书，缺证书会明确报错退出；拿到正式 OV/EV 证书后可在打包完成后一条命令给三个包签名，
  详见 `docs/release/windows-signing.md`。
- 明确字段口径：`家庭电话` 与 `家长电话` 保持两个独立字段，不做互补合并（当前产品已符合，无需改动）。
- 本版不含新的功能逻辑改动，数据格式与本机数据目录未变，可直接覆盖安装。

> ⚠️ 本版安装包**仍未做代码签名**（当前构建机没有正式代码签名证书）。Windows 首次运行可能出现
> SmartScreen / 杀软提示，选择「仍要运行 / 信任」即可；正式对外分发前请先按
> `docs/release/windows-signing.md` 完成签名。

---

## v2.8.4

**修复勾选交互导致的列表跳顶，并把演示数据换成明显的虚构占位数据。**

### 修复
- **点击勾选框不再跳回列表头 / 顶部**：列表行勾选、表头全选、窄屏卡片全选改为就地更新（不再整页重绘）；
  通用焦点恢复改用稳定锚点 + `focus({ preventScroll: true })`，并给勾选框补 `scroll-margin`；
  导入向导列勾选、日历待办勾选也改为就地刷新。
- 修复深色主题首屏白闪、导入向导列排除、安全提示、安全存储降级提示、学期首日保真等上一轮体检问题
  （详见仓库 `CHANGELOG-本次优化.md`）。

### 隐私
- 内置演示数据改为明显虚构的占位数据：`示例学生001`…`示例学生260`、`DEMO0001` 类学号、
  `000-0000-0001` 占位号码、`示例省示例市` 地址与 `@example.com` 邮箱；
  成绩与评优分布收敛为演示形态，不再基于任何真实样例。

- 版本号 2.8.4。

---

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
| `ZUEL-StudentWorkstation-v2.8.5-Setup.exe` | `ZUEL 辅导员工作台-v2.8.5-安装程序.exe` | **多数人选这个**：双击按向导装，装完桌面 / 开始菜单可启动，不需要管理员权限 |
| `ZUEL-StudentWorkstation-v2.8.5-Portable.exe` | `ZUEL 辅导员工作台-v2.8.5-绿色版.exe` | 免安装：复制到任意文件夹双击即可 |
| `ZUEL-StudentWorkstation-v2.8.5-Deploy.msi` | `ZUEL 辅导员工作台-v2.8.5-单位部署.msi` | 学校信息办统一推送，通常需要管理员权限 |
| `ZUEL-StudentWorkstation-Template.xlsx` | `student-template-full.xlsx` | **手里没有现成的表？** 填这张：50 列，只有姓名和学号必填 |
| `install-notes.txt` | `安装说明.txt` | 打印版说明 |
| `ZUEL-StudentWorkstation-Android-v2.4.11.apk` | `鹿晓南工作台-Android-WebView.apk` | **安卓手机**：Android 5.0+，约 1.7 MB；当前为 debug 签名，覆盖安装前先卸载旧版 |
