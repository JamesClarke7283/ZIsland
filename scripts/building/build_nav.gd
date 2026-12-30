# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name BuildNav
extends RefCounted
## Where the horde can walk among the things people build.
## The island's own walking map covers open ground. Around buildings this class takes over: floors, ramps and roofs
## are extra places to stand, walls are things in the way.
##
## A node is a place to stand on, one square metre each. Ground nodes use their IslandData index; the nine squares
## of a floor or ramp get numbers of their own after that.

const N := IslandData.NAV
const N2 := N * N
const DX: Array[int] = [1, 0, -1, 0, 1, -1, -1, 1]
const DZ: Array[int] = [0, 1, 0, -1, 1, 1, -1, -1]
const STEP := 0.9            ## tallest ledge a zombie walks up
const STEP_RAMP := 1.12
const ROOM := 1.35           ## head room a zombie needs
const VAULT := 16
const TRUNK := 35            ## going through a cell with a tree in it: possible, never planned
const DROP := 512            ## added to the cost of a way down that nobody can come back up
const NONE: PackedInt32Array = []

var grid: BuildGrid
var version := 0
var paths: PackedByteArray           ## the island's links minus every way into a cell filled by a tree or post
var mask := PackedByteArray()        ## 1 where [member ways] has to be asked instead of [member paths]
var ways := {}                       ## node -> [to, cost] for east, south, west and north in one array
var decks := {}                      ## ground cell -> built nodes above it
var high := {}                       ## built node -> height in its middle
var part := {}                       ## built node -> Piece
var shut := {}                       ## nodes nobody fits on: buried, covered, or under too low a ceiling
var falls := {}                      ## node -> [from, cost, ...] for everywhere zombies can drop down onto it from
var _links: PackedByteArray
var _floors: PackedFloat32Array
var _paths_were: PackedByteArray     ## before any boulder was mined
var _open := {}                      ## boulders that are gone: number -> [x, z, radius]


func _init(g: BuildGrid) -> void:
	grid = g
	_links = Island.data.links.duplicate()
	_floors = Island.data.floors.duplicate()
	paths = _around_trunks()
	_paths_were = paths.duplicate()
	mask.resize(N2)


## Thin obstacles do not block whole cells, but a route through one wedges the big zombies.
## Such cells can still be left, and a survivor hiding in one is still found.
func _around_trunks() -> PackedByteArray:
	var out := _links.duplicate()
	var t := Island.data.trunks
	for i in range(0, t.size(), 3):
		var r := t[i + 2] + 0.35
		for z in range(floori(t[i + 1] - r), floori(t[i + 1] + r) + 1):
			for x in range(floori(t[i] - r), floori(t[i] + r) + 1):
				if Vector2(x + 0.5 - t[i], z + 0.5 - t[i + 1]).length() >= r:
					continue
				var c := IslandData.cell(x + 0.5, z + 0.5)
				if c < N + 1 or c >= N2 - N - 1:
					continue
				for k in 8:
					var m := c - DX[k] - DZ[k] * N
					out[m] = out[m] & ~(1 << k)
				# no cutting its corners either
				out[c - 1] = out[c - 1] & ~(1 << 4 | 1 << 7)
				out[c + 1] = out[c + 1] & ~(1 << 5 | 1 << 6)
				out[c - N] = out[c - N] & ~(1 << 4 | 1 << 5)
				out[c + N] = out[c + N] & ~(1 << 6 | 1 << 7)
	return out


