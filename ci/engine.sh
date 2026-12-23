#!/bin/sh
# The official Godot of the version the game is made with, checked against the sums of the release.
set -e
v="$1"
from="https://github.com/godotengine/godot/releases/download/$v"
case "$(uname -s)" in
  Linux) bin="Godot_v${v}_linux.x86_64"; zip="$bin.zip"; as=godot ;;
  *)     bin="Godot_v${v}_win64.exe"; zip="$bin.zip"; as=godot.exe ;;
esac
mkdir -p "$HOME/engine"
cd "$HOME/engine"
curl -sSfL --retry 3 -o "$zip" "$from/$zip"
curl -sSfL --retry 3 -o sums.txt "$from/SHA512-SUMS.txt"
grep " $zip\$" sums.txt | sha512sum -c -
unzip -q -o "$zip"
mv "$bin" "$as"
rm "$zip" sums.txt
