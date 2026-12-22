#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")" && pwd)"
build="/Volumes/CityStrikeBuild"
if [ ! -d "$build" ]; then
    hdiutil attach -nobrowse -owners on "/Volumes/Filip iPad/CityStrikeBuild.sparsebundle"
fi
app="$build/CityStrike-Domination.app/Contents/MacOS/CityStrike"
if [ ! -x "$app" ]; then
    echo "Na externím obrazu chybí CityStrike-Domination.app." >&2
    exit 1
fi
mkdir -p "$build/tmp" "$build/logs" "$build/settings" "$build/user-root/Library/Application Support" "$build/user-root/Library/Caches"
export CITYSTRIKE_SETTINGS_DIR="$build/settings"
export TMPDIR="$build/tmp"
HOME="$build/user-root" exec sandbox-exec -D PROJECT="$project" -D BUILD="$build" -f "$project/tools/external-only.sb" "$app" --log-file "$build/logs/citystrike-domination.log" "$@"
