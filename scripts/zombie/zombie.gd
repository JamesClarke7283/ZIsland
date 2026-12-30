# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Zombie
extends Node3D
## One zombie: its state, its hit shapes, and a fully procedural body.
## [Horde] moves it; this class only decides how it looks while it does.

enum {RISE, WALK, ATTACK, VAULT, SPIT, SLAM, DEAD}
enum {FALL_BACK, FALL_FRONT, BLAST, HEADLESS, SPLODE}

const HIPS := 1
const LEG_L := 2
const SHIN_L := 3
const FOOT_L := 4
const LEG_R := 5
const SHIN_R := 6
const FOOT_R := 7
const SPINE := 8
const CHEST := 9
const ARM_L := 10
const FORE_L := 11
const HAND_L := 12
const ARM_R := 13
const FORE_R := 14
const HAND_R := 15
const HEAD := 16
const JAW := 17

## per kind: head radius, head lift, torso radius, arm radius, leg radius
const SHAPES := [
	[0.215, 0.17, 0.215, 0.095, 0.115],
	[0.205, 0.17, 0.185, 0.085, 0.10],
	[0.235, 0.17, 0.44, 0.17, 0.17],
	[0.205, 0.15, 0.46, 0.10, 0.13],
	[0.215, 0.17, 0.205, 0.09, 0.11],
	[0.235, 0.18, 0.30, 0.12, 0.13],
]
const STRIDE := {"shamble": 1.15, "sprint": 2.5, "stomp": 1.7, "waddle": 0.95}

# --- state shared by every peer
var id := 0
var kind := 0
var info: Dictionary
var act := RISE
var act_t := 0.0
var act_len := 1.0
var yaw := 0.0
var lost := 0              ## bit per Foes part that has come off
var crawling := false

# --- host only
var hp := 1.0
var max_hp := 1.0
var limb_hp := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var pace_want := 1.5
var node := -1
var vel := Vector2.ZERO
var push := Vector2.ZERO
var goal := Vector2.ZERO
var think := 0.0
var block: Piece
var prey := 0              ## peer id being attacked, 0 when hitting a wall
var struck := false
var stagger := 0.0
var cool := 0.0
var burn := 0.0
var burn_by := 0
var idle_for := 0.0
var last_spot := Vector2.ZERO
var stuck := 0             ## how many checks in a row it had not moved
var detour := Vector2.ZERO ## walked to first while detour_t runs
var detour_t := 0.0
var hop_from := Vector3.ZERO
var hop_to := Vector3.ZERO
var hop_node := -1
var leaping := false       ## the hop is a jump at somebody up high, and ends where it began
var hops_off := false      ## means to step off the ledge ahead
var climbs := false        ## no path anywhere: goes over cliffs
var lost_for := 0.0
var fall := 0.0            ## speed of the fall it is in
var last_hit_by := 0

# --- client interpolation
var net_from := Vector3.ZERO
var net_to := Vector3.ZERO
var net_t := 1.0

# --- looks
var skel: Skeleton3D
var body: MeshInstance3D
var gibs := {}
var tints := {}
var seed_f := 0.0
var pace := 0.0            ## metres per second actually covered, smoothed
var gait := 0.0
var clock := 0.0
var crawl_k := 0.0
var flash := 0.0
var flinch := Vector3.ZERO
var sink := 0.0
var fly := Vector3.ZERO
var fly_spin := Vector3.ZERO
var death := FALL_BACK
var tilt := Vector3.ZERO
var swing_side := 1.0
var hush := 0              ## msec before it may cry out again
var foot := 0              ## which foot is down, for the sound of it
var _last := Vector3.ZERO
var _due := 0.0
var _far := false
var _mat_far: Material
var _hip_rest := Vector3.ZERO


func build(k: int) -> void:
	kind = k
	info = Foes.DATA[k]
	var sc: Node3D = (load("res://assets/models/characters/%s.glb" % info.model) as PackedScene).instantiate()
	add_child(sc)
	skel = sc.find_children("*", "Skeleton3D", true, false)[0]
	for n: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		if n.name.begins_with("gib_"):
			gibs[String(n.name).substr(4, 4).trim_suffix("_")] = n.mesh
			n.queue_free()
		else:
			body = n
	body.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.extra_cull_margin = 0.6
	body.lod_bias = 0.5           # crowds are heavy, and nobody misses the extra triangles
	_mat_far = load("res://materials/toon_far.tres")
	_hip_rest = skel.get_bone_rest(HIPS).origin
	scale = Vector3.ONE * float(info.scale)


