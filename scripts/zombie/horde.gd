# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Horde
extends Node3D
## Runs every zombie. The host simulates; other players mirror compact snapshots.
## Zombies are not physics bodies: they walk the navigation grid, which keeps big waves cheap.

const SNAP := 0.085            ## seconds between snapshots
const GLOB_G := 11.0
const LEAP := 8.0              ## how high a hungry zombie jumps when there is no other way

var game: Game
var grid: BuildGrid
var nav: BuildNav              ## host only
var flow: Flow
var zombies: Array[Zombie] = []
var corpses: Array[Zombie] = []
var by_id := {}
var boss: Zombie
var boss_ratio := 1.0
var health_wave := 1

var _pool: Array = [[], [], [], [], [], []]
var _next := 1
var _trunks := {}
var _flow_wait := 0.0
var _snap := 0.0
var _apart := 0.0
var _trap := 0.0
var _groan := 0.0
var _boss_beat := 0.0
var _globs: Array[Dictionary] = []
var _puddles: Array[Dictionary] = []
var _glob_mesh: Mesh
var _glob_mat: Material
var _rng := RandomNumberGenerator.new()
var _sources := PackedInt32Array()
var _built := -1
var _sap := {}                 ## ground beside the legs of a structure somebody stands on -> the part to smash
var _roots := {}               ## part id -> the parts that carry it, until something is built or smashed
var _roots_for := -1


func _init() -> void:
	name = "Horde"
	_rng.randomize()


func _ready() -> void:
	flow = Flow.new()
	nav = grid.nav
	var t := Island.data.trunks
	for i in range(0, t.size(), 3):
		var r := t[i + 2] + 0.55
		for z in range(floori(t[i + 1] - r), floori(t[i + 1] + r) + 1):
			for x in range(floori(t[i] - r), floori(t[i] + r) + 1):
				var c := IslandData.cell(x, z)
				if c >= 0:
					if not _trunks.has(c):
						_trunks[c] = PackedFloat32Array()
					_trunks[c].append_array([t[i], t[i + 1], t[i + 2]])
	var s := SphereMesh.new()
	s.radius = 0.2
	s.height = 0.4
	s.radial_segments = 10
	s.rings = 5
	_glob_mesh = s
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.95, 0.15)
	m.emission_enabled = true
	m.emission = Color(0.35, 0.8, 0.1)
	m.emission_energy_multiplier = 0.6
	m.roughness = 0.4
	_glob_mat = m


func _exit_tree() -> void:
	flow.finish()


## Is anybody undead within reach of a spot?
func near(at: Vector3, r: float) -> bool:
	for z in zombies:
		if z.position.distance_squared_to(at) < r * r:
			return true
	return false


## A tree came down or grew back.
func set_trunk(x: float, z: float, r: float, there: bool) -> void:
	var w := r + 0.55
	for j in range(floori(z - w), floori(z + w) + 1):
		for i in range(floori(x - w), floori(x + w) + 1):
			var c := IslandData.cell(i, j)
			if c < 0:
				continue
			var was: PackedFloat32Array = _trunks.get(c, PackedFloat32Array())
			var now := PackedFloat32Array()
			for k in range(0, was.size(), 3):
				if absf(was[k] - x) > 0.05 or absf(was[k + 1] - z) > 0.05:
					now.append_array([was[k], was[k + 1], was[k + 2]])
			if there:
				now.append_array([x, z, r])
			if now.is_empty():
				_trunks.erase(c)
			else:
				_trunks[c] = now


func warm_up(kinds: Array) -> void:
	for k: int in kinds:
		var z := Zombie.new()
		z.build(k)
		z.visible = false
		add_child(z)
		_pool[k].append(z)


# --------------------------------------------------------------------------- lifecycle
@rpc("authority", "call_local", "reliable", 1)
func _spawned(id: int, kind: int, at: Vector3, yaw: float, look: int) -> void:
	if by_id.has(id):
		return
	var z: Zombie
	if _pool[kind].is_empty():
		z = Zombie.new()
		z.build(kind)
		add_child(z)
	else:
		z = _pool[kind].pop_back()
	z.revive(id, at, yaw, look)
	zombies.append(z)
	by_id[id] = z
	if kind == Foes.BOSS:
		boss = z
		boss_ratio = 1.0
	if Fx.current:
		Fx.current.dirt(at, 1.0 if kind != Foes.BOSS else 2.6)
	Sfx.at("rise", at, -6.0, 0.7 if kind == Foes.BOSS else 1.0)


## Host: digs a new zombie out of the ground somewhere around the players.
func spawn(kind: int, near := Vector3.INF) -> Zombie:
	var at := near if near != Vector3.INF else _pick_spot(kind)
	if at == Vector3.INF:
		return null
	var id := _next
	_next = _next % 65000 + 1
	var to := _nearest_player(at)
	var yaw := atan2(-(to.position.x - at.x), -(to.position.z - at.z)) if to else 0.0
	_spawned.rpc(id, kind, at, yaw, _rng.randi() % 100000)
	var z: Zombie = by_id[id]
	z.max_hp = Foes.health(kind, health_wave, game.player_count())
	z.hp = z.max_hp
	for i in 6:
		z.limb_hp[i] = z.max_hp * float(Foes.PART_HEALTH[i])
	z.pace_want = Foes.speed(kind, health_wave, _rng.randf())
	z.last_spot = Vector2(at.x, at.z)
	return z


func _pick_spot(kind: int) -> Vector3:
	var list := game.living()
	if list.is_empty():
		return Vector3.INF
	var links := Island.data.links
	for attempt in 60:
		var p: Player = list[_rng.randi() % list.size()]
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(24.0, 40.0) + (attempt % 40) * 0.4
		if kind == Foes.BOSS:
			r += 6.0
		var x := p.position.x + cos(a) * r
		var z := p.position.z + sin(a) * r
		var c := IslandData.cell(x, z)
		if c < 0 or links[c] != 255 or Island.data.floors[c] < -0.3 or _trunks.has(c) or nav.mask[c]:
			continue
		# somebody on a cliff or an island of their own still gets visitors: they climb
		if attempt < 40 and (flow.dist[c] >= Flow.FAR or flow.dist[c] < 85):
			continue
		if BuildGrid.inside(Vector3(x, 0, z), 2.0) and attempt < 50:
			continue
		var w := nav.xz(c)
		return Vector3(w.x, nav.stand_y(c, w.x, w.y), w.y)
	return Vector3.INF


func clear() -> void:
	for z in zombies + corpses:
		_shelve(z)
	zombies.clear()
	corpses.clear()
	by_id.clear()
	boss = null
	for g in _globs:
		g.node.queue_free()
	_globs.clear()
	_puddles.clear()


func _shelve(z: Zombie) -> void:
	z.visible = false
	z.act = Zombie.DEAD
	_pool[z.kind].append(z)


