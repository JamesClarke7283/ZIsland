# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Rig
extends Node3D
## A survivor's body: outfit, legs, torso and two arms, each with its own thing to hold. A hand with nothing to
## do helps the other one.
## Everything is posed in code, so the same rig serves the player, teammates and the menu.

const HOLDS := {
	# grip position relative to the chest pivot and chest twist, for the right hand with the left one helping.
	# In the left hand everything is mirrored.
	"pistol": [Vector3(0.24, 0.05, -0.36), -0.45],
	"rifle": [Vector3(0.23, -0.01, -0.20), -0.85],
	"hip": [Vector3(0.31, -0.24, -0.14), -0.75],
	"shoulder": [Vector3(0.24, 0.12, -0.14), -0.75],
	"hammer": [Vector3(0.24, -0.06, -0.26), 0.0],
	"part": [Vector3(0.27, -0.20, -0.34), 0.0],
	"heft": [Vector3(0.29, -0.20, -0.20), 0.0],
	"empty": [Vector3(0.24, -0.50, 0.0), 0.0],
}
## The same with one hand only.
const ALONE := {
	"pistol": Vector3(0.27, 0.04, -0.36), "rifle": Vector3(0.29, -0.13, -0.18), "hip": Vector3(0.34, -0.27, -0.12),
	"shoulder": Vector3(0.27, 0.12, -0.12), "hammer": Vector3(0.24, -0.06, -0.26), "part": Vector3(0.31, -0.22, -0.32),
	"heft": Vector3(0.29, -0.20, -0.20), "empty": Vector3(0.24, -0.50, 0.0),
}
const PIVOT := Vector3(0, 1.06, 0)
const UPPER := 0.235
const LOWER := 0.262


## One hand and what is in it. The first one is the left, for the left mouse button.
class Grip:
	extends RefCounted
	var i := 0
	var side := 1.0            ## 1 for the right hand, -1 for the left
	var id := ""
	var kind := "empty"        ## see HOLDS
	var node: Node3D
	var muzzle: Node3D
	var support: Node3D        ## where the other hand goes
	var eject: Node3D
	var spinner: Node3D
	var spin := 0.0
	var recoil := 0.0
	var reload_t := -1.0       ## 0..1 while reloading
	var swing_t := -1.0        ## 0..1 while chopping, mining or punching
	var pos := Vector3.ZERO

	func _init(n: int) -> void:
		i = n
		side = 2.0 * n - 1.0


var skel: Skeleton3D
var meshes: Array[MeshInstance3D] = []
var hands: Array[Grip] = [Grip.new(0), Grip.new(1)]

# the first hand, for everybody who only cares about one
var recoil: float:
	get: return hands[0].recoil
	set(v): hands[0].recoil = v
var reload_t: float:
	get: return hands[0].reload_t
	set(v): hands[0].reload_t = v

# driven from outside
var move := Vector2.ZERO        ## local velocity, x right, y forward
var aim_pitch := 0.0
var aiming := false
var airborne := false
var downed := false
var raised := 1.0               ## 0 gun lowered (sprinting), 1 at the ready
var swing_t := -1.0             ## 0..1 while swinging the bat
var throw_t := -1.0             ## the same for throwing fruit
var throw_hand := 0
var cheer := 0.0

var _gait := 0.0
var _clock := 0.0
var _speed := 0.0
var _down := 0.0
var _air := 0.0
var _twist := 0.0
var _bat: Node3D
var _ghost := false
var _hip_rest: Vector3
var _shoulder_r: Vector3
var _shoulder_l: Vector3
var _hold_twist := 0.0


func _init() -> void:
	name = "Rig"


func _ready() -> void:
	var sc: Node3D = (load("res://assets/models/characters/player.glb") as PackedScene).instantiate()
	add_child(sc)
	skel = sc.find_children("*", "Skeleton3D", true, false)[0]
	for m: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		meshes.append(m)
	_hip_rest = skel.get_bone_rest(Zombie.HIPS).origin
	_shoulder_r = skel.get_bone_rest(Zombie.ARM_R).origin
	_shoulder_l = skel.get_bone_rest(Zombie.ARM_L).origin
	_bat = _load_held("bat")
	_bat.visible = false
	add_child(_bat)
	if not has_meta("dressed"):
		dress(Settings.look())


