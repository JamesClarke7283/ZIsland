# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Results
extends Control
## The end of a run: what you managed, and whether it beat the record.

var hud: Hud
var _clock := 0.0
var _shown := 0.0
var _again: PlankButton
var _home: PlankButton


func _init(h: Hud) -> void:
	hud = h
	theme = Style.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -150
	row.offset_bottom = -50
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 60)
	add_child(row)
	if Net.is_host():
		_again = PlankButton.new("Play again", -1.2)
		_again.pressed.connect(func() -> void: hud.game.begin())
		row.add_child(_again)
		_again.grab_focus.call_deferred()
	else:
		var l := Style.label("Waiting for the host to start again", 32, Style.CREAM, "body", 10)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
	_home = PlankButton.new("Main menu", 1.2)
	_home.points_right = false
	_home.pressed.connect(hud.leave)
	row.add_child(_home)


func _process(dt: float) -> void:
	_clock += dt
	_shown = minf(_shown + dt / 1.6, 1.0)
	if Style.pad and _clock > 1.5 and get_viewport().gui_get_focus_owner() == null:
		_home.grab_focus()             # all a guest can choose. Not at once: whoever still jumps would leave
	queue_redraw()


func _draw() -> void:
	var r := hud.game.result
	if r.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(Style.INK, 0.72 * minf(_clock * 1.5, 1.0)))
	var cx := size.x * 0.5
	var y := size.y * 0.5 - 330.0
	var pop := 1.0 + 0.8 * exp(-_clock * 7.0) * cos(_clock * 14.0)
	draw_set_transform(Vector2(cx, y + 60), -0.03 + sin(_clock * 1.3) * 0.012, Vector2.ONE * pop)
	Style.text(self, "fat", Vector2.ZERO, "YOU GOT MUNCHED!", 128, Style.CORAL, 0, 30)
	draw_set_transform(Vector2.ZERO)
	var k := 1.0 - pow(1.0 - _shown, 3.0)
	var w := 1120.0
	var card := Rect2(cx - w * 0.5, y + 110, w, 330)
	Style.card(self, card, Color(Style.NIGHT, 0.96), 30, 7)
	Style.text(self, "body", Vector2(cx - 280, y + 176), "Score", 34, Style.CREAM, 0, 0)
	Style.text(self, "fat", Vector2(cx - 280, y + 268), Style.commas(int(r.score * k)), 92, Style.SUN, 0, 20)
	Style.text(self, "body", Vector2(cx + 280, y + 176), "Wave", 34, Style.CREAM, 0, 0)
	Style.text(self, "fat", Vector2(cx + 280, y + 268), str(int(ceilf(r.wave * k))), 92, Style.SLIME, 0, 20)
	if _shown >= 1.0:
		for e: Array in [[r.new_score, cx - 280], [r.new_wave, cx + 280]]:
			if e[0]:
				draw_set_transform(Vector2(e[1] + 150, y + 190), 0.2, Vector2.ONE * (1.0 + 0.06 * sin(_clock * 6.0)))
				Style.text(self, "comic", Vector2.ZERO, "NEW BEST!", 44, Style.PINK, 0, 14)
				draw_set_transform(Vector2.ZERO)
	Style.text(self, "body", Vector2(cx - 280, y + 312), "Best  " + Style.commas(Best.score), 28, Color(Style.CREAM, 0.8), 0, 0)
	Style.text(self, "body", Vector2(cx + 280, y + 312), "Best  %d" % Best.wave, 28, Color(Style.CREAM, 0.8), 0, 0)
	draw_line(Vector2(card.position.x + 60, y + 346), Vector2(card.end.x - 60, y + 346), Color(Style.CREAM, 0.2), 3.0)
	Style.text(self, "body", Vector2(cx, y + 398), "%d %s splatted   ·   %d %s" % [int(r.kills * k), "zombie" if r.kills == 1 else "zombies", int(r.heads * k), "headshot" if r.heads == 1 else "headshots"], 34, Style.CREAM, 0, 0)
	var list := hud.game.everyone()
	if list.size() > 1:
		list.sort_custom(func(a: Player, b: Player) -> bool: return hud.game.stats.get(a.id, {}).get("score", 0) > hud.game.stats.get(b.id, {}).get("score", 0))
		var line := PackedStringArray()
		for p in list:
			line.append("%s  %s" % [p.title(), Style.commas(hud.game.stats.get(p.id, {}).get("score", 0))])
		Style.text(self, "body", Vector2(cx, y + 486), "     ".join(line), 28, Style.SKY, 0, 9)
