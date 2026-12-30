# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Trade
extends SlotBoard
## T next to a friend. What lies on the table is the deal: some of our things on the left, some of theirs on the right.
## Everything can change hands: points, wood, stone, metal, parts, used tools and guns with what is left in them.
## Whoever owns more than fits gets pages, with an arrow on either side to go across.
## The friend says yes or no, the host does the swapping.

const HALF := 524.0               ## width of one side
const GAP := 8.0
const ACROSS := 6                 ## squares next to each other. With arrows beside them it is one less
const ROWS := 3
const STEP := (HALF + GAP) / ACROSS
const TABLE := 150.0              ## how far down everything is
const AMOUNT := 264.0
const BAG := 372.0
const THINGS := 460.0

var with := 0                     ## peer id of the friend
var deal := {"give": {}, "want": {}}      ## what lies on the table: thing -> how many
var pick := {"give": "", "want": ""}      ## what the buttons with - and + change
var page := {"give": 0, "want": 0}
var _stock := {"give": [], "want": []}    ## what each side owns besides points and materials
var _slide := {"give": 0.0, "want": 0.0}  ## +1 or -1 right after turning the page, then back to 0
var _deep := 0.0                  ## how far down the squares go
var _news := ""
var _news_good := false
var _waiting := 0.0
var _bye := -1.0
var _top := Rect2()               ## where an offer from a friend lies on top of everything, if there is one
var _top_for := 0.0


func _init() -> void:
	super()
	name = "Trade"


func start(id: int) -> void:
	if id != with:
		_clear()
	with = id
	_news = ""
	_waiting = 0.0
	_bye = -1.0
	game.me.arsenal.show_kit()
	Sfx.ui("click", -9.0)
	open()


func _clear() -> void:
	deal = {"give": {}, "want": {}}
	pick = {"give": "", "want": ""}
	page = {"give": 0, "want": 0}


func _owner(side: String) -> int:
	return game.me.id if side == "give" else with


func _things(side: String) -> Array:
	return Pack.everything().filter(func(item: String) -> bool: return game.have(_owner(side), item) > 0)


func _pages(side: String) -> int:
	var n: int = _stock[side].size()
	return 1 if n <= ACROSS * ROWS else ceili(float(n) / ((ACROSS - 1) * ROWS))


## Is there a page in this direction?
func _leads_on(side: String, dir: int) -> bool:
	return page[side] + dir >= 0 and page[side] + dir < _pages(side)


func _lay_out() -> void:
	var rows := 2
	var more := false
	for side: String in deal:
		_stock[side] = _things(side)
		page[side] = clampi(page[side], 0, _pages(side) - 1)
		rows = clampi(ceili(float(_stock[side].size()) / ACROSS), rows, ROWS)
		more = more or _pages(side) > 1
	_deep = rows * STEP - GAP
	var tall := THINGS + _deep + (212.0 if more else 186.0)
	panel = Rect2(((size - Vector2(1180, tall)) * 0.5).round(), Vector2(1180, tall))
	var o := panel.position
	add("close", Rect2(panel.end.x - 84, o.y + 22, 56, 56))
	for side: String in deal:
		var x := _left(side)
		for i in Game.DEAL:
			add(side + "_on", Rect2(x + i * 134.0, o.y + TABLE, 122, 100), "", i)
		for i in 4:
			add(side + "_by", Rect2(x + [0.0, 78.0, 376.0, 454.0][i], o.y + AMOUNT, 70, 58), "", [-10, -1, 1, 10][i])
		for i in Game.GOODS.size():
			add(side, Rect2(x + i * 134.0, o.y + BAG, 122, 80), Game.GOODS[i])
		var flaps := _pages(side) > 1
		var c := ACROSS - 1 if flaps else ACROSS
		var here: Array = _stock[side].slice(page[side] * c * ROWS, (page[side] + 1) * c * ROWS)
		for i in here.size():
			add(side, Rect2(x + (i % c + (0.5 if flaps else 0.0)) * STEP, o.y + THINGS + (i / c) * STEP, STEP - GAP, STEP - GAP), here[i])
		if flaps:
			add(side + "_go", Rect2(x, o.y + THINGS, STEP * 0.5 - GAP, _deep), "", -1)
			add(side + "_go", Rect2(x + (ACROSS - 0.5) * STEP, o.y + THINGS, STEP * 0.5 - GAP, _deep), "", 1)
	add("offer", Rect2(o.x + 390, panel.end.y - 124, 400, 72))
	_top = _on_top()
	if _top.has_area():
		add("yes", Rect2(_top.position.x + 28, _top.end.y - 60, 222, 46))
		add("no", Rect2(_top.position.x + 262, _top.end.y - 60, 180, 46))