## Boulders block the ground they stand on. Once one is mined away zombies can cross, until it is back.
func boulder(i: int, at: Vector3, r: float, there: bool) -> void:
	if there == not _open.has(i):
		return
	if there:
		_open.erase(i)
	else:
		_open[i] = [at.x, at.z, r + 0.5]
	version += 1
	var links0 := Island.data.links
	var floors0 := Island.data.floors
	var x0 := maxi(floori(at.x - r) + IslandData.NAV_HALF - 2, 1)
	var x1 := mini(floori(at.x + r) + IslandData.NAV_HALF + 2, N - 2)
	var z0 := maxi(floori(at.z - r) + IslandData.NAV_HALF - 2, 1)
	var z1 := mini(floori(at.z + r) + IslandData.NAV_HALF + 2, N - 2)
	var bare := {}
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var c := z * N + x
			_links[c] = links0[c]
			paths[c] = _paths_were[c]
			_floors[c] = floors0[c]
			var px := x - IslandData.NAV_HALF + 0.5
			var pz := z - IslandData.NAV_HALF + 0.5
			for o: Array in _open.values():
				if Vector2(px - o[0], pz - o[1]).length() < o[2] and links0[c] != 255:
					bare[c] = true
					_floors[c] = Island.data.height(px, pz)
					break
	for c: int in bare:
		for k in 8:
			var m := c + DX[k] + DZ[k] * N
			if (_links[m] or bare.has(m)) and absf(_floors[m] - _floors[c]) < STEP:
				_links[c] = _links[c] | 1 << k
				paths[c] = paths[c] | 1 << k
				var back := [2, 3, 0, 1, 6, 7, 4, 5][k] as int
				_links[m] = _links[m] | 1 << back
				paths[m] = paths[m] | 1 << back
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			if mask[z * N + x]:
				_link(z * N + x)


func clear() -> void:
	version += 1
	_open.clear()
	_links = Island.data.links.duplicate()
	_floors = Island.data.floors.duplicate()
	paths = _paths_were.duplicate()
	mask.fill(0)
	ways.clear()
	decks.clear()
	high.clear()
	part.clear()
	shut.clear()
	falls.clear()


# ----------------------------------------------------------------------------- places
static func cell_at(x: int, z: int) -> int:
	return z * N + x if x >= 0 and z >= 0 and x < N and z < N else -1


func xz(n: int) -> Vector2:
	if n < N2:
		return Vector2(n % N - IslandData.NAV_HALF + 0.5, n / N - IslandData.NAV_HALF + 0.5)
	var p: Piece = part.get(n)
	if p == null:
		return Vector2.ZERO
	var k := (n - N2) % 9
	return Vector2(BuildGrid.ORIGIN + p.a * 3 + k % 3 + 0.5, BuildGrid.ORIGIN + p.b * 3 + k / 3 + 0.5)


func column(n: int) -> int:
	if n < N2:
		return n
	var p: Piece = part.get(n)
	if p == null:
		return 0
	var k := (n - N2) % 9
	return (p.b * 3 + k / 3) * N + p.a * 3 + k % 3


## Can anybody walk on this bit of the island at all?
func walkable(c: int) -> bool:
	return _links[c] != 0


func top(n: int) -> float:
	return _floors[n] if n < N2 else high.get(n, 0.0)


## Standing height at a point that belongs to node n.
func stand_y(n: int, x: float, z: float) -> float:
	if n >= N2:
		var p: Piece = part.get(n)
		if p:
			return BuildGrid.top_at(p, x, z)
	var y := Island.data.height(x, z)
	if n >= N2 or n < 0:
		return y
	var f := _floors[n]
	return f if f > y + 0.04 else y


## The place at this spot closest to height y.
func node_at(x: float, z: float, y: float) -> int:
	var c := IslandData.cell(x, z)
	if c < 0 or not mask[c]:
		return c
	var best := -1
	var bd := INF
	if not shut.has(c):
		best = c
		bd = absf(stand_y(c, x, z) - y)
	for n: int in decks.get(c, []):
		if shut.has(n):
			continue
		var d := absf(stand_y(n, x, z) - y)
		if d < bd:
			bd = d
			best = n
	return best if best >= 0 else c


## The place a survivor stands on: the highest one that is not above their feet.
func node_for(p: Vector3) -> int:
	var c := IslandData.cell(p.x, p.z)
	if c < 0:
		return -1
	var best := -1
	var bh := -INF
	if _links[c] and not shut.has(c):
		best = c
		bh = stand_y(c, p.x, p.z)
	for n: int in decks.get(c, []):
		if shut.has(n):
			continue
		var h := stand_y(n, p.x, p.z)
		if h < p.y + 0.7 and h > bh:
			bh = h
			best = n
	if best >= 0:
		return best
	# standing on something: use the closest walkable cell around
	var bd := 99.0
	for r in range(1, 5):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var q := IslandData.cell(p.x + dx, p.z + dz)
				if q >= 0 and _links[q] and not shut.has(q):
					var dd := Vector2(p.x, p.z).distance_to(xz(q)) + absf(_floors[q] - p.y) * 0.5
					if dd < bd:
						bd = dd
						best = q
		if best >= 0:
			break
	return best


