#!/bin/sh
# Render a scene to PNG. Usage: godot/shot.sh res://view/demo_ship.tscn /tmp/out.png [extra args...]
# The scene's script must save the image to the first user argument, then quit.
cd "$(dirname "$0")"
G="${GODOT:-$(sh ./get_godot.sh)}"
S=$1; shift
flock .import.lock "$G" --headless --path . --import >/dev/null 2>&1
timeout 150 xvfb-run -a -s "-screen 0 1280x800x24" "$G" --path . --audio-driver Dummy --resolution 1280x800 "$S" -- "$@" 2>&1 | grep -v "^$"
