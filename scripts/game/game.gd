# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Game
extends Node3D
## The rules: days to gather and build, nights to survive, points for every zombie.
## The host keeps score and runs the clock; everyone else is told what happened.

enum {WAIT, PREP, NIGHT, DAWN, OVER}

const DAY_SECS := 600.0         ## ten minutes of daylight, then they come
const SNOOZE := 300.0           ## what a Snooze Button adds
const DUSK := 45.0              ## the sky turns this long before sundown
const DAWN_SECS := 8.0
const START_POINTS := 400
const STUFF := ["wood", "stone", "metal"]
const GOODS := ["points", "wood", "stone", "metal"]      ## counted by the pile, everything else piece by piece
const DEAL := 4                 ## different things on one side of a trade
const START_WOOD := 20
const FALL := 15.0              ## how a thrown Boom Fruit drops
const OFFER_SECS := 25.0
const GOODIES := {
	"fruit": {title = "Boom Fruit", blurb = "Pull stem. Throw. Do not eat.", cost = 250},
	"burger": {title = "Brain Burger", blurb = "+25 max health, up to 200.", cost = 800},
	"duck": {title = "Rubber Duck", blurb = "Quacks you back to life. Once.", cost = 2500},
	"max": {title = "Max Ammo", blurb = "Fills every gun you own.", cost = 1500},
	"andy": {title = "Handy Andy", blurb = "Repairs, rebuilds and boards up the whole base.", cost = 700},
	"clock": {title = "Snooze Button", blurb = "Hold it and click: five more minutes of daylight.", cost = 1000},
	"wood": {title = "Wood", blurb = "Chopped, dried, slightly chewed.", cost = 150, n = 50, sell = 75},
	"stone": {title = "Stone", blurb = "Heavy. No returns.", cost = 250, n = 50, sell = 125},
	"metal": {title = "Metal", blurb = "Zombies hate this stuff.", cost = 400, n = 25, sell = 200},
}
const WHY := ["kill", "head", "arm", "leg", "plank", "wave", "coin", "loot", "skip", "help", "nuke", "bat", "refund", "wood", "stone", "metal", "sale", "trade"]
const MARKERS := [Color("#4fc3f7"), Color("#ffb02e"), Color("#7bd55a"), Color("#ff8ac4"), Color("#b98bff"), Color("#ff5a4e")]

var guest := false              ## somebody else is the host. Known from the start, before the connection stands
var grid: BuildGrid
var wilds: Wilds
var horde: Horde
var loot: Loot
var fx: Fx
var hud: Hud
var me: Player
var phase := WAIT
var wave := 0
var left := 0.0                 ## seconds until the phase changes
var foes_left := 0
var foes_total := 1
var stats := {}                 ## peer id -> {points, score, kills, heads, downs, wood, stone, metal}
var items := {}                 ## peer id -> {item: how many}
var kits := {}                  ## peer id -> {gun: [level, clip, spare], tool: [blows left in every used one]}
var offers := {}                ## host: who offers -> {no, to, give, want, left}
var insta_kill := 0.0
var double_up := 0.0
var owner_id := 1
var result := {}

var _players := {}
var _box: Node3D
var _to_spawn := 0
var _spawn_wait := 0.0
var _boss_due := -1
var _night_for := 0.0
var _lull := 0.0
var _dirty := false
var _sync := 0.0
var _count_wait := 0.0
var _gains := {}
var _over_wait := -1.0
var _shells: Array[Dictionary] = []
var _burgers := {}
var _combo := 0
var _combo_t := 0.0
var _rng := RandomNumberGenerator.new()
var _offers_made := 0


func _init() -> void:
	name = "Game"
	_rng.randomize()


func _ready() -> void:
	fx = Fx.new()
	add_child(fx)
	_box = Node3D.new()
	_box.name = "Players"
	add_child(_box)
	grid = BuildGrid.new()
	grid.game = self
	add_child(grid)
	wilds = Wilds.new()
	wilds.game = self
	add_child(wilds)
	horde = Horde.new()
	horde.game = self
	horde.grid = grid
	add_child(horde)
	loot = Loot.new()
	loot.game = self
	add_child(loot)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	Net.peer_ready.connect(_on_peer_ready)
	Net.peer_gone.connect(_on_peer_gone)
	Settings.apply()


func _exit_tree() -> void:
	Sfx.stop_loops()


# ------------------------------------------------------------------------------ people
func everyone() -> Array[Player]:
	var out: Array[Player] = []
	for p: Player in _players.values():
		out.append(p)
	return out


func living() -> Array[Player]:
	var out: Array[Player] = []
	for p: Player in _players.values():
		if p.life == Player.ALIVE:
			out.append(p)
	return out


func player(id: int) -> Player:
	return _players.get(id)


func player_count() -> int:
	return maxi(_players.size(), 1)


## Everyone else who has arrived in this world. Somebody still loading in is not on the list yet.
func friends() -> Array[int]:
	var out: Array[int] = []
	var here := multiplayer.get_peers()
	for id: int in _players:
		if here.has(id):
			out.append(id)
	return out


func points(id: int) -> int:
	return stats[id].points if stats.has(id) else 0


func marker(id: int) -> Color:
	var ids := _players.keys()
	ids.sort()
	return MARKERS[maxi(ids.find(id), 0) % MARKERS.size()]


## May the local survivor be steered right now?
func controls_on() -> bool:
	return phase != OVER and phase != WAIT and hud != null and not hud.busy()


## Everybody starts in the middle of the clearing.
static func start_spot(i: int) -> Vector3:
	var x: float = [0.0, 1.6, -1.6, 3.2, -3.2, 4.8][i % 6]
	return Vector3(x, Island.data.height(x, 90.0) + 0.06, 90.0)