# ----------------------------------------------------------------------------- moving
## Straight move from node n in direction d (0..3), as target << 10 | cost, or -1. The cost carries DROP when it
## is a jump off a ledge. Bold movers may squeeze past trees; planned routes never do.
func hop(n: int, d: int, bold := false) -> int:
	return hop_in(n, d, _links if bold else paths, mask, ways)


## Diagonal move (4..7), only across open floor. Returns the target or -1.
func diagonal(n: int, k: int) -> int:
	return diagonal_in(n, k, paths, mask, ways)


static func hop_in(n: int, d: int, links: PackedByteArray, built: PackedByteArray, from: Dictionary) -> int:
	if n >= N2 or built[n]:
		var w: PackedInt32Array = from.get(n, NONE)
		if w.is_empty() or w[d * 2] < 0:
			return -1
		return w[d * 2] << 10 | w[d * 2 + 1]
	if links[n] >> d & 1:
		return (n + DX[d] + DZ[d] * N) << 10 | 5
	return -1


static func diagonal_in(n: int, k: int, links: PackedByteArray, built: PackedByteArray, from: Dictionary) -> int:
	if n < N2 and not built[n]:
		return n + DX[k] + DZ[k] * N if links[n] >> k & 1 else -1
	var h := 0 if DX[k] > 0 else 2
	var v := 1 if DZ[k] > 0 else 3
	var a := hop_in(n, h, links, built, from)
	if a < 0 or a & 1023 != 5:
		return -1
	var b := hop_in(n, v, links, built, from)
	if b < 0 or b & 1023 != 5:
		return -1
	var e := hop_in(a >> 10, v, links, built, from)
	var f := hop_in(b >> 10, h, links, built, from)
	return e >> 10 if e >= 0 and e == f and e & 1023 == 5 else -1


## Straight, unobstructed line from node n at a to b?
func clear_line(a: Vector2, b: Vector2, n: int) -> bool:
	if n < 0:
		return false
	var d := b - a
	var len := d.length()
	if len < 0.01:
		return true
	var steps := ceili(len / 0.45)
	var x := floori(a.x)
	var z := floori(a.y)
	var m := n
	for i in range(1, steps + 1):
		var p := a + d * (float(i) / steps)
		var dx := floori(p.x) - x
		var dz := floori(p.y) - z
		if dx == 0 and dz == 0:
			continue
		if absi(dx) > 1 or absi(dz) > 1:
			return false
		if dx != 0 and dz != 0:
			m = diagonal(m, 4 if dx > 0 and dz > 0 else 5 if dx < 0 and dz > 0 else 6 if dx < 0 else 7)
			if m < 0:
				return false
		else:
			var s := hop(m, 0 if dx > 0 else 2 if dx < 0 else 1 if dz > 0 else 3)
			if s < 0 or s & 1023 != 5:
				return false
			m = s >> 10
		x += dx
		z += dz
	return true


# ----------------------------------------------------------------------- things in the way
## Path cost of getting past a piece, in 0.2 m steps. The horde goes for open windows first, then for boarded ones,
## then for doors, and only takes on a wall when nothing better is close. So boarding up is what a night is about,
## and a good door is worth its price even in a house of planks.
static func cost(p: Piece) -> int:
	match p.kind:
		"window":
			return VAULT + p.planks * 12
		"door":
			if p.open and p.planks == 0:
				return 0
			return mini((0 if p.open else 60 + int(p.hp * 0.02)) + p.planks * 8, 150)
		"wall":
			return mini(145 + int(p.hp * 0.025), 250)
		"fence":
			return mini(10 + int(p.hp * 0.06), 160)
		"wire":
			return 12
	return 0


