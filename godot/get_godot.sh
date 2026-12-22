#!/bin/sh
# Download the pinned Godot build for Linux and print its path.
set -e
V=4.7.2-stable
D="${GODOT_DIR:-$HOME/.local/share/godot-bin}"
B="$D/Godot_v${V}_linux.x86_64"
if [ ! -x "$B" ]; then
  mkdir -p "$D"
  curl -fsSL -o "$D/g.zip" "https://github.com/godotengine/godot/releases/download/$V/Godot_v${V}_linux.x86_64.zip"
  unzip -qo "$D/g.zip" -d "$D" && rm "$D/g.zip"
fi
echo "$B"
