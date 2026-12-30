# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends SceneTree
## Turns tools/worldgen/out into scenes/world/island_geometry.scn and assets/world/*.res.
##   godot --path . --script res://tools/bake_island.gd
## Not with --headless: the plants live in buffers on the graphics chip, and without one they are saved empty.

const SRC := "res://tools/worldgen/out/"
const DST := "res://assets/world/"
const STATIC_CHUNK := 28.0
const TREE_CHUNK := 32.0
const PLANT_CHUNK := 32.0
const D := preload("res://scripts/world/island_data.gd")
enum {TREE, ROCK, ORE}     # as in Wilds, which can't be loaded here because it wants to make noises
const REACH := 2.0         # the same

var data := IslandData.new()
var lay: Dictionary
var assets := {}          # path -> {meshes: [[Mesh, Transform3D]], shapes: [[Shape3D, Transform3D]], size}
var tinted := {}
var shape_cache := {}


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("The island can't be baked with --headless: every plant would be lost. Nothing was written.")
		quit(1)
		return
	_run()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	lay = JSON.parse_string(FileAccess.get_file_as_string(SRC + "layout.json"))
	if _missing():
		quit(1)
		return
	data.heights = FileAccess.get_file_as_bytes(SRC + "height.bin").to_float32_array()
	data.marks = lay.mark
	data.yard = lay.yard
	assert(data.heights.size() == D.SAMPLES * D.SAMPLES)
	_textures()
	var root_node := Node3D.new()
	root_node.name = "Island"
	_terrain(root_node)
	print("terrain ", Time.get_ticks_msec() - t0)
	_static(root_node)
	print("static ", Time.get_ticks_msec() - t0)
	_plants(root_node)
	print("plants ", Time.get_ticks_msec() - t0)
	_signs(root_node)
	await _navigation()
	_deposits()
	print("nav ", Time.get_ticks_msec() - t0)
	ResourceSaver.save(data, DST + "island_data.res", ResourceSaver.FLAG_COMPRESS)
	_own(root_node, root_node)
	var ps := PackedScene.new()
	ps.pack(root_node)
	var err := ResourceSaver.save(ps, "res://scenes/world/island_geometry.scn", ResourceSaver.FLAG_COMPRESS)
	print("saved ", err, " in ", Time.get_ticks_msec() - t0, " ms")
	print("@@DONE")
	root_node.free()
	quit()


## Models the layout asks for that Godot has not imported (yet).
func _missing() -> bool:
	var no := {}
	for p: String in lay.static.map(func(e: Array) -> String: return e[0]) + lay.multi.keys():
		if not ResourceLoader.exists("res://assets/models/" + p + ".glb"):
			no[p] = true
	if no:
		printerr("Not imported yet, open the project in the editor first: ", ", ".join(no.keys()), ". Nothing was written.")
	return not no.is_empty()


func _own(n: Node, o: Node) -> void:
	for c in n.get_children():
		c.owner = o
		_own(c, o)


func _group(parent: Node3D, n: String) -> Node3D:
	var g := Node3D.new()
	g.name = n
	parent.add_child(g)
	return g


## Boulders and ore for the maps. Those out in the surf and on the little islands are only there to look at.
func _deposits() -> void:
	var n := D.NAV
	var seen := PackedByteArray()
	seen.resize(n * n)
	var walk := PackedInt32Array([D.cell(0.0, 88.0)])          # from the clearing
	seen[walk[0]] = 1
	var i := 0
	while i < walk.size():
		var c := walk[i]
		i += 1
		for d in 8:
			var to := c + D.DX[d] + D.DZ[d] * n
			if data.links[c] >> d & 1 and not seen[to]:
				seen[to] = 1
				walk.append(to)
	for kind in [ROCK, ORE]:
		for w in data.wild_kind.size():
			if data.wild_kind[w] == kind and _on_foot(w, seen):
				data.dig.append(w)
	print("  on the maps: ", data.dig.size(), " of ", data.wild_kind.count(ROCK) + data.wild_kind.count(ORE), " deposits")


