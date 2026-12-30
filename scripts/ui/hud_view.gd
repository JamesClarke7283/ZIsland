# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name HudView
extends Control
## Paints the in-game overlay in one go. Holds no state of its own beyond a few smoothed numbers.
## The hotbar and the hands are in HudHands.

const MAP_REACH := 62.0         ## metres from the centre of the small map to its rim
const WHY := {"kill": "Splat", "head": "Headshot", "arm": "Arm off", "leg": "Leg off", "plank": "Board", "wave": "Wave bonus", "coin": "Coins", "loot": "Loot", "skip": "Early bird", "help": "Rescue", "nuke": "Ka-boom", "bat": "Home run", "refund": "Refund", "wood": "Wood", "stone": "Stone", "metal": "Metal", "sale": "Sold", "trade": "Trade"}

var hud: Hud
var game: Game
var _hp := 1.0
var _ghost := 1.0
var _points := 0.0
var _pop := 0.0
var _points_was := 0
var _clock := 0.0
var _stuff := {}               ## wood, stone, metal -> [what it was, how much it pops]


func _process(dt: float) -> void:
	_clock += dt
	var me := game.me
	if me == null or not visible:
		return
	var want := clampf(me.hp / me.max_hp, 0.0, 1.0)
	_hp = lerpf(_hp, want, 1.0 - exp(-18.0 * dt))
	_ghost = maxf(move_toward(_ghost, want, dt * 0.45), _hp)
	var p := game.points(me.id)
	if p != _points_was:
		_pop = 1.0 if p > _points_was else -1.0
		_points_was = p
	_pop = move_toward(_pop, 0.0, dt * 4.0)
	_points = lerpf(_points, p, 1.0 - exp(-12.0 * dt))
	if absf(_points - p) < 1.0:
		_points = p
	for what: String in Game.STUFF:
		var n := game.have(me.id, what)
		var s: Array = _stuff.get_or_add(what, [n, 0.0])
		if s[0] != n:
			s[1] = 1.0 if n > s[0] else -1.0
			s[0] = n
		s[1] = move_toward(s[1], 0.0, dt * 3.5)
	queue_redraw()


func _draw() -> void:
	var me := game.me
	if me == null or me.arsenal == null or me.cam == null:
		return
	if hud.map_open:
		_big_map(me)
		return
	var scoped := me.scoped() and not hud.busy()
	if scoped:
		_scope_lines()
	_teammates(me)
	_hurt_arrows(me)
	if not scoped:
		_crosshair(me)
	_hit_mark()
	_gains()
	_wave_card()
	_points_card(me)
	_goals(me)
	if hud.board() == null:
		_health(me)
	_small_map(me)
	_powers()
	_boss()
	_target(me)
	_prompt(me)
	_offer()
	_toasts()
	_headline()
	_fallen(me)
	if hud.board_open:
		_board()
	if Settings.values.show_fps:
		Style.text(self, "body", Vector2(24, size.y - 14), "%d fps   gpu %.1f ms   3D %d%%" % [Engine.get_frames_per_second(), Settings.gpu_ms, int(get_viewport().scaling_3d_scale * 100)], 22, Style.CREAM, -1, 6)


# ------------------------------------------------------------------------------- corners
func _heart(c: Vector2, r: float, colour: Color) -> void:
	var p := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		p.append(c + Vector2(16.0 * pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))) * r / 16.0)
	var ring := p.duplicate()
	ring.append(p[0])
	draw_polyline(ring, Style.INK, r * 0.42, true)
	draw_colored_polygon(p, colour)
	draw_circle(c + Vector2(-r * 0.42, -r * 0.42), r * 0.18, Color(1, 1, 1, 0.75), true, -1.0, true)


func _health(me: Player) -> void:
	var y := size.y - 74.0
	var w := 330.0 + maxf(me.max_hp - 100.0, 0.0) * 0.8
	var c := Style.CORAL.lerp(Style.SUN, smoothstep(0.2, 0.5, _hp)).lerp(Style.SLIME, smoothstep(0.5, 0.85, _hp))
	Style.meter(self, Rect2(104, y - 18, w, 38), _hp, c, Color("#16092b"), _ghost)
	var beat := 1.0 + (0.12 * maxf(sin(_clock * 9.0), 0.0) if _hp < 0.35 else 0.03 * sin(_clock * 3.0))
	_heart(Vector2(74, y), 34.0 * beat, Style.CORAL)
	Style.text(self, "fat", Vector2(104 + w * 0.5, y + 12), "%d" % ceili(me.hp), 32, Style.CREAM, 0, 10)
	if me.stamina < 0.995:
		Style.meter(self, Rect2(112, y + 34, 240, 11), me.stamina, Style.SKY if me.stamina > 0.22 else Style.CORAL)
	# what there is to build with
	for i in Game.STUFF.size():
		var what: String = Game.STUFF[i]
		var pop: float = _stuff[what][1] if _stuff.has(what) else 0.0
		var at := Vector2(74.0 + i * 148.0, y - 64.0)
		Style.picture(self, what, at, 58.0 * (1.0 + 0.25 * maxf(pop, 0.0)))
		var n := Style.commas(game.have(me.id, what))
		var px := Style.fit("fat", n, int(38 * (1.0 + 0.2 * maxf(pop, 0.0))), 84.0)
		Style.text(self, "fat", at + Vector2(34, px * 0.37), n, px, Style.CREAM.lerp(Style.SLIME if pop > 0.0 else Style.CORAL, absf(pop)), -1, maxi(px * 11 / 38, 8))
	for i in mini(me.ducks, 4):
		Style.picture(self, "duck", Vector2(78 + i * 60, y - 138), 62)


