# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Wilds
extends Node3D
## Trees to chop, boulders and ore to mine. They are part of the baked island; this script takes single ones out of
## their batches when they come down and puts them back when they have regrown.
## The host counts the blows and hands out the materials.

enum {TREE, ROCK, ORE}

const TITLES := ["Tree", "Boulder", "Metal ore"]
const GIVES := ["wood", "stone", "metal"]
const PER := [2.5, 2.5, 1.7]            ## material for each unit of work
const LAST := [8, 6, 6]                 ## extra for the final blow
const WAIT := [Vector2(150, 210), Vector2(180, 240), Vector2(240, 300)]      ## seconds until it is back
const REACH := 2.0                      ## from the bark, not from the middle
const CELL := 8.0
const LOST := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)

var game: Game
var left := PackedFloat32Array()        ## work until it comes down
var gone := {}                          ## number -> seconds until it is back, the clock runs on the host only

var _d: IslandData
var _batches: Array[MultiMesh] = []
var _near := {}                         ## map square -> numbers
var _full := PackedFloat32Array()
var _shaking := {}                      ## number -> seconds of wobble left
var _growing := {}                      ## number -> 0..1
var _stumps: Batch
var _rubble: Batch
var _marks := {}                        ## number -> [batch, index] of what is left on the ground
var _last_hit := {}                     ## host: player -> msec
var _tick := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "Wilds"
	_rng.randomize()


func _ready() -> void:
	_d = Island.data
	for path in _d.wild_batches:
		var n := Island.current.geometry.get_node_or_null(NodePath(path)) as MultiMeshInstance3D
		_batches.append(n.multimesh if n else null)
	for i in size():
		var full := _work_in(i)
		_full.append(full)
		left.append(full)
		var c := Vector2i(floori(_d.wild_at[i * 6] / CELL), floori(_d.wild_at[i * 6 + 2] / CELL))
		if not _near.has(c):
			_near[c] = PackedInt32Array()
		_near[c].append(i)
	var mat: Material = load("res://materials/toon.tres")
	_stumps = Batch.from_model("res://assets/models/nature/stump.glb", mat)
	_rubble = Batch.from_model("res://assets/models/nature/pebbles.glb", mat)
	add_child(_stumps)
	add_child(_rubble)


func _exit_tree() -> void:
	reset()         # the batches are shared with the next game


# ----------------------------------------------------------------------------- questions
func size() -> int:
	return _d.wild_kind.size()


func kind_of(i: int) -> int:
	return _d.wild_kind[i] if i >= 0 and i < size() else TREE


func tool_for(i: int) -> String:
	return "axe" if kind_of(i) == TREE else "pickaxe"


func title(i: int) -> String:
	return TITLES[kind_of(i)]


func foot(i: int) -> Vector3:
	return Vector3(_d.wild_at[i * 6], _d.wild_at[i * 6 + 1], _d.wild_at[i * 6 + 2])


func girth(i: int) -> float:
	return _d.wild_at[i * 6 + 5]


## The place an axe or a pickaxe hits.
func where(i: int) -> Vector3:
	return foot(i) + Vector3(0, 1.0 if kind_of(i) == TREE else minf(girth(i) * 0.6, 0.9), 0)


## How much of it is still there, 0..1.
func share(i: int) -> float:
	return clampf(left[i] / _full[i], 0.0, 1.0)


func _work_in(i: int) -> float:
	var s := _d.wild_at[i * 6 + 4]
	if kind_of(i) == ORE:
		return 12.0
	if kind_of(i) == ROCK:
		return clampf(roundf(girth(i) * 9.0), 4.0, 18.0)
	var n := _d.wild_batches[_d.wild_batch[i]].get_file()
	var small := n.begins_with("tree_small") or n.begins_with("banana") or n.begins_with("tree_dead")
	return clampf(roundf((4.5 if small else 10.0) * s), 3.0, 14.0)


## Boulders and ore that somebody can walk up to, for the maps.
func deposits() -> PackedInt32Array:
	return _d.dig


