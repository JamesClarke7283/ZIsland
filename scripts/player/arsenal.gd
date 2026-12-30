# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Arsenal
extends Node
## What a survivor holds and what happens when they pull a trigger. There are two hands: the left mouse button works
## the left one, the right button the right one. Either can hold a gun, a tool, a Boom Fruit or something to build with.
## One hand is the chosen one. The first click with the other button only chooses that hand, so number keys and the
## wheel can swap what it holds with the hotbar; every click after that uses the thing in it. With the right hand empty
## holding its button aims.
## The owner decides what was hit and tells the host, so shooting always feels instant.

const SWAP := 0.32
const BUTTON := ["fire", "fire2"]
const IMPACT := 0.19               ## how long a tool takes from the click to the blow
const JAB := 0.12
const LOB := 15.0                  ## how fast a Boom Fruit flies, and how far it can be aimed

var me: Player
var game: Game
var guns := {}                     ## weapon id -> {level, clip, spare}
var wear := {}                     ## tool -> blows left in each one that has been used, the most worn first
var hands: Array[Hand] = []
var sel := 0                       ## the chosen hand

## The gun the crosshair belongs to: the first hand's, or else the second's. "" with nothing but tools.
var gun: String:
	get:
		return hands[0].item if Weapons.is_gun(hands[0].item) else hands[1].item if Weapons.is_gun(hands[1].item) else ""

var _bat := 0.0
var _bat_due := -1.0
var _throw := 0.0
var _throw_due := -1.0
var _busy := 0.0                   ## no sprinting for a moment after shooting
var _peek := 0.0                   ## how long the right button has been aiming
var _drips := 0.0
var _drawn := -1                   ## slot the pistol came from when we went down
var _hole := -1                    ## hotbar slot the wheel took the current item from
var _left_in := ""                 ## and what it left there
var _hole_hand := 0
var _shown := {}                   ## what friends last heard about our guns and tools
var _show_in := 0.0


class Hand:
	extends RefCounted
	var i := 0
	var pack: Pack
	var item: String:
		get:
			return pack.slots[Pack.HAND + i]
	var had := ""                  ## what it held a moment ago
	var cool := 0.0
	var swap := 0.0
	var press := 0.0               ## remembers a click for a moment so taps are never lost
	var reload_left := 0.0
	var reload_len := 1.0
	var spin := 0.0                ## minigun barrels, 0..1
	var bloom := 0.0               ## extra spread from recent shots, degrees
	var due := -1.0                ## a blow on its way
	var wait := false              ## the button has to come up before it does anything

	func _init(n: int, p: Pack) -> void:
		i = n
		pack = p


func _ready() -> void:
	for i in 2:
		hands.append(Hand.new(i, me.pack))
	reset()


func reset() -> void:
	guns = {}
	wear = {}
	_shown = {"nothing": []}
	sel = 0
	_drawn = -1
	_hole = -1
	me.pack.starter()
	give("pistol", 1)
	for h in hands:
		_steady(h)
		h.swap = 0.0


func has(id: String) -> bool:
	return guns.has(id)


## How much is left of the tool in use, 0..1.
func edge(id: String) -> float:
	var used: Array = wear.get(id, [])
	return clampf(float(used[0]) / float(Weapons.TOOLS[id].uses), 0.0, 1.0) if not used.is_empty() else 1.0


func level(id: String) -> int:
	return guns[id].level if guns.has(id) else 0


func give(id: String, lv := 1) -> void:
	guns[id] = {level = lv, clip = Weapons.mag_size(id, lv), spare = Weapons.reserve_size(id, lv)}
	if not me.pack.slots.has(id):
		me.pack.stow(id)


func owned() -> Array[String]:
	var out: Array[String] = []
	for id: String in Weapons.ORDER:
		if guns.has(id):
			out.append(id)
	return out


func refill(id: String) -> void:
	if guns.has(id):
		guns[id].spare = Weapons.reserve_size(id, guns[id].level)
		guns[id].clip = maxi(guns[id].clip, Weapons.mag_size(id, guns[id].level))


func refill_all() -> void:
	for id: String in guns:
		refill(id)


## A handful of ammo for the guns in hand, or for something else if those never run dry.
func top_up(share: float) -> void:
	for id: String in [hands[0].item, hands[1].item] + guns.keys():
		if not guns.has(id):
			continue
		var full := Weapons.reserve_size(id, guns[id].level)
		if full > 0 and guns[id].spare < full:
			guns[id].spare = mini(guns[id].spare + maxi(int(full * share), 1), full)
			return


