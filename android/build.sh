#!/usr/bin/env bash
# 在 GitHub Actions（ubuntu）上用 Android SDK 自带工具直接编译 APK，无需 Gradle
set -euo pipefail

echo "== 环境 =="
java -version
echo "ANDROID_HOME=$ANDROID_HOME"
SDK="${ANDROID_HOME:-$ANDROID_SDK_ROOT}"

BT="$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)"
PLATFORM="$(ls -d "$SDK"/platforms/* | sort -V | tail -1)"
echo "build-tools: $BT"
echo "platform: $PLATFORM"

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/out"
BUILD="$ROOT/build"
rm -rf "$OUT" "$BUILD"
mkdir -p "$OUT" "$BUILD/res" "$BUILD/gen" "$BUILD/obj" "$BUILD/dex"

echo "== 编译资源 =="
"$BT/aapt2" compile --dir "$ROOT/res" -o "$BUILD/res.zip"

echo "== 链接资源与清单 =="
"$BT/aapt2" link \
  -o "$BUILD/base.apk" \
  -I "$PLATFORM/android.jar" \
  --manifest "$ROOT/AndroidManifest.xml" \
  -R "$BUILD/res.zip" \
  --java "$BUILD/gen" \
  --min-sdk-version 21 \
  --target-sdk-version 34 \
  --auto-add-overlay

echo "== 编译 Java =="
javac -source 1.8 -target 1.8 -encoding UTF-8 \
  -bootclasspath "$PLATFORM/android.jar" \
  -d "$BUILD/obj" \
  "$ROOT/src/com/zzc/zhikao/MainActivity.java" \
  "$BUILD/gen/com/zzc/zhikao/R.java"

echo "== 生成 dex =="
"$BT/d8" --release --lib "$PLATFORM/android.jar" --output "$BUILD/dex" $(find "$BUILD/obj" -name '*.class')

echo "== 打包 =="
cp "$BUILD/base.apk" "$BUILD/unsigned.apk"
cd "$BUILD"
zip -q -j unsigned.apk dex/classes.dex

echo "== 对齐 =="
"$BT/zipalign" -f -p 4 unsigned.apk aligned.apk

echo "== 签名（自动生成 keystore）=="
keytool -genkeypair -v \
  -keystore "$BUILD/zhikao.jks" \
  -alias zhikao \
  -storepass zhikao123 \
  -keypass zhikao123 \
  -dname "CN=zhikao, OU=study, O=zzc, L=Guangxi, C=CN" \
  -keyalg RSA -keysize 2048 -validity 10000 >/dev/null 2>&1

"$BT/apksigner" sign \
  --ks "$BUILD/zhikao.jks" \
  --ks-pass pass:zhikao123 \
  --key-pass pass:zhikao123 \
  --out "$OUT/职教刷题-v2.0.3.apk" \
  aligned.apk

echo "== 结果 =="
ls -lh "$OUT"
"$BT/apksigner" verify --print-certs "$OUT/职教刷题-v2.0.3.apk" | head -5
