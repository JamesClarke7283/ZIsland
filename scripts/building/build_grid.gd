# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name BuildGrid
extends Node3D
## Everything people build, anywhere on the island: every piece, its shared visuals, what holds it up, and the
## smashed bits that can be put back.
## The host decides everything; clients send requests and mirror the result.
##
## Seen from above, parts snap to a 3 m grid. Heights snap to notches of 25 cm: a new structure starts at the ground
## it stands on and everything joined to it lines up with that, so building works on hillsides too.

signal changed

const ORIGIN := -192.0
const SIDE := 128        ## grid squares along each side of the island
const TALL := 3.0
const NOTCH := 0.25
const STOREY := 12       ## notches in one storey
const BASE := 4.0        ## height of notch 0, the level of the home plot
const LIFT := 0.06       ## floors lie this much above their notch, or else the ground would show through them
const LOWEST := -22
const HIGHEST := 348     ## the sky's limit: 90 m
const LAND := Rect2(-24, 66, 48, 45)      ## the clearing where everyone starts
const MOST := 1600       ## parts on the whole island
const RUINS := 60        ## smashed parts remembered at once
const SETTLE := 5000     ## milliseconds until a loosened part sits tight again

const EDGE_X := 0        ## runs along x, on the north side of a square
const EDGE_Z := 1        ## runs along z, on the west side of a square
const FLAT := 2
const SPOT := 3
const SLOPE := 4
const POST := 5

const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

var game: Game           ## the Game this belongs to, null behind the menu
var nav: BuildNav        ## host only
var pieces := {}         ## id -> Piece
var slots := {}          ## slot key -> Piece
var stacks := {}         ## stack key -> every Piece at that spot of the map, whatever its height
var vendors: Array[Piece] = []       ## home-made Brain-O-Matics
var ruins := {}          ## slot key -> [kind, tier, turn, wave] of parts the zombies smashed
var next_id := 1
var version := 0         ## bumps whenever something is added or removed

var _rims := {}          ## edge of a square in space -> pieces touching it
var _posts := {}         ## corner of the grid -> walls touching it
var _batches := {}
var _leaves := {}
var _planks: Batch
var _mat: Material
var _mat_far: Material
var _active: Array[Piece] = []       ## pieces with a running flash, wobble or door swing
var _dirty := {}                     ## host: pieces whose health changed since the last broadcast
var _doomed := {}                    ## host: id -> seconds until it comes down
var _send := 0.0
var _yard: Array = []
var _far := false
var _far_wait := 0.0
var _ghosts := {}                    ## model -> batch of faint pictures of ruins
var _ghost_at := {}                  ## slot key -> [batch, index]
var _ghost_mat: ShaderMaterial
var _wiping := false
var _loose := {}                     ## host: id -> [blows so far, when]
var loosened := {}                   ## id -> [how loose, 0..1, when], for the card on screen


func _init() -> void:
	name = "Build"


func _ready() -> void:
	_mat = load("res://materials/piece.tres")
	_mat_far = load("res://materials/piece_far.tres")
	_planks = Batch.from_model("res://assets/models/kit/plank.glb", _mat)
	add_child(_planks)
	if game and not game.guest:
		nav = BuildNav.new(self)
	_make_yard()


func _exit_tree() -> void:
	# leave the lawn and the lamps the way we found them
	if Island.current:
		Island.current.clear_plot()
		for p: Piece in pieces.values():
			if p.kind == "torch":
				Island.current.remove_lamp(p.id)


func _make_yard() -> void:
	for y: Array in Island.data.yard:
		var n: Node3D = (load("res://assets/models/%s.glb" % y[0]) as PackedScene).instantiate()
		n.position = Vector3(y[1], y[2], y[3])
		n.rotation_degrees.y = y[4]
		for b in n.find_children("*", "StaticBody3D", true, false):
			b.queue_free()
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = 80.0
		add_child(n)
		_yard.append(n)


# ------------------------------------------------------------------------ geometry
static func key(type: int, q: int, a: int, b: int) -> int:
	return ((type * 1024 + q + 128) * 1024 + a) * 1024 + b


static func key_parts(k: int) -> Array[int]:
	return [k >> 30, ((k >> 20) & 1023) - 128, (k >> 10) & 1023, k & 1023]


static func stack(type: int, a: int, b: int) -> int:
	return (type * 1024 + a) * 1024 + b


static func height_of(q: int) -> float:
	return BASE + q * NOTCH


## Middle of a slot, ignoring height.
static func middle(type: int, a: int, b: int) -> Vector2:
	match type:
		EDGE_X:
			return Vector2(ORIGIN + a * 3 + 1.5, ORIGIN + b * 3)
		EDGE_Z:
			return Vector2(ORIGIN + a * 3, ORIGIN + b * 3 + 1.5)
		SPOT:
			return Vector2(ORIGIN + a * 1.5 + 0.75, ORIGIN + b * 1.5 + 0.75)
	return Vector2(ORIGIN + a * 3 + 1.5, ORIGIN + b * 3 + 1.5)


static func place_of(k: int, turn: int) -> Transform3D:
	var e := key_parts(k)
	var p := middle(e[0], e[2], e[3])
	return Transform3D(Basis(Vector3.UP, turn * PI * 0.5), Vector3(p.x, height_of(e[1]) + (LIFT if e[0] == FLAT else 0.0), p.y))