func dress(look: Dictionary) -> void:
	set_meta("dressed", true)
	if meshes.is_empty():
		await ready
	var hat: String = Settings.HATS[clampi(int(look.get("hat", 0)), 0, Settings.HATS.size() - 1)]
	var pick := func(list: Array, k: String) -> Vector3:
		var c := Color(list[int(look.get(k, 0)) % list.size()])
		return Vector3(c.r, c.g, c.b)
	for m in meshes:
		var n := String(m.name)
		if n.contains("_hat_") or n.contains("_hair_"):
			m.visible = n.contains(hat)
		m.set_instance_shader_parameter("tint_shirt", pick.call(Settings.SHIRTS, "shirt"))
		m.set_instance_shader_parameter("tint_skin", pick.call(Settings.SKINS, "skin"))
		m.set_instance_shader_parameter("tint_hair", pick.call(Settings.HAIRS, "hair"))
		m.set_instance_shader_parameter("tint_pants", pick.call(Settings.PANTS, "pants"))


func flash(amount: float) -> void:
	for m in meshes:
		m.set_instance_shader_parameter("flash", Color(1.0, 0.25, 0.2, amount))


func set_ghost(hidden: bool) -> void:
	_ghost = hidden
	for m in meshes:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if hidden else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Guns and tools come as they are, building parts as a little sample.
func _load_held(id: String) -> Node3D:
	if not Pack.is_part(id):
		var file: String = Weapons.DATA[id].model if Weapons.DATA.has(id) else id
		return (load("res://assets/models/weapons/%s.glb" % file) as PackedScene).instantiate()
	var it: Dictionary = Parts.ITEMS[id]
	var n: Node3D = (load(Parts.model(it.parts[0], it.tier)) as PackedScene).instantiate()
	for b in n.find_children("*", "StaticBody3D", true, false):
		b.free()
	var box := AABB()
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var a := m.transform * m.get_aabb()
		box = a if box.size == Vector3.ZERO else box.merge(a)
	var k := 0.46 / maxf(maxf(box.size.x, box.size.y), box.size.z)
	var mid := box.get_center()
	var out := Node3D.new()
	n.scale = Vector3.ONE * k
	n.position = Vector3(-mid.x, -box.position.y - box.size.y * 0.12, -mid.z) * k
	out.add_child(n)
	return out


static func _part(n: Node, prefix: String) -> Node3D:
	for c in n.get_children():
		if String(c.name).begins_with(prefix):
			return c
	return null


## Puts something into a hand (0 left, 1 right): a weapon, a tool, a building part, "hammer" or "".
func equip(id: String, hand := 0) -> void:
	var h := hands[hand]
	if id == h.id:
		return
	h.id = id
	if h.node:
		h.node.queue_free()
		h.node = null
	h.muzzle = null
	h.support = null
	h.eject = null
	h.spinner = null
	h.swing_t = -1.0
	h.pos = Vector3.ZERO
	if id == "":
		h.kind = "empty"
		return
	h.kind = Weapons.DATA[id].hold if Weapons.DATA.has(id) else "heft" if Weapons.tooly(id) else "hammer" if id == "hammer" else "part"
	h.node = _load_held(id)
	add_child(h.node)
	h.muzzle = _part(h.node, "muzzle")
	h.support = _part(h.node, "grip_l")
	h.eject = _part(h.node, "eject")
	h.spinner = _part(h.node, "spin")


func muzzle_at(hand := 0) -> Vector3:
	var h := hands[maxi(hand, 0)]
	return h.muzzle.global_position if h.muzzle else h.node.global_position if h.node else global_position + Vector3(0, 1.1, 0)


func swing() -> void:
	swing_t = 0.0


func _rot(b: int, x: float, y := 0.0, z := 0.0) -> void:
	skel.set_bone_pose_rotation(b, Quaternion.from_euler(Vector3(x, y, z)))


func _process(dt: float) -> void:
	_clock += dt
	_speed = lerpf(_speed, move.length(), 1.0 - exp(-12.0 * dt))
	_down = move_toward(_down, 1.0 if downed else 0.0, dt * 3.0)
	_air = move_toward(_air, 1.0 if airborne else 0.0, dt * 6.0)
	for h in hands:
		h.recoil *= exp(-11.0 * dt)
		if h.swing_t >= 0.0:
			h.swing_t += dt / (0.46 if h.id != "" else 0.38)
			if h.swing_t >= 1.0:
				h.swing_t = -1.0
		if h.spinner:
			h.spinner.rotation.z += h.spin * dt * 40.0
	if swing_t >= 0.0:
		swing_t += dt / 0.46
		if swing_t >= 1.0:
			swing_t = -1.0
	if throw_t >= 0.0:
		throw_t += dt / 0.5
		if throw_t >= 1.0:
			throw_t = -1.0
	cheer = maxf(cheer - dt, 0.0)
	_pose(dt)


