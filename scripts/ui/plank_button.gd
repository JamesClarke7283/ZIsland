# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name PlankButton
extends BaseButton
## A hand-cut wooden signpost arrow. Tilts and lights up under the pointer.

var text := "":
	set(v):
		text = v
		queue_redraw()
var points_right := true
var lean := 0.0               ## resting angle in degrees
var tone := 0.0               ## -1..1, shifts the wood colour
var size_px := 44
var _hot := 0.0
var _seed := 0


func _init(caption := "", secs_lean := 0.0) -> void:
	text = caption
	lean = secs_lean
	_seed = caption.hash()
	custom_minimum_size = Vector2(430, 82)
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	mouse_entered.connect(func() -> void:
		Sfx.ui("tick", -14.0, 1.1)
		if not disabled:
			grab_focus())
	pressed.connect(func() -> void: Sfx.ui("click", -6.0))


func _process(dt: float) -> void:
	var goal := 1.0 if (is_hovered() or has_focus()) and not disabled else 0.0
	var was := _hot
	_hot = move_toward(_hot, goal, dt * 7.0)
	if was != _hot or button_pressed:
		queue_redraw()
	rotation_degrees = lerpf(lean, lean * 0.2 + (-1.6 if points_right else 1.6), smoothstep(0.0, 1.0, _hot))
	pivot_offset = Vector2(40.0 if points_right else size.x - 40.0, size.y * 0.5)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var push := 10.0 * smoothstep(0.0, 1.0, _hot) * (1.0 if points_right else -1.0) + (-4.0 if button_pressed else 0.0)
	var r := RandomNumberGenerator.new()
	r.seed = _seed
	var j := func(a: float) -> float: return r.randf_range(-a, a)
	var tip := h * 0.52
	var shape := PackedVector2Array([
		Vector2(j.call(4.0), 4 + j.call(3.0)), Vector2(w * 0.5, j.call(3.0)), Vector2(w - tip, 3 + j.call(3.0)),
		Vector2(w, h * 0.5 + j.call(3.0)), Vector2(w - tip, h - 3 + j.call(3.0)), Vector2(w * 0.45, h + j.call(3.0)),
		Vector2(j.call(4.0), h - 4 + j.call(3.0)), Vector2(10 + j.call(3.0), h * 0.62), Vector2(2 + j.call(3.0), h * 0.5), Vector2(12 + j.call(3.0), h * 0.3)])
	if not points_right:
		for i in shape.size():
			shape[i].x = w - shape[i].x
	for i in shape.size():
		shape[i].x += push
	var wood := Style.WOOD.lerp(Style.WOOD_DARK, 0.18 + tone * 0.22)
	wood = wood.lerp(Color("#ffc46b"), _hot * 0.75)
	if disabled:
		wood = wood.lerp(Color.GRAY, 0.6)
	var low := PackedVector2Array()
	for p in shape:
		low.append(p + Vector2(0, 9))
	_fat(low, Color(Style.INK, 0.9), 12.0)
	_fat(shape, Style.INK, 12.0)
	draw_colored_polygon(shape, wood)
	# grain and a lit top edge
	for i in 4:
		var y: float = h * (0.2 + 0.19 * i) + j.call(4.0)
		var x0 := 26.0 + r.randf() * w * 0.25
		var x1 := w - tip - r.randf() * w * 0.2
		if not points_right:
			x0 = w - x0
			x1 = w - x1
		var line := PackedVector2Array()
		for k in 7:
			line.append(Vector2(lerpf(x0, x1, k / 6.0) + push, y + sin(k * 1.4 + i) * 2.4))
		draw_polyline(line, wood.darkened(0.22), 3.0, true)
	draw_polyline(PackedVector2Array([shape[0] + Vector2(6 if points_right else -6, 7), shape[1] + Vector2(0, 8), shape[2] + Vector2(-2, 8)]), wood.lightened(0.35), 4.0, true)
	for x: float in [34.0, 58.0]:
		var c := Vector2(x if points_right else w - x, h * 0.5) + Vector2(push, 0)
		draw_circle(c, 7.0, Style.INK, true, -1.0, true)
		draw_circle(c + Vector2(-1, -1.5), 4.2, Color("#c9c3d8"), true, -1.0, true)
	var mid := Vector2((w + 26.0) * 0.5 if points_right else (w - 26.0) * 0.5, h * 0.5 + size_px * 0.36) + Vector2(push, 0)
	Style.text(self, "fat", mid, text, size_px, Style.CREAM.lerp(Color.WHITE, _hot), 0, 14)


func _fat(p: PackedVector2Array, c: Color, w: float) -> void:
	var ring := p.duplicate()
	ring.append(p[0])
	ring.append(p[1])
	draw_polyline(ring, c, w, true)
	draw_colored_polygon(p, c)
	for q in p:
		draw_circle(q, w * 0.5, c, true, -1.0, true)