## Resets a pooled zombie for a new life.
func revive(new_id: int, at: Vector3, face: float, look_seed: int) -> void:
	id = new_id
	position = at
	_last = at
	net_from = at
	net_to = at
	net_t = 1.0
	yaw = face
	act = RISE
	act_t = 0.0
	act_len = 1.5 if kind != Foes.BOSS else 3.0
	lost = 0
	crawling = false
	crawl_k = 0.0
	flash = 0.0
	flinch = Vector3.ZERO
	sink = 0.0
	tilt = Vector3.ZERO
	pace = 0.0
	vel = Vector2.ZERO
	push = Vector2.ZERO
	stuck = 0
	detour_t = 0.0
	block = null
	prey = 0
	stagger = 0.0
	cool = 0.0
	burn = 0.0
	idle_for = 0.0
	node = -1
	leaping = false
	hops_off = false
	climbs = false
	lost_for = 0.0
	fall = 0.0
	think = 0.0
	last_hit_by = 0
	visible = true
	rotation = Vector3(0, face, 0)
	skel.position = Vector3.ZERO
	skel.rotation = Vector3.ZERO
	skel.reset_bone_poses()
	var r := RandomNumberGenerator.new()
	r.seed = look_seed
	seed_f = r.randf() * 10.0
	clock = seed_f * 3.0
	gait = r.randf() * TAU
	swing_side = 1.0 if r.randf() < 0.5 else -1.0
	var pick := func(list: Array) -> Color: return Color(list[r.randi() % list.size()])
	tints = {tint_shirt = pick.call(Foes.SHIRTS), tint_pants = pick.call(Foes.PANTS), tint_hair = pick.call(Foes.HAIRS), tint_skin = Color.WHITE.lerp(pick.call(Foes.SKINS), 0.35)}
	if kind == Foes.BOSS:
		tints = {tint_shirt = Color.WHITE, tint_pants = Color.WHITE, tint_hair = Color.WHITE, tint_skin = Color.WHITE}
	for k: String in tints:
		var c: Color = tints[k]
		body.set_instance_shader_parameter(k, Vector3(c.r, c.g, c.b))
	body.set_instance_shader_parameter("flash", Color(1, 1, 1, 0))


func alive() -> bool:
	return act != DEAD


func has_part(part: int) -> bool:
	return not (lost >> part & 1)


func begin(new_act: int, secs: float) -> void:
	act = new_act
	act_t = 0.0
	act_len = secs
	struck = false
	if new_act == ATTACK:
		swing_side = -swing_side


# ------------------------------------------------------------------------- hit shapes
func bone_at(b: int) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(b).origin


func head_at() -> Vector3:
	return skel.global_transform * (skel.get_bone_global_pose(HEAD) * Vector3(0, SHAPES[kind][1], 0))


func middle() -> Vector3:
	if crawling:
		return position + Vector3(0, 0.3 * scale.y, 0)
	return position + Vector3(0, float(info.height) * 0.55, 0)


static func _ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ab := b - a
	var ao := o - a
	var ab_d := ab.dot(d)
	var ab_o := ab.dot(ao)
	var ab_2 := ab.length_squared()
	var m := ab_2 - ab_d * ab_d
	var s := 0.0
	if m > 0.00001:
		s = clampf((ab_o - ab_d * d.dot(ao)) / m, 0.0, 1.0)
	var t := maxf((a + ab * s - o).dot(d), 0.0)
	if ab_2 > 0.00001:
		s = clampf((o + d * t - a).dot(ab) / ab_2, 0.0, 1.0)
		t = maxf((a + ab * s - o).dot(d), 0.0)
	var gap := (o + d * t).distance_squared_to(a + ab * s)
	if gap > r * r:
		return -1.0
	return maxf(t - sqrt(r * r - gap), 0.0)