func _pose(dt: float) -> void:
	# legs follow the direction of travel, the chest keeps facing the crosshair
	var back := move.y < -0.3
	var ang := 0.0
	if _speed > 0.4:
		ang = atan2(-move.x, absf(move.y) + 0.001) * (-1.0 if back else 1.0)
	_twist = lerp_angle(_twist, clampf(ang, -1.1, 1.1), 1.0 - exp(-10.0 * dt))
	var run := smoothstep(4.8, 6.6, _speed)
	var amp := clampf(_speed / 3.2, 0.0, 1.0)
	_gait = fposmod(_gait + _speed * dt / lerpf(1.35, 2.35, run) * TAU * (-1.0 if back else 1.0), TAU)
	var s := sin(_gait)
	var c := cos(_gait)
	var idle := sin(_clock * 2.1)
	var reach := lerpf(0.58, 0.98, run)
	var hy := (absf(c) - 0.6) * lerpf(0.035, 0.085, run) * amp - 0.012 * (1.0 + idle) * (1.0 - amp)
	var lr := reach * s * amp + 0.06 * run
	var ll := -reach * s * amp + 0.06 * run
	var kr := -(0.14 + lerpf(0.75, 1.35, run) * maxf(c, 0.0)) * amp - 0.05
	var kl := -(0.14 + lerpf(0.75, 1.35, run) * maxf(-c, 0.0)) * amp - 0.05
	var lean := -0.05 - 0.22 * run * raised_inv()
	var hips := Vector3(-0.02 - 0.08 * run, _twist, 0.05 * s * amp)
	if _air > 0.0:
		lr = lerpf(lr, 0.75, _air)
		ll = lerpf(ll, 0.10, _air)
		kr = lerpf(kr, -1.25, _air)
		kl = lerpf(kl, -0.70, _air)
	if _down > 0.0:
		var k := smoothstep(0.0, 1.0, _down)
		hy = lerpf(hy, -0.43, k)
		hips = hips.lerp(Vector3(0.12, 0, 0), k)
		lr = lerpf(lr, 1.32, k)
		ll = lerpf(ll, 1.15, k)
		kr = lerpf(kr, -0.25, k)
		kl = lerpf(kl, -0.75, k)
		lean = lerpf(lean, -0.18 + 0.03 * idle, k)
	if cheer > 0.0:
		hy += absf(sin(_clock * 9.0)) * 0.12

	_hold_twist = lerpf(_hold_twist, _chest_twist() * (0.4 + 0.6 * raised), 1.0 - exp(-12.0 * dt))
	var swing_twist := 0.0
	for h in hands:
		if h.swing_t >= 0.0:
			var w := smoothstep(0.0, 0.2, h.swing_t) * (1.0 - smoothstep(0.6, 1.0, h.swing_t))
			var go := smoothstep(0.22, 0.42, h.swing_t)
			if h.id.begins_with("pickaxe"):
				lean = lerpf(lean, lerpf(0.10, -0.34, go), w)
			else:
				swing_twist += lerpf(-0.45, 0.4, go) * w * h.side
	if swing_t >= 0.0:
		var p := swing_t
		swing_twist = lerpf(-0.9, 0.9, smoothstep(0.18, 0.42, p)) * (1.0 - smoothstep(0.7, 1.0, p)) * smoothstep(0.0, 0.15, p)
	skel.set_bone_pose_position(Zombie.HIPS, _hip_rest + Vector3(0, hy, 0))
	_rot(Zombie.HIPS, hips.x, hips.y, hips.z)
	var pitch := aim_pitch * (1.0 - _down * 0.5)
	var untwist := -hips.y
	_rot(Zombie.SPINE, lean * 0.6 + pitch * 0.22, untwist * 0.5 + _hold_twist * 0.4 + swing_twist * 0.4, -hips.z * 0.6)
	_rot(Zombie.CHEST, lean * 0.4 + pitch * 0.28 + idle * 0.015, untwist * 0.5 + _hold_twist * 0.6 + swing_twist * 0.6, -hips.z * 0.4)
	_rot(Zombie.HEAD, -lean * 0.8 + pitch * 0.42 + 0.02, -_hold_twist - swing_twist * 0.8, 0.03 * sin(_clock * 0.9))
	_rot(Zombie.LEG_R, lr - hips.x, 0, 0.03)
	_rot(Zombie.LEG_L, ll - hips.x, 0, -0.03)
	_rot(Zombie.SHIN_R, kr)
	_rot(Zombie.SHIN_L, kl)
	_rot(Zombie.FOOT_R, -(lr + kr) * 0.55 - 0.3 * _air)
	_rot(Zombie.FOOT_L, -(ll + kl) * 0.55 - 0.3 * _air)
	_arms(dt, pitch, s, amp, run)