func _left(side: String) -> float:
	return panel.position.x + (40.0 if side == "give" else 616.0)


func _on_top() -> Rect2:
	if game.hud.offers.is_empty():
		return Rect2()
	var s := SlotArt.offer_size(game, game.hud.offers[0])
	return Rect2((panel.get_center() - s * 0.5).round(), s)


## With an offer waiting there is nothing else to click on.
func _there(c: Cell) -> bool:
	return _top.has_area() == (c.kind in ["yes", "no"]) and (not c.kind.ends_with("_by") or _countable(c.kind.left(4)))


## Is there anything to add up? Nobody has more than one of the same gun.
func _countable(side: String) -> bool:
	return pick[side] != "" and not Weapons.is_gun(pick[side])


# ------------------------------------------------------------------------------ the table
func _click(c: Cell, shift: bool, again: bool) -> void:
	if again and not c.kind in ["give", "want", "give_by", "want_by"]:
		return
	match c.kind:
		"close":
			close()
			return
		"yes", "no":
			if _top_for > 0.6 and not game.hud.offers.is_empty():      # it may have popped up right under a click
				game.hud._answer(c.kind == "yes")
			return
		"offer":
			_offer()
			return
		"give_go", "want_go":
			_turn(c.kind.left(4), c.i)
			return
	if not _open_table():
		return
	var side := c.kind.left(4)
	match c.kind.substr(4):
		"":
			_put(side, c.id, _step(c.id) * (10 if shift else 1), c)
		"_by":
			_put(side, pick[side], c.i * _step(pick[side]) * (10 if shift else 1))
		"_on":
			if c.i < deal[side].size():
				pick[side] = deal[side].keys()[c.i]
				Sfx.ui("tick", -10.0)


## The right button takes things back.
func _unclick(c: Cell, shift: bool) -> void:
	var side := c.kind.left(4)
	if not side in deal or not _open_table():
		return
	match c.kind.substr(4):
		"":
			_put(side, c.id, -_step(c.id) * (10 if shift else 1), c)
		"_on":
			if c.i < deal[side].size():
				var what: String = deal[side].keys()[c.i]
				_put(side, what, -deal[side][what])


## The wheel turns the pages of the side it is on.
func _wheel(dir: int) -> void:
	var side := "give" if _at.x < panel.get_center().x else "want"
	if not _top.has_area() and _leads_on(side, dir) and absf(_slide[side]) < 0.4:
		_turn(side, dir)


## To the next page or the one before.
func _turn(side: String, dir: int) -> void:
	if not _leads_on(side, dir):
		Sfx.ui("nope", -12.0)
		return
	page[side] += dir
	_slide[side] = float(dir)
	_lay()
	if over and over.kind == side + "_go":
		over.jolt = 1.0
	Sfx.ui("swap", -12.0, 1.12 if dir > 0 else 0.94)


## Points and materials come in tens, everything else one at a time.
func _step(what: String) -> int:
	return 10 if what in Game.GOODS else 1


## Nothing moves while a friend thinks about it.
func _open_table() -> bool:
	if _waiting > 0.0 or _bye > 0.0:
		Sfx.ui("nope", -9.0)
		return false
	return true


