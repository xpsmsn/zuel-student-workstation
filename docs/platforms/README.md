# 平台索引

四端一览，细节各自展开。**数据格式四端一致**，改字段要一起考虑。

| 平台 | 代码 | 构建入口 | 发布渠道 | 现状 |
|---|---|---|---|---|
| [Windows](windows.md) | `apps/desktop/` | `cd apps/desktop && npm run build` | GitHub Releases | v2.8.5，校内自签已签名（根证书需校内受信部署，见 `docs/release/internal-signing.md`） |
| [安卓](android.md) | `apps/android-webview/` | `bash build.sh` | GitHub Release 附件 | v2.4.12，debug 签名 |
| [iOS](ios.md) | `apps/harmony/.arkui-x/ios/`（生成物） | `scripts/build-ios.sh` / CI | 未发布 | 等开发者证书 |
| [鸿蒙](harmony.md) | `apps/harmony/` | DevEco / `scripts/build-*.sh` | AppGallery Connect | 见 `apps/harmony/README.md` |

共用部分：

- `shared/workstation.html` —— 产品本体（单文件 HTML + 原生 JS，改界面只改这里）
- `shared/templates/student-template-full.xlsx` —— 学生信息模板（50 列 8 组）
- `shared/manual/user-manual.docx` —— 用户使用手册

文档按**类型**分在 `docs/design|requirements|reports|release` 下；这里是按**平台**的索引，不搬动原文件。