func raised_inv() -> float:
	return 1.0 if raised < 0.5 else 0.45


func _is_gun(h: Grip) -> bool:
	return Weapons.is_gun(h.id)


## Two hands on one gun turn the chest sideways. With both hands full it stays square.
func _chest_twist() -> float:
	var l := hands[0]
	var r := hands[1]
	if r.id != "" and l.id != "":
		return 0.0 if _is_gun(r) == _is_gun(l) else -0.25 if _is_gun(r) else 0.25
	return float(HOLDS[r.kind][1]) if r.id != "" else -float(HOLDS[l.kind][1]) if l.id != "" else 0.0


func _arms(dt: float, pitch: float, s: float, amp: float, run: float) -> void:
	var chest := skel.get_bone_global_pose(Zombie.CHEST)
	var pr := chest * _shoulder_r
	var pl := chest * _shoulder_l
	var drop := Vector3(0, -(0.655 - (skel.get_bone_pose_position(Zombie.HIPS).y)), 0)
	var busy := swing_t >= 0.0
	# one hand is needed for throwing, and the right one for crawling
	var free := [throw_t >= 0.0 and throw_hand == 0, throw_t >= 0.0 and throw_hand == 1 or _down > 0.5]
	for h in hands:
		if h.node:
			h.node.visible = not busy and not _ghost and (not free[h.i] or h.id == "grenade" and throw_t < 0.42)
	_bat.visible = busy
	if busy:
		_swing_arms(chest, pr, pl, drop)
		return
	var full := [hands[0].id != "" and not free[0], hands[1].id != "" and not free[1]]
	var palms: Array[Vector3] = [Vector3.INF, Vector3.INF]
	for h in hands:
		if not full[h.i]:
			continue
		if h.kind == "heft":
			palms[h.i] = _heft(h, drop, pitch, s, amp)
		else:
			palms[h.i] = _carry(h, full[1 - h.i], drop, pitch, s, amp, dt)
	for h in hands:
		var right := h.side > 0.0
		var from := pr if right else pl
		var upper := Zombie.ARM_R if right else Zombie.ARM_L
		var fore := Zombie.FORE_R if right else Zombie.FORE_L
		var to := palms[h.i]
		if not full[h.i]:
			to = _help(hands[1 - h.i], palms[1 - h.i], h, from, drop, s, amp)
		if h.i == throw_hand and throw_t >= 0.0:
			var start := to if to != Vector3.INF else from + Vector3(0.04 * h.side, -0.42, -0.06)
			var wind := PIVOT + drop + Vector3(0.26 * h.side, 0.34, 0.16)
			var out := PIVOT + drop + Vector3(0.12 * h.side, 0.22, -0.46)
			var k := smoothstep(0.0, 0.25, throw_t) * (1.0 - smoothstep(0.7, 1.0, throw_t))
			to = start.lerp(wind.lerp(out, smoothstep(0.35, 0.55, throw_t)), k)
			if h.node:
				h.node.position = to + Vector3(0, 0.05, -0.02)
		if to == Vector3.INF:
			# free arms swing with the stride
			var a := 0.75 * s * amp * h.side
			var up := 2.6 if cheer > 0.0 else 0.0
			_rot(upper, -a * (0.6 + run * 0.5) + up, 0, (0.14 + 0.3 * minf(up, 1.0)) * h.side)
			_rot(fore, 0.25 + run * 0.9)
		else:
			_reach(chest, from, to, Vector3(0.75 * h.side, -1.0, 0.35 if right else 0.25), upper, fore)


