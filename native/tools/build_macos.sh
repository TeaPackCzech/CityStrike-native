#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
build="/Volumes/CityStrikeBuild"
if [ ! -f "$build/godot/editor_data/export_templates/4.8.stable/macos.zip" ]; then
    echo "Připoj externí CityStrikeBuild s Godotem a ARM64 šablonou." >&2
    exit 1
fi
"$project/tools/run_godot.sh" --headless --editor --import --quit
"$project/tools/run_godot.sh" --headless --script res://tools/bake_maps.gd
"$project/tools/run_godot.sh" --headless --script res://tools/bake_policka.gd
mkdir -p "$build/release"
"$project/tools/run_godot.sh" --headless --export-release 'macOS ARM64' "$build/release/CityStrike.app"
python3 -B "$project/tools/check_texture_limits.py" "$build/release/CityStrike.app/Contents/Resources/CityStrike.pck"
file "$build/release/CityStrike.app/Contents/MacOS/CityStrike"
codesign --verify --deep --strict "$build/release/CityStrike.app"
if [ -d "$build/CityStrike.app" ]; then
    mv "$build/CityStrike.app" "$build/release/CityStrike-previous-$(date +%Y%m%d-%H%M%S).app"
fi
mv "$build/release/CityStrike.app" "$build/CityStrike.app"
mkdir -p "$project/dist"
ditto -c -k --keepParent "$build/CityStrike.app" "$project/dist/CityStrike-macOS-ARM64.zip"
printf 'Export: %s\n' "$project/dist/CityStrike-macOS-ARM64.zip"
