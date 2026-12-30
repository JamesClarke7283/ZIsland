# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Menu
extends Node
## Main menu: a wooden signpost on the left, the live island on the right.

var main: Main
var stage: Diorama
var _ui: CanvasLayer
var _root: Control
var _post: Control
var _planks: Array[PlankButton] = []
var _sheet: Control
var _note: Label
var _list: VBoxContainer
var _t := 0.0
var _logo: Texture2D


func _init() -> void:
	name = "Menu"


func _ready() -> void:
	stage = Diorama.new()
	add_child(stage)
	_logo = load("res://assets/ui/logo.png") if ResourceLoader.exists("res://assets/ui/logo.png") else null
	_ui = CanvasLayer.new()
	add_child(_ui)
	_root = Control.new()
	_root.theme = Style.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_root)
	_post = Control.new()
	_post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post.draw.connect(_draw_post)
	_root.add_child(_post)
	var rows := [
		["Play", func() -> void: main.play_solo()],
		["Host a game", _open_host],
		["Join friends", _open_join],
		["Wardrobe", _open_wardrobe],
		["Settings", _open_settings],
		["Credits", _open_credits],
		["Quit", func() -> void: get_tree().quit()],
	]
	for i in rows.size():
		var b := PlankButton.new(rows[i][0], [-1.6, 1.3, -0.9, 1.7, -1.4, 1.0, -1.8][i])
		b.size_px = 46 if i == 0 else 38
		b.tone = [0.6, -0.4, 0.2, -0.7, 0.5, -0.2, 0.7][i]
		b.custom_minimum_size = Vector2([470, 440, 430, 410, 400, 380, 330][i], 88 if i == 0 else 74)
		b.size = b.custom_minimum_size
		b.pressed.connect(rows[i][1])
		_root.add_child(b)
		_planks.append(b)
	for i in _planks.size():
		_planks[i].focus_neighbor_top = _planks[posmod(i - 1, _planks.size())].get_path()
		_planks[i].focus_neighbor_bottom = _planks[(i + 1) % _planks.size()].get_path()
	_note = Style.label("", 30, Style.CREAM, "body", 10)
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.offset_top = -90
	_note.offset_bottom = -40
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_note)
	_planks[0].grab_focus.call_deferred()
	Net.games_found.connect(_show_games)
	Sfx.music("music_menu", 1.0, -4.0)


func _exit_tree() -> void:
	Net.listen(false)


func say(s: String) -> void:
	_note.text = s
	_note.modulate.a = 1.0
	create_tween().tween_property(_note, "modulate:a", 0.0, 1.0).set_delay(6.0)


func _process(dt: float) -> void:
	_t += dt
	var h := _root.size.y
	var y := maxf(h * 0.335, 330.0)
	var room := (h - y - 40.0) / _planks.size()
	for i in _planks.size():
		_planks[i].position = Vector2(108.0 + [0, 22, 6, 30, 12, 34, 20][i], y + i * minf(room, 96.0))
	_post.queue_redraw()


func _draw_post() -> void:
	var s := _post.size
	if _sheet:
		return
	# soft shade so the signs read against any sky
	for i in 24:
		_post.draw_rect(Rect2(i * 34.0, 0, 34.5, s.y), Color(Style.INK, 0.42 * pow(1.0 - i / 24.0, 1.4)))
	var x := 236.0
	var top := maxf(s.y * 0.335, 330.0) - 34.0
	var p := PackedVector2Array([Vector2(x - 25, top + 8), Vector2(x - 6, top - 8), Vector2(x + 27, top + 4), Vector2(x + 31, s.y + 10), Vector2(x - 29, s.y + 10)])
	var ring := p.duplicate()
	ring.append(p[0])
	_post.draw_polyline(ring, Style.INK, 14.0, true)
	_post.draw_colored_polygon(p, Color("#8a5a34"))
	_post.draw_rect(Rect2(x + 8, top + 8, 18, s.y - top), Color("#6e4526"))
	for i in 7:
		var gy := top + 60 + i * 97.0
		_post.draw_line(Vector2(x - 14, gy), Vector2(x - 10, gy + 58), Color("#5d3a20"), 4.0, true)
	if _logo:
		var w := clampf(s.x * 0.40, 560.0, 800.0)
		var h := w * _logo.get_height() / _logo.get_width()
		h = minf(h, top - 6.0)
		w = h * _logo.get_width() / _logo.get_height()
		_post.draw_set_transform(Vector2(70 + w * 0.5, 22 + h * 0.5 + sin(_t * 1.4) * 5.0), sin(_t * 0.9) * 0.012)
		_post.draw_texture_rect(_logo, Rect2(-w * 0.5, -h * 0.5, w, h), false)
		_post.draw_set_transform(Vector2.ZERO)
	else:
		Style.text(_post, "fat", Vector2(80, 210), "ZISLAND", 170, Style.SLIME, -1, 36)
	var r := Rect2(s.x - 432, 40, 392, 156)
	Style.card(_post, r, Color(Style.NIGHT, 0.9), 24, 6)
	Style.text(_post, "body", r.position + Vector2(30, 52), "Best score", 30, Style.CREAM, -1, 0)
	Style.text(_post, "fat", Vector2(r.end.x - 28, r.position.y + 58), Style.commas(Best.score), 44, Style.SUN, 1, 10)
	Style.text(_post, "body", r.position + Vector2(30, 118), "Best wave", 30, Style.CREAM, -1, 0)
	Style.text(_post, "fat", Vector2(r.end.x - 28, r.position.y + 124), str(Best.wave), 44, Style.SLIME, 1, 10)
	Style.text(_post, "body", s - Vector2(40, 34), "v" + str(ProjectSettings.get_setting("application/config/version")), 26, Style.CREAM, 1, 8)