## Where a part really stands. Small things sit right on the ground, fences and wire lean with the hillside.
func pose(kind: String, k: int, turn: int) -> Transform3D:
	var xf := place_of(k, turn)
	var e := key_parts(k)
	if Parts.DATA[kind].frame:
		return xf
	if e[0] == SPOT:
		for p: Piece in stacks.get(stack(FLAT, e[2] / 2, e[3] / 2), []):
			if p.q == e[1]:
				xf.origin.y += LIFT
				return xf
		var y := ground_at(xf.origin.x, xf.origin.z)
		if absf(y - xf.origin.y) < 0.6:
			xf.origin.y = y
		return xf
	var g := _ground_under(kind, e[0], e[2], e[3], turn)
	var mid := (g[0] + g[1] * 2.0 + g[2]) * 0.25
	if absf(mid - xf.origin.y) < 0.6 and not _touches(kind, e[0], e[1], e[2], e[3], turn):
		var lean := (g[2] - g[0]) / 2.9 * (1.0 if turn in [0, 3] else -1.0)
		xf.origin.y = mid
		xf.basis = xf.basis * Basis(Vector3(1, clampf(lean, -0.7, 0.7), 0), Vector3.UP, Vector3.BACK)
	return xf


## Height of a floor, ramp or roof under a point of the map.
static func top_at(p: Piece, x: float, z: float) -> float:
	var o := Vector2(x - p.position.x, z - p.position.z)
	match p.kind:
		"stairs":
			var t: float = [-o.y, -o.x, o.y, o.x][p.turn]
			return p.position.y + clampf(t / 3.0 + 0.5, 0.0, 1.0) * TALL
		"roof":
			return p.position.y + 1.5 * clampf(1.0 - maxf(absf(o.x), absf(o.y)) / 1.5, 0.0, 1.0)
	return p.position.y


static func inside(p: Vector3, margin := 0.0) -> bool:
	return LAND.grow(margin).has_point(Vector2(p.x, p.z))


static func ground_at(x: float, z: float) -> float:
	var y := Island.data.height(x, z)
	var c := IslandData.cell(x, z)
	return maxf(y, Island.data.floors[c]) if c >= 0 else y


## Heights of the ground under the bottom of a part.
static func _ground_under(kind: String, type: int, a: int, b: int, turn: int) -> PackedFloat32Array:
	var m := middle(type, a, b)
	var pts: Array[Vector2] = []
	match type:
		EDGE_X:
			pts = [Vector2(-1.45, 0), Vector2.ZERO, Vector2(1.45, 0)]
		EDGE_Z:
			pts = [Vector2(0, -1.45), Vector2.ZERO, Vector2(0, 1.45)]
		SPOT:
			pts = [Vector2.ZERO]
		_:
			if kind == "stairs":        # a ramp starts at its low side
				var low := Vector2([0, 1, 0, -1][turn], [1, 0, -1, 0][turn]) * 1.4
				var across := Vector2(-low.y, low.x)
				pts = [low, low + across, low - across]
			else:
				pts = [Vector2.ZERO, Vector2(-1.4, -1.4), Vector2(1.4, -1.4), Vector2(-1.4, 1.4), Vector2(1.4, 1.4)]
	var out := PackedFloat32Array()
	for p in pts:
		out.append(ground_at(m.x + p.x, m.y + p.y))
	return out


## Height at which a part would stand on the bare ground.
static func ground_notch(kind: String, type: int, a: int, b: int, turn: int) -> int:
	var g := _ground_under(kind, type, a, b, turn)
	var lo := INF
	var hi := -INF
	var sum := 0.0
	for h in g:
		lo = minf(lo, h)
		hi = maxf(hi, h)
		sum += h
	if type == FLAT or kind == "roof":
		return ceili((hi - BASE) / NOTCH - 0.05)
	if type == SPOT or kind == "fence" or kind == "wire":
		return roundi((sum / g.size() - BASE) / NOTCH)
	return floori((lo - BASE) / NOTCH + 0.05)


## Heights worth trying for a part near height y, best first: lined up with the neighbours, then on the ground.
func notches(kind: String, type: int, a: int, b: int, turn: int, y: float) -> Array[int]:
	var want := roundi((y - BASE) / NOTCH)
	var ground := ground_notch(kind, type, a, b, turn)
	var on_ground := absi(ground - want) <= 6
	var aim := ground if on_ground else want
	var out: Array[int] = []
	var ca := a / 2 if type == SPOT else a
	var cb := b / 2 if type == SPOT else b
	for da in range(-1, 2):
		for db in range(-1, 2):
			for t: int in [EDGE_X, EDGE_Z, FLAT, SLOPE]:
				for p: Piece in stacks.get(stack(t, ca + da, cb + db), []):
					if not p.frame():
						continue
					var q := aim + posmod(p.q - aim + 6, STOREY) - 6
					if absi(q - aim) <= (4 if on_ground else 6) and not out.has(q):
						out.append(q)
	out.sort_custom(func(m: int, n: int) -> bool: return absi(m - aim) < absi(n - aim))
	if on_ground and not out.has(ground):
		out.append(ground)
	return out


# --------------------------------------------------------------------- what holds what up
## The edges in space that a part touches. Parts sharing one are joined.
static func _rims_of(kind: String, type: int, q: int, a: int, b: int, turn: int) -> Array[int]:
	match type:
		EDGE_X, EDGE_Z:
			if Parts.DATA[kind].frame:
				return [key(type, q, a, b), key(type, q + STOREY, a, b)]
			return [key(type, q, a, b)]
		FLAT, SLOPE:
			var out: Array[int] = [key(EDGE_X, q, a, b), key(EDGE_X, q, a, b + 1), key(EDGE_Z, q, a, b), key(EDGE_Z, q, a + 1, b)]
			if kind == "stairs":
				out.append([key(EDGE_X, q + STOREY, a, b), key(EDGE_Z, q + STOREY, a, b), key(EDGE_X, q + STOREY, a, b + 1), key(EDGE_Z, q + STOREY, a + 1, b)][turn])
			return out
	return []


