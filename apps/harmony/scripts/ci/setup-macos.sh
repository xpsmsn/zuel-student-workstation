#!/usr/bin/env bash
# 在 macOS（GitHub Actions macos-14/15 arm64 运行器或本机 Mac）上安装 ArkUI-X iOS 构建环境。
# 幂等：已装好的部分自动跳过，可配合 actions/cache 使用。
#
# 安装布局（$ROOT = ~/arkui-x-ci）：
#   Sdk/24/arkui-x          ArkUI-X SDK 6.1.1.100 Release (mac arm64)
#   ohos-sdk/26/{ets,js,toolchains}   OpenHarmony SDK 26.0.0.38 (mac arm64)
#   source-shim/            ace --source-dir 垫片（强制引擎路径，绕过版本推断表）
#   ohpm-shim/bin/ohpm      最小 ohpm 替身（本工程 oh-package 无三方依赖）
#   deveco-shim/Contents/   DevEco 布局替身：sdk/default/{sdk-pkg.json,openharmony,hms} + tools/hvigor/bin/hvigorw
#                           （ace 读 sdk-pkg.json 定 API 版本；hms 用最小 ScanKit 声明替身，本工程仅动态引用）
#
# 依赖：Xcode（运行器预装）、JDK 17（JAVA_HOME）、Node 18+（setup-node 提供）
set -euo pipefail

ROOT="${ARKUIX_CI_ROOT:-$HOME/arkui-x-ci}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LICENSES="$SCRIPT_DIR/licenses"

ARKUIX_URL="https://contentcenter-drcn.dbankcdn.com/pub_1/DevEcoSpace_1_900_9/8e/v3/y0pp6BviSuewxZ7RlckZ0Q/himCFIF5Sn2VVQpVdS9VMQ.zip"
ARKUIX_SHA="acc914e6d7a1922fe046fd93e79a86aa3b87c51d68d577c38853df7669fd8729"
OH_ETS_URL="https://contentcenter-drcn.dbankcdn.com/pub_1/DevEcoSpace_1_900_9/ed/v3/P6t1TUSwT-KrknHbzlLc2Q/sG18b1drQ-iULZdEL1UkBA.zip"
OH_ETS_SHA="b2c980ee858d8516acb361b489425c9c1347b776bdc6baf682d5043619f9ccb4"
OH_JS_URL="https://contentcenter-drcn.dbankcdn.com/pub_1/DevEcoSpace_1_900_9/2e/v3/canM1FWcTBe3JvTF8RPTOg/W7sbLUDDSoyCFWRneflYEA.zip"
OH_JS_SHA="c084afa6e4340d85ac5985b14a95c8d33847c2200719ed85a5e9839492734f86"
OH_TC_URL="https://contentcenter-drcn.dbankcdn.com/pub_1/DevEcoSpace_1_900_9/aa/v3/Lw2Tvmh7RXmbmdLwodaQRg/U1cTt_VnTZqImnK-HjGYFg.zip"
OH_TC_SHA="cb751d4d79fa24fcf74b95d6e82c5ac32eed37f6463653f493b44d6cb2e0d3fa"

mkdir -p "$ROOT" "$ROOT/dl"

fetch() { # url sha dest；.com 国际域名优先，失败回退 .cn；断点续传 + 全错误重试
  local url="$1" sha="$2" dest="$3"
  if [ -f "$dest" ]; then
    echo "已存在：$dest"
    return
  fi
  local u got
  for u in "$url" "${url/dbankcdn.com/dbankcdn.cn}"; do
    echo "下载：$u"
    if curl -fL --retry 8 --retry-all-errors --retry-delay 5 --connect-timeout 30 \
         --speed-limit 10240 --speed-time 60 -C - -o "$dest.part" "$u"; then
      got="$(shasum -a 256 "$dest.part" | awk '{print $1}')"
      if [ "$got" = "$sha" ]; then
        mv "$dest.part" "$dest"
        return
      fi
      echo "校验失败：期望 $sha 实得 $got，换源重试" >&2
      rm -f "$dest.part"
    else
      echo "下载失败，换源重试" >&2
    fi
  done
  echo "两个源都失败：$dest" >&2
  exit 1
}

