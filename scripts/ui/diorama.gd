# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Diorama
extends Node3D
## The scene behind the main menu: your survivor in the clearing, a home-made house, and company on the way.

const EYE := Vector3(-7.2, 5.35, 69.3)
const LOOK := Vector3(-3.9, 5.35, 80.0)
const STAND := Vector3(-7.45, 4.0, 73.8)
const AHEAD := Vector3(0.295, 0, 0.955)      ## the way the camera looks, flat
const RIGHT := Vector3(-0.955, 0, 0.295)

var rig: Rig
var cam: Camera3D
var close_up := 0.0            ## 1 while the wardrobe is open
var _zoom := 0.0
var _grid: BuildGrid
var _mob: Array[Zombie] = []
var _t := 0.0
var _guns := ["shotgun", "rifle", "smg", "revolver", "launcher", "minigun", "zapper", "flamer"]
var _gun_t := 0.0
var _fx: Fx


func _ready() -> void:
	_fx = Fx.new()
	add_child(_fx)
	_grid = BuildGrid.new()
	add_child(_grid)
	_build()
	rig = Rig.new()
	add_child(rig)
	rig.dress(Settings.look())
	rig.position = STAND
	rig.position.y = maxf(Island.data.height(STAND.x, STAND.z), 4.0)
	_guns.shuffle()
	rig.equip(_guns[0], 1)
	cam = Camera3D.new()
	cam.fov = 50
	cam.far = 1500
	cam.near = 0.1
	add_child(cam)
	cam.current = true
	_place_cam(0.0)
	var glow := OmniLight3D.new()
	glow.light_color = Color("#ffd9a8")
	glow.light_energy = 1.5
	glow.omni_range = 5.0
	glow.position = STAND - AHEAD * 2.4 - RIGHT * 1.6 + Vector3(0, 2.0, 0)
	add_child(glow)
	Island.current.change_look("dusk", 0.0)
	for i in 9:
		var z := Zombie.new()
		z.build([0, 1, 0, 3, 0, 4, 2, 0, 0][i])
		add_child(z)
		_send(z, i, true)
		_mob.append(z)
	RenderingServer.global_shader_parameter_set("pusher", Vector4(rig.position.x, rig.position.y, rig.position.z, 0.7))
	Settings.apply()


## The kind of place anybody can put together on the first day.
func _build() -> void:
	var x := BuildGrid.EDGE_X
	var z := BuildGrid.EDGE_Z
	var up := BuildGrid.STOREY
	for a in 4:
		_put(["window", "door", "window", "wall"][a], [0, 0, 1, 1][a], x, 0, 62 + a, 92, 0, [3, 0, 2, 0][a])
		_put("wall", a % 2, x, 0, 62 + a, 95, 2)
		for b in 3:
			_put("floor", 0, BuildGrid.FLAT, up, 62 + a, 92 + b)
	for b in 3:
		_put("wall", 1 if b == 1 else 0, z, 0, 62, 92 + b, 1)
		_put("window" if b == 1 else "wall", 2 if b == 0 else 1, z, 0, 66, 92 + b, 3)
	# a lookout on the left half, a terrace with a railing on the right
	for a in 2:
		_put("window", a, x, up, 62 + a, 92, 0)
		_put("wall", 0, x, up, 62 + a, 94, 2)
		_put("wall", 0, z, up, 62, 92 + a, 1)
		_put("door" if a == 1 else "wall", 0, z, up, 64, 92 + a, 3)
		_put("roof", 0, BuildGrid.SLOPE, up * 2, 62 + a, 92, 2)
		_put("roof", 0, BuildGrid.SLOPE, up * 2, 62 + a, 93, 0)
		_put("fence", 0, x, up, 64 + a, 92, 0)
	for b in 2:
		_put("fence", 2, z, up, 66, 92 + b, 3)
	_put("stairs", 0, BuildGrid.SLOPE, 0, 66, 94, 1)
	_put("turret", 0, BuildGrid.SPOT, up, 130, 185, 0)
	_put("torch", 0, BuildGrid.SPOT, 0, 124, 182, 0)
	_put("torch", 0, BuildGrid.SPOT, 0, 131, 182, 0)


func _put(kind: String, tier: int, type: int, q: int, a: int, b: int, turn := 0, planks := 0) -> void:
	_grid.spawn(_grid.next_id, kind, tier, BuildGrid.key(type, q, a, b), turn, -1.0, planks)


func _send(z: Zombie, i: int, first := false) -> void:
	var lane: float = [80.6, 94.5, 97.0, 82.3, 101.0, 95.5, 99.0, 79.4, 104.0][i]
	var x := randf_range(-27.0, 14.0) if first else -30.0
	if first and i == 0:
		x = -12.5
	var p := Vector3(x, 0, lane)
	p.y = Island.data.height(p.x, p.z)
	z.revive(i + 1, p, -PI * 0.5, i * 13 + randi() % 50)
	z.begin(Zombie.WALK, 1.0)


func _process(dt: float) -> void:
	_t += dt
	_zoom = lerpf(_zoom, close_up, 1.0 - exp(-5.0 * dt))
	_place_cam(_zoom)
	var to := cam.global_position - rig.global_position
	rig.rotation.y = lerp_angle(rig.rotation.y, atan2(-to.x, -to.z) + lerpf(0.42, 0.25 + sin(_t * 0.7) * 0.5, _zoom), 1.0 - exp(-6.0 * dt))
	rig.aim_pitch = 0.04 * sin(_t * 0.8)
	_gun_t += dt
	if _gun_t > 7.0 and close_up < 0.5:
		_gun_t = 0.0
		_guns.append(_guns.pop_front())
		rig.equip(_guns[0], 1)
		rig.hands[1].recoil = 1.0
	var eye := cam.global_position
	var ahead := -cam.global_basis.z
	for i in _mob.size():
		var z := _mob[i]
		var v: float = [1.4, 2.6, 1.1, 1.2, 1.5, 1.4][z.kind]
		z.position.x += v * dt
		z.position.y = Island.data.height(z.position.x, z.position.z)
		z.act_t += dt
		if z.position.x > 27.0:
			_send(z, i)
		z.animate(dt, eye, ahead)


func _place_cam(k: float) -> void:
	var e := smoothstep(0.0, 1.0, k)
	var sway := Vector3(sin(_t * 0.31) * 0.12, sin(_t * 0.23) * 0.06, 0)
	var from := EYE.lerp(STAND - AHEAD * 3.1 - RIGHT * 0.72 + Vector3(0, 1.25, 0), e) + sway
	var at := LOOK.lerp(STAND + AHEAD * 6.0 - RIGHT * 0.72 + Vector3(0, 0.55, 0), e)
	cam.look_at_from_position(from, at)
	cam.fov = lerpf(50.0, 42.0, e)