## Tests a bullet against the current pose. Returns {} or {t, part, at}.
func ray(o: Vector3, d: Vector3, reach: float) -> Dictionary:
	var c := middle()
	var big := float(info.height) * 0.75
	var along := (c - o).dot(d)
	if along < -big or along > reach + big or (o + d * along).distance_squared_to(c) > big * big:
		return {}
	var g: Array = SHAPES[kind]
	var k := scale.x
	var best := reach
	var part := -1
	if has_part(Foes.HEAD):
		var h := head_at()
		var t := _ray_capsule(o, d, h, h + Vector3(0, 0.02, 0), g[0] * k)
		if t >= 0.0 and t < best:
			best = t - 0.12       # heads win ties, it feels better
			part = Foes.HEAD
	var t2 := _ray_capsule(o, d, bone_at(HIPS), bone_at(CHEST) + Vector3(0, 0.12 * k, 0) * (0.3 if crawling else 1.0), g[2] * k)
	if t2 >= 0.0 and t2 < best:
		best = t2
		part = Foes.BODY
	for a: Array in [[Foes.ARM_L, ARM_L, FORE_L, HAND_L, g[3]], [Foes.ARM_R, ARM_R, FORE_R, HAND_R, g[3]], [Foes.LEG_L, LEG_L, SHIN_L, FOOT_L, g[4]], [Foes.LEG_R, LEG_R, SHIN_R, FOOT_R, g[4]]]:
		var leg: bool = a[0] >= Foes.LEG_L
		if not has_part(a[0]) and not leg:
			continue
		var p := bone_at(a[1])
		var q := bone_at(a[2])
		var t := _ray_capsule(o, d, p, q, a[4] * k)
		if t >= 0.0 and t < best:
			best = t
			part = a[0]
		if has_part(a[0]):
			t = _ray_capsule(o, d, q, bone_at(a[3]), a[4] * k)
			if t >= 0.0 and t < best:
				best = t
				part = a[0]
	if part < 0:
		return {}
	best = maxf(best, 0.0)
	return {t = best, part = part, at = o + d * (best + (0.12 if part == Foes.HEAD else 0.0))}


# ---------------------------------------------------------------------- coming apart
## Takes a part off, on every peer. dir is the way the hit travelled.
func sever(part: int, dir: Vector3, force := 1.0) -> void:
	if not has_part(part):
		return
	lost |= 1 << part
	var bone: int
	var mesh: Mesh
	var at: Vector3
	match part:
		Foes.HEAD:
			bone = HEAD
			mesh = gibs.get("head")
			at = head_at()
		Foes.ARM_L, Foes.ARM_R:
			bone = ARM_L if part == Foes.ARM_L else ARM_R
			mesh = gibs.get("arm")
			at = bone_at(FORE_L if part == Foes.ARM_L else FORE_R)
		_:
			bone = SHIN_L if part == Foes.LEG_L else SHIN_R
			mesh = gibs.get("leg")
			at = bone_at(FOOT_L if part == Foes.LEG_L else FOOT_R) + Vector3(0, 0.15, 0)
	skel.set_bone_pose_scale(bone, Vector3.ONE * 0.0001)
	if Fx.current:
		var v := dir * randf_range(2.0, 4.5) * force + Vector3(randf_range(-1.5, 1.5), randf_range(3.0, 6.5), randf_range(-1.5, 1.5))
		var t := {}
		for k: String in tints:
			t[k] = Vector3(tints[k].r, tints[k].g, tints[k].b)
		if mesh:
			Fx.current.gib(mesh, Transform3D(Basis(Vector3.UP, yaw).scaled(scale), at), v, t)
		Fx.current.gush(at, 1.1 if part == Foes.HEAD else 0.6)
	if part >= Foes.LEG_L:
		crawling = true


func hit_react(part: int, dir: Vector3, strength: float) -> void:
	flash = 0.75
	var local := Basis(Vector3.UP, -yaw) * dir
	var s := clampf(strength, 0.2, 1.4)
	flinch += Vector3(local.z * 0.55, (0.5 if part in [Foes.ARM_L, Foes.LEG_L] else -0.5 if part in [Foes.ARM_R, Foes.LEG_R] else randf_range(-0.2, 0.2)), -local.x * 0.5) * s
	flinch = flinch.limit_length(1.1)


func die(how: int, dir: Vector3, force: float) -> void:
	act = DEAD
	act_t = 0.0
	death = how
	sink = 0.0
	if crawling and how != BLAST and how != SPLODE:
		death = FALL_FRONT
	fly = Vector3.ZERO
	if how == BLAST:
		fly = (dir + Vector3(0, 0.9, 0)).normalized() * (5.0 + 4.0 * force) / maxf(scale.x, 1.0)
		fly_spin = Vector3(randf_range(-7, 7), randf_range(-4, 4), randf_range(-7, 7))
	elif how == SPLODE:
		visible = false