## Puts more of something on the table, or takes some back.
func _put(side: String, what: String, n: int, from: Cell = null) -> void:
	var table: Dictionary = deal[side]
	_news = ""
	if what == "" or n < 0 and not table.has(what):
		Sfx.ui("nope", -12.0)
		return
	if not table.has(what) and table.size() >= Game.DEAL:
		_news = "The table is full"
		_news_good = false
		Sfx.ui("nope", -9.0)
		return
	var now := clampi(int(table.get(what, 0)) + n, 0, game.have(_owner(side), what))
	if now > 0:
		table[what] = now
	else:
		table.erase(what)
	pick[side] = what
	for c in cells:
		if c == from or c.kind == side + "_on" and c.i == table.keys().find(what):
			c.jolt = 1.0
	Sfx.ui("tick", -10.0, 1.15 if n > 0 else 0.9)


func _offer() -> void:
	if _waiting > 0.0:                     # changed our mind
		game.drop_trade.rpc_id(1)
		_waiting = 0.0
		_news = ""
		Sfx.ui("click", -9.0, 0.8)
	elif _ready_to_go():
		game.me.arsenal.show_kit()
		game.ask_trade.rpc_id(1, with, deal.give, deal.want)
	else:
		Sfx.ui("nope", -9.0)


func _hitch() -> Array:
	return game.hitch(game.me.id, with, deal.give, deal.want)


func _ready_to_go() -> bool:
	return _waiting <= 0.0 and _bye <= 0.0 and deal.give.size() + deal.want.size() > 0 and _hitch().is_empty()


## The host tells how it went.
func news(what: String, who: int, s: String) -> void:
	if who != with:
		return
	if not visible:
		if what == "yes":
			_clear()
		return
	if what == "yes":
		_bye = 1.3
	_news = s
	_news_good = what in ["sent", "yes"]
	_waiting = Game.OFFER_SECS if what == "sent" else 0.0


func _process(dt: float) -> void:
	super(dt)
	if _bye > 0.0:
		_bye -= dt
		if _bye <= 0.0:
			_clear()
			close()
	if not visible:
		return
	_top_for = _top_for + dt if _top.has_area() else 0.0
	_waiting -= dt
	var p := game.player(with)
	if p == null or p.life != Player.ALIVE or p.global_position.distance_to(game.me.global_position) > 8.0:
		close()
		return
	for side: String in deal:
		_slide[side] = move_toward(_slide[side], 0.0, dt * 6.0)
		var table: Dictionary = deal[side]
		for what: String in table.keys():
			table[what] = mini(table[what], game.have(_owner(side), what))
			if table[what] <= 0:
				table.erase(what)
	if _top != _on_top() or _stock.give != _things("give") or _stock.want != _things("want"):
		_lay()


# ------------------------------------------------------------------------------- painting
func _draw() -> void:
	if game == null or game.me == null or game.player(with) == null:
		return
	var them := game.player(with).title()
	_frame("Trade with " + them, Style.SUN)
	_button(cell("close"), "X", Style.CORAL)
	var o := panel.position
	for side: String in deal:
		var x := _left(side)
		var give := side == "give"
		Style.text(self, "fat", Vector2(x, o.y + TABLE - 14), "You give" if give else "You get", 32, Style.CORAL if give else Style.SLIME, -1, 10)
		Style.text(self, "body", Vector2(x, o.y + BAG - 14), "Your things" if give else "%s's things" % them, 23, Color(Style.CREAM, 0.75), -1, 0)
		for c in cells:
			if c.kind.left(4) == side:
				match c.kind.substr(4):
					"": _paint_thing(c, side)
					"_on": _paint_place(c, side)
					"_go": _paint_arrow(c, side)
					"_by":
						if _countable(side):
							_button(c, "%+d" % (c.i * _step(pick[side])), Style.SKY if c.i > 0 else Color("#b9a5dc"), _waiting <= 0.0, 25)
		if deal[side].is_empty():
			Style.card(self, Rect2(x, o.y + TABLE, HALF, 100), Color("#1c1038"), 16, 4, Color("#3d2a6b"), 0)
			Style.text(self, "body", Vector2(x + HALF * 0.5, o.y + TABLE + 58), "Click on what you want to give" if give else "Click on what you would like", 24, Color(Style.CREAM, 0.7), 0, 0)
		_paint_amount(side, Vector2(x + HALF * 0.5, o.y + AMOUNT))
		_paint_dots(side, Vector2(x + HALF * 0.5, o.y + THINGS + _deep + 23.0))
	_paint_deal(them)
	if _top.has_area() and not game.hud.offers.is_empty():
		draw_style_box(Style.box(Color(Style.INK, 0.72), 24, 0, Style.INK, 0), panel.grow(-5))
		SlotArt.offer(self, _top, game, game.hud.offers[0])
		_button(cell("yes"), "Yes, deal!", Style.SLIME, true, 26)
		_button(cell("no"), "No thanks", Style.CORAL, true, 26)
	elif over and over.kind in deal:
		_tag(over)