# 解压 zip 到目标目录；兼容「zip 内带一层同名目录」与「直接是内容」两种结构
extract() { # zip dest component_name
  local zip="$1" dest="$2" name="$3"
  if [ -d "$dest" ] && [ -n "$(ls -A "$dest" 2>/dev/null)" ]; then
    echo "已解压：$dest"
    return
  fi
  local tmp
  tmp="$(mktemp -d)"
  unzip -q "$zip" -d "$tmp"
  mkdir -p "$dest"
  if [ -d "$tmp/$name" ]; then
    cp -R "$tmp/$name/." "$dest/"
  else
    cp -R "$tmp/." "$dest/"
  fi
  rm -rf "$tmp"
}

echo "==> 1/6 ArkUI-X SDK 6.1.1.100 (mac arm64)"
fetch "$ARKUIX_URL" "$ARKUIX_SHA" "$ROOT/dl/arkui-x-mac.zip"
if [ ! -f "$ROOT/Sdk/24/arkui-x/arkui-x.json" ]; then
  tmp="$(mktemp -d)"
  unzip -q "$ROOT/dl/arkui-x-mac.zip" -d "$tmp"
  found="$(find "$tmp" -maxdepth 3 -name arkui-x.json | head -1)"
  if [ -z "$found" ]; then
    echo "zip 内找不到 arkui-x.json" >&2
    exit 1
  fi
  mkdir -p "$ROOT/Sdk/24"
  mv "$(dirname "$found")" "$ROOT/Sdk/24/arkui-x"
  rm -rf "$tmp"
fi

echo "==> 2/6 OpenHarmony SDK 26.0.0.38 (ets/js/toolchains)"
fetch "$OH_ETS_URL" "$OH_ETS_SHA" "$ROOT/dl/oh-ets.zip"
fetch "$OH_JS_URL" "$OH_JS_SHA" "$ROOT/dl/oh-js.zip"
fetch "$OH_TC_URL" "$OH_TC_SHA" "$ROOT/dl/oh-toolchains.zip"
extract "$ROOT/dl/oh-ets.zip" "$ROOT/ohos-sdk/26/ets" ets
extract "$ROOT/dl/oh-js.zip" "$ROOT/ohos-sdk/26/js" js
extract "$ROOT/dl/oh-toolchains.zip" "$ROOT/ohos-sdk/26/toolchains" toolchains

echo "==> 3/6 许可文件（Apache-2.0 / SDK 许可，文本随仓库分发）"
mkdir -p "$ROOT/Sdk/licenses" "$ROOT/ohos-sdk/licenses"
cp "$LICENSES/ArkUI-X-SDK" "$ROOT/Sdk/licenses/ArkUI-X-SDK"
cp "$LICENSES/ArkUI-X-SDK" "$ROOT/Sdk/licenses/LICENSE"
( cd "$ROOT/Sdk/licenses" && shasum -a 256 LICENSE | awk '{print $1}' > LICENSE.sha256 && shasum -a 256 ArkUI-X-SDK | awk '{print $1}' > ArkUI-X-SDK.sha256 )
cp "$LICENSES/HarmonyOS-SDK" "$ROOT/ohos-sdk/licenses/HarmonyOS-SDK"
( cd "$ROOT/ohos-sdk/licenses" && shasum -a 256 HarmonyOS-SDK | awk '{print $1}' > HarmonyOS-SDK.sha256 )

echo "==> 4/6 source-shim（强制 ace 使用 Sdk/24 引擎）"
mkdir -p "$ROOT/source-shim/build" "$ROOT/source-shim/out/arkui-x/arkui-x"
printf '#!/bin/sh\n# placeholder for ace source-dir validation\n' > "$ROOT/source-shim/build/prebuilts_download.sh"
chmod +x "$ROOT/source-shim/build/prebuilts_download.sh"
for p in mac darwin windows linux; do
  mkdir -p "$ROOT/source-shim/out/arkui-x/arkui-x/$p"
  ln -sfn "$ROOT/Sdk/24/arkui-x" "$ROOT/source-shim/out/arkui-x/arkui-x/$p/arkui-x"
done

echo "==> 5/7 hvigor（npm 全局）+ ohpm 替身"
if ! grep -q "repo.harmonyos.com/npm" "$HOME/.npmrc" 2>/dev/null; then
  printf '@ohos:registry=https://repo.harmonyos.com/npm/\n' >> "$HOME/.npmrc"
