# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Loot
extends Node3D
## Things worth leaving the house for: crates, chests, power-ups, airdrops, and red drums
## that really should not be shot at close range.

const DROPS := {
	"ammo": {title = "Ammo", colour = Color("#ffc53d")},
	"health": {title = "Snack", colour = Color("#ff6b6b")},
	"coin": {title = "Points", colour = Color("#ffd94a")},
	"nuke": {title = "KA-BOOM!", colour = Color("#ff7a2f")},
	"insta": {title = "One-Hit Wonder", colour = Color("#ff4fa3")},
	"double": {title = "Double Points", colour = Color("#5ad1ff")},
	"max": {title = "Max Ammo", colour = Color("#8cff5a")},
}
const SPECIALS := ["nuke", "insta", "double", "max"]
const DROP_LIFE := 28.0
const FALL := 5.0

var game: Game
var boxes: Array[Dictionary] = []
var drops := {}
var drums: Array[Dictionary] = []
var parcel := -1                ## index in boxes of the airdrop, -1 when none is around

var _next := 1
var _drum_batch: Batch
var _rng := RandomNumberGenerator.new()
var _tick := 0.0
var _twinkle := 0.0
var _dry := 0                   ## kills since the last power-up
var _given := 0                 ## power-ups this wave


func _init() -> void:
	name = "Loot"
	_rng.randomize()


func _ready() -> void:
	for m: Array in Island.data.marks.loot:
		_add_box(Vector3(m[0], m[1], m[2]), m[3], m[4])
	_drum_batch = Batch.from_model("res://assets/models/props/drum_red.glb", load("res://materials/toon.tres"))
	add_child(_drum_batch)
	var shape := CylinderShape3D.new()
	shape.radius = 0.36
	shape.height = 1.0
	for m: Array in Island.data.marks.drums:
		var at := Vector3(m[0], m[1], m[2])
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		c.shape = shape
		c.position.y = 0.5
		b.add_child(c)
		b.position = at
		b.collision_layer = 1
		b.collision_mask = 0
		b.set_meta("drum", drums.size())
		add_child(b)
		drums.append({at = at, body = b, shape = c, hp = 55.0, there = true, slot = _drum_batch.add(Transform3D(Basis(Vector3.UP, m[3]), at)), by = 0, fuse = -1.0})


func _add_box(at: Vector3, deg: float, kind: String) -> int:
	var path := "res://assets/models/props/%s.glb" % ("chest" if kind == "chest" else "loot_crate")
	var n: Node3D = (load(path) as PackedScene).instantiate()
	for b in n.find_children("*", "StaticBody3D", true, false):
		b.queue_free()
	n.position = at
	n.rotation_degrees.y = deg
	var lid: Node3D
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = 75.0
		if m.name.begins_with("lid"):
			lid = m
	add_child(n)
	boxes.append({at = at, kind = kind, node = n, lid = lid, open = false})
	return boxes.size() - 1


# ------------------------------------------------------------------------------- boxes
## The closest closed box within reach, described for the interaction prompt.
func nearest(here: Vector3, reach: float, look: Vector3) -> Dictionary:
	var best := -1
	var bd := reach
	for i in boxes.size():
		var b := boxes[i]
		if b.open or b.get("falling", false):
			continue
		var d := here.distance_to(b.at)
		if d < bd and (d < 1.1 or (b.at - here).normalized().dot(look) > 0.0):
			bd = d
			best = i
	if best < 0:
		return {}
	var k: String = boxes[best].kind
	return {what = "loot", id = best, secs = 0.0 if k == "crate" else 0.7, text = "[E]  Open crate" if k == "crate" else "Hold [E] to open the " + ("airdrop" if k == "parcel" else "treasure chest")}


