# 桌面端（Windows / macOS）· Tauri 2 壳

业务逻辑与界面全部在 `shared/workstation.html`（单文件 HTML + 原生 JS）里。这一层只做网页做不到的事：
导出落盘、外链走系统浏览器、托盘常驻、开机自启、数据文件落盘、局域网手机同步。

## 目录

```
apps/desktop/
├── package.json          # 版本号唯一来源 + npm scripts
├── src/index.html        # 生成物（勿手改）：shared/workstation.html + 桌面适配层 + 手机同步层
└── src-tauri/
    ├── Cargo.toml        # Rust 依赖与 release profile
    ├── tauri.conf.json   # 窗口（main 由 Tauri 按配置自动创建）/ CSP / bundle
    ├── capabilities/     # Tauri 权限声明
    ├── icons/
    └── src/{main.rs, lib.rs, sync.rs}
```

## 构建

```bash
# 在仓库根
node scripts/sync/build-desktop.js                              # 只同步前端
node scripts/test/check-syntax.js shared/workstation.html        # 原型语法（8 个 script 块）
node scripts/test/test-desktop.js apps/desktop/src/index.html   # 桌面适配层回归（28 项）

cd apps/desktop && npm run build                                 # 同步版本 + 同步前端 + tauri build
python scripts/pack/pack-release.py                              # 产物复制改名进 release/
```

产物先落在 `apps/desktop/src-tauri/target/release/`（exe 与 `bundle/{nsis,msi}`），
经 `pack-release.py` 变成 `release/ZUEL 辅导员工作台-v<版本>-{绿色版.exe,安装程序.exe,单位部署.msi}`。

## 壳层命令（`src-tauri/src/lib.rs`）

| 命令 | 作用 |
|---|---|
| `open_external` | 用系统浏览器 / 邮件客户端打开链接（只放行 http / https / mailto） |
| `save_to_downloads` / `open_downloads_dir` / `reveal_in_downloads` / `delete_download` | 导出文件落「下载」目录、重名自动加 (1)、在资源管理器里选中、删除 |
| `save_data_file` / `load_data_file` / `delete_data_file` | 数据快照读写 `%APPDATA%\cn.edu.zuel.studentworkstation` |
| `open_local_file` / `list_doc_files` | 只允许打开下载目录、应用数据目录与用户登记的模板文件 |
| `set_tray_minimize` / `hide_to_tray` / `quit_app` | 托盘常驻开关、缩到托盘、彻底退出 |
| `set_autostart` / `is_autostart` | 开机自启（Windows 写「启动」目录，不需要管理员权限） |
| `sync_start` / `sync_stop` / `sync_poll` | 局域网手机同步（只监听局域网，口令每次启动随机、过期失效） |

## 启动与失败处理

- 主窗口由 Tauri 按 `tauri.conf.json` 在进入 `setup` 之前**自动创建**（不手改窗口创建顺序）。
  `setup` 只做一次兜底检查：`get_webview_window("main")` 拿不到就弹窗写明原因并 `exit(1)`，
  不留「进程活着、托盘在、窗口没有」的僵尸实例。
- 点 × 的行为由前端「常驻」开关决定：默认 `prevent_close` + `hide`（缩到托盘）；
  关掉常驻后点 × 会 `exit(0)` 真的退出进程。
- 托盘图标左键 / 再次双击 exe 走 `show_main()`：窗口已被销毁时用
  `WebviewWindowBuilder::from_config(...).build()` 重建，再 `show()` + Win32 `ShowWindow` 兜底。
  ⚠️「双击没反应、只有托盘」的真实根因通常是 **WebView2 环境创建失败**（`HRESULT(0x800700AA)`，
  webview2 子进程根本没起来），与窗口创建方式无关，且与 exe 所在目录强相关：
  详见 `docs/reports/startup-webview2-errorbusy-2026-12-19.md`，排查时先看 `%TEMP%\zuel-workstation-error.log`
  与有没有 `msedgewebview2.exe` 子进程。
- 全局 panic hook：`show_error_box()` 弹原生 MessageBox，并把原因追加到 `%TEMP%\zuel-workstation-error.log`。
- 单实例：已经在运行时再双击，只把原来的窗口叫回前台，不开第二个。

## 红线（详见 `AGENTS.md` §5）

- 启动路径里不做系统级侵入：不枚举全机进程、不在隐藏窗口里拉起 `powershell.exe` / `cmd.exe`、
  不 `Stop-Process` / `taskkill`（会触发杀软「危险程序」拦截，也会误伤别的应用）。
- 不要给 `Cargo.toml` 加回 `panic = "abort"`（失败时要能走 panic hook 弹窗，而不是静默退出）。
- `identifier`（`cn.edu.zuel.studentworkstation`）永远不要改 —— 它决定用户本机数据目录。

## 已知限制

- 三个安装包已使用**校内自签代码签名证书**签名（v2.8.5）；根证书需校内受信部署，未导入根证书的机器仍可能触发 SmartScreen / 杀软提示。部署说明见 `docs/release/internal-signing.md`；重签命令与环境变量见 `docs/release/windows-signing.md`。
- macOS `.dmg` 由 `.github/workflows/build-macos.yml` 在云端构建（临时签名，首次打开需「右键 → 打开」）。
