# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Builder
extends Node3D
## Building. While a hand holds a plank, a door or anything else that can be set down, a hologram shows where it
## would go: it snaps to whatever fits under the crosshair. R tilts it around the x axis (upright, slanted, flat),
## Q turns it around the y axis. A click puts it there.
## The host has the final say on every request.

const REACH := 7.5
const PACE := 0.16

var me: Player
var game: Game
var hand := -1                 ## the hand whose part is shown, -1 for none
var on: bool:
	get:
		return hand >= 0
var part := "wall"
var tier := 0
var tilt := 0                  ## how planks, slabs and plates are held: an index in Parts.ANGLES
var spin := 0                  ## quarter turns away from the way we look
var turn := 0
var slot := -1
var why := ""                  ## reason the part can't go here, "" when it can
var better: Piece              ## a weaker part that a click would replace
var nope := 0.0                ## above zero right after a click that did not work

var _item := ""
var _ghosts := {}
var _ghost: Node3D
var _mat: ShaderMaterial
var _wait := 0.0
var _think := 0.0
var _spot := Vector3.ZERO      ## where the crosshair points
var _built_at := Vector3.INF   ## where it pointed when we built the last one
var _marked: Piece


func _init() -> void:
	name = "Builder"
	top_level = true


func _ready() -> void:
	_mat = (load("res://materials/ghost.tres") as ShaderMaterial).duplicate()


## Is this hand busy with a hologram?
func busy_hand(n: int) -> bool:
	return hand == n


func _which() -> int:
	if me.life != Player.ALIVE or me.aiming:
		return -1
	var a := me.arsenal
	for n: int in [a.sel, 1 - a.sel]:
		if Pack.is_part(a.hands[n].item):
			return n
	return -1


func _process(dt: float) -> void:
	if not me.mine:
		return
	_wait -= dt
	_think -= dt
	nope -= dt
	hand = _which()
	if not on:
		if _ghost:
			_ghost.visible = false
		slot = -1
		better = null
		_mark(me.near_piece() if _digging() else null)
		return
	var item := me.arsenal.hands[hand].item
	var it: Dictionary = Parts.ITEMS[item]
	if item != _item:
		_item = item
		_think = 0.0
	tier = it.tier
	if me.arsenal.sel == hand and it.parts.size() > 1 and me._hit("reload"):
		tilt = (tilt + 1) % it.parts.size()
		_think = 0.0
		Sfx.ui("tick", -9.0, 0.9 + tilt * 0.15)
	if me._hit("turn"):
		spin = (spin + 1) % 4
		_think = 0.0
		Sfx.ui("tick", -9.0, 1.3)
	part = it.parts[tilt % it.parts.size()]
	if _think <= 0.0:
		_think = 0.04
		_aim()
	_show_ghost()
	_mark(better)


## Is there a pickaxe at hand, and nothing being built?
func _digging() -> bool:
	for h in me.arsenal.hands:
		if h.item.begins_with("pickaxe"):
			return true
	return false


# --------------------------------------------------------------------------- where it goes
func _aim() -> void:
	var look := -me.cam.global_basis.z
	var chest := me.global_position + Vector3(0, 1.2, 0)
	better = null
	turn = posmod(roundi(me.yaw / (PI * 0.5)) + spin, 4)
	if me.sight and me.sight.position.distance_to(chest) < REACH:
		_spot = me.sight.position + me.sight.normal * 0.07
		if me.sight.collider is Piece and _improves(me.sight.collider):
			better = me.sight.collider
			slot = better.slot
			turn = better.turn
			why = _short()
			return
	else:
		# nothing close by: a spot in the air a few steps ahead
		_spot = me.sight_from + look * (3.4 if look.y > -0.12 else 4.6)
	var list := _candidates()
	var was := slot
	slot = -1
	why = "Point at a spot closer by"
	var limit := INF
	for c: Array in list:
		if c[0] > limit:
			break
		var no := game.grid.why_not(part, c[1], turn)
		if no == "":
			slot = c[1]
			why = ""
			break
		if no == "Already built":
			continue
		if limit == INF:
			# this is what the crosshair means, unless something close to it fits
			limit = c[0] + 1.7
			slot = c[1]
			why = no
	if slot != was and slot >= 0 and why == "":
		Sfx.ui("tick", -22.0, 1.5)
	if why == "":
		why = _short()


## Materials missing for the next one?
func _short() -> String:
	if me.pack.count(_item) > 0 or game.can_pay(me.id, Parts.cost(_item)):
		return ""
	return "None left. One takes %s" % Parts.cost_text(Parts.cost(_item))


## A tougher part pointed at the middle of a weaker one takes its place.
func _improves(p: Piece) -> bool:
	return p.kind == part and p.tier < tier and Parts.DATA[part].tiers and p.centre().distance_to(_spot) < 1.05