# ---------------------------------------------------------------------------- trading
## Only we know what guns we carry, what is in them and how worn the tools are. This tells the others, so they can see
## what there is to trade.
func show_kit() -> void:
	var kit := {}
	for id: String in guns:
		if id != "pistol":             # everybody has that one
			kit[id] = [guns[id].level, guns[id].clip, guns[id].spare]
	for id: String in wear:
		if not wear[id].is_empty():
			kit[id] = wear[id]
	if kit != _shown:
		_shown = kit.duplicate(true)
		game.note_kit.rpc_id(1, _shown.duplicate(true))


## A deal went through. Guns leave and arrive with the ammo in them, used tools with their wear.
func change_hands(gone: Dictionary, got: Dictionary) -> void:
	for id: String in gone:
		if Weapons.is_gun(id):
			guns.erase(id)
			me.pack.lose(id)
		elif wear.has(id):
			wear[id].resize(maxi(wear[id].size() - gone[id].size(), 0))
	for id: String in got:
		if Weapons.is_gun(id):
			guns[id] = {level = got[id][0], clip = got[id][1], spare = got[id][2]}
			me.pack.stow(id)
		else:
			wear[id] = wear.get(id, []) + got[id]
			wear[id].sort()
	show_kit()


# ----------------------------------------------------------------------------- the hands
## Which hand holds this, or -1.
func hand_of(id: String) -> int:
	return 0 if hands[0].item == id else 1 if hands[1].item == id else -1


func both_guns() -> bool:
	return Weapons.is_gun(hands[0].item) and Weapons.is_gun(hands[1].item)


## Takes something we carry in hand. What was there goes to wherever the new thing came from.
func hold(item: String, n := 0) -> void:
	me.pack.swap(me.pack.slots.find(item), Pack.HAND + n)


## Takes a gun in the hand that has one already, so a tool in the other hand stays where it is.
func pick(id: String) -> void:
	hold(id, 1 if not Weapons.is_gun(hands[0].item) and Weapons.is_gun(hands[1].item) else 0)


## A number key: the chosen hand and a slot of the hotbar trade places.
func trade_slot(i: int) -> void:
	me.pack.swap(i, Pack.HAND + sel)
	_hole = -1


## The wheel: goes through what is on the hotbar. The thing we started with waits in the gap.
func cycle(by: int) -> void:
	var pack := me.pack
	var hand := Pack.HAND + sel
	var at := _hole if _hole >= 0 and _hole_hand == sel and pack.slots[_hole] == _left_in else -1
	var list: Array[int] = []
	for i in Parts.HOTBAR:
		if i == at or pack.slots[i] != "":
			list.append(i)
	if list.is_empty():
		return
	var k := list.find(at) + by
	if at < 0 and by < 0:
		k = list.size() - 1
	if at >= 0:
		pack.swap(at, hand)          # everything back where it was
	_hole = -1
	if k < 0 or k >= list.size():
		return
	_hole = list[k]
	_hole_hand = sel
	_left_in = pack.slots[hand]
	pack.swap(_hole, hand)


## A different thing in the hand starts fresh.
func _steady(h: Hand) -> void:
	h.had = h.item
	h.swap = SWAP
	h.cool = 0.0
	h.press = 0.0
	h.reload_left = 0.0
	h.spin = 0.0
	h.bloom = 0.0
	h.due = -1.0
	h.wait = true
	if me and me.rig:
		me.rig.hands[h.i].reload_t = -1.0
		me.rig.hands[h.i].recoil = 0.8


## Lying down leaves one arm free, just enough for the pistol.
func _on_the_ground() -> void:
	if me.life == Player.DOWN:
		sel = 0
		if hands[0].item != "pistol":
			_drawn = me.pack.slots.find("pistol")
			hold("pistol", 0)
	elif _drawn >= 0:
		if hands[0].item == "pistol":
			me.pack.swap(_drawn, Pack.HAND)
		_drawn = -1


# ------------------------------------------------------------------------------ questions
func scope() -> float:
	for h in hands:
		if Weapons.is_gun(h.item) and Weapons.DATA[h.item].has("scope") and h.reload_left <= 0.0:
			return float(Weapons.DATA[h.item].scope)
	return 0.0


## With nothing in that hand the right button aims, unless it is busy with a tree.
func right_aims() -> bool:
	return hands[1].item == "" and hands[1].due < 0.0 and not _fists(hands[1])


func can_aim() -> bool:
	return gun != "" and hands[hand_of(gun)].swap <= 0.0 and _bat <= 0.35


func calm() -> bool:
	return _busy <= 0.0


