# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Island
extends Node3D
## The island at runtime: loads the baked geometry, builds collision, and runs the
## sky, sea, grass, lamps, fires and the day/night cycle around whatever camera is active.

const DATA := "res://assets/world/island_data.res"
const GEOMETRY := "res://scenes/world/island_geometry.scn"
const LAMPS := 6

## Every look the sky can take. The game blends from one to the next.
const LOOKS := {
	"day": {
		top = Color(0.24, 0.60, 0.93), mid = Color(0.50, 0.83, 0.97), horizon = Color(0.86, 0.96, 0.97),
		light = Color(1.0, 0.945, 0.815), energy = 1.15, pitch = -50.0, yaw = -38.0, moon = false,
		ambient = Color(0.56, 0.54, 0.84), ambient_energy = 0.75,
		fog = Color(0.70, 0.89, 0.97), fog_begin = 70.0, fog_end = 460.0, fog_density = 0.62,
		daylight = Color(1.0, 1.0, 1.0), night = 0.0,
	},
	"dusk": {
		top = Color(0.27, 0.25, 0.58), mid = Color(0.86, 0.42, 0.55), horizon = Color(1.0, 0.72, 0.42),
		light = Color(1.0, 0.62, 0.36), energy = 1.05, pitch = -15.0, yaw = -62.0, moon = false,
		ambient = Color(0.52, 0.42, 0.72), ambient_energy = 0.80,
		fog = Color(0.93, 0.58, 0.52), fog_begin = 50.0, fog_end = 380.0, fog_density = 0.72,
		daylight = Color(1.0, 0.74, 0.62), night = 0.4,
	},
	"night": {
		top = Color(0.055, 0.075, 0.26), mid = Color(0.13, 0.19, 0.45), horizon = Color(0.26, 0.35, 0.66),
		light = Color(0.62, 0.72, 1.0), energy = 0.62, pitch = -52.0, yaw = 34.0, moon = true,
		ambient = Color(0.34, 0.38, 0.76), ambient_energy = 0.72,
		fog = Color(0.17, 0.24, 0.52), fog_begin = 30.0, fog_end = 300.0, fog_density = 0.80,
		daylight = Color(0.36, 0.46, 0.78), night = 1.0,
	},
	"blood": {
		top = Color(0.13, 0.035, 0.15), mid = Color(0.40, 0.09, 0.22), horizon = Color(0.78, 0.26, 0.24),
		light = Color(1.0, 0.56, 0.50), energy = 0.66, pitch = -48.0, yaw = 34.0, moon = true,
		ambient = Color(0.50, 0.30, 0.58), ambient_energy = 0.74,
		fog = Color(0.46, 0.13, 0.22), fog_begin = 26.0, fog_end = 280.0, fog_density = 0.80,
		daylight = Color(0.74, 0.42, 0.50), night = 1.0,
	},
	"dawn": {
		top = Color(0.40, 0.55, 0.88), mid = Color(1.0, 0.74, 0.70), horizon = Color(1.0, 0.90, 0.66),
		light = Color(1.0, 0.80, 0.58), energy = 1.0, pitch = -17.0, yaw = 48.0, moon = false,
		ambient = Color(0.58, 0.50, 0.80), ambient_energy = 0.78,
		fog = Color(1.0, 0.82, 0.72), fog_begin = 50.0, fog_end = 400.0, fog_density = 0.70,
		daylight = Color(1.0, 0.87, 0.80), night = 0.15,
	},
}

static var data: IslandData
static var current: Island

var geometry: Node3D
var look := {}
var look_name := "day"
var env := Environment.new()
var sun := DirectionalLight3D.new()

