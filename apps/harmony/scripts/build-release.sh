#!/usr/bin/env bash
# 打上架包：生成 .app（App Pack）并用发布证书 + 发布 Profile 签名。
#
# 用法：在 Git Bash 中进入本脚本所在目录后执行
#   bash build-release.sh
#
# 需要的材料（放在 signing/release/ 下，均不要提交到版本库）：
#   release.p12        发布证书对应的密钥库（生成 CSR 时本地生成）
#   release.cer        AGC「证书」页下载的发布证书
#   profile.p7b        AGC「Profile」页下载的发布 Profile（类型 Release）
#   password.txt       密钥库密码与密钥密码（本脚本假定两者相同）
#   alias.txt          密钥别名
#
# 产物：release-out/luxiaonan-workstation-<版本号>-release.app

set -e
cd "$(dirname "$0")/.."
PROJECT_DIR="$(pwd)"

SIGN_DIR="signing/release"
STORE_FILE="$SIGN_DIR/release.p12"
CERT_FILE="$SIGN_DIR/release.cer"
PROFILE_FILE="$SIGN_DIR/profile.p7b"
PWD_FILE="$SIGN_DIR/password.txt"
ALIAS_FILE="$SIGN_DIR/alias.txt"
OUT_DIR="release-out"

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
export DEVECO_SDK_HOME="$SDK_HOME"
export PATH="$SDK_HOME/default/openharmony/toolchains:$DEVECO_DIR/tools/hvigor/bin:$DEVECO_DIR/tools/ohpm/bin:$DEVECO_DIR/jbr/bin:$PATH"
JAVA="$DEVECO_DIR/jbr/bin/java"

echo "==> 检查签名材料"
MISSING=""
[ -f "$STORE_FILE" ] || MISSING="$MISSING $STORE_FILE"
[ -f "$CERT_FILE" ] || MISSING="$MISSING $CERT_FILE"
[ -f "$PROFILE_FILE" ] || MISSING="$MISSING $PROFILE_FILE"
[ -f "$PWD_FILE" ] || MISSING="$MISSING $PWD_FILE"
[ -f "$ALIAS_FILE" ] || MISSING="$MISSING $ALIAS_FILE"
if [ -n "$MISSING" ]; then
  echo "缺少签名材料：$MISSING"
  echo
  echo "准备步骤："
  echo "  1. DevEco Studio：Build > Generate Key and CSR，生成 release.p12 与 .csr"
  echo "  2. 开发者中心 - 证书：用 .csr 申请发布证书，下载 release.cer"
  echo "  3. 开发者中心 - Profile：新建 Release 类型 Profile，绑定包名与发布证书，下载 profile.p7b"
  echo "  4. 把密钥库密码写入 $PWD_FILE，密钥别名写入 $ALIAS_FILE"
  exit 1
fi

VERSION="$(grep '\"versionName\"' AppScope/app.json5 | head -1 | sed 's/.*: *\"//; s/\".*//')"
NAME="luxiaonan-workstation-$VERSION-release.app"

echo "==> 1/3 构建 .app（Release，版本 $VERSION）"
hvigorw assembleApp --mode project -p product=default -p buildMode=release --no-daemon

UNSIGNED="$(ls build/outputs/default/*-unsigned.app 2>/dev/null | head -1)"
if [ -z "$UNSIGNED" ]; then
  echo "没有找到未签名的 .app，构建可能失败"
  exit 1
fi
echo "    未签名包：$UNSIGNED"

echo "==> 2/3 用发布证书签名"
mkdir -p "$OUT_DIR"
PASSWORD="$(tr -d '\r\n' < "$PWD_FILE")"
KEY_ALIAS="$(tr -d '\r\n' < "$ALIAS_FILE")"
"$JAVA" -jar "$SIGN_TOOL" sign-app \
  -keyAlias "$KEY_ALIAS" -keyPwd "$PASSWORD" \
  -keystoreFile "$STORE_FILE" -keystorePwd "$PASSWORD" \
  -appCertFile "$CERT_FILE" -profileFile "$PROFILE_FILE" \
  -inFile "$UNSIGNED" -outFile "$OUT_DIR/$NAME" \
  -signAlg SHA256withECDSA -mode localSign

echo "==> 3/3 完成"
ls -lh "$OUT_DIR/$NAME"
echo
echo "这个 .app 就是上传到 AGC「软件包管理」的文件。"
echo "上传后先看「合法性检测」，再点「上架自检」，两项都过再提交审核。"