func weight() -> float:
	var k := 1.0
	for h in hands:
		if Weapons.is_gun(h.item):
			k = minf(k, float(Weapons.DATA[h.item].get("slow", 1.0)))
	return k if me.held != "hammer" else 1.0


## Current cone in degrees, used by both the bullets and the crosshair.
func spread(h: Hand = null) -> float:
	if h == null:
		h = hands[maxi(hand_of(gun), 0)]
	if not Weapons.is_gun(h.item):
		return 0.5
	var d: Dictionary = Weapons.DATA[h.item]
	var s: float = d.spread
	if me.aiming:
		s *= 0.55 if d.kind != "pellets" else 0.8
	else:
		s = maxf(s * 1.35, float(d.get("hip_spread", 0.0)))
	if both_guns():
		s *= 1.3
	s += h.bloom * (0.5 if me.aiming else 1.0)
	var v := Vector2(me.velocity.x, me.velocity.z).length()
	s += v * 0.10
	if not me.is_on_floor():
		s += 1.8
	return s


# --------------------------------------------------------------------------- each frame
func _process(dt: float) -> void:
	if not me.mine:
		return
	for h in hands:
		h.cool -= dt
		h.swap -= dt
		h.press -= dt
		h.bloom = maxf(h.bloom - dt * (3.0 + h.bloom * 4.0), 0.0)
	_bat -= dt
	_throw -= dt
	_busy -= dt
	_show_in -= dt
	if _show_in <= 0.0:
		_show_in = 1.0
		if me.nearest_friend(14.0):
			show_kit()
	for h in hands:
		if h.item != h.had:
			_steady(h)
			Sfx.ui("build_mode" if Pack.is_part(h.item) else "swap", -10.0, 1.0, 0.06)
	if me.life == Player.DEAD:
		for h in hands:
			h.reload_left = 0.0
			h.due = -1.0
			me.rig.hands[h.i].reload_t = -1.0
			_spin(h, dt, false)
		Sfx.hold("gun", "flamer", -99.0)
		return
	_on_the_ground()
	var still := me.hold_t > 0.0 or _bat > 0.3 or _throw > 0.1
	if not me.builder.busy_hand(sel) and me._hit("reload"):
		reload()
	if me._hit("melee") and me.life == Player.ALIVE:
		swing()
	_glance(dt)
	var fire := false
	for h in hands:
		if me._hit(BUTTON[h.i]) and (h.i == 0 or me.life == Player.ALIVE):
			_clicked(h)
		elif not me._down(BUTTON[h.i]) or not me.bot.is_empty():
			h.wait = false
		if h.i == 1 and me.life == Player.DOWN:
			continue
		if Weapons.is_gun(h.item):
			fire = _shooting(h, dt, still) or fire
			continue
		_spin(h, dt, false)
		if Weapons.tooly(h.item) or h.item == "" and (h.due >= 0.0 or _fists(h)):
			_work(h, dt, still)
		elif Pack.is_part(h.item):
			if not still and h.swap < 0.12 and (h.press > 0.0 or _held(h)):
				me.builder.click(h, h.press > 0.0)
				h.press = 0.0
		elif h.item == "grenade":
			if h.press > 0.0 and h.swap < 0.12 and not still:
				h.press = 0.0
				throw_fruit(h)
		elif h.item == "clock":
			if h.press > 0.0 and h.swap < 0.12:
				h.press = 0.0
				me.rig.hands[h.i].recoil = 1.0
				game.ask_snooze.rpc_id(1)
	Sfx.hold("gun", "flamer", -7.0 if fire else -99.0)
	_late(dt)


## The first click chooses a hand, the next ones use it. While aiming the gun is ready anyway.
func _clicked(h: Hand) -> void:
	if sel == h.i or me.aiming and hand_of(gun) == h.i:
		sel = h.i
		h.press = 0.16
		h.wait = false
		return
	sel = h.i
	h.wait = true
	_hole = -1
	Sfx.ui("tick", -7.0, 0.95 + 0.15 * h.i)


## Is its button held down, with a click that counts?
func _held(h: Hand) -> bool:
	return me._down(BUTTON[h.i]) and not h.wait


## Holding the right button to aim does not mean choosing that hand. A short click does.
func _glance(dt: float) -> void:
	_peek = _peek + dt if me.aiming and hands[1].wait and sel == 1 else 0.0
	if _peek > 0.25 and hand_of(gun) == 0:
		sel = 0