func _wave_card() -> void:
	var night := game.phase == Game.NIGHT
	var icon := "z_boss" if Foes.is_boss_wave(game.wave) and night else "z_walker"
	if night:
		Style.picture(self, icon, Vector2(86, 84), 128, Color.WHITE, sin(_clock * 2.0) * 0.06)
		Style.text(self, "fat", Vector2(154, 84), "WAVE %d" % game.wave, 58, Style.SLIME, -1, 14)
		var r := Rect2(158, 104, 250, 22)
		Style.meter(self, r, float(game.foes_left) / game.foes_total, Style.CORAL)
		Style.text(self, "body", Vector2(r.position.x + 125, 124), "%d left" % game.foes_left, 24, Style.CREAM, 0, 8)
	else:
		_sunny(Vector2(86, 84), 34.0)
		Style.text(self, "fat", Vector2(154, 104), "DAY %d" % game.wave, 58, Style.SUN, -1, 14)
	if game.phase == Game.PREP:
		var s := ceili(game.left)
		var hurry := s <= 10
		var k := 1.0 + (0.08 * maxf(0.0, 1.0 - fmod(_clock, 1.0) * 3.0) if hurry else 0.0)
		Style.text(self, "fat", Vector2(size.x * 0.5, 92), "%d:%02d" % [s / 60, s % 60], int(72 * k), Style.CORAL if hurry else Style.CREAM, 0, 16)
		if s > 3 and hud.offers.is_empty():
			Style.tokens(self, Vector2(size.x * 0.5, 138), "[N]  Bring on the night  (+%d)" % game.early_tip(), 26)
	elif night and game.foes_left <= 3 and game.foes_left > 0 and game.horde.boss == null:
		Style.text(self, "fat", Vector2(size.x * 0.5, 84), "LAST ONES!", 44, Style.SUN, 0, 12)


func _sunny(c: Vector2, r: float) -> void:
	for ring in 2:
		for i in 10:
			var a := TAU * i / 10.0 + _clock * 0.25
			var d := Vector2(cos(a), sin(a))
			var n := Vector2(-d.y, d.x)
			var g := 5.0 if ring == 0 else 0.0
			draw_colored_polygon(PackedVector2Array([c + d * (r * 1.62 + g * 1.4), c + d * r * 1.08 + n * (r * 0.30 + g), c + d * r * 1.08 - n * (r * 0.30 + g)]), Style.INK if ring == 0 else Style.ORANGE)
	draw_circle(c, r + 6, Style.INK, true, -1.0, true)
	draw_circle(c, r, Style.SUN, true, -1.0, true)
	draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.28, Color(1, 1, 1, 0.6), true, -1.0, true)


func _points_card(me: Player) -> void:
	var y := 218.0
	Style.picture(self, "pk_coin", Vector2(76, y - 20), 76, Color.WHITE, 0.0)
	var col := Style.SUN.lerp(Style.SLIME if _pop > 0.0 else Style.CORAL, absf(_pop))
	Style.text(self, "fat", Vector2(122, y), Style.commas(int(_points)), int(54 * (1.0 + 0.16 * maxf(_pop, 0.0))), col, -1, 14)
	var s: Dictionary = game.stats.get(me.id, {})
	if not s.is_empty():
		Style.text(self, "body", Vector2(124, y + 36), "Score %s   ·   Best %s" % [Style.commas(s.score), Style.commas(maxi(Best.score, s.score))], 24, Style.CREAM, -1, 8)
	var i := 0
	for p in game.everyone():
		if p == me:
			continue
		var py := y + 92.0 + i * 62.0
		var c := game.marker(p.id)
		draw_circle(Vector2(66, py - 6), 15, Style.INK, true, -1.0, true)
		draw_circle(Vector2(66, py - 6), 10, c, true, -1.0, true)
		Style.text(self, "body", Vector2(92, py - 6), p.title(), 26, Style.CREAM, -1, 8)
		if p.life == Player.ALIVE:
			Style.meter(self, Rect2(94, py + 4, 170, 12), p.hp / p.max_hp, c)
		else:
			Style.text(self, "fat", Vector2(94, py + 24), "HELP!" if p.life == Player.DOWN else "OUT", 24, Style.CORAL, -1, 8)
		i += 1