# ------------------------------------------------------------------------- animation
## Moves bones. Called every frame, but far zombies only pose every few frames.
func animate(dt: float, eye: Vector3, ahead: Vector3) -> void:
	var step := position - _last
	_last = position
	step.y = 0.0
	var v := step.length() / maxf(dt, 0.0001)
	if v > 14.0:
		v = 0.0
	pace = lerpf(pace, v, 1.0 - exp(-10.0 * dt))
	clock += dt
	if act == DEAD:
		_dead(dt)
	if flash > 0.0:
		flash = maxf(flash - dt * 5.0, 0.0)
		body.set_instance_shader_parameter("flash", Color(1, 1, 1, flash * flash))
	flinch *= exp(-9.0 * dt)
	if crawling:
		crawl_k = minf(crawl_k + dt * 3.2, 1.0)
	gait = fmod(gait + pace * dt / (float(STRIDE[info.walk]) * scale.x * (0.62 if crawling else 1.0)) * TAU, TAU)
	if act != DEAD:
		rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-9.0 * dt))

	var to := position - eye
	var d2 := to.length_squared()
	var far := d2 > 480.0
	if far != _far:
		_far = far
		body.material_override = _mat_far if far else null
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if d2 > 1400.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_due += dt
	var wait := 0.0 if d2 < 260.0 else 0.030 if d2 < 1000.0 else 0.055
	if d2 > 16.0 and to.dot(ahead) < 0.0:
		wait = 0.12
	if _due < wait:
		return
	_due = 0.0
	_pose()


func _rot(b: int, x: float, y := 0.0, z := 0.0) -> void:
	skel.set_bone_pose_rotation(b, Quaternion.from_euler(Vector3(x, y, z)))