func _on_foot(w: int, seen: PackedByteArray) -> bool:
	var at := Vector3(data.wild_at[w * 6], data.wild_at[w * 6 + 1], data.wild_at[w * 6 + 2])
	var far: float = data.wild_at[w * 6 + 5] + REACH - 0.3
	for z in range(-ceili(far), ceili(far) + 1):
		for x in range(-ceili(far), ceili(far) + 1):
			var c := D.cell(at.x + x, at.z + z)
			if c >= 0 and seen[c] and absf(data.floors[c] - at.y) < 2.5 and D.cell_pos(c).distance_to(Vector2(at.x, at.z)) < far:
				return true
	return false


# ------------------------------------------------------------------------ textures
func _textures() -> void:
	var hi := Image.create_from_data(D.SAMPLES, D.SAMPLES, false, Image.FORMAT_RF, data.heights.to_byte_array())
	hi.convert(Image.FORMAT_RH)
	ResourceSaver.save(ImageTexture.create_from_image(hi), DST + "height_tex.res", ResourceSaver.FLAG_COMPRESS)
	for n in ["splat", "noise", "minimap", "grass"]:
		var im := Image.load_from_file(ProjectSettings.globalize_path(SRC + n + ".png"))
		if n != "grass":
			im.generate_mipmaps()
		ResourceSaver.save(ImageTexture.create_from_image(im), DST + n + ".res", ResourceSaver.FLAG_COMPRESS)


# ------------------------------------------------------------------------- terrain
func _h(i: int, j: int) -> float:
	return data.heights[clampi(j, 0, D.SAMPLES - 1) * D.SAMPLES + clampi(i, 0, D.SAMPLES - 1)]


func _terrain(root_node: Node3D) -> void:
	var g := _group(root_node, "Terrain")
	var mat := load("res://materials/terrain.tres")
	var q := 32
	for cj in 8:
		for ci in 8:
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var idx := PackedInt32Array()
			var top := -99.0
			for j in q + 1:
				for i in q + 1:
					var a := ci * q + i
					var b := cj * q + j
					var h := _h(a, b)
					top = maxf(top, h)
					v.append(Vector3(a * D.STEP - D.HALF, h, b * D.STEP - D.HALF))
					n.append(Vector3(_h(a - 1, b) - _h(a + 1, b), 2.0 * D.STEP, _h(a, b - 1) - _h(a, b + 1)).normalized())
			if top < -2.5:
				continue
			for j in q:
				for i in q:
					var k := j * (q + 1) + i
					idx.append_array([k, k + 1, k + q + 1, k + 1, k + q + 2, k + q + 1])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = v
			arr[Mesh.ARRAY_NORMAL] = n
			arr[Mesh.ARRAY_INDEX] = idx
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			m.surface_set_material(0, mat)
			var mi := MeshInstance3D.new()
			mi.name = "Ground_%d_%d" % [ci, cj]
			mi.mesh = m
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			g.add_child(mi)


# ------------------------------------------------------------------- props, batched
func _asset(path: String) -> Dictionary:
	if assets.has(path):
		return assets[path]
	var out := {"meshes": [], "shapes": [], "size": 0.0, "height": 0.0}
	var sc: Node3D = (load("res://assets/models/" + path + ".glb") as PackedScene).instantiate()
	_gather(sc, Transform3D.IDENTITY, out)
	sc.free()
	assets[path] = out
	return out


func _gather(n: Node, xf: Transform3D, out: Dictionary) -> void:
	if n is Node3D:
		xf = xf * n.transform
	if n is MeshInstance3D and n.mesh and not String(n.name).begins_with("blades"):
		out.meshes.append([n.mesh, xf])
		var b: AABB = xf * n.mesh.get_aabb()
		out.size = maxf(out.size, b.size.length())
		out.height = maxf(out.height, b.end.y)
	if n is CollisionShape3D:
		out.shapes.append([n.shape, xf])
	for c in n.get_children():
		_gather(c, xf, out)


