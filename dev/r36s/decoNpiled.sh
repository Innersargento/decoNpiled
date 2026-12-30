#!/bin/bash
# Abre o decoNpiled pelo PortMaster. Vai em /roms/ports, ao lado da pasta deconpiled.

XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
elif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then
  controlfolder="$XDG_DATA_HOME/PortMaster"
else
  controlfolder="/roms/ports/PortMaster"
fi
source "$controlfolder/control.txt"
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
get_controls

GAMEDIR="/$directory/ports/deconpiled"
CONFDIR="$GAMEDIR/conf"
godot_runtime="godot_4.7.1"
godot_executable="godot471.$DEVICE_ARCH"
weston_runtime="weston_pkg_0.2"
godot_dir=/tmp/godot
weston_dir=/tmp/weston

> "$GAMEDIR/log.txt" && exec > >(tee "$GAMEDIR/log.txt") 2>&1
$ESUDO mkdir -p "$CONFDIR" "$GAMEDIR/gamefile"
cd "$GAMEDIR"

# Monta um runtime do PortMaster, baixando-o se faltar (precisa de internet so nessa vez).
mount_runtime() {
  local file="$controlfolder/libs/$1.squashfs"
  $ESUDO mkdir -p "$2"
  if [ ! -f "$file" ]; then
    if [ ! -f "$controlfolder/harbourmaster" ]; then
      pm_message "This port requires the latest PortMaster: https://portmaster.games/"
      sleep 5
      exit 1
    fi
    pm_message "Downloading $1, this can take a few minutes..."
    $ESUDO "$controlfolder/harbourmaster" --quiet --no-check runtime_check "$1.squashfs"
  fi
  if [ ! -f "$file" ]; then
    pm_message "Missing runtime $1. Connect to the internet or copy it to $controlfolder/libs"
    sleep 8
    exit 1
  fi
  if [[ "$PM_CAN_MOUNT" != "N" ]]; then
    $ESUDO umount "$2" 2>/dev/null
  fi
  $ESUDO mount "$file" "$2"
}
mount_runtime "$weston_runtime" "$weston_dir"
mount_runtime "$godot_runtime" "$godot_dir"

# Fisica e efeitos em C++. Apagar a pasta native faz o jogo voltar ao GDScript.
native="$GAMEDIR/native/deconpiled.gdextension"
[ -f "$native" ] || native=""

$GPTOKEYB2 "godot471" -x > /dev/null 2>&1 &
pm_platform_helper "$godot_dir/$godot_executable"

# O Godot do runtime nao tem Vulkan: para ele o port traz o seu.
vulkan_godot="$GAMEDIR/vulkan/$godot_executable"

# Abre o jogo. Uso: run_game "<modo do westonwrap>" <executavel> <opcoes de video do Godot>
run_game() {
  local mode=$1 godot=$2
  shift 2
  $ESUDO env CRUSTY_BLOCK_INPUT=1 \
  "$weston_dir/westonwrap.sh" $mode \
  XDG_DATA_HOME="$CONFDIR" DECONPILED_IMPORT="$GAMEDIR/gamefile" DECONPILED_NATIVE="$native" \
  "$godot" \
  --resolution "${DISPLAY_WIDTH}x${DISPLAY_HEIGHT}" -f \
  "$@" --audio-driver ALSA --main-pack "$GAMEDIR/deconpiled.pck"
  $ESUDO "$weston_dir/westonwrap.sh" cleanup
}

# Os arquivos de app/renderer.gd. O crusty so conhece OpenGL ES; em Vulkan quem poe a imagem na tela
# e o proprio Weston. Se o Vulkan nao abrir, ou ninguem confirmar que ve a imagem, volta ao OpenGL.
userdir="$CONFDIR/godot/app_userdata/decoNpiled"
while true; do
  $ESUDO rm -f "$userdir/restart"
  if grep -q '^renderer/rendering_method="mobile"' "$userdir/renderer.cfg" 2>/dev/null; then
    run_game "drm gl kiosk system" "$vulkan_godot" --rendering-method mobile --rendering-driver vulkan
    if [ ! -f "$userdir/renderer_ok" ]; then
      echo "Vulkan was not confirmed, going back to OpenGL"
      $ESUDO rm -f "$userdir/renderer.cfg"
      # se o arquivo nao sai (cartao so de leitura), nao insiste
      [ -f "$userdir/renderer.cfg" ] && break
      continue
    fi
  else
    run_game "headless noop kiosk crusty_x11egl" "$godot_dir/$godot_executable" --rendering-driver opengl3_es
  fi
  [ -f "$userdir/restart" ] || break
done

if [[ "$PM_CAN_MOUNT" != "N" ]]; then
  $ESUDO umount "$weston_dir"
  $ESUDO umount "$godot_dir"
fi
pm_finish
