# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name SlotBoard
extends Control
## A panel made of squares: the backpack, crafting, the shop and trading. Things are dragged from slot to slot, or
## picked up with one click and put down with the next. A gamepad walks from square to square.


class Cell:
	extends RefCounted
	var kind := ""                ## "slot" for places in the backpack, anything else is up to the panel
	var rect := Rect2()
	var id := ""
	var i := -1
	var hot := 0.0                ## 0..1, glows under the pointer
	var jolt := 0.0               ## 1 right after something happened here, then fades


var game: Game
var cells: Array[Cell] = []
var over: Cell                    ## under the pointer
var carry := -1                   ## slot whose content sticks to the pointer
var panel := Rect2()

var _fresh := false               ## picked up with the click that is still going on
var _from := Vector2.ZERO
var _at := Vector2.ZERO           ## the pointer
var _walking := false             ## moved with keys, so the square gets a frame
var _down: Cell                   ## the square a button is held down on
var _down_for := 0.0
var _size_was := Vector2.ZERO
var _t := 0.0


func _init() -> void:
	theme = Style.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func open() -> void:
	visible = true
	carry = -1
	_down = null
	over = null
	_lay()


func close() -> void:
	if visible:
		visible = false
		carry = -1
		_down = null
		Sfx.ui("click", -12.0, 0.8)


# ------------------------------------------------------------------------ for the panels
## Fills `cells`.
func _lay_out() -> void:
	pass


## Something that is not a slot was clicked. again: the button is still held down.
func _click(_c: Cell, _shift: bool, _again: bool) -> void:
	pass


## The same with the right button.
func _unclick(_c: Cell, _shift: bool) -> void:
	pass


## One notch of the mouse wheel, 1 is down.
func _wheel(_dir: int) -> void:
	pass


## Some squares are only there at times.
func _there(_c: Cell) -> bool:
	return true


## The content of a slot was dropped on something that is not a slot.
func _take(_c: Cell, _slot: int) -> void:
	pass


func add(kind: String, rect: Rect2, id := "", i := -1) -> Cell:
	var c := Cell.new()
	c.kind = kind
	c.rect = rect
	c.id = id
	c.i = i
	cells.append(c)
	return c


func cell(kind: String, id := "") -> Cell:
	for c in cells:
		if c.kind == kind and (id == "" or c.id == id):
			return c
	return null


## Nine slots in a row, starting with number `first`.
func add_row(at: Vector2, first: int, side := 88.0, gap := 8.0) -> void:
	for k in Parts.HOTBAR:
		add("slot", Rect2(at + Vector2(k * (side + gap), 0), Vector2(side, side)), "", first + k)


func _lay() -> void:
	var kind := over.kind if over else ""
	var id := over.id if over else ""
	var i := over.i if over else -1
	var hot := over.hot if over else 0.0
	cells.clear()
	over = null
	_size_was = size
	_lay_out()
	for c in cells:
		if c.kind == kind and c.id == id and c.i == i and kind != "" and _there(c):
			over = c
			c.hot = hot
	if over == null and not _walking:
		over = _cell_at(_at)


# ------------------------------------------------------------------------------- pointer
func _cell_at(p: Vector2) -> Cell:
	for c in cells:
		if c.rect.has_point(p) and _there(c):
			return c
	return null