static func _posts_of(type: int, a: int, b: int) -> Array[int]:
	if type == EDGE_X:
		return [stack(POST, a, b), stack(POST, a + 1, b)]
	if type == EDGE_Z:
		return [stack(POST, a, b), stack(POST, a, b + 1)]
	return []


## Is there a frame part here that would carry this one?
func _touches(kind: String, type: int, q: int, a: int, b: int, turn: int) -> bool:
	if type == SPOT:
		for p: Piece in stacks.get(stack(FLAT, a / 2, b / 2), []):
			if p.q == q:
				return true
		return false
	for r in _rims_of(kind, type, q, a, b, turn):
		for p: Piece in _rims.get(r, []):
			if p.frame():
				return true
	if Parts.DATA[kind].frame:
		for r in _posts_of(type, a, b):
			for p: Piece in _posts.get(r, []):
				if absi(p.q - q) < STOREY:
					return true
	return false


func _on_ground(kind: String, type: int, q: int, a: int, b: int, turn: int) -> bool:
	var y := height_of(q)
	for g in _ground_under(kind, type, a, b, turn):
		if g > y - 0.45:
			return true
	return false


## Everything joined to a piece, what it stands on and whatever stands on it.
func joined(p: Piece) -> Array[Piece]:
	var out: Array[Piece] = []
	for r in _rims_of(p.kind, p.type, p.q, p.a, p.b, p.turn):
		for o: Piece in _rims.get(r, []):
			if o != p:
				out.append(o)
	for r in _posts_of(p.type, p.a, p.b):
		for o: Piece in _posts.get(r, []):
			if o != p and absi(o.q - p.q) < STOREY:
				out.append(o)
	if p.type == FLAT:
		for i in 4:
			for o: Piece in stacks.get(stack(SPOT, p.a * 2 + i % 2, p.b * 2 + i / 2), []):
				if o.q == p.q:
					out.append(o)
	elif p.type == SPOT:
		for o: Piece in stacks.get(stack(FLAT, p.a / 2, p.b / 2), []):
			if o.q == p.q:
				out.append(o)
	return out


## The parts of the same structure that stand on the ground, nearest first.
func roots(p: Piece, most := 16) -> Array[Piece]:
	var seen := {p.id: true}
	var open: Array[Piece] = [p]
	var out: Array[Piece] = []
	var i := 0
	while i < open.size() and out.size() < most and i < 900:
		var o := open[i]
		i += 1
		if o.grounded and o.type != SPOT:
			out.append(o)
		if not o.frame():
			continue
		for n in joined(o):
			if not seen.has(n.id):
				seen[n.id] = true
				open.append(n)
	return out


## Host: looks at the neighbours of a part that went away. Whatever lost its hold on the ground comes down too,
## the closest bits first.
func _check_support(list: Array[Piece], from: Vector3) -> void:
	var fine := {}
	for p in list:
		if not is_instance_valid(p) or not pieces.has(p.id) or _doomed.has(p.id) or fine.has(p.id):
			continue
		var seen := {p.id: true}
		var open: Array[Piece] = [p]
		var held := false
		var i := 0
		while i < open.size() and not held:
			var o := open[i]
			i += 1
			if o.grounded or fine.has(o.id):
				held = true
				break
			for n in joined(o):
				if n.frame() and not seen.has(n.id):
					seen[n.id] = true
					open.append(n)
		if held:
			for id: int in seen:
				fine[id] = pieces[id].frame() or id == p.id
			continue
		# take along what merely stands on the falling parts
		for o in open.duplicate():
			for n in joined(o):
				if not n.frame() and not n.grounded and not seen.has(n.id):
					seen[n.id] = true
					open.append(n)
		for o in open:
			if not _doomed.has(o.id):
				_doomed[o.id] = 0.12 + minf(o.position.distance_to(from) * 0.06, 1.8)


## Host: something new may have caught what was falling.
func _recheck_doomed() -> void:
	var list: Array[Piece] = []
	for id: int in _doomed:
		if pieces.has(id):
			list.append(pieces[id])
	_doomed.clear()
	_check_support(list, list[0].position if list.size() > 0 else Vector3.ZERO)