# ------------------------------------------------------------------------------- sheets
func _open(sheet: Control) -> void:
	_close_sheet()
	_sheet = sheet
	_root.add_child(sheet)
	for b in _planks:
		b.visible = false


func _close_sheet() -> void:
	if _sheet:
		_sheet.queue_free()
		_sheet = null
	stage.close_up = 0.0
	Net.listen(false)
	_list = null
	for b in _planks:
		b.visible = true
	if is_inside_tree():
		_planks[0].grab_focus()


func _unhandled_input(e: InputEvent) -> void:
	if _sheet and (e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		_close_sheet()


func _centred(card: Control) -> Control:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(card)
	return c


func _card(title: String, w: float) -> Array:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(w, 0)
	var pad := MarginContainer.new()
	for m: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + m, 24)
	card.add_child(pad)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	pad.add_child(col)
	col.add_child(Style.label(title, 56, Style.SUN, "fat", 16))
	return [card, col]


func _open_settings() -> void:
	var s := SettingsPanel.new()
	s.done.connect(_close_sheet)
	_open(_centred(s))


func _open_credits() -> void:
	var c := _card("CREDITS", 1080)
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.text = Credits.TEXT
	t.custom_minimum_size = Vector2(0, 620)
	c[1].add_child(t)
	var b := Style.button("Back", _close_sheet, 30, Style.SLIME)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c[1].add_child(b)
	_open(_centred(c[0]))
	b.grab_focus.call_deferred()


func _field(to: Node, s: String, value: String, limit := 40) -> LineEdit:
	var h := HBoxContainer.new()
	var l := Style.label(s, 30)
	l.custom_minimum_size.x = 170
	h.add_child(l)
	var e := LineEdit.new()
	e.text = value
	e.max_length = limit
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.select_all_on_focus = true
	h.add_child(e)
	to.add_child(h)
	return e


## Windows and macOS ask once whether the game may use the network. After a No nobody finds anybody.
func _network_note(to: Node) -> void:
	var ask: String = {"Windows": "If Windows asks about the network, allow it.", "macOS": "If your Mac asks about the local network, allow it."}.get(OS.get_name(), "")
	if ask != "":
		to.add_child(Style.label(ask + " Otherwise you can't play together.", 26, Style.SUN))


func _open_host() -> void:
	var c := _card("HOST A GAME", 940)
	var col: VBoxContainer = c[1]
	var a := Net.local_addresses()
	var l := Style.label("Up to %d survivors, and friends can drop in at any time.\nOn your own network they will see your game in the list,\nor they can type in  %s" % [Net.MAX_PLAYERS, a[0] if a.size() > 0 else "your address"], 28)
	col.add_child(l)
	_network_note(col)
	var who := _field(col, "Your name", Settings.values.player_name, 14)
	var port := _field(col, "Port", str(int(Settings.values.port)), 5)
	var h := HBoxContainer.new()
	var share := CheckButton.new()
	var sl := Style.label("Let friends join over the internet (asks your router to open the port)", 26)
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sl)
	h.add_child(share)
	col.add_child(h)
	var bad := Style.label("", 28, Style.CORAL)
	col.add_child(bad)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 30)
	col.add_child(row)
	row.add_child(Style.button("Back", _close_sheet, 30))
	var go := Style.button("Open the gates!", func() -> void:
		Settings.put("player_name", Settings.clean_name(who.text))
		var p := int(port.text)
		if p < 1024 or p > 65535:
			bad.text = "Pick a port between 1024 and 65535"
			return
		Settings.put("port", p)
		var err := main.host(p, share.button_pressed)
		if err != "":
			bad.text = err, 34, Style.SLIME)
	row.add_child(go)
	_open(_centred(c[0]))
	go.grab_focus.call_deferred()