## One of the things somebody owns.
func _paint_thing(c: Cell, side: String) -> void:
	var on: bool = deal[side].has(c.id)
	var r := c.rect.grow(3.0 * sin(c.jolt * PI))
	if not c.id in Game.GOODS:
		r.position.x += 34.0 * _slide[side] * absf(_slide[side])
	var n := game.have(_owner(side), c.id)
	Style.card(self, r, (Style.GRAPE.lightened(0.2) if on else Color("#33215f")).lightened(0.14 * c.hot), 14, 5 if on else 4, Style.SUN if on else Style.INK, 3)
	SlotArt.ware(self, r, c.id, n, game.condition(_owner(side), c.id, n), Style.CREAM, Color(1, 1, 1, 0.45 if _waiting > 0.0 else 1.0), 1.0 + 0.07 * c.hot)
	_ring(c, r)


## Beside the squares: to the next page, or back.
func _paint_arrow(c: Cell, side: String) -> void:
	var on := _leads_on(side, c.i)
	var r := c.rect.grow(3.0 * sin(c.jolt * PI))
	Style.card(self, r, Color("#6a4bb0").lightened(0.18 * c.hot) if on else Color("#1c1038"), 14, 4, Style.INK if on else Color("#3d2a6b"), 3 if on else 0)
	var at := r.get_center() + Vector2(c.i * (3.0 * c.hot if on else 0.0), 0)
	if on:
		_wedge(at, c.i, 6.0, Style.INK)
	_wedge(at, c.i, 2.0, Style.SUN if on else Color("#3d2a6b"))
	_ring(c, r)


## A triangle with round corners that points left or right.
func _wedge(at: Vector2, dir: int, fat: float, colour: Color) -> void:
	var p := PackedVector2Array([at + Vector2(-7.0 * dir, -19), at + Vector2(8.0 * dir, 0), at + Vector2(-7.0 * dir, 19)])
	draw_colored_polygon(p, colour)
	for i in 3:
		draw_line(p[i], p[(i + 1) % 3], colour, fat * 2.0, true)
		draw_circle(p[i], fat, colour, true, -1.0, true)


## One dot for every page.
func _paint_dots(side: String, mid: Vector2) -> void:
	var n := _pages(side)
	if n < 2:
		return
	for i in n:
		var here: bool = i == page[side]
		var at := mid + Vector2((i - (n - 1) * 0.5) * 24.0, 0)
		draw_circle(at, 9.0 if here else 7.0, Style.INK, true, -1.0, true)
		draw_circle(at, 6.0 if here else 4.0, Style.SUN if here else Color("#8a6cd0"), true, -1.0, true)


