#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
build="/Volumes/CityStrikeBuild"
engine="$build/godot/Godot.app/Contents/MacOS/Godot"
mkdir -p "$build/tmp" "$build/logs"
if [ ! -x "$engine" ]; then
    echo "Mount the external CityStrikeBuild disk image first." >&2
    exit 1
fi
mkdir -p "$build/settings"
export CITYSTRIKE_SETTINGS_DIR="$build/settings"
export TMPDIR="$build/tmp"
# Godot uses the process home for user:// and the renderer cache.
mkdir -p "$build/user-root/Library/Application Support" "$build/user-root/Library/Caches"
export HOME="$build/user-root"
exec sandbox-exec -D PROJECT="$project" -D BUILD="$build" -f "$project/tools/external-only.sb" "$engine" --path "$project" --log-file "${CITY_LOGFILE:-$build/logs/godot.log}" "$@"