## Why a part can't go here, or "" if it can.
func why_not(kind: String, k: int, turn: int) -> String:
	var e := key_parts(k)
	var type := e[0]
	var q := e[1]
	var a := e[2]
	var b := e[3]
	var most := SIDE * 2 if type == SPOT else SIDE
	if a < 1 or b < 1 or a >= most - 1 or b >= most - 1:
		return "That's the edge of the world"
	if q > HIGHEST:
		return "The sky's the limit, and this is it"
	if pieces.size() >= MOST:
		return "The island is full. Scrap something first"
	var tall := maxi(ceili(float(Parts.DATA[kind].tall) / NOTCH), 1)
	for p: Piece in stacks.get(stack(type, a, b), []):
		var other := maxi(ceili(float(Parts.DATA[p.kind].tall) / NOTCH), 1)
		if type == FLAT:
			other = 8
			tall = 8
		if q < p.q + other and p.q < q + tall:
			return "Already built"
	match kind:
		"floor":
			for p: Piece in stacks.get(stack(SLOPE, a, b), []):
				if p.kind == "stairs" and absi(p.q + STOREY - q) < 4:
					return "Leave a hole for the ramp"
		"stairs":
			for p: Piece in stacks.get(stack(FLAT, a, b), []):
				if absi(q + STOREY - p.q) < 4:
					return "The ramp needs a hole in the ceiling"
	if type == SLOPE:
		for i in 4:
			for p: Piece in stacks.get(stack(SPOT, a * 2 + i % 2, b * 2 + i / 2), []):
				if absi(p.q - q) < STOREY:
					return "Something is in the way"
	elif type == SPOT:
		for p: Piece in stacks.get(stack(SLOPE, a / 2, b / 2), []):
			if absi(p.q - q) < STOREY:
				return "The ramp is in the way"
	var y := height_of(q)
	var ground := _ground_under(kind, type, a, b, turn)
	var lowest := INF
	var deep := INF
	for g in ground:
		lowest = minf(lowest, g)
	deep = y + float(Parts.DATA[kind].tall) - lowest
	if deep < (0.0 if type == FLAT or type == SPOT else 0.35):
		return "That would be underground"
	if lowest < -4.0 and not _touches(kind, type, q, a, b, turn):
		return "Too deep. Build out from the shore"
	if not _touches(kind, type, q, a, b, turn) and not _on_ground(kind, type, q, a, b, turn):
		return "Needs something to stand on"
	return ""


# ------------------------------------------------------------------- pieces, on every peer
func piece_at(id: int) -> Piece:
	return pieces.get(id)


func spawn(id: int, kind: String, tier: int, k: int, turn: int, hp := -1.0, planks := 0, is_open := false) -> Piece:
	if slots.has(k):
		remove(slots[k].id, false)
	var e := key_parts(k)
	var p := Piece.new()
	p.id = id
	p.kind = kind
	p.tier = tier
	p.type = e[0]
	p.q = e[1]
	p.a = e[2]
	p.b = e[3]
	p.turn = turn
	p.slot = k
	p.max_hp = Parts.hp(kind, tier)
	p.hp = p.max_hp if hp < 0.0 else hp
	p.open = is_open
	p.swing = 1.0 if is_open else 0.0
	p.name = "P%d" % id
	p.look = pose(kind, k, turn)
	p.transform = Transform3D(Basis(Vector3.UP, turn * PI * 0.5), p.look.origin)
	p.grounded = _on_ground(kind, p.type, p.q, p.a, p.b, turn)
	p.build_shapes()
	add_child(p)
	if p.leaf_shape:
		p.leaf_shape.disabled = is_open
	pieces[id] = p
	slots[k] = p
	if kind == "vendor":
		vendors.append(p)
	_file(stacks, stack(p.type, p.a, p.b), p)
	for r in _rims_of(kind, p.type, p.q, p.a, p.b, turn):
		_file(_rims, r, p)
	if p.frame():
		for r in _posts_of(p.type, p.a, p.b):
			_file(_posts, r, p)
	next_id = maxi(next_id, id + 1)
	version += 1
	_show(p)
	set_planks(p, planks)
	if nav:
		nav.add(p)
	_tidy_lawn(p, true)
	_clear_yard(p)
	if Fx.current:
		Fx.current.on_floors = true
	if not ruins.is_empty():
		_clear_ruins(p)
	changed.emit()
	return p


static func _file(where: Dictionary, k: int, p: Piece) -> void:
	if not where.has(k):
		where[k] = []
	where[k].append(p)


static func _unfile(where: Dictionary, k: int, p: Piece) -> void:
	if where.has(k):
		where[k].erase(p)
		if where[k].is_empty():
			where.erase(k)


func _batch(kind: String, tier: int) -> Batch:
	var path := Parts.model(kind, tier)
	if not _batches.has(path):
		var b := Batch.from_model(path, _mat_far if _far else _mat)
		_batches[path] = b
		add_child(b)
	return _batches[path]


func _leaf_batch(tier: int) -> Batch:
	if not _leaves.has(tier):
		var b := Batch.from_model(Parts.model("door", tier), _mat_far if _far else _mat, "leaf")
		_leaves[tier] = b
		add_child(b)
	return _leaves[tier]


func _show(p: Piece) -> void:
	p.body_index = _batch(p.kind, p.tier).add(p.look, _look(p))
	if p.kind == "door":
		p.part_index = _leaf_batch(p.tier).add(_leaf_at(p), _look(p))
	if p.kind == "turret":
		var sc: Node3D = (load(Parts.model("turret", 0)) as PackedScene).instantiate()
		for n in sc.get_children():
			if String(n.name).begins_with("head"):
				sc.remove_child(n)
				n.owner = null
				p.head = n
				p.add_child(n)
		sc.free()
	if p.kind == "torch" and Island.current:
		var at := p.position + Vector3(0, 1.85, 0)
		Island.current.add_lamp(p.id, at, Color("#ffb347"), 9.0, "fire")


func _hide(p: Piece) -> void:
	_batch(p.kind, p.tier).remove(p.body_index)
	if p.part_index >= 0:
		_leaf_batch(p.tier).remove(p.part_index)
	for i in p.plank_index:
		_planks.remove(i)
	p.plank_index.clear()
	if p.kind == "torch" and Island.current:
		Island.current.remove_lamp(p.id)


func _look(p: Piece) -> Color:
	return Color(1.0 - p.health_ratio(), p.flash, p.wobble, p.glow)