## What stands right in front of a survivor, or -1.
func target(p: Player) -> int:
	var here := p.global_position
	var look := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var best := -1
	var low := INF
	var cx := floori(here.x / CELL)
	var cz := floori(here.z / CELL)
	for z in range(cz - 1, cz + 2):
		for x in range(cx - 1, cx + 2):
			var list: PackedInt32Array = _near.get(Vector2i(x, z), PackedInt32Array())
			for i in list:
				if gone.has(i) or _growing.has(i):
					continue
				var o := foot(i) - here
				if absf(o.y) > 2.6:
					continue
				o.y = 0.0
				var far := o.length() - girth(i)
				if far > REACH:
					continue
				var dot := o.normalized().dot(look)
				if dot < 0.5 and far > 0.25:
					continue
				var s := maxf(far, 0.0) + (1.0 - dot) * 2.0
				if s < low:
					low = s
					best = i
	return best


# --------------------------------------------------------------------------------- blows
## The local survivor hits something. Chips fly at once, the host does the counting.
func strike(i: int, p: Player, work: float) -> void:
	_chips(i, p.global_position)
	ask_hit.rpc_id(1, i, work)


func _chips(i: int, from: Vector3) -> void:
	var at := where(i)
	var out := from - at
	out.y = 0.0
	at += out.normalized() * girth(i)
	var k := kind_of(i)
	Sfx.at("chop" if k == TREE else "mine", at, 0.0, 1.0 if k != ORE else 1.15)
	_shaking[i] = 0.35
	if Fx.current == null:
		return
	Fx.current.debris(at, k, 0.35)
	if k == TREE:
		Fx.current.puff(foot(i) + Vector3(0, 3.6 * _d.wild_at[i * 6 + 4], 0), 3, 0.8, Color(0.45, 0.78, 0.32))
	elif k == ORE:
		Fx.current.sparks(at, out.normalized() + Vector3(0, 0.5, 0), 7)


@rpc("any_peer", "call_local", "reliable", 2)
func ask_hit(i: int, work: float) -> void:
	if not multiplayer.is_server() or i < 0 or i >= size() or gone.has(i):
		return
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	var p := game.player(by)
	if p == null or p.life != Player.ALIVE or p.global_position.distance_to(foot(i)) > girth(i) + REACH + 2.0:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_hit.get(by, -1000)) < 200:
		return
	_last_hit[by] = now
	var k := kind_of(i)
	var before := int((_full[i] - left[i]) * PER[k])
	left[i] = maxf(left[i] - clampf(work, 0.5, 5.0), 0.0)
	var n: int = int((_full[i] - left[i]) * PER[k]) - before
	if left[i] <= 0.0:
		n += LAST[k]
	game.give(by, GIVES[k], n, GIVES[k])
	if left[i] <= 0.0:
		_felled.rpc(i, by)
	else:
		_struck.rpc(i, left[i], by)


@rpc("authority", "call_local", "reliable", 2)
func _struck(i: int, now_left: float, by: int) -> void:
	left[i] = now_left
	if by != multiplayer.get_unique_id():
		var p := game.player(by)
		_chips(i, p.global_position if p else foot(i) + Vector3(1, 0, 0))


@rpc("authority", "call_local", "reliable", 2)
func _felled(i: int, by: int) -> void:
	if gone.has(i):
		return
	var at := foot(i)
	var k := kind_of(i)
	var s := _d.wild_at[i * 6 + 4]
	if k == TREE:
		var p := game.player(by)
		var way := at - p.global_position if p else Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))
		_topple(i, way)
		Sfx.at("timber", at, 1.0)
	else:
		Sfx.at("rubble", at, 1.0)
		if Fx.current:
			Fx.current.debris(at + Vector3(0, girth(i) * 0.5, 0), k, 1.2 + girth(i))
			Fx.current.shook.emit(at, 0.25)
	_take_away(i, _rng.randf_range(WAIT[k].x, WAIT[k].y))
	if k == TREE and by == multiplayer.get_unique_id():
		game.hud.toast("Timber!" if s > 0.8 else "Down it goes")