## The same, but next to whatever has been built there since.
func landing(i: int) -> Vector3:
	var space := get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.34
	body.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = Player.MASK
	for ring in 8:
		for k in (1 if ring == 0 else 8):
			var at := start_spot(i) + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * ring * 1.7
			at.y = Island.data.height(at.x, at.z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.9, 0), at - Vector3(0, 0.3, 0), Player.MASK))
			at.y = maxf(at.y, hit.position.y if hit else at.y) + 0.06
			q.transform.origin = at + Vector3(0, 0.87, 0)
			if space.intersect_shape(q, 1).is_empty():
				return at
	return start_spot(i)


func _spawn_player(id: int) -> Player:
	if _players.has(id):
		return _players[id]
	var p := Player.new()
	p.id = id
	p.name = str(id)
	p.game = self
	p.position = start_spot(_players.size())
	p.set_multiplayer_authority(id)
	_players[id] = p
	_box.add_child(p)
	if id == multiplayer.get_unique_id():
		me = p
	if not stats.has(id):
		stats[id] = _blank()
	if not items.has(id):
		items[id] = Parts.STARTER.duplicate()
	return p


static func _blank() -> Dictionary:
	return {points = START_POINTS, score = 0, kills = 0, heads = 0, downs = 0, wood = START_WOOD, stone = 0, metal = 0}


@rpc("authority", "call_local", "reliable", 1)
func _enter(id: int) -> void:
	if phase == WAIT and not multiplayer.is_server():
		return
	_spawn_player(id)
	if id != multiplayer.get_unique_id():
		hud.toast("%s joined the fight" % Net.look_of(id).name)
		Sfx.ui("join", -8.0)


@rpc("authority", "call_local", "reliable", 1)
func _exit(id: int) -> void:
	var p: Player = _players.get(id)
	if p == null:
		return
	hud.toast("%s left" % p.title())
	_players.erase(id)
	stats.erase(id)
	items.erase(id)
	kits.erase(id)
	offers.erase(id)
	for by: int in offers.keys():
		if offers[by].to == id:
			offers.erase(by)
	hud.drop_offer(id)
	p.queue_free()


func _on_peer_ready(id: int) -> void:
	if not multiplayer.is_server():
		return
	var list := []
	for p in everyone():
		list.append([p.id, p.global_position, p.life])
	var late := phase == NIGHT
	stats[id] = _blank()
	stats[id].points += mini(wave * 250, 4000)      # latecomers get pocket money and something to build with
	stats[id].wood = mini(START_WOOD + wave * 20, 300)
	stats[id].stone = mini((wave - 1) * 15, 200)
	items[id] = Parts.STARTER.duplicate()
	_welcome.rpc_id(id, {phase = phase, wave = wave, left = left, stats = stats, items = items, kits = kits, players = list, grid = grid.pack_state(), wilds = wilds.pack_state(), horde = horde.pack_state(), loot = loot.pack_state(), insta = insta_kill, double = double_up, foes = [foes_left, foes_total]})
	_enter.rpc(id)
	if late:
		horde.health_wave = wave


func _on_peer_gone(id: int) -> void:
	if multiplayer.is_server():
		_exit.rpc(id)


## Everything a new arrival needs to see the same world as the rest.
@rpc("authority", "call_remote", "reliable", 1)
func _welcome(s: Dictionary) -> void:
	phase = s.phase
	wave = s.wave
	left = s.left
	stats = s.stats
	items = s.items
	kits = s.kits
	insta_kill = s.insta
	double_up = s.double
	foes_left = s.foes[0]
	foes_total = s.foes[1]
	for e: Array in s.players:
		var p := _spawn_player(e[0])
		p.put(e[1])
		p.life = e[2]
	grid.unpack_state(s.grid)
	wilds.unpack_state(s.wilds)
	horde.health_wave = maxi(wave, 1)
	horde.unpack_state(s.horde)
	loot.unpack_state(s.loot)
	_mood(phase, 1.0)
	hud.welcome()


# -------------------------------------------------------------------------------- flow
## Host: a fresh run, also used for "play again".
func begin() -> void:
	_new_game.rpc()
	_set_phase.rpc(PREP, 1, DAY_SECS)


@rpc("authority", "call_local", "reliable", 1)
func _new_game() -> void:
	horde.clear()
	grid.clear()
	wilds.reset()
	loot.reset()
	for s in _shells:
		s.node.queue_free()
	_shells.clear()
	stats.clear()
	result = {}
	insta_kill = 0.0
	double_up = 0.0
	items.clear()
	kits.clear()
	offers.clear()
	_burgers.clear()
	_over_wait = -1.0
	var i := 0
	var ids := Net.roster.keys()
	ids.sort()
	for id: int in ids:
		var p := _spawn_player(id)
		stats[id] = _blank()
		items[id] = Parts.STARTER.duplicate()
		p.reset()
		p.put(start_spot(i))
		p.yaw = 0.0
		p.pitch = -0.05
		i += 1
	hud.fresh_start()