func count() -> int:
	return zombies.size()


func pack_state() -> Array:
	var out := []
	for z in zombies:
		out.append([z.id, z.kind, z.position, z.yaw, z.lost])
	return out


func unpack_state(list: Array) -> void:
	clear()
	for e: Array in list:
		_spawned(e[0], e[1], e[2], e[3], int(e[0]) * 17)
		var z: Zombie = by_id[e[0]]
		z.begin(Zombie.WALK, 1.0)
		for p in 6:
			if int(e[4]) >> p & 1:
				z.sever(p, Vector3.UP, 0.2)


# ------------------------------------------------------------------------------ frame
func _process(dt: float) -> void:
	dt = minf(dt, 0.06)
	if game == null:
		return
	if multiplayer.is_server():
		_simulate(dt)
	else:
		_mirror(dt)
	_fly_globs(dt)
	_turrets(dt)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var ahead := -cam.global_basis.z
	for z in zombies:
		z.animate(dt, eye, ahead)
	for i in range(corpses.size() - 1, -1, -1):
		var z := corpses[i]
		z.animate(dt, eye, ahead)
		if z.gone():
			corpses.remove_at(i)
			_shelve(z)
	_voices(dt, eye)


func _nearest_player(at: Vector3) -> Player:
	var best: Player = null
	var bd := INF
	for p in game.living():
		var d := p.position.distance_squared_to(at)
		if d < bd:
			bd = d
			best = p
	return best


func _simulate(dt: float) -> void:
	flow.poll()
	_flow_wait -= dt
	if _flow_wait <= 0.0 and not flow.busy:
		var s := _find_prey()
		if s.size() > 0 and (s != _sources or _built != nav.version):
			_sources = s
			_built = nav.version
			flow.request(s, nav)
			_flow_wait = 0.4
		else:
			_flow_wait = 0.1
	_apart -= dt
	if _apart <= 0.0:
		_apart = 0.05
		_separate()
	_trap -= dt
	if _trap <= 0.0:
		_trap = 0.2
		_traps()
	var list := game.living()
	for z: Zombie in zombies.duplicate():
		if z.alive():
			_step(z, dt, list)
	_snap -= dt
	if _snap <= 0.0 and multiplayer.get_peers().size() > 0:
		_snap = SNAP
		_send_snapshot()
	if boss and is_instance_valid(boss) and boss.alive():
		boss_ratio = clampf(boss.hp / boss.max_hp, 0.0, 1.0)
		_boss_beat -= dt
		if _boss_beat <= 0.0 and multiplayer.get_peers().size() > 0:
			_boss_beat = 0.2
			_boss_health.rpc(boss_ratio)
	elif boss:
		boss = null


## Where the living are, as sources for the flow field. Somebody up on a structure can also be reached by
## bringing it down, so the ground around its legs counts as a longer way to them.
func _find_prey() -> PackedInt32Array:
	var out := PackedInt32Array()
	_sap.clear()
	if _roots_for != grid.version:
		_roots_for = grid.version
		_roots.clear()
	for p in game.living():
		var n := nav.node_for(p.position)
		if n >= 0:
			out.append(n)
			out.append(0)
		var over := p.position.y - BuildGrid.ground_at(p.position.x, p.position.z)
		p.set_meta("perch", over > 2.0 and (n < 0 or absf(nav.stand_y(n, p.position.x, p.position.z) - p.position.y) > 1.6))
		if over < 1.9:
			continue
		var under := _under(p.position)
		if under == null:
			continue
		if not _roots.has(under.id):
			_roots[under.id] = grid.roots(under).filter(func(r: Piece) -> bool: return not Parts.proof(r.kind, r.tier))
		# on metal legs there is nothing to smash, so they jump
		p.set_meta("perch", _roots[under.id].is_empty())
		for r: Piece in _roots[under.id]:
			var far := mini(60 + int(over * 8.0) + int(minf(r.hp * 0.02, 60.0)), 330)
			for c in nav.beside(r):
				if not _sap.has(c):
					_sap[c] = r
					out.append(c)
					out.append(far)
	return out


## The part a survivor stands on, if any.
func _under(p: Vector3) -> Piece:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.4, 0), p - Vector3(0, 2.6, 0), 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.collider as Piece if hit else null


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _boss_health(r: float) -> void:
	boss_ratio = r


# ---------------------------------------------------------------------------- thinking
func _step(z: Zombie, dt: float, list: Array[Player]) -> void:
	z.act_t += dt
	z.cool -= dt
	z.stagger = maxf(z.stagger - dt, 0.0)
	if z.burn > 0.0:
		z.burn -= dt
		z.hp -= z.max_hp * 0.10 * dt + 14.0 * dt
		if z.hp <= 0.0:
			_kill(z, z.burn_by, Zombie.FALL_FRONT, Vector3.UP, 0.4, Foes.BODY)
			return
	match z.act:
		Zombie.RISE:
			if z.act_t >= z.act_len:
				z.begin(Zombie.WALK, 1.0)
			return
		Zombie.VAULT:
			var p := clampf(z.act_t / z.act_len, 0.0, 1.0)
			if z.leaping:
				# up at somebody out of reach, a swipe at the top, and back down
				z.position = z.hop_from.lerp(z.hop_to, sin(p * PI))
				if not z.struck and p > 0.46:
					z.struck = true
					_land_blow(z)
			else:
				z.position = z.hop_from.lerp(z.hop_to, p) + Vector3(0, sin(p * PI) * 0.95, 0)
			if p >= 1.0:
				z.node = z.hop_node
				z.think = 0.0
				if z.leaping:
					z.leaping = false
					z.cool = _rng.randf_range(1.2, 2.4)
				z.begin(Zombie.WALK, 1.0)
			return
		Zombie.ATTACK:
			if not z.struck and z.act_t > z.act_len * 0.44:
				z.struck = true
				_land_blow(z)
			if z.act_t >= z.act_len:
				z.begin(Zombie.WALK, 1.0)
				z.cool = float(z.info.rate) * 0.2
				z.think = 0.0
		Zombie.SPIT:
			if not z.struck and z.act_t > z.act_len * 0.5:
				z.struck = true
				var p := game.player(z.prey)
				if p:
					var from := z.head_at() + Vector3(-sin(z.yaw), 0, -cos(z.yaw)) * 0.3
					var aim := p.position + p.velocity * 0.45 + Vector3(0, 0.2, 0)
					var flat := Vector2(aim.x - from.x, aim.z - from.z).length()
					var secs := clampf(flat / 12.0, 0.45, 1.5)
					var v := (aim - from) / secs + Vector3(0, 0.5 * GLOB_G * secs, 0)
					_spat.rpc(from, v)
			if z.act_t >= z.act_len:
				z.begin(Zombie.WALK, 1.0)
				z.cool = _rng.randf_range(2.6, 4.4)
		Zombie.SLAM:
			if not z.struck and z.act_t > z.act_len * 0.54:
				z.struck = true
				_slammed.rpc(z.position)
				for p in game.living():
					var d := p.position.distance_to(z.position)
					if d < 6.5:
						game.hurt(p.id, lerpf(48.0, 18.0, d / 6.5), z.position, 9.0)
				for q: Piece in grid.pieces.values().duplicate():
					if q.centre().distance_to(z.position) < 5.5:
						grid.damage(q, 220.0)
			if z.act_t >= z.act_len:
				z.begin(Zombie.WALK, 1.0)
				z.cool = 1.2
				z.idle_for = 0.0
	z.think -= dt
	if z.think <= 0.0:
		_think(z, list)
	if z.alive():
		_walk(z, dt)