## Copy of a mesh with its tint regions painted in, so whole blocks can share one material.
func _tint(m: Mesh, shirt: String, hair: String) -> ArrayMesh:
	var key := "%d|%s|%s" % [m.get_instance_id(), shirt, hair]
	if tinted.has(key):
		return tinted[key]
	var a := m.surface_get_arrays(0)
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var s := Color(shirt) if shirt else Color.WHITE
	var h := Color(hair) if hair else Color.WHITE
	for i in col.size():
		var r := int(uv[i].x * 16.0)
		if r == 2 or r == 4:
			var t := s if r == 2 else h
			col[i] = Color(col[i].r * t.r, col[i].g * t.g, col[i].b * t.b, col[i].a)
		if r != 5:
			uv[i].x = 0.03
	var b := []
	b.resize(Mesh.ARRAY_MAX)
	b[Mesh.ARRAY_VERTEX] = a[Mesh.ARRAY_VERTEX]
	b[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
	b[Mesh.ARRAY_COLOR] = col
	b[Mesh.ARRAY_TEX_UV] = uv
	b[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
	var o := ArrayMesh.new()
	o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
	tinted[key] = o
	return o


func _collider(s: Shape3D, xf: Transform3D, sc: float) -> void:
	var key := "%d|%.3f" % [s.get_instance_id(), sc]
	if not shape_cache.has(key):
		var c := s
		if s is ConvexPolygonShape3D:
			c = _simplest(s.points, sc)
		shape_cache[key] = data.shapes.size()
		data.shapes.append(c)
	data.shape_ids.append(shape_cache[key])
	var b := xf.basis.orthonormalized()
	for v: Vector3 in [b.x, b.y, b.z, xf.origin]:
		data.shape_xf.append_array([v.x, v.y, v.z])


func _simplest(pts: PackedVector3Array, sc: float) -> Shape3D:
	var c := ConvexPolygonShape3D.new()
	var p := PackedVector3Array()
	for q in pts:
		p.append(q * sc)
	c.points = p
	return c


func _static(root_node: Node3D) -> void:
	var g := _group(root_node, "Props")
	var chunks := {}
	var drums := []
	for v: Array in lay.mark.vending:
		lay.static.append(["buildings/vending", v[0], v[1], v[2], v[3], v[4], "", ""])
	for l: Array in lay.mark.loot:
		data.trunks.append_array([l[0], l[2], 0.6])
	for e: Array in lay.static:
		if String(e[0]).get_file() == "drum_red":
			# red drums explode, so the game spawns them as live objects instead
			drums.append([e[1], e[2], e[3], e[4]])
			data.trunks.append_array([e[1], e[3], 0.35])
			continue
		if String(e[0]).get_file() == "windmill":
			data.marks["windmill"] = [e[1], e[2], e[3], e[4]]
		var a := _asset(e[0])
		var sc: float = e[5]
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(e[4])).scaled(Vector3.ONE * sc), Vector3(e[1], e[2], e[3]))
		var small: bool = a.size * sc < 2.3
		var c := Vector2i(floori(e[1] / STATIC_CHUNK), floori(e[3] / STATIC_CHUNK))
		var key := [c, small]
		if not chunks.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			chunks[key] = st
		for m: Array in a.meshes:
			chunks[key].append_from(_tint(m[0], e[6], e[7]), 0, xf * m[1])
		var thin: bool = String(e[0]).get_file() in ["lamp_post", "power_pole", "signpost", "stop_sign", "tiki_torch", "parasol", "hydrant", "barrel", "drum", "trash_can", "scarecrow", "bird_bath", "tiki"]
		for s: Array in a.shapes:
			_collider(s[0], Transform3D(xf.basis.orthonormalized(), xf.origin) * Transform3D(s[1].basis, s[1].origin * sc), sc)
		if thin:
			data.trunks.append_array([e[1], e[3], 0.22 if a.size < 3.0 or a.height > 2.0 else 0.4])
	data.marks["drums"] = drums
	var mat := load("res://materials/static.tres")
	var tris := 0
	for key: Array in chunks:
		var arr: Array = chunks[key].commit_to_arrays()
		tris += arr[Mesh.ARRAY_INDEX].size() / 3
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d_%d" % ["Small" if key[1] else "Big", key[0].x, key[0].y]
		mi.mesh = _finish(arr, mat)
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if key[1]:
			mi.visibility_range_end = 75.0
			mi.visibility_range_end_margin = 6.0
		g.add_child(mi)
	print("  prop chunks: ", chunks.size(), " triangles: ", tris, " colliders: ", data.shape_ids.size())
	_wires(root_node)