## One gun for one frame. Returns true while it spews fire.
func _shooting(h: Hand, dt: float, still: bool) -> bool:
	var d: Dictionary = Weapons.DATA[h.item]
	var g: Dictionary = guns[h.item]
	var pull: bool = (_held(h) and d.auto or h.press > 0.0) and not still
	_reloading(h, dt, d, g, pull)
	if d.has("spin_up"):
		_spin(h, dt, pull or (me.aiming and g.clip > 0), d)
		if h.spin < 1.0:
			pull = false
	else:
		_spin(h, dt, false)
	if pull and h.swap <= 0.0 and h.reload_left <= 0.0:
		var shots := 0
		while h.cool <= 0.0 and shots < 3:
			if g.clip <= 0:
				_dry(h, g)
				return false
			h.cool = maxf(h.cool, -dt) + 1.0 / float(d.rate)
			shots += 1
			h.press = 0.0
			_shoot(h, d, g)
	if h.cool < 0.0 and g.clip <= 0 and g.spare != 0 and h.reload_left <= 0.0 and h.swap <= 0.0:
		_load(h)
	return d.kind == "flame" and pull and g.clip > 0 and h.reload_left <= 0.0


func _spin(h: Hand, dt: float, on: bool, d := {}) -> void:
	var was := h.spin
	h.spin = move_toward(h.spin, 1.0 if on else 0.0, dt / float(d.get("spin_up", 0.6)) * (1.0 if on else 0.7))
	me.rig.hands[h.i].spin = h.spin
	if was > 0.0 or h.spin > 0.0:
		Sfx.hold("spin%d" % h.i, "spin", -14.0 if h.spin > 0.02 else -99.0, 0.6 + h.spin * 0.9)


# -------------------------------------------------------------------------- reloading
func reload() -> void:
	for h in hands:
		if Weapons.is_gun(h.item) and h.swap <= 0.0:
			_load(h)


func _load(h: Hand) -> void:
	var d: Dictionary = Weapons.DATA[h.item]
	var g: Dictionary = guns[h.item]
	if h.reload_left > 0.0 or g.clip >= Weapons.mag_size(h.item, g.level) or g.spare == 0:
		return
	h.reload_len = d.reload
	h.reload_left = h.reload_len
	Sfx.ui("reload_shell" if d.get("by_shell", false) else "reload_out", -8.0, 1.0, 0.05)


func _reloading(h: Hand, dt: float, d: Dictionary, g: Dictionary, pull: bool) -> void:
	var grip := me.rig.hands[h.i]
	if h.reload_left <= 0.0:
		grip.reload_t = -1.0
		return
	var full := Weapons.mag_size(h.item, g.level)
	if d.get("by_shell", false) and pull and g.clip > 0:
		h.reload_left = 0.0
		return
	h.reload_left -= dt
	grip.reload_t = clampf(1.0 - h.reload_left / h.reload_len, 0.0, 0.99)
	if h.reload_left > 0.0:
		return
	if d.get("by_shell", false):
		g.clip += 1
		if g.spare > 0:
			g.spare -= 1
		if g.clip < full and g.spare != 0:
			h.reload_left = h.reload_len
			Sfx.ui("reload_shell", -8.0, 1.0, 0.05)
		else:
			Sfx.ui("pump", -7.0)
	else:
		var take: int = full - g.clip
		if g.spare >= 0:
			take = mini(take, g.spare)
			g.spare -= take
		g.clip += take
		Sfx.ui("reload_in", -8.0, 1.0, 0.05)


func _dry(h: Hand, g: Dictionary) -> void:
	h.press = 0.0
	h.cool = 0.3
	if g.spare != 0:
		_load(h)
		return
	Sfx.ui("empty", -6.0)
	game.hud.toast("Out of ammo! Buy more at a Brain-O-Matic or find a crate")
	if hand_of("pistol") < 0:
		hold("pistol", h.i)


# --------------------------------------------------------------------------- shooting
func _aim_from(from: Vector3) -> Vector3:
	var d := (me.sight_at - from)
	return d.normalized() if d.length() > 0.6 else -me.cam.global_basis.z


func _scatter(dir: Vector3, deg: float) -> Vector3:
	var a := randf() * TAU
	var r := tan(deg_to_rad(deg)) * sqrt(randf())
	var x := dir.cross(Vector3.UP).normalized()
	var y := x.cross(dir)
	return (dir + (x * cos(a) + y * sin(a)) * r).normalized()


