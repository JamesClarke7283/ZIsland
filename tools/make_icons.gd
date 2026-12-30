# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends SceneTree
## Photographs the game's own models for the HUD and the shop.
##   godot --path . --script res://tools/make_icons.gd -- out=/tmp/raw [only=axe,roof]
## Then art_source/ui/stickers.py turns the pictures into stickers in assets/ui/icons.

const SIZE := 640
## name -> [model, camera direction, roll, only this mesh]
var jobs := {}
var cam: Camera3D
var vp: SubViewport
var out := "/tmp"


func _initialize() -> void:
	var pick := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.trim_prefix("out=")
		elif a.begins_with("only="):
			pick = a.trim_prefix("only=").split(",")
	var side := Vector3(1.0, 0.30, -0.42)
	for id: String in ["pistol", "revolver", "smg", "shotgun", "rifle", "sniper", "flamer", "launcher", "minigun", "zapper"]:
		jobs["w_" + id] = ["weapons/" + id, side, 13.0]
	jobs.w_grenade = ["weapons/grenade", Vector3(0.5, 0.45, -1.0), -8.0]
	jobs.w_bat = ["weapons/bat", side, 0.0]
	var front := Vector3(0.75, 0.55, -1.15)
	for p: String in ["wall", "window", "door", "fence", "floor", "stairs"]:
		for t: String in ["wood", "stone", "metal"]:
			jobs["p_%s_%s" % [p, t]] = ["kit/%s_%s" % [p, t], front if p != "stairs" else Vector3(1.2, 0.6, 0.9), 0.0]
			if p == "floor":
				jobs["p_%s_%s" % [p, t]][1] = Vector3(0.8, 0.9, -1.0)
	for p: String in ["spikes", "wire", "mine", "turret", "torch"]:
		jobs["p_" + p] = ["kit/" + p, Vector3(0.8, 0.6, -1.0), 0.0]
	for p: String in ["ammo", "health", "nuke", "insta", "double", "max", "coin"]:
		jobs["pk_" + p] = ["pickups/pk_" + p, Vector3(0.45, 0.35, -1.0), 0.0]
	jobs.duck = ["props/duck", Vector3(0.8, 0.35, -1.0), 0.0]
	jobs.z_walker = ["characters/z_walker", Vector3(0.35, 0.12, -1.0), -6.0, "gib_head"]
	jobs.z_boss = ["characters/z_boss", Vector3(0.35, 0.12, -1.0), -5.0, "gib_head"]
	jobs.crate = ["props/loot_crate", Vector3(0.7, 0.6, -1.0), 0.0]
	jobs.chest = ["props/chest", Vector3(0.7, 0.6, -1.0), 0.0]
	for t: String in ["wood", "stone", "metal"]:
		jobs["t_axe_" + t] = ["weapons/axe_" + t, Vector3(1.0, 0.2, -0.45), 38.0]
		jobs["t_pickaxe_" + t] = ["weapons/pickaxe_" + t, Vector3(1.0, 0.2, -0.5), 34.0]
		jobs["p_roof_" + t] = ["kit/roof_" + t, Vector3(0.75, 0.55, -1.15), 0.0]
	jobs.wood = ["pickups/stuff_wood", Vector3(0.75, 0.55, -1.0), 0.0]
	jobs.stone = ["pickups/stuff_stone", Vector3(0.4, 0.5, -1.0), 0.0]
	jobs.metal = ["pickups/stuff_metal", Vector3(0.85, 0.6, -1.0), 0.0]
	jobs.clock = ["weapons/clock", Vector3(-0.3, 0.2, 1.0), 0.0]
	jobs.p_vendor = ["kit/vendor", Vector3(0.6, 0.3, -1.0), 0.0]
	jobs.ore_a = ["nature/ore_a", Vector3(0.6, 0.5, -1.0), 0.0]
	jobs.ore_b = ["nature/ore_b", Vector3(0.6, 0.4, -1.0), 0.0]
	if not pick.is_empty():
		for n: String in jobs.keys():
			if not Array(pick).any(func(w: String) -> bool: return n.contains(w)):
				jobs.erase(n)

	vp = SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.mesh_lod_threshold = 0.0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b9b0f0")
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam = Camera3D.new()
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 18.0
	vp.add_child(cam)
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.light_color = Color("#fff4dc")
	vp.add_child(sun)
	for i in 3:
		await process_frame
	for n: String in jobs:
		await _shoot(n, jobs[n], sun)
	print("made ", jobs.size(), " pictures")
	print("@@DONE")
	quit()


func _shoot(n: String, job: Array, sun: DirectionalLight3D) -> void:
	var model: Node3D = (load("res://assets/models/%s.glb" % job[0]) as PackedScene).instantiate()
	vp.add_child(model)
	var only: String = job[3] if job.size() > 3 else ""
	var pts := PackedVector3Array()
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.visible = String(m.name).begins_with(only) if only != "" else not String(m.name).begins_with("gib_")
		if not m.visible:
			continue
		for s in m.mesh.get_surface_count():
			for v: Vector3 in m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				pts.append(m.global_transform * v)
	var dir: Vector3 = (job[1] as Vector3).normalized()
	var b := Basis.looking_at(-dir, Vector3.UP)
	b = Basis(dir, deg_to_rad(-float(job[2]))) * b
	# frame every vertex: find the middle and the reach as seen by the camera
	var lo := Vector2.ONE * INF
	var hi := -lo
	var near := -INF
	for p in pts:
		var q := b.inverse() * p
		lo = lo.min(Vector2(q.x, q.y))
		hi = hi.max(Vector2(q.x, q.y))
		near = maxf(near, q.z)
	var mid := (lo + hi) * 0.5
	var span := maxf(hi.x - lo.x, hi.y - lo.y) * 1.14
	var far := span * 0.5 / tan(deg_to_rad(cam.fov * 0.5)) + near
	cam.global_transform = Transform3D(b, b * Vector3(mid.x, mid.y, far))
	cam.near = maxf(far - near - span, 0.01)
	cam.far = far + span * 4.0
	sun.global_transform = Transform3D(b * Basis.from_euler(Vector3(-0.75, -0.6, 0)), Vector3.ZERO)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	model.free()
