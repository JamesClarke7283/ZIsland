# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Fx
extends Node3D
## All the juice: goo, gibs, splinters, tracers, booms and comic-book words.
## Particles live in ring buffers and animate on the GPU, so a messy fight costs almost nothing.

signal shook(at: Vector3, strength: float)

static var current: Fx

var on_floors := false          ## somebody has built something, so puddles have to look what they land on

const SHELL := Color(0.98, 0.72, 0.20)
const WORDS := {
	"head": ["SPLAT!", "POP!", "BONK!", "HEADSHOT!", "BYE!", "SPLORCH!"],
	"leg": ["TIMBER!", "OOPS!", "CRAWL!", "SNAP!"],
	"arm": ["HANDY!", "YOINK!", "SNAP!"],
	"boom": ["KABOOM!", "BLAM!", "BOOM!", "KAPOW!"],
	"bat": ["WHACK!", "THWACK!", "BONK!", "POW!"],
}


## A fixed number of self-animating instances that overwrite the oldest first.
class Ring:
	extends MultiMeshInstance3D
	var head := 0
	var high := 0
	var last := -100.0
	var life := 1.0
	var mat: ShaderMaterial

	func setup(mesh: Mesh, shader: String, count: int, seconds: float, params := {}) -> Ring:
		mat = ShaderMaterial.new()
		mat.shader = load(shader)
		for k: String in params:
			mat.set_shader_parameter(k, params[k])
		mat.set_shader_parameter("life", seconds)
		life = seconds
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = count
		mm.visible_instance_count = 0
		multimesh = mm
		material_override = mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		custom_aabb = AABB(Vector3.ONE * -400.0, Vector3.ONE * 800.0)
		return self

	func put(xf: Transform3D, colour: Color, custom: Color, now: float) -> void:
		multimesh.set_instance_transform(head, xf)
		multimesh.set_instance_color(head, colour)
		multimesh.set_instance_custom_data(head, custom)
		head += 1
		if head > high:
			high = head
			multimesh.visible_instance_count = high
		if head >= multimesh.instance_count:
			head = 0
		last = now

	func tick(now: float) -> void:
		if high == 0:
			return
		if now - last > life:
			head = 0
			high = 0
			multimesh.visible_instance_count = 0
		else:
			mat.set_shader_parameter("now", now)


class Gib:
	extends MeshInstance3D
	var v := Vector3.ZERO
	var spin := Vector3.ZERO
	var age := 99.0
	var bounces := 0
	var trail := 0.0


var now := 0.0
var goo := Color(0.86, 0.09, 0.13)
var goo_amount := 1.0

var _goo: Ring
var _chunks: Ring
var _sparks: Ring
var _puffs: Ring
var _stars: Ring
var _splats: Ring
var _tracers: Ring
var _flashes: Ring
var _gibs: Array[Gib] = []
var _tinkles: Array[Dictionary] = []      ## casings about to land
var _words: Array[Label3D] = []
var _word_age: Array[float] = []
var _word_i := 0
var _lights: Array[OmniLight3D] = []
var _light_left: Array[float] = []
var _light_i := 0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "Fx"
	_rng.randomize()


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	var height: Texture2D = load("res://assets/world/height_tex.res")
	var noise: Texture2D = load("res://assets/world/noise.res")
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	var cube := BoxMesh.new()
	cube.size = Vector3(1.0, 0.35, 0.5)
	var star := _star_mesh()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var flat := PlaneMesh.new()
	flat.size = Vector2(2, 2)
	var B := "res://shaders/burst.gdshader"
	_goo = Ring.new().setup(ball, B, 420, 1.15, {height_tex = height, stretch = 0.10, drag = 0.5, rim_amount = 0.5})
	_chunks = Ring.new().setup(cube, B, 220, 1.5, {height_tex = height, spin = 9.0, drag = 0.4, rim_amount = 0.0})
	_sparks = Ring.new().setup(ball, B, 160, 0.45, {height_tex = height, stretch = 0.12, drag = 2.0, glow = 1.6})
	_puffs = Ring.new().setup(ball, B, 200, 0.95, {height_tex = height, stretch = 0.0, drag = 3.2, growth = 1.0, rim_amount = 0.0})
	_stars = Ring.new().setup(star, B, 120, 0.9, {height_tex = height, spin = 5.0, drag = 2.4, glow = 0.9})
	_splats = Ring.new().setup(flat, "res://shaders/splat.gdshader", 170, 28.0, {noise_tex = noise})
	_tracers = Ring.new().setup(quad, "res://shaders/tracer.gdshader", 90, 0.5)
	_flashes = Ring.new().setup(quad, "res://shaders/flash.gdshader", 40, 0.6)
	for r: Ring in [_goo, _chunks, _sparks, _puffs, _stars, _splats, _tracers, _flashes]:
		add_child(r)
	var font: Font = load("res://assets/fonts/Bangers-Regular.ttf")
	for i in 12:
		var l := Label3D.new()
		l.font = font
		l.font_size = 96
		l.outline_size = 30
		l.pixel_size = 0.0052
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.outline_modulate = Color(0.10, 0.05, 0.18)
		l.no_depth_test = true
		l.render_priority = 5
		l.outline_render_priority = 4
		l.visible = false
		add_child(l)
		_words.append(l)
		_word_age.append(9.0)
	for i in 3:
		var o := OmniLight3D.new()
		o.visible = false
		o.light_specular = 0.0
		o.shadow_enabled = false
		add_child(o)
		_lights.append(o)
		_light_left.append(0.0)
	for i in 26:
		var g := Gib.new()
		g.visible = false
		add_child(g)
		_gibs.append(g)


