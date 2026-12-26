#!/usr/bin/env bash
# Gera build/decoNpiled-linux.zip e build/decoNpiled-windows.zip (x86_64).
# Precisa dos modelos de exportacao do Godot 4.8. GODOT aponta para o editor.
set -euo pipefail

cd "$(dirname "$0")/.."
godot=${GODOT:-$HOME/AppImage/godot.x86_64}
out=$PWD/build
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out" "$work/linux" "$work/windows"

"$godot" --headless --path . --export-release Linux "$work/linux/decoNpiled.x86_64"
"$godot" --headless --path . --export-release Windows "$work/windows/decoNpiled.exe"
# O Godot pode terminar sem erro e sem arquivo.
[[ -s $work/linux/decoNpiled.x86_64 && -s $work/windows/decoNpiled.exe ]]
chmod +x "$work/linux/decoNpiled.x86_64"

for system in linux windows; do
	rm -f "$out/decoNpiled-$system.zip"
	(cd "$work/$system" && python3 -m zipfile -c "$out/decoNpiled-$system.zip" decoNpiled.*)
done
ls -lh "$out"/decoNpiled-*.zip
