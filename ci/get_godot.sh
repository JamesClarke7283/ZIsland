#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
#
# Installs Godot and the templates it needs to export for Linux, Windows and macOS.
#
# Both are the official downloads, checked against the checksums below. The templates are 1.3 GB for all platforms
# together, so only the five files that are needed stay in .cache/godot, which the pipeline keeps for the next run.
#
# For a newer Godot change the version and the two checksums, GitHub shows them next to the files of a release.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=4.8
EDITOR_SHA256=df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893
TEMPLATES_SHA256=b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78

DOWNLOADS=https://github.com/godotengine/godot/releases/download/$VERSION-stable
KEEP=$PWD/.cache/godot/$VERSION

fetch() { # <file> <checksum>
    echo "Fetching $1"
    curl -fsSL --retry 5 --retry-all-errors -o "$1" "$DOWNLOADS/$1"
    echo "$2  $1" | sha256sum --check --quiet
}

# "complete" holds the checksums of the kept files: the runner carries on even if it could only unpack half of them
if ! (cd "$KEEP" && sha256sum --check --quiet complete) 2>/dev/null; then
    rm -rf "$KEEP"
    mkdir -p "$KEEP/templates"
    work=$(mktemp -d)
    (
        cd "$work"
        fetch "Godot_v$VERSION-stable_linux.x86_64.zip" "$EDITOR_SHA256"
        unzip -q "Godot_v$VERSION-stable_linux.x86_64.zip"
        mv "Godot_v$VERSION-stable_linux.x86_64" "$KEEP/godot"
        fetch "Godot_v$VERSION-stable_export_templates.tpz" "$TEMPLATES_SHA256"
        unzip -q -j "Godot_v$VERSION-stable_export_templates.tpz" -d "$KEEP/templates" \
            templates/version.txt templates/linux_release.x86_64 templates/macos.zip \
            templates/windows_release_x86_64.exe templates/windows_release_x86_64_console.exe
    )
    rm -rf "$work"
    (cd "$KEEP" && sha256sum godot templates/* >complete)
fi

install -D "$KEEP/godot" "${GODOT:-/usr/local/bin/godot}"
templates="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates"
mkdir -p "$templates"
ln -sfn "$KEEP/templates" "$templates/$VERSION.stable"
"${GODOT:-/usr/local/bin/godot}" --version
