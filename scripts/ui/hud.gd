# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Hud
extends CanvasLayer
## Everything drawn over the game: meters, map, hotbar, key hints, and the panels that pop up.

signal quit_to_menu

var game: Game
var view: HudView
var screen: ColorRect
var map_disc: TextureRect
var shop: Shop
var bag: Bag
var trade: Trade
var boards: Array[SlotBoard] = []
var panel: Control             ## whichever menu is on top (pause, settings, results)
var map_open := false
var board_open := false

# short-lived messages, drawn by HudView
var toasts: Array[Dictionary] = []
var gains: Array[Dictionary] = []
var arrows: Array[Dictionary] = []
var headline := {}
var mark := {t = 9.0, head = false, kill = false, soft = false}
var combo_word := {}
var hurt := 0.0
var _heart := 0.0
var _tock := 0
var white := Color(1, 1, 1, 0)
var offers: Array[Dictionary] = []      ## what friends want to trade with us: {by, no, give, want, left}
var done := {}                 ## first steps already taken, see GOALS
var goals_t := 0.0             ## fades the list of first steps out
var _answered := 9.0
var _screen_mat: ShaderMaterial
var _map_mat: ShaderMaterial
var _place := ""
var place_t := 9.0
var _settle := 0.0

## What to do on the first day.
const GOALS := [["wood", "Chop a tree"], ["rock", "Mine stone or metal ore"], ["craft", "[C] Craft something"], ["built", "Hold it and click to build"], ["plank", "Build a window and board it up"]]


func _init() -> void:
	name = "Hud"
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	screen = ColorRect.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_mat = ShaderMaterial.new()
	_screen_mat.shader = load("res://shaders/ui_screen.gdshader")
	screen.material = _screen_mat
	add_child(screen)
	map_disc = TextureRect.new()
	map_disc.texture = load("res://assets/world/minimap.res")
	map_disc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_mat = ShaderMaterial.new()
	_map_mat.shader = load("res://shaders/ui_map.gdshader")
	_map_mat.set_shader_parameter("map", map_disc.texture)
	map_disc.material = _map_mat
	add_child(map_disc)
	view = HudView.new()
	view.hud = self
	view.game = game
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	var low := HudHands.new()
	low.hud = self
	low.game = game
	view.add_child(low)
	shop = Shop.new()
	bag = Bag.new()
	trade = Trade.new()
	boards = [shop, bag, trade]
	for b in boards:
		b.game = game
		add_child(b)


## The backpack, the shop or the trading table, if one of them is open.
func board() -> SlotBoard:
	for b in boards:
		if b.visible:
			return b
	return null


func busy() -> bool:
	if board() != null or panel != null or map_open:
		_settle = 0.12
		return true
	return _settle > 0.0          # the key that closed a panel must not reach the survivor


# ----------------------------------------------------------------------------- messages
func toast(s: String) -> void:
	for t in toasts:
		if t.text == s:
			t.age = minf(t.age, 0.3)
			return
	toasts.append({text = s, age = 0.0})
	if toasts.size() > 3:
		toasts.pop_front()


func banner(title: String, sub: String, colour: Color) -> void:
	headline = {title = title, sub = sub, colour = colour, age = 0.0}


func gain(n: int, why: String) -> void:
	for g in gains:
		if g.why == why and g.age < 0.35:
			g.n += n
			g.age = 0.0
			return
	if why in ["wood", "stone", "metal", "plank"]:
		done["rock" if why in ["stone", "metal"] else why] = true
	gains.append({n = n, why = why, age = 0.0})
	if gains.size() > 7:
		gains.pop_front()
	if why in ["coin", "wave", "skip", "loot"]:
		Sfx.ui("pick_coin", -9.0)


func hit_mark(head: bool, soft := false) -> void:
	if mark.kill and mark.t < 0.12:
		return
	mark = {t = 0.0, head = head, kill = false, soft = soft}


func kill_mark(head: bool) -> void:
	mark = {t = 0.0, head = head, kill = true, soft = false}
	Sfx.ui("kill", -10.0, 1.2 if head else 1.0, 0.05)


func combo(n: int) -> void:
	Sfx.ui("combo", -7.0, 1.0 + n * 0.01)
	combo_word = {text = {3: "TRIPLE SPLAT!", 5: "RAMPAGE!", 8: "ZOMBIE SMOOTHIE!", 12: "UNSTOPPABLE!", 20: "ISLAND LEGEND!"}[n], age = 0.0, size = 60 + n * 2}


func power_up(kind: String) -> void:
	banner(Loot.DROPS[kind].title.to_upper(), {"nuke": "Everybody gets splattered", "insta": "One shot, one splat. 20 seconds", "double": "All points doubled. 25 seconds", "max": "Every gun is full again"}[kind], Loot.DROPS[kind].colour)


func flash(c: Color) -> void:
	white = c


