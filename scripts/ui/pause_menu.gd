# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name PauseMenu
extends Control
## Esc: carry on, fiddle with settings, see all the buttons and how friends can join, or go home.

var hud: Hud
var _box: Control
var _first: PlankButton
var _settings: SettingsPanel


func _init(h: Hud) -> void:
	hud = h
	theme = Style.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(Style.INK, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var mid := CenterContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(mid)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	mid.add_child(col)
	_box = col
	var t := Style.label("TIME OUT" if not Net.online else "TAKE COVER", 84, Style.SUN, "fat", 24)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	if Net.online:
		var warn := Style.label("The zombies are not paused!", 28, Style.CORAL, "body", 8)
		warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(warn)
	_first = _plank(col, "Keep going", -1.4, hud.resume)
	_plank(col, "Settings", 1.2, _open_settings)
	if Net.online and Net.is_host():
		var a := Net.local_addresses()
		var s := "Friends join at  %s   port %d" % [a[0] if a.size() > 0 else "this computer", int(Settings.values.port)]
		if Net.port_note != "":
			s += "\n" + Net.port_note
		var l := Style.label(s, 28, Style.CREAM, "body", 8)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)
	_plank(col, "Leave game", -1.0, hud.leave)
	col.add_child(KeyList.new())
	_first.grab_focus.call_deferred()


## Escape closes everything, that is up to the Hud. A gamepad also has a button to go back one page.
func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") and not e.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if _settings:
			_close_settings()
		else:
			hud.resume()


func _plank(to: Node, s: String, lean: float, go: Callable) -> PlankButton:
	var b := PlankButton.new(s, lean)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(go)
	to.add_child(b)
	return b


func _open_settings() -> void:
	_box.visible = false
	_settings = SettingsPanel.new()
	_box.get_parent().add_child(_settings)
	_settings.done.connect(_close_settings)


func _close_settings() -> void:
	_settings.queue_free()
	_settings = null
	_box.visible = true
	_first.grab_focus()
