# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name HudHands
extends Control
## The lower edge of the screen: the hotbar, what the two hands hold, and the keys that make sense right now.
## Repainted when something changes and otherwise a few times a second.

const S := 84.0
const G := 8.0
const LOW := 28.0                 ## distance from the edge of the screen
const CARD := Vector2(232, 208)

var hud: Hud
var game: Game
var _wait := 0.0
var _was := []
var _rise := [0.0, 0.0]           ## the chosen hand's card sits a little higher


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(dt: float) -> void:
	var me := game.me
	visible = me != null and me.arsenal != null and me.life != Player.DEAD and not hud.map_open and hud.board() == null
	if not visible:
		return
	_wait -= dt
	var a := me.arsenal
	var now := [a.sel, me.life, me.quarry, me.loose, me.builder.on, me.builder.part, me.builder.turn, me.builder.tilt]
	var lively := false
	for h in a.hands:
		now.append(h.item)
		now.append(a.guns[h.item].clip if a.guns.has(h.item) else 0)
		lively = lively or h.reload_left > 0.0 or me.rig.hands[h.i].recoil > 0.04
		var goal := 1.0 if h.i == a.sel else 0.0
		lively = lively or _rise[h.i] != goal
		_rise[h.i] = move_toward(_rise[h.i], goal, dt * 9.0)
	if lively or _wait <= 0.0 or now != _was:
		_was = now
		_wait = 0.12
		queue_redraw()


func _draw() -> void:
	var me := game.me
	if me == null or me.arsenal == null:
		return
	_hotbar(me)
	for i in 2:
		_hand(me, i)
	if me.life == Player.ALIVE and hud.panel == null:
		_hints(me)


func _hotbar(me: Player) -> void:
	var x := size.x * 0.5 - (S * 9.0 + G * 8.0) * 0.5
	for i in Parts.HOTBAR:
		var r := Rect2(x + i * (S + G), size.y - LOW - S, S, S)
		SlotArt.slot(self, r, 0.0, false, i + 1)
		SlotArt.thing(self, r, me, me.pack.slots[i])


# ---------------------------------------------------------------------------- both hands
func _hand(me: Player, i: int) -> void:
	var a := me.arsenal
	var h := a.hands[i]
	var item := h.item
	var on := a.sel == i
	var down := me.life == Player.DOWN and i == 1
	var fade := 0.45 if down else 1.0
	var r := Rect2(size.x - 34.0 - CARD.x * (2 - i) - 12.0 * (1 - i), size.y - LOW - CARD.y - 12.0 * smoothstep(0.0, 1.0, _rise[i]), CARD.x, CARD.y)
	Style.card(self, r, Color("#5a3f9e") if on else Color(Style.NIGHT, 0.86 * fade), 20, 6 if on else 4, Style.SUN if on else Style.INK, 5)
	var key := "RMB" if i == 1 else "LMB"
	var word := verb(me, i)
	var w := Style.key_width(key, 25)
	Style.keycap(self, r.position + Vector2(14, 37), key, 25)
	Style.text(self, "body", r.position + Vector2(24 + w, 37), word, mini(25, int(25.0 * (CARD.x - w - 38.0) / maxf(Style.width("body", word, 25), 1.0))), Style.CREAM if on else Color("#c8b8e6"), -1, 7)
	if item == "":
		Style.text(self, "body", r.position + Vector2(CARD.x * 0.5, 118), "Empty hand", 26, Color(Style.CREAM, 0.55), 0, 0)
		return
	var kick := maxf(me.rig.hands[i].recoil, 0.0) * 5.0 if on else 0.0
	Style.picture_in(self, SlotArt.picture_of(me, item), Rect2(r.position + Vector2(18, 50 + kick), Vector2(CARD.x - 36, 78)), Color(1, 1, 1, fade))
	var level := a.level(item)
	var title := Weapons.title(item, level) if Weapons.is_gun(item) else Pack.title(item)
	Style.text(self, "body", r.position + Vector2(CARD.x * 0.5, 150), title, mini(21, int(21.0 * (CARD.x - 24.0) / maxf(Style.width("body", title, 21), 1.0))), Style.SUN, 0, 6)
	var y := r.end.y - 16.0
	var mid := r.get_center().x
	if Weapons.is_gun(item):
		_ammo(a.guns[item], h, mid, y, r)
	elif Weapons.tooly(item):
		var left := roundi(a.edge(item) * float(Weapons.TOOLS[item].uses))
		SlotArt.wear(self, Rect2(r.position.x + 22, y - 18, 128, 12), a.edge(item))
		Style.text(self, "fat", Vector2(r.end.x - 18, y - 2), str(left), 28, Style.CREAM, 1, 8)
	else:
		var n := me.pack.count(item)
		var more := SlotArt.afford(me, item) if n == 0 else 0
		var s := "x%d" % n if n > 0 else "+%d" % more if more > 0 else "None left"
		Style.text(self, "fat", Vector2(mid, y), s, 38, Style.CREAM if n > 0 else Style.SKY if more > 0 else Style.CORAL, 0, 11)


func _ammo(g: Dictionary, h: Arsenal.Hand, mid: float, y: float, r: Rect2) -> void:
	var few: bool = g.clip <= Weapons.mag_size(h.item, g.level) * 0.25
	Style.text(self, "fat", Vector2(mid + 4, y), str(g.clip), 46, Style.CORAL if few else Style.CREAM, 1, 12)
	Style.text(self, "fat", Vector2(mid + 12, y), "/", 28, Color("#d8c9ef"), -1, 8)
	if g.spare < 0:
		_infinity(Vector2(mid + 52, y - 11), 10.0)
	else:
		Style.text(self, "fat", Vector2(mid + 28, y), str(g.spare), 28, Color("#d8c9ef") if g.spare > 0 else Style.CORAL, -1, 8)
	if h.reload_left > 0.0:
		Style.meter(self, Rect2(r.position.x + 20, r.position.y + 118, CARD.x - 40, 12), 1.0 - h.reload_left / h.reload_len, Style.SUN)