func _point(c: Cell) -> void:
	if c != over:
		over = c
		if c:
			Sfx.ui("tick", -18.0, 1.2)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouse:
		_at = e.position
		_walking = false
		_point(_cell_at(_at))
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press(e.shift_pressed)
			else:
				_release()
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			if carry >= 0:
				carry = -1
			elif over and over.kind == "slot":
				quick(over.i)
			elif over:
				_unclick(over, e.shift_pressed)
		elif e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			_wheel(1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	accept_event()


func _press(shift: bool) -> void:
	if carry >= 0:
		_drop(over)
		return
	if over == null:
		return
	if over.kind != "slot":
		_down = over
		_down_for = 0.0
		_click(over, shift, false)
	elif shift:
		quick(over.i)
	elif game.me.pack.slots[over.i] != "":
		carry = over.i
		_fresh = true
		_from = _at
		Sfx.ui("tick", -10.0, 0.9)


func _release() -> void:
	_down = null
	if carry < 0 or not _fresh:
		return
	_fresh = false
	if over and over.kind == "slot" and over.i == carry and _at.distance_to(_from) < 16.0:
		return                        # only a click: it sticks to the pointer until the next one
	_drop(over)


func _drop(c: Cell) -> void:
	var from := carry
	carry = -1
	_fresh = false
	if c == null:
		return
	if c.kind != "slot":
		_take(c, from)
	elif c.i != from:
		game.me.pack.swap(from, c.i)
		c.jolt = 1.0
		Sfx.ui("swap", -12.0)


## Sends something to the other place: backpack to hotbar, hotbar and hands to the backpack.
func quick(i: int) -> void:
	var pack := game.me.pack
	if pack.slots[i] == "":
		return
	var to := -1
	if i < Parts.HOTBAR:
		to = pack.free_slot(Parts.HOTBAR)
	else:
		to = pack.free_slot(0, Parts.HOTBAR)
		if to < 0:
			to = pack.free_slot(Parts.HOTBAR) if i >= Pack.HAND else Pack.HAND + game.me.arsenal.sel
	if to < 0:
		Sfx.ui("nope", -10.0)
		return
	pack.swap(i, to)
	Sfx.ui("swap", -12.0)
	for c in cells:
		if c.kind == "slot" and c.i == to:
			c.jolt = 1.0


## Keys while the panel is open. Returns true if it was one of ours.
func key(e: InputEvent) -> bool:
	var pack := game.me.pack
	if e is InputEventKey:
		for n in Parts.HOTBAR:
			if e.is_action_pressed("slot_%d" % (n + 1)):
				if over and over.kind == "slot":
					pack.swap(over.i, n)
				elif over and pack.slots.has(over.id) and over.id != "":
					pack.swap(pack.slots.find(over.id), n)
				else:
					game.me.arsenal.trade_slot(n)
				carry = -1
				Sfx.ui("swap", -12.0)
				return true
	for d: Array in [["ui_left", Vector2.LEFT], ["ui_right", Vector2.RIGHT], ["ui_up", Vector2.UP], ["ui_down", Vector2.DOWN]]:
		if e.is_action_pressed(d[0], true):
			_walk(d[1])
			return true
	if e.is_action_pressed("ui_accept"):
		_press(false)
		_release()
		return true
	if e is InputEventJoypadButton and e.is_action_pressed("reload") and over and over.kind == "slot":
		quick(over.i)
		return true
	return false


func _walk(dir: Vector2) -> void:
	_walking = true
	if over == null:
		over = cells[0] if not cells.is_empty() else null
	else:
		var from := over.rect.get_center()
		var best: Cell = null
		var least := INF
		for c in cells:
			var along := (c.rect.get_center() - from).dot(dir)
			if c == over or along < 6.0 or not _there(c):
				continue
			var aside := from.clamp(c.rect.position, c.rect.end) - from          # big ones are as close as their edge
			var s := along + absf(aside.dot(Vector2(-dir.y, dir.x))) * 2.5
			if s < least:
				least = s
				best = c
		if best == null:
			return
		over = best
	Sfx.ui("tick", -16.0, 1.2)
	if over:
		_at = over.rect.get_center()


func _process(dt: float) -> void:
	if not visible or game == null or game.me == null:
		return
	_t += dt
	if size != _size_was:
		_lay()
	for c in cells:
		c.hot = move_toward(c.hot, 1.0 if c == over else 0.0, dt * 9.0)
		c.jolt = move_toward(c.jolt, 0.0, dt * 4.0)
	if _down:
		var was := _down_for
		_down_for += dt
		if _down != over:
			_down = null
		elif _down_for > 0.4 and int(_down_for / 0.11) > int(was / 0.11):
			_click(_down, Input.is_key_pressed(KEY_SHIFT), true)
	if game.me.life != Player.ALIVE:
		close()
	queue_redraw()


# ------------------------------------------------------------------------------- painting
## The card everything sits on, with a headline. Returns where the headline ends.
func _frame(title: String, colour: Color) -> float:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Style.INK, 0.55))
	Style.card(self, panel, Color(Style.NIGHT, 0.97), 28, 6, Style.INK, 9)
	return panel.position.x + 34.0 + Style.text(self, "fat", panel.position + Vector2(34, 72), title, 56, colour, -1, 16)


