#!/usr/bin/env bash
# 鹿晓南工作台 · 安卓 WebView 壳构建脚本（不依赖 Gradle / AndroidX / 任何 .so）
# 依赖：Android SDK（aapt2 / zipalign / apksigner / d8）+ JDK 17
set -euo pipefail

cd "$(dirname "$0")"

SDK="${ANDROID_HOME:-D:/Android/sdk}"
BT="${BUILD_TOOLS:-$SDK/build-tools/30.0.3}"
PLATFORM="${ANDROID_PLATFORM:-$SDK/platforms/android-33}"
JAVA_HOME="${JAVA_HOME:-D:/Develop/jdk-17}"
JAVA="$JAVA_HOME/bin/java"
JAVAC="$JAVA_HOME/bin/javac"
KS="${KEYSTORE:-$HOME/.android/debug.keystore}"

OUT=build
APK_NAME="${APK_NAME:-鹿晓南工作台-Android-WebView.apk}"

[ -x "$JAVAC" ] || { echo "找不到 javac：$JAVAC"; exit 1; }
[ -f "$PLATFORM/android.jar" ] || { echo "找不到 android.jar：$PLATFORM"; exit 1; }
[ -f "$BT/lib/d8.jar" ] || { echo "找不到 d8.jar：$BT/lib"; exit 1; }

mkdir -p "$OUT/gen" "$OUT/classes" "$OUT/dex" assets
cp -f ../../shared/workstation.html assets/workstation.html

echo "==> 1/6 aapt2 编译资源"
"$BT/aapt2.exe" compile --dir res -o "$OUT/res.zip"

echo "==> 2/6 aapt2 链接清单"
"$BT/aapt2.exe" link \
  -o "$OUT/base.apk" \
  -I "$PLATFORM/android.jar" \
  --manifest AndroidManifest.xml \
  -R "$OUT/res.zip" \
  --auto-add-overlay \
  -A assets \
  --java "$OUT/gen" \
  --min-sdk-version 21 \
  --target-sdk-version 33 \
  --version-code 2004011 \
  --version-name 2.4.11

echo "==> 3/6 javac"
find java "$OUT/gen" -name '*.java' > "$OUT/sources.txt"
"$JAVAC" -encoding UTF-8 -source 8 -target 8 -g:none -nowarn \
  -bootclasspath "$PLATFORM/android.jar" \
  -d "$OUT/classes" \
  @"$OUT/sources.txt"

echo "==> 4/6 d8"
find "$OUT/classes" -name '*.class' > "$OUT/classes.txt"
"$JAVA" -cp "$BT/lib/d8.jar" com.android.tools.r8.D8 \
  --release --min-api 21 --lib "$PLATFORM/android.jar" \
  --output "$OUT/dex" @"$OUT/classes.txt"

echo "==> 5/6 打包 dex"
python - "$OUT/base.apk" "$OUT/dex/classes.dex" <<'PY'
import sys, zipfile, shutil
apk, dex = sys.argv[1], sys.argv[2]
tmp = apk + ".tmp"
with zipfile.ZipFile(apk, 'r') as zin, zipfile.ZipFile(tmp, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as zout:
    for item in zin.infolist():
        data = zin.read(item.filename)
        zout.writestr(item, data)
    zout.write(dex, 'classes.dex')
shutil.move(tmp, apk)
PY

echo "==> 6/6 对齐与签名"
"$BT/zipalign.exe" -f -p 4 "$OUT/base.apk" "$OUT/aligned.apk"
"$JAVA" -jar "$BT/lib/apksigner.jar" sign \
  --ks "$KS" --ks-pass pass:android --key-pass pass:android \
  --ks-key-alias androiddebugkey --min-sdk-version 21 \
  --out "$APK_NAME" "$OUT/aligned.apk"

"$JAVA" -jar "$BT/lib/apksigner.jar" verify --print-certs "$APK_NAME" | head -4

ls -lh "$APK_NAME"
echo "完成：$(pwd)/$APK_NAME"