## The stack of parts standing on the border of ground cell c in direction d, or -1 if no grid line runs there.
func _edge(c: int, d: int) -> int:
	var x := c % N
	var z := c / N
	match d:
		0:
			return BuildGrid.stack(BuildGrid.EDGE_Z, (x + 1) / 3, z / 3) if (x + 1) % 3 == 0 else -1
		1:
			return BuildGrid.stack(BuildGrid.EDGE_X, x / 3, (z + 1) / 3) if (z + 1) % 3 == 0 else -1
		2:
			return BuildGrid.stack(BuildGrid.EDGE_Z, x / 3, z / 3) if x % 3 == 0 else -1
	return BuildGrid.stack(BuildGrid.EDGE_X, x / 3, z / 3) if z % 3 == 0 else -1


func _barrier(c: int, d: int, h: float) -> Piece:
	var s := _edge(c, d)
	if s < 0:
		return null
	for p: Piece in grid.stacks.get(s, []):
		if p.position.y < h + 1.1 and p.position.y + float(Parts.DATA[p.kind].tall) > h + 0.45:
			return p
	return null


## The piece standing between node n and its neighbour in direction d.
func between(n: int, d: int) -> Piece:
	return _barrier(column(n), d, top(n)) if d < 4 and n >= 0 else null


# ------------------------------------------------------------------------ keeping it current
func add(p: Piece) -> void:
	if p.type == BuildGrid.SPOT:
		return
	version += 1
	if p.type == BuildGrid.FLAT or p.type == BuildGrid.SLOPE:
		for k in 9:
			var x := p.a * 3 + k % 3
			var z := p.b * 3 + k / 3
			var n := N2 + p.id * 9 + k
			high[n] = BuildGrid.top_at(p, BuildGrid.ORIGIN + x + 0.5, BuildGrid.ORIGIN + z + 0.5)
			part[n] = p
			var c := z * N + x
			if not decks.has(c):
				decks[c] = []
			decks[c].append(n)
	_refresh(p)


## Ground beside a part, where a zombie can stand and work on it.
func beside(p: Piece) -> PackedInt32Array:
	var out := PackedInt32Array()
	var x0 := p.a * 3
	var z0 := p.b * 3
	var spots: Array[Vector2i] = []
	for i in 3:
		match p.type:
			BuildGrid.EDGE_X:
				spots.append_array([Vector2i(x0 + i, z0 - 1), Vector2i(x0 + i, z0)])
			BuildGrid.EDGE_Z:
				spots.append_array([Vector2i(x0 - 1, z0 + i), Vector2i(x0, z0 + i)])
			_:
				spots.append_array([Vector2i(x0 + i, z0 - 1), Vector2i(x0 + i, z0 + 3), Vector2i(x0 - 1, z0 + i), Vector2i(x0 + 3, z0 + i)])
	for s in spots:
		var c := cell_at(s.x, s.y)
		if c >= 0 and _links[c] and not shut.has(c) and absf(_floors[c] - p.position.y) < 2.4:
			out.append(c)
	return out


func drop(p: Piece) -> void:
	if p.type == BuildGrid.SPOT:
		return
	version += 1
	if p.type == BuildGrid.FLAT or p.type == BuildGrid.SLOPE:
		for k in 9:
			var n := N2 + p.id * 9 + k
			var c := (p.b * 3 + k / 3) * N + p.a * 3 + k % 3
			if decks.has(c):
				decks[c].erase(n)
			_set_ways(n, NONE)
			falls.erase(n)
			high.erase(n)
			part.erase(n)
			shut.erase(n)
	_refresh(p)


## The piece got stronger, weaker, opened or shut.
func update(p: Piece) -> void:
	if p.type == BuildGrid.EDGE_X or p.type == BuildGrid.EDGE_Z:
		version += 1
		_refresh(p)


func _refresh(p: Piece) -> void:
	var x0 := p.a * 3
	var z0 := p.b * 3
	var x1 := x0 + 2
	var z1 := z0 + 2
	match p.type:
		# one square further at the ends, so nobody cuts the corner of a wall
		BuildGrid.EDGE_X:
			z1 = z0
			z0 -= 1
			x0 -= 1
			x1 += 1
		BuildGrid.EDGE_Z:
			x1 = x0
			x0 -= 1
			z0 -= 1
			z1 += 1
		_:
			for z in range(z0, z1 + 1):
				for x in range(x0, x1 + 1):
					_find_room(z * N + x)
			x0 -= 1
			z0 -= 1
			x1 += 1
			z1 += 1
	for z in range(maxi(z0, 1), mini(z1, N - 2) + 1):
		for x in range(maxi(x0, 1), mini(x1, N - 2) + 1):
			_link(z * N + x)