func _infinity(c: Vector2, r: float) -> void:
	var p := PackedVector2Array()
	for i in 33:
		var a := TAU * i / 32.0
		var k := 1.0 / (1.0 + pow(sin(a), 2.0))
		p.append(c + Vector2(cos(a) * 1.9, sin(a) * cos(a) * 1.9) * r * k)
	draw_polyline(p, Style.INK, 12.0, true)
	draw_polyline(p, Color("#d8c9ef"), 5.0, true)


## What the next click with a hand would do.
static func verb(me: Player, i: int) -> String:
	var a := me.arsenal
	var item := a.hands[i].item
	var tree := me.quarry >= 0 and me.game.wilds.kind_of(me.quarry) == Wilds.TREE
	if i == 1 and item == "" and a.right_aims() and a.gun != "":
		return "Hold to aim"
	if a.sel != i:
		return "Choose hand"
	if Weapons.is_gun(item):
		return "Shoot"
	if Pack.is_part(item):
		return "Build"
	match item:
		"grenade": return "Throw"
		"clock": return "+5 minutes"
	if tree:
		return "Chop"
	if item.begins_with("pickaxe"):
		return "Mine" if me.quarry >= 0 else "Knock loose" if me.loose else "Swing"
	return "Swing" if item != "" else "Punch"


# ----------------------------------------------------------------------------- key hints
func _hints(me: Player) -> void:
	var mid := size.x * 0.5
	var y := size.y - LOW - S - 28.0
	var a := me.arsenal
	var b := me.builder
	if b.on:
		_build_help(me, mid, y)
		return
	var list := PackedStringArray()
	if a.gun != "" and a.guns[a.gun].clip < Weapons.mag_size(a.gun, a.level(a.gun)) and a.guns[a.gun].spare != 0:
		list.append("[R] Reload")
	if game.horde.near(me.global_position, 22.0) or game.phase == Game.NIGHT:
		list.append("[F] Bat")
		if a.gun != "" and a.hands[1].item != "" and not Style.pad:
			list.append("[Ctrl] Aim")
	else:
		list.append("[C] Craft")
		list.append("[I] Inventory")
		if not Style.pad:
			list.append("[M] Map")
	list.append("[1-9] Swap %s hand" % ("right" if a.sel == 1 else "left"))
	Style.tokens(self, Vector2(mid, y), "      ".join(list), 25)


## R and Q with pictures of what they do.
func _build_help(me: Player, mid: float, y: float) -> void:
	var b := me.builder
	var key := "RMB" if b.hand == 1 else "LMB"
	if me.arsenal.sel != b.hand:
		Style.tokens(self, Vector2(mid, y), "[%s] Choose this hand to build" % key, 28)
		return
	var item := me.arsenal.hands[b.hand].item
	var kinds: Array = Parts.ITEMS[item].parts
	var gap := 44.0
	var box := 62.0
	var build := "[%s] Build" % key
	var w := Style.tokens_width(build, 30) + gap + Style.tokens_width("[Q] Turn", 30) + 14.0 + box
	if kinds.size() > 1:
		w += gap + Style.tokens_width("[R] Tilt", 30) + 14.0 + kinds.size() * (box + 6.0)
	Style.card(self, Rect2(mid - w * 0.5 - 26.0, y - 48.0, w + 52.0, 76), Color(Style.NIGHT, 0.86), 22, 4, Style.INK, 4)
	var x := mid - w * 0.5
	x += Style.tokens(self, Vector2(x, y), build, 30, Style.CREAM, -1) + gap
	if kinds.size() > 1:
		x += Style.tokens(self, Vector2(x, y), "[R] Tilt", 30, Style.CREAM, -1) + 14.0
		for k: String in kinds:
			var r := Rect2(x, y - 41.0, box, box)
			var on := k == b.part
			Style.card(self, r, Style.SUN if on else Color("#4a3480"), 12, 4, Style.INK, 2)
			Style.picture_in(self, Pack.icon(item, k), r.grow(-7.0), Color.WHITE if on else Color(0.75, 0.7, 0.9, 0.8))
			x += box + 6.0
		x += gap - 6.0
	x += Style.tokens(self, Vector2(x, y), "[Q] Turn", 30, Style.CREAM, -1) + 14.0
	var c := Vector2(x + box * 0.5, y - 10.0)
	draw_circle(c, 29.0, Style.INK, true, -1.0, true)
	draw_circle(c, 25.0, Color("#4a3480"), true, -1.0, true)
	HudView.arrow(self, c, me.yaw - b.turn * PI * 0.5, 17.0, Style.SUN)
	var n := me.pack.count(item)
	var more := SlotArt.afford(me, item) if n == 0 else 0
	var s := "%s%s" % [Pack.title(item), ": " + String(Parts.DATA[b.part].title).to_lower() if kinds.size() > 1 else ""]
	Style.text(self, "fat", Vector2(mid, y - 64.0), s + ("   x%d" % n if n > 0 else "   +%d" % more if more > 0 else ""), 32, Style.CREAM if n + more > 0 else Style.CORAL, 0, 10)