# --------------------------------------------------------------------------------- maps
func _map_pos(me: Player, c: Vector2, r: float, at: Vector3, pin := false) -> Vector3:
	var dx := at.x - me.global_position.x
	var dz := at.z - me.global_position.z
	var cy := cos(me.yaw)
	var sy := sin(me.yaw)
	var p := Vector2(dx * cy - dz * sy, dx * sy + dz * cy) / MAP_REACH
	var l := p.length()
	if l > 0.93:
		if not pin:
			return Vector3(0, 0, -1)
		p = p / l * 0.93
	return Vector3(c.x + p.x * r, c.y + p.y * r, 1.0)


func _small_map(me: Player) -> void:
	if not hud.map_disc.visible:
		return
	var c := Vector2(size.x - 167, 165)
	var r := 125.0
	draw_arc(c, r + 3, 0, TAU, 64, Style.INK, 12.0, true)
	draw_arc(c, r + 3, 0, TAU, 64, Style.CREAM, 4.0, true)
	for v: Array in Island.data.marks.vending:
		var q := _map_pos(me, c, r, Vector3(v[0], 0, v[2]))
		if q.z > 0.0:
			_blip(Vector2(q.x, q.y), 7.0, Style.PINK)
	for i in game.wilds.deposits():
		if game.wilds.gone.has(i):
			continue
		var at := game.wilds.foot(i)
		if absf(at.x - me.global_position.x) < MAP_REACH and absf(at.z - me.global_position.z) < MAP_REACH:
			var q := _map_pos(me, c, r, at)
			if q.z > 0.0:
				Style.picture(self, Wilds.GIVES[game.wilds.kind_of(i)], Vector2(q.x, q.y), 20)
	for p: Piece in game.grid.vendors:
		var q := _map_pos(me, c, r, p.position)
		if q.z > 0.0:
			_blip(Vector2(q.x, q.y), 7.0, Style.PINK)
	for b in game.loot.boxes:
		if b.open:
			continue
		var pin: bool = b.kind == "parcel"
		var q := _map_pos(me, c, r, b.at, pin)
		if q.z > 0.0:
			if pin:
				_blip(Vector2(q.x, q.y), 9.0 + 3.0 * absf(sin(_clock * 4.0)), Style.CORAL)
			elif (b.at as Vector3).distance_squared_to(me.global_position) < 2600.0:
				_blip(Vector2(q.x, q.y), 6.5 if b.kind == "chest" else 4.5, Style.SUN if b.kind == "chest" else Style.WOOD)
	for id: int in game.loot.drops:
		var q := _map_pos(me, c, r, game.loot.drops[id].at)
		if q.z > 0.0:
			_blip(Vector2(q.x, q.y), 6.0, Loot.DROPS[game.loot.drops[id].kind].colour)
	var few := game.phase == Game.NIGHT and game.foes_left <= 4
	for z in game.horde.zombies:
		var q := _map_pos(me, c, r, z.position, few or z.kind == Foes.BOSS)
		if q.z > 0.0:
			if z.kind == Foes.BOSS:
				Style.picture(self, "z_boss", Vector2(q.x, q.y), 46)
			else:
				_blip(Vector2(q.x, q.y), 6.5 if z.kind == Foes.BRUTE else 5.0, Style.CORAL)
	var h := _map_pos(me, c, r, Vector3(0, 0, 88.5), true)
	_house(Vector2(h.x, h.y), 13.0)
	for p in game.everyone():
		if p != me and p.life != Player.DEAD:
			var q := _map_pos(me, c, r, p.global_position, true)
			_blip(Vector2(q.x, q.y), 8.0 if p.life == Player.ALIVE or fmod(_clock, 0.5) < 0.25 else 13.0, game.marker(p.id))
	arrow(self, c, 0.0, 14.0, Style.CREAM)
	var t := hud.place()
	var fade := 1.0 - smoothstep(3.5, 4.5, hud.place_t)
	if t != "":
		Style.text(self, "fat", Vector2(c.x, c.y + r + 42), t, 26, Style.CREAM, 0, 8)
	if fade > 0.0 and hud.headline.is_empty() and hud.place_t > 0.1:
		Style.text(self, "fat", Vector2(size.x * 0.5, size.y * 0.24), t, 64, Color(Style.CREAM, fade * smoothstep(0.1, 0.5, hud.place_t)), 0, 16)