## Highlight for the part a builder points at.
func glow(p: Piece, amount: float) -> void:
	p.glow = amount
	if p.body_index >= 0:
		_batch(p.kind, p.tier).tag(p.body_index, _look(p))
	if p.part_index >= 0:
		_leaf_batch(p.tier).tag(p.part_index, _look(p))


func _leaf_at(p: Piece) -> Transform3D:
	var hinge := Transform3D(Basis(Vector3.UP, -1.75 * p.swing), Vector3(-0.655, 0, 0))
	return p.transform * hinge


func set_planks(p: Piece, n: int) -> void:
	n = clampi(n, 0, Parts.PLANKS)
	if not p.is_barricade():
		n = 0
	while p.plank_index.size() > n:
		_planks.remove(p.plank_index.pop_back())
	while p.plank_index.size() < n:
		var i := p.plank_index.size()
		var y: float = ([1.22, 1.52, 1.82, 1.36, 1.68] if p.kind == "window" else [0.5, 1.1, 1.7, 0.8, 1.4])[i]
		var tilt: float = [0.06, -0.10, 0.05, 0.38, -0.34][i]
		var side := 0.17 if i < 3 else 0.235
		var xf := p.transform * Transform3D(Basis(Vector3.BACK, tilt), Vector3(0, y, -side))
		p.plank_index.append(_planks.add(xf))
	if n > p.planks or p.plank_hp <= 0.0:
		p.plank_hp = Parts.PLANK_HP
	p.planks = n


func remove(id: int, smashed: bool) -> void:
	var p: Piece = pieces.get(id)
	if p == null:
		return
	if smashed and Fx.current:
		Fx.current.debris(p.centre(), p.tier, 1.6 if p.frame() else 0.8)
		Sfx.at("break_" + Parts.TIERS[p.tier], p.centre(), -2.0, 1.0, 60)
	var near: Array[Piece] = []
	if nav and not _wiping:
		near = joined(p)
	_hide(p)
	pieces.erase(id)
	slots.erase(p.slot)
	_unfile(stacks, stack(p.type, p.a, p.b), p)
	for r in _rims_of(p.kind, p.type, p.q, p.a, p.b, p.turn):
		_unfile(_rims, r, p)
	for r in _posts_of(p.type, p.a, p.b):
		_unfile(_posts, r, p)
	version += 1
	if nav:
		nav.drop(p)
	vendors.erase(p)
	_active.erase(p)
	_dirty.erase(id)
	_doomed.erase(id)
	_loose.erase(id)
	loosened.erase(id)
	_tidy_lawn(p, false)
	if smashed and p.kind in ["wall", "door", "window", "stairs", "floor", "roof", "fence"]:
		_remember_ruin(p.slot, [p.kind, p.tier, p.turn, game.wave if game else 0])
	p.queue_free()
	if not near.is_empty():
		_check_support.call_deferred(near, p.position)
	changed.emit()


func clear() -> void:
	_wiping = true
	for id: int in pieces.keys():
		remove(id, false)
	_wiping = false
	for k: int in ruins.keys():
		_forget_ruin(k)
	_doomed.clear()
	if nav:
		nav.clear()
	if Island.current:
		Island.current.clear_plot()
	for y: Node3D in _yard:
		y.visible = true


func _clear_yard(p: Piece) -> void:
	for y: Node3D in _yard:
		if y.visible and absf(y.position.y - p.position.y) < 1.5 and Vector2(y.position.x - p.position.x, y.position.z - p.position.z).length() < (2.1 if p.type in [FLAT, SLOPE] else 1.3):
			y.visible = false


## Grass does not grow through floors that lie on it.
func _tidy_lawn(p: Piece, there: bool) -> void:
	if Island.current == null or not p.type in [FLAT, SLOPE] or not p.grounded:
		return
	if not there:
		for t: int in [FLAT, SLOPE]:
			for o: Piece in stacks.get(stack(t, p.a, p.b), []):
				if o != p and o.grounded:
					return
	Island.current.cover_plot(ORIGIN + p.a * 3, ORIGIN + p.b * 3, there)


func set_door(p: Piece, is_open: bool) -> void:
	if p.open == is_open:
		return
	p.open = is_open
	if p.leaf_shape:
		p.leaf_shape.set_deferred("disabled", is_open)
	if not _active.has(p):
		_active.append(p)
	Sfx.at("door_open" if is_open else "door_shut", p.centre(), -6.0)
	_nav_refresh(p)


## Hit feedback, on every peer.
func rattle(p: Piece, strength := 1.0) -> void:
	p.flash = maxf(p.flash, 0.35 * strength)
	p.wobble = maxf(p.wobble, strength)
	if not _active.has(p):
		_active.append(p)


func set_far(far: bool) -> void:
	if far == _far:
		return
	_far = far
	for b: Batch in _batches.values() + _leaves.values() + [_planks]:
		b.material_override = _mat_far if far else _mat


