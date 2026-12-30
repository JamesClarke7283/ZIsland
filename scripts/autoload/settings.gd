# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node
## Player preferences (never progress). Kept in user://settings.cfg.

signal changed

const FILE := "user://settings.cfg"
const GOO := [Color(0.86, 0.09, 0.13), Color(0.36, 0.86, 0.16), Color(0.95, 0.32, 0.78), Color(0.25, 0.55, 1.0)]
const GOO_NAMES := ["Ketchup", "Slime", "Bubblegum", "Blueberry", "Off"]
const QUALITY_NAMES := ["Fast", "Balanced", "Pretty"]
const SHIRTS := ["#ff5a4e", "#ffb02e", "#4fc3f7", "#7bd55a", "#b98bff", "#ff8ac4", "#f4f1e8", "#3d4c7a"]
const SKINS := ["#ffd9b8", "#f0b98d", "#c98a5b", "#8d5a3a", "#5f3b28", "#9be08a"]
const HAIRS := ["#4a2f20", "#1f1c28", "#e0a13c", "#c94f2c", "#e8e4dc", "#ff6fb1", "#4f8fdc"]
const HATS := ["quiff", "cap", "cowboy", "beanie", "helmet"]
const PANTS := ["#3f5f9f", "#5a4a3c", "#444a58", "#6c8a4a", "#a0524a"]

var values := {
	master = 0.9, music = 0.8, effects = 0.9,
	sensitivity = 1.0, invert_y = false, fov = 72.0, shake = 1.0, goo = 0,
	quality = 1, auto_scale = true, render_scale = 0.8, fullscreen = false, vsync = true, show_fps = false,
	player_name = "Survivor", shirt = 0, skin = 0, hair = 0, hat = 0, pants = 0,
	last_ip = "127.0.0.1", port = 24565, hints = true,
}

var keep := true          ## off in tests, so they never change the player's own settings
var gpu_ms := 0.0
var _hot := 0.0
var _cold := 0.0
var _scale := 0.8
var _full := false        ## the window as the game left it last


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var c := ConfigFile.new()
	if c.load(FILE) == OK:
		for k: String in values:
			var v: Variant = c.get_value("prefs", k, values[k])
			if typeof(v) == typeof(values[k]) or (v is float and values[k] is int) or (v is int and values[k] is float):
				values[k] = v
	values.player_name = clean_name(values.player_name)
	_scale = values.render_scale
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	apply.call_deferred()


func _get(property: StringName) -> Variant:
	return values.get(String(property))


func put(k: String, v: Variant) -> void:
	if values.get(k) == v:
		return
	values[k] = v
	apply()
	store()


func store() -> void:
	if not keep:
		return
	var c := ConfigFile.new()
	for k: String in values:
		c.set_value("prefs", k, values[k])
	c.save(FILE)


static func clean_name(n: String) -> String:
	var out := ""
	for ch in n.strip_edges():
		if ch.unicode_at(0) >= 32 and ch != "[" and ch != "]":
			out += ch
	return out.substr(0, 14) if out.length() > 0 else "Survivor"


func look() -> Dictionary:
	return {name = values.player_name, shirt = int(values.shirt), skin = int(values.skin), hair = int(values.hair), hat = int(values.hat), pants = int(values.pants)}


func apply() -> void:
	for b: Array in [["Master", values.master], ["Music", values.music], ["Effects", values.effects]]:
		var i := AudioServer.get_bus_index(b[0])
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(b[1], 0.0001)))
			AudioServer.set_bus_mute(i, b[1] <= 0.001)
	match_screen()
	if DisplayServer.get_name() != "headless":
		var vs := DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode() != vs:
			DisplayServer.window_set_vsync_mode(vs)
	var vp := get_viewport()
	var q := int(values.quality)
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.mesh_lod_threshold = [4.0, 2.0, 1.0][q]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][q], true)
	if not values.auto_scale:
		_scale = values.render_scale
	vp.scaling_3d_scale = _scale
	if Island.current:
		Island.current.set_quality(q)
	if Fx.current:
		var g := int(values.goo)
		Fx.current.goo_amount = 0.0 if g >= GOO.size() else 1.0
		Fx.current.goo = GOO[mini(g, GOO.size() - 1)]
	changed.emit()


## Full screen follows the switch in the settings. The switch follows Alt+Enter and the green button of a Mac window.
func match_screen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var w := get_window()
	var now := w.mode >= Window.MODE_FULLSCREEN
	if _full != bool(values.fullscreen):
		_full = values.fullscreen
		if now != _full:
			var full := Window.MODE_EXCLUSIVE_FULLSCREEN if OS.get_name() == "macOS" else Window.MODE_FULLSCREEN
			w.mode = full if _full else Window.MODE_WINDOWED
	elif now != _full:
		_full = now
		values.fullscreen = now
		store()


## Automatic resolution: keeps the frame rate up by drawing the 3D view a little smaller.
func _process(dt: float) -> void:
	var vp := get_viewport()
	var g := RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	gpu_ms = lerpf(gpu_ms, g, 0.08)
	if not values.auto_scale or get_tree().paused:
		return
	if gpu_ms > 14.2:
		_hot += dt
		_cold = 0.0
	elif gpu_ms < 9.0:
		_cold += dt
		_hot = 0.0
	else:
		_hot = 0.0
		_cold = 0.0
	if _hot > 1.2 and _scale > 0.5:
		_hot = 0.0
		_scale = snappedf(maxf(_scale * clampf(sqrt(12.0 / gpu_ms), 0.8, 0.95), 0.5), 0.01)
		vp.scaling_3d_scale = _scale
	elif _cold > 6.0 and _scale < 1.0:
		_cold = 0.0
		_scale = snappedf(minf(_scale + 0.07, 1.0), 0.01)
		vp.scaling_3d_scale = _scale