@rpc("authority", "call_local", "reliable", 1)
func _set_phase(new_phase: int, w: int, secs: float) -> void:
	var was := phase
	phase = new_phase
	wave = w
	left = secs
	Net.wave_now = wave
	match phase:
		PREP:
			horde.health_wave = w
			if multiplayer.is_server():
				if w > 1:
					loot.restock()
					if w % 3 == 0:
						loot.airdrop()
			if was != DAWN:
				_mood(PREP, 0.0 if was == WAIT or was == OVER else 4.0)
			else:
				_mood(PREP, 10.0)
			hud.banner("DAY %d" % w, "Chop, mine, craft and build a home. They come in ten minutes." if w == 1 else "Ten minutes to gather, craft and rebuild. They come at sundown.", Color("#ffd23f"))
			Sfx.ui("day", -6.0)
			_raise_everyone()
		NIGHT:
			var boss := Foes.is_boss_wave(w)
			horde.health_wave = w
			_night_for = 0.0
			_mood(NIGHT, 5.0)
			hud.banner("WAVE %d" % w, "Captain Rotbeard is coming ashore!" if boss else _taunt(w), Color("#ff5a4e") if boss else Color("#9be34f"))
			Sfx.ui("boss_roar" if boss else "wave", -3.0)
			if multiplayer.is_server():
				grid.settle.rpc()
				_to_spawn = Foes.wave_size(w, player_count())
				_boss_due = int(_to_spawn * 0.75) if boss else -1
				if boss:
					_to_spawn = int(_to_spawn * 0.7)
					_boss_due = int(_to_spawn * 0.7)
				foes_total = _to_spawn + (1 if boss else 0)
				foes_left = foes_total
				_spawn_wait = 2.5
				_count.rpc(foes_left, foes_total)
		DAWN:
			_mood(DAWN, 4.0)
			hud.banner("SURVIVED!", "Wave %d cleared" % w, Color("#7bd55a"))
			Sfx.ui("win", -4.0)


func _taunt(w: int) -> String:
	if w == 1:
		return "Aim for the heads!"
	if w == 3:
		return "Some of them learned to run"
	if w == 4:
		return "Gasbags burst. Keep your distance"
	if w == 5:
		return "Mind the spit"
	if w == 6:
		return "Something big is stomping about"
	return ["They brought friends", "Fresh out of the ground", "Hungry as ever", "Somebody rang the dinner bell", "Here we go again", "Hold the door!"][w % 6]


## Sky and music for a phase.
func _mood(p: int, secs: float) -> void:
	var boss := Foes.is_boss_wave(maxi(wave, 1))
	match p:
		PREP:
			Island.current.change_look("day", secs)
			Sfx.music("music_day", 2.5, -4.0)
		NIGHT:
			Island.current.change_look("blood" if boss else "night", secs)
			Sfx.music("music_boss" if boss else "music_night", 2.0, -4.0)
		DAWN:
			Island.current.change_look("dawn", secs)
			Sfx.music("music_day", 5.0, -4.0)
		OVER:
			Sfx.music("music_over", 2.0, -4.0)


func _raise_everyone() -> void:
	if not multiplayer.is_server():
		return
	var i := 0
	for p in everyone():
		if p.life == Player.DEAD:
			p.rise.rpc(landing(i), 1.0)
		elif p.life == Player.DOWN:
			p.rise.rpc(Vector3.INF, 1.0)
		i += 1


## Anyone may call the night in early. The faster, the bigger the tip.
@rpc("any_peer", "call_local", "reliable", 1)
func ask_start() -> void:
	if multiplayer.is_server() and phase == PREP and left > 3.0:
		var tip := early_tip()
		for p in everyone():
			award(p.id, tip, "skip")
		left = 3.0
		_hurry.rpc(3.0)


func early_tip() -> int:
	return mini(int(left), 150) * 2


@rpc("authority", "call_local", "reliable", 1)
func _hurry(secs: float) -> void:
	left = secs
	Island.current.change_look("dusk", 2.0)


## Somebody presses a Snooze Button: the sun stays up five minutes longer, for everybody.
@rpc("any_peer", "call_local", "reliable", 1)
func ask_snooze() -> void:
	if not multiplayer.is_server():
		return
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	if phase != PREP or left <= 3.0:
		_say.rpc_id(by, "The Snooze Button only works by day")
	elif count(by, "clock") > 0 and use_item(by, "clock"):
		_snoozed.rpc(left + SNOOZE, by)


@rpc("authority", "call_local", "reliable", 1)
func _snoozed(secs: float, by: int) -> void:
	left = secs
	if Island.current.look_name != "day":
		Island.current.change_look("day", 4.0)
	hud.banner("FIVE MORE MINUTES", "%s hit the Snooze Button" % Net.look_of(by).name, Color("#4cc9ff"))
	Sfx.ui("snooze", -3.0)


@rpc("authority", "call_local", "reliable", 1)
func _say(s: String) -> void:
	hud.toast(s)
	Sfx.ui("nope", -9.0)


func _process(dt: float) -> void:
	left = maxf(left - dt, 0.0) if phase == PREP or phase == DAWN else left
	insta_kill = maxf(insta_kill - dt, 0.0)
	double_up = maxf(double_up - dt, 0.0)
	_combo_t -= dt
	_fly_shells(dt)
	if phase == PREP and left < DUSK and Island.current.look_name == "day":
		Island.current.change_look("dusk", 25.0)
	if me and phase == PREP and hud.free_to_start() and me._hit("start_wave"):
		ask_start.rpc_id(1)
	if phase != WAIT and Net.silence() > 3.0:
		hud.toast("No word from the host. Waiting for the network ...")
	if not multiplayer.is_server() or phase == WAIT:
		return
	match phase:
		PREP:
			if left <= 0.0:
				_set_phase.rpc(NIGHT, wave, 0.0)
		NIGHT:
			_run_night(dt)
		DAWN:
			if left <= 0.0:
				_set_phase.rpc(PREP, wave + 1, DAY_SECS)
	if phase == NIGHT or phase == PREP:
		if living().is_empty():
			if _over_wait < 0.0:
				_over_wait = 3.0
			_over_wait -= dt
			if _over_wait <= 0.0:
				_finish.rpc(stats)
		else:
			_over_wait = -1.0
	for by: int in offers.keys():
		offers[by].left -= dt
		if offers[by].left <= 0.0:
			_trade_news.rpc_id(by, "late", offers[by].to, [])
			offers.erase(by)
	_push_news(dt)


