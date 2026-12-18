# iOS 端构建指南（需在 Mac 上操作）

> 状态：iOS 宿主工程已定制完成（`.arkui-x/ios/`），但 **Windows 上无法编译 iOS**，
> 本指南供后续在 Mac 上出包使用。ArkTS 业务代码与安卓端完全共用。

## 一、前置条件

| 项目 | 要求 |
| --- | --- |
| 硬件/系统 | macOS（Apple Silicon 或 Intel），建议 macOS 13+ |
| Xcode | 15 及以上，含 Command Line Tools（`xcode-select --install`） |
| ArkUI-X SDK | **6.1.1.100 Release（API 24）**，与安卓端构建所用版本一致 |
| JDK | 17（hvigor 需要） |
| Node.js | 18+（ace 工具链需要） |
| ohpm / hvigor | 可装 DevEco Studio for Mac，或单独配置 |
| 签名 | 真机/上架需 Apple Developer 账号与证书；模拟器不需要 |

ArkUI-X SDK 下载：DevEco Studio 的 SDK Manager 里选 ArkUI-X，或从
`https://repo.harmonyos.com/ohpm/` 元数据接口获取 `arkui-x-sdk` 包
（Windows 端本次用的是 `ArkUI-X-6.1.1.100-Release-windows.zip`，Mac 换对应 darwin 包）。

## 二、环境配置（Mac）

```bash
# 1. 解压 SDK 到标准路径
mkdir -p ~/Library/ArkUI-X/Sdk/24
# 将 arkui-x 目录解压为 ~/Library/ArkUI-X/Sdk/24/arkui-x

# 2. ace 加入 PATH
export PATH="$HOME/Library/ArkUI-X/Sdk/24/arkui-x/toolchains/bin:$PATH"

# 3. 配置 ace（路径按实际安装位置）
ace config --arkui-x-sdk "$HOME/Library/ArkUI-X/Sdk"
ace config --java-sdk "/Library/Java/JavaVirtualMachines/amazon-corretto-17.jdk/Contents/Home"
ace config --nodejs-dir "$(dirname "$(which node)")"
# harmonyos-sdk / openharmony-sdk 指向 DevEco Studio for Mac 的 sdk 目录
ace check   # 全绿即可
```

> Windows 端踩过的坑（Mac 上大概率同样适用）：
> - hvigor 需要环境变量 `ARKUIX_SDK_HOME` 指向 Sdk 根目录；
> - SDK 许可要接受（`Sdk/licenses/` 下写 LICENSE.sha256，或在 DevEco 里点同意）；
> - 工程根目录需要 `hvigorw` 包装器（本仓库已带 `apps/harmony/hvigorw`，Mac 上若 DevEco
>   安装路径不同，改一下脚本里的 `DEVECO_DIR` 兜底路径即可）。

## 三、构建

```bash
cd harmony
bash scripts/build-ios.sh simulator   # 模拟器包，无需证书，先验证能跑
bash scripts/build-ios.sh nosign      # 真机架构不签名，仅验证编译
bash scripts/build-ios.sh             # 真机 release（需先在 Xcode 里配好签名）
```

脚本会自动套用/还原跨平台构建配置（`cross_swap.py`），与安卓构建同一套机制。
产物在 `.arkui-x/ios/build/` 下（.app / .ipa，以 ace 输出为准）。

真机 release 签名：用 Xcode 打开 `.arkui-x/ios/app.xcodeproj`，
在 Signing & Capabilities 里选团队与证书后再跑脚本；
Bundle ID 已设为 `com.luxiaonan.counselorworkstation`（如需改，同步改
`project.pbxproj`、`AppDelegate_stage.m` 的 BUNDLE_NAME）。

## 四、iOS 端已知差异

1. **扫码同步不可用**：ScanKit 是鸿蒙专有，iOS 上「扫码同步」会提示不支持（与安卓一致）。
   后续可加原生桥接（AVFoundation 扫码）补齐。
2. **剪贴板/打开链接/拨号**：ArkTS 侧已留桥接回退（`common/Platform.ets` → `WorkstationBridge`），
   但 iOS 宿主目前只有模板代码，**尚未实现 Objective-C 版 WorkstationBridge**。
   在补齐前，这三项在 iOS 上会提示失败。实现位置参考安卓端
   `.arkui-x/android/app/src/main/java/WorkstationBridge.java`，
   iOS 用 `BridgePlugin` 的 OC 对应类（libarkui_ios 提供），在 AppDelegate 里注册。
3. **文件选择器**：`DocumentViewPicker` 在 ArkUI-X 6.1.1 已适配 iOS，
   但 `fileSuffixChoices`（保存时的后缀过滤）不生效，保存文件名仍由 `newFileNames` 决定。
4. 应用名「鹿晓南辅导员工作台」、图标全套尺寸、版本号 1.0.2(1000002) 已写入工程。

## 五、验证清单（拿到 Mac 后）

- [ ] `ace check` 全绿
- [ ] 模拟器构建成功并能启动，五个页签可切换
- [ ] 学生名单导入（xlsx）/导出、备份恢复走一遍
- [ ] 课表、宿舍、内容库数据读写正常（preferences/fs 适配层）
- [ ] 复制、打开链接、拨号的失败提示符合预期（桥接未实现前）
- [ ] 真机签名包安装测试