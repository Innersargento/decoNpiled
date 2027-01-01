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

$ESUDO env CRUSTY_BLOCK_INPUT=1 \
"$weston_dir/westonwrap.sh" headless noop kiosk crusty_x11egl \
XDG_DATA_HOME="$CONFDIR" DECONPILED_IMPORT="$GAMEDIR/gamefile" DECONPILED_NATIVE="$native" \
"$godot_dir/$godot_executable" \
--resolution "${DISPLAY_WIDTH}x${DISPLAY_HEIGHT}" -f \
--rendering-driver opengl3_es --audio-driver ALSA --main-pack "$GAMEDIR/deconpiled.pck"

$ESUDO "$weston_dir/westonwrap.sh" cleanup
if [[ "$PM_CAN_MOUNT" != "N" ]]; then
  $ESUDO umount "$weston_dir"
  $ESUDO umount "$godot_dir"
fi
pm_finish
