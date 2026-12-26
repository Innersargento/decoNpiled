#!/usr/bin/env bash
# Grava a versao no projeto e nos presets. Uso: dev/set_version.sh <versao> <codigo>
# O codigo e o numero que o Android compara: so instala por cima se for maior ou igual.
set -euo pipefail

cd "$(dirname "$0")/.."
version=$1
code=$2
[[ $version =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || { echo "versao invalida: $version (use 1.1 ou 1.1.0)" >&2; exit 1; }
[[ $code =~ ^[0-9]+$ ]] || { echo "codigo invalido: $code" >&2; exit 1; }
sed -i "s|^config/version=.*|config/version=\"$version\"|" project.godot
sed -i "s|^version/name=.*|version/name=\"$version\"|; s|^version/code=.*|version/code=$code|" export_presets.cfg
grep -q "^config/version=\"$version\"" project.godot
grep -q "^version/code=$code$" export_presets.cfg