func _run_night(dt: float) -> void:
	_night_for += dt
	var out := horde.count()
	var cap := mini(36 + 8 * (player_count() - 1), 56)
	cap = mini(cap, 9 + wave * 4 + 3 * player_count())
	_spawn_wait -= dt
	if _to_spawn > 0 and _spawn_wait <= 0.0 and out < cap:
		_spawn_wait = clampf(1.5 - wave * 0.07, 0.28, 1.5) / (0.7 + 0.3 * player_count())
		var kind := Foes.pick(wave, _rng)
		if horde.spawn(kind):
			_to_spawn -= 1
	if _boss_due >= 0 and _to_spawn <= _boss_due:
		if horde.spawn(Foes.BOSS):
			_boss_due = -1
	var now := _to_spawn + horde.count() + (1 if _boss_due >= 0 else 0)
	if now != foes_left:
		foes_left = now
		_count_wait = minf(_count_wait, 0.12)
	_count_wait -= dt
	if _count_wait <= 0.0:
		_count_wait = 1.0
		_count.rpc(foes_left, foes_total)
	# the last few get impatient, so nobody has to go looking for them
	if _to_spawn == 0 and horde.count() <= 3:
		_lull += dt
		if _lull > 12.0:
			for z in horde.zombies:
				if z.kind != Foes.BOSS:
					z.pace_want = maxf(z.pace_want, 4.4)
	else:
		_lull = 0.0
	if foes_left == 0:
		for p in everyone():
			award(p.id, 100 + 50 * wave, "wave")
		_set_phase.rpc(DAWN, wave, DAWN_SECS)


@rpc("authority", "call_local", "unreliable_ordered", 1)
func _count(n: int, total: int) -> void:
	foes_left = n
	foes_total = maxi(total, 1)


@rpc("authority", "call_local", "reliable", 1)
func _finish(final: Dictionary) -> void:
	if phase == OVER:
		return
	stats = final
	phase = OVER
	insta_kill = 0.0
	var mine: Dictionary = stats.get(multiplayer.get_unique_id(), _blank())
	var before := {score = Best.score, wave = Best.wave}
	var new_best := Best.submit(mine.score, wave)
	result = {score = mine.score, wave = wave, kills = mine.kills, heads = mine.heads, new_score = new_best.score, new_wave = new_best.wave, old = before}
	_mood(OVER, 0.0)
	Sfx.stop_loops()
	hud.game_over()


# ------------------------------------------------------------------------------- score
func award(id: int, amount: int, why: String) -> void:
	if not stats.has(id) or amount <= 0:
		return
	if double_up > 0.0 and why != "refund":
		amount *= 2
	stats[id].points += amount
	stats[id].score += amount
	_note(id, amount, why)


func _note(id: int, amount: int, why: String) -> void:
	_dirty = true
	if not _gains.has(id):
		_gains[id] = [PackedInt32Array(), PackedByteArray()]
	_gains[id][0].append(amount)
	_gains[id][1].append(maxi(WHY.find(why), 0))


# --------------------------------------------------------------------------- who has what
## How much somebody has of something: points, materials, things in the backpack, or a gun.
func have(id: int, what: String) -> int:
	if what in GOODS:
		return int(stats[id].get(what, 0)) if stats.has(id) else 0
	return int(kits.get(id, {}).has(what)) if Weapons.is_gun(what) else count(id, what)


func can_pay(id: int, c: Dictionary) -> bool:
	for what: String in c:
		if have(id, what) < int(c[what]):
			return false
	return true


## Host: takes materials (or points) off somebody, all or nothing.
func pay(id: int, c: Dictionary) -> bool:
	if not stats.has(id) or not can_pay(id, c):
		return false
	for what: String in c:
		stats[id][what] -= int(c[what])
	_dirty = true
	_sync = minf(_sync, 0.03)
	return true


## Host: hands out materials. Points handed out this way never count as score.
func give(id: int, what: String, n: int, _why := "") -> void:
	if n <= 0 or not stats.has(id):
		return
	if what == "points":
		refund(id, n)
		return
	stats[id][what] = have(id, what) + n
	_note(id, n, what)
	_sync = minf(_sync, 0.03)


## Host: one from the backpack, or else made on the spot from materials.
func use_item(id: int, item: String) -> bool:
	var bag: Dictionary = items.get(id, {})
	if count(id, item) > 0:
		bag[item] -= 1
		if bag[item] <= 0:
			bag.erase(item)
		_items.rpc(id, bag)
		return true
	var c := Parts.cost(item)
	return not c.is_empty() and pay(id, c)


func give_item(id: int, item: String, n := 1) -> void:
	if not items.has(id):
		return
	items[id][item] = mini(count(id, item) + n, Parts.most(item))
	_items.rpc(id, items[id])


## How many of something somebody has in the backpack.
func count(id: int, item: String) -> int:
	return int(items.get(id, {}).get(item, 0))


@rpc("authority", "call_local", "reliable", 1)
func _items(id: int, now: Dictionary) -> void:
	items[id] = now
	if me and id == me.id:
		me.pack.update(now.duplicate())