## Where an empty hand goes: to the other hand's gun or tool, forward for a punch, or nowhere (INF).
func _help(o: Grip, palm: Vector3, h: Grip, shoulder: Vector3, drop: Vector3, s: float, amp: float) -> Vector3:
	if h.swing_t >= 0.0:
		var k := smoothstep(0.12, 0.32, h.swing_t) * (1.0 - smoothstep(0.45, 0.95, h.swing_t))
		var guard := PIVOT + drop + Vector3(0.17 * h.side, 0.0, -0.20)
		return guard.lerp(PIVOT + drop + Vector3(0.05 * h.side, 0.10, -0.52), k)
	if palm == Vector3.INF:
		return Vector3.INF
	if o.kind == "heft":
		if o.swing_t < 0.0:
			return Vector3.INF
		return o.node.transform * Vector3(0, 0.24, 0)
	if o.kind == "hammer" or o.kind == "part":
		return shoulder + Vector3(0.04 * h.side, -0.42, -0.06 + 0.12 * s * amp * h.side)
	var to := o.node.transform * (o.support.position * Vector3(o.side, 1, 1)) if o.support else palm + Vector3(0.05 * h.side, 0.0, -0.03)
	if o.reload_t >= 0.0:
		# dives to the belt for a fresh magazine
		var k := smoothstep(0.10, 0.32, o.reload_t) * (1.0 - smoothstep(0.55, 0.78, o.reload_t))
		to = to.lerp(PIVOT + drop + Vector3(0.20 * h.side, -0.42, -0.04), k)
	return to


## Guns, the hammer and building parts. Returns where the palm goes.
func _carry(h: Grip, alone: bool, drop: Vector3, pitch: float, s: float, amp: float, dt: float) -> Vector3:
	var ready := raised * (1.0 - _down * 0.35)
	var flip := Vector3(h.side, 1, 1)
	var at: Vector3 = ALONE[h.kind] if alone else HOLDS[h.kind][0]
	if h.kind == "pistol" and not aiming:
		at += Vector3(0.03, -0.05, 0.05)
	if aiming and h.kind == "rifle":
		at += Vector3(-0.03, 0.055, -0.01)
	at += Vector3(0, 0.006 * sin(_clock * 2.1) + 0.012 * absf(s) * amp, 0.075 * minf(h.recoil, 1.4))
	h.pos = h.pos.lerp(at, 1.0 - exp(-16.0 * dt)) if h.pos != Vector3.ZERO else at
	if h.kind == "part":
		# held out flat like a tray of samples, with a nod when something gets built
		var nod := minf(h.recoil, 1.2)
		var where := PIVOT + drop + (h.pos + Vector3(0, -0.06 * nod, -0.10 * nod)) * flip
		h.node.transform = Transform3D(Basis.from_euler(Vector3(-0.12 - 0.5 * nod, 0.45 * h.side, 0.06 * h.side)), where)
		return where
	var kick := 0.16 * minf(h.recoil, 1.6)
	var grip := PIVOT + drop + Basis(Vector3.RIGHT, pitch * ready + kick * 0.6) * (h.pos * flip)
	var tilt := Basis(Vector3.RIGHT, pitch * ready + kick)
	if ready < 0.99:
		# carried across the body while sprinting, or at the side with both hands full
		var low := PIVOT + drop + (Vector3(0.30, -0.33, -0.04 + 0.10 * s * h.side) if alone else Vector3(0.16, -0.20, -0.20)) * flip + Vector3(0.03 * s, 0.02 * absf(s), 0)
		var rest := Basis.from_euler(Vector3(-0.85, 0.2 * h.side, 0) if alone else Vector3(-0.55, 0.95 * h.side, -0.15 * h.side))
		grip = low.lerp(grip, ready)
		tilt = rest.slerp(tilt, ready)
	if h.reload_t >= 0.0:
		var k := smoothstep(0.0, 0.15, h.reload_t) * (1.0 - smoothstep(0.85, 1.0, h.reload_t))
		tilt = tilt * Basis.from_euler(Vector3(0.35 * k, 0.25 * k * h.side, 0.55 * k * h.side))
		grip += (Vector3(-0.02, -0.17, 0.12) if alone else Vector3(-0.02, -0.05, 0.05)) * flip * k
	if throw_t >= 0.0:
		var k := smoothstep(0.0, 0.2, throw_t) * (1.0 - smoothstep(0.75, 1.0, throw_t))
		grip += Vector3(0.08, -0.14, 0.10) * flip * k
	if h.kind == "hammer":
		tilt = Basis(Vector3.RIGHT, 0.5 - 1.5 * clampf(h.recoil, 0.0, 1.0))
	h.node.transform = Transform3D(tilt, grip)
	return grip + tilt * Vector3(0, -0.02, 0.03)