func hurt_from(from: Vector3, dmg: float) -> void:
	hurt = minf(hurt + dmg / 45.0 + 0.2, 1.0)
	arrows.append({from = from, age = 0.0})
	if arrows.size() > 6:
		arrows.pop_front()


func fresh_start() -> void:
	close_panel()
	close_boards()
	offers.clear()
	done.clear()
	goals_t = 0.0
	toasts.clear()
	gains.clear()
	map_open = false
	hurt = 0.0


func welcome() -> void:
	if game.phase == Game.OVER:
		banner("HANG ON!", "This run just ended. The host starts the next one", Style.SUN)
		return
	banner("WELCOME!", "Day %d. Guns are in any Brain-O-Matic, wood is in any tree" % game.wave, Style.SKY)


# ------------------------------------------------------------------------------- panels
func open_shop() -> void:
	if not busy():
		shop.open()


func bought(item: String, arg: String) -> void:
	shop.bought(item, arg)


func crafted(item: String, n: int) -> void:
	done.craft = true
	bag.crafted(item, n)


func close_boards() -> void:
	for b in boards:
		b.close()


# ------------------------------------------------------------------------------- trading
## A friend puts an offer to us. It waits on the screen until we say something.
func offered(by: int, o: Dictionary) -> void:
	drop_offer(by)
	o.by = by
	offers.append(o)
	Sfx.ui("trade", -4.0)


func drop_offer(by: int) -> void:
	for i in range(offers.size() - 1, -1, -1):
		if offers[i].by == by:
			offers.remove_at(i)


func _answer(yes: bool) -> void:
	var o: Dictionary = offers.pop_front()
	_answered = 0.0
	game.me.arsenal.show_kit()
	game.answer_trade.rpc_id(1, o.by, o.no, yes)
	if not yes:
		Sfx.ui("click", -8.0, 0.8)


## How it went, straight from the host. why: what stood in the way, see Game.hitch
func trade_news(what: String, who: int, why: Array) -> void:
	var n: String = Net.look_of(who).get("name", "Your friend")
	var s: String = trade_words(why) if what == "hitch" else {
		"sent": "Waiting for %s" % n,
		"yes": "Deal with %s!" % n,
		"no": "%s said no" % n,
		"late": "%s did not answer" % n,
	}.get(what, "")
	trade.news(what, who, s)
	if what == "yes":
		Sfx.ui("trade", -2.0, 1.2)
	elif what != "sent":
		Sfx.ui("nope", -9.0)
	if not trade.visible and what != "sent":
		toast(s)


## Puts into words what stands in the way of a deal.
func trade_words(why: Array) -> String:
	var mine: bool = why[1] == game.me.id
	var who: String = "you" if mine else Net.look_of(why[1]).get("name", "your friend")
	if why[0] == "far":
		return "%s is too far away" % who
	var what: String = why[2]
	var s := "%s can't carry that many" % who
	if Weapons.is_gun(what):
		s = "%s already %s one" % [who, "have" if mine else "has"] if why[0] == "full" else "%s %s one" % [who, "don't have" if mine else "doesn't have"]
	elif why[0] == "short":
		s = "%s %s have that %s" % [who, "don't" if mine else "doesn't", "much" if what in Game.STUFF else "many"]
	return "%s: %s" % [SlotArt.title_of(what), s]


## N means "no" while somebody waits for an answer, so it must not start the night as well.
func free_to_start() -> bool:
	return offers.is_empty() and _answered > 0.4


func show_panel(p: Control) -> void:
	close_panel()
	panel = p
	add_child(p)


func close_panel() -> void:
	if panel:
		panel.queue_free()
		panel = null


func pause() -> void:
	show_panel(PauseMenu.new(self))
	if not Net.online:
		get_tree().paused = true
		Sfx.stop_loops()


func resume() -> void:
	close_panel()
	get_tree().paused = false


func game_over() -> void:
	close_boards()
	offers.clear()
	map_open = false
	get_tree().paused = false
	show_panel(Results.new(self))


func leave() -> void:
	get_tree().paused = false
	quit_to_menu.emit()


## Shows the names of whatever was touched last: keys or gamepad buttons.
func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion and absf(e.axis_value) > 0.5:
		Style.pad = true
	elif e is InputEventKey or e is InputEventMouseButton:
		Style.pad = false


func _unhandled_input(e: InputEvent) -> void:
	if _keys(e):
		get_viewport().set_input_as_handled()