## C: turns materials into something useful.
@rpc("any_peer", "call_local", "reliable", 1)
func ask_craft(item: String, n: int) -> void:
	if not multiplayer.is_server() or not Pack.counted(item):
		return
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	var p := player(by)
	var c := Parts.cost(item)
	if p == null or p.life != Player.ALIVE or c.is_empty() or not items.has(by):
		return
	var made := 0
	while made < clampi(n, 1, 20) and count(by, item) + made < Parts.most(item) and pay(by, c):
		made += 1
	if made > 0:
		give_item(by, item, made)
		_crafted.rpc_id(by, item, made)


@rpc("authority", "call_local", "reliable", 1)
func _crafted(item: String, n: int) -> void:
	Sfx.ui("craft", -5.0, 1.0, 0.05)
	hud.crafted(item, n)


## A tool broke. The owner keeps track of the wear, the host of how many there are.
@rpc("any_peer", "call_local", "reliable", 1)
func ask_worn_out(item: String) -> void:
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	if multiplayer.is_server() and Weapons.tooly(item) and count(by, item) > 0:
		use_item(by, item)


# ------------------------------------------------------------------------------- trading
## Guns and worn tools live with whoever carries them. This is how everybody else hears about them.
@rpc("any_peer", "call_local", "reliable", 1)
func note_kit(kit: Dictionary) -> void:
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	if multiplayer.is_server() and _players.has(by):
		_kit.rpc(by, kit)


@rpc("authority", "call_local", "reliable", 1)
func _kit(id: int, kit: Dictionary) -> void:
	kits[id] = kit


## What a buyer ought to know about n of somebody's things: the level and the ammo of a gun, or the blows left in the
## used ones among those tools. Fresh tools change hands first, then the least worn.
func condition(id: int, what: String, n: int) -> Array:
	var state: Array = kits.get(id, {}).get(what, [])
	return state.slice(clampi(count(id, what) - n, 0, state.size())) if Weapons.tooly(what) else state


func _in_reach(a: int, b: int, far: float) -> bool:
	var p := player(a)
	var q := player(b)
	return p != null and q != null and p != q and p.life == Player.ALIVE and q.life == Player.ALIVE and p.global_position.distance_to(q.global_position) < far


## What stands in the way of a deal: [why, who it is about, which thing], or [] if nothing does.
func hitch(from: int, to: int, give: Dictionary, want: Dictionary, far := 12.0) -> Array:
	if not _in_reach(from, to, far):
		return ["far", to if me.id != to else from, ""]
	for side: Array in [[from, give], [to, want]]:
		for what: String in side[1]:
			if have(side[0], what) < int(side[1][what]):
				return ["short", side[0], what]
	for side: Array in [[to, give, want], [from, want, give]]:
		for what: String in side[1]:
			if not what in GOODS and have(side[0], what) - int(side[2].get(what, 0)) + int(side[1][what]) > Parts.most(what):
				return ["full", side[0], what]
	return []


## One side of a deal as it came in: what -> how many. Is that something people can trade?
static func _sound(side: Dictionary) -> bool:
	for what: Variant in side:
		if not what is String or not side[what] is int or side[what] < 1 or side[what] > 999999999:
			return false
		if not (what in GOODS or Pack.counted(what) or Weapons.is_gun(what) and what != "pistol"):
			return false
	return side.size() <= DEAL


## Somebody puts an offer to a friend: these things for those. One side may be empty.
@rpc("any_peer", "call_local", "reliable", 1)
func ask_trade(to: int, give: Dictionary, want: Dictionary) -> void:
	if not multiplayer.is_server() or not _sound(give) or not _sound(want) or give.size() + want.size() == 0:
		return
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	var h := hitch(by, to, give, want, 7.0)
	if not h.is_empty():
		_trade_news.rpc_id(by, "hitch", to, h)
		return
	_offers_made += 1
	offers[by] = {no = _offers_made, to = to, give = give, want = want, left = OFFER_SECS}
	_offered.rpc_id(to, by, _offers_made, give, want)
	_trade_news.rpc_id(by, "sent", to, [])


@rpc("authority", "call_local", "reliable", 1)
func _offered(by: int, no: int, give: Dictionary, want: Dictionary) -> void:
	hud.offered(by, {no = no, give = give, want = want, left = OFFER_SECS})


## The one who made an offer takes it back.
@rpc("any_peer", "call_local", "reliable", 1)
func drop_trade() -> void:
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	if multiplayer.is_server() and offers.has(by):
		_withdrawn.rpc_id(offers[by].to, by)
		offers.erase(by)


@rpc("authority", "call_local", "reliable", 1)
func _withdrawn(by: int) -> void:
	hud.drop_offer(by)


## no: which offer is meant, in case a new one is already on its way.
@rpc("any_peer", "call_local", "reliable", 1)
func answer_trade(from: int, no: int, yes: bool) -> void:
	if not multiplayer.is_server():
		return
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	var o: Dictionary = offers.get(from, {})
	if o.is_empty() or o.to != by or o.no != no:
		return
	offers.erase(from)
	if not yes:
		_trade_news.rpc_id(from, "no", by, [])
		return
	var h := hitch(from, by, o.give, o.want)
	if not h.is_empty():
		_trade_news.rpc_id(from, "hitch", by, h)
		_trade_news.rpc_id(by, "hitch", from, h)
		return
	var there := _take(from, o.give)
	var back := _take(by, o.want)
	_hand(by, o.give, there)
	_hand(from, o.want, back)
	for id: int in [from, by]:
		_items.rpc(id, items[id])
		_kit.rpc(id, kits[id])
	_changed_hands.rpc_id(from, there, back)
	_changed_hands.rpc_id(by, back, there)
	_dirty = true
	_sync = 0.0
	_trade_news.rpc_id(from, "yes", by, [])
	_trade_news.rpc_id(by, "yes", from, [])


