#!/usr/bin/env bash
# Gera o APK em build/. Uso: dev/build_apk.sh [Android|Emulador]
#
# Assina com dev/android/debug.keystore, uma chave de depuracao publica, sempre a mesma: com outra,
# o Android recusa a atualizacao. Nao serve para a Play Store. Nao mexe nas configuracoes do editor nem no SDK.
set -euo pipefail

cd "$(dirname "$0")/.."
preset=${1:-Android}
case $preset in
	Android) out=build/decoNpiled.apk ;;
	Emulador) out=build/emulador.apk ;;
	*) echo "preset desconhecido: $preset" >&2; exit 1 ;;
esac
godot=${GODOT:-$HOME/AppImage/godot.x86_64}
sdk=${ANDROID_HOME:-$HOME/Android/Sdk}
java=${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk}
key=$PWD/dev/android/debug.keystore
# O Godot 4.8 procura as versoes 36.1.0 e android-36. Sem Gradle ele so usa o apksigner, que e o
# mesmo na 36.0.0; da plataforma
# e do sdkmanager, so confere se existem.
wanted=36.1.0

tools=$(mktemp -d)
trap 'rm -rf "$tools"' EXIT
mkdir -p "$tools/sdk/build-tools" "$tools/sdk/platforms/android-36" "$tools/config/godot" build
[[ -d $sdk/cmdline-tools ]] || install -D /dev/null "$tools/sdk/cmdline-tools/latest/bin/sdkmanager"
for dir in "$sdk"/*; do
	[[ $(basename "$dir") =~ ^(build-tools|platforms)$ ]] || ln -s "$dir" "$tools/sdk/"
done
have=$wanted
[[ -d $sdk/build-tools/$have ]] || have=$(ls "$sdk/build-tools" | sort -V | tail -1)
ln -s "$sdk/build-tools/$have" "$tools/sdk/build-tools/$wanted"
cat > "$tools/config/godot/editor_settings-4.8.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$java"
export/android/android_sdk_path = "$tools/sdk"
export/android/debug_keystore = "$key"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
export/android/shutdown_adb_on_exit = false
EOF

export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$key
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
XDG_CONFIG_HOME="$tools/config" "$godot" --headless --path . --export-release "$preset" "$out"
"$sdk/build-tools/$have/apksigner" verify --verbose "$out" | head -4
ls -lh "$out"