var _from := {}
var _to := {}
var _t := 1.0
var _secs := 1.0
var _listen := 0.0
var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
var _sea: MeshInstance3D
var _grass: MultiMeshInstance3D
var _bugs: MultiMeshInstance3D
var _clouds: Node3D
var _balloon: Node3D
var _blades: Node3D
var _beam: Node3D
var _lamps: Array[OmniLight3D] = []
var _lamp_marks: Array = []
var _lamp_order: Array = []
var _lod_nodes: Array[GeometryInstance3D] = []
var _lod_boxes: Array[AABB] = []
var _lod_far: Array[Material] = []
var _lod_shadow := PackedFloat32Array()   ## how far each batch keeps casting a shadow
var _lod_i := 0
var _bodies: Array[RID] = []
var _shape_body: Array[RID] = []          ## for every collider the body it belongs to
var _shape_no := PackedInt32Array()       ## and its number in there
var _terrain_shape: HeightMapShape3D
var _time := 0.0
var outline_range := 38.0
var _plot_img: Image
var _plot_tex: ImageTexture
var _plot_new := false


func _init() -> void:
	name = "Island"
	if data == null:
		data = load(DATA)


func _enter_tree() -> void:
	current = self


func _ready() -> void:
	geometry = (load(GEOMETRY) as PackedScene).instantiate()
	add_child(geometry)
	_collect_lod(geometry)
	_make_colliders()
	_make_env()
	_make_sea()
	_make_grass()
	_make_critters()
	_make_clouds()
	_make_lamps()
	_make_fires()
	_make_landmarks()
	look = LOOKS.day.duplicate()
	_apply_look()


func _exit_tree() -> void:
	for b in _bodies:
		PhysicsServer3D.free_rid(b)
	_bodies.clear()
	if current == self:
		current = null


# --------------------------------------------------------------------------- setup
func _collect_lod(geo: Node3D) -> void:
	for group: String in ["Props", "Trees", "Plants"]:
		var far: Material = load({"Props": "res://materials/static_far.tres", "Trees": "res://materials/tree_far.tres", "Plants": "res://materials/plant_far.tres"}[group])
		for n: GeometryInstance3D in geo.get_node(group).get_children():
			var m := far
			if n.name.begins_with("rock_") or n.name.begins_with("ore_") or n.name.begins_with("log") or n.name.begins_with("stump") or n.name.begins_with("driftwood") or n.name.begins_with("shells") or n.name.begins_with("pebbles") or n.name.begins_with("pumpkin") or n.name.begins_with("cabbage"):
				m = load("res://materials/static_far.tres")
			elif group == "Plants" and (n.name.begins_with("bush") or n.name.begins_with("hedge") or n.name.begins_with("lily") or n.name.begins_with("mushroom")):
				m = load("res://materials/tree_far.tres")
			if n.name.begins_with("grass_") or n.name.begins_with("wheat") or n.name.begins_with("reeds"):
				n.material_override = far      # ink lines swallow blades this thin
				continue
			_lod_nodes.append(n)
			_lod_boxes.append(n.global_transform * n.get_aabb())
			_lod_far.append(m)
			var cast := 60.0
			if n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				cast = 0.0
			elif group == "Plants" or n.name.begins_with("Small"):
				cast = 24.0
			_lod_shadow.append(cast)


func _make_colliders() -> void:
	var space := get_world_3d().space
	var ps := PhysicsServer3D
	var ground := ps.body_create()
	ps.body_set_mode(ground, PhysicsServer3D.BODY_MODE_STATIC)
	_terrain_shape = HeightMapShape3D.new()
	_terrain_shape.map_width = IslandData.SAMPLES
	_terrain_shape.map_depth = IslandData.SAMPLES
	var h := PackedFloat32Array(data.heights)
	for i in h.size():
		h[i] *= 0.5
	_terrain_shape.map_data = h
	ps.body_add_shape(ground, _terrain_shape.get_rid(), Transform3D(Basis.from_scale(Vector3.ONE * 2.0), Vector3.ZERO))
	_place_body(ground, space)
	var chunks := {}
	var counts := {}
	var f := data.shape_xf
	for i in data.shape_ids.size():
		var k := i * 12
		var xf := Transform3D(Basis(Vector3(f[k], f[k + 1], f[k + 2]), Vector3(f[k + 3], f[k + 4], f[k + 5]), Vector3(f[k + 6], f[k + 7], f[k + 8])), Vector3(f[k + 9], f[k + 10], f[k + 11]))
		var c := Vector2i(floori(xf.origin.x / 24.0), floori(xf.origin.z / 24.0))
		if not chunks.has(c):
			var b := ps.body_create()
			ps.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
			chunks[c] = b
			counts[c] = 0
		ps.body_add_shape(chunks[c], data.shapes[data.shape_ids[i]].get_rid(), xf)
		_shape_body.append(chunks[c])
		_shape_no.append(counts[c])
		counts[c] += 1
	for b: RID in chunks.values():
		_place_body(b, space)


