# iOS 端

| 项 | 内容 |
|---|---|
| 代码 | `apps/harmony/.arkui-x/ios/`（**生成物**，勿手改）+ `apps/harmony/entry/src/main/ets/`（共用逻辑） |
| 构建 | `bash scripts/build-ios.sh`（需 macOS + Xcode + 开发者账号）；或 CI `.github/workflows/ios-build.yml`（只出模拟器包） |
| 发布 | 未发布 |
| 现状 | 卡在 Apple 开发者证书签名 |

完整说明见 `apps/ios/README.md`。

## 相关文档

- `docs/release/ios-build-guide.md` —— 构建指南
- `docs/reports/arkui-x-android-ios-report.md` —— 跨端可行性报告
- `store-assets/ip/` —— 图标
