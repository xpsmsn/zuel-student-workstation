# 启动排障记录：WebView2 环境创建 ERROR_BUSY（2026-12-19）

> 结论先行：**工作台程序本身没有问题**。同一份 exe（SHA256 一致）在部分目录启动完全正常（主窗口 + WebView2 子进程齐全），
> 在另一部分目录启动时 WebView2 环境创建失败，表现为「托盘图标在、界面出不来、双击没反应」。故障与 exe 所在目录强相关，
> 与文件名、字节内容、账号权限、杀软规则均无关。

## 1. 真实报错

给壳层临时接上 stderr 日志（诊断构建，事后已还原）后拿到 wry 的原始错误：

~~~
[log ERROR tauri_runtime_wry] failed to create webview: WebView2 error: WindowsError(
    Error { code: HRESULT(0x800700AA), message: "请求的资源在使用中。" })
[diag] setup: main 存在 hwnd_ok=false visible=Err(Runtime(FailedToReceiveMessage))
~~~

- `0x800700AA` = Win32 `ERROR_BUSY`（请求的资源在使用中），由 `CreateCoreWebView2EnvironmentWithOptions` 异步回调返回。
- 主窗口对象**创建成功**（火绒窗口记录里有 class「Tauri Window」、标题「ZUEL 辅导员工作台」、1295×877），随后被销毁；
  `msedgewebview2.exe` 子进程**从未创建**（200ms 间隔盯 8 秒，一个都没出现）。
- 此时进程只剩托盘窗口与单实例窗口（23MB / 10~12 线程），`show_main()` 取 HWND 失败 → `app.restart()` →
  表现为「双击闪一下又没了」，旧进程退出时打印 `Error removing system tray icon`。

## 2. 目录矩阵（同一份字节、同一账号、90 分钟内交替复验 6 轮，结果 100% 稳定）

| 结果 | 目录 |
|---|---|
| 正常 | `docs\`、`docs\sub2\`、`scripts\`、`apps\desktop\src-tauri\target\release\`、`target\release\sub\` |
| 正常 | `D:\zueltest\`、`%TEMP%\` |
| **失败** | 仓库根本身、`apps\`、`shared\`、`release\`、`release2\`、`release3\`、`store-assets\`、`archive\` |
| **失败** | `foo-test\`、`foo-test\sub\`、`foo-test3\`（排查用临时目录） |

复验方式：每轮先把旧实例与本应用的 webview2 进程清干净、等 15~20 秒再启动，避免单实例转发与残留进程干扰；
判定标准 = 16 秒内是否出现 `msedgewebview2.exe` 子进程（有 → 44 线程 + 主窗口可见；无 → 12 线程 + 无界面）。

## 3. 已排除的变量

| 假设 | 证据 |
|---|---|
| 文件名（中文/长度） | 原中文名在 `%TEMP%` 正常；ASCII 名在 `release\` 照样失败 |
| exe 字节/损坏 | 四份副本 SHA256 全部一致（`F6545C6FDF07B9B7…`），换目录即正常 |
| 文件被锁 | 空闲时可 `ReadWrite/None` 独占打开；运行中仅镜像段正常占用 |
| MOTW / 备用数据流 | 4 个副本均只有 `:$DATA`，无 `Zone.Identifier` |
| 兼容性层 / IFEO | AppCompat Layers 4 条均与本应用无关；IFEO 0 条 |
| AppLocker / 代码完整性 | 事件日志无本应用记录（仅 Nahimic / 豆包输入法注入被拒，属既有噪音） |
| 杀软拦截 | 火绒执行控制规则只有一批影音软件；安全日志最近一条 12-18 07:14；弹窗拦截只对迅雷/WPS 生效 |
| WebView2 运行时 | 159.0.4402.55 完整；机器上其它 Tauri 应用（WPS Comate / SayAll / Octop）webview2 全部正常 |
| profile 损坏/占用 | 所有目录共用同一 profile（`%LOCALAPPDATA%\cn.edu.zuel.studentworkstation\EBWebView`）；无残留锁、无孤儿 webview2 |
| ACL「防删」保护 | `release\` 等目录确有 `Deny Everyone: DeleteTree` + 神秘 SID `S-1-4-699243171-127803347` 的保护 ACE，
| | 但 `scripts\` 同样带保护 ACE 却正常、`foo-test3\` 干干净净却失败 → ACE 只是某保护软件的指纹，不是直接原因 |
| 重解析点 / junction | `docs\`、`scripts\`、`apps\` 等全部为普通目录（attrs=0x10，reparse=False） |
| 时序 / 单实例干扰 | 三方交替 ×2 + 反序对照，结果严格跟目录走 |
| 提权/会话差异 | 测试进程与 explorer 同属 session 1、同一普通用户身份（非提权） |

## 4. 当前可用的结论与绕法

- **给老师/单位分发的安装版不受此问题影响**（安装路径与桌面都不在受影响目录内）；
  本机开发时若从 `release\`、`shared\`、`apps\` 等目录直接双击绿色版，会撞上这个故障。
- 立即绕法：把 exe 放到 `docs\`、`scripts\`、`apps\desktop\src-tauri\target\release\`，或任何仓库外目录（桌面、`%TEMP%` 等）运行。
- 代码层无需改动；`show_main()` 的 `hwnd()` 失败 → `app.restart()` 是对症状的兜底，不是根因。

## 5. 下一步建议

1. **用 Process Monitor 抓一次失败启动**（筛选主进程 + `msedgewebview2.exe` 的 CreateFile / CreateProcess），
   看 `0x800700AA` 前最后一个失败或被拒的文件/注册表操作——这是定位「谁在占用」的最短路径。
2. 在联想电脑管家 / 火绒 / 深信服 EAIO 等终端软件里把仓库目录加入排除后复测（仓库根那两条保护 ACE 是它们留下的指纹）。
3. 换一台干净机器跑同一份绿色版对照，确认是否只在本机出现。

## 6. 关联结论（更正）

此前 `AGENTS.md` §5 记载「`create:false` + `setup` 自建主窗口会返回 Ok 但不产生可用窗口」——
2026-12-19 实测证明这是**误判**：仓库里从来没有 `create:false` 的实现（`tauri.conf.json` 一直由 Tauri 自动创建主窗口），
「托盘在、无界面」的真实根因就是本文件记录的 WebView2 环境创建失败。红线中与行为相关的部分（不杀进程、不加 `panic = "abort"`）继续有效。