func _pose() -> void:
	var s := sin(gait)
	var c := cos(gait)
	var amp := clampf(pace / 1.1, 0.0, 1.0)
	var t := clock
	var idle := sin(t * 1.7 + seed_f)
	# hips xyz, spine, chest, head, jaw, arms (x, z), elbows, legs, knees
	var hy := 0.0
	var hr := Vector3.ZERO
	var sp := Vector3.ZERO
	var ch := Vector3.ZERO
	var hd := Vector3.ZERO
	var jaw := -0.22 - 0.16 * absf(sin(t * 1.9 + seed_f))
	var ar := Vector3.ZERO
	var al := Vector3.ZERO
	var er := 0.3
	var el := 0.3
	var lr := 0.0
	var ll := 0.0
	var kr := 0.0
	var kl := 0.0
	match info.walk:
		"shamble":
			hy = (absf(c) - 0.7) * 0.035 * amp
			hr = Vector3(-0.05, 0.12 * s * amp, 0.075 * s * amp)
			lr = 0.52 * s * amp
			ll = -0.40 * s * amp
			kr = -(0.12 + 0.75 * maxf(c, 0.0)) * amp
			kl = -(0.10 + 0.38 * maxf(-c, 0.0)) * amp
			sp = Vector3(-0.15 + idle * 0.03, 0, -0.07 * s * amp)
			ch = Vector3(-0.07, -0.16 * s * amp, 0)
			hd = Vector3(0.14 + idle * 0.05, sin(t * 0.7 + seed_f) * 0.22, 0.24 * sin(t * 0.9 + seed_f * 2.0))
			ar = Vector3(1.28 + 0.13 * sin(t * 1.4 + seed_f) - 0.10 * s, 0, 0.10)
			al = Vector3(1.05 + 0.15 * sin(t * 1.1 + seed_f * 3.0) + 0.10 * s, 0, -0.12)
			er = 0.25 + 0.12 * idle
			el = 0.42 - 0.12 * idle
		"sprint":
			amp = clampf(pace / 3.0, 0.0, 1.0)
			hy = -0.05 * amp + absf(c) * 0.09 * amp
			hr = Vector3(-0.14 * amp, 0.14 * s, 0)
			lr = 0.98 * s * amp + 0.12
			ll = -0.98 * s * amp + 0.12
			kr = -(0.30 + 1.15 * maxf(c, 0.0)) * amp - 0.05
			kl = -(0.30 + 1.15 * maxf(-c, 0.0)) * amp - 0.05
			sp = Vector3(-0.32 * amp - 0.10, 0, 0)
			ch = Vector3(-0.12, -0.22 * s * amp, 0)
			hd = Vector3(0.42 * amp + 0.05, 0.12 * sin(t * 5.0), 0.18 * sin(t * 6.0 + seed_f))
			if seed_f < 5.0:
				ar = Vector3(-0.95 + 0.18 * sin(t * 13.0), 0, 0.42)
				al = Vector3(-0.95 + 0.18 * sin(t * 12.0 + 1.0), 0, -0.42)
				er = 0.15
				el = 0.15
			else:
				ar = Vector3(1.75 + 0.5 * sin(t * 11.0), 0, 0.25)
				al = Vector3(1.75 + 0.5 * sin(t * 12.0 + 2.0), 0, -0.25)
				er = 0.55
				el = 0.55
			jaw = -0.5 - 0.15 * sin(t * 9.0)
		"stomp":
			hy = (absf(c) - 0.6) * 0.06 * amp
			hr = Vector3(-0.08, 0.16 * s * amp, 0.13 * s * amp)
			lr = 0.50 * s * amp
			ll = -0.50 * s * amp
			kr = -(0.10 + 0.70 * maxf(c, 0.0)) * amp
			kl = -(0.10 + 0.70 * maxf(-c, 0.0)) * amp
			sp = Vector3(-0.20 + idle * 0.025, 0, -0.10 * s * amp)
			ch = Vector3(-0.10, -0.20 * s * amp, 0)
			hd = Vector3(0.24, 0.10 * sin(t * 0.8), 0.06 * idle)
			ar = Vector3(0.28 - 0.42 * s * amp, 0, 0.26 + 0.03 * idle)
			al = Vector3(0.28 + 0.42 * s * amp, 0, -0.26 - 0.03 * idle)
			er = 0.42
			el = 0.42
		"waddle":
			hy = (absf(c) - 0.5) * 0.05 * amp
			hr = Vector3(0.05, 0.10 * s * amp, 0.24 * s * amp)
			lr = 0.42 * s * amp
			ll = -0.42 * s * amp
			kr = -0.45 * maxf(c, 0.0) * amp
			kl = -0.45 * maxf(-c, 0.0) * amp
			sp = Vector3(0.05, 0, -0.10 * s * amp)
			hd = Vector3(0.05 + idle * 0.06, sin(t * 0.6) * 0.2, 0.14 * s)
			ar = Vector3(0.45 + 0.1 * idle, 0, 0.75 + 0.12 * s * amp)
			al = Vector3(0.45 - 0.1 * idle, 0, -0.75 + 0.12 * s * amp)
	if kind == Foes.SPITTER:
		skel.set_bone_pose_scale(JAW, Vector3.ONE * (1.0 + 0.10 * sin(t * 3.0) + (1.0 if act == SPIT and act_t < act_len * 0.5 else 0.0) * act_t / act_len * 2.0))
		jaw = 0.0

	var drop := 0.0
	match act:
		RISE:
			var p := act_t / act_len
			drop = -(1.0 - smoothstep(0.0, 0.92, p)) * float(info.height) / scale.y
			var k := 1.0 - smoothstep(0.55, 1.0, p)
			ar = ar.lerp(Vector3(2.75 + 0.3 * sin(t * 9.0), 0, 0.2), k)
			al = al.lerp(Vector3(2.6 + 0.3 * sin(t * 8.0 + 2.0), 0, -0.2), k)
			hd.x += 0.35 * k
			hr.y += 0.25 * sin(t * 7.0) * k
		ATTACK:
			var p := clampf(act_t / act_len, 0.0, 1.0)
			var up := smoothstep(0.0, 0.34, p) * (1.0 - smoothstep(0.36, 0.50, p))
			var hitk := smoothstep(0.36, 0.48, p) * (1.0 - smoothstep(0.62, 1.0, p))
			if info.walk == "stomp":
				ar = ar.lerp(Vector3(2.7, 0, 0.25), up).lerp(Vector3(0.65, 0, -0.1), hitk)
				al = al.lerp(Vector3(2.7, 0, -0.25), up).lerp(Vector3(0.65, 0, 0.1), hitk)
				er = lerpf(er, 0.7, up)
				el = lerpf(el, 0.7, up)
				sp.x += 0.30 * up - 0.45 * hitk
			else:
				var main := Vector3(2.35, 0, 0.35 * swing_side)
				var blow := Vector3(0.70, 0, -0.45 * swing_side)
				if swing_side > 0.0:
					ar = ar.lerp(main, up).lerp(blow, hitk)
					al = al.lerp(Vector3(1.5, 0, -0.1), up)
				else:
					al = al.lerp(main, up).lerp(blow, hitk)
					ar = ar.lerp(Vector3(1.5, 0, 0.1), up)
				ch.y += (0.45 * up - 0.75 * hitk) * swing_side
				sp.x += 0.12 * up - 0.34 * hitk
			hd.x += -0.1 * up + 0.2 * hitk
			jaw = -0.75 * maxf(up, hitk)
		SPIT:
			var p := act_t / act_len
			var up := smoothstep(0.0, 0.42, p) * (1.0 - smoothstep(0.45, 0.55, p))
			var out := smoothstep(0.46, 0.56, p) * (1.0 - smoothstep(0.7, 1.0, p))
			sp.x += 0.45 * up - 0.45 * out
			hd.x += 0.55 * up - 0.35 * out
			ar = ar.lerp(Vector3(-0.5, 0, 0.6), maxf(up, out))
			al = al.lerp(Vector3(-0.5, 0, -0.6), maxf(up, out))
		SLAM:
			var p := act_t / act_len
			var up := smoothstep(0.0, 0.45, p) * (1.0 - smoothstep(0.48, 0.56, p))
			var down := smoothstep(0.48, 0.57, p) * (1.0 - smoothstep(0.75, 1.0, p))
			ar = ar.lerp(Vector3(3.0, 0, 0.3), up).lerp(Vector3(0.9, 0, -0.1), down)
			al = al.lerp(Vector3(3.0, 0, -0.3), up).lerp(Vector3(0.9, 0, 0.1), down)
			sp.x += 0.35 * up - 0.75 * down
			hy += 0.10 * up - 0.22 * down
			lr += 0.45 * down
			ll += 0.45 * down
			kr -= 0.85 * down
			kl -= 0.85 * down
			jaw = -0.8
		VAULT:
			var p := clampf(act_t / act_len, 0.0, 1.0)
			var k := sin(p * PI)
			hr.x -= 0.75 * k
			lr = lerpf(lr, 1.25, k)
			ll = lerpf(ll, 0.95, k)
			kr = lerpf(kr, -1.6, k)
			kl = lerpf(kl, -1.4, k)
			ar = ar.lerp(Vector3(1.9, 0, 0.2), k)
			al = al.lerp(Vector3(1.7, 0, -0.2), k)
		DEAD:
			jaw = -0.6
			var k := smoothstep(0.0, 0.35, act_t)
			if death == HEADLESS and act_t < 1.15:
				ar = Vector3(1.6 + 0.6 * sin(t * 15.0), 0, 0.5)
				al = Vector3(1.6 + 0.6 * sin(t * 14.0 + 2.0), 0, -0.5)
			else:
				lr = lerpf(lr, 0.25 + 0.2 * sin(seed_f * 5.0), k)
				ll = lerpf(ll, -0.1, k)
				kr = lerpf(kr, -0.5, k)
				kl = lerpf(kl, -0.15, k)
				ar = ar.lerp(Vector3(0.4, 0, 1.25), k)
				al = al.lerp(Vector3(0.6, 0, -1.05), k)
				er = lerpf(er, 0.5, k)
				hd = hd.lerp(Vector3(0.2, 0.5, 0.2), k)

	if crawl_k > 0.0:
		var k := smoothstep(0.0, 1.0, crawl_k)
		var pull := sin(gait)
		hy = lerpf(hy, 0.20 / 0.8 * _hip_rest.y - _hip_rest.y + 0.02 * absf(pull), k)
		hr = hr.lerp(Vector3(-1.36, 0.10 * pull, 0.10 * pull), k)
		sp = sp.lerp(Vector3(0.28, 0, 0.10 * pull), k)
		ch = ch.lerp(Vector3(0.26, 0.10 * pull, 0), k)
		hd = hd.lerp(Vector3(0.85, 0.2 * sin(t), 0.15 * sin(t * 1.3)), k)
		if act != ATTACK and act != DEAD:
			ar = ar.lerp(Vector3(2.15 + 0.55 * pull, 0, 0.35), k)
			al = al.lerp(Vector3(2.15 - 0.55 * pull, 0, -0.35), k)
			er = lerpf(er, 0.45 - 0.35 * pull, k)
			el = lerpf(el, 0.45 + 0.35 * pull, k)
		lr = lerpf(lr, -0.05 + 0.18 * pull, k)
		ll = lerpf(ll, -0.05 - 0.18 * pull, k)
		kr = lerpf(kr, -0.12, k)
		kl = lerpf(kl, -0.12, k)

	skel.set_bone_pose_position(HIPS, _hip_rest + Vector3(0, hy + drop, 0))
	_rot(HIPS, hr.x, hr.y, hr.z)
	_rot(SPINE, sp.x + flinch.x * 0.5, sp.y + flinch.y * 0.5, sp.z + flinch.z * 0.5)
	_rot(CHEST, ch.x + flinch.x * 0.5, ch.y + flinch.y * 0.5, ch.z + flinch.z * 0.5)
	_rot(LEG_R, lr - hr.x * (1.0 - crawl_k), 0, -hr.z)
	_rot(LEG_L, ll - hr.x * (1.0 - crawl_k), 0, -hr.z)
	_rot(SHIN_R, kr)
	_rot(SHIN_L, kl)
	_rot(FOOT_R, -(lr + kr) * 0.6)
	_rot(FOOT_L, -(ll + kl) * 0.6)
	if has_part(Foes.HEAD):
		_rot(HEAD, hd.x + flinch.x * 0.6, hd.y + flinch.y * 0.4, hd.z)
		_rot(JAW, jaw)
	if has_part(Foes.ARM_R):
		_rot(ARM_R, ar.x, ar.y, ar.z)
		_rot(FORE_R, er)
	if has_part(Foes.ARM_L):
		_rot(ARM_L, al.x, al.y, al.z)
		_rot(FORE_L, el)