func _blip(p: Vector2, r: float, c: Color) -> void:
	draw_circle(p, r + 2.5, Style.INK, true, -1.0, true)
	draw_circle(p, r, c, true, -1.0, true)


static func arrow(on: CanvasItem, p: Vector2, turn: float, r: float, c: Color) -> void:
	var s := PackedVector2Array([Vector2(0, -r), Vector2(r * 0.72, r * 0.8), Vector2(0, r * 0.42), Vector2(-r * 0.72, r * 0.8)])
	for i in s.size():
		s[i] = p + s[i].rotated(turn)
	var ring := s.duplicate()
	ring.append(s[0])
	on.draw_polyline(ring, Style.INK, 8.0, true)
	on.draw_colored_polygon(PackedVector2Array([s[0], s[1], s[2]]), c)
	on.draw_colored_polygon(PackedVector2Array([s[0], s[2], s[3]]), c.darkened(0.12))


func _house(p: Vector2, r: float) -> void:
	var roof := PackedVector2Array([p + Vector2(0, -r * 1.15), p + Vector2(r * 1.15, -r * 0.05), p + Vector2(-r * 1.15, -r * 0.05)])
	var wall := Rect2(p + Vector2(-r * 0.75, -r * 0.1), Vector2(r * 1.5, r * 0.95))
	draw_rect(wall.grow(4), Style.INK)
	var ring := roof.duplicate()
	ring.append(roof[0])
	draw_polyline(ring, Style.INK, 8.0, true)
	draw_rect(wall, Style.CREAM)
	draw_colored_polygon(roof, Style.CORAL)
	draw_rect(Rect2(p + Vector2(-r * 0.2, r * 0.25), Vector2(r * 0.4, r * 0.6)), Style.WOOD_DARK)


func _big_map(me: Player) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Style.INK, 0.78))
	var s := minf(size.y - 120.0, 980.0)
	var o := Vector2((size.x - s) * 0.5, (size.y - s) * 0.5 + 10.0)
	var view := Rect2(48, 34, 416, 416)       # the part of the painting that holds the island
	Style.card(self, Rect2(o, Vector2(s, s)).grow(14), Style.CREAM, 26, 7)
	draw_texture_rect_region(hud.map_disc.texture, Rect2(o, Vector2(s, s)), Rect2(view.position * hud.map_disc.texture.get_width() / 512.0, view.size * hud.map_disc.texture.get_width() / 512.0))
	var to := func(at: Vector3) -> Vector2: return o + (Vector2(at.x + 256.0, at.z + 256.0) - view.position) / view.size * s
	for i in game.wilds.deposits():
		if not game.wilds.gone.has(i):
			Style.picture(self, Wilds.GIVES[game.wilds.kind_of(i)], to.call(game.wilds.foot(i)), 21)
	for b in game.loot.boxes:
		if not b.open and (b.kind != "crate" or (b.at as Vector3).distance_squared_to(me.global_position) < 3600.0):
			_blip(to.call(b.at), 8.0 if b.kind == "chest" else 12.0 + 4.0 * absf(sin(_clock * 4.0)) if b.kind == "parcel" else 5.0, Style.SUN if b.kind == "chest" else Style.CORAL if b.kind == "parcel" else Style.WOOD)
	for v: Array in Island.data.marks.vending:
		_blip(to.call(Vector3(v[0], 0, v[2])), 9.0, Style.PINK)
	for p: Piece in game.grid.vendors:
		_blip(to.call(p.position), 9.0, Style.PINK)
	for z in game.horde.zombies:
		_blip(to.call(z.position), 5.0, Style.CORAL)
	for z: Array in Island.data.marks.zones:
		Style.text(self, "fat", to.call(Vector3(z[1], 0, z[2])) + Vector2(0, -16), z[0], 24, Style.CREAM, 0, 8)
	_house(to.call(Vector3(0, 0, 88.5)), 17.0)
	for p in game.everyone():
		if p.life != Player.DEAD:
			arrow(self, to.call(p.global_position), -p.yaw, 18.0, Style.CREAM if p == me else game.marker(p.id))
	Style.text(self, "fat", Vector2(size.x * 0.5, 54), "Z-ISLAND", 54, Style.SUN, 0, 14)
	var ky := size.y * 0.5 - 114.0
	for k: Array in [["stone", "Stone"], ["metal", "Metal ore"], [Style.PINK, "Brain-O-Matic"], [Style.SUN, "Chest"], [Style.WOOD, "Crate"], [Style.CORAL, "Zombie / airdrop"]]:
		if k[0] is String:
			Style.picture(self, k[0], Vector2(o.x + s + 60, ky), 34)
		else:
			_blip(Vector2(o.x + s + 60, ky), 10.0, k[0])
		Style.text(self, "body", Vector2(o.x + s + 84, ky + 9), k[1], 26, Style.CREAM, -1, 8)
		ky += 48.0
	Style.tokens(self, Vector2(o.x + s + 100, ky + 40), "[M]  Close", 26)


