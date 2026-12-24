# 安卓端

| 项 | 内容 |
|---|---|
| 代码 | `apps/android-webview/`（免 Gradle 轻量壳）+ `shared/workstation.html` + `assets/mobile/` 移动界面层 |
| 构建 | `cd apps/android-webview && bash build.sh`（aapt2 + javac + d8 + apksigner） |
| 产物 | `鹿晓南工作台-Android-WebView.apk`（约 1.7 MB，不含任何 `.so`） |
| 发布 | GitHub Release 附件（v2.4.12，与桌面版同一 Release 一起发） |
| 现状 | **debug 签名**，覆盖安装前必须先卸载旧版 |

## 为什么不用 ArkUI-X

ArkUI-X 安卓包 57 MB、相机与浏览器打不开；改走 WebView 轻量壳后 APK 降到 1.7 MB。
ArkUI-X 安卓宿主保留在 `apps/harmony/.arkui-x/android/` 备查，安卓不再用它出包。

## 相关文档

- `apps/android-webview/README.md` —— 桥接命令、扫码同步、移动界面层、构建
- `docs/reports/安卓端功能审查与原生化改造.docx`
- `docs/reports/安卓端操作逻辑优化说明.docx`
- `docs/design/移动端界面设计规范.docx`