func _shoot(h: Hand, d: Dictionary, g: Dictionary) -> void:
	g.clip -= 1
	_busy = 0.28
	var from := me.eye()
	var dir := _aim_from(from)
	var tip := me.rig.muzzle_at(h.i)
	var grip := me.rig.hands[h.i]
	grip.recoil = minf(grip.recoil + 0.35 + float(d.kick) * 0.16, 1.5)
	me.kick(float(d.kick) * (0.7 if me.aiming else 1.0))
	me.shake(float(d.shake) * 0.45)
	var cone := spread(h)
	var ends := PackedVector3Array()
	match String(d.kind):
		"gun", "pellets":
			ends = _bullets(d, g, from, dir, cone)
		"flame":
			ends = _flames(d, g, from, dir)
		"zap":
			ends = _zap(d, g, from, dir)
		"rocket":
			var v := _scatter(dir, cone) * 34.0
			game.launch.rpc("rocket", tip, v, int(g.level))
			ends = PackedVector3Array([tip + v])
	h.bloom = minf(h.bloom + float(d.kick) * 0.55, 5.0)
	show_shot(h.item, ends, tip, h.i)
	for to in game.friends():
		_shot.rpc_id(to, Weapons.ORDER.find(h.item), from, ends.slice(0, 4), h.i)


func _bullets(d: Dictionary, g: Dictionary, from: Vector3, dir: Vector3, cone: float) -> PackedVector3Array:
	var ends := PackedVector3Array()
	var ids := PackedInt32Array()
	var parts := PackedByteArray()
	var dmgs := PackedFloat32Array()
	var space := me.get_world_3d().direct_space_state
	var base := float(d.damage) * Weapons.damage_scale(g.level)
	var heads := 0
	for i in int(d.get("pellets", 1)):
		var way := _scatter(dir, cone)
		var far := from + way * float(d.range)
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, far, Player.MASK))
		var stop := from.distance_to(wall.position) if wall else float(d.range)
		var list := []
		for z in game.horde.zombies:
			var r := z.ray(from, way, stop)
			if r:
				list.append([r.t, z, r])
		list.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		var left := int(d.pierce)
		var dmg := base
		var end: Vector3 = wall.position if wall else far
		var through := true
		for e: Array in list:
			var z: Zombie = e[1]
			var r: Dictionary = e[2]
			# shot weakens over the last half of its reach
			var fade := 1.0 - 0.6 * smoothstep(float(d.range) * 0.45, float(d.range), r.t) if d.kind == "pellets" else 1.0
			ids.append(z.id)
			parts.append(r.part)
			dmgs.append(dmg * fade)
			z.hit_react(r.part, way, dmg / 60.0)
			if r.part == Foes.HEAD:
				heads += 1
			if Fx.current:
				Fx.current.blood(r.at, way, clampf(dmg / 55.0, 0.35, 1.3))
			game.horde.smack(z, r.at)
			if left <= 0:
				end = r.at
				through = false
				break
			left -= 1
			dmg *= 0.75
		if through and wall:
			if Fx.current:
				Fx.current.impact(wall.position, wall.normal)
			_struck_thing(wall, base)
		ends.append(end)
	if ids.size() > 0:
		game.horde.hit.rpc_id(1, ids, parts, dmgs, dir, 0)
		game.hud.hit_mark(heads > 0)
		Sfx.ui("hit", -11.0, 1.25 if heads else 1.0, 0.08)
	return ends


func _struck_thing(wall: Dictionary, dmg: float) -> bool:
	var c: Object = wall.collider
	if c is Node and c.has_meta("drum"):
		Sfx.at("thump_metal", wall.position, -4.0)
		game.loot.ask_drum.rpc_id(1, int(c.get_meta("drum")), dmg)
		return true
	return false


func _flames(d: Dictionary, g: Dictionary, from: Vector3, dir: Vector3) -> PackedVector3Array:
	var ids := PackedInt32Array()
	var parts := PackedByteArray()
	var dmgs := PackedFloat32Array()
	var reach := float(d.range)
	var space := me.get_world_3d().direct_space_state
	for z in game.horde.zombies:
		var o := z.middle() - from
		var l := o.length()
		if l > reach or o.dot(dir) / maxf(l, 0.01) < (0.955 if l > 2.5 else 0.7):
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, z.middle(), Player.MASK)):
			continue
		ids.append(z.id)
		parts.append(Foes.BODY)
		dmgs.append(float(d.damage) * Weapons.damage_scale(g.level) * (1.0 - 0.45 * l / reach))
		game.horde.smack(z, z.middle(), 2)
	if ids.size() > 0:
		game.horde.hit.rpc_id(1, ids, parts, dmgs, dir, 2)
		game.hud.hit_mark(false, true)
	return PackedVector3Array([from + dir * reach])