## Host: takes one side of a deal off somebody. Returns the condition of the guns and the used tools among it.
func _take(id: int, side: Dictionary) -> Dictionary:
	var gear := {}
	var kit: Dictionary = kits.get_or_add(id, {})
	for what: String in side:
		if what in GOODS:
			stats[id][what] -= int(side[what])
			continue
		var state := condition(id, what, side[what])
		if not state.is_empty():
			gear[what] = state
		if Weapons.is_gun(what):
			kit.erase(what)
			continue
		if kit.has(what):
			kit[what] = kit[what].slice(0, kit[what].size() - state.size())
		items[id][what] = count(id, what) - int(side[what])
		if items[id][what] <= 0:
			items[id].erase(what)
	return gear


## Host: and gives it to somebody else.
func _hand(id: int, side: Dictionary, gear: Dictionary) -> void:
	var kit: Dictionary = kits.get_or_add(id, {})
	for what: String in side:
		if what in GOODS:
			stats[id][what] = have(id, what) + int(side[what])
		elif not Weapons.is_gun(what):
			items[id][what] = count(id, what) + int(side[what])
	for what: String in gear:
		kit[what] = gear[what] if Weapons.is_gun(what) else kit.get(what, []) + gear[what]
		if Weapons.tooly(what):
			kit[what].sort()


@rpc("authority", "call_local", "reliable", 1)
func _changed_hands(gone: Dictionary, got: Dictionary) -> void:
	me.arsenal.change_hands(gone, got)
	if not me.arsenal.has(hud.shop.bench):
		hud.shop.bench = ""


@rpc("authority", "call_local", "reliable", 1)
func _trade_news(what: String, who: int, why: Array) -> void:
	hud.trade_news(what, who, why)


# --------------------------------------------------------------------------------- points
## Host: takes points off somebody, if they have them.
func spend(id: int, cost: int) -> bool:
	if points(id) < cost:
		return false
	stats[id].points -= cost
	_dirty = true
	_sync = minf(_sync, 0.03)
	return true


## Money back never counts as score.
func refund(id: int, amount: int) -> void:
	if stats.has(id) and amount > 0:
		stats[id].points += amount
		_note(id, amount, "refund")


func _push_news(dt: float) -> void:
	_sync -= dt
	if _sync > 0.0 or not _dirty:
		return
	_sync = 0.1
	_dirty = false
	_scores.rpc(stats)
	for id: int in _gains:
		if _players.has(id):
			_gained.rpc_id(id, _gains[id][0], _gains[id][1])
	_gains.clear()


@rpc("authority", "call_remote", "reliable", 1)
func _scores(s: Dictionary) -> void:
	stats = s


@rpc("authority", "call_local", "reliable", 1)
func _gained(amounts: PackedInt32Array, whys: PackedByteArray) -> void:
	for i in amounts.size():
		hud.gain(amounts[i], WHY[whys[i]])


## Host: books a kill.
func on_kill(z: Zombie, by: int, part: int, how: int) -> void:
	if stats.has(by):
		stats[by].kills += 1
		var n := int(z.info.points)
		if part == Foes.HEAD:
			stats[by].heads += 1
			n = int(n * 1.5)
		award(by, n, "head" if part == Foes.HEAD else "kill")
	if z.kind == Foes.BOSS:
		for i in 4:
			loot.drop(["max", "health", "coin", "double"][i], z.position + Vector3(cos(i * 1.57), 0, sin(i * 1.57)) * 1.8)
	else:
		loot.maybe_drop(z.position)


## Every peer hears about each kill; the one who did it gets the fireworks.
func saw_kill(by: int, was_head: bool, z: Zombie) -> void:
	if by != multiplayer.get_unique_id():
		return
	hud.kill_mark(was_head)
	_combo = _combo + 1 if _combo_t > 0.0 else 1
	_combo_t = 1.6
	if _combo in [3, 5, 8, 12, 20]:
		hud.combo(_combo)


# ------------------------------------------------------------------------------ getting hurt
func hurt(id: int, dmg: float, from: Vector3, knock: float) -> void:
	var p := player(id)
	if p and p.life == Player.ALIVE and phase != OVER:
		p.ouch.rpc_id(id, dmg, from, knock)


func note_down(p: Player) -> void:
	if multiplayer.is_server() and stats.has(p.id):
		stats[p.id].downs += 1
		_dirty = true
	if player_count() > 1:
		hud.toast("%s is down! Hold %s next to them to help" % [p.title(), Style.key_name("E")] if p != me else "You're down! Hang on for a teammate")


@rpc("any_peer", "call_local", "reliable", 1)
func ask_revive(id: int) -> void:
	if not multiplayer.is_server():
		return
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	var a := player(by)
	var b := player(id)
	if a and b and a.life == Player.ALIVE and b.life == Player.DOWN and a.global_position.distance_to(b.global_position) < 4.0:
		b.rise.rpc(Vector3.INF, 0.6)
		award(by, 150, "help")


## A rubber duck saved somebody: everything around gets thrown back.
@rpc("any_peer", "call_local", "reliable", 1)
func quack() -> void:
	if not multiplayer.is_server():
		return
	var p := player(maxi(multiplayer.get_remote_sender_id(), 1))
	if p == null:
		return
	_quacked.rpc(p.global_position)
	for z in horde.zombies:
		var o := z.position - p.global_position
		if o.length() < 7.0:
			z.push += Vector2(o.x, o.z).normalized() * 11.0
			z.stagger = 1.6
			if z.act == Zombie.ATTACK:
				z.begin(Zombie.WALK, 1.0)


