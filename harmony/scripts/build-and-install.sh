#!/usr/bin/env bash
# 一键构建、签名并安装到手机或模拟器。
# 用法：在 Git Bash 中进入本脚本所在目录后执行  bash build-and-install.sh [设备序列号]
# 设备序列号可用 hdc list targets 查看；不传时安装到唯一连接的设备。

set -e
cd "$(dirname "$0")/.."
PROJECT_DIR="$(pwd)"
# 自动查找开发工具的安装位置（依次尝试环境变量、新位置、旧位置）
DEVECO_DIR=""
for c in "${DEVECO_SDK_HOME%/sdk}" "/d/Develop/DevEco Studio" "/c/Program Files/Huawei/DevEco Studio"; do
  if [ -n "$c" ] && [ -f "$c/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar" ]; then
    DEVECO_DIR="$c"
    break
  fi
done
if [ -z "$DEVECO_DIR" ]; then
  echo "没有找到 DevEco Studio，请先安装，或设置环境变量 DEVECO_SDK_HOME"
  exit 1
fi
SDK_HOME="$DEVECO_DIR/sdk"
SIGN_TOOL="$SDK_HOME/default/openharmony/toolchains/lib/hap-sign-tool.jar"
export PATH="$SDK_HOME/default/openharmony/toolchains:$DEVECO_DIR/tools/hvigor/bin:$DEVECO_DIR/tools/node:$DEVECO_DIR/tools/ohpm/bin:$DEVECO_DIR/jbr/bin:$PATH"
JAVA="$DEVECO_DIR/jbr/bin/java"
UNSIGNED="entry/build/default/outputs/default/entry-default-unsigned.hap"
SIGNED="signing/luxiaonan-workstation-debug-signed.hap"
KEY_ALIAS="lxndebug"
STORE_FILE="signing/lxn-debug.p12"
CERT_FILE="signing/luxiaonan-debug.cer"
PROFILE_FILE="signing/luxiaonan-debug-profile.p7b"
BUNDLE_NAME="com.luxiaonan.counselorworkstation"
ABILITY_NAME="EntryAbility"
# 签名密码保存在 signing/password.txt 中（该文件不要外传）
PASSWORD="$(tr -d '\r\n' < signing/password.txt)"

echo "==> 1/4 构建应用包"
export DEVECO_SDK_HOME="$SDK_HOME"
hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon

echo "==> 2/4 签名"
"$JAVA" -jar "$SIGN_TOOL" sign-app -keyAlias "$KEY_ALIAS" -keyPwd "$PASSWORD" \
  -keystoreFile "$STORE_FILE" -keystorePwd "$PASSWORD" \
  -appCertFile "$CERT_FILE" -profileFile "$PROFILE_FILE" \
  -inFile "$UNSIGNED" -outFile "$SIGNED" -signAlg SHA256withECDSA -mode localSign

echo "==> 3/4 安装"
DEVICE_ARG=""
if [ -n "$1" ]; then
  DEVICE_ARG="-t $1"
fi
hdc $DEVICE_ARG install -r "$SIGNED"

echo "==> 4/4 打开应用"
hdc $DEVICE_ARG shell aa start -a "$ABILITY_NAME" -b "$BUNDLE_NAME"

echo "完成。应用已安装并打开。"