## Switches a single collider, for trees that are felled and regrow.
func set_collider(i: int, on: bool) -> void:
	if i >= 0 and i < _shape_no.size():
		PhysicsServer3D.body_set_shape_disabled(_shape_body[i], _shape_no[i], not on)


func _place_body(b: RID, space: RID) -> void:
	var ps := PhysicsServer3D
	ps.body_set_collision_layer(b, 1)
	ps.body_set_collision_mask(b, 0)
	ps.body_attach_object_instance_id(b, get_instance_id())
	ps.body_set_space(b, space)
	_bodies.append(b)


func _make_env() -> void:
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.1
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_split_1 = 0.27
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_normal_bias = 1.2
	sun.shadow_bias = 0.05
	sun.shadow_blur = 0.7
	add_child(sun)
	_sky = MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 2.0
	dome.radial_segments = 32
	dome.rings = 16
	_sky.mesh = dome
	_sky_mat = load("res://materials/sky.tres")
	_sky.material_override = _sky_mat
	_sky.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	_sky.sorting_offset = -3000.0
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sky)


func _make_sea() -> void:
	# rings that get wider towards the horizon
	var rings: Array[float] = [0.0]
	var r := 3.0
	while r < 1400.0:
		rings.append(r)
		r *= 1.22
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var seg := 56
	for i in rings.size():
		for s in seg:
			var a := TAU * (s + 0.5 * (i % 2)) / seg
			v.append(Vector3(cos(a), 0.0, sin(a)) * rings[i])
			n.append(Vector3.UP)
	for i in rings.size() - 1:
		for s in seg:
			var a := i * seg + s
			var b := i * seg + (s + 1) % seg
			var c := (i + 1) * seg + s
			var d := (i + 1) * seg + (s + 1) % seg
			idx.append_array([a, c, b, b, c, d])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_sea = MeshInstance3D.new()
	_sea.name = "Sea"
	_sea.mesh = m
	_sea.material_override = load("res://materials/water.tres")
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sea)


func _make_grass() -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for b in 5:
		var a := TAU * b / 5.0 + rng.randf_range(-0.4, 0.4)
		var o := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.06, 0.20)
		var side := Vector3(-sin(a + 0.5), 0, cos(a + 0.5)) * 0.038
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.16)
		var h := rng.randf_range(0.30, 0.52)
		var k := v.size()
		for p: Array in [[o - side, 0.0], [o + side, 0.0], [o + lean * 0.4 - side * 0.8 + Vector3.UP * h * 0.55, 0.55], [o + lean * 0.4 + side * 0.8 + Vector3.UP * h * 0.55, 0.55], [o + lean + Vector3.UP * h, 1.0]]:
			v.append(p[0])
			n.append(Vector3.UP)
			uv.append(Vector2(0.5, p[1]))
		idx.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2, k + 2, k + 3, k + 4])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = 9000
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf_range(0.75, 1.35)))
	_grass = MultiMeshInstance3D.new()
	_grass.name = "Grass"
	_grass.multimesh = mm
	_grass.material_override = load("res://materials/grass.tres")
	_grass.custom_aabb = AABB(Vector3.ONE * -600.0, Vector3.ONE * 1200.0)
	_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grass)
	_plot_img = Image.create(IslandData.NAV, IslandData.NAV, false, Image.FORMAT_R8)
	_plot_tex = ImageTexture.create_from_image(_plot_img)
	_grass.material_override.set_shader_parameter("plot_tex", _plot_tex)
	for leafy: String in ["plant", "plant_far", "tree", "tree_far", "outline_plant", "outline_tree"]:
		(load("res://materials/%s.tres" % leafy) as ShaderMaterial).set_shader_parameter("plot_tex", _plot_tex)
	clear_plot()
	set_grass_amount(0.7)


