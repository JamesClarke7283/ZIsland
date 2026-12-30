#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
#
# Imports the project, as the editor does when it opens it for the first time.
# Godot ends as if all went well even when it cannot import a file, so its output is searched for errors.
#
# Usage: ci/import.sh
# Needs Godot as "godot".
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build
touch build/.gdignore # nothing in there belongs to the project
godot --headless --quiet --import 2>&1 | tee build/import.log
if grep -q ERROR build/import.log; then
    echo "Not everything could be imported" >&2
    exit 1
fi