## Gone from the picture, from the colliders and from the horde's map.
func _take_away(i: int, secs: float) -> void:
	gone[i] = secs
	left[i] = 0.0
	_shaking.erase(i)
	_growing.erase(i)
	_put(i, 0.0)
	var at := foot(i)
	var k := kind_of(i)
	Island.current.set_collider(_d.wild_shape[i], false)
	_tell_horde(i, false)
	var b := _stumps if k == TREE else _rubble
	var big := clampf(girth(i) / 0.30, 0.55, 1.6) if k == TREE else clampf(girth(i) * 1.1, 0.8, 2.0)
	_marks[i] = [b, b.add(Transform3D(Basis(Vector3.UP, i * 1.7).scaled(Vector3.ONE * big), Vector3(at.x, Island.data.height(at.x, at.z), at.z)))]


## Host: zombies steer around trees and walk around boulders.
func _tell_horde(i: int, there: bool) -> void:
	if not multiplayer.is_server() or game.grid.nav == null or _d.wild_shape[i] < 0:
		return
	var at := foot(i)
	if kind_of(i) == TREE:
		game.horde.set_trunk(at.x, at.z, girth(i), there)
	else:
		game.grid.nav.boulder(i, at, girth(i), there)


func _bring_back(i: int) -> void:
	gone.erase(i)
	left[i] = _full[i]
	Island.current.set_collider(_d.wild_shape[i], true)
	_tell_horde(i, true)
	if _marks.has(i):
		_marks[i][0].remove(_marks[i][1])
		_marks.erase(i)


@rpc("authority", "call_local", "reliable", 2)
func _regrown(list: PackedInt32Array) -> void:
	for i in list:
		if gone.has(i):
			_bring_back(i)
			_growing[i] = 0.0
			Sfx.at("regrow", foot(i), -8.0)


# ------------------------------------------------------------------------------- pictures
func _pose(i: int) -> Transform3D:
	var k := i * 6
	var a := _d.wild_at
	return Transform3D(Basis(Vector3.UP, deg_to_rad(a[k + 3])).scaled(Vector3.ONE * a[k + 4]), Vector3(a[k], a[k + 1], a[k + 2]))


func _put(i: int, grown: float, lean := Basis.IDENTITY) -> void:
	var m := _batches[_d.wild_batch[i]]
	if m == null:
		return
	var xf := _pose(i)
	xf.basis = LOST if grown <= 0.0 else lean * xf.basis.scaled(Vector3.ONE * grown)
	m.set_instance_transform(_d.wild_slot[i], xf)


## A felled tree is a picture of its own that tips over and is gone.
func _topple(i: int, way: Vector3) -> void:
	var m := _batches[_d.wild_batch[i]]
	if m == null or DisplayServer.get_name() == "headless":
		return
	var one := MultiMesh.new()
	one.transform_format = MultiMesh.TRANSFORM_3D
	one.use_custom_data = true
	one.mesh = m.mesh
	one.instance_count = 1
	var xf := _pose(i)
	one.set_instance_transform(0, Transform3D(xf.basis, Vector3.ZERO))
	one.set_instance_custom_data(0, m.get_instance_custom_data(_d.wild_slot[i]))
	var n := MultiMeshInstance3D.new()
	n.multimesh = one
	n.position = xf.origin
	add_child(n)
	way.y = 0.0
	var axis := Vector3.UP.cross(way.normalized() if way.length() > 0.1 else Vector3.FORWARD).normalized()
	var fall := func(t: float) -> void: n.basis = Basis(axis, 1.5 * t)
	var t := create_tween()
	t.tween_method(fall, 0.0, 1.0, 1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		var top := n.position + way.normalized() * 3.0 * _d.wild_at[i * 6 + 4] + Vector3(0, 0.4, 0)
		Sfx.at("thump_wood", top, 2.0)
		if Fx.current:
			Fx.current.puff(top, 14, 1.5, Color(0.45, 0.78, 0.32))
			Fx.current.debris(n.position + way.normalized() * 1.2 + Vector3(0, 0.3, 0), 0, 0.8)
			Fx.current.shook.emit(top, 0.3))
	t.tween_method(func(k: float) -> void: n.basis = Basis(axis, 1.5).scaled(Vector3.ONE * k), 1.0, 0.02, 0.4).set_delay(0.35)
	t.tween_callback(n.queue_free)