func _finish(arr: Array, mat: Material) -> ArrayMesh:
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mat, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


func _wires(root_node: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.13, 0.12, 0.2, 0.9))
	st.set_uv(Vector2(0.03, 0))
	for w: Array in lay.mark.wires:
		var a := Transform3D(Basis(Vector3.UP, deg_to_rad(w[3])), Vector3(w[0], w[1], w[2]))
		var b := Transform3D(Basis(Vector3.UP, deg_to_rad(w[7])), Vector3(w[4], w[5], w[6]))
		for off: Vector3 in [Vector3(-0.98, 6.93, -0.12), Vector3(0.98, 6.93, -0.12), Vector3(-0.68, 6.33, -0.12), Vector3(0.68, 6.33, -0.12)]:
			var p := a * off
			var q := b * off
			if (b * Vector3(-off.x, off.y, off.z)).distance_to(p) < q.distance_to(p):
				q = b * Vector3(-off.x, off.y, off.z)
			var prev := p
			for k in range(1, 9):
				var t := k / 8.0
				var cur := p.lerp(q, t) - Vector3.UP * 4.0 * t * (1.0 - t) * p.distance_to(q) * 0.045
				_tube(st, prev, cur, 0.022)
				prev = cur
	var mi := MeshInstance3D.new()
	mi.name = "Wires"
	mi.mesh = st.commit()
	mi.mesh.surface_set_material(0, load("res://materials/static_far.tres"))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_node.add_child(mi)