func _open_join() -> void:
	var c := _card("JOIN FRIENDS", 940)
	var col: VBoxContainer = c[1]
	var who := _field(col, "Your name", Settings.values.player_name, 14)
	col.add_child(Style.label("Games on your network", 32, Style.SKY, "fat", 10))
	var list := VBoxContainer.new()
	list.custom_minimum_size.y = 150
	list.add_child(Style.label("Listening for games ...", 27, Color(Style.CREAM, 0.7)))
	col.add_child(list)
	_network_note(col)
	col.add_child(Style.label("Or type an address", 32, Style.SKY, "fat", 10))
	var ip := _field(col, "Address", Settings.values.last_ip)
	var port := _field(col, "Port", str(int(Settings.values.port)), 5)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 30)
	col.add_child(row)
	row.add_child(Style.button("Back", _close_sheet, 30))
	var go := func(address: String, p: int) -> void:
		Settings.put("player_name", Settings.clean_name(who.text))
		Settings.put("last_ip", address.strip_edges())
		main.join(address, p)
	var b := Style.button("Join!", func() -> void: go.call(ip.text, clampi(int(port.text), 1, 65535)), 34, Style.SLIME)
	row.add_child(b)
	list.set_meta("go", go)
	_open(_centred(c[0]))
	_list = list                       # not before: _open closes the last sheet, and with it goes its list
	b.grab_focus.call_deferred()
	if not Net.listen(true):
		list.get_child(0).text = "The list does not work here right now. Type in the address instead."


## Every game reports once a second. It keeps its button all the time, or a click or the focus would get lost.
func _show_games(games: Array) -> void:
	if _list == null:
		return
	games = games.slice(0, 4)
	_list.get_child(0).visible = games.is_empty()
	var old := _list.get_children().slice(1)
	for g: Dictionary in games:
		var b: Button = null
		for o: Button in old:
			if o.get_meta("game").tag == g.tag:
				b = o
		if b == null:
			b = Style.button("", func() -> void: pass, 27, Style.SKY)
			b.pressed.connect(func() -> void: _list.get_meta("go").call(b.get_meta("game").ip, b.get_meta("game").port))
			_list.add_child(b)
		old.erase(b)
		b.set_meta("game", g)
		b.text = ("%s's island    %d/%d    wave %d%s" % [g.name, g.players, g.room, g.wave, "" if g.same else "    different version"]).to_upper()
		b.disabled = g.players >= g.room or not g.same
	for o: Button in old:
		if o.has_focus():
			o.find_next_valid_focus().grab_focus()
		o.queue_free()


func _open_wardrobe() -> void:
	var c := _card("WARDROBE", 640)
	var col: VBoxContainer = c[1]
	var who := _field(col, "Name", Settings.values.player_name, 14)
	who.text_changed.connect(func(s: String) -> void: Settings.values.player_name = Settings.clean_name(s))
	var changed := func() -> void:
		stage.rig.dress(Settings.look())
		Settings.store()
	for r: Array in [["Hat", "hat", Settings.HATS], ["Hair", "hair", Settings.HAIRS], ["Skin", "skin", Settings.SKINS], ["Jacket", "shirt", Settings.SHIRTS], ["Trousers", "pants", Settings.PANTS]]:
		var h := HBoxContainer.new()
		var l := Style.label(r[0], 30)
		l.custom_minimum_size.x = 170
		h.add_child(l)
		var chip := Panel.new()
		chip.custom_minimum_size = Vector2(150, 52)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var word := Style.label("", 28, Style.INK if r[1] != "hat" else Style.CREAM)
		word.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip.add_child(word)
		var show := func() -> void:
			var v: String = r[2][int(Settings.values[r[1]]) % r[2].size()]
			var hue := Color(v) if v.begins_with("#") else Style.GRAPE
			chip.add_theme_stylebox_override("panel", Style.box(hue, 14, 4, Style.INK, 0))
			word.text = "" if v.begins_with("#") else {"quiff": "No hat", "cap": "Cap", "cowboy": "Cowboy", "beanie": "Beanie", "helmet": "Helmet"}[v]
		var turn := func(by: int) -> void:
			Settings.values[r[1]] = posmod(int(Settings.values[r[1]]) + by, r[2].size())
			show.call()
			changed.call()
		chip.set_meta("show", show)
		h.add_child(Style.button("<", turn.bind(-1), 26))
		h.add_child(chip)
		h.add_child(Style.button(">", turn.bind(1), 26))
		col.add_child(h)
		show.call()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	col.add_child(row)
	row.add_child(Style.button("Surprise me", func() -> void:
		for r: Array in [["hat", 5], ["hair", 7], ["skin", 6], ["shirt", 8], ["pants", 5]]:
			Settings.values[r[0]] = randi() % int(r[1])
		for h in col.get_children():
			for k in h.get_children():
				if k.has_meta("show"):
					k.get_meta("show").call()
		changed.call()
		stage.rig.cheer = 1.0, 28, Style.PINK))
	var ok := Style.button("Looking good", func() -> void:
		Settings.store()
		_close_sheet(), 30, Style.SLIME)
	row.add_child(ok)
	var card: Control = c[0]
	var hold := MarginContainer.new()
	hold.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hold.add_theme_constant_override("margin_left", 110)
	hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hold.add_child(card)
	_open(hold)
	stage.close_up = 1.0
	ok.grab_focus.call_deferred()