## 0 fast, 1 balanced, 2 pretty
func set_quality(q: int) -> void:
	set_grass_amount([0.35, 0.7, 1.0][q])
	outline_range = [20.0, 36.0, 55.0][q]
	sun.directional_shadow_max_distance = [36.0, 60.0, 90.0][q]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if q == 0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


## 0..1, how thick the lawn is.
func set_grass_amount(a: float) -> void:
	_grass.visible = a > 0.01
	_grass.multimesh.visible_instance_count = int(_grass.multimesh.instance_count * clampf(a, 0.0, 1.0))


## Hides the lawn under a 3 x 3 m build cell whose north-west corner is (x, z).
func cover_plot(x: float, z: float, covered: bool) -> void:
	var at := Rect2i(roundi(x) + IslandData.NAV_HALF, roundi(z) + IslandData.NAV_HALF, 3, 3)
	_plot_img.fill_rect(at.intersection(Rect2i(0, 0, IslandData.NAV, IslandData.NAV)), Color.WHITE if covered else Color.BLACK)
	_plot_new = true


func clear_plot() -> void:
	_plot_img.fill(Color.BLACK)
	_plot_new = true


func _make_critters() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [0.0, 1.0]:
		var q := [[0.0, -0.11, 0.0, 0.0], [0.17, -0.11, 1.0, 0.0], [0.17, 0.11, 1.0, 1.0], [0.0, 0.11, 0.0, 1.0]]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(side, 0, 0))
			st.set_uv(Vector2(q[k][2], q[k][3]))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(q[k][0], 0, q[k][1]))
	var fly := st.commit()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k: Array in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
		st.set_color(Color(0, 1, 0))
		st.set_uv(Vector2(k[0], k[1]) * 0.5 + Vector2(0.5, 0.5))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(k[0], k[1], 0) * 0.075)
	var spark := st.commit()
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for set: Array in [[fly, 34], [spark, 90]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = set[0]
		mm.instance_count = set[1]
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D.IDENTITY)
			mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
		_bugs = MultiMeshInstance3D.new()
		_bugs.multimesh = mm
		_bugs.material_override = load("res://materials/critters.tres")
		_bugs.custom_aabb = AABB(Vector3.ONE * -600.0, Vector3.ONE * 1200.0)
		_bugs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bugs)


func _first_mesh(path: String) -> Mesh:
	var sc: Node = (load(path) as PackedScene).instantiate()
	var m: Mesh = null
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		m = (n as MeshInstance3D).mesh
		break
	sc.free()
	return m