func _process(dt: float) -> void:
	for i in range(_active.size() - 1, -1, -1):
		var p := _active[i]
		p.flash = maxf(p.flash - dt * 3.0, 0.0)
		p.wobble = maxf(p.wobble - dt * 3.5, 0.0)
		var goal := 1.0 if p.open else 0.0
		p.swing = move_toward(p.swing, goal, dt * 4.5)
		_batch(p.kind, p.tier).tag(p.body_index, _look(p))
		if p.part_index >= 0:
			_leaf_batch(p.tier).move(p.part_index, _leaf_at(p))
			_leaf_batch(p.tier).tag(p.part_index, _look(p))
		if p.flash <= 0.0 and p.wobble <= 0.0 and p.swing == goal:
			_active.remove_at(i)
	_far_wait -= dt
	if _far_wait <= 0.0:
		_far_wait = 0.4
		_check_far()
	if not _doomed.is_empty():
		for id: int in _doomed.keys():
			_doomed[id] -= dt
			if _doomed[id] <= 0.0:
				_doomed.erase(id)
				_removed.rpc(id, true)
	if not _dirty.is_empty():
		_send -= dt
		if _send <= 0.0:
			_send = 0.2
			var ids := PackedInt32Array()
			var hps := PackedFloat32Array()
			for id: int in _dirty:
				var p: Piece = pieces.get(id)
				if p:
					ids.append(id)
					hps.append(p.hp)
			_dirty.clear()
			if multiplayer.get_peers().size() > 0:
				_health.rpc(ids, hps)


## Ink outlines are only worth drawing when some building is close.
func _check_far() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	for p: Piece in pieces.values():
		if p.position.distance_squared_to(at) < 3400.0:
			set_far(false)
			return
	set_far(true)


@rpc("authority", "call_remote", "reliable", 2)
func _health(ids: PackedInt32Array, hps: PackedFloat32Array) -> void:
	for i in ids.size():
		var p: Piece = pieces.get(ids[i])
		if p:
			if hps[i] < p.hp - 0.5:
				rattle(p, 0.8)
			p.hp = hps[i]
			if not _active.has(p):
				_active.append(p)


func _nav_refresh(p: Piece) -> void:
	if nav:
		nav.update(p)


# --------------------------------------------------------------------------------- ruins
## Whatever the zombies smash leaves a faint picture behind, so everybody sees what can be put back.
func _remember_ruin(k: int, what: Array) -> void:
	if ruins.has(k):
		_forget_ruin(k)
	while ruins.size() >= RUINS:
		_forget_ruin(ruins.keys()[0])
	ruins[k] = what
	var path := Parts.model(what[0], what[1])
	if not _ghosts.has(path):
		if _ghost_mat == null:
			_ghost_mat = (load("res://materials/ghost.tres") as ShaderMaterial).duplicate()
			_ghost_mat.set_shader_parameter("tint", Color(0.55, 0.82, 1.0, 0.22))
		var b := Batch.from_model(path, _ghost_mat)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)
		_ghosts[path] = b
	_ghost_at[k] = [_ghosts[path], _ghosts[path].add(place_of(k, what[2]))]


func _forget_ruin(k: int) -> void:
	ruins.erase(k)
	if _ghost_at.has(k):
		_ghost_at[k][0].remove(_ghost_at[k][1])
		_ghost_at.erase(k)


## A new part takes the place of the ruins it overlaps.
func _clear_ruins(p: Piece) -> void:
	for k: int in ruins.keys():
		var e := key_parts(k)
		if e[0] == p.type and e[2] == p.a and e[3] == p.b and absi(e[1] - p.q) < (4 if p.type == FLAT else STOREY):
			_forget_ruin(k)


## The smashed part nearest to a survivor that could stand again, as its slot key, or -1.
func ruin_near(at: Vector3, look: Vector3, reach := 3.2) -> int:
	var best := -1
	var low := reach
	for k: int in ruins:
		var r: Array = ruins[k]
		var o := place_of(k, 0).origin + Vector3(0, float(Parts.DATA[r[0]].tall) * 0.5, 0) - at - Vector3(0, 1.0, 0)
		if absf(o.y) > 2.6:
			continue
		o.y = 0.0
		var d := o.length() + (1.0 - o.normalized().dot(look)) * 1.2
		if d < low and why_not(r[0], k, r[2]) == "":
			low = d
			best = k
	return best


# ------------------------------------------------------------------- requests from players
func _asker() -> int:
	return maxi(multiplayer.get_remote_sender_id(), 1)


## A standing survivor close enough to work on something at [param at].
func _hands_on(at: Vector3) -> int:
	if not multiplayer.is_server():
		return 0
	var id := _asker()
	var p := game.player(id)
	return id if p and p.life == Player.ALIVE and p.global_position.distance_to(at) < 16.0 else 0


## Is this a slot the part can go into at all? Never trust a stranger's numbers.
static func fits(kind: String, k: int, turn: int) -> bool:
	if not Parts.DATA.has(kind) or turn < 0 or turn > 3 or k < 0:
		return false
	var e := key_parts(k)
	if e[1] < LOWEST or e[1] > HIGHEST or place_of(k, 0).origin.length() > 400.0:
		return false
	match String(Parts.DATA[kind].slot):
		"edge": return e[0] == EDGE_X or e[0] == EDGE_Z
		"flat": return e[0] == FLAT
		"slope": return e[0] == SLOPE
	return e[0] == SPOT


@rpc("any_peer", "call_local", "reliable", 2)
func ask_place(kind: String, tier: int, k: int, turn: int) -> void:
	if tier < 0 or tier > 2 or not fits(kind, k, turn):
		return
	var by := _hands_on(place_of(k, turn).origin)
	if by == 0:
		return
	if not Parts.DATA[kind].tiers:
		tier = 0
	if why_not(kind, k, turn) != "":
		return
	if game.use_item(by, Parts.item_of(kind, tier)):
		_spawned.rpc(next_id, kind, tier, k, turn, 0)


