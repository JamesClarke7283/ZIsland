#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
#
# Exports the game with one of the presets of the project and packs it together with the licences:
#
#     release/ZIsland-<version>-<linux-x86_64.tar.gz | windows-x86_64.zip | macos-universal.zip>
#
# Usage: ci/export.sh <linux | windows | macos> <version>
# Needs Godot with its export templates (ci/get_godot.sh), an imported project (ci/import.sh), zip and unzip.
set -euo pipefail
cd "$(dirname "$0")/.."

SYSTEM="${1:?Usage: ci/export.sh <linux | windows | macos> <version>}"
VERSION="${2:?Usage: ci/export.sh <linux | windows | macos> <version>}"

case "$SYSTEM" in
    linux) PRESET="Linux" PROGRAM=ZIsland.x86_64 NAME=ZIsland-$VERSION-linux-x86_64 ;;
    windows) PRESET="Windows Desktop" PROGRAM=ZIsland.exe NAME=ZIsland-$VERSION-windows-x86_64 ;;
    macos) PRESET="macOS" PROGRAM=ZIsland.app/Contents/MacOS/ZIsland NAME=ZIsland-$VERSION-macos-universal ;;
    *) echo "There is no preset for $SYSTEM" >&2 && exit 2 ;;
esac

DIR=build/$NAME
rm -rf "$DIR"
mkdir -p "$DIR" release
touch build/.gdignore # nothing in there belongs to the project

# Godot can only write a Mac application into a zip file here, the others are a single program
if [ "$SYSTEM" = macos ]; then FILE=$DIR/ZIsland.zip; else FILE=$DIR/$PROGRAM; fi
godot --headless --quiet --export-release "$PRESET" "$FILE" 2>&1 | tee build/export.log
if [ "$SYSTEM" = macos ]; then
    unzip -q "$FILE" -d "$DIR"
    rm "$FILE"
fi

# Some mistakes only show up as a line in the output, Godot still ends as if all went well.
# Errors about something left over "at exit" do no harm.
if grep -E 'ERROR|completed with warnings' build/export.log | grep -v ' at exit' >&2 || [ ! -s "$DIR/$PROGRAM" ]; then
    echo "The export for $SYSTEM failed" >&2
    exit 1
fi

# The program for this system can be tried right away: the menu has to come up, run for 300 frames and close
if [ "$SYSTEM" = linux ]; then
    "$DIR/$PROGRAM" --headless --quit-after 300 2>&1 | tee build/start.log
    if grep -qE 'SCRIPT ERROR|Failed to load' build/start.log; then exit 1; fi
fi

cp LICENSE "$DIR/LICENSE.txt"
godot --headless --quiet --script res://ci/third_party.gd -- "$PWD/$DIR/THIRD-PARTY.txt"

rm -f "release/$NAME".*
if [ "$SYSTEM" = linux ]; then
    tar -C build --owner=0 --group=0 -czf "release/$NAME.tar.gz" "$NAME"
else
    (cd build && zip -q -r -X "../release/$NAME.zip" "$NAME")
fi
rm -rf "$DIR"
ls -l release
