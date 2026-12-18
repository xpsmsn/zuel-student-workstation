#!/usr/bin/env bash
# 构建安卓 APK（ArkUI-X 跨平台路线）。
# 用法：Git Bash 中执行  bash scripts/build-android.sh
#
# 原理：临时把工程配置换成 ArkUI-X 跨平台变体（hvigor-ohos-arkui-x-plugin，
# 去掉 useNormalizedOHMUrl，移出鸿蒙备份扩展），跑 ace build apk，
# 结束后无论成败都还原鸿蒙原配置，不影响 build-and-install.sh / build-release.sh。
#
# 依赖（本机已装好的默认路径，可用环境变量覆盖）：
#   ARKUIX_SDK_HOME  ArkUI-X SDK 根目录（含 24/arkui-x，6.1.1.100 Release）
#   DEVECO_DIR       DevEco Studio 安装目录
#   ANDROID_HOME     Android SDK（build-tools + platform-tools + platforms/android-33）
#   JAVA_HOME        JDK 17（Gradle 7.5 要求 11~18，不能用 DevEco 自带的 JBR 25）

set -e
cd "$(dirname "$0")/.."
PROJECT_DIR="$(pwd)"

ARKUIX_SDK_HOME="${ARKUIX_SDK_HOME:-C:/Users/xpsms/AppData/Local/ArkUI-X/Sdk}"
DEVECO_DIR="${DEVECO_DIR:-/d/Develop/DevEco Studio}"
export ANDROID_HOME="${ANDROID_HOME:-D:/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-D:/Develop/jdk-17}"
export DEVECO_SDK_HOME="$DEVECO_DIR/sdk"
export ARKUIX_SDK_HOME
# Git Bash 的 PATH 需要 POSIX 路径
ARKUIX_POSIX="$(echo "$ARKUIX_SDK_HOME" | sed 's|^C:|/c|; s|^D:|/d|')"
export PATH="$ARKUIX_POSIX/24/arkui-x/toolchains/bin:$DEVECO_DIR/tools/hvigor/bin:$DEVECO_DIR/tools/node:$DEVECO_DIR/tools/ohpm/bin:$JAVA_HOME/bin:$PATH"

if [ ! -d "$ARKUIX_POSIX/24/arkui-x" ]; then
  echo "找不到 ArkUI-X SDK（$ARKUIX_SDK_HOME/24/arkui-x），请先下载 6.1.1.100 Release SDK"
  exit 1
fi

restore() {
  python scripts/cross_swap.py restore || true
}
trap restore EXIT

echo "==> 1/3 切换为跨平台构建配置"
python scripts/cross_swap.py apply

echo "==> 2/3 ace build apk（首次会下载 Gradle 与依赖，耗时较长）"
ace build apk

echo "==> 3/3 产物归档"
APK=".arkui-x/android/app/build/outputs/apk/release/app-release.apk"
if [ -f "$APK" ]; then
  mkdir -p release-out/android
  cp "$APK" "release-out/android/鹿晓南工作台-Android-1.0.2.apk"
  echo "已归档：release-out/android/鹿晓南工作台-Android-1.0.2.apk"
else
  find .arkui-x/android/app/build/outputs -name "*.apk" 2>/dev/null || true
fi
echo "完成。"