func _tube(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var d := (b - a).normalized()
	var s := d.cross(Vector3.UP).normalized()
	var u := s.cross(d)
	var ring: Array[Vector3] = [u, (-u * 0.5 + s * 0.87), (-u * 0.5 - s * 0.87)]
	for i in 3:
		var p := ring[i]
		var q := ring[(i + 1) % 3]
		for v: Array in [[a, p], [b, p], [b, q], [a, p], [b, q], [a, q]]:
			st.set_normal(v[1])
			st.add_vertex(v[0] + v[1] * r)


# -------------------------------------------------------------------------- plants
func _plants(root_node: Node3D) -> void:
	var trees := _group(root_node, "Trees")
	var plants := _group(root_node, "Plants")
	var n := 0
	for path: String in lay.multi:
		var a := _asset(path)
		var nm := path.get_file()
		var stony := nm.begins_with("rock_") or nm.begins_with("ore_")
		var tall := nm.begins_with("tree_") or nm.begins_with("palm_") or nm == "banana" or stony
		var size := TREE_CHUNK if tall else PLANT_CHUNK
		var sets := {}
		for e: Array in lay.multi[path]:
			var c := Vector2i(floori(e[0] / size), floori(e[2] / size))
			if not sets.has(c):
				sets[c] = []
			sets[c].append(e)
			var sc: float = e[4]
			if tall:
				_wild(a, nm, stony, e, c, sets[c].size() - 1)
			for s: Array in a.shapes:
				var b := Basis(Vector3.UP, deg_to_rad(e[3]))
				var xf := Transform3D(b, Vector3(e[0], e[1], e[2])) * Transform3D(s[1].basis, s[1].origin * sc)
				if stony or nm in ["log", "stump", "hedge"]:
					_collider(s[0], xf, snappedf(sc, 0.05))
				else:
					_trunk(nm, e, sc)
		for c: Vector2i in sets:
			var list: Array = sets[c]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = a.meshes[0][0]
			mm.instance_count = list.size()
			for i in list.size():
				var e: Array = list[i]
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, deg_to_rad(e[3])).scaled(Vector3.ONE * e[4]), Vector3(e[0], e[1], e[2])))
				mm.set_instance_custom_data(i, Color(e[5], e[6], e[7], e[8]))
			var mi := MultiMeshInstance3D.new()
			mi.name = "%s_%d_%d" % [nm, c.x, c.y]
			mi.multimesh = mm
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			if not tall:
				var reach := 85.0 if nm.begins_with("bush") or nm in ["corn", "wheat", "hedge", "log", "stump"] else 58.0
				mi.visibility_range_end = reach
				mi.visibility_range_end_margin = 5.0
				if not (nm.begins_with("bush") or nm in ["corn", "hedge", "log", "stump", "mushroom_glow", "sunflower"]):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(trees if tall else plants).add_child(mi)
			n += 1
	print("  plant batches: ", n)
	print("  to harvest: ", data.wild_kind.count(TREE), " trees, ", data.wild_kind.count(ROCK), " boulders, ", data.wild_kind.count(ORE), " ores in ", data.wild_batches.size(), " batches")


## Notes down where a tree, a boulder or a piece of ore can be found again: its batch, its place in there and its collider.
func _wild(a: Dictionary, nm: String, stony: bool, e: Array, c: Vector2i, slot: int) -> void:
	assert(a.shapes.size() < 2)
	var batch := "Trees/%s_%d_%d" % [nm, c.x, c.y]
	var b := data.wild_batches.find(batch)
	if b < 0:
		b = data.wild_batches.size()
		data.wild_batches.append(batch)
	var box: AABB = a.meshes[0][0].get_aabb()
	data.wild_batch.append(b)
	data.wild_slot.append(slot)
	data.wild_shape.append(data.shape_ids.size() if a.shapes.size() == 1 else -1)      # bananas are soft
	data.wild_kind.append(ORE if nm.begins_with("ore_") else ROCK if stony else TREE)
	data.wild_at.append_array([e[0], e[1], e[2], e[3], e[4], (box.size.x + box.size.z) * 0.23 * float(e[4]) if stony else _girth(nm, e[4])])


func _girth(nm: String, sc: float) -> float:
	return snappedf((0.30 if nm.begins_with("tree_round_b") or nm.begins_with("tree_dead") else 0.17 if nm == "tree_small" else 0.24) * sc, 0.05)


var _cyl := {}
func _trunk(nm: String, e: Array, sc: float) -> void:
	var r := _girth(nm, sc)
	if not _cyl.has(r):
		var c := CylinderShape3D.new()
		c.radius = r
		c.height = 4.0
		_cyl[r] = data.shapes.size()
		data.shapes.append(c)
	data.shape_ids.append(_cyl[r])
	data.shape_xf.append_array([1, 0, 0, 0, 1, 0, 0, 0, 1, e[0], e[1] + 1.7, e[2]])
	data.trunks.append_array([e[0], e[2], r])