func _make_clouds() -> void:
	_clouds = Node3D.new()
	_clouds.name = "Clouds"
	add_child(_clouds)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var spots: Array[Array] = [[], [], []]
	for i in 26:
		var a := TAU * i / 26.0 + rng.randf_range(-0.12, 0.12)
		var d := rng.randf_range(190.0, 560.0)
		var y := rng.randf_range(95.0, 150.0) + d * 0.05
		var s := rng.randf_range(3.2, 6.8) * (0.7 + d / 500.0)
		spots[i % 3].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.75, 1.0), s)), Vector3(cos(a) * d, y, sin(a) * d)))
	for k in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _first_mesh("res://assets/models/nature/cloud_%s.glb" % ["a", "b", "c"][k])
		mm.instance_count = spots[k].size()
		for i in spots[k].size():
			mm.set_instance_transform(i, spots[k][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = load("res://materials/cloud.tres")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_clouds.add_child(mi)


func _make_lamps() -> void:
	_lamp_marks = data.marks.lights.duplicate()
	for i in LAMPS:
		var l := OmniLight3D.new()
		l.omni_range = 9.0
		l.omni_attenuation = 1.1
		l.light_specular = 0.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lamps.append(l)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	mm.mesh = q
	mm.instance_count = _lamp_marks.size()
	for i in _lamp_marks.size():
		var m: Array = _lamp_marks[i]
		var s := 3.4 if m[5] == "lamp" else 3.2 if m[5] == "fire" else 2.0 if m[5] == "spooky" else 1.4
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(m[0], m[1], m[2])))
		var c := Color(m[3])
		mm.set_instance_custom_data(i, Color(c.r, c.g, c.b, 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Halos"
	mi.multimesh = mm
	mi.material_override = load("res://materials/halo.tres")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_fires() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 2.2)
	quad.center_offset = Vector3(0, 1.0, 0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = data.marks.fires.size()
	for i in mm.instance_count:
		var f: Array = data.marks.fires[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * f[3]), Vector3(f[0], f[1] - 0.05, f[2])))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Fires"
	mi.multimesh = mm
	mi.material_override = load("res://materials/flame.tres")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var puff := SphereMesh.new()
	puff.radius = 0.6
	puff.height = 1.2
	puff.radial_segments = 10
	puff.rings = 6
	var sm := MultiMesh.new()
	sm.transform_format = MultiMesh.TRANSFORM_3D
	sm.use_custom_data = true
	sm.mesh = puff
	var per := 9
	sm.instance_count = data.marks.smoke.size() * per
	for i in data.marks.smoke.size():
		var s: Array = data.marks.smoke[i]
		for k in per:
			sm.set_instance_transform(i * per + k, Transform3D(Basis.from_scale(Vector3.ONE * s[3]), Vector3(s[0], s[1], s[2])))
			sm.set_instance_custom_data(i * per + k, Color(float(k) / per, 0.6 + 0.12 * k, 0.10 if s[3] < 2.0 else 0.045, 0.05 if s[3] < 1.0 else 0.75))
	var si := MultiMeshInstance3D.new()
	si.name = "Smoke"
	si.multimesh = sm
	si.material_override = load("res://materials/smoke.tres")
	si.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	si.custom_aabb = AABB(Vector3(-256, 0, -256), Vector3(512, 140, 512))
	add_child(si)


func _make_landmarks() -> void:
	var lava: Array = data.marks.lava[0]
	var disc := MeshInstance3D.new()
	disc.name = "Lava"
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * float(lava[3]) * 2.2
	disc.mesh = pm
	disc.material_override = load("res://materials/lava.tres")
	disc.position = Vector3(lava[0], lava[1], lava[2])
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)

	if data.marks.has("windmill"):
		var w: Array = data.marks.windmill
		var src: Node3D = (load("res://assets/models/buildings/windmill.glb") as PackedScene).instantiate()
		var hub := Node3D.new()
		hub.name = "Windmill"
		hub.position = Vector3(w[0], w[1], w[2])
		hub.rotation_degrees.y = w[3]
		add_child(hub)
		for c in src.get_children():
			if String(c.name).begins_with("blades"):
				src.remove_child(c)
				c.owner = null
				hub.add_child(c)
				_blades = c
		src.free()

	_balloon = (load("res://assets/models/props/balloon.glb") as PackedScene).instantiate()
	add_child(_balloon)
	_balloon.scale = Vector3.ONE * 2.2
	for n: MeshInstance3D in _balloon.find_children("*", "MeshInstance3D", true, false):
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var b: Array = data.marks.beacon[0]
	_beam = Node3D.new()
	_beam.name = "Beacon"
	_beam.position = Vector3(b[0], b[1], b[2])
	add_child(_beam)
	for k in 2:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.7
		cm.bottom_radius = 9.0
		cm.height = 85.0
		cm.radial_segments = 20
		cm.rings = 1
		cm.cap_top = false
		cm.cap_bottom = false
		cone.mesh = cm
		cone.material_override = load("res://materials/beam.tres")
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.rotation = Vector3(PI * 0.5 + 0.06, PI * k, 0)
		cone.position = Vector3(0, -2.5, -42.5 if k == 0 else 42.5)
		cone.rotation = Vector3((PI * 0.5 + 0.06) * (1.0 if k == 0 else -1.0), 0, 0)
		_beam.add_child(cone)


