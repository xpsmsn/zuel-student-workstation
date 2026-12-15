#!/usr/bin/env bash
# 在 Mac 上构建 iOS 端（本脚本不能在 Windows 上运行）
#
# 前置条件（详见 docs/release/ios-build-guide.md）：
#   1. macOS + Xcode（含命令行工具）
#   2. ArkUI-X SDK 6.1.1.100（API 24）解压到 ~/Library/ArkUI-X/Sdk/24/arkui-x
#   3. ace 工具链在 PATH 上：export PATH="$HOME/Library/ArkUI-X/Sdk/24/arkui-x/toolchains/bin:$PATH"
#   4. JDK 17、Node.js 18+、ohpm（DevEco Studio for Mac 自带）
#   5. ace config 已设置 arkui-x-sdk / harmonyos-sdk / openharmony-sdk 等路径
#
# 用法：
#   bash scripts/build-ios.sh            # 真机 release（需签名证书）
#   bash scripts/build-ios.sh simulator  # 模拟器 debug（无需证书）
#   bash scripts/build-ios.sh nosign     # 真机不签名（仅验证编译）
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "$(uname)" != "Darwin" ]]; then
  echo "iOS 构建只能在 macOS 上进行。" >&2
  exit 1
fi

MODE="${1:-release}"
case "$MODE" in
  simulator) ACE_ARGS=(--debug --simulator) ;;
  nosign)    ACE_ARGS=(--release --nosign) ;;
  release)   ACE_ARGS=(--release) ;;
  *) echo "未知模式：$MODE（可选 simulator / nosign / release）" >&2; exit 1 ;;
esac

echo "==> 1/3 切换为跨平台构建配置"
python3 scripts/cross_swap.py apply
trap 'python3 scripts/cross_swap.py restore' EXIT

echo "==> 2/3 ace build ios ${ACE_ARGS[*]}"
ace build ios "${ACE_ARGS[@]}"

echo "==> 3/3 产物位置"
echo ".arkui-x/ios/build/ 下的 .app / .ipa（以 ace 输出为准）"
echo "完成。"