func _star_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [0.12, -0.12]:
		for i in 10:
			var a := TAU * i / 10.0
			var b := TAU * (i + 1) / 10.0
			var p := Vector3(sin(a), cos(a), 0) * (0.6 if i % 2 == 0 else 0.27)
			var q := Vector3(sin(b), cos(b), 0) * (0.6 if i % 2 == 1 else 0.27)
			var c := Vector3(0, 0, side)
			var tri := [c, p, q] if side > 0.0 else [c, q, p]
			var n: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
			for v: Vector3 in tri:
				st.set_normal(n)
				st.add_vertex(v)
	return st.commit()


func _process(dt: float) -> void:
	now += dt
	for r: Ring in [_goo, _chunks, _sparks, _puffs, _stars, _splats, _tracers, _flashes]:
		r.tick(now)
	for i in _words.size():
		if not _words[i].visible:
			continue
		_word_age[i] += dt
		var a := _word_age[i]
		var l := _words[i]
		l.position.y += dt * 0.9 * maxf(1.0 - a, 0.1)
		var s := 1.0 + 0.55 * exp(-a * 9.0) * cos(a * 22.0) if a > 0.05 else a / 0.05
		l.scale = Vector3.ONE * s * float(l.get_meta("size", 1.0))
		l.modulate.a = 1.0 - smoothstep(0.6, 0.95, a)
		l.outline_modulate.a = l.modulate.a
		if a > 0.95:
			l.visible = false
	for i in _lights.size():
		if _light_left[i] > 0.0:
			_light_left[i] -= dt
			var o := _lights[i]
			o.light_energy = maxf(_light_left[i] / float(o.get_meta("t", 0.1)), 0.0) * float(o.get_meta("e", 1.0))
			o.visible = _light_left[i] > 0.0
	for g in _gibs:
		if g.visible:
			_fly(g, dt)
	while not _tinkles.is_empty() and _tinkles[0].at < now:
		var k: Dictionary = _tinkles.pop_front()
		Sfx.at(k.n, k.p, -3.0, 1.0, 70)


func _fly(g: Gib, dt: float) -> void:
	g.age += dt
	if g.age > 7.0:
		g.visible = false
		return
	if g.age > 6.0:
		g.scale = Vector3.ONE * maxf(7.0 - g.age, 0.01) * float(g.get_meta("s", 1.0))
	if g.bounces > 5:
		return
	g.v.y -= 15.0 * dt
	g.position += g.v * dt
	g.rotation += g.spin * dt
	g.trail -= dt
	if g.trail <= 0.0 and g.age < 1.0:
		g.trail = 0.045
		_drop(g.position, g.v * 0.15, _rng.randf_range(0.05, 0.11))
	var h := Island.data.height(g.position.x, g.position.z) + 0.09
	if g.position.y < h and g.v.y < 0.0:
		g.position.y = h
		if g.bounces < 2 and absf(g.v.y) > 2.0:
			splat(g.position, _rng.randf_range(0.3, 0.5))
			Sfx.at("squish", g.position, -12.0)
		g.v = Vector3(g.v.x * 0.62, -g.v.y * 0.42, g.v.z * 0.62)
		g.spin *= 0.6
		g.bounces += 1
		if absf(g.v.y) < 0.9:
			g.bounces = 6