# ----------------------------------------------------------------------- day & night
## Blend to another look over [param secs] seconds.
func change_look(to: String, secs := 6.0) -> void:
	look_name = to
	_from = look.duplicate()
	_to = LOOKS[to]
	_t = 0.0
	_secs = maxf(secs, 0.01)
	if secs <= 0.0:
		_t = 1.0
		look = _to.duplicate()
		_apply_look()


func _blend(t: float) -> void:
	for k: String in _to:
		var a = _from[k]
		var b = _to[k]
		if k == "moon" or k == "pitch" or k == "yaw" or k == "energy":
			continue
		look[k] = a.lerp(b, t) if a is Color else lerpf(a, b, t)
	if _from.moon == _to.moon:
		look.moon = _to.moon
		look.energy = lerpf(_from.energy, _to.energy, t)
		look.pitch = lerpf(_from.pitch, _to.pitch, t)
		look.yaw = lerpf(_from.yaw, _to.yaw, t)
	elif t < 0.5:
		# one light sets before the other rises
		look.moon = _from.moon
		look.energy = _from.energy * (1.0 - smoothstep(0.1, 0.5, t))
		look.pitch = lerpf(_from.pitch, -4.0, t * 2.0)
		look.yaw = _from.yaw
	else:
		look.moon = _to.moon
		look.energy = _to.energy * smoothstep(0.5, 0.95, t)
		look.pitch = lerpf(-8.0, _to.pitch, t * 2.0 - 1.0)
		look.yaw = _to.yaw


func _apply_look() -> void:
	sun.light_color = look.light
	sun.light_energy = look.energy
	sun.visible = look.energy > 0.01
	sun.rotation_degrees = Vector3(minf(look.pitch, -7.0), look.yaw, 0)
	env.background_color = look.horizon
	env.ambient_light_color = look.ambient
	env.ambient_light_energy = look.ambient_energy
	env.fog_light_color = look.fog
	env.fog_density = look.fog_density
	env.fog_depth_begin = look.fog_begin
	env.fog_depth_end = look.fog_end
	RenderingServer.global_shader_parameter_set("night", look.night)
	RenderingServer.global_shader_parameter_set("daylight", look.daylight)
	_sky_mat.set_shader_parameter("top", look.top)
	_sky_mat.set_shader_parameter("mid", look.mid)
	_sky_mat.set_shader_parameter("horizon", look.horizon)
	_sky_mat.set_shader_parameter("sun_col", look.light)
	var d := Basis.from_euler(Vector3(deg_to_rad(look.pitch), deg_to_rad(look.yaw), 0)).z
	# the painted sun and moon hang lower than the light so players actually see them
	d.y = clampf(d.y * 0.62, -0.1, 0.55)
	_sky_mat.set_shader_parameter("moon_dir" if look.moon else "sun_dir", d.normalized())
	_beam.visible = look.night > 0.05


# ------------------------------------------------------------------------- per frame
func _process(dt: float) -> void:
	_time += dt
	if _plot_new:
		_plot_new = false
		_plot_tex.update(_plot_img)
	if _t < 1.0:
		_t = minf(_t + dt / _secs, 1.0)
		_blend(smoothstep(0.0, 1.0, _t))
		_apply_look()
	_clouds.rotation.y = _time * 0.0035
	if _blades:
		_blades.rotation.z = _time * 0.7
	if _beam.visible:
		_beam.rotation.y = _time * 0.45
	var a := _time * 0.011 + 2.2
	_balloon.position = Vector3(cos(a) * 120.0, 62.0 + sin(_time * 0.23) * 3.0, sin(a) * 150.0)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var ahead := -cam.global_basis.z
	var c := eye + Vector3(ahead.x, 0, ahead.z).normalized() * 15.0
	_sea.position = Vector3(eye.x, 0, eye.z)
	(_grass.material_override as ShaderMaterial).set_shader_parameter("centre", c)
	(_bugs.material_override as ShaderMaterial).set_shader_parameter("centre", eye + Vector3(ahead.x, 0, ahead.z).normalized() * 18.0)
	_update_lamps(eye)
	_update_lod(eye)
	_listen -= dt
	if _listen <= 0.0:
		_listen = 0.25
		_surround(eye)


