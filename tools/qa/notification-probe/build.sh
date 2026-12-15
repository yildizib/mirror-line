#!/usr/bin/env bash
set -euo pipefail

sdk=${ANDROID_HOME:?Set ANDROID_HOME to the Android SDK root}
tools="$sdk/build-tools/37.0.0"
platform="$sdk/platforms/android-36/android.jar"
source_dir=$(cd "$(dirname "$0")" && pwd)
output=${1:?Pass a new directory for disposable probe APKs}
mkdir "$output"
output=$(cd "$output" && pwd)
mkdir "$output/classes" "$output/dex"

javac --release 11 -Xlint:all -classpath "$platform" -d "$output/classes" "$source_dir"/*.java
"$tools/d8" --lib "$platform" --min-api 28 --output "$output/dex" \
    "$output"/classes/mirrorline/probe/*.class
keytool -genkeypair -keystore "$output/probe.jks" -storepass android \
    -keypass android -alias probe -keyalg RSA -validity 2 -dname 'CN=MirrorLine Local Probe'

for variant in publisher listener; do
    "$tools/aapt2" link -I "$platform" --manifest "$source_dir/$variant.xml" -o "$output/$variant-unsigned.apk"
    zip -q -j "$output/$variant-unsigned.apk" "$output/dex/classes.dex"
    "$tools/zipalign" -f 4 "$output/$variant-unsigned.apk" "$output/$variant-aligned.apk"
    "$tools/apksigner" sign --ks "$output/probe.jks" --ks-pass pass:android \
        --out "$output/$variant.apk" "$output/$variant-aligned.apk"
    "$tools/apksigner" verify "$output/$variant.apk"
done