## Puts a smashed part back.
@rpc("any_peer", "call_local", "reliable", 2)
func ask_rebuild(k: int) -> void:
	if not ruins.has(k) or slots.has(k):
		return
	var by := _hands_on(place_of(k, 0).origin)
	var r: Array = ruins[k]
	if by and why_not(r[0], k, r[2]) == "" and game.use_item(by, Parts.item_of(r[0], r[1])):
		_spawned.rpc(next_id, r[0], r[1], k, r[2], 0)


@rpc("any_peer", "call_local", "reliable", 2)
func ask_upgrade(id: int) -> void:
	var p: Piece = pieces.get(id)
	if p == null or p.tier >= 2 or not Parts.DATA[p.kind].tiers:
		return
	var by := _hands_on(p.centre())
	if by and game.use_item(by, Parts.item_of(p.kind, p.tier + 1)):
		_upgraded.rpc(id, p.tier + 1)


## A blow with a pickaxe loosens a part. After a few it comes off in one piece and can go up somewhere else.
@rpc("any_peer", "call_local", "reliable", 2)
func ask_pry(id: int, work: float) -> void:
	var p: Piece = pieces.get(id)
	if p == null:
		return
	var by := _hands_on(p.centre())
	if by == 0:
		return
	var now := Time.get_ticks_msec()
	var l: Array = _loose.get(id, [0.0, -SETTLE])
	if now - int(l[1]) < 100:
		return
	if now - int(l[1]) > SETTLE:
		l[0] = 0.0
	l[0] += clampf(work, 1.0, 5.0)
	l[1] = now
	_loose[id] = l
	var need := Parts.blows(p.kind, p.tier) * 2.0
	if l[0] < need:
		_pried.rpc(id, l[0] / need)
	else:
		_take_down(p, by)


@rpc("authority", "call_local", "reliable", 2)
func _pried(id: int, share: float) -> void:
	var p: Piece = pieces.get(id)
	if p:
		loosened[id] = [share, Time.get_ticks_msec()]
		rattle(p, 0.8)
		Sfx.at("mine", p.centre(), -4.0, 1.0 + share * 0.2)
		if Fx.current:
			Fx.current.puff(p.centre(), 3, 0.6, Color(0.93, 0.88, 0.78))


## How loose a part is right now, 0..1.
func looseness(p: Piece) -> float:
	var l: Array = loosened.get(p.id, [])
	return float(l[0]) if not l.is_empty() and Time.get_ticks_msec() - int(l[1]) < SETTLE else 0.0


## Host: a part in fair shape goes back into the backpack, a battered one is only good for its materials.
func _take_down(p: Piece, by: int) -> void:
	var item := Parts.item_of(p.kind, p.tier)
	if p.health_ratio() > 0.5:
		game.give_item(by, item)
	else:
		var c := Parts.cost(item)
		for what: String in c:
			game.give(by, what, int(int(c[what]) * 0.5), "refund")
	if p.planks > 0:
		game.give(by, "wood", p.planks * Parts.PLANK_WOOD, "refund")
	_removed.rpc(p.id, false)
	_dust.rpc(p.centre())


@rpc("authority", "call_local", "unreliable", 2)
func _dust(at: Vector3) -> void:
	Sfx.at("scrap", at, -4.0)
	if Fx.current:
		Fx.current.puff(at, 9, 1.4, Color(0.93, 0.88, 0.78))


## One blow of the hammer: nails a plank on, or mends a fifth of the damage.
@rpc("any_peer", "call_local", "reliable", 2)
func ask_fix(id: int) -> void:
	var p: Piece = pieces.get(id)
	if p == null:
		return
	var by := _hands_on(p.centre())
	if by == 0:
		return
	if p.is_barricade() and p.planks < Parts.PLANKS and not (p.kind == "door" and p.open):
		if game.pay(by, {wood = Parts.PLANK_WOOD}):
			_plank_count.rpc(id, p.planks + 1, true)
			game.award(by, Parts.PLANK_POINTS, "plank")
	elif p.hp < p.max_hp - 1.0 and game.pay(by, Parts.mend_cost(p.kind, p.tier)):
		_repaired.rpc(id, minf(p.hp + p.max_hp * 0.2, p.max_hp))


@rpc("any_peer", "call_local", "reliable", 2)
func ask_door(id: int) -> void:
	var p: Piece = pieces.get(id)
	if p and p.kind == "door" and p.planks == 0 and _hands_on(p.centre()):
		_door.rpc(id, not p.open)


## Host: patches everything up at once (the shop's "Handy Andy" button).
func mend_all() -> void:
	var broken := ruins.keys()
	broken.sort_custom(func(m: int, n: int) -> bool: return key_parts(m)[1] < key_parts(n)[1])
	for k: int in broken:
		var r: Array = ruins.get(k, [])
		if not r.is_empty() and why_not(r[0], k, r[2]) == "":
			_spawned.rpc(next_id, r[0], r[1], k, r[2], 0)
	for p: Piece in pieces.values():
		if p.hp < p.max_hp - 1.0:
			_repaired.rpc(p.id, p.max_hp)
		if p.kind == "window" and p.planks < Parts.PLANKS:
			_plank_count.rpc(p.id, Parts.PLANKS, true)


## Host: when a wave starts, old ruins are swept up.
@rpc("authority", "call_local", "reliable", 2)
func settle() -> void:
	for k: int in ruins.keys():
		if int(ruins[k][3]) < game.wave - 1:
			_forget_ruin(k)