# ------------------------------------------------------------------------------- middle
func _crosshair(me: Player) -> void:
	if me.life == Player.DEAD or hud.busy():
		return
	var c := size * 0.5
	var a := me.arsenal
	if me.builder.on or a.gun == "":
		if not me.builder.on:
			draw_arc(c, 15.0, 0, TAU, 28, Style.INK, 8.0, true)
			draw_arc(c, 15.0, 0, TAU, 28, Style.CORAL if me.sight_foe else Style.CREAM, 3.5, true)
		draw_circle(c, 6.0, Style.INK, true, -1.0, true)
		draw_circle(c, 3.5, Style.CREAM, true, -1.0, true)
		return
	var gap := tan(deg_to_rad(a.spread())) / tan(deg_to_rad(me.cam.fov * 0.5)) * size.y * 0.5
	gap = clampf(gap, 7.0, 170.0)
	var hot := Style.CORAL if me.sight_foe else Style.CREAM
	var kind: String = Weapons.DATA[a.gun].kind
	if me.sprinting:
		hot.a = 0.45
	if kind == "pellets" or kind == "flame":
		for w: Array in [[10.0, Color(Style.INK, hot.a)], [4.5, hot]]:
			for i in 4:
				var m := PI * 0.25 + i * PI * 0.5
				draw_arc(c, gap + 5.0, m - 0.42, m + 0.42, 10, w[1], w[0], true)
	else:
		for w: Array in [[10.0, Color(Style.INK, hot.a), 2.0], [4.5, hot, 0.0]]:
			for i in 4:
				var d := Vector2.RIGHT.rotated(i * PI * 0.5)
				draw_line(c + d * (gap + 1.0 - w[2]), c + d * (gap + 15.0 + w[2]), w[1], w[0], true)
	draw_circle(c, 4.5, Color(Style.INK, hot.a), true, -1.0, true)
	draw_circle(c, 2.3, hot, true, -1.0, true)


func _scope_lines() -> void:
	var c := size * 0.5
	var r := size.y * 0.43
	for i in 4:
		var d := Vector2.RIGHT.rotated(i * PI * 0.5)
		draw_line(c + d * 16.0, c + d * r, Color(0, 0, 0, 0.85), 2.5, true)
		draw_line(c + d * r * 0.55, c + d * r, Color(0, 0, 0, 0.9), 8.0, true)
	draw_circle(c, 3.0, Style.CORAL, true, -1.0, true)


func _hit_mark() -> void:
	var m := hud.mark
	var life := 0.34 if m.kill else 0.2
	if m.t > life:
		return
	var k: float = 1.0 - m.t / life
	var c := size * 0.5
	var col := Style.SUN if m.head else Style.CORAL if m.kill else Style.CREAM
	if m.soft:
		col.a = 0.5
	var r := 13.0 + (1.0 - k) * (16.0 if m.kill else 8.0)
	var l := 20.0 if m.kill else 13.0
	for w: Array in [[11.0, Style.INK], [5.5, col]]:
		for i in 4:
			var d := Vector2.RIGHT.rotated(PI * 0.25 + i * PI * 0.5)
			draw_line(c + d * r, c + d * (r + l), Color(w[1], minf(k * 2.0, 1.0) * (w[1] as Color).a), w[0], true)


func _hurt_arrows(me: Player) -> void:
	for a in hud.arrows:
		var o: Vector3 = a.from - me.global_position
		var t := atan2(o.x * cos(me.yaw) - o.z * sin(me.yaw), -(o.x * sin(me.yaw) + o.z * cos(me.yaw)))
		var fade := 1.0 - a.age / 1.1 as float
		var c := size * 0.5
		var d := Vector2(sin(t), -cos(t))
		var n := Vector2(-d.y, d.x)
		var r := 210.0 - 24.0 * fade
		var p := PackedVector2Array([c + d * (r + 46.0), c + d * r + n * 46.0, c + d * (r + 14.0), c + d * r - n * 46.0])
		draw_colored_polygon(PackedVector2Array([p[0] + d * 9, p[1] + n * 8 - d * 5, p[2] - d * 6]), Color(Style.INK, fade))
		draw_colored_polygon(PackedVector2Array([p[0] + d * 9, p[2] - d * 6, p[3] - n * 8 - d * 5]), Color(Style.INK, fade))
		draw_colored_polygon(PackedVector2Array([p[0], p[1], p[2]]), Color(Style.CORAL, fade))
		draw_colored_polygon(PackedVector2Array([p[0], p[2], p[3]]), Color(Style.CORAL, fade))