fi
if ! command -v hvigor >/dev/null 2>&1; then
  npm install -g @ohos/hvigor@6.26.22 --registry=https://repo.harmonyos.com/npm/
fi
mkdir -p "$ROOT/ohpm-shim/bin"
# ace 读 {ohpm-dir}/package.json 判断 ohpm 版本（要求主版本 >= 6）
printf '{\n  "name": "@ohos/ohpm",\n  "version": "6.0.1"\n}\n' > "$ROOT/ohpm-shim/package.json"
cat > "$ROOT/ohpm-shim/bin/ohpm" <<'EOF'
#!/usr/bin/env bash
# 最小 ohpm 替身：本工程 oh-package.json5 依赖为空，install 只需建 oh_modules。
# 若将来引入三方依赖，请改装官方 ohpm（DevEco Studio 或 Command Line Tools 自带）。
cmd="${1:-}"
case "$cmd" in
  install) mkdir -p oh_modules; echo "ohpm-shim: install ok (no dependencies)";;
  -v|--version) echo "0.0.0-shim";;
  *) echo "ohpm-shim: 忽略命令 $cmd";;
esac
EOF
chmod +x "$ROOT/ohpm-shim/bin/ohpm"

echo "==> 6/7 DevEco 布局替身（sdk-pkg.json + openharmony + 最小 hms）"
DEVECO="$ROOT/deveco-shim/Contents"
mkdir -p "$DEVECO/sdk/default" "$DEVECO/tools/hvigor/bin" "$DEVECO/MacOS"
# ace config 校验 DevEco 路径时要求 Contents/MacOS/devecostudio 可执行文件存在
printf '#!/bin/sh\necho "deveco-shim: 仅用于 CI 构建，不是真正的 DevEco Studio" >&2\nexit 1\n' > "$DEVECO/MacOS/devecostudio"
chmod +x "$DEVECO/MacOS/devecostudio"
cp "$SCRIPT_DIR/sdk-pkg.json" "$DEVECO/sdk/default/sdk-pkg.json"
ln -sfn "$ROOT/ohos-sdk/26" "$DEVECO/sdk/default/openharmony"
mkdir -p "$DEVECO/sdk/default/hms"
cp -R "$SCRIPT_DIR/hms-stub/ets" "$DEVECO/sdk/default/hms/ets"
mkdir -p "$DEVECO/sdk/licenses"
cp "$LICENSES/HarmonyOS-SDK" "$DEVECO/sdk/licenses/HarmonyOS-SDK"
( cd "$DEVECO/sdk/licenses" && shasum -a 256 HarmonyOS-SDK | awk '{print $1}' > HarmonyOS-SDK.sha256 )
# ace 在 API>=12 时强制用「DevEco 集成 hvigorw」；这里委托给 npm 全局 hvigor
cat > "$DEVECO/tools/hvigor/bin/hvigorw" <<'EOF'
#!/usr/bin/env bash
exec hvigor "$@"
EOF
chmod +x "$DEVECO/tools/hvigor/bin/hvigorw"

echo "==> 7/7 ace config"
export PATH="$ROOT/Sdk/24/arkui-x/toolchains/bin:$ROOT/ohpm-shim/bin:$PATH"
NODE_DIR="$(dirname "$(command -v node)")"
ace config --nodejs-dir "$NODE_DIR"
ace config --java-sdk "${JAVA_HOME:?需要 setup-java 提供 JAVA_HOME}"
ace config --ohpm-dir "$ROOT/ohpm-shim"
ace config --arkui-x-sdk "$ROOT/Sdk"
ace config --openharmony-sdk "$ROOT/ohos-sdk"
ace config --harmonyos-sdk "$DEVECO/sdk"
ace config --deveco-studio-path "$ROOT/deveco-shim"
ace config --source-dir "$ROOT/source-shim"

echo "环境就绪。构建时请导出："
echo "  export ARKUIX_SDK_HOME=$ROOT/Sdk"
echo "  export PATH=\"$ROOT/Sdk/24/arkui-x/toolchains/bin:$ROOT/ohpm-shim/bin:\$PATH\""