func _process(dt: float) -> void:
	for i: int in _shaking.keys():
		_shaking[i] -= dt
		var k: float = maxf(_shaking[i], 0.0) / 0.35
		if gone.has(i):
			_shaking.erase(i)
			continue
		var amp := 0.035 if kind_of(i) == TREE else 0.05
		_put(i, 1.0, Basis.from_euler(Vector3(sin(_shaking[i] * 52.0), 0, cos(_shaking[i] * 43.0)) * k * k * amp))
		if k <= 0.0:
			_shaking.erase(i)
			_put(i, 1.0)
	for i: int in _growing.keys():
		_growing[i] += dt / 1.3
		var t: float = minf(_growing[i], 1.0)
		_put(i, clampf(1.0 - pow(1.0 - t, 3.0) * cos(t * 7.0), 0.02, 1.2))
		if t >= 1.0:
			_growing.erase(i)
			_put(i, 1.0)
	if not multiplayer.is_server() or gone.is_empty():
		return
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 1.0
	var back := PackedInt32Array()
	for i: int in gone:
		gone[i] -= 1.0
		if gone[i] <= 0.0:
			if _room_for(i):
				back.append(i)
			else:
				gone[i] = 20.0
	if back.size() > 0:
		_regrown.rpc(back)


## Nothing regrows under a house or on somebody's toes.
func _room_for(i: int) -> bool:
	var at := foot(i)
	for p in game.everyone():
		if p.global_position.distance_to(at) < girth(i) + 2.0:
			return false
	for p in game.grid.around(at):
		if Vector2(p.position.x - at.x, p.position.z - at.z).length() < girth(i) + 2.2:
			return false
	return true


## Host: a new part needs the space.
func make_way(p: Piece) -> void:
	var c := Vector2i(floori(p.position.x / CELL), floori(p.position.z / CELL))
	var inv := p.global_transform.affine_inverse()
	var wide := 1.5 if p.type != BuildGrid.SPOT else 0.5
	var deep := wide if p.type != BuildGrid.EDGE_X and p.type != BuildGrid.EDGE_Z else 0.1
	for z in range(c.y - 1, c.y + 2):
		for x in range(c.x - 1, c.x + 2):
			for i: int in _near.get(Vector2i(x, z), PackedInt32Array()):
				if gone.has(i):
					continue
				var at := foot(i)
				var tall := 7.0 * _d.wild_at[i * 6 + 4] if kind_of(i) == TREE else girth(i) * 1.3
				if p.position.y > at.y + tall or p.position.y + float(Parts.DATA[p.kind].tall) < at.y - 0.6:
					continue
				var o := inv * at
				var off := Vector2(maxf(absf(o.x) - wide, 0.0), maxf(absf(o.z) - deep, 0.0))
				if off.length() < girth(i) * 0.85:
					_felled.rpc(i, 0)


# -------------------------------------------------------------------------- whole states
func pack_state() -> Dictionary:
	var hurt := {}
	for i in size():
		if left[i] < _full[i] and not gone.has(i):
			hurt[i] = left[i]
	return {gone = PackedInt32Array(gone.keys()), hurt = hurt}


func unpack_state(s: Dictionary) -> void:
	reset()
	for i: int in s.gone:
		_take_away(i, 1.0e9)
	for i: int in s.hurt:
		left[i] = s.hurt[i]


## Everything back to the way it was baked.
func reset() -> void:
	for i: int in gone.keys():
		_bring_back(i)
		_put(i, 1.0)
	for i: int in _shaking.keys() + _growing.keys():
		_put(i, 1.0)
	_shaking.clear()
	_growing.clear()
	for i in size():
		left[i] = _full[i]