func _gains() -> void:
	var y := size.y * 0.5 + 6.0
	for i in range(hud.gains.size() - 1, -1, -1):
		var g := hud.gains[i]
		var fade := 1.0 - smoothstep(1.0, 1.5, g.age)
		var pop := 1.0 + 0.5 * exp(-g.age * 16.0)
		var hot: bool = g.why in ["head", "wave", "nuke", "help"]
		var x := size.x * 0.5 + 92.0
		if g.why in Game.STUFF:
			Style.picture(self, g.why, Vector2(x + 14, y - 12), 40 * pop, Color(1, 1, 1, fade))
			Style.text(self, "fat", Vector2(x + 38, y), "+%d" % g.n, int(32 * pop), Color(Style.STUFF[g.why], fade), -1, 9)
			y -= 40.0
			continue
		var w := Style.text(self, "fat", Vector2(x, y), "+%d" % g.n, int((36 if hot else 30) * pop), Color(Style.SUN if hot else Style.CREAM, fade), -1, 9)
		Style.text(self, "body", Vector2(x + w + 12, y - 2), WHY.get(g.why, ""), 22, Color(Style.CREAM, fade * 0.9), -1, 7)
		y -= 40.0
	if not hud.combo_word.is_empty():
		var k := hud.combo_word
		var s := 1.0 + 0.7 * exp(-k.age * 9.0) * cos(k.age * 20.0) as float
		draw_set_transform(Vector2(size.x * 0.5, size.y * 0.33), -0.05, Vector2.ONE * s)
		Style.text(self, "comic", Vector2.ZERO, k.text, k.size, Color(Style.SUN, 1.0 - smoothstep(1.2, 1.6, k.age)), 0, 20)
		draw_set_transform(Vector2.ZERO)


## Right under the crosshair: what is wrong with a building spot, how much of a tree is left, how loose a wall is.
func _target(me: Player) -> void:
	if hud.busy() or me.life != Player.ALIVE:
		return
	var c := Vector2(size.x * 0.5, size.y * 0.5 + 66.0)
	var b := me.builder
	var a := me.arsenal
	if b.on:
		if b.why != "":
			var shiver := sin(b.nope * 60.0) * 9.0 * maxf(b.nope, 0.0) / 0.35
			Style.text(self, "body", c + Vector2(shiver, 0), b.why, 28, Style.CORAL, 0, 9)
		elif b.better:
			Style.text(self, "body", c, "Swap it for %s" % Parts.TIERS[b.tier], 28, Style.SKY, 0, 9)
		return
	if a.gun != "" and me.sight_foe or game.wilds.size() == 0 and me.loose == null:
		return
	if me.quarry >= 0 and not game.wilds.gone.has(me.quarry):
		var w := game.wilds
		var k := w.kind_of(me.quarry)
		Style.text(self, "body", c, w.title(me.quarry), 26, Style.CREAM, 0, 8)
		Style.meter(self, Rect2(c.x - 95, c.y + 14, 190, 13), w.share(me.quarry), Style.STUFF[Wilds.GIVES[k]])
		if k != Wilds.TREE and not a.hands[a.sel].item.begins_with("pickaxe"):
			var other := a.hands[1 - a.sel].item.begins_with("pickaxe")
			Style.text(self, "body", c + Vector2(0, 58), "Use the pickaxe" if other else "Take a pickaxe in hand", 25, Style.SUN, 0, 8)
	elif me.loose and is_instance_valid(me.loose):
		var k := game.grid.looseness(me.loose)
		Style.text(self, "body", c, "Knock it loose to take it back" if k <= 0.0 else me.loose.title(), 25, Style.CREAM, 0, 8)
		if k > 0.0:
			Style.meter(self, Rect2(c.x - 95, c.y + 14, 190, 13), 1.0 - k, Style.SKY)


func _prompt(me: Player) -> void:
	if hud.busy() or me.life != Player.ALIVE or me.focus.is_empty():
		return
	var c := Vector2(size.x * 0.5, size.y * 0.69)
	Style.tokens(self, c, me.focus.text, 32)
	if me.hold_t > 0.0:
		Style.meter(self, Rect2(c.x - 120, c.y + 30, 240, 14), me.hold_t, Style.SLIME)


