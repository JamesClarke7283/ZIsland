# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node3D
## Way-finding on its own, without the game around it.
##   godot --headless --path . res://tests/run.tscn -- test=flow_test
var g: BuildGrid
var f := Flow.new()

func solve(home: int) -> void:
	for k in 2:
		f.request(PackedInt32Array([home, 0]), g.nav)
		while not f.poll(): OS.delay_msec(1)

func _ready() -> void:
	Island.data = load(Island.DATA)
	g = BuildGrid.new()
	add_child(g)
	g.nav = BuildNav.new(g)
	var home := g.nav.node_for(Vector3(0, 4.1, 88))
	solve(home)
	var n := 0
	for v in f.dist:
		if v < Flow.FAR: n += 1
	print("reached ", n, " cells in ", f.solve_ms, " ms")
	var spots := {"yard": Vector3(0, 4, 75), "town": Vector3(4, 6, 20), "beach": Vector3(0, 1.5, 128), "west": Vector3(-40, 5, 80)}
	for s: String in spots:
		var c := g.nav.node_for(spots[s])
		print("  %-6s path %.1f m  straight %.1f m" % [s, f.at(c) * 0.2, Vector2(spots[s].x, spots[s].z - 88).length()])
	print("clear yard line ", g.nav.clear_line(Vector2(-15, 75), Vector2(15, 75), g.nav.node_at(-15, 75, 4)))
	# a square of walls around the survivor: wood costs extra, metal leaves no way in at all
	for tier in 3:
		g.clear()
		var a := floori((0.0 - BuildGrid.ORIGIN) / 3.0)
		var b := floori((88.0 - BuildGrid.ORIGIN) / 3.0)
		for e: Array in [[BuildGrid.EDGE_X, a, b, 0], [BuildGrid.EDGE_X, a, b + 1, 2], [BuildGrid.EDGE_Z, a, b, 1], [BuildGrid.EDGE_Z, a + 1, b, 3]]:
			g.spawn(g.next_id, "wall", tier, BuildGrid.key(e[0], 0, e[1], e[2]), e[3])
		solve(home)
		var c := g.nav.node_for(spots.yard)
		print("  walls of %s: yard path %s" % [Parts.TIERS[tier], "none" if f.at(c) >= Flow.FAR else "%.1f m" % (f.at(c) * 0.2)])
	print("@@DONE")
	get_tree().quit()
