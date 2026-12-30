# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node3D
## How do trees, posts and rocks cut up the walking map?  Counts regions with and without the cells they fill.
func _ready() -> void:
	var d := IslandData.new() if false else null
	var main: Main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while main.menu == null: await get_tree().process_frame
	d = Island.data
	var N := IslandData.NAV
	var t := d.trunks
	var home := IslandData.cell(-1.5, 79.0)
	var open := func(block: PackedByteArray) -> PackedByteArray:
		var seen := PackedByteArray(); seen.resize(N * N)
		var q := PackedInt32Array([home]); seen[home] = 1
		var i := 0
		while i < q.size():
			var c := q[i]; i += 1
			var b := d.links[c]
			for k in 8:
				if b >> k & 1:
					var m := c + BuildNav.DX[k] + BuildNav.DZ[k] * N
					if not seen[m] and not block[m]: seen[m] = 1; q.append(m)
		return seen
	var none := PackedByteArray(); none.resize(N * N)
	var all: PackedByteArray = open.call(none)
	print("trunks ", t.size() / 3, "  walkable from the house ", all.count(1))
	for add: float in [0.0, 0.15, 0.25, 0.35, 0.45]:
		var block := PackedByteArray(); block.resize(N * N)
		for i in range(0, t.size(), 3):
			var r := t[i + 2] + add
			for z in range(floori(t[i + 1] - r - 1), floori(t[i + 1] + r) + 2):
				for x in range(floori(t[i] - r - 1), floori(t[i] + r) + 2):
					if Vector2(x + 0.5 - t[i], z + 0.5 - t[i + 1]).length() < r:
						var c := IslandData.cell(x + 0.5, z + 0.5)
						if c >= 0: block[c] = 1
		var got: PackedByteArray = open.call(block)
		var lost := 0; var shut := 0; var where := []
		for c in N * N:
			if all[c] and block[c]: shut += 1
			elif all[c] and not got[c]:
				lost += 1
				if where.size() < 12: where.append(main.game.grid.nav.xz(c) if main.game else Vector2(c % N - IslandData.NAV_HALF + 0.5, c / N - IslandData.NAV_HALF + 0.5))
		print("grown by %.2f: %d cells filled, %d cells cut off  %s" % [add, shut, lost, where])
	print("@@DONE")
	get_tree().quit()