## The first steps, ticked off one by one. Gone after the first sundown.
func _goals(me: Player) -> void:
	if hud.goals_t <= 0.0 or hud.busy():
		return
	var x := 46.0 - (1.0 - smoothstep(0.0, 1.0, hud.goals_t)) * 520.0
	var y := 330.0 + (game.player_count() - 1) * 62.0
	Style.card(self, Rect2(x, y, 410, 70 + Hud.GOALS.size() * 42), Color(Style.NIGHT, 0.82), 20, 4, Style.INK, 4)
	Style.text(self, "fat", Vector2(x + 24, y + 44), "Before sundown", 28, Style.SUN, -1, 8)
	for i in Hud.GOALS.size():
		var g: Array = Hud.GOALS[i]
		var did := hud.done.has(g[0])
		var at := Vector2(x + 40, y + 84 + i * 42)
		draw_circle(at, 13.0, Style.INK, true, -1.0, true)
		draw_circle(at, 9.5, Style.SLIME if did else Color("#5d469b"), true, -1.0, true)
		if did:
			draw_polyline(PackedVector2Array([at + Vector2(-5, 0), at + Vector2(-1, 5), at + Vector2(7, -6)]), Style.INK, 4.0, true)
		Style.tokens(self, at + Vector2(26, 9), g[1], 23, Color(Style.CREAM, 0.5) if did else Style.CREAM, -1)


## Somebody wants to trade. The trading panel shows it by itself.
func _offer() -> void:
	if hud.offers.is_empty() or hud.trade.visible:
		return
	var o := hud.offers[0]
	var r := Rect2(Vector2(size.x - 34.0 - 470.0, 366), SlotArt.offer_size(hud.game, o))
	SlotArt.offer(self, r, hud.game, o)
	Style.tokens(self, Vector2(r.get_center().x, r.end.y - 26), "[Y] Accept        [N] Decline", 27)


func _toasts() -> void:
	var y := size.y * 0.77
	for i in range(hud.toasts.size() - 1, -1, -1):
		var t := hud.toasts[i]
		var fade := smoothstep(0.0, 0.12, t.age) * (1.0 - smoothstep(3.1, 3.6, t.age))
		var w := Style.width("body", t.text, 28) + 64.0
		var r := Rect2(size.x * 0.5 - w * 0.5, y - 36.0 + (1.0 - smoothstep(0.0, 0.18, t.age)) * 24.0, w, 54)
		Style.card(self, r, Color(Style.NIGHT, 0.92 * fade), 22, 4, Color(Style.INK, fade), 0)
		draw_string(Style.font(), r.position + Vector2(32, 37), t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(Style.CREAM, fade))
		y -= 64.0


func _headline() -> void:
	var h := hud.headline
	if h.is_empty():
		return
	var t: float = h.age
	var k := smoothstep(0.0, 0.22, t)
	var out := smoothstep(3.5, 4.2, t)
	var y := size.y * 0.26
	var a := k * (1.0 - out)
	var cx := size.x * 0.5
	var w := maxf(Style.width("fat", h.title, 128), Style.width("body", h.sub, 38)) * 0.5 + 130.0
	w *= lerpf(0.4, 1.0, k)
	var s := PackedVector2Array([Vector2(cx - w + 36, y - 118), Vector2(cx + w, y - 132), Vector2(cx + w - 40, y + 68), Vector2(cx - w, y + 78)])
	draw_colored_polygon(s, Color(Style.INK, 0.82 * a))
	var line := PackedVector2Array([s[0] + Vector2(12, 10), s[1] + Vector2(-16, 12)])
	draw_polyline(line, Color(h.colour, a), 7.0, true)
	draw_polyline(PackedVector2Array([s[3] + Vector2(16, -12), s[2] + Vector2(-14, -12)]), Color(h.colour, a), 7.0, true)
	var pop := 1.0 + 0.6 * exp(-t * 10.0) * cos(t * 18.0)
	draw_set_transform(Vector2(cx, y - 6), -0.018, Vector2.ONE * pop)
	Style.text(self, "fat", Vector2.ZERO, h.title, 128, Color(h.colour, a), 0, 26)
	draw_set_transform(Vector2.ZERO)
	Style.text(self, "body", Vector2(cx, y + 48), h.sub, 38, Color(Style.CREAM, a), 0, 10)


func _powers() -> void:
	var list := []
	if game.insta_kill > 0.0:
		list.append(["pk_insta", game.insta_kill, 20.0])
	if game.double_up > 0.0:
		list.append(["pk_double", game.double_up, 25.0])
	var x := size.x * 0.5 - (list.size() - 1) * 62.0
	var y := 206.0
	for p: Array in list:
		var c := Vector2(x, y)
		if p[1] > 5.0 or fmod(p[1], 0.4) > 0.16:
			draw_circle(c, 48, Style.INK, true, -1.0, true)
			draw_circle(c, 42, Style.GRAPE, true, -1.0, true)
			draw_arc(c, 42, -PI * 0.5, -PI * 0.5 + TAU * p[1] / p[2], 40, Style.SUN, 7.0, true)
			Style.picture(self, p[0], c, 72)
			Style.text(self, "fat", c + Vector2(0, 62), str(ceili(p[1])), 28, Style.CREAM, 0, 9)
		x += 124.0