@rpc("authority", "call_local", "reliable", 1)
func _quacked(at: Vector3) -> void:
	Sfx.at("quack", at, 4.0)
	fx.word(at + Vector3(0, 2.0, 0), "QUACK!", Color("#ffd93b"), 2.0)
	fx.puff(at + Vector3(0, 0.8, 0), 16, 1.6, Color("#fff2a8"))
	fx.sparkle(at + Vector3(0, 1.0, 0), 24, Color("#ffd93b"))
	fx.shook.emit(at, 0.5)


# ------------------------------------------------------------------------------- shopping
func price(item: String, arg: String, extra: int) -> int:
	match item:
		"gun":
			return int(Weapons.DATA[arg].cost)
		"ammo":
			return Weapons.ammo_cost(arg)
		"up":
			return Weapons.upgrade_cost(arg, clampi(extra, 1, Weapons.MAX_LEVEL))
		"burger":
			return int(GOODIES.burger.cost) + 400 * extra
	return int(GOODIES[item].cost) if GOODIES.has(item) else -1


@rpc("any_peer", "call_local", "reliable", 1)
func ask_buy(item: String, arg: String, extra: int) -> void:
	if not multiplayer.is_server():
		return
	if item in ["gun", "ammo", "up"] and not Weapons.DATA.has(arg):
		return
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	var p := player(by)
	if p == null or p.life != Player.ALIVE:
		return
	if item == "burger":
		extra = int(_burgers.get(by, 0))
	var c := price(item, arg, extra)
	if item == "fruit" and count(by, "grenade") >= Parts.most("grenade"):
		_say.rpc_id(by, "You can't carry any more %s" % GOODIES[item].title)
		return
	if c < 0 or not spend(by, c):
		return
	if item == "burger":
		_burgers[by] = extra + 1
	if item == "andy":
		grid.mend_all()
	elif item == "clock":
		give_item(by, "clock")
	elif item == "fruit":
		give_item(by, "grenade")
	elif item == "max":
		_ripe(by)
	elif item in STUFF:
		give(by, item, int(GOODIES[item].n))
	_bought.rpc_id(by, item, arg)


## Max Ammo comes with fruit: at least five of them.
func _ripe(id: int) -> void:
	if count(id, "grenade") < 5:
		give_item(id, "grenade", 5 - count(id, "grenade"))


## The machine takes materials back, for half of what it charges.
@rpc("any_peer", "call_local", "reliable", 1)
func ask_sell(what: String, n: int) -> void:
	if not multiplayer.is_server() or not what in STUFF:
		return
	var by := maxi(multiplayer.get_remote_sender_id(), 1)
	n = clampi(n, 0, have(by, what))
	var worth := int(n * float(GOODIES[what].sell) / float(GOODIES[what].n))
	if worth > 0 and pay(by, {what: n}):
		stats[by].points += worth
		_note(by, worth, "sale")
		_sold.rpc_id(by, what)


@rpc("authority", "call_local", "reliable", 1)
func _sold(what: String) -> void:
	Sfx.ui("pick_coin", -5.0)
	hud.bought(what, "")


@rpc("authority", "call_local", "reliable", 1)
func _bought(item: String, arg: String) -> void:
	var a := me.arsenal
	match item:
		"gun":
			a.give(arg)
			a.pick(arg)
		"ammo":
			a.refill(arg)
		"up":
			var lv := mini(a.level(arg) + 1, Weapons.MAX_LEVEL)
			a.give(arg, lv)
		"burger":
			me.max_hp = minf(me.max_hp + 25.0, 200.0)
			me.hp = me.max_hp
		"duck":
			me.ducks += 1
		"max":
			a.refill_all()
	Sfx.ui("buy", -4.0)
	hud.bought(item, arg)


## Something came out of a crate for us.
func receive(what: String, arg: String, _at: Vector3) -> void:
	var a := me.arsenal
	match what:
		"points":
			hud.toast("Found %s points" % arg)
		"ammo":
			a.top_up(0.4)
			hud.toast("Found ammo")
			Sfx.ui("pick_ammo", -5.0)
		"fruit":
			hud.toast("Found Boom Fruit. Hold it and click to throw")
			Sfx.ui("pick_ammo", -5.0)
		"health":
			me.hp = me.max_hp
			hud.toast("Found a snack. Fully healed!")
			Sfx.ui("pick_health", -5.0)
		"duck":
			me.ducks += 1
			hud.toast("A Rubber Duck! It will bring you back once")
			Sfx.ui("quack", -5.0)
		"max":
			a.refill_all()
			hud.toast("Jackpot! Every gun is full")
			Sfx.ui("pick_ammo", -3.0)
		"gun":
			if a.has(arg):
				a.refill(arg)
				hud.toast("Another %s. You take its ammo" % Weapons.the(arg).substr(4))
			else:
				a.give(arg)
				a.pick(arg)
				hud.toast("You found %s!" % Weapons.the(arg))
			Sfx.ui("buy", -4.0)


