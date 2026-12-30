# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends "res://tests/base.gd"
## Where does the graphics chip spend its time?  Switches one thing off at a time and measures the difference.
##   test=gpu do=solo,view at=yard|base|night secs=0.8

var base_ms := 0.0

func ms(secs := 0.8) -> float:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await wait(0.22)
	var list := []
	var t := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < t:
		await get_tree().process_frame
		list.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	list.sort()
	return list[list.size() / 2]

func without(label: String, off: Callable, on: Callable) -> void:
	var secs := float(args.get("secs", "0.8"))
	off.call()
	var a := await ms(secs)
	on.call()
	rows.append([base_ms - a, label])

var rows := []

func do_view() -> void:
	quiet()
	var at: String = args.get("at", "yard")
	match at:
		"yard": await stand(-1.5, 79, 0.0)
		"base": big_base(8, 5); await stand(-1.5, 79, PI)
		"house": await house(0, 5); await stand(-1.5, 79, PI)
		"night": await stand(-1.5, 76, 0.0); Island.current.change_look("night", 0.0)
		"inside": await house(0, 5); await stand(-2.0, 86.2, PI + 0.35); Island.current.change_look("night", 0.0)
	await wait(1.0)
	await shot("gpu_" + at)
	base_ms = await ms(1.5)
	print("BASE %s %s: %.1f ms   draws %d  prims %dk" % [at, get_window().size, base_ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	var isl := Island.current
	var vp := get_viewport()
	await without("the screen texts", func() -> void: g().hud.visible = false, func() -> void: g().hud.visible = true)
	await without("little map", func() -> void: g().hud.map_disc.modulate.a = 0.0, func() -> void: g().hud.map_disc.modulate.a = 1.0)
	await without("smooth edges (msaa)", func() -> void: vp.msaa_3d = Viewport.MSAA_DISABLED, func() -> void: vp.msaa_3d = Viewport.MSAA_2X)
	await without("sun shadows", func() -> void: isl.sun.shadow_enabled = false, func() -> void: isl.sun.shadow_enabled = true)
	await without("half the pixels", func() -> void: vp.scaling_3d_scale = 0.7071, func() -> void: vp.scaling_3d_scale = 1.0)
	await without("grass", func() -> void: isl._grass.visible = false, func() -> void: isl._grass.visible = true)
	await without("house parts", func() -> void: grid().visible = false, func() -> void: grid().visible = true)
	for c in isl.get_children():
		if c is Node3D and c.visible and not c in [isl._grass, isl.sun] and not c is Light3D and c != isl.geometry:
			await without("- " + c.name, func() -> void: c.visible = false, func() -> void: c.visible = true)
	var lamps := isl.get_children().filter(func(c: Node) -> bool: return c is OmniLight3D and c.visible)
	if not lamps.is_empty():
		isl.set_process(false)
		await without("%d lamps" % lamps.size(), func() -> void:
			for l: OmniLight3D in lamps: l.visible = false, func() -> void:
			for l: OmniLight3D in lamps: l.visible = true)
		isl.set_process(true)
	# the still part of the island, sorted by what it is made of
	var by := {}
	isl.set_process(false)
	for n: GeometryInstance3D in isl.geometry.find_children("*", "GeometryInstance3D", true, false):
		if not n.visible: continue
		var mat: Material = n.material_override
		var k: String = (mat.resource_path.get_file().get_basename() if mat else "own") + (" +line" if mat and mat.next_pass else "") + (" many" if n is MultiMeshInstance3D else " one")
		if not by.has(k): by[k] = []
		by[k].append(n)
	for k: String in by:
		var list: Array = by[k]
		await without("%s (%d)" % [k, list.size()], func() -> void:
			for n: Node3D in list: n.visible = false, func() -> void:
			for n: Node3D in list: n.visible = true)
	# lines around things
	var lined := {}
	for n: GeometryInstance3D in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if n.material_override and n.material_override.next_pass: lined[n.material_override] = n.material_override.next_pass
	await without("all outlines", func() -> void:
		for m: Material in lined: m.next_pass = null, func() -> void:
		for m: Material in lined: m.next_pass = lined[m])
	isl.set_process(true)
	var again := await ms(1.0)
	rows.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	for r: Array in rows: print("  %5.1f ms  %s" % r)
	print("  the same view again: %.1f ms" % again)