func _r(a: float) -> float:
	return _rng.randf_range(-a, a)


func _at(p: Vector3, s: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * s), p)


func _drop(p: Vector3, v: Vector3, s: float) -> void:
	var c := goo
	c = c.lerp(c.darkened(0.35), _rng.randf() * 0.7)
	_goo.put(_at(p, s), Color(c.r, c.g, c.b, 13.0), Color(v.x, v.y, v.z, now), now)


# ------------------------------------------------------------------------------ goo
## Spray from a hit. dir is the way the bullet was going.
func blood(p: Vector3, dir: Vector3, amount := 1.0) -> void:
	amount *= goo_amount
	if amount <= 0.01:
		puff(p, 3, 0.4, Color(0.95, 0.95, 1.0))
		return
	for i in int(9 * amount):
		var v := dir * _rng.randf_range(0.5, 4.2) + Vector3(_r(2.2), _rng.randf_range(0.4, 3.8), _r(2.2))
		_drop(p, v, _rng.randf_range(0.06, 0.17) * (0.8 + amount * 0.25))
	if _rng.randf() < 0.55 * amount:
		var q := p + dir * _rng.randf_range(0.3, 1.5) + Vector3(_r(0.4), 0, _r(0.4))
		splat(q, _rng.randf_range(0.35, 0.62) * (0.8 + amount * 0.2))


## Big wet pop, for heads and explosions.
func gush(p: Vector3, amount := 1.0) -> void:
	if goo_amount <= 0.01:
		sparkle(p, 14, Color(1.0, 0.85, 0.3))
		return
	for i in int(26 * amount):
		_drop(p, Vector3(_r(3.4), _rng.randf_range(1.5, 7.5), _r(3.4)), _rng.randf_range(0.07, 0.24))
	for i in 3:
		splat(p + Vector3(_r(1.1), 0, _r(1.1)), _rng.randf_range(0.5, 1.0) * sqrt(amount))
	_flashes.put(_at(p, 0.9 * amount), goo.lightened(0.25), Color(now, 0.16, _rng.randf(), 0.0), now)


func splat(p: Vector3, size: float, colour := Color(0, 0, 0, 0), life := 26.0) -> void:
	if goo_amount <= 0.01 and colour.a <= 0.0:
		return
	var h := Island.data.height(p.x, p.z)
	if h < 0.05:
		return
	var n := Island.data.normal(p.x, p.z)
	var up_here := p.y
	# on a deck, dock or built floor the puddle lands there instead of on the ground below
	if up_here - h > 0.9 or on_floors:
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.3, 0), p - Vector3(0, 4.0, 0), 3)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			h = hit.position.y
			n = hit.normal
	var x := n.cross(Vector3(_r(1.0), 0.0, 1.0)).normalized()
	var b := Basis(x, n, x.cross(n)).scaled(Vector3.ONE * size)
	var c := colour if colour.a > 0.0 else goo
	_splats.put(Transform3D(b, Vector3(p.x, h + 0.03, p.z)), c, Color(_rng.randf(), now, life + _rng.randf() * 2.0, 1.0 if colour.a <= 0.0 else 0.0), now)


## Throws a body part. The mesh carries the zombie's own tints.
func gib(mesh: Mesh, xf: Transform3D, velocity: Vector3, tints: Dictionary) -> void:
	var g := _gibs[0]
	for k in _gibs:
		if not k.visible:
			g = k
			break
		if k.age > g.age:
			g = k
	g.mesh = mesh
	g.transform = xf
	g.set_meta("s", xf.basis.get_scale().x)
	g.v = velocity
	g.spin = Vector3(_r(11.0), _r(6.0), _r(11.0))
	g.age = 0.0
	g.bounces = 0
	g.trail = 0.0
	g.visible = true
	for k: String in tints:
		g.set_instance_shader_parameter(k, tints[k])