## Every slot around the spot we point at, best first: [how far off, slot key].
func _candidates() -> Array:
	var g := game.grid
	var p := _spot
	var out := []
	var tall := float(Parts.DATA[part].tall)
	var feet := me.global_position
	var ahead := Vector3(-sin(me.yaw), 0, -cos(me.yaw))
	var type := BuildGrid.SPOT
	match String(Parts.DATA[part].slot):
		"edge": type = BuildGrid.EDGE_X if turn % 2 == 0 else BuildGrid.EDGE_Z
		"flat": type = BuildGrid.FLAT
		"slope": type = BuildGrid.SLOPE
	var unit := 1.5 if type == BuildGrid.SPOT else 3.0
	var i := floori((p.x - BuildGrid.ORIGIN) / unit)
	var j := floori((p.z - BuildGrid.ORIGIN) / unit)
	var level := p.y - (tall * 0.5 if type != BuildGrid.FLAT and type != BuildGrid.SPOT else 0.0)
	for a in range(i - 1, i + 2):
		for b in range(j - 1, j + 2):
			var m := BuildGrid.middle(type, a, b)
			var o := Vector2(p.x - m.x, p.z - m.y)
			var off := Vector2.ZERO
			match type:
				BuildGrid.EDGE_X: off = Vector2(maxf(absf(o.x) - 1.5, 0.0), o.y)
				BuildGrid.EDGE_Z: off = Vector2(o.x, maxf(absf(o.y) - 1.5, 0.0))
				_: off = Vector2(maxf(absf(o.x) - unit * 0.5, 0.0), maxf(absf(o.y) - unit * 0.5, 0.0))
			if off.length() > 2.7:
				continue
			var seen := {}
			for band: float in ([0.0] if type == BuildGrid.SPOT else [0.0, 3.0, -3.0]):
				for q in g.notches(part, type, a, b, turn, level + band):
					if seen.has(q) or q < BuildGrid.LOWEST or q > BuildGrid.HIGHEST:
						continue
					seen[q] = true
					var y := BuildGrid.height_of(q)
					var dy := maxf(maxf(y - p.y, p.y - y - (tall if type != BuildGrid.FLAT else 0.0)), 0.0)
					var d := sqrt(off.length_squared() + dy * dy)
					var way := Vector3(m.x - feet.x, 0, m.y - feet.z)
					d += way.length() * 0.04
					if type != BuildGrid.FLAT and type != BuildGrid.SLOPE and way.dot(ahead) < 0.1:
						d += 1.6                  # behind our back
					var k := BuildGrid.key(type, q, a, b)
					if k == slot:
						d -= 0.15                 # no flickering between two that are equally good
					out.append([d, k])
	out.sort_custom(func(m: Array, n: Array) -> bool: return m[0] < n[0])
	return out


# ------------------------------------------------------------------------------- hologram
func _show_ghost() -> void:
	var path := Parts.model(part, tier)
	if not _ghosts.has(path):
		var n: Node3D = (load(path) as PackedScene).instantiate()
		for b in n.find_children("*", "StaticBody3D", true, false):
			b.queue_free()
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			m.material_override = _mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		_ghosts[path] = n
	var g: Node3D = _ghosts[path]
	if _ghost and _ghost != g:
		_ghost.visible = false
	_ghost = g
	_ghost.visible = slot >= 0
	if slot < 0:
		return
	_ghost.global_transform = (better.look if better else game.grid.pose(part, slot, turn)).scaled_local(Vector3.ONE * (1.03 if better else 1.012))
	_mat.set_shader_parameter("tint", Color(1.0, 0.28, 0.22, 0.42) if why != "" else Color(0.35, 0.8, 1.0, 0.5) if better else Color(0.35, 1.0, 0.45, 0.5))


## Lights up the part that a click or a blow of the pickaxe is about.
func _mark(p: Piece) -> void:
	if p == _marked and (p == null or is_instance_valid(p)):
		return
	if is_instance_valid(_marked) and game.grid.pieces.has(_marked.id):
		game.grid.glow(_marked, 0.0)
	_marked = p
	if p:
		game.grid.glow(p, 1.0)


# ---------------------------------------------------------------------------------- click
## Called while the button of a hand with a building part is down. fresh: it was pressed just now.
func click(h: Arsenal.Hand, fresh: bool) -> void:
	if h.i != hand or _wait > 0.0:
		return
	if fresh:
		_built_at = Vector3.INF
	elif _built_at.distance_to(_spot) < 1.1:
		return                     # held down: build on as the crosshair moves along
	if why != "" or slot < 0:
		if fresh:
			nope = 0.35            # the reason is on the screen already, so just give it a shake
			Sfx.ui("nope", -9.0)
			_wait = 0.2
		return
	_wait = PACE
	_built_at = _spot
	me.rig.hands[h.i].recoil = 1.2
	if better:
		game.grid.ask_upgrade.rpc_id(1, better.id)
	else:
		game.grid.ask_place.rpc_id(1, part, tier, slot, turn)
	_think = 0.0