# --------------------------------------------------------------------------- signs
func _signs(root_node: Node3D) -> void:
	var g := _group(root_node, "Signs")
	var font := load("res://assets/fonts/LuckiestGuy-Regular.ttf")
	for s: Array in lay.mark.signs:
		var l := Label3D.new()
		l.name = String(s[0]).get_slice("\n", 0).validate_node_name()
		l.text = s[0]
		l.font = font
		l.font_size = int(s[5])
		l.pixel_size = 0.0085
		l.outline_size = 22
		l.modulate = Color(s[6])
		l.outline_modulate = Color(s[7])
		l.line_spacing = -14
		l.double_sided = false
		l.shaded = false
		l.position = Vector3(s[1], s[2], s[3])
		l.rotation_degrees.y = s[4] + 180.0
		g.add_child(l)


# ---------------------------------------------------------------------- navigation
func _navigation() -> void:
	var ps := PhysicsServer3D
	var space := root.get_world_3d().space
	var trunkset := {}
	for i in range(0, data.trunks.size(), 3):
		trunkset[Vector2(data.trunks[i], data.trunks[i + 1]).snapped(Vector2.ONE * 0.01)] = true
	var bodies := {}
	for i in data.shape_ids.size():
		var k := i * 12
		var f := data.shape_xf
		var xf := Transform3D(Basis(Vector3(f[k], f[k + 1], f[k + 2]), Vector3(f[k + 3], f[k + 4], f[k + 5]), Vector3(f[k + 6], f[k + 7], f[k + 8])), Vector3(f[k + 9], f[k + 10], f[k + 11]))
		if trunkset.has(Vector2(xf.origin.x, xf.origin.z).snapped(Vector2.ONE * 0.01)):
			continue        # thin round things are steered around, not blocked
		var c := Vector2i(floori(xf.origin.x / 32.0), floori(xf.origin.z / 32.0))
		if not bodies.has(c):
			var b := ps.body_create()
			ps.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
			ps.body_set_space(b, space)
			ps.body_set_collision_layer(b, 1)
			bodies[c] = b
		ps.body_add_shape(bodies[c], data.shapes[data.shape_ids[i]].get_rid(), xf)
	await physics_frame
	await physics_frame
	await physics_frame
	var st := root.get_world_3d().direct_space_state
	var N := D.NAV
	data.floors.resize(N * N)
	data.links.resize(N * N)
	var free := PackedByteArray()
	free.resize(N * N)
	var ray := PhysicsRayQueryParameters3D.new()
	ray.hit_from_inside = false
	var shape := CylinderShape3D.new()
	shape.radius = 0.34
	shape.height = 1.15
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	for c in N * N:
		var p := D.cell_pos(c)
		var g := data.height(p.x, p.y)
		var fl := g
		var y0 := maxf(g, 0.0)
		ray.from = Vector3(p.x, y0 + 1.9, p.y)
		ray.to = Vector3(p.x, g - 0.05, p.y)
		var hit := st.intersect_ray(ray)
		if hit and hit.normal.y > 0.6:
			fl = maxf(fl, hit.position.y)
		data.floors[c] = fl
		if fl < -1.15:      # zombies wade as deep as players can
			continue
		q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, fl + 0.5 + 0.575, p.y))
		free[c] = 0 if st.intersect_shape(q, 1) else 1
	var open := 0
	for j in range(1, N - 1):
		for i in range(1, N - 1):
			var c := j * N + i
			if not free[c]:
				continue
			var bits := 0
			for d in 8:
				var n := (j + D.DZ[d]) * N + i + D.DX[d]
				if free[n] and absf(data.floors[n] - data.floors[c]) < (0.85 if d < 4 else 1.15):
					bits |= 1 << d
			for d in range(4, 8):     # no squeezing past corners
				var a := j * N + i + D.DX[d]
				var b := (j + D.DZ[d]) * N + i
				if not free[a] or not free[b] or absf(data.floors[a] - data.floors[c]) > 0.85 or absf(data.floors[b] - data.floors[c]) > 0.85:
					bits &= ~(1 << d)
			data.links[c] = bits
			open += 1
	for b: RID in bodies.values():
		ps.free_rid(b)
	print("  walkable cells: ", open, " trunks: ", data.trunks.size() / 3)
