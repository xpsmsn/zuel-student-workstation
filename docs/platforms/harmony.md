# 鸿蒙端

| 项 | 内容 |
|---|---|
| 代码 | `apps/harmony/`（ArkTS / ArkUI 原生工程） |
| 构建 | DevEco Studio 打开 `apps/harmony`；或 `bash scripts/build-and-install.sh`（真机）、`scripts/build-release.sh`（上架） |
| 产物 | `.app`，走 AppGallery Connect「软件包管理」上传 |
| 发布 | **不走 GitHub Releases**；`release-out/` 不入库 |
| 签名 | `apps/harmony/signing/`（**绝不入库**） |

## 结构

- 页面：`entry/src/main/ets/pages/`（五页签）
- 数据模型：`entry/src/main/ets/model/`
- 跨端宿主：`.arkui-x/android`、`.arkui-x/ios`（保留备查）

## 相关文档

- `apps/harmony/README.md`
- `docs/requirements/harmony-v1-requirements.docx`、`harmony-feasibility-guide-rev2.docx`
- `docs/release/harmony-store-publish-manual.docx`、`harmony-beta-release-guide.docx`
- `docs/design/harmony-design-research.docx`、`harmony-ui-redesign-implementation.docx`