## Which surfaces over this ground cell have room to stand on.
func _find_room(c: int) -> void:
	var g := _floors[c]
	shut.erase(c)
	var list: Array = decks.get(c, [])
	for n: int in list:
		var p: Piece = part[n]
		var h: float = high[n]
		if h > g - 0.05 and _underside(p) < g + ROOM:
			shut[c] = true
		if h < g - 0.12:
			shut[n] = true
			continue
		shut.erase(n)
		for o: int in list:
			if o != n and high[o] > h + 0.01 and _underside(part[o]) < h + ROOM:
				shut[n] = true
				break


static func _underside(p: Piece) -> float:
	return p.position.y - (0.25 if p.kind == "floor" else 0.0)


func _link(c: int) -> void:
	mask[c] = 1
	if _links[c] and not shut.has(c):
		_set_ways(c, _ways_from(c, c, _floors[c]))
	else:
		_set_ways(c, NONE)
	for n: int in decks.get(c, []):
		_set_ways(n, NONE if shut.has(n) else _ways_from(n, c, high[n]))


## Stores the ways out of a node and keeps the list of drops, which are walked backwards, in step with them.
func _set_ways(n: int, w: PackedInt32Array) -> void:
	var old: PackedInt32Array = ways.get(n, NONE)
	for i in range(0, old.size(), 2):
		if old[i + 1] & DROP and falls.has(old[i]):
			var f := PackedInt32Array()
			var was: PackedInt32Array = falls[old[i]]
			for k in range(0, was.size(), 2):
				if was[k] != n:
					f.append(was[k])
					f.append(was[k + 1])
			if f.is_empty():
				falls.erase(old[i])
			else:
				falls[old[i]] = f
	if w.is_empty():
		ways.erase(n)
		return
	ways[n] = w
	for i in range(0, w.size(), 2):
		if w[i + 1] & DROP:
			var f: PackedInt32Array = (falls.get(w[i], NONE) as PackedInt32Array).duplicate()
			f.append(n)
			f.append(w[i + 1] & 511)
			falls[w[i]] = f


func _ways_from(n: int, c: int, h: float) -> PackedInt32Array:
	var out := PackedInt32Array([-1, 0, -1, 0, -1, 0, -1, 0])
	var built := n >= N2
	var ramp: bool = built and part[n].type == BuildGrid.SLOPE
	for d in 4:
		var c2 := c + DX[d] + DZ[d] * N
		var to := -1
		var gap := INF
		var extra := 0
		if _links[c2] and not shut.has(c2):
			var dh := absf(_floors[c2] - h)
			if not built and _links[c] >> d & 1 or built and dh < (STEP_RAMP if ramp else STEP):
				to = c2
				gap = dh
				if not built and not (paths[c] >> d & 1):
					extra = TRUNK
		for m: int in decks.get(c2, []):
			if shut.has(m):
				continue
			var dh := absf(high[m] - h)
			if dh < (STEP_RAMP if ramp or part[m].type == BuildGrid.SLOPE else STEP) and dh < gap + 0.01:
				to = m
				gap = dh
				extra = 0
		if to < 0:
			# off the edge, if there is somewhere to land
			if built and _barrier(c, d, h) == null:
				var under := _floors[c2] if _links[c2] and not shut.has(c2) else -INF
				if under > -INF:
					to = c2
				for m: int in decks.get(c2, []):
					if high[m] < h and high[m] > under and not shut.has(m):
						under = high[m]
						to = m
				if to >= 0 and under < h:
					out[d * 2] = to
					out[d * 2 + 1] = DROP | (13 + mini(int((h - under) * 2.0), 150))
			continue
		var p := _barrier(c, d, maxf(h, top(to)))
		if p and Parts.proof(p.kind, p.tier):
			continue            # metal: the only way is around
		if p:
			var v := cost(p)
			# aim for the middle of doors and windows, not for the frame beside them
			if p.is_barricade() and (c / N if d % 2 == 0 else c % N) % 3 != 1:
				v = mini(v + 90, 260)
			extra = maxi(extra, v)
		out[d * 2] = to
		out[d * 2 + 1] = 5 + extra
	return out
