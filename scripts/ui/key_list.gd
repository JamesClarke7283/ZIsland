# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name KeyList
extends Control
## Every button of the game, painted as key caps in three columns.

const ROWS := [
	["Hands", ["[LMB] left hand", "[RMB] right hand", "First click chooses a hand", "Next clicks use what it holds", "[1-9] swap with the hotbar", "[RMB] hold to aim, hand empty", "[Ctrl] aim any time"]],
	["Build and craft", ["[C] craft", "[I] inventory", "[R] tilt a part", "[Q] turn a part", "[E] open, use, hold to board up", "Pickaxe: take parts down again", "[T] trade with a friend"]],
	["Everything else", ["[WASD] move   [Space] jump", "[Shift] sprint", "[R] reload   [F] bat", "[N] bring on the night", "[M] map   [Tab] scores", "[Q] look over the other shoulder", "[Y] / [N] answer a trade"]],
]


func _init() -> void:
	custom_minimum_size = Vector2(1330, 372)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	for i in ROWS.size():
		var r := Rect2(i * 446.0, 0, 438, size.y)
		Style.card(self, r, Color(Style.NIGHT, 0.92), 22, 5, Style.INK, 5)
		Style.text(self, "fat", r.position + Vector2(24, 44), ROWS[i][0], 30, Style.SUN, -1, 9)
		for k in ROWS[i][1].size():
			Style.tokens(self, r.position + Vector2(24, 92 + k * 42), ROWS[i][1][k], 23, Style.CREAM, -1)