# ------------------------------------------------------------------------ hard things
func debris(p: Vector3, tier: int, size := 1.0) -> void:
	var c: Color = Parts.TIER_COLOURS[clampi(tier, 0, 2)]
	for i in int(13 * size):
		var k := c.lerp(c.darkened(0.45), _rng.randf())
		_chunks.put(_at(p + Vector3(_r(0.6), _r(0.8), _r(0.6)) * size, _rng.randf_range(0.10, 0.34)), Color(k.r, k.g, k.b, 14.0), Color(_r(3.6), _rng.randf_range(1.0, 5.5), _r(3.6), now), now)
	puff(p, int(5 * size), size, c.lerp(Color.WHITE, 0.55))


func puff(p: Vector3, n: int, size: float, colour: Color) -> void:
	for i in n:
		var v := Vector3(_r(1.0), _rng.randf_range(0.0, 0.9), _r(1.0)).normalized() * _rng.randf_range(1.2, 4.2) * size
		var c := colour.darkened(_rng.randf() * 0.12)
		_puffs.put(_at(p, _rng.randf_range(0.28, 0.62) * size), Color(c.r, c.g, c.b, -0.6), Color(v.x, v.y, v.z, now), now)


func sparkle(p: Vector3, n: int, colour: Color) -> void:
	for i in n:
		var v := Vector3(_r(3.0), _rng.randf_range(0.5, 4.5), _r(3.0))
		_stars.put(_at(p + Vector3(_r(0.3), _r(0.3), _r(0.3)), _rng.randf_range(0.10, 0.22)), Color(colour.r, colour.g, colour.b, 3.0), Color(v.x, v.y, v.z, now), now)


func sparks(p: Vector3, n: Vector3, count := 6) -> void:
	for i in count:
		var v := n * _rng.randf_range(2.0, 6.5) + Vector3(_r(3.0), _r(3.0), _r(3.0))
		_sparks.put(_at(p, _rng.randf_range(0.03, 0.07)), Color(1.0, 0.78, 0.30, 6.0), Color(v.x, v.y, v.z, now), now)


func impact(p: Vector3, n: Vector3) -> void:
	sparks(p, n, 4)
	puff(p + n * 0.05, 2, 0.32, Color(0.92, 0.88, 0.80))
	Sfx.at("impact", p, -5.0, 1.0, 40)
	if _rng.randf() < 0.14:
		Sfx.at("ricochet", p, -6.0, 1.0, 160)


func dirt(p: Vector3, size := 1.0) -> void:
	for i in int(12 * size):
		var c := Color(0.48, 0.32, 0.20).lerp(Color(0.35, 0.55, 0.22), _rng.randf() * 0.5)
		_chunks.put(_at(p + Vector3(_r(0.4), 0.05, _r(0.4)) * size, _rng.randf_range(0.09, 0.26) * size), Color(c.r, c.g, c.b, 13.0), Color(_r(2.2), _rng.randf_range(2.0, 5.5), _r(2.2), now), now)
	puff(p, 4, 0.8 * size, Color(0.72, 0.58, 0.42))


func casing(p: Vector3, v: Vector3, shell := false) -> void:
	var c := Color(0.9, 0.2, 0.18) if shell else SHELL
	_chunks.put(_at(p, 0.075 if shell else 0.05), Color(c.r, c.g, c.b, 13.0), Color(v.x, v.y, v.z, now), now)
	if _tinkles.size() < 6:
		_tinkles.append({at = now + _rng.randf_range(0.5, 0.65), p = p + Vector3(v.x, -1.3, v.z) * 0.5, n = "shell_drop" if shell else "casing"})


# ----------------------------------------------------------------------------- light
func light(p: Vector3, colour: Color, energy: float, reach: float, secs: float) -> void:
	_light_i = (_light_i + 1) % _lights.size()
	var o := _lights[_light_i]
	o.position = p
	o.light_color = colour
	o.omni_range = reach
	o.set_meta("e", energy)
	o.set_meta("t", secs)
	o.light_energy = energy
	o.visible = true
	_light_left[_light_i] = secs