## What we own, right-aligned: points, wood, stone, metal. Great riches are written smaller, so they stay to the right
## of [param left]. Returns where it starts.
func _purse(right: float, y: float, left: float) -> float:
	var px := 34
	while px > 14 and _purse_width(px) > right - left:
		px -= 1
	var x := right
	for what: String in ["metal", "stone", "wood", "points"]:
		x -= Style.text(self, "fat", Vector2(x, y - 13.0 + px * 0.38), Style.commas(game.have(game.me.id, what)), px, Style.STUFF[what], 1, 10) + 28.0
		Style.picture(self, SlotArt.coin(what), Vector2(x + 2, y - 13), 46)
		x -= 40.0
	return x + 19.0


func _purse_width(px: int) -> float:
	var w := 0.0
	for what: String in Game.GOODS:
		w += Style.width("fat", Style.commas(game.have(game.me.id, what)), px) + 68.0
	return w


func _button(c: Cell, s: String, fill := Style.SUN, on := true, px := 28) -> void:
	var lift := 3.0 * c.hot if on else 0.0
	var r := Rect2(c.rect.position - Vector2(0, lift), c.rect.size)
	Style.card(self, r, (fill.lightened(0.22 * c.hot) if on else Color("#7d6e92")), 15, 5, Style.INK, 4 + int(lift))
	px = mini(px, int(px * (r.size.x - 20.0) / maxf(Style.width("fat", s, px), 1.0)))
	draw_string(Style.font("fat"), Vector2(r.get_center().x - Style.width("fat", s, px) * 0.5, r.get_center().y + px * 0.36), s.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, px, Style.INK if on else Color("#40344f"))
	_ring(c, r)


## A frame for whatever the keys have chosen.
func _ring(c: Cell, r: Rect2) -> void:
	if c == over and _walking:
		draw_style_box(Style.box(Color(0, 0, 0, 0), 18, 4, Color.WHITE, 0), r.grow(5))


func _paint_slots() -> void:
	var me := game.me
	for c in cells:
		if c.kind != "slot":
			continue
		var hand := c.i >= Pack.HAND
		var r := c.rect.grow(3.0 * sin(c.jolt * PI))
		SlotArt.slot(self, r, c.hot, hand and me.arsenal.sel == c.i - Pack.HAND, c.i + 1 if c.i < Parts.HOTBAR else 0)
		SlotArt.thing(self, r, me, me.pack.slots[c.i], Color(1, 1, 1, 0.25 if c.i == carry else 1.0), 1.0 + 0.08 * c.hot)
		_ring(c, r)


## Drawn last: what the pointer drags along.
func _paint_carried() -> void:
	if carry < 0:
		return
	var s := 92.0
	SlotArt.thing(self, Rect2(_at - Vector2(s, s) * 0.5 + Vector2(6, 8), Vector2(s, s)), game.me, game.me.pack.slots[carry])


## The two hands, each with its mouse button.
func _hand_labels() -> void:
	for c in cells:
		if c.kind == "slot" and c.i >= Pack.HAND:
			var right := c.i > Pack.HAND
			var mid := c.rect.get_center().x
			var px := 24
			var word := "Right" if right else "Left"
			var w := Style.key_width("RMB" if right else "LMB", px) + 10.0 + Style.width("body", word, px)
			Style.keycap(self, Vector2(mid - w * 0.5, c.rect.position.y - 20), "RMB" if right else "LMB", px)
			Style.text(self, "body", Vector2(mid + w * 0.5, c.rect.position.y - 18), word, px, Style.CREAM, 1, 7)
