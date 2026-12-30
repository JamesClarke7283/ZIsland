# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name SettingsPanel
extends PanelContainer
## Sound, picture, controls and how gooey things get. Used by the main menu and the pause menu.

signal done


func _init() -> void:
	theme = Style.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	custom_minimum_size = Vector2(1180, 0)


func _ready() -> void:
	Settings.match_screen()
	var pad := MarginContainer.new()
	for m: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + m, 22)
	add_child(pad)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	pad.add_child(col)
	col.add_child(Style.label("SETTINGS", 56, Style.SUN, "fat", 16))
	var two := HBoxContainer.new()
	two.add_theme_constant_override("separation", 60)
	col.add_child(two)
	var a := _column(two)
	var b := _column(two)
	_head(a, "Sound")
	_slider(a, "Everything", "master", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider(a, "Music", "music", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider(a, "Effects", "effects", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_head(a, "Controls")
	_slider(a, "Mouse speed", "sensitivity", 0.2, 3.0, 0.05, "%d%%", 100.0)
	_switch(a, "Flip up and down", "invert_y")
	_slider(a, "Camera shake", "shake", 0.0, 1.0, 0.1, "%d%%", 100.0)
	_pick(a, "Goo flavour", "goo", Settings.GOO_NAMES)
	_head(b, "Picture")
	_pick(b, "Looks", "quality", Settings.QUALITY_NAMES)
	_switch(b, "Automatic sharpness", "auto_scale")
	_slider(b, "3D sharpness", "render_scale", 0.4, 1.0, 0.05, "%d%%", 100.0)
	_slider(b, "Field of view", "fov", 60.0, 95.0, 1.0, "%d", 1.0)
	_switch(b, "Full screen", "fullscreen")
	_switch(b, "V-Sync", "vsync")
	_switch(b, "Show frame rate", "show_fps")
	var ok := Style.button("Done", func() -> void: done.emit(), 32, Style.SLIME)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.custom_minimum_size.x = 260
	col.add_child(ok)
	ok.grab_focus.call_deferred()


func _column(to: Node) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	to.add_child(v)
	return v


func _head(to: Node, s: String) -> void:
	to.add_child(Style.label(s, 34, Style.SKY, "fat", 10))


func _row(to: Node, s: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.custom_minimum_size.y = 46
	var l := Style.label(s, 27)
	l.custom_minimum_size.x = 236
	h.add_child(l)
	to.add_child(h)
	return h


func _slider(to: Node, s: String, k: String, lo: float, hi: float, step: float, shape: String, times: float) -> void:
	var h := _row(to, s)
	var r := HSlider.new()
	r.min_value = lo
	r.max_value = hi
	r.step = step
	r.value = float(Settings.values[k])
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(r)
	var n := Style.label(shape % int(round(r.value * times)), 26, Style.SUN)
	n.custom_minimum_size.x = 76
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(n)
	r.value_changed.connect(func(v: float) -> void:
		n.text = shape % int(round(v * times))
		Settings.values[k] = v
		Settings.apply())
	r.drag_ended.connect(func(_c: bool) -> void:
		Settings.store()
		Sfx.ui("tick", -8.0))


func _switch(to: Node, s: String, k: String) -> void:
	var h := _row(to, s)
	var c := CheckButton.new()
	c.button_pressed = bool(Settings.values[k])
	c.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	c.toggled.connect(func(on: bool) -> void:
		Sfx.ui("click", -10.0)
		Settings.put(k, on))
	h.add_child(c)


## Arrows left and right of the current choice.
func _pick(to: Node, s: String, k: String, names: Array) -> void:
	var h := _row(to, s)
	var l := Style.label("", 27, Style.SUN)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var show := func() -> void: l.text = names[clampi(int(Settings.values[k]), 0, names.size() - 1)]
	var turn := func(by: int) -> void:
		Settings.put(k, posmod(int(Settings.values[k]) + by, names.size()))
		show.call()
	show.call()
	h.add_child(Style.button("<", turn.bind(-1), 24))
	h.add_child(l)
	h.add_child(Style.button(">", turn.bind(1), 24))