@rpc("any_peer", "call_local", "reliable", 2)
func ask_open(i: int) -> void:
	if not multiplayer.is_server() or i < 0 or i >= boxes.size() or boxes[i].open:
		return
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	var p := game.player(by)
	if p == null or p.life != Player.ALIVE or p.global_position.distance_to(boxes[i].at) > 5.0:
		return
	var what := ""
	var arg := ""
	var r := _rng.randf()
	var rich := 1.0 + game.wave * 0.08
	if boxes[i].kind == "crate":
		if r < 0.28:
			what = "points"
			arg = str(roundi(_rng.randf_range(60, 160) * rich / 10.0) * 10)
		elif r < 0.46:
			what = "ammo"
		elif r < 0.58:
			what = "fruit"
			arg = "2"
		elif r < 0.68:
			what = "health"
		else:
			what = "wood" if r < 0.84 else "stone" if r < 0.94 else "metal"
			arg = str(roundi(_rng.randf_range(20, 45) * {wood = 1.0, stone = 0.7, metal = 0.4}[what]))
	else:
		if r < 0.42:
			what = "gun"
			arg = _roll_gun(boxes[i].kind == "parcel")
		elif r < 0.68:
			what = "points"
			arg = str(roundi(_rng.randf_range(400, 900) * rich / 50.0) * 50)
		elif r < 0.84:
			what = "duck"
		else:
			what = "max"
	if what == "points":
		game.award(by, int(arg), "loot")
	elif what in Game.STUFF:
		game.give(by, what, int(arg))
	elif what == "fruit":
		game.give_item(by, "grenade", int(arg))
	_opened.rpc(i, what, arg, by)


func _roll_gun(fancy: bool) -> String:
	var sum := 0.0
	var list := {}
	for id: String in Weapons.ORDER:
		if id == "pistol":
			continue
		var c := float(Weapons.DATA[id].cost)
		var w := pow(900.0 / c, 0.55 if fancy else 1.0)
		if c > 1500.0 + game.wave * (700.0 if fancy else 450.0):
			w *= 0.15
		list[id] = w
		sum += w
	var r := _rng.randf() * sum
	for id: String in list:
		r -= list[id]
		if r <= 0.0:
			return id
	return "smg"


@rpc("authority", "call_local", "reliable", 2)
func _opened(i: int, what: String, arg: String, by: int) -> void:
	var b := boxes[i]
	b.open = true
	_swing_lid(b, true)
	Sfx.at("chest" if b.kind != "crate" else "crate", b.at, -2.0)
	if Fx.current:
		Fx.current.sparkle(b.at + Vector3(0, 0.7, 0), 20 if b.kind != "crate" else 9, Color(1.0, 0.85, 0.35))
	if by == multiplayer.get_unique_id():
		game.receive(what, arg, b.at)
	elif b.kind != "crate" and what == "gun":
		game.hud.toast("%s found %s" % [Net.look_of(by).name, Weapons.the(arg)])