func _think(z: Zombie, list: Array[Player]) -> void:
	z.think = 0.12 + _rng.randf() * 0.07
	var here := Vector2(z.position.x, z.position.z)
	z.node = nav.node_at(here.x, here.y, z.position.y)
	z.hops_off = false
	if z.act != Zombie.WALK:
		return
	z.block = null
	var best: Player = null
	var bd := INF
	for p in list:
		var d := p.position.distance_squared_to(z.position)
		if d < bd:
			bd = d
			best = p
	if best == null:
		z.goal = here
		return
	var there := Vector2(best.position.x, best.position.z)
	var flat := here.distance_to(there)
	var dy := best.position.y - z.position.y
	var reach := float(z.info.reach) + (0.3 if absf(dy) > 0.9 else 0.0)

	# too far behind to matter: dig in and come up closer
	if flat > 95.0 and z.kind != Foes.BOSS:
		_relocate(z)
		return

	if flat < reach and dy < 2.3 and dy > -1.9 and (flat < 0.8 and absf(dy) < 1.2 or _open_between(z, best)):
		z.goal = here
		_face(z, there)
		if z.cool <= 0.0:
			z.prey = best.id
			z.begin(Zombie.ATTACK, float(z.info.rate) * 0.8)
			_growl(z)
		return
	if z.kind == Foes.SPITTER and z.cool <= 0.0 and flat > 4.0 and flat < 15.0 and _sees(z, best):
		z.prey = best.id
		_face(z, there)
		z.goal = here
		z.begin(Zombie.SPIT, 1.15)
		Sfx.at("groan_fast", z.position, -2.0, 0.8)
		return
	if z.kind == Foes.BLOATER and flat < 1.9 and absf(dy) < 1.6:
		_kill(z, 0, Zombie.SPLODE, Vector3.UP, 1.0, Foes.BODY)
		return
	if z.kind == Foes.BOSS and z.cool <= 0.0 and flat < 5.2 and absf(dy) < 3.0:
		_face(z, there)
		z.begin(Zombie.SLAM, 1.7)
		Sfx.at("boss_roar", z.position, 3.0)
		return
	for t: Piece in _posts:
		if is_instance_valid(t) and t.position.distance_to(z.position) < 1.5 and z.cool <= 0.0:
			_face(z, Vector2(t.position.x, t.position.z))
			z.block = t
			_hit_wall(z)
			return

	var n := z.node
	if n < 0:
		z.goal = there
		return
	if absf(dy) < 1.7 and flat < 14.0 and nav.clear_line(here, there, n):
		z.goal = there
		z.climbs = false
		return

	# follow the field a few cells ahead so the path does not look like a chessboard
	var spot := there
	var cur := n
	for k in 4:
		var r := _downhill(cur)
		if r[0] < 0:
			break
		if r[1] != 5:
			if k == 0:
				var q := nav.between(cur, r[2])
				if r[1] & BuildNav.DROP:
					z.hops_off = true
					spot = nav.xz(r[0])
				elif q and q.blocks_path() and not (q.kind == "door" and q.open and q.planks == 0):
					z.block = q
					spot = here.lerp(nav.xz(cur), 0.5)
					_at_barrier(z, q, r[0])
				else:
					spot = nav.xz(r[0])
			break
		cur = r[0]
		var w := nav.xz(cur)
		if k > 0 and not nav.clear_line(here, w, n):
			break
		spot = w
	var lost := flow.at(n) >= Flow.FAR
	if cur == n and z.block == null and not z.hops_off:
		if _sap.has(n) and is_instance_valid(_sap[n]):
			# they are up there and this is what holds them up
			z.block = _sap[n]
			_face(z, Vector2(z.block.position.x, z.block.position.z))
			spot = here
			if z.cool <= 0.0:
				_hit_wall(z)
		elif lost or flow.at(n) < 12:
			spot = _no_way(z, best, flat, dy)
	# no route at all for a while: over hill and cliff, straight at them
	z.lost_for = z.lost_for + z.think if lost else 0.0
	z.climbs = z.lost_for > 2.0
	z.goal = spot


## As close as it gets and still not there: smash what they stand on, or jump at them.
func _no_way(z: Zombie, prey: Player, flat: float, dy: float) -> Vector2:
	var there := Vector2(prey.position.x, prey.position.z)
	var here := Vector2(z.position.x, z.position.z)
	if flat > 4.5 or z.cool > 0.0:
		return there if flat > 1.0 else here
	if dy > 1.9 or dy < -1.5 or not _open_between(z, prey):
		var q := grid.nearest(z.position + Vector3(0, 1.0, 0), 2.3, func(p: Piece) -> bool: return p.blocks_path() or p.type == BuildGrid.FLAT or p.type == BuildGrid.SLOPE)
		if q:
			z.block = q
			_face(z, Vector2(q.position.x, q.position.z))
			_hit_wall(z)
			return here
	if dy > 1.9 and dy < LEAP and not z.crawling and z.kind != Foes.BLOATER and prey.get_meta("perch", false):
		_face(z, there)
		z.prey = prey.id
		z.leaping = true
		z.hop_from = z.position
		z.hop_node = z.node
		z.hop_to = prey.position + Vector3(here.x - there.x, 0, here.y - there.y).limit_length(0.9)
		z.begin(Zombie.VAULT, 0.95 + dy * 0.05)
		_growl(z)
		return here
	return there


## Lowest neighbour in the flow field: [node, cost, direction].
func _downhill(n: int) -> Array:
	var best := [-1, 5, 0]
	if n < Flow.N2 and not nav.mask[n]:
		var d := flow.dist
		var low := d[n]
		var bits := nav.paths[n]
		for k in 8:
			if bits >> k & 1:
				var m := n + BuildNav.DX[k] + BuildNav.DZ[k] * Flow.N
				if d[m] + (1 if k > 3 else 0) < low:
					low = d[m] + (1 if k > 3 else 0)
					best = [m, 5, k]
		return best
	var low := flow.at(n) + 1
	for k in 4:
		var s := nav.hop(n, k)
		if s < 0:
			continue
		var v := flow.at(s >> 10) + (s & 511)
		if v < low:
			low = v
			best = [s >> 10, s & 1023, k]
	for k in range(4, 8):
		var m := nav.diagonal(n, k)
		if m >= 0 and flow.at(m) + 7 < low:
			low = flow.at(m) + 7
			best = [m, 5, k]
	return best