func _zap(d: Dictionary, g: Dictionary, from: Vector3, dir: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var space := me.get_world_3d().direct_space_state
	var best: Zombie = me.sight_foe
	if best == null or best.position.distance_to(from) > float(d.range):
		best = null
		var score := 0.985
		for z in game.horde.zombies:
			var o := z.middle() - from
			var l := o.length()
			var a := o.dot(dir) / maxf(l, 0.01)
			if l < float(d.range) and a > score and not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, z.middle(), Player.MASK)):
				score = a
				best = z
	if best == null:
		var far := from + dir * float(d.range)
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, far, Player.MASK))
		return PackedVector3Array([wall.position if wall else far])
	var ids := PackedInt32Array()
	var parts := PackedByteArray()
	var dmgs := PackedFloat32Array()
	var dmg := float(d.damage) * Weapons.damage_scale(g.level)
	var used := {}
	var at := from
	while best and ids.size() < int(d.chain):
		used[best.id] = true
		ids.append(best.id)
		parts.append(Foes.BODY)
		dmgs.append(dmg)
		best.hit_react(Foes.BODY, (best.middle() - at).normalized(), 1.2)
		at = best.middle()
		pts.append(at)
		game.horde.smack(best, at, 3)
		dmg *= 0.85
		var next: Zombie = null
		var bd := 6.0
		for z in game.horde.zombies:
			if used.has(z.id) or z.act == Zombie.RISE:
				continue
			var l := z.middle().distance_to(at)
			if l < bd:
				bd = l
				next = z
		best = next
	game.horde.hit.rpc_id(1, ids, parts, dmgs, dir, 3)
	game.hud.hit_mark(false)
	return pts


## Flash, noise and tracers, for the shooter and everyone watching.
func show_shot(id: String, ends: PackedVector3Array, tip: Vector3, hand := 0) -> void:
	var d: Dictionary = Weapons.DATA[id]
	var fx := Fx.current
	if fx == null or ends.is_empty():
		return
	var gone := not me.rig.visible or (me.mine and me.scoped())
	match String(d.kind):
		"gun", "pellets":
			if not gone:
				fx.muzzle(tip, 0.34 + float(d.kick) * 0.06)
			for e in ends:
				fx.tracer(tip, e, Color(1.0, 0.86, 0.45), 0.035 if d.kind == "pellets" else 0.05)
			var eject := me.rig.hands[hand].eject
			if eject and not gone:
				var b := me.rig.global_basis
				fx.casing(eject.global_position, b.x * randf_range(1.6, 2.8) * me.rig.hands[hand].side + Vector3(0, randf_range(1.8, 3.0), 0) + b.z * randf_range(-0.3, 0.8), d.kind == "pellets")
			Sfx.at(d.sound, tip, 0.0 if me.mine else -3.0, 1.0, 20)
		"flame":
			var v := (ends[0] - tip).normalized() * 13.0
			fx.flame(tip, v + Vector3(0, 0.6, 0))
			_drips -= 1.0
			if _drips <= 0.0:
				_drips = 3.0
				fx.light(tip + v * 0.2, Color(1.0, 0.55, 0.2), 2.2, 9.0, 0.22)
			if not me.mine:
				Sfx.at("flamer_puff", tip, -8.0, 1.0, 120)
		"zap":
			var line := PackedVector3Array([tip])
			line.append_array(ends)
			fx.zap(line)
			fx.muzzle(tip, 0.6, Color(0.5, 0.85, 1.0))
			Sfx.at(d.sound, tip, 0.0)
		"rocket":
			fx.muzzle(tip, 0.8)
			fx.puff(tip, 5, 0.7, Color(0.9, 0.9, 0.95))
			Sfx.at(d.sound, tip, 2.0)


@rpc("authority", "call_remote", "unreliable", 2)
func _shot(i: int, from: Vector3, ends: PackedVector3Array, hand: int) -> void:
	if i < 0 or i >= Weapons.ORDER.size() or hand < 0 or hand > 1:
		return
	me.rig.hands[hand].recoil = minf(me.rig.hands[hand].recoil + 0.7, 1.5)
	var tip := me.rig.muzzle_at(hand)
	show_shot(Weapons.ORDER[i], ends, tip, hand)
	# only the shooter works out the damage; everyone else splashes whoever stands in the way. Whoever this very shot
	# killed has just fallen over
	var how := 3 if Weapons.DATA[Weapons.ORDER[i]].kind == "zap" else 0
	if Weapons.DATA[Weapons.ORDER[i]].kind in ["flame", "rocket"]:
		return
	var targets := game.horde.zombies + game.horde.corpses.filter(func(z: Zombie) -> bool: return z.act_t < 0.15)
	for e in ends:
		var way := (e - from).normalized()
		var reach := from.distance_to(e) + 0.4
		for z: Zombie in targets:
			var r := z.ray(from, way, reach)
			if r:
				if z.alive():
					z.hit_react(r.part, way, 0.8)
				if Fx.current:
					Fx.current.blood(r.at, way, 0.6)
				game.horde.smack(z, r.at, how)