## Runs on every peer when somebody walks over a drop.
func power(kind: String, by: int, at: Vector3) -> void:
	var mine := by == multiplayer.get_unique_id()
	match kind:
		"ammo":
			if mine and me.arsenal:
				me.arsenal.top_up(0.34)
				hud.toast("+ Ammo")
			Sfx.at("pick_ammo", at, -3.0)
		"health":
			if mine:
				me.hp = minf(me.hp + 60.0, me.max_hp)
				hud.toast("+ Health")
			Sfx.at("pick_health", at, -3.0)
		"coin":
			if multiplayer.is_server():
				award(by, 50 + 10 * mini(wave, 15), "coin")
			Sfx.at("pick_coin", at, -3.0)
		"nuke":
			hud.power_up(kind)
			hud.flash(Color(1, 1, 1, 0.85))
			Sfx.ui("nuke", 0.0)
			fx.shook.emit(at, 1.0)
			if multiplayer.is_server():
				for p in everyone():
					award(p.id, 400, "nuke")
				for z: Zombie in horde.zombies.duplicate():
					if z.kind == Foes.BOSS:
						horde.damage(z, Foes.BODY, z.max_hp * 0.3, Vector3.UP, 3, 0)
					else:
						horde._kill(z, 0, Zombie.SPLODE if _rng.randf() < 0.5 else Zombie.BLAST, (z.position - at).normalized(), 0.8, Foes.BODY)
		"insta":
			insta_kill = 20.0
			hud.power_up(kind)
			Sfx.ui("power", -2.0)
		"double":
			double_up = 25.0
			hud.power_up(kind)
			Sfx.ui("power", -2.0)
		"max":
			if me and me.arsenal:
				me.arsenal.refill_all()
			if multiplayer.is_server():
				for p in everyone():
					_ripe(p.id)
			hud.power_up(kind)
			Sfx.ui("power", -2.0)


func chain_drums(at: Vector3, radius: float, by: int) -> void:
	loot.chain(at, radius, by)


# -------------------------------------------------------------------- rockets and fruit
## Everyone flies the same shell; only the host decides what it hurts.
@rpc("any_peer", "call_local", "reliable", 2)
func launch(what: String, from: Vector3, v: Vector3, lv: int) -> void:
	if not what in ["rocket", "grenade"] or _shells.size() > 40:
		return
	if what == "grenade" and multiplayer.is_server():
		use_item(maxi(multiplayer.get_remote_sender_id(), 1), "grenade")
	var n: Node3D = (load("res://assets/models/weapons/%s.glb" % what) as PackedScene).instantiate()
	add_child(n)
	n.position = from
	if what == "rocket":
		n.look_at_from_position(from, from + v, Vector3.UP if absf(v.normalized().y) < 0.98 else Vector3.RIGHT)
	_shells.append({node = n, kind = what, v = v, age = 0.0, by = maxi(multiplayer.get_remote_sender_id(), 1), lv = clampi(lv, 1, Weapons.MAX_LEVEL), rest = false, beep = 0.0})


func _fly_shells(dt: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var s := _shells[i]
		var n: Node3D = s.node
		s.age += dt
		var bang := false
		var p := n.position
		if s.kind == "rocket":
			s.v.y -= 1.2 * dt
			var next: Vector3 = p + s.v * dt
			var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, next, Player.MASK))
			var reach: float = p.distance_to(hit.position) if hit else p.distance_to(next)
			for z in horde.zombies:
				var r := z.ray(p, (s.v as Vector3).normalized(), reach + 0.15)
				if r:
					bang = true
					next = r.at
					break
			if hit and not bang:
				bang = true
				next = hit.position + hit.normal * 0.15
			if s.age > 5.0:
				bang = true
			n.position = next
			if Engine.get_process_frames() % 2 == 0:
				fx.puff(p, 1, 0.55, Color(0.93, 0.93, 0.97))
		else:
			if not s.rest:
				s.v.y -= FALL * dt
				var next: Vector3 = p + s.v * dt
				var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, next, Player.MASK))
				if hit:
					next = hit.position + hit.normal * 0.09
					var v: Vector3 = s.v
					var into := hit.normal * v.dot(hit.normal) as Vector3
					s.v = (v - into) * (0.42 if hit.normal.y > 0.6 else 0.62) - into * 0.36
					if v.length() > 2.5:
						Sfx.at("bounce", next, -8.0)
					if s.v.length() < 0.8 and hit.normal.y > 0.6:
						s.rest = true
				elif s.v.length() > 5.0:
					for z in horde.zombies:          # bonk! It drops right there
						if z.ray(p, (s.v as Vector3).normalized(), p.distance_to(next) + 0.1):
							s.v = Vector3(s.v.x * -0.12, 1.2, s.v.z * -0.12)
							next = p
							z.hit_react(Foes.BODY, (z.position - p).normalized(), 0.5)
							Sfx.at("bounce", p, -2.0, 1.2)
							break
				n.position = next
				n.rotation += Vector3(7.0, 3.0, 5.0) * dt * minf(s.v.length() * 0.2, 1.0)
			var k: float = s.age / float(Weapons.GRENADE.fuse)
			s.beep -= dt
			if s.beep <= 0.0:
				s.beep = lerpf(0.34, 0.07, k)
				Sfx.at("fuse", n.position, -5.0, 1.0 + k * 0.5, 30)
			n.scale = Vector3.ONE * (1.0 + 0.22 * maxf(sin(s.age * lerpf(12.0, 44.0, k)), 0.0) * k)
			bang = s.age > float(Weapons.GRENADE.fuse)
		if not bang:
			continue
		if multiplayer.is_server():
			if s.kind == "rocket":
				var d: Dictionary = Weapons.DATA.launcher
				horde.blast(n.position, float(d.radius) * (1.0 + 0.07 * (s.lv - 1)), float(d.damage) * Weapons.damage_scale(s.lv), s.by)
			else:
				horde.blast(n.position, float(Weapons.GRENADE.radius), float(Weapons.GRENADE.damage) * pow(Foes.health_scale(maxi(wave, 1)), 0.6), s.by)
		n.queue_free()
		_shells.remove_at(i)
