#!/usr/bin/env bash
# Gera build/deconpiled-r36s.zip, um port do PortMaster para o R36S e parecidos (aarch64).
#
# O PortMaster nao tem o Godot 4.8; o runtime mais novo e o 4.7.1, e o .pck precisa ser feito com a
# mesma versao. Por isso exporta uma copia do projeto com o editor 4.7.1, baixado na primeira vez.
set -euo pipefail

cd "$(dirname "$0")/.."
version=4.7.1
name=Godot_v$version-stable_linux.x86_64
cache=${XDG_CACHE_HOME:-$HOME/.cache}/deconpiled
godot=${GODOT_R36S:-$cache/$name}
out=$PWD/build/deconpiled-r36s.zip

if [[ ! -x $godot ]]; then
	mkdir -p "$cache"
	curl -fL -o "$cache/godot.zip" \
		"https://github.com/godotengine/godot/releases/download/$version-stable/$name.zip"
	python3 -m zipfile -e "$cache/godot.zip" "$cache"
	rm "$cache/godot.zip"
	chmod +x "$godot"
fi

# O Godot do PortMaster foi compilado sem Vulkan: o modo Vulkan usa o template oficial, que vai no zip.
# Ele vem num arquivo de 1,2 GB com todos os templates; so o do arm64 fica no cache.
template=$cache/godot-$version-linux_release.arm64
if [[ ! -s $template ]]; then
	mkdir -p "$cache/templates"
	templates=Godot_v$version-stable_export_templates.tpz
	base=https://github.com/godotengine/godot/releases/download/$version-stable
	(cd "$cache/templates" &&
		curl -fL --retry 3 --remote-name-all "$base/$templates" "$base/SHA512-SUMS.txt" &&
		grep " $templates\$" SHA512-SUMS.txt | sha512sum -c &&
		unzip -qoj "$templates" templates/linux_release.arm64)
	mv "$cache/templates/linux_release.arm64" "$template"
	rm -rf "$cache/templates"
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/project" "$work/zip/deconpiled/gamefile" "$work/home" build
# So o que o git conhece ou conheceria: nunca os arquivos originais do jogo.
git ls-files -z --cached --others --exclude-standard | tar --null -T - -cf - | tar -xf - -C "$work/project"
sed -i 's/PackedStringArray("4\.8"/PackedStringArray("4.7"/' "$work/project/project.godot"

dev/build_native.sh "$work/zip/deconpiled/native" arm64

export XDG_DATA_HOME=$work/home XDG_CONFIG_HOME=$work/home XDG_CACHE_HOME=$work/home
"$godot" --headless --path "$work/project" --import
"$godot" --headless --path "$work/project" --export-pack R36S "$work/zip/deconpiled/deconpiled.pck"
[[ -s $work/zip/deconpiled/deconpiled.pck ]]

install -m 755 dev/r36s/decoNpiled.sh "$work/zip/"
install -D -m 755 "$template" "$work/zip/deconpiled/vulkan/godot471.aarch64"
install -m 644 dev/r36s/port.json "$work/zip/deconpiled/"
install -m 644 dev/r36s/README.txt "$work/zip/deconpiled/gamefile/"
rm -f "$out"
(cd "$work/zip" && python3 -m zipfile -c "$out" decoNpiled.sh deconpiled)
ls -lh "$out"