## One place on the table.
func _paint_place(c: Cell, side: String) -> void:
	var list: Array = deal[side].keys()
	if c.i >= list.size():
		if not list.is_empty():
			Style.card(self, c.rect, Color("#1c1038"), 16, 4, Color("#3d2a6b"), 0)
		return
	var what: String = list[c.i]
	var chosen: bool = pick[side] == what
	var r := c.rect.grow(4.0 * sin(c.jolt * PI))
	Style.card(self, r, Color("#6a4bb0").lightened(0.12 * c.hot), 16, 6 if chosen else 4, Style.SUN if chosen else Style.INK, 3)
	SlotArt.ware(self, r, what, deal[side][what], game.condition(_owner(side), what, deal[side][what]), Style.STUFF.get(what, Style.CREAM))
	_ring(c, r)


## What the buttons with - and + are about.
func _paint_amount(side: String, at: Vector2) -> void:
	var what: String = pick[side]
	if what == "":
		return
	var n: int = deal[side].get(what, 0)
	var s := Style.commas(n)
	var state := game.condition(_owner(side), what, n)
	var title := SlotArt.title_of(what, state)
	if Weapons.is_gun(what):
		Style.text(self, "fat", at + Vector2(0, 30), title, Style.fit("fat", title, 28, HALF), Style.CREAM, 0, 9)
		if state.size() == 3:
			Style.text(self, "body", at + Vector2(0, 57), "%s shots left in it" % Style.commas(int(state[1]) + int(state[2])), 21, Color(Style.CREAM, 0.8), 0, 6)
		return
	Style.text(self, "fat", at + Vector2(0, 32), s, Style.fit("fat", s, 38, 200.0), Style.STUFF.get(what, Style.CREAM), 0, 11)
	Style.text(self, "body", at + Vector2(0, 58), title, Style.fit("body", title, 21, 212.0), Style.CREAM, 0, 6)


## What is still in the way, or how it went, and the big button.
func _paint_deal(them: String) -> void:
	var give: bool = not deal.give.is_empty()
	var want: bool = not deal.want.is_empty()
	var s := _news
	var colour := Style.SLIME if _news_good else Style.CORAL
	var h := _hitch() if _news == "" and (give or want) else []
	if s == "" and not h.is_empty():
		s = game.hud.trade_words(h)
		colour = Style.CORAL
	elif s == "" and give and not want:
		s = "A present for %s" % them
		colour = Style.CREAM
	elif _waiting > 0.0:
		s += "   %d" % ceili(_waiting)
	Style.text(self, "body", Vector2(panel.get_center().x, panel.end.y - 140), s, 28, colour, 0, 8)
	_button(cell("offer"), "Take it back" if _waiting > 0.0 else "Give it" if give and not want else "Ask for it" if want and not give else "Offer it", Color("#b9a5dc") if _waiting > 0.0 else Style.SLIME, _waiting > 0.0 or _ready_to_go(), 36)
	Style.tokens(self, Vector2(panel.get_center().x, panel.end.y - 20), "[LMB] more    [RMB] less    [Shift] ten times as much", 21, Color(Style.CREAM, 0.8))


## Name and condition of the thing under the pointer.
func _tag(c: Cell) -> void:
	var id := _owner(c.kind)
	var state := game.condition(id, c.id, game.have(id, c.id))
	var s := SlotArt.title_of(c.id, state)
	if Weapons.is_gun(c.id):
		s += "   ·   %s shots" % Style.commas(int(state[1]) + int(state[2])) if state.size() == 3 else ""
	elif Weapons.tooly(c.id):
		s += "   ·   %d blows left" % (state[0] if not state.is_empty() else Weapons.TOOLS[c.id].uses)
	elif not c.id in Game.GOODS:
		s += "   ·   " + Pack.blurb(c.id)
	var w := Style.width("body", s, 22) + 32.0
	var x := clampf(c.rect.get_center().x - w * 0.5, panel.position.x + 12.0, panel.end.x - 12.0 - w)
	var r := Rect2(x, c.rect.position.y - 50.0, w, 42)
	Style.card(self, r, Style.CREAM, 13, 4, Style.INK, 3)
	draw_string(Style.font(), r.position + Vector2(16, 29), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Style.INK)