func _dead(dt: float) -> void:
	act_t += dt
	match death:
		BLAST:
			if fly != Vector3.ZERO:
				fly.y -= 16.0 * dt
				position += fly * dt
				skel.rotation += fly_spin * dt
				skel.position.y = 0.25
				var h := Island.data.height(position.x, position.z)
				# decks and roofs catch the flying ones
				var q := PhysicsRayQueryParameters3D.create(position + Vector3(0, 0.6, 0) - fly * dt, position, 3)
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				if hit and hit.normal.y > 0.5:
					h = maxf(h, hit.position.y)
				if position.y < h and fly.y < 0.0:
					position.y = h
					if fly.y < -5.0:
						fly = Vector3(fly.x * 0.5, -fly.y * 0.3, fly.z * 0.5)
						fly_spin *= 0.5
						if Fx.current:
							Fx.current.splat(position, 0.7)
					else:
						fly = Vector3.ZERO
						act_t = maxf(act_t, 0.6)
			else:
				skel.rotation.x = lerp_angle(skel.rotation.x, 1.5, 1.0 - exp(-8.0 * dt))
				skel.rotation.z = lerp_angle(skel.rotation.z, 0.0, 1.0 - exp(-8.0 * dt))
				skel.position.y = lerpf(skel.position.y, 0.16, 1.0 - exp(-8.0 * dt))
		HEADLESS:
			if act_t < 1.15:
				# runs on for a moment without noticing
				var f := Vector3(-sin(yaw), 0, -cos(yaw)) * dt * 1.6 * (1.0 - act_t * 0.5)
				position += f
				position.y = maxf(position.y, Island.data.height(position.x, position.z))
				yaw += sin(clock * 6.0) * dt * 3.0
				rotation.y = yaw
			else:
				_topple(dt, 1.0, act_t - 1.15)
		FALL_BACK:
			_topple(dt, 1.0, act_t)
		FALL_FRONT:
			_topple(dt, -1.0, act_t)
	if act_t > 4.5:
		sink += dt * 0.55
		position.y -= dt * 0.55


func _topple(_dt: float, way: float, t: float) -> void:
	if crawling:
		return
	var p := clampf(t / 0.55, 0.0, 1.0)
	var a := p * p * 1.5
	if t > 0.55:
		a = 1.5 - 0.14 * exp(-(t - 0.55) * 7.0) * absf(sin((t - 0.55) * 14.0))
	skel.rotation.x = a * way
	skel.position.y = 0.17 * p
	skel.position.z = 0.35 * p * way * -1.0


## True once the corpse can go back to the pool.
func gone() -> bool:
	return act == DEAD and (sink > 0.75 or not visible)