## Axes and pickaxes: up over the shoulder, then down hard. The handle runs along y, the blade looks along -z.
func _heft(h: Grip, drop: Vector3, pitch: float, s: float, amp: float) -> Vector3:
	var m := Vector3(h.side, 1, 1)
	var over := h.id.begins_with("pickaxe")
	var y0 := (Vector3(0.24, 0.84, -0.48).lerp(Vector3(0.10, 0.70, 0.70), 1.0 - raised) * m).normalized()
	var g0 := Vector3(0.29, -0.20 + 0.015 * absf(s) * amp + 0.05 * (1.0 - raised), -0.20 + 0.04 * s * amp * h.side) * m
	var y1 := ((Vector3(0.10, 0.72, 0.68) if over else Vector3(0.80, 0.46, 0.38)) * m).normalized()
	var g1 := (Vector3(0.20, 0.27, -0.06) if over else Vector3(0.36, 0.07, -0.06)) * m
	var y2 := ((Vector3(-0.05, -0.12, -0.99) if over else Vector3(-0.42, -0.05, -0.90)) * m).normalized()
	var g2 := (Vector3(0.13, -0.08, -0.40) if over else Vector3(0.10, -0.06, -0.40)) * m
	var x0 := (Vector3.RIGHT - y0 * y0.x).normalized()
	# at rest the blade looks outwards, or else we would only see a stick from behind
	var b := Basis(x0, y0, x0.cross(y0)).rotated(y0, -1.15 * h.side)
	var g := g0
	var t := h.swing_t
	if t >= 0.0:
		var axis := y1.cross(y2).normalized()
		var hit := pow(clampf((t - 0.22) / 0.19, 0.0, 1.0), 1.6)
		var y := y1.rotated(axis, hit * y1.angle_to(y2))
		var act := Basis(-axis, y, (-axis).cross(y))
		var aim := Basis(Vector3.RIGHT, clampf(pitch, -0.8, 0.8) * 0.7 * hit)
		var wind := smoothstep(0.0, 0.22, t)
		var back := smoothstep(0.56, 1.0, t)
		b = b.slerp((aim * act).orthonormalized(), wind).slerp(b, back)
		g = g0.lerp(aim * g1.lerp(g2, hit), wind).lerp(g0, back)
	var at := PIVOT + drop + g
	h.node.transform = Transform3D(b.orthonormalized(), at)
	return at + b.y * 0.03


func _swing_arms(chest: Transform3D, pr: Vector3, pl: Vector3, drop: Vector3) -> void:
	var p := swing_t
	var sweep := smoothstep(0.16, 0.44, p)
	var a := lerpf(1.9, -1.7, sweep)
	var dir := Vector3(sin(a), lerpf(0.45, -0.10, sweep), -cos(a)).normalized()
	var grip := PIVOT + drop + Vector3(0, -0.03, 0) + Vector3(sin(a * 0.62), 0, -cos(a * 0.62)) * 0.36
	var y := dir
	var x := y.cross(Vector3.UP).normalized()
	var tilt := Basis(x, y, x.cross(y))
	_bat.transform = Transform3D(tilt, grip)
	_reach(chest, pr, grip, Vector3(0.8, -0.8, 0.3), Zombie.ARM_R, Zombie.FORE_R)
	_reach(chest, pl, grip - dir * 0.07, Vector3(-0.8, -0.8, 0.3), Zombie.ARM_L, Zombie.FORE_L)


## Two-bone reach: bends the elbow towards the pole so the palm lands on the target.
func _reach(chest: Transform3D, shoulder: Vector3, target: Vector3, pole: Vector3, upper: int, fore: int) -> void:
	var d := target - shoulder
	var len := clampf(d.length(), 0.08, (UPPER + LOWER) * 0.995)
	var dir := d.normalized()
	var ca := clampf((UPPER * UPPER + len * len - LOWER * LOWER) / (2.0 * UPPER * len), -1.0, 1.0)
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var u := dir * ca + perp * sqrt(1.0 - ca * ca)
	var elbow := shoulder + u * UPPER
	var f := (shoulder + dir * len - elbow).normalized()
	var x := u.cross(f)
	x = x.normalized() if x.length_squared() > 0.0001 else chest.basis.x
	var bu := Basis(x, -u, x.cross(-u))
	var bf := Basis(x, -f, x.cross(-f))
	skel.set_bone_pose_rotation(upper, (chest.basis.orthonormalized().inverse() * bu).get_rotation_quaternion())
	skel.set_bone_pose_rotation(fore, (bu.inverse() * bf).get_rotation_quaternion())