func _keys(e: InputEvent) -> bool:
	var b := board()
	if e.is_action_pressed("pause"):
		if b:
			b.close()
		elif map_open:
			map_open = false
		elif panel is PauseMenu:
			resume()
		elif panel == null and game.phase != Game.WAIT:
			pause()
		return true
	if game.phase == Game.WAIT or panel != null:
		return false
	if e.is_action_pressed("map") and (map_open or not busy()):
		map_open = not map_open
		Sfx.ui("click", -12.0)
		return true
	if not offers.is_empty():
		for yes: bool in [true, false]:
			if e.is_action_pressed("accept" if yes else "decline"):
				_answer(yes)
				return true
	if b:
		if e.is_action_pressed("ui_cancel") or e.is_action_pressed("interact") and not (b is Bag):
			b.close()
			return true
		if e is InputEventKey and b is Bag:
			for craft: bool in [true, false]:
				if e.is_action_pressed("craft" if craft else "inventory"):
					bag.start(craft)
					return true
		return b.key(e)
	if map_open or game.me == null or game.me.life != Player.ALIVE or not game.me.bot.is_empty():
		return false
	if e.is_action_pressed("craft") or e.is_action_pressed("inventory"):
		bag.start(e.is_action_pressed("craft"))
		return true
	if e.is_action_pressed("trade"):
		var f := game.me.nearest_friend(4.0)
		if f:
			trade.start(f.id)
		elif game.player_count() > 1:
			toast("Walk up to a friend to trade")
		else:
			toast("Trading takes a second player")
		return true
	return false


# --------------------------------------------------------------------------- each frame
func _process(dt: float) -> void:
	var on := game.phase != Game.WAIT
	view.visible = on and not (panel is Results)
	board_open = Input.is_action_pressed("scoreboard") and not busy() and on
	if DisplayServer.get_name() != "headless":
		var want := Input.MOUSE_MODE_CAPTURED if game.controls_on() and get_window().has_focus() and game.me and game.me.bot.is_empty() else Input.MOUSE_MODE_VISIBLE
		if Input.mouse_mode != want:
			Input.mouse_mode = want
	_grow_old(toasts, 3.6, dt)
	_grow_old(gains, 1.5, dt)
	_grow_old(arrows, 1.1, dt)
	if not headline.is_empty():
		headline.age += dt
		if headline.age > 4.2:
			headline = {}
	if not combo_word.is_empty():
		combo_word.age += dt
		if combo_word.age > 1.6:
			combo_word = {}
	mark.t += dt
	_answered += dt
	for i in range(offers.size() - 1, -1, -1):
		offers[i].left -= dt
		if offers[i].left <= 0.0:
			offers.remove_at(i)
	if not game.grid.pieces.is_empty():
		done.built = true
	goals_t = move_toward(goals_t, 1.0 if game.wave == 1 and game.phase == Game.PREP and done.size() < GOALS.size() else 0.0, dt * 1.5)
	_settle -= dt
	hurt = maxf(hurt - dt * 1.4, 0.0)
	white.a = maxf(white.a - dt * 1.3, 0.0)
	place_t += dt
	var me := game.me
	map_disc.visible = view.visible and me != null and not map_open and not (me and me.scoped())
	if me == null:
		screen.visible = false
		return
	var here := Island.current.place_name(me.global_position) if Island.current else ""
	if here != _place:
		_place = here
		if here != "":
			place_t = 0.0
	var low := 0.0
	if me.life == Player.ALIVE:
		low = 1.0 - smoothstep(0.15, 0.45, me.hp / me.max_hp)
	elif me.life == Player.DOWN:
		low = 0.9
	_heart -= dt
	if low > 0.1 and _heart <= 0.0:
		_heart = lerpf(1.15, 0.7, low)
		Sfx.ui("heart", lerpf(-9.0, -2.0, low))
	if game.phase == Game.PREP and game.left < 10.0 and ceili(game.left) != _tock:
		_tock = ceili(game.left)       # the last seconds before sundown
		Sfx.ui("clock", -6.0, 1.0 if _tock % 2 == 0 else 0.82)
	var scoped := me.scoped() and not busy()
	screen.visible = scoped or hurt > 0.004 or low > 0.004 or white.a > 0.004      # most of the time there is nothing to paint
	_screen_mat.set_shader_parameter("hurt", hurt)
	_screen_mat.set_shader_parameter("low", low)
	_screen_mat.set_shader_parameter("scope", 1.0 if scoped else 0.0)
	_screen_mat.set_shader_parameter("flash", white)
	_screen_mat.set_shader_parameter("aspect", view.size.x / maxf(view.size.y, 1.0))
	map_disc.size = Vector2(250, 250)
	map_disc.position = Vector2(view.size.x - 292, 40)
	_map_mat.set_shader_parameter("centre", Vector2(me.global_position.x + 256.0, me.global_position.z + 256.0) / 512.0)
	_map_mat.set_shader_parameter("span", HudView.MAP_REACH * 2.0 / 512.0)
	_map_mat.set_shader_parameter("angle", me.yaw)
	_map_mat.set_shader_parameter("night_tint", Island.current.look.get("night", 0.0) if Island.current else 0.0)


func _grow_old(list: Array[Dictionary], life: float, dt: float) -> void:
	for i in range(list.size() - 1, -1, -1):
		list[i].age += dt
		if list[i].age > life:
			list.remove_at(i)


func place() -> String:
	return _place