## Nothing solid between a zombie's chest and a survivor within arm's reach?
func _open_between(z: Zombie, p: Player) -> bool:
	var a := Vector2(z.position.x, z.position.z)
	var b := Vector2(p.position.x, p.position.z)
	if absf(p.position.y - z.position.y) < 0.9 and nav.clear_line(a, b, z.node):
		return true
	var q := PhysicsRayQueryParameters3D.create(z.position + Vector3(0, 1.15, 0), p.position + Vector3(0, 0.9, 0), 3)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _sees(z: Zombie, p: Player) -> bool:
	var q := PhysicsRayQueryParameters3D.create(z.position + Vector3(0, 1.6, 0), p.position + Vector3(0, 1.2, 0), 3)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _at_barrier(z: Zombie, q: Piece, beyond: int) -> void:
	_face(z, Vector2(q.position.x, q.position.z) if q.kind != "wall" and q.kind != "fence" else nav.xz(beyond))
	if q.vaultable() and z.kind != Foes.BOSS and (q.tier == Parts.METAL or not z.crawling and z.kind != Foes.BRUTE):
		for o in zombies:
			if o != z and o.act == Zombie.VAULT and o.hop_to.distance_to(z.position) < 2.5:
				return             # one at a time through the window
		var w := nav.xz(beyond)
		z.leaping = false
		z.hop_from = z.position
		z.hop_to = Vector3(w.x, nav.stand_y(beyond, w.x, w.y), w.y)
		z.hop_node = beyond
		z.begin(Zombie.VAULT, 0.8 if z.kind != Foes.RUNNER else 0.55)
		Sfx.at("thump_wood", z.position, -8.0, 1.1)
		return
	if z.cool <= 0.0:
		_hit_wall(z)


func _hit_wall(z: Zombie) -> void:
	z.prey = 0
	z.begin(Zombie.ATTACK, float(z.info.rate) * 0.8)


func _land_blow(z: Zombie) -> void:
	if z.prey > 0:
		var p := game.player(z.prey)
		if p == null or p.downed:
			return
		var flat := Vector2(p.position.x - z.position.x, p.position.z - z.position.z).length()
		var dmg := float(z.info.damage) * (1.0 + minf(health_wave * 0.025, 0.8))
		if z.lost & 0b1100 == 0b1100:
			dmg *= 0.5
		if flat < float(z.info.reach) + 0.55 and absf(p.position.y - z.position.y) < 2.4:
			game.hurt(p.id, dmg, z.position, 7.0 if z.kind in [Foes.BRUTE, Foes.BOSS] else 2.5)
	elif z.block and is_instance_valid(z.block):
		var at := z.block.centre()
		var mat: String = "wood" if z.block.planks > 0 else Parts.TIERS[z.block.tier]
		grid.damage(z.block, float(z.info.smash) * (1.0 + minf(health_wave * 0.03, 1.0)) * (0.5 if z.lost & 0b1100 == 0b1100 else 1.0))
		_thump.rpc(at, mat)


@rpc("authority", "call_local", "unreliable", 1)
func _thump(at: Vector3, mat: String) -> void:
	Sfx.at("thump_" + mat, at, -3.0, 1.0, 60)
	if not multiplayer.is_server():
		var p := grid.nearest(at, 0.6, func(_q: Piece) -> bool: return true)
		if p:
			grid.rattle(p, 0.8)


func _face(z: Zombie, to: Vector2) -> void:
	z.yaw = atan2(-(to.x - z.position.x), -(to.y - z.position.z))


func _relocate(z: Zombie) -> void:
	var at := _pick_spot(z.kind)
	if at == Vector3.INF:
		return
	_moved.rpc(z.id, at)


@rpc("authority", "call_local", "reliable", 1)
func _moved(id: int, at: Vector3) -> void:
	var z: Zombie = by_id.get(id)
	if z:
		z.stuck = 0
		z.detour_t = 0.0
		if Fx.current:
			Fx.current.dirt(z.position)
		z.position = at
		z.net_from = at
		z.net_to = at
		z.node = -1
		z.fall = 0.0
		z.lost_for = 0.0
		z.climbs = false
		z.vel = Vector2.ZERO
		z.begin(Zombie.RISE, 1.5)
		if Fx.current:
			Fx.current.dirt(at)


# ----------------------------------------------------------------------------- walking
func _walk(z: Zombie, dt: float) -> void:
	var p := Vector2(z.position.x, z.position.z)
	var want := Vector2.ZERO
	var to := z.goal - p
	if z.detour_t > 0.0:
		z.detour_t -= dt
		to = z.detour - p
	var far := to.length()
	if z.act == Zombie.WALK and far > 0.12 and z.block == null:
		var s := z.pace_want
		if z.crawling:
			s = 0.75 + 0.25 * minf(z.pace_want, 3.0) * 0.5
		if z.stagger > 0.0:
			s *= 0.25
		s *= 1.0 - z.get_meta("slow", 0.0)
		if z.climbs:
			s *= 0.65
		if z.position.y < -0.35:
			s *= 0.7
		want = to / far * s * minf(far * 3.0, 1.0)
		z.idle_for += dt
		if z.idle_for > 3.0:
			if p.distance_to(z.last_spot) < 0.7:
				_unstick(z)
			else:
				z.stuck = 0
			z.last_spot = p
			z.idle_for = 0.0
	z.vel = z.vel.lerp(want, 1.0 - exp(-7.0 * dt))
	if z.vel.length_squared() > 0.05 and z.act == Zombie.WALK:
		z.yaw = lerp_angle(z.yaw, atan2(-z.vel.x, -z.vel.y), 1.0 - exp(-10.0 * dt))
	var n := p + (z.vel + z.push) * dt
	z.push *= exp(-8.0 * dt)
	_advance(z, n, dt)


## Not getting anywhere: step aside and come at it from another angle. If that keeps failing, dig in and
## come up somewhere else, so a wave can always be finished.
func _unstick(z: Zombie) -> void:
	var here := Vector2(z.position.x, z.position.z)
	var near := INF
	for p in game.living():
		near = minf(near, p.position.distance_to(z.position))
	if near > 6.0:
		z.stuck += 1
		if z.kind != Foes.BOSS and (z.stuck > 3 or _rng.randf() < 0.4 and not _on_screen(z.position)):
			_relocate(z)
			return
		for i in 8:
			var a := _rng.randf() * TAU
			var q := here + Vector2(cos(a), sin(a)) * _rng.randf_range(1.2, 2.6)
			if nav.clear_line(here, q, z.node):
				z.detour = q
				z.detour_t = 0.9
				return
	z.push += Vector2(_rng.randf_range(-3, 3), _rng.randf_range(-3, 3))


