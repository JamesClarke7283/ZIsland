# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node3D
## What the ground looks like to somebody who wants to build on it.
func _ready() -> void:
	var main: Main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while main.menu == null: await get_tree().process_frame
	var d := Island.data
	var hist := {}; var n := 0; var lo := 99.0; var hi := -99.0
	var spread := {}
	for j in range(0, 128):
		for i in range(0, 128):
			var a := 99.0; var b := -99.0; var ok := 0
			for z in 3:
				for x in 3:
					var c := (j * 3 + z) * 384 + i * 3 + x
					if d.links[c]: ok += 1
					var p := IslandData.cell_pos(c)
					var h := d.height(p.x, p.y)
					a = minf(a, h); b = maxf(b, h)
			if ok < 5: continue
			n += 1
			lo = minf(lo, a); hi = maxf(hi, b)
			var m := (a + b) * 0.5
			hist[int(floorf(m))] = int(hist.get(int(floorf(m)), 0)) + 1
			var s := int((b - a) / 0.25); spread[s] = int(spread.get(s, 0)) + 1
	var ks := hist.keys(); ks.sort()
	print("cells of 3 m that can be walked: ", n, "  height ", lo, " .. ", hi)
	for k: int in ks: print("  %d..%d m: %d" % [k, k + 1, hist[k]])
	ks = spread.keys(); ks.sort()
	print("height difference inside one 3 m cell:")
	for k: int in ks: print("  < %.2f: %d" % [(k + 1) * 0.25, spread[k]])
	var geo: Node = main.island
	var count := {}
	for m: MultiMeshInstance3D in geo.find_children("*", "MultiMeshInstance3D", true, false):
		var nm := String(m.name).rstrip("0123456789").trim_suffix("_-").trim_suffix("_").rstrip("-0123456789").trim_suffix("_")
		if m.multimesh: count[nm] = int(count.get(nm, 0)) + m.multimesh.instance_count
	print(count)
	var kinds := {}
	for s in d.shapes: kinds[s.get_class()] = int(kinds.get(s.get_class(), 0)) + 1
	print("shapes ", kinds, " colliders ", d.shape_ids.size())
	print("@@DONE")
	get_tree().quit()
