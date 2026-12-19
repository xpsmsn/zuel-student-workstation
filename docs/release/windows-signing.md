# Windows 代码签名

## 现状

v2.8.3 的三个包（绿色版 exe / 安装程序 exe / 单位部署 msi）**都没有数字签名**：

```powershell
Get-AuthenticodeSignature release\*.exe   # → NotSigned
```

后果：老师在新机器上双击会被 SmartScreen 拦（「Windows 已保护你的电脑」），
火绒 / 360 / Defender 也会按「未知发布者 + 无信誉」提示危险。

> 启动期「枚举全机进程 + 隐藏窗口拉 PowerShell + 强杀进程」那一半已经在 v2.8.3 去掉 ——
> 那是行为特征触发的拦截。签名解决的是另一半：**身份与信誉**。

## 需要什么

一枚 **OV（组织验证）或 EV 代码签名证书**，主体是「中南财经政法大学」或你本人 / 公司。

| 类型 | 价格量级 | SmartScreen 信誉 |
|---|---|---|
| OV | 约 ¥1,500–4,000 / 年 | 需要靠下载量与时间累积 |
| EV | 约 ¥3,000–8,000 / 年 | 通常即时获得 |

价格随 CA 与年份浮动，以实际报价为准。

## 拿到证书后怎么做

1. **把证书导入本机证书库**（`certmgr.msc` → 个人 → 证书），或导出含私钥的 PFX。
2. **设环境变量**（二选一）：
   ```powershell
   $env:WS_SIGN_THUMBPRINT = '证书指纹'        # 已导入证书库（推荐）
   # 或
   $env:WS_SIGN_PFX = 'D:\cert\zuel.pfx'
   $env:WS_SIGN_PFX_PASSWORD = '***'
   ```
3. **出包后签名**：
   ```powershell
   python scripts/pack/pack-release.py    # 先把产物落到 release/
   pwsh scripts/pack/sign-release.ps1     # 再签名（没有证书时直接跳过，不阻断）
   ```
4. **验证**：`Get-AuthenticodeSignature release\*.exe` 应为 `Valid`。

## 注意事项

- **必须加时间戳**（脚本默认 `http://timestamp.digicert.com`，可用 `WS_SIGN_TIMESTAMP` 覆盖）。
  不加的话证书过期后签名立刻失效，老师会重新被拦。
- 用 `/f pfx /p 密码` 时密码会出现在进程命令行里；**优先把证书导入证书库用指纹**。
- 想要「打包时自动签名」，可以在 `tauri.conf.json` 的 `bundle.windows` 里配 `certificateThumbprint`；
  **没有证书前不要配**，否则 `tauri build` 会直接失败。
- 签名只管 Windows 包；macOS 走 notarize，iOS / 鸿蒙各有自己的签名体系。