func _boss() -> void:
	if game.horde.boss == null or not is_instance_valid(game.horde.boss):
		return
	var w := 720.0
	var x := size.x * 0.5 - w * 0.5
	Style.meter(self, Rect2(x, 92, w, 30), game.horde.boss_ratio, Style.CORAL)
	Style.picture(self, "z_boss", Vector2(x - 12, 96), 118, Color.WHITE, sin(_clock * 3.0) * 0.07)
	Style.text(self, "fat", Vector2(size.x * 0.5, 78), "CAPTAIN ROTBEARD", 40, Style.CREAM, 0, 12)


# --------------------------------------------------------------------------- other people
func _teammates(me: Player) -> void:
	for p in game.everyone():
		if p == me or p.life == Player.DEAD or me.cam == null:
			continue
		var at := p.global_position + Vector3(0, 2.1 if p.life == Player.ALIVE else 1.2, 0)
		if me.cam.is_position_behind(at):
			continue
		var q := me.cam.unproject_position(at)
		var d := at.distance_to(me.cam.global_position)
		var c := game.marker(p.id)
		var s := int(clampf(34.0 - d * 0.35, 20.0, 32.0))
		Style.text(self, "body", q, p.title() + ("   %d m" % int(d) if d > 25.0 else ""), s, c, 0, 8)
		if p.life == Player.DOWN:
			var k := 0.5 + 0.5 * sin(_clock * 8.0)
			Style.text(self, "fat", q + Vector2(0, -36), "HELP!", 38, Style.CORAL.lerp(Style.CREAM, k), 0, 11)
			Style.meter(self, Rect2(q.x - 60, q.y + 14, 120, 10), p.helped if p.helped > 0.0 else p.bleed / Player.BLEED, Style.SLIME if p.helped > 0.0 else Style.CORAL)
		else:
			arrow(self, q + Vector2(0, 16), PI, 8.0, c)


func _fallen(me: Player) -> void:
	if me.life == Player.ALIVE:
		return
	var c := Vector2(size.x * 0.5, size.y * 0.5)
	if me.life == Player.DOWN:
		Style.text(self, "fat", c + Vector2(0, 150), "YOU'RE DOWN!", 76, Style.CORAL, 0, 18)
		if game.player_count() > 1:
			Style.text(self, "body", c + Vector2(0, 198), "Being picked up!" if me.helped > 0.0 else "Keep shooting. A teammate can pick you up", 30, Style.CREAM, 0, 9)
			Style.meter(self, Rect2(c.x - 200, c.y + 222, 400, 20), me.helped if me.helped > 0.0 else me.bleed / Player.BLEED, Style.SLIME if me.helped > 0.0 else Style.CORAL)
	else:
		Style.text(self, "fat", c + Vector2(0, 220), "OUT UNTIL SUNRISE", 60, Style.CORAL, 0, 16)
		if me.watching:
			Style.text(self, "body", c + Vector2(0, 262), "Watching " + me.watching.title(), 30, Style.CREAM, 0, 9)


func _board() -> void:
	var list := game.everyone()
	list.sort_custom(func(a: Player, b: Player) -> bool: return game.stats.get(a.id, {}).get("score", 0) > game.stats.get(b.id, {}).get("score", 0))
	var w := 1080.0
	var h := 130.0 + list.size() * 62.0
	var o := Vector2((size.x - w) * 0.5, size.y * 0.5 - h * 0.5)
	Style.card(self, Rect2(o, Vector2(w, h)), Color(Style.NIGHT, 0.95), 26, 6)
	var cols := [["SURVIVOR", 70.0, -1], ["SCORE", 520.0, 1], ["POINTS", 680.0, 1], ["SPLATS", 820.0, 1], ["HEADS", 940.0, 1], ["DOWNS", 1050.0, 1]]
	for c: Array in cols:
		Style.text(self, "fat", o + Vector2(c[1], 58), c[0], 26, Style.SUN, c[2], 7)
	var y := 118.0
	for p in list:
		var s: Dictionary = game.stats.get(p.id, Game._blank())
		draw_circle(o + Vector2(42, y - 10), 13, game.marker(p.id), true, -1.0, true)
		var row := [p.title(), Style.commas(s.score), Style.commas(s.points), str(s.kills), str(s.heads), str(s.downs)]
		for i in 6:
			Style.text(self, "body", o + Vector2(cols[i][1], y), row[i], 30, Style.CREAM, cols[i][2], 0)
		y += 62.0
