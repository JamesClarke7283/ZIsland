#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
#
# Compiles every script, then plays the game without a screen: gathering, crafting, building, shopping, a night. At last
# two and three games play together. README.md explains the tests and their steps.
#
# Usage: ci/test.sh [how many games at the same time]
# Needs Godot as "godot" and an imported project (ci/import.sh).
set -euo pipefail
cd "$(dirname "$0")/.."

RUNS="craft solo,start,hands,chop
craft solo,mine,wear
craft solo,craft,place,pry
craft solo,tower,ramp,board,door
craft solo,shop,clock
craft solo,vendor,fruit,metal
craft solo,bag
craft solo,shoulder,rich,marks
keys play,walk,clicks,fists,wheel
keys play,build,bag,shop
keys pages,play,pad,escape,map,trade,night"

LOGS=build/tests
mkdir -p "$LOGS"
touch build/.gdignore

# Every line of RUNS is one start of the real game
run() { # <test> <steps>
    local log="$LOGS/$1-${2//,/-}.log" began=$SECONDS
    if timeout 300 godot --headless res://tests/run.tscn -- "test=$1" "do=$2" >"$log" 2>&1 && ! grep -q 'SCRIPT ERROR' "$log"; then
        echo "ok      $1 $2 ($((SECONDS - began)) s, $(grep -c '^  ok' "$log") checks)"
    else
        echo "FAILED  $1 $2"
        grep -E '^== |FAIL|ERROR' "$log" | head -40
        return 1
    fi
}
export -f run
export LOGS

# One game for each role, all at the same time
together() { # <part> <role>...
    local part=$1 dir="$PWD/$LOGS/pair-$1" began=$SECONDS bad=0 role game games=()
    shift
    rm -rf "$dir"
    mkdir -p "$dir"
    for role in "$@"; do
        timeout 300 godot --headless res://tests/run.tscn -- test=pair "part=$part" "role=$role" "out=$dir" >"$dir/$role.log" 2>&1 &
        games+=($!)
    done
    for game in "${games[@]}"; do wait "$game" || bad=1; done
    if [ $bad = 0 ] && ! grep -q 'SCRIPT ERROR' "$dir"/*.log; then
        echo "ok      pair $part $* ($((SECONDS - began)) s, $(cat "$dir"/*.log | grep -c '^ok ') checks)"
    else
        echo "FAILED  pair $part $*"
        grep -hE '^BAD|^RESULT|ERROR' "$dir"/*.log | head -40
        return 1
    fi
}

run check -
xargs -P "${1:-2}" -L 1 bash -c 'run "$@"' _ <<<"$RUNS"
together build host join
together barter host join
together night host join late
