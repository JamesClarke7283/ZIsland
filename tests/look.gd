# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node3D
## Dev tool: flies a camera through named spots and saves screenshots.
##   godot --path . res://tests/look.tscn -- out=/tmp/dir spots=home,town look=day size=
const SPOTS := {
	"home": [Vector3(-13, 9.5, 60), Vector3(0, 5.5, 88)],
	"yard": [Vector3(9, 6.2, 71), Vector3(-1, 5.4, 88)],
	"town": [Vector3(26, 11, 28), Vector3(6, 7, -2)],
	"street": [Vector3(-26, 7.6, 7), Vector3(10, 7.2, 1)],
	"beach": [Vector3(-34, 6, 118), Vector3(10, 1.5, 140)],
	"farm": [Vector3(78, 12, 48), Vector3(112, 6, 18)],
	"dock": [Vector3(122, 11, 30), Vector3(158, 1, 4)],
	"grave": [Vector3(-60, 13, -38), Vector3(-88, 6, -62)],
	"lake": [Vector3(30, 9, -28), Vector3(62, 1, -58)],
	"volcano": [Vector3(60, 22, -20), Vector3(-10, 40, -112)],
	"air": [Vector3(130, 120, 230), Vector3(0, 0, 0)],
	"forest": [Vector3(-52, 8.5, 66), Vector3(-90, 6, 64)],
	"light": [Vector3(110, 22, -70), Vector3(145, 24, -107)],
	"temple": [Vector3(66, 12, 118), Vector3(97, 7, 100)],
	"ufo": [Vector3(-92, 13, 26), Vector3(-118, 8, 6)],
}
var args := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	var isl := Island.new()
	add_child(isl)
	var cam := Camera3D.new()
	cam.fov = 70
	cam.far = 1500
	cam.near = 0.1
	add_child(cam)
	cam.current = true
	isl.change_look(args.get("look", "day"), 0.0)
	var vp := get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(0)
	vp.mesh_lod_threshold = 2.0
	if args.has("scale"): vp.scaling_3d_scale = float(args.scale)
	var names: Array = args.get("spots", "home").split(",")
	if names == ["all"]:
		names = SPOTS.keys()
	for n: String in names:
		cam.look_at_from_position(SPOTS[n][0], SPOTS[n][1])
		for i in 24:
			await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		var gpu := 0.0
		for i in 30:
			await get_tree().process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		var ms := (Time.get_ticks_usec() - t0) / 30000.0
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		if args.has("out"): im.save_png("%s/%s_%s.png" % [args.out, n, args.get("look", "day")])
		print("%-8s frame %.1f ms  gpu %.1f ms  draws %d  prims %dk" % [n, ms, gpu / 30.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
		if args.has("perf"):
			await _perf(isl, vp)
	print("@@DONE")
	get_tree().quit()


func _gpu(vp: Viewport) -> float:
	for i in 14:
		await get_tree().process_frame
	var t := 0.0
	for i in 24:
		await get_tree().process_frame
		t += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	return t / 24.0


## Switches one feature at a time and reports what it costs.
func _perf(isl: Island, vp: Viewport) -> void:
	var base: float = await _gpu(vp)
	print("  base            %.2f ms" % base)
	var tests := {
		"lod 4px": [func() -> void: vp.mesh_lod_threshold = 4.0, func() -> void: vp.mesh_lod_threshold = 2.0],
		"no msaa": [func() -> void: vp.msaa_3d = Viewport.MSAA_DISABLED, func() -> void: vp.msaa_3d = Viewport.MSAA_2X],
		"no melt": [func() -> void: _melt(false), func() -> void: _melt(true)],
		"no shadow": [func() -> void: isl.sun.shadow_enabled = false, func() -> void: isl.sun.shadow_enabled = true],
		"shadow 45m": [func() -> void: isl.sun.directional_shadow_max_distance = 45.0, func() -> void: isl.sun.directional_shadow_max_distance = 70.0],
		"one split": [func() -> void: isl.sun.directional_shadow_mode = 0, func() -> void: isl.sun.directional_shadow_mode = 1],
		"no ink": [func() -> void: isl.outline_range = 0.0, func() -> void: isl.outline_range = 38.0],
		"ink 24m": [func() -> void: isl.outline_range = 24.0, func() -> void: isl.outline_range = 38.0],
		"no grass": [func() -> void: isl.set_grass_amount(0.0), func() -> void: isl.set_grass_amount(0.7)],
		"scale .75": [func() -> void: vp.scaling_3d_scale = 0.75, func() -> void: vp.scaling_3d_scale = 1.0],
	}
	if args.perf == "groups":
		tests = {}
		var geo := isl.get_node("Island_001") if isl.has_node("Island_001") else isl.get_child(0)
		for g in geo.get_children():
			tests["- " + g.name] = [func() -> void: g.visible = false, func() -> void: g.visible = true]
		for g in isl.get_children():
			if g is GeometryInstance3D:
				tests["- " + g.name] = [func() -> void: g.visible = false, func() -> void: g.visible = true]
	for k: String in tests:
		if String(args.perf).length() > 1 and args.perf != "groups" and k != String(args.perf).replace("_", " "): continue
		tests[k][0].call()
		var t: float = await _gpu(vp)
		tests[k][1].call()
		print("  %-14s %+.2f ms  (prims %dk draws %d)" % [k, t - base, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


var _was := {}

## Turns the "leaves melt near the lens" trick off and on again.
func _melt(on: bool) -> void:
	for f: String in ["res://shaders/foliage.gdshader", "res://shaders/outline_foliage.gdshader"]:
		var sh: Shader = load(f)
		if not _was.has(f): _was[f] = sh.code
		sh.code = _was[f] if on else String(_was[f]).replace("if (melts(VERTEX, FRAGCOORD.xy)) discard;", "")
