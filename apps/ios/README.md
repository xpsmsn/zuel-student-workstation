# iOS 版 · 入口索引

> 现状：**未发布**，卡在 Apple 开发者证书签名。根目录 README 的平台表已如实标注「构建中 / 未发布」。

## 代码在哪

iOS 没有独立工程目录 —— 它是鸿蒙工程的 **ArkUI-X 宿主**，由 `ace` 自动生成：

```
apps/harmony/.arkui-x/ios/        # 生成物：Xcode 工程 + WorkstationBridge（不要手改、不要搬走）
apps/harmony/entry/src/main/ets/  # 真正的界面与数据逻辑（ArkTS / ArkUI，与鸿蒙版共用）
```

`.arkui-x/` 每次构建都会被工具覆盖，所以这里只放索引，不放代码。

## 怎么出包

| 方式 | 入口 | 前提 |
|---|---|---|
| 本地 | `cd apps/harmony && bash scripts/build-ios.sh` | macOS + Xcode + Apple 开发者账号 |
| 云端 | `.github/workflows/ios-build.yml` | GitHub Actions macOS runner，目前只出**模拟器包** |

## 相关文档与素材

- 构建指南：`docs/release/ios-build-guide.md`
- 跨端可行性报告：`docs/reports/arkui-x-android-ios-report.md`
- 图标：`store-assets/ip/`
- 平台总览：`docs/platforms/ios.md`

## 路线说明

- 最初计划是 ArkUI-X 一套代码出鸿蒙 / 安卓 / iOS。
- 安卓已改走 WebView 轻量壳（`apps/android-webview/`，APK 约 1.7 MB），ArkUI-X 安卓宿主保留备查。
- iOS 仍走 ArkUI-X：出包必须有 macOS + Xcode + 开发者证书，三者缺一不可。

## 数据

与桌面 / 鸿蒙 / 安卓共用同一数据格式；手机端通过扫码从桌面端取数（单向，不回写电脑）。