func muzzle(p: Vector3, size: float, colour := Color(1.0, 0.72, 0.22), with_light := true) -> void:
	_flashes.put(_at(p, size), colour, Color(now, 0.075, _rng.randf(), 0.0), now)
	if with_light:
		light(p, colour, 1.8, 7.0, 0.07)


func tracer(a: Vector3, b: Vector3, colour := Color(1.0, 0.85, 0.45), width := 0.05, zig := 0.0, life := 0.11) -> void:
	if a.distance_squared_to(b) < 0.5:
		return
	var d := b - a
	var x := d.cross(Vector3.UP).normalized()
	if x.length_squared() < 0.5:
		x = Vector3.RIGHT
	_tracers.put(Transform3D(Basis(x, x.cross(d).normalized(), d), a), colour, Color(now, life, width, zig), now)


func zap(points: PackedVector3Array) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		tracer(a, b, Color(0.45, 0.85, 1.0), 0.16, 1.0, 0.22)
		tracer(a, b, Color(0.75, 0.55, 1.0), 0.09, 1.8, 0.18)
		_flashes.put(_at(b, 0.7), Color(0.5, 0.85, 1.0), Color(now, 0.14, _rng.randf(), 0.0), now)
		light(b, Color(0.5, 0.8, 1.0), 2.4, 7.0, 0.16)


func flame(p: Vector3, v: Vector3) -> void:
	for i in 2:
		var hot := _rng.randf()
		var c := Color(1.0, 0.30, 0.06).lerp(Color(1.0, 0.85, 0.25), hot)
		var q := v * _rng.randf_range(0.75, 1.15) + Vector3(_r(1.2), _r(0.8), _r(1.2))
		_puffs.put(_at(p, _rng.randf_range(0.35, 0.8)), Color(c.r, c.g, c.b, -2.0), Color(q.x, q.y, q.z, now - 0.25), now)


func explosion(p: Vector3, radius: float, colour := Color(1.0, 0.55, 0.12)) -> void:
	_flashes.put(_at(p + Vector3(0, 0.6, 0), radius * 0.85), colour, Color(now, 0.22, _rng.randf(), 0.0), now)
	_flashes.put(_at(p + Vector3(0, 0.6, 0), radius * 1.25), Color(1.0, 0.95, 0.8), Color(now, 0.34, 0.0, 1.0), now)
	for i in 16:
		var v := Vector3(_r(1.0), _rng.randf_range(0.1, 1.1), _r(1.0)).normalized() * _rng.randf_range(4.0, 13.0) * radius * 0.2
		var c := [Color(1.0, 0.75, 0.2), Color(1.0, 0.42, 0.08), Color(0.32, 0.26, 0.36), Color(0.55, 0.50, 0.58)][i % 4] as Color
		_puffs.put(_at(p + Vector3(0, 0.4, 0), _rng.randf_range(0.7, 1.5) * radius * 0.28), Color(c.r, c.g, c.b, -1.5), Color(v.x, v.y, v.z, now), now)
	sparks(p + Vector3(0, 0.5, 0), Vector3.UP, 14)
	dirt(p, 1.3)
	splat(p, radius * 0.42, Color(0.10, 0.07, 0.12), 18.0)
	light(p + Vector3(0, 1.2, 0), colour, 5.0, radius * 3.2, 0.28)
	word(p + Vector3(0, 1.8, 0), "boom", Color(1.0, 0.82, 0.18), 1.5)
	Sfx.at("boom", p, 3.0)
	shook.emit(p, radius * 0.16)


# ----------------------------------------------------------------------------- words
## text is either a key of WORDS (a random one is picked) or shown as is.
func word(p: Vector3, text: String, colour: Color, size := 1.0) -> void:
	_word_i = (_word_i + 1) % _words.size()
	var l := _words[_word_i]
	l.text = WORDS[text][_rng.randi() % WORDS[text].size()] if WORDS.has(text) else text
	l.modulate = colour
	l.outline_modulate = Color(0.10, 0.05, 0.18)
	l.position = p + Vector3(_r(0.2), 0, _r(0.2))
	l.set_meta("size", size)
	l.scale = Vector3.ONE * 0.01
	l.visible = true
	_word_age[_word_i] = 0.0
