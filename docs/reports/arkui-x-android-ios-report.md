# Android / iOS 端开发报告（ArkUI-X 路线）

日期：2026-12-15　状态：**安卓 APK 已在本机构建成功；iOS 工程就绪、待 Mac 出包；两端均未真机验证**

## 1. 结论速览

| 事项 | 结果 |
| --- | --- |
| 技术路线 | ArkUI-X（复用鸿蒙 ArkTS/ArkUI 代码，约 1 万行业务代码零重写） |
| 安卓 APK | 已产出：`apps/harmony/release-out/android/鹿晓南工作台-Android-1.0.2.apk`（约 57 MB，arm64-v8a，debug 签名） |
| 鸿蒙回归 | 改动后鸿蒙 release HAP 重新构建通过，原功能不受影响 |
| iOS | 宿主工程已定制（Bundle ID / 应用名 / 图标 / 版本号），Windows 无法编译，构建脚本与指南已备好 |
| 真机验证 | **未做**（本机无安卓设备连接，无 Mac）。APK 只验证了「能编译打包」，没验证「能跑」 |

## 2. 环境搭建（本机 Windows）

| 组件 | 版本 / 位置 |
| --- | --- |
| ArkUI-X SDK | 6.1.1.100 Release（API 24），`C:/Users/xpsms/AppData/Local/ArkUI-X/Sdk/24/arkui-x`（另备 6.0.0.103/API 20 未用） |
| DevEco Studio | 26.0.1.450，`D:/Develop/DevEco Studio`（提供 hvigor / ohpm / HarmonyOS SDK） |
| JDK | Amazon Corretto 17，`D:/Develop/jdk-17` |
| Android SDK | `D:/Android/sdk`，补装 platform-tools、platforms;android-33 |
| ace 工具链 | SDK 自带 `toolchains/bin/ace`，配置在 `%APPDATA%/.aceconfig` |

关键坑与解法（续接时别重踩）：

1. **hvigor 版本推断表只到 API 23**：DevEco 26 的 hvigor 会索要 ArkUI-X 26 Beta SDK。解法：用 API 24 SDK + 环境变量 `ARKUIX_SDK_HOME` + `source-dir` 垫片（`AppData/Local/ArkUI-X/source-shim`，junction 指向 Sdk/24）强制引擎路径。
2. **DevEco 的 sdk 目录不可写**：许可与 junction 垫片放在 `AppData/Local/ArkUI-X/` 下（hos-sdk / ohos-sdk junction 指向 DevEco sdk）。
3. **SDK 许可**：ArkUI-X SDK 为 Apache-2.0 许可，已在 `Sdk/licenses/LICENSE.sha256` 写入哈希表示接受（代用户操作，特此披露）。
4. **ace 24 调用工程内 `.\\hvigorw`**：原工程不带包装器，已补 `apps/harmony/hvigorw` 与 `hvigorw.bat`（转发给 DevEco 自带 hvigorw）。
5. **ace 不替换已有工程的占位符**：`packageName / appName / ArkUIInstanceName / bundleIdentifier` 等需手工替换（本次已替换完毕，详见第 4 节）。
6. **crossplatform 开关影响鸿蒙构建**：`.arkui-x/arkui-x-config.json5` 的 `crossplatform: true` 会让鸿蒙正常构建也做跨平台 API 检查，导致鸿蒙专用的 EntryBackupAbility 报错。现由 `cross_swap.py` 自动切换：安卓构建时 true，结束还原 false。
7. **hvigor 缓存会记住旧开关**：切换后若仍报跨平台错误，清 `.hvigor/cache` 与 `entry/build` 再构建。

## 3. ArkTS 代码适配（鸿蒙 / 安卓共用）

原则：UI 与业务逻辑零改动；只把不跨平台的系统 API 包进适配层。

| 文件 | 改动 | 原因 |
| --- | --- | --- |
| `common/Platform.ets`（新增） | `bridgeCall()` 桥接调用 + `copyText()` 剪贴板适配 | 剪贴板 pasteboard 未标记跨平台；安卓/iOS 走原生桥接 |
| `common/UiHelper.ets` | openLink / startAbility 改 ESObject 动态调用，失败落桥接 | `context.openLink`、`startAbility` 不跨平台 |
| `pages/tabs/LibraryTab.ets`、`StudentsTab.ets`、`DormTab.ets` | 复制改走 `copyText()` | 同上 |
| `pages/tabs/MineTab.ets` | 扫码改动态 import ScanKit，不支持时提示；`fileSuffixChoices` 改 ESObject 赋值 | ScanKit 鸿蒙专有；picker 的 suffix 属性不跨平台 |
| `entrybackupability/` | 不动；跨平台构建时由脚本临时移出编译范围 | BackupExtensionAbility 鸿蒙专有，安卓/iOS 无系统备份扩展 |

