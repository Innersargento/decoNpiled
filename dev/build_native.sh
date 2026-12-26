#!/usr/bin/env bash
# Compila a biblioteca em C++ (native/). Uso: dev/build_native.sh <pasta de saida> [arm64|x86_64]
#
# arm64 e o R36S; x86_64 serve para tests/test_native.gd no PC. O compilador (zig) e o godot-cpp
# ficam em ~/.cache/deconpiled; a primeira vez demora alguns minutos. Precisa de git e uv.
set -euo pipefail

cd "$(dirname "$0")/.."
out=$(realpath -m "$1")
arch=${2:-arm64}
cache=${XDG_CACHE_HOME:-$HOME/.cache}/deconpiled/native
commit=7d69bf214ce5f4bd2a75ce9047f606bdd536e679  # godot-cpp com a API do 4.7
api=4.7
case $arch in
	arm64) target=aarch64-linux-gnu.2.27 cpu=cortex_a35 ;;  # glibc antiga: a dos sistemas do R36S
	x86_64) target=x86_64-linux-gnu.2.27 cpu=x86_64_v2 ;;
	*) echo "arquitetura desconhecida: $arch" >&2; exit 1 ;;
esac

mkdir -p "$cache" "$out"
export ZIG_GLOBAL_CACHE_DIR=$cache/zig ZIG_LOCAL_CACHE_DIR=$cache/zig
if [[ ! -x $cache/venv/bin/scons ]]; then
	uv venv -q --clear "$cache/venv"
	uv pip install -q --python "$cache/venv/bin/python" ziglang==0.17.1 scons
fi
zig=("$cache/venv/bin/python" -m ziglang)

# O scons do godot-cpp chama g++, gcc, ar e ranlib: aqui eles sao o zig.
tools=$cache/tools-$arch
mkdir -p "$tools"
for pair in g++:c++ gcc:cc ar:ar ranlib:ranlib; do
	flags=
	[[ $pair == g* ]] && flags="-target $target -mcpu=$cpu -ffp-contract=off"
	cat > "$tools/${pair%:*}" <<EOF
#!/bin/bash
export ZIG_GLOBAL_CACHE_DIR='$cache/zig' ZIG_LOCAL_CACHE_DIR='$cache/zig'
args=()
while ((\$#)); do
	case \$1 in
		-march=*|-static-libgcc) ;;
		--plugin) shift ;;  # so o ar e o ranlib do gcc conhecem
		*) args+=("\$1") ;;
	esac
	shift
done
exec '$cache/venv/bin/python' -m ziglang ${pair#*:} $flags "\${args[@]}"
EOF
	chmod +x "$tools/${pair%:*}"
done

cpp=$cache/godot-cpp-$arch
library=$cpp/bin/libgodot-cpp.linux.template_release.$arch.a
if [[ ! -f $library ]]; then
	if [[ ! -d $cpp ]]; then
		git init -q "$cpp"
		git -C "$cpp" fetch -q --depth 1 https://github.com/godotengine/godot-cpp "$commit"
		git -C "$cpp" checkout -q FETCH_HEAD
	fi
	(cd "$cpp" && PATH=$tools:$PATH "$cache/venv/bin/scons" -j"$(nproc)" platform=linux arch="$arch" \
		api_version=$api target=template_release)
fi

# -ffp-contract=off, aqui e no godot-cpp: juntar multiplicacao e soma numa conta so muda o
# arredondamento, e no arm64 o ninja se desviava 2 tiles do GDScript.
# nodelete: ao sair, o Godot descarrega a biblioteca antes de o sistema chamar o fim dela, e travava.
"${zig[@]}" c++ -target "$target" -mcpu="$cpu" -std=c++17 -O3 -fPIC -shared -ffp-contract=off -fno-exceptions \
	-I"$cpp/include" -I"$cpp/gen/include" -I"$cpp/gdextension" native/*.cpp "$library" \
	-Wl,-s -Wl,--gc-sections -Wl,-z,nodelete -o "$out/libdeconpiled.$arch.so"
cp native/deconpiled.gdextension "$out/"
ls -lh "$out/libdeconpiled.$arch.so"
