# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Main
extends Node
## Starts up, keeps the island alive behind the menu, and swaps the menu for a game and back.

var island: Island
var menu: Menu
var game: Game
var splash: Splash
var _loading := true


func _ready() -> void:
	name = "Main"
	Best.fetch()
	splash = Splash.new()
	add_child(splash)
	Net.joined.connect(_on_joined)
	Net.failed.connect(func(why: String) -> void: _back(why))
	Net.closed.connect(func(why: String) -> void: _back(why))
	ResourceLoader.load_threaded_request(Island.GEOMETRY)
	_fit_window()
	_pad_keys()
	if OS.get_name() == "macOS":
		_mac_keys()


## Windows and macOS count in real pixels, so on a sharp screen the first window would be tiny.
func _fit_window() -> void:
	var w := get_window()
	var k := 1.0
	if OS.get_name() == "Windows":
		k = DisplayServer.screen_get_scale()
	elif OS.get_name() == "macOS":
		k = DisplayServer.screen_get_max_scale()          # one scale for all screens, that of the sharpest one
	var room := Vector2(DisplayServer.screen_get_usable_rect().size) * 0.9
	w.min_size = Vector2i(960, 540)
	if k > 1.0 and w.mode == Window.MODE_WINDOWED:
		w.min_size = Vector2i((Vector2(960, 540) * k).min(room))
		w.size = Vector2i((Vector2(1280, 720) * k).min(room))
		w.move_to_center()


## A Mac turns a left click with Ctrl held into a right click, so aiming is on Option there.
static func _mac_keys() -> void:
	for e in InputMap.action_get_events("aim"):
		if e is InputEventKey:
			InputMap.action_erase_event("aim", e)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_ALT
	InputMap.action_add_event("aim", k)


## Godot knows no gamepad buttons for "yes" and "back".
static func _pad_keys() -> void:
	for p: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var j := InputEventJoypadButton.new()
		j.device = -1
		j.button_index = p[1]
		InputMap.action_add_event(p[0], j)


func _process(_dt: float) -> void:
	if not _loading:
		return
	var p := []
	var s := ResourceLoader.load_threaded_get_status(Island.GEOMETRY, p)
	splash.progress = p[0] * 0.85 if p.size() > 0 else 0.0
	if s == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_loading = false
	var curtain := splash              # whoever joins at once puts up another one
	curtain.progress = 0.9
	await get_tree().process_frame
	await get_tree().process_frame
	var geo := ResourceLoader.load_threaded_get(Island.GEOMETRY)
	island = Island.new()
	add_child(island)
	move_child(island, 0)
	Settings.apply()
	curtain.set_meta("keep", geo)
	_open_menu("")
	await get_tree().process_frame
	await get_tree().process_frame
	curtain.finish()
	_command_line()


## Handy for testing: --solo, --host or --join=address after "--".
func _command_line() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--solo":
			play_solo()
		elif a == "--host":
			host(int(Settings.values.port), false)
		elif a.begins_with("--join="):
			join(a.get_slice("=", 1), int(Settings.values.port))


func _open_menu(note: String) -> void:
	menu = Menu.new()
	menu.main = self
	add_child(menu)
	if note != "":
		menu.say(note)


func _close_menu() -> void:
	if menu:
		remove_child(menu)
		menu.queue_free()
		menu = null


func _make_game(guest := false) -> void:
	_close_menu()
	game = Game.new()
	game.guest = guest
	add_child(game)
	game.hud.quit_to_menu.connect(func() -> void: _back(""))


func play_solo() -> void:
	Net.leave()
	_make_game()
	game.begin()


## Returns "" or what went wrong.
func host(port: int, share: bool) -> String:
	var err := Net.host(port, share)
	if err != "":
		return err
	_make_game()
	game.begin()
	var a := Net.local_addresses()
	game.hud.toast("Game open! Friends join at %s" % (a[0] if a.size() > 0 else "your address"))
	return ""


## The game node has to exist before the connection does, so the host's messages find it.
func join(address: String, port: int) -> void:
	_make_game(true)
	splash = Splash.new()
	splash.caption = "Rowing over to %s ..." % address
	splash.see_through = true
	splash.on_cancel = func() -> void: _back("")
	add_child(splash)
	var err := Net.join(address, port)
	if err != "":
		_back.call_deferred(err)


func _on_joined() -> void:
	if splash and is_instance_valid(splash):
		splash.finish()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_bank()


## A run that ends early still counts, by leaving as well as by closing the window.
func _bank() -> void:
	if game and game.me and game.phase != Game.WAIT and game.phase != Game.OVER:
		Best.submit(int(game.stats.get(game.me.id, {}).get("score", 0)), game.wave if game.phase != Game.PREP else game.wave - 1)


func _back(why: String) -> void:
	get_tree().paused = false
	if splash and is_instance_valid(splash):
		splash.queue_free()
		splash = null
	_bank()
	if game:
		remove_child(game)
		game.queue_free()
		game = null
	Net.leave()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if menu == null:
		_open_menu(why)
	elif why != "":
		menu.say(why)