## Waves near the shore, birds by day, crickets by night.
func _surround(eye: Vector3) -> void:
	var wet := 0
	for i in 8:
		var a := i * TAU / 8.0
		var r := 22.0 if i % 2 == 0 else 48.0
		if data.height(eye.x + cos(a) * r, eye.z + sin(a) * r) < 0.0:
			wet += 1
	var out := {amb_sea = 0.16 + wet / 8.0, amb_day = 1.0 - look.night, amb_night = look.night}
	var fire := 1.0e9
	for f: Array in data.marks.fires:
		fire = minf(fire, eye.distance_squared_to(Vector3(f[0], f[1], f[2])))
	out.amb_fire = 1.0 - sqrt(fire) / 20.0
	for n: String in out:
		Sfx.hold(n, n, linear_to_db(clampf(out[n], 0.001, 1.0)) - 4.0, 1.0, 14.0)


func _update_lamps(eye: Vector3) -> void:
	if look.night < 0.05:
		if _lamps[0].visible:
			for l in _lamps:
				l.visible = false
		return
	var near := []
	for m: Array in _lamp_marks:
		var d := eye.distance_squared_to(Vector3(m[0], m[1], m[2]))
		if d < 3600.0:
			near.append([d, m])
	near.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	# lights fade towards the edge of the pool so nothing pops when it is handed over
	var edge := sqrt(near[LAMPS][0]) if near.size() > LAMPS else 60.0
	for i in LAMPS:
		var l := _lamps[i]
		if i >= near.size():
			l.visible = false
			continue
		var m: Array = near[i][1]
		var k := 1.0 - smoothstep(edge * 0.8, edge, sqrt(near[i][0]))
		var flick := 1.0
		if m[5] == "fire":
			flick = 0.85 + 0.15 * sin(_time * 11.0 + m[0]) * sin(_time * 7.3 + m[2])
		l.visible = k > 0.01
		l.position = Vector3(m[0], m[1], m[2])
		l.light_color = Color(m[3])
		l.omni_range = m[4]
		l.light_energy = 1.35 * k * flick * look.night


func _update_lod(eye: Vector3) -> void:
	var n := _lod_nodes.size()
	for k in ceili(n / 10.0):
		_lod_i = (_lod_i + 1) % n
		var b := _lod_boxes[_lod_i]
		var q := eye.clamp(b.position, b.end)
		var d2 := q.distance_squared_to(eye)
		var far := d2 > outline_range * outline_range
		var node := _lod_nodes[_lod_i]
		if far != (node.material_override != null):
			node.material_override = _lod_far[_lod_i] if far else null
		var cast := d2 < _lod_shadow[_lod_i] * _lod_shadow[_lod_i]
		if cast != (node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Extra lights such as torches. They share the pool with the street lamps.
func add_lamp(id: int, at: Vector3, colour: Color, reach: float, kind: String) -> void:
	_lamp_marks.append([at.x, at.y, at.z, colour.to_html(false), reach, kind, id])


func remove_lamp(id: int) -> void:
	for i in range(_lamp_marks.size() - 1, -1, -1):
		if _lamp_marks[i].size() > 6 and _lamp_marks[i][6] == id:
			_lamp_marks.remove_at(i)


## Which named place a position belongs to, or "".
func place_name(p: Vector3) -> String:
	var best := ""
	var score := 1.0
	for z: Array in data.marks.zones:
		var d: float = Vector2(p.x - z[1], p.z - z[2]).length() / z[3]
		if d < score:
			score = d
			best = z[0]
	return best