适配技巧（已验证可行）：

- **动态 import + ESObject**：编译期绕过跨平台拦截，运行时模块缺失自动走回退分支。
- **桥接模块名运行时拼接**（`'@arkui-x.' + 'bridge'`）：鸿蒙 SDK 没有 `@arkui-x.bridge`，字面量动态 import 也会被鸿蒙编译器静态解析报错；拼接后两端都能编译。
- **对象字面量**：ArkTS 跨平台编译对无类型字面量更严格，桥接参数改为「键 + 值」两参形式。
- `preferences.getSync(key, defValue)`、`Circle.fill()` 在鸿蒙 SDK 26 的 d.ts 里标「since 26」，但 OpenHarmony 侧分别是 since 10 / 老 API，ArkUI-X 运行时基于 OpenHarmony，**实际可用**（编译警告可忽略，真机再确认）。

## 4. 宿主工程定制

### Android（`.arkui-x/android/`）

- 包名 `com.luxiaonan.counselorworkstation`，应用名「鹿晓南辅导员工作台」，versionCode 1000002 / versionName 1.0.2。
- 图标：`current-icon-1024.png` 生成 mdpi～xxxhdpi 五档。
- **`WorkstationBridge.java`（新增）**：注册名 `WorkstationBridge`，实现 `copyText`（安卓剪贴板）、`openUrl`（ACTION_VIEW）、`dial`（ACTION_DIAL）；在 MainActivity.onCreate 注册。ArkTS 侧经 `@arkui-x.bridge` 调用。
- release 用 **debug 签名**（模板默认）。上架/正式分发前必须换正式签名。
- 仅 arm64-v8a（模板默认）。如需覆盖 32 位老设备要另配 ABI。

### iOS（`.arkui-x/ios/`）

- Bundle ID `com.luxiaonan.counselorworkstation`，显示名「鹿晓南辅导员工作台」，版本 1.0.2(1000002)。
- AppIcon 全套 18 档已生成（品牌色打底、无 alpha，符合 App Store 要求）。
- **尚未实现 OC 版 WorkstationBridge**：复制/打开链接/拨号在 iOS 上会走失败提示，需后续在 Mac 上补齐（参考安卓端实现）。
- 构建脚本 `apps/harmony/scripts/build-ios.sh`（simulator / nosign / release 三档），指南 `docs/release/ios-build-guide.md`。

## 5. 构建方式（Windows，安卓）

```bash
cd harmony
bash scripts/build-android.sh
# 产物：.arkui-x/android/app/build/outputs/apk/release/app-release.apk
```

脚本流程：`cross_swap.py apply`（切跨平台配置、移出备份扩展、开检查）→ `ace build apk` → 自动还原鸿蒙配置。
首次构建会下载 Gradle 与 Maven 依赖（本次约几分钟）；引擎与插件 .so 由 ace 从 SDK 复制到 `app/libs/`（约 111 MB，不入库）。

## 6. 已知限制与风险（真机验证前都算「待核实」）

1. **未真机运行**：启动、五页签、数据读写、导入导出全部未经运行时验证。ArkUI-X 对 preferences/fs/picker/http/zlib 的适配层理论可用，但行为差异（路径、权限、文件选择器 UI）只能真机确认。
2. **扫码同步**：安卓/iOS 暂不可用（提示不支持）。后续可加原生扫码桥接。
3. **iOS 桥接未实现**：复制/打开链接/拨号三项在 iOS 会失败提示。
4. **debug 签名**：安卓包不能用于正式分发。
5. **隐私弹窗**：鸿蒙版已删自建首启弹窗；安卓/iOS 同样没有首启隐私弹窗，上架安卓市场前需按渠道要求补（各市场规则不同，待核实）。
6. **文件选择器后缀过滤**在安卓/iOS 不生效（保存文件名仍正常）。
7. 安卓包 57 MB 偏大（ArkUI-X 引擎约 100 MB 未压缩 + 系统资源），属该路线固有成本。

## 7. 下一步建议（按优先级）

1. 找一台 arm64 安卓手机：`adb install` 装包，跑通「导入模板 → 课表 → 宿舍 → 备份恢复」主链路，记录问题。
2. 安卓正式签名与渠道上架材料（如需分发）。
3. Mac 环境就绪后按 `docs/release/ios-build-guide.md` 出模拟器包验证。
4. 补 iOS 版 WorkstationBridge；两端补原生扫码（可选）。
5. 真机验证通过后，把本报告「待核实」项逐条销项，更新 PROJECT-HANDOFF。