func _on_screen(p: Vector3) -> bool:
	for q in game.living():
		if q.position.distance_squared_to(p) < 900.0:
			return true
	return false


## Moves to a point while keeping clear of blocked cell edges and tree trunks.
func _advance(z: Zombie, to: Vector2, dt: float) -> void:
	var n := z.node
	if n < 0 or n >= Flow.N2 and not nav.part.has(n):
		n = nav.node_at(z.position.x, z.position.z, z.position.y)
		z.node = n
		if n < 0:
			return
	var c := IslandData.cell(to.x, to.y)
	var t: Variant = _trunks.get(c)
	if t != null and n < Flow.N2:
		var arr: PackedFloat32Array = t
		for i in range(0, arr.size(), 3):
			var o := to - Vector2(arr[i], arr[i + 1])
			var r := arr[i + 2] + float(z.info.radius) * 0.8
			var l := o.length()
			if l < r and l > 0.001:
				# slide round the trunk instead of bumping into it
				var side := Vector2(-o.y, o.x) / l
				if side.dot(z.vel) < 0.0:
					side = -side
				to += o / l * (r - l) + side * (r - l) * 0.8
	if n < Flow.N2 and not nav.mask[n] and (z.climbs or not nav.walkable(n)):
		# somewhere no path leads: just follow the ground
		z.node = nav.node_at(to.x, to.y, z.position.y)
		if z.node >= 0:
			_settle_height(z, to, nav.stand_y(z.node, to.x, to.y), dt)
		return
	var margin := 0.5 - minf(float(z.info.radius), 0.42)
	var flung := z.stagger > 0.0 and z.push.length() > 2.0
	for pass_n in 2:
		var w := nav.xz(n)
		var off := to.x - w.x if pass_n == 0 else to.y - w.y
		if absf(off) <= margin:
			continue
		var d := (0 if off > 0.0 else 2) if pass_n == 0 else (1 if off > 0.0 else 3)
		var s := nav.hop(n, d, true)
		var shut := s < 0
		if s >= 0 and s & BuildNav.DROP:
			shut = not (z.hops_off or flung)        # nobody falls off by accident, but a good whack helps
		elif s >= 0 and s & 1023 > 5:
			var q := nav.between(n, d)
			shut = q != null and q.blocks_path() and not (q.kind == "door" and q.open and q.planks == 0)
		if shut:
			off = margin * signf(off)
			if pass_n == 0:
				to.x = w.x + off
			else:
				to.y = w.y + off
		elif absf(off) > 0.5:
			n = s >> 10
	z.node = n
	_settle_height(z, to, nav.stand_y(n, to.x, to.y), dt)


## Keeps feet on the floor, or lets a zombie fall to it.
func _settle_height(z: Zombie, to: Vector2, floor_y: float, dt: float) -> void:
	var y := z.position.y
	if y > floor_y + 0.8 or z.fall > 0.0 and y > floor_y:
		z.fall += 19.0 * dt
		y -= z.fall * dt
		if y <= floor_y:
			y = floor_y
			_landed(z, z.fall * z.fall / 38.0)
			z.fall = 0.0
	else:
		z.fall = 0.0
		y = lerpf(y, floor_y, 1.0 - exp(-24.0 * dt))
	z.position = Vector3(to.x, y, to.y)


## Host: a zombie came down hard. From high up the legs do not survive it.
func _landed(z: Zombie, drop: float) -> void:
	if drop < 1.6:
		return
	z.stagger = 0.45
	_thud.rpc(z.position)
	if drop > 5.0 and z.kind != Foes.BOSS and z.kind != Foes.BRUTE and not z.crawling and _rng.randf() < 0.5:
		_limb.rpc(z.id, Foes.LEG_L + _rng.randi() % 2, Vector3.DOWN)
	if drop > 3.5 and z.kind != Foes.BOSS:
		z.hp -= z.max_hp * minf((drop - 3.5) * 0.06, 0.8)
		if z.hp <= 0.0:
			_kill(z, z.last_hit_by, Zombie.SPLODE, Vector3.UP, 0.8, Foes.BODY)


@rpc("authority", "call_local", "unreliable", 1)
func _thud(at: Vector3) -> void:
	Sfx.at("splat", at, -9.0, 0.8)
	if Fx.current:
		Fx.current.dirt(at, 0.7)


func _separate() -> void:
	var n := zombies.size()
	for i in n:
		var a := zombies[i]
		if a.act == Zombie.VAULT or a.act == Zombie.RISE:
			continue
		var ap := a.position
		var ar: float = a.info.radius
		for j in range(i + 1, n):
			var b := zombies[j]
			var dx := ap.x - b.position.x
			if dx > 1.7 or dx < -1.7:
				continue
			var dz := ap.z - b.position.z
			if dz > 1.7 or dz < -1.7 or absf(ap.y - b.position.y) > 1.5:
				continue
			var r: float = ar + b.info.radius
			var l := dx * dx + dz * dz
			if l < r * r:
				l = maxf(sqrt(l), 0.02)
				var k := (r - l) / l * 5.0
				var heavy: float = b.info.radius / r
				a.push += Vector2(dx, dz) * k * heavy
				if b.act != Zombie.VAULT:
					b.push -= Vector2(dx, dz) * k * (1.0 - heavy)
		for p in game.living():
			var o := Vector2(ap.x - p.position.x, ap.z - p.position.z)
			var r := ar + 0.34
			var l := o.length()
			if l < r and l > 0.01 and absf(ap.y - p.position.y) < 1.6:
				a.push += o / l * (r - l) * 9.0
		a.push = a.push.limit_length(4.5)


# ------------------------------------------------------------------------------- traps
var _posts: Array[Piece] = []      ## turrets and vending machines, refreshed by _traps


func _traps() -> void:
	_posts.clear()
	var list: Array[Piece] = []
	for p: Piece in grid.pieces.values():
		if p.kind == "turret" or p.kind == "vendor":
			_posts.append(p)
		elif p.kind == "spikes" or p.kind == "wire" or p.kind == "mine":
			list.append(p)
	for z in zombies:
		z.set_meta("slow", 0.0)
	if list.is_empty():
		return
	for z: Zombie in zombies.duplicate():
		if not z.alive() or z.act == Zombie.RISE:
			continue
		var at := z.position
		for p in list:
			if not is_instance_valid(p) or p.is_queued_for_deletion() or absf(p.position.x - at.x) > 2.4 or absf(p.position.z - at.z) > 2.4 or absf(p.position.y - at.y) > 1.2:
				continue
			var o := p.global_transform.affine_inverse() * z.position
			var rad: float = z.info.radius
			match p.kind:
				"spikes":
					if absf(o.x) < 0.75 + rad * 0.6 and absf(o.z) < 0.75 + rad * 0.6:
						z.set_meta("slow", maxf(z.get_meta("slow"), 0.5))
						_wound(z, 11.0 * (1.0 + health_wave * 0.12))
						grid.damage(p, 1.6)
				"wire":
					if absf(o.x) < 1.6 and absf(o.z) < 0.6 + rad * 0.5:
						z.set_meta("slow", maxf(z.get_meta("slow"), 0.68))
						_wound(z, 3.5 * (1.0 + health_wave * 0.12))
						grid.damage(p, 0.8)
				"mine":
					if Vector2(o.x, o.z).length() < 0.85 + rad * 0.5:
						var boom := p.position
						grid._removed.rpc(p.id, false)
						blast(boom, 4.6, 460.0 * (1.0 + health_wave * 0.08), game.owner_id, false)
		if z.hp <= 0.0 and z.alive():
			_kill(z, 0, Zombie.FALL_FRONT, Vector3.UP, 0.3, Foes.BODY)


## Trap damage: hurts without crediting anyone in particular.
func _wound(z: Zombie, amount: float) -> void:
	z.hp -= amount
	if _rng.randf() < 0.35:
		_nick.rpc(z.id)


@rpc("authority", "call_local", "unreliable", 1)
func _nick(id: int) -> void:
	var z: Zombie = by_id.get(id)
	if z and Fx.current:
		z.flash = 0.6
		Fx.current.blood(z.position + Vector3(0, 0.35, 0), Vector3.UP, 0.35)
		smack(z, z.position)


## Turrets pick targets on every peer so the show is lag-free; only the host deals damage.
func _turrets(dt: float) -> void:
	for id: int in grid.pieces:
		var t: Piece = grid.pieces[id]
		if t.kind != "turret" or t.head == null:
			continue
		t.cooldown -= dt
		var from := t.position + Vector3(0, 1.35, 0)
		var foe: Zombie = by_id.get(t.target_id)
		if foe == null or not foe.alive() or foe.position.distance_squared_to(from) > 280.0 or t.cooldown < -0.6:
			foe = null
			var bd := 256.0
			for z in zombies:
				var d := z.position.distance_squared_to(from)
				if d < bd and z.act != Zombie.RISE:
					var q := PhysicsRayQueryParameters3D.create(from, z.middle(), 3, [t.get_rid()])
					if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
						bd = d
						foe = z
			t.target_id = foe.id if foe else -1
			t.cooldown = maxf(t.cooldown, -0.3)
		if foe == null:
			t.head.rotation.y += dt * 0.5
			continue
		var aim := foe.middle() - from
		var yaw := atan2(-aim.x, -aim.z) - t.rotation.y
		t.head.rotation.y = lerp_angle(t.head.rotation.y, yaw, 1.0 - exp(-14.0 * dt))
		if t.cooldown <= 0.0 and absf(angle_difference(t.head.rotation.y, yaw)) < 0.2:
			t.cooldown = 0.13
			var dir := aim.normalized()
			if Fx.current:
				Fx.current.muzzle(from + dir * 0.75, 0.28, Color(1.0, 0.8, 0.35), false)
				Fx.current.tracer(from + dir * 0.7, foe.middle(), Color(1.0, 0.9, 0.5), 0.035)
				Fx.current.blood(foe.middle(), dir, 0.25)
			smack(foe, foe.middle())
			Sfx.at("turret", from, -9.0, 1.0, 40)
			if multiplayer.is_server():
				damage(foe, Foes.BODY, 13.0 * (1.0 + health_wave * 0.09), dir, 0, game.owner_id)


# ------------------------------------------------------------------------------ damage
## Sent by whoever pulled the trigger. how: 0 bullet, 1 melee, 2 fire, 3 zap
@rpc("any_peer", "call_local", "reliable", 1)
func hit(ids: PackedInt32Array, parts: PackedByteArray, dmg: PackedFloat32Array, dir: Vector3, how: int) -> void:
	if not multiplayer.is_server() or ids.size() != parts.size() or ids.size() != dmg.size() or ids.size() > 64:
		return
	var by := multiplayer.get_remote_sender_id()
	if by == 0:
		by = 1
	for i in ids.size():
		var z: Zombie = by_id.get(ids[i])
		if z and z.alive():
			damage(z, clampi(parts[i], 0, 5), clampf(dmg[i], 0.0, 20000.0), dir.normalized(), how, by)


func damage(z: Zombie, part: int, amount: float, dir: Vector3, how: int, by: int) -> void:
	if not z.alive():
		return
	z.last_hit_by = by
	if not z.has_part(part):
		part = Foes.BODY
	if game.insta_kill > 0.0 and z.kind != Foes.BOSS:
		amount = z.max_hp * 2.0
	if z.act == Zombie.RISE:
		amount *= 0.75
	var real := amount * float(Foes.PART_DAMAGE[part])
	if how == 2:
		real = amount
		z.burn = 3.0
		z.burn_by = by
	z.hp -= real
	if real > z.max_hp * 0.16 and z.kind != Foes.BOSS:
		z.stagger = maxf(z.stagger, 0.35)
	if how == 1 and z.kind != Foes.BOSS:
		z.push += Vector2(dir.x, dir.z) * (6.5 if z.kind != Foes.BRUTE else 1.5)
		z.stagger = 0.6
	var limb := part >= Foes.ARM_L
	if limb and how != 2 and z.kind != Foes.BOSS:
		z.limb_hp[part] -= amount
		if z.limb_hp[part] <= 0.0:
			_limb.rpc(z.id, part, dir)
			game.award(by, 15, "leg" if part >= Foes.LEG_L else "arm")
			if part >= Foes.LEG_L:
				z.block = null
				z.stagger = 0.5
	if z.hp <= 0.0:
		var style := Zombie.FALL_BACK if dir.dot(Vector3(-sin(z.yaw), 0, -cos(z.yaw))) < 0.0 else Zombie.FALL_FRONT
		if part == Foes.HEAD:
			style = Zombie.HEADLESS if _rng.randf() < 0.4 and z.kind != Foes.BOSS else Zombie.FALL_BACK
		if how == 1 and z.kind != Foes.BRUTE:
			style = Zombie.BLAST
		_kill(z, by, style, dir, 0.4 if how == 1 else 1.0, part)


func _kill(z: Zombie, by: int, how: int, dir: Vector3, force: float, part: int) -> void:
	if not z.alive():
		return
	z.hp = 0.0
	var pos := z.position
	_killed.rpc(z.id, how, dir, force, part, by)
	game.on_kill(z, by, part, how)
	if z.kind == Foes.BLOATER:
		_gas.rpc(pos)
		_gas_burst.call_deferred(pos, by)


func _gas_burst(pos: Vector3, by: int) -> void:
	for p in game.living():
		var d := p.position.distance_to(pos)
		if d < 4.0:
			game.hurt(p.id, lerpf(38.0, 10.0, d / 4.0), pos, 5.0)
	for q: Piece in grid.pieces.values().duplicate():
		if is_instance_valid(q) and q.centre().distance_to(pos) < 3.6:
			grid.damage(q, 140.0)
	for z in zombies.duplicate():
		if z.alive() and z.position.distance_to(pos) < 3.6:
			damage(z, Foes.BODY, 150.0, (z.position - pos).normalized(), 0, by)


@rpc("authority", "call_local", "reliable", 1)
func _gas(pos: Vector3) -> void:
	if Fx.current == null:
		return
	var g := Color(0.55, 0.92, 0.25)
	Fx.current.puff(pos + Vector3(0, 0.9, 0), 16, 2.2, g)
	Fx.current.splat(pos, 2.0, g.darkened(0.2), 14.0)
	Fx.current.word(pos + Vector3(0, 1.8, 0), "PFFFT!", g.lightened(0.3), 1.3)
	Fx.current.light(pos + Vector3.UP, g, 2.5, 8.0, 0.3)
	Fx.current.shook.emit(pos, 0.35)
	Sfx.at("burst", pos, 1.0)


@rpc("authority", "call_local", "reliable", 1)
func _limb(id: int, part: int, dir: Vector3) -> void:
	var z: Zombie = by_id.get(id)
	if z:
		var at := z.middle()
		z.sever(part, dir)
		Sfx.at("limb", at, -1.0)
		if Fx.current:
			Fx.current.word(at + Vector3(0, 1.0, 0), "leg" if part >= Foes.LEG_L else "arm", Color(1.0, 0.65, 0.25), 0.9)


@rpc("authority", "call_local", "reliable", 1)
func _killed(id: int, how: int, dir: Vector3, force: float, part: int, by: int) -> void:
	var z: Zombie = by_id.get(id)
	if z == null:
		return
	by_id.erase(id)
	zombies.erase(z)
	corpses.append(z)
	var top := z.head_at()
	if part == Foes.HEAD:
		z.sever(Foes.HEAD, dir, 1.2)
		Sfx.at("headshot", top, 1.0)
		if Fx.current:
			Fx.current.word(top + Vector3(0, 0.6, 0), "head", Color(1.0, 0.9, 0.2), 1.15)
	else:
		Sfx.at("zombie_die", z.position, -2.0, _voice(z), 60)
	if how == Zombie.SPLODE:
		for p in [Foes.HEAD, Foes.ARM_L, Foes.ARM_R, Foes.LEG_L, Foes.LEG_R]:
			z.sever(p, (dir + Vector3(_rng.randf_range(-1, 1), 0.4, _rng.randf_range(-1, 1))).normalized(), 1.3)
		if Fx.current:
			Fx.current.gush(z.middle(), 1.6)
		Sfx.at("splat", z.position, 0.0)
	elif Fx.current:
		Fx.current.blood(z.middle(), dir, 1.4)
	z.die(how, dir, force)
	if z == boss:
		boss = null
		if Fx.current:
			Fx.current.explosion(z.position + Vector3(0, 1.5, 0), 6.0, Color(1.0, 0.8, 0.2))
	game.saw_kill(by, part == Foes.HEAD, z)


## Host: explosion that hurts zombies, and players if asked.
func blast(at: Vector3, radius: float, amount: float, by: int, hurts_players := true) -> void:
	_boomed.rpc(at, radius)
	for z in zombies.duplicate():
		if not z.alive():
			continue
		var d := maxf(z.middle().distance_to(at) - float(z.info.radius), 0.0)
		if d > radius:
			continue
		var k := 1.0 - 0.65 * d / radius
		var dir: Vector3 = (z.middle() - at).normalized()
		z.last_hit_by = by
		var a := amount * k
		if game.insta_kill > 0.0 and z.kind != Foes.BOSS:
			a = z.max_hp * 2.0
		z.hp -= a
		if z.hp <= 0.0:
			_kill(z, by, Zombie.SPLODE if k > 0.72 and z.kind != Foes.BRUTE and z.kind != Foes.BOSS else Zombie.BLAST, dir, k, Foes.BODY)
		else:
			z.push += Vector2(dir.x, dir.z) * 7.0 * k
			z.stagger = 0.7
			if z.kind != Foes.BOSS and _rng.randf() < 0.5 * k:
				_limb.rpc(z.id, Foes.LEG_L + _rng.randi() % 2, dir)
	if hurts_players:
		for p in game.living():
			var d := p.position.distance_to(at)
			if d < radius:
				game.hurt(p.id, 42.0 * (1.0 - 0.7 * d / radius), at, 8.0)
	game.chain_drums(at, radius, by)


@rpc("authority", "call_local", "reliable", 1)
func _boomed(at: Vector3, radius: float) -> void:
	if Fx.current:
		Fx.current.explosion(at, radius)
	for z in zombies:
		if z.position.distance_to(at) < radius * 1.3:
			smack(z, z.position, 1)


@rpc("authority", "call_local", "reliable", 1)
func _slammed(at: Vector3) -> void:
	if Fx.current:
		Fx.current.dirt(at, 2.8)
		Fx.current.puff(at + Vector3(0, 0.3, 0), 14, 2.4, Color(0.85, 0.78, 0.66))
		Fx.current._flashes.put(Transform3D(Basis.from_scale(Vector3.ONE * 6.0), at + Vector3(0, 0.6, 0)), Color(1.0, 0.8, 0.5), Color(Fx.current.now, 0.35, 0.0, 1.0), Fx.current.now)
		Fx.current.word(at + Vector3(0, 2.6, 0), "STOMP!", Color(1.0, 0.45, 0.25), 1.8)
		Fx.current.shook.emit(at, 1.1)
	Sfx.at("slam", at, 4.0)


# -------------------------------------------------------------------------------- spit
@rpc("authority", "call_local", "reliable", 1)
func _spat(from: Vector3, v: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _glob_mesh
	m.material_override = _glob_mat
	m.position = from
	add_child(m)
	_globs.append({node = m, v = v, age = 0.0})
	Sfx.at("spit", from, 0.0)


func _fly_globs(dt: float) -> void:
	for i in range(_globs.size() - 1, -1, -1):
		var g := _globs[i]
		var n: MeshInstance3D = g.node
		g.age += dt
		g.v.y -= GLOB_G * dt
		var next: Vector3 = n.position + g.v * dt
		n.scale = Vector3.ONE * (1.0 + 0.2 * sin(g.age * 22.0))
		if Fx.current and Engine.get_process_frames() % 3 == 0:
			Fx.current.puff(n.position, 1, 0.22, Color(0.55, 0.95, 0.2))
		var q := PhysicsRayQueryParameters3D.create(n.position, next, 3)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var ground := Island.data.height(next.x, next.z)
		if hit or next.y < ground or g.age > 4.0:
			var at: Vector3 = hit.position if hit else Vector3(next.x, ground, next.z)
			if Fx.current:
				Fx.current.splat(at + Vector3(0, 0.2, 0), 1.2, Color(0.50, 0.88, 0.14), 6.0)
				Fx.current.puff(at + Vector3(0, 0.2, 0), 5, 0.7, Color(0.6, 0.95, 0.3))
			Sfx.at("squish", at, -2.0)
			_puddles.append({at = at, left = 5.0, tick = 0.0})
			if multiplayer.is_server():
				for p in game.living():
					if p.position.distance_to(at) < 1.7:
						game.hurt(p.id, 17.0, at, 1.5)
			n.queue_free()
			_globs.remove_at(i)
		else:
			n.position = next
	for i in range(_puddles.size() - 1, -1, -1):
		var u := _puddles[i]
		u.left -= dt
		u.tick -= dt
		if u.tick <= 0.0 and multiplayer.is_server():
			u.tick = 0.5
			for p in game.living():
				if p.position.distance_to(u.at) < 1.25:
					game.hurt(p.id, 4.0, u.at, 0.0)
		if u.left <= 0.0:
			_puddles.remove_at(i)


# --------------------------------------------------------------------------- snapshots
func _send_snapshot() -> void:
	if zombies.is_empty():
		return      # an empty byte array would arrive as "no argument"
	var b := PackedByteArray()
	b.resize(zombies.size() * 10)
	var o := 0
	for z in zombies:
		b.encode_u16(o, z.id)
		b.encode_s16(o + 2, clampi(int(z.position.x * 100.0), -32000, 32000))
		b.encode_s16(o + 4, clampi(int(z.position.y * 100.0), -32000, 32000))
		b.encode_s16(o + 6, clampi(int(z.position.z * 100.0), -32000, 32000))
		b.encode_u8(o + 8, int(fposmod(z.yaw, TAU) / TAU * 255.0))
		b.encode_u8(o + 9, z.act | (8 if z.burn > 0.0 else 0))
		o += 10
	_snapshot.rpc(b)


@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _snapshot(b: PackedByteArray) -> void:
	for o in range(0, b.size() - 9, 10):
		var z: Zombie = by_id.get(b.decode_u16(o))
		if z == null or not z.alive():
			continue
		z.net_from = z.position
		z.net_to = Vector3(b.decode_s16(o + 2), b.decode_s16(o + 4), b.decode_s16(o + 6)) / 100.0
		if z.net_from.distance_squared_to(z.net_to) > 36.0:
			z.net_from = z.net_to
		z.net_t = 0.0
		z.yaw = b.decode_u8(o + 8) / 255.0 * TAU
		var f := b.decode_u8(o + 9)
		z.burn = 1.0 if f & 8 else 0.0
		var a := f & 7
		if a != z.act and a != Zombie.DEAD:
			z.begin(a, {Zombie.RISE: z.act_len, Zombie.ATTACK: float(z.info.rate) * 0.8, Zombie.SPIT: 1.15, Zombie.SLAM: 1.7, Zombie.VAULT: 0.8 if z.kind != Foes.RUNNER else 0.55}.get(a, 1.0))
			if a == Zombie.ATTACK:
				_growl(z)
			elif a == Zombie.SLAM:
				Sfx.at("boss_roar", z.position, 3.0)
			elif a == Zombie.VAULT:
				Sfx.at("thump_wood", z.position, -8.0, 1.1)
			elif a == Zombie.SPIT:
				Sfx.at("groan_fast", z.position, -2.0, 0.8)


func _mirror(dt: float) -> void:
	for z in zombies:
		z.act_t += dt
		if z.net_t < 1.25:
			z.net_t += dt / (SNAP * 1.12)
			z.position = z.net_from.lerp(z.net_to, minf(z.net_t, 1.25))


# ------------------------------------------------------------------------------ voices
func _voice(z: Zombie) -> float:
	var base: float = [1.0, 1.22, 0.72, 0.84, 1.1, 0.58][z.kind]
	return base * (0.94 + fmod(z.seed_f, 1.0) * 0.14)


func _growl(z: Zombie) -> void:
	z.hush = Time.get_ticks_msec() + 700
	Sfx.at("zombie_attack", z.position, 0.0, _voice(z), 90)


## Something landed on a zombie: the smack of it, and a yelp unless it made one just now.
## how: 0 bullet or spike, 1 bat or blast (those bring their own noise), 2 fire, 3 zap
func smack(z: Zombie, at: Vector3, how := 0) -> void:
	if how == 0:
		Sfx.at("flesh", at, -3.0, 1.0, 45)
	elif how > 1:
		Sfx.at("sizzle", at, -5.0, 1.0 if how == 2 else 1.25, 90)
	var t := Time.get_ticks_msec()
	if t > z.hush and z.alive():
		z.hush = t + _rng.randi_range(450, 1100)
		Sfx.at("zombie_hurt", z.position, -2.0, _voice(z), 110)


func _voices(dt: float, eye: Vector3) -> void:
	for z in zombies:
		if z.burn > 0.0 and _rng.randf() < dt * 14.0:
			if Fx.current:
				Fx.current.flame(z.position + Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(0.4, 1.4), _rng.randf_range(-0.3, 0.3)), Vector3(0, 1.6, 0))
			smack(z, z.position, 2)
		var f := int(z.gait / PI)
		if f != z.foot:
			z.foot = f
			if z.act != Zombie.WALK or z.pace < 0.2:
				continue
			if z.kind == Foes.BRUTE or z.kind == Foes.BOSS:
				var big := z.kind == Foes.BOSS
				Sfx.at("stomp", z.position, 0.0 if big else -7.0, 0.8 if big else 1.1, 60)
				if big and Fx.current:
					Fx.current.shook.emit(z.position, 0.14)
			elif z.position.distance_squared_to(eye) < 200.0:
				Sfx.at("shuffle", z.position, -5.0, 1.0 if z.kind != Foes.RUNNER else 1.4, 95)
	_groan -= dt
	if _groan > 0.0 or zombies.is_empty():
		return
	_groan = _rng.randf_range(0.35, 1.0) / clampf(zombies.size() / 10.0, 0.5, 1.6)
	var z := zombies[_rng.randi() % zombies.size()]
	if z.position.distance_squared_to(eye) < 1600.0 and z.act == Zombie.WALK:
		Sfx.at("groan" if z.kind != Foes.RUNNER else "groan_fast", z.position, -4.0, _voice(z), 200)