# ------------------------------------------------------------------------ axe and pickaxe
## Does an empty hand punch? The one for the right button would rather help aiming, unless there is a tree to
## chop and nobody to shoot at.
func _fists(h: Hand) -> bool:
	if me.life != Player.ALIVE:
		return false
	if h.i == 0 or gun == "":
		return true
	return me.quarry >= 0 and not me.aiming and game.wilds.kind_of(me.quarry) == Wilds.TREE and not game.horde.near(me.global_position, 14.0)


func _work(h: Hand, dt: float, still: bool) -> void:
	if h.due >= 0.0:
		h.due -= dt
		if h.due < 0.0:
			_land(h)
		return
	if still or h.swap > 0.0 or h.cool > 0.0 or me.life != Player.ALIVE:
		return
	if _held(h) or h.press > 0.0:
		h.press = 0.0
		h.cool = 1.0 / float(Weapons.tool(h.item).rate)
		h.due = JAB if h.item == "" else IMPACT
		_busy = 0.35
		_hew.rpc(h.i)


@rpc("authority", "call_local", "unreliable", 2)
func _hew(hand: int) -> void:
	if hand < 0 or hand > 1:
		return
	me.rig.hands[hand].swing_t = 0.0
	Sfx.at("swing", me.global_position + Vector3(0, 1.2, 0), -11.0, 0.9)


## The blow arrives: zombies first, then trees and rocks, then our own buildings.
func _land(h: Hand) -> void:
	var t := Weapons.tool(h.item)
	var kind: String = t.kind
	if _whack(float(t.damage), 1.7 if kind == "fist" else 2.1, 0.35, "bat" if kind != "axe" else "axe"):
		_blunt(h.item)
		return
	var p := me.near_piece()
	var i := -1 if p else game.wilds.target(me)
	if i >= 0:
		var fits: String = game.wilds.tool_for(i)
		if fits == kind:
			game.wilds.strike(i, me, float(t.work))
			_blunt(h.item)
		elif game.wilds.kind_of(i) == Wilds.TREE:
			game.wilds.strike(i, me, float(Weapons.FIST.work))
			_blunt(h.item)
			if kind != "fist":
				game.hud.toast("An axe chops a lot faster")
		else:
			Sfx.at("thump_metal" if kind != "fist" else "thump_stone", game.wilds.where(i), -10.0)
			game.hud.toast("You need a pickaxe for that")
		me.shake(0.12)
	elif p:
		if kind == "pickaxe":
			game.grid.ask_pry.rpc_id(1, p.id, float(t.work))
			_blunt(h.item)
			me.shake(0.12)
		else:
			Sfx.at("clang" if p.tier == Parts.METAL else "thump_" + Parts.TIERS[p.tier], p.centre(), -9.0)
	else:
		_bump(kind == "pickaxe")


## Tools wear out with every blow that lands.
func _blunt(id: String) -> void:
	if not Weapons.tooly(id):
		return
	var used: Array = wear.get_or_add(id, [])
	if used.is_empty():
		used.append(int(Weapons.TOOLS[id].uses))
	used[0] -= 1
	if used[0] > 0:
		return
	used.pop_front()
	Sfx.ui("snap", -3.0)
	if Fx.current:
		Fx.current.debris(me.rig.muzzle_at(hand_of(id)), Weapons.TOOLS[id].tier, 0.5)
	if me.pack.count(id) > 1:
		game.hud.toast("Your %s broke. Here is the next one" % Weapons.title(id).to_lower())
	else:
		game.hud.toast("Your %s broke! Craft a new one with %s" % [Weapons.title(id).to_lower(), Style.key_name("C")])
	game.ask_worn_out.rpc_id(1, id)


## Nothing in particular in the way: a wall, the ground, or thin air.
func _bump(hard := false) -> void:
	var from := me.global_position + Vector3(0, 1.0, 0)
	var dir := Vector3(-sin(me.yaw), 0, -cos(me.yaw))
	var wall := me.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 1.6, Player.MASK))
	if wall:
		Sfx.at("thump_stone" if hard else "thump_wood", wall.position, -8.0)
		if not _struck_thing(wall, 200.0) and Fx.current:
			Fx.current.impact(wall.position, wall.normal)


# ---------------------------------------------------------------------- bat and fruit
func swing() -> void:
	if _bat > 0.0:
		return
	_bat = 1.0 / float(Weapons.MELEE.rate)
	_bat_due = 0.15
	_busy = 0.3
	for h in hands:
		h.reload_left = 0.0
		h.due = -1.0
	_swing.rpc()


