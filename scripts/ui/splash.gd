# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Splash
extends CanvasLayer
## Loading curtain: the logo, a wandering progress bar and a tip.

const TIPS := [
	"Headshots pay half again as much.",
	"No legs? They will still crawl after you.",
	"Boards on the windows buy you time. And points.",
	"Red drums do not like bullets. Zombies like them even less.",
	"Turrets never sleep. Neither do zombies.",
	"Airdrops land where the red smoke rises.",
	"A Rubber Duck is the best friend you will ever buy.",
	"Doors open for you, not for them.",
]

var progress := 0.0
var caption := ""
var see_through := false
var on_cancel := Callable()
var _art: Control
var _p := 0.0
var _t := 0.0
var _tip := ""
var _out := -1.0
var _logo: Texture2D


func _init() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_tip = TIPS[randi() % TIPS.size()]
	_logo = load("res://assets/ui/logo.png") if ResourceLoader.exists("res://assets/ui/logo.png") else null
	_art = Control.new()
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.draw.connect(_draw_art)
	add_child(_art)
	if on_cancel.is_valid():
		var b := Style.button("Cancel", on_cancel, 28)
		b.theme = Style.theme()
		b.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		b.offset_top = -120
		b.offset_bottom = -60
		b.offset_left = -100
		b.offset_right = 100
		add_child(b)


func _unhandled_input(e: InputEvent) -> void:
	if on_cancel.is_valid() and _out < 0.0 and (e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		on_cancel.call()


func finish() -> void:
	if _out < 0.0:
		_out = 0.0
		progress = 1.0
		_art.mouse_filter = Control.MOUSE_FILTER_IGNORE        # what is behind it can be clicked already


func _process(dt: float) -> void:
	_t += dt
	_p = lerpf(_p, progress, 1.0 - exp(-6.0 * dt))
	if _out >= 0.0:
		_out += dt / 0.55
		if _out >= 1.0:
			queue_free()
	_art.queue_redraw()


func _draw_art() -> void:
	var s := _art.size
	var a := 1.0 - smoothstep(0.0, 1.0, maxf(_out, 0.0))
	var c := s * 0.5
	_art.draw_rect(Rect2(Vector2.ZERO, s), Color(Color("#173f5f"), a * (0.55 if see_through else 1.0)))
	if not see_through:
		# sunburst
		for i in 14:
			var t := TAU * i / 14.0 + _t * 0.05
			_art.draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(t), sin(t)) * s.x, c + Vector2(cos(t + 0.225), sin(t + 0.225)) * s.x]), Color(Color("#1f5478"), a))
	if _logo:
		var w := minf(s.x * 0.5, 960.0)
		var h := w * _logo.get_height() / _logo.get_width()
		var bob := sin(_t * 1.6) * 6.0
		_art.draw_texture_rect(_logo, Rect2(c.x - w * 0.5, c.y - h * 0.72 + bob, w, h), false, Color(1, 1, 1, a))
	else:
		Style.text(_art, "fat", c, "ZISLAND", 160, Color(Style.SLIME, a), 0, 36)
	if caption != "":
		Style.text(_art, "body", c + Vector2(0, 230), caption, 38, Color(Style.CREAM, a), 0, 10)
	else:
		if a > 0.95:
			Style.meter(_art, Rect2(c.x - 260, c.y + 226, 520, 26), _p, Style.SLIME)
		Style.text(_art, "body", c + Vector2(0, 318), _tip, 32, Color(Style.CREAM, a), 0, 9)