# --------------------------------------------------------------------- host decisions
## Damages a piece. Returns true when it breaks.
func damage(p: Piece, amount: float) -> bool:
	if p == null or not is_instance_valid(p) or not pieces.has(p.id):
		return false
	rattle(p, clampf(amount / 30.0, 0.5, 1.5))
	if p.planks > 0:
		p.plank_hp -= amount
		if p.plank_hp <= 0.0:
			p.plank_hp = Parts.PLANK_HP
			_plank_count.rpc(p.id, p.planks - 1, false)
		return false
	if Parts.proof(p.kind, p.tier):
		return false            # clang!
	var before := p.hp
	p.hp -= amount
	_dirty[p.id] = true
	if int(before / 90.0) != int(p.hp / 90.0):
		_nav_refresh(p)
	if p.hp <= 0.0:
		_removed.rpc(p.id, true)
		return true
	return false


@rpc("authority", "call_local", "reliable", 2)
func _removed(id: int, smashed: bool) -> void:
	remove(id, smashed)


@rpc("authority", "call_local", "reliable", 2)
func _spawned(id: int, kind: String, tier: int, k: int, turn: int, planks: int) -> void:
	var p := spawn(id, kind, tier, k, turn, -1.0, planks)
	p.wobble = 1.0
	p.flash = 0.6
	_active.append(p)
	Sfx.at("build_" + Parts.TIERS[tier], p.centre(), -4.0)
	if Fx.current:
		Fx.current.puff(p.position + Vector3(0, 0.3, 0), 6, 1.2, Color(0.93, 0.88, 0.78))
	if game:
		if game.me:
			game.me.lift_onto(p)
		if nav:
			game.wilds.make_way(p)
			if not _doomed.is_empty():
				_recheck_doomed()


@rpc("authority", "call_local", "reliable", 2)
func _plank_count(id: int, n: int, added: bool) -> void:
	var p: Piece = pieces.get(id)
	if p == null:
		return
	if not added and Fx.current:
		Fx.current.debris(p.centre(), 0, 0.6)
		Sfx.at("plank_off", p.centre(), -3.0)
	elif added:
		Sfx.at("plank_on", p.centre(), -4.0)
		rattle(p, 0.5)
	set_planks(p, n)
	_nav_refresh(p)


@rpc("authority", "call_local", "reliable", 2)
func _door(id: int, is_open: bool) -> void:
	var p: Piece = pieces.get(id)
	if p:
		set_door(p, is_open)


@rpc("authority", "call_local", "reliable", 2)
func _upgraded(id: int, tier: int) -> void:
	var p: Piece = pieces.get(id)
	if p == null:
		return
	var planks := p.planks
	_hide(p)
	p.tier = tier
	p.max_hp = Parts.hp(p.kind, tier)
	p.hp = p.max_hp
	_show(p)
	p.planks = 0
	set_planks(p, planks)
	_nav_refresh(p)
	rattle(p, 1.0)
	Sfx.at("build_" + Parts.TIERS[tier], p.centre(), -3.0)
	if Fx.current:
		Fx.current.sparkle(p.centre(), 14, Parts.TIER_COLOURS[tier])


@rpc("authority", "call_local", "reliable", 2)
func _repaired(id: int, hp: float) -> void:
	var p: Piece = pieces.get(id)
	if p:
		p.hp = hp
		rattle(p, 0.4)
		_nav_refresh(p)
		Sfx.at("hammer", p.centre(), -5.0)
		if Fx.current:
			Fx.current.sparkle(p.centre(), 5, Color(1, 0.95, 0.7))


# ------------------------------------------------------------------------- whole states
## Everything a late joiner needs.
func pack_state() -> Dictionary:
	var out := []
	for p: Piece in pieces.values():
		out.append([p.id, p.kind, p.tier, p.slot, p.turn, p.hp, p.planks, p.open])
	return {pieces = out, ruins = ruins}


func unpack_state(s: Dictionary) -> void:
	clear()
	for e: Array in s.pieces:
		spawn(e[0], e[1], e[2], e[3], e[4], e[5], e[6], e[7])
	for k: int in s.ruins:
		_remember_ruin(k, s.ruins[k])


## The slot of a wall whose middle is at x, z.
static func edge_at(x: float, z: float, q := 0) -> int:
	if is_equal_approx(fposmod(z - ORIGIN, 3.0), 0.0):
		return key(EDGE_X, q, floori((x - ORIGIN) / 3.0), roundi((z - ORIGIN) / 3.0))
	return key(EDGE_Z, q, roundi((x - ORIGIN) / 3.0), floori((z - ORIGIN) / 3.0))


## Every piece whose slot lies within two squares of a point.
func around(at: Vector3) -> Array[Piece]:
	var out: Array[Piece] = []
	var i := floori((at.x - ORIGIN) / 3.0)
	var j := floori((at.z - ORIGIN) / 3.0)
	for a in range(i - 1, i + 3):
		for b in range(j - 1, j + 3):
			for t: int in [EDGE_X, EDGE_Z, FLAT, SLOPE]:
				for p: Piece in stacks.get(stack(t, a, b), []):
					out.append(p)
	for a in range(i * 2 - 2, i * 2 + 5):
		for b in range(j * 2 - 2, j * 2 + 5):
			for p: Piece in stacks.get(stack(SPOT, a, b), []):
				out.append(p)
	return out


## Nearest piece to a point that passes a filter.
func nearest(at: Vector3, reach: float, filter: Callable) -> Piece:
	var best: Piece = null
	var bd := reach
	for p in around(at):
		var d := p.centre().distance_to(at)
		if d < bd and filter.call(p):
			bd = d
			best = p
	return best