@rpc("authority", "call_local", "unreliable", 2)
func _swing() -> void:
	me.rig.swing()
	Sfx.at("swing", me.global_position + Vector3(0, 1.2, 0), -6.0)


func throw_fruit(h: Hand) -> void:
	if _throw > 0.0 or me.pack.count("grenade") <= 0:
		return
	_throw = 0.7
	_throw_due = 0.22
	_busy = 0.4
	_toss.rpc(h.i)


@rpc("authority", "call_local", "unreliable", 2)
func _toss(hand: int) -> void:
	if hand >= 0 and hand < 2:
		me.rig.throw_t = 0.0
		me.rig.throw_hand = hand


## How to throw something so that it comes down where the crosshair points. Far away it just flies as far as it goes.
func _lob(from: Vector3) -> Vector3:
	var to := me.sight_at - from
	var far := Vector2(to.x, to.z).length()
	if far > LOB or far < 0.5:
		return _aim_from(from) * LOB + Vector3(0, 3.6, 0)
	var t := maxf(far / LOB, 0.3)
	return Vector3(to.x / t, to.y / t + Game.FALL * 0.5 * t, to.z / t)


## Things that land a beat after the button press.
func _late(dt: float) -> void:
	if _throw_due >= 0.0:
		_throw_due -= dt
		if _throw_due < 0.0:
			var from := me.eye() - me.cam.global_basis.z * 0.35 + Vector3(0, 0.25, 0)
			var v := _lob(from)
			me.pack.use("grenade")
			game.launch.rpc("grenade", from, v, 1)
			Sfx.at("swing", from, -8.0, 1.3)
	if _bat_due >= 0.0:
		_bat_due -= dt
		if _bat_due < 0.0:
			if not _whack(float(Weapons.MELEE.damage), float(Weapons.MELEE.reach), float(Weapons.MELEE.arc), "bat"):
				_bump()


## Hits every zombie in front of us. Returns false if there was none.
func _whack(damage: float, reach: float, arc: float, noise: String) -> bool:
	var dir := Vector3(-sin(me.yaw), 0, -cos(me.yaw))
	var ids := PackedInt32Array()
	var parts := PackedByteArray()
	var dmgs := PackedFloat32Array()
	var best: Zombie = null
	for z in game.horde.zombies:
		if z.act == Zombie.RISE and z.act_t < z.act_len * 0.3:
			continue
		var o := z.position - me.global_position
		if absf(o.y) > 1.8:
			continue
		o.y = 0.0
		var l := o.length() - float(z.info.radius)
		if l > reach or o.normalized().dot(dir) < arc:
			continue
		ids.append(z.id)
		# a swing takes the head off if you look at it
		var head := z == me.sight_foe and me.sight_at.distance_to(z.head_at()) < 0.4 * z.scale.x
		parts.append(Foes.HEAD if head else Foes.BODY)
		dmgs.append(damage * pow(Foes.health_scale(maxi(game.wave, 1)), 0.62))
		z.hit_react(Foes.HEAD if head else Foes.BODY, dir, 1.4)
		if Fx.current:
			Fx.current.blood(z.middle(), dir, 0.9)
		game.horde.smack(z, z.position, 1)
		if best == null or l < best.position.distance_to(me.global_position):
			best = z
	if ids.is_empty():
		return false
	game.horde.hit.rpc_id(1, ids, parts, dmgs, (dir + Vector3(0, 0.25, 0)).normalized(), 1)
	game.hud.hit_mark(false)
	me.shake(0.3)
	Sfx.at("whack" if noise == "bat" else "chop", best.middle(), 0.0)
	if Fx.current:
		Fx.current.word(best.middle() + Vector3(0, 0.9, 0), "bat", Color(1.0, 0.85, 0.3), 1.1)
	for to in game.friends():
		_whacked.rpc_id(to, ids.slice(0, 16), best.middle(), dir, noise == "bat")
	return true


## How that looks and sounds to everyone else.
@rpc("authority", "call_remote", "unreliable", 2)
func _whacked(ids: PackedInt32Array, at: Vector3, dir: Vector3, blunt: bool) -> void:
	Sfx.at("whack" if blunt else "chop", at, -2.0)
	for id in ids.slice(0, 16):
		var z: Zombie = game.horde.by_id.get(id)
		if z:
			z.hit_react(Foes.BODY, dir, 1.4)
			if Fx.current:
				Fx.current.blood(z.middle(), dir, 0.9)
			game.horde.smack(z, z.position, 1)