func _swing_lid(b: Dictionary, is_open: bool, quick := false) -> void:
	var lid: Node3D = b.lid
	if lid == null:
		return
	var to := -1.9 if is_open else 0.0
	if quick:
		lid.rotation.x = to
	else:
		create_tween().tween_property(lid, "rotation:x", to, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Host: a new day fills most of the opened boxes again.
func restock() -> void:
	var list := PackedInt32Array()
	for i in boxes.size():
		if boxes[i].open and boxes[i].kind != "parcel" and _rng.randf() < 0.65:
			list.append(i)
	var back := PackedInt32Array()
	for i in drums.size():
		if not drums[i].there:
			back.append(i)
	_given = 0
	_restocked.rpc(list, back)


@rpc("authority", "call_local", "reliable", 2)
func _restocked(list: PackedInt32Array, back: PackedInt32Array) -> void:
	for i in list:
		boxes[i].open = false
		_swing_lid(boxes[i], false)
	for i in back:
		_set_drum(i, true)


# ------------------------------------------------------------------------------ airdrop
## Host: sends a crate under a parachute to a random open spot.
func airdrop() -> void:
	var d := Island.data
	for attempt in 200:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(45.0, 120.0)
		var x := cos(a) * r
		var z := 60.0 + sin(a) * r
		var c := IslandData.cell(x, z)
		if c < 0 or d.links[c] != 255 or d.floors[c] < 0.8 or BuildGrid.inside(Vector3(x, 0, z), 4.0):
			continue
		if game.horde.flow.dist[c] >= Flow.FAR:
			continue
		var y := d.height(x, z)
		if y > 22.0 or absf(d.floors[c] - y) > 0.05:
			continue
		_dropped.rpc(Vector3(x, y, z), 0.0)
		return


@rpc("authority", "call_local", "reliable", 2)
func _dropped(at: Vector3, already: float) -> void:
	_clear_parcel()
	parcel = _add_box(at, _rng.randf() * 360.0, "parcel")
	var b := boxes[parcel]
	b.falling = true
	b.high = maxf(70.0 - already * FALL, 0.0)
	for m: MeshInstance3D in b.node.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = 260.0
	var chute: Node3D = (load("res://assets/models/props/parachute.glb") as PackedScene).instantiate()
	chute.name = "Chute"
	chute.position.y = 0.6
	b.node.add_child(chute)
	b.node.position.y = at.y + b.high
	if game.hud and already <= 0.0:
		game.hud.toast("An airdrop is coming down! Check the map")
		Sfx.ui("airdrop", -6.0)


func _clear_parcel() -> void:
	if parcel < 0:
		return
	boxes[parcel].node.queue_free()
	boxes.remove_at(parcel)
	parcel = -1


func _drift(dt: float) -> void:
	if parcel < 0:
		return
	var b := boxes[parcel]
	var n: Node3D = b.node
	if b.get("falling", false):
		b.high = maxf(b.high - FALL * dt, 0.0)
		var t: float = b.high
		n.position = b.at + Vector3(sin(t * 0.21) * minf(t, 5.0) * 0.5, t, cos(t * 0.17) * minf(t, 5.0) * 0.4)
		n.rotation.z = sin(t * 0.5) * 0.10 * minf(t * 0.2, 1.0)
		if t <= 0.0:
			b.falling = false
			n.rotation.z = 0.0
			var c := n.get_node_or_null("Chute")
			if c:
				var tw := create_tween()
				tw.tween_property(c, "scale", Vector3(1.4, 0.05, 1.4), 0.9)
				tw.tween_callback(c.queue_free)
			Sfx.at("thump_wood", b.at, 2.0)
			if Fx.current:
				Fx.current.dirt(b.at, 1.6)
	elif not b.open and Fx.current and _rng.randf() < dt * 7.0:
		# coloured smoke marks the spot
		Fx.current.puff(b.at + Vector3(_rng.randf_range(-0.3, 0.3), 0.9, _rng.randf_range(-0.3, 0.3)), 1, 1.1, Color(1.0, 0.45, 0.25))


# -------------------------------------------------------------------------------- drops
## Host: sometimes a zombie leaves something behind.
func maybe_drop(at: Vector3) -> void:
	_dry += 1
	var r := _rng.randf()
	var kind := ""
	if _given < 4 and (r < 0.022 or _dry > 55):
		kind = SPECIALS[_rng.randi() % SPECIALS.size()]
		_dry = 0
		_given += 1
	elif r < 0.085:
		kind = "ammo"
	elif r < 0.125:
		kind = "health"
	elif r < 0.19:
		kind = "coin"
	if kind != "":
		drop(kind, at)


func drop(kind: String, at: Vector3) -> void:
	_appeared.rpc(_next, kind, at + Vector3(0, 0.1, 0), DROP_LIFE)
	_next += 1


@rpc("authority", "call_local", "reliable", 2)
func _appeared(id: int, kind: String, at: Vector3, secs: float) -> void:
	var n: Node3D = (load("res://assets/models/pickups/pk_%s.glb" % kind) as PackedScene).instantiate()
	n.position = at + Vector3(0, 0.55, 0)
	add_child(n)
	n.scale = Vector3.ONE * 0.05
	create_tween().tween_property(n, "scale", Vector3.ONE * (1.25 if kind in SPECIALS else 1.0), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	drops[id] = {kind = kind, node = n, at = at, left = secs}
	if kind in SPECIALS:
		Sfx.at("power_up", at, 0.0)


@rpc("authority", "call_local", "reliable", 2)
func _taken(id: int, by: int) -> void:
	var d: Dictionary = drops.get(id, {})
	if d.is_empty():
		return
	drops.erase(id)
	d.node.queue_free()
	if by == 0:
		return
	if Fx.current:
		Fx.current.sparkle(d.at + Vector3(0, 0.6, 0), 12, DROPS[d.kind].colour)
	game.power(d.kind, by, d.at)


func clear_drops() -> void:
	for id: int in drops:
		drops[id].node.queue_free()
	drops.clear()


# --------------------------------------------------------------------------- red drums
@rpc("any_peer", "call_local", "reliable", 2)
func ask_drum(i: int, dmg: float) -> void:
	if not multiplayer.is_server() or i < 0 or i >= drums.size() or not drums[i].there:
		return
	drums[i].hp -= clampf(dmg, 0.0, 1000.0)
	if drums[i].hp <= 0.0 and drums[i].fuse < 0.0:
		drums[i].fuse = 0.05
		drums[i].by = maxi(multiplayer.get_remote_sender_id(), 1)


## Host: an explosion at a spot sets off the drums around it.
func chain(at: Vector3, radius: float, by: int) -> void:
	for d in drums:
		if d.there and d.fuse < 0.0 and (d.at as Vector3).distance_to(at) < radius + 0.4:
			d.fuse = _rng.randf_range(0.12, 0.3)
			d.by = by


@rpc("authority", "call_local", "reliable", 2)
func _drum_gone(i: int) -> void:
	_set_drum(i, false)


func _set_drum(i: int, there: bool) -> void:
	var d := drums[i]
	if d.there == there:
		return
	d.there = there
	d.hp = 55.0
	d.fuse = -1.0
	(d.shape as CollisionShape3D).set_deferred("disabled", not there)
	if there:
		d.slot = _drum_batch.add(Transform3D(Basis.IDENTITY, d.at))
	else:
		_drum_batch.remove(d.slot)


# --------------------------------------------------------------------------- each frame
func _process(dt: float) -> void:
	if game == null:
		return
	_drift(dt)
	var t := Time.get_ticks_msec() / 1000.0
	for id: int in drops:
		var d: Dictionary = drops[id]
		d.left -= dt
		var n: Node3D = d.node
		n.rotation.y = t * 2.0 + id
		if d.kind == "double" and game.me and game.me.cam:
			# the only one with writing on it, so it keeps facing the reader
			var o := n.position - game.me.cam.global_position
			n.rotation.y = atan2(o.x, o.z) + sin(t * 2.4) * 0.45
		n.position.y = d.at.y + 0.6 + sin(t * 3.0 + id) * 0.09
		n.visible = d.left > 6.0 or fmod(d.left, 0.36) > 0.14
	_twinkle -= dt
	if _twinkle <= 0.0 and Fx.current and game.me:
		_twinkle = 0.35
		var here := game.me.global_position
		for b in boxes:
			if not b.open and (b.at as Vector3).distance_squared_to(here) < 900.0 and _rng.randf() < (0.5 if b.kind != "crate" else 0.16):
				Fx.current.sparkle(b.at + Vector3(_rng.randf_range(-0.4, 0.4), 0.7, _rng.randf_range(-0.3, 0.3)), 1, Color(1.0, 0.92, 0.55))
		for id: int in drops:
			if drops[id].kind in SPECIALS:
				Fx.current.sparkle(drops[id].at + Vector3(0, 0.6, 0), 1, DROPS[drops[id].kind].colour)
	if not multiplayer.is_server():
		return
	for i in drums.size():
		var d := drums[i]
		if d.fuse > 0.0:
			d.fuse -= dt
			if d.fuse <= 0.0:
				_drum_gone.rpc(i)
				game.horde.blast(d.at + Vector3(0, 0.6, 0), 5.0, 420.0 * (1.0 + game.wave * 0.12), d.by)
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.1
	for id: int in drops.keys():
		var d: Dictionary = drops[id]
		if d.left <= 0.0:
			_taken.rpc(id, 0)
			continue
		for p in game.living():
			var o: Vector3 = p.global_position - d.at
			if absf(o.y) < 2.2 and Vector2(o.x, o.z).length() < 1.35:
				_taken.rpc(id, p.id)
				break


# ------------------------------------------------------------------------- new arrivals
func pack_state() -> Dictionary:
	var opened := PackedInt32Array()
	for i in boxes.size():
		if boxes[i].open and boxes[i].kind != "parcel":
			opened.append(i)
	var gone := PackedInt32Array()
	for i in drums.size():
		if not drums[i].there:
			gone.append(i)
	var lying := []
	for id: int in drops:
		lying.append([id, drops[id].kind, drops[id].at, drops[id].left])
	var s := {opened = opened, gone = gone, lying = lying}
	if parcel >= 0 and not boxes[parcel].open:
		s.parcel = [boxes[parcel].at, (70.0 - float(boxes[parcel].high)) / FALL if boxes[parcel].falling else 99.0]
	return s


func unpack_state(s: Dictionary) -> void:
	reset()
	for i: int in s.opened:
		boxes[i].open = true
		_swing_lid(boxes[i], true, true)
	for i: int in s.gone:
		_set_drum(i, false)
	for d: Array in s.lying:
		_appeared(d[0], d[1], d[2], d[3])
	if s.has("parcel"):
		_dropped(s.parcel[0], s.parcel[1])


func reset() -> void:
	clear_drops()
	_clear_parcel()
	_dry = 0
	_given = 0
	for b in boxes:
		b.open = false
		_swing_lid(b, false, true)
	for i in drums.size():
		_set_drum(i, true)
