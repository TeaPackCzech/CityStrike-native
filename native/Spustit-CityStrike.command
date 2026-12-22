#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")" && pwd)"
build="/Volumes/CityStrikeBuild"
image="/Volumes/Filip iPad/CityStrikeBuild.sparsebundle"
if [ ! -d "$build" ]; then
    hdiutil attach -nobrowse -owners on "$image"
fi
app="$build/CityStrike.app/Contents/MacOS/CityStrike"
if [ ! -x "$app" ]; then
    echo "CityStrike.app nebyla nalezena na připojeném externím obrazu." >&2
    exit 1
fi
# Only this app's Metal driver cache may be written outside the two volumes.
# Resolve the OS-owned cache root before scoping HOME to the game. Never use
# a redirected application directory or a user-supplied path as a sandbox rule.
sandbox=(-f "$project/tools/external-only.sb")
cache_root=""
if user_cache="$(/usr/bin/getconf DARWIN_USER_CACHE_DIR)" && [[ -d "$user_cache" ]]; then
    cache_root="$(cd "$user_cache" && pwd -P)"
fi
app_cache="$cache_root/cz.citystrike.game"
metal="$app_cache/com.apple.metal"
if [[ "$cache_root" == /private/var/folders/*/*/C && -O "$cache_root" &&
      -d "$app_cache" && -O "$app_cache" && ! -L "$app_cache" && ! -L "$metal" &&
      ( ! -e "$metal" || ( -d "$metal" && -O "$metal" ) ) ]]; then
    profile="$(cat "$project/tools/external-only.sb")"
    profile+=$'\n(allow file-write* (subpath (param "CITYSTRIKE_METAL")))'
    sandbox=(-D CITYSTRIKE_METAL="$metal" -p "$profile")
else
    echo "Mezipaměť Metal této hry není dostupná. Zápis zůstává omezený na externí disky." >&2
fi
mkdir -p "$build/tmp" "$build/logs"
mkdir -p "$build/settings"
export CITYSTRIKE_SETTINGS_DIR="$build/settings"
export TMPDIR="$build/tmp"
# Keep Godot user:// and compiled shaders on the mounted external volume.
# Scope HOME to this game process. Shell and system settings stay unchanged.
mkdir -p "$build/user-root/Library/Application Support" "$build/user-root/Library/Caches"
export HOME="$build/user-root"
exec sandbox-exec -D PROJECT="$project" -D BUILD="$build" "${sandbox[@]}" "$app" --log-file "$build/logs/citystrike-game.log" "$@"
