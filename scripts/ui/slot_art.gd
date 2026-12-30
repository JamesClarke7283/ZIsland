# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name SlotArt
## Paints what lies in a slot: its picture, how many there are, how worn a tool is and how full a gun.


## How many of something could be made right now from the materials at hand.
static func afford(me: Player, item: String) -> int:
	var c := Parts.cost(item) if Pack.counted(item) else {}
	if c.is_empty():
		return 0
	var n := Parts.STACK
	for what: String in c:
		n = mini(n, me.game.have(me.id, what) / int(c[what]))
	return n


## The slot itself. digit: the number key that belongs to it, 0 for none.
static func slot(on: CanvasItem, r: Rect2, hot := 0.0, chosen := false, digit := 0) -> void:
	var fill := Color("#ffd873") if chosen else Color("#3a2768").lerp(Color("#5d469b"), hot)
	Style.card(on, r, Color(fill, 0.93), 14, 4, Style.INK, 3)
	if digit > 0:
		Style.text(on, "body", r.position + Vector2(9, 25), str(digit), 20, Style.CREAM, -1, 6)


static func picture_of(me: Player, item: String) -> String:
	var it: Dictionary = Parts.ITEMS.get(item, {})
	var several: bool = not it.is_empty() and it.parts.size() > 1
	return Pack.icon(item, it.parts[me.builder.tilt % it.parts.size()] if several and me.builder else "")


## The thing in it. small: numbers fit for a slot, otherwise for a big card.
static func thing(on: CanvasItem, r: Rect2, me: Player, item: String, tint := Color.WHITE, zoom := 1.0) -> void:
	if item == "":
		return
	var k := r.size.x / 88.0
	var px := int(22 * minf(k, 1.25))
	var n := me.pack.count(item)
	var corner := r.end - Vector2(8, 9)
	if Weapons.is_gun(item):
		Style.picture_in(on, Pack.icon(item), r.grow(-8.0 * k), tint, 0.0, zoom)
		var g: Dictionary = me.arsenal.guns.get(item, {})
		if g.is_empty():
			return
		var dry: bool = g.clip <= 0 and g.spare == 0
		Style.text(on, "fat", corner, str(g.clip), px, Color(Style.CORAL if dry else Style.CREAM, tint.a), 1, 7)
		if g.level > 1:
			Style.text(on, "fat", Vector2(r.end.x - 8, r.position.y + 24), Weapons.LEVEL_NAMES[g.level].strip_edges(), int(px * 0.85), Color(Style.SUN, tint.a), 1, 6)
		return
	if Weapons.tooly(item):
		Style.picture_in(on, Pack.icon(item), Rect2(r.position + Vector2(8, 6) * k, r.size - Vector2(16, 24) * k), tint, 0.0, zoom)
		wear(on, Rect2(r.position.x + 12.0 * k, r.end.y - 17.0 * k, r.size.x - 24.0 * k, 7.0 * k), me.arsenal.edge(item))
		if n > 1:
			Style.text(on, "fat", corner - Vector2(0, 14.0 * k), "x%d" % n, int(px * 0.9), Color(Style.CREAM, tint.a), 1, 7)
		return
	var more := afford(me, item) if n == 0 else 0
	Style.picture_in(on, picture_of(me, item), r.grow(-9.0 * k), tint if n > 0 or more > 0 else tint * Color(0.55, 0.5, 0.7, 0.75), 0.0, zoom)
	if n > 0:
		Style.text(on, "fat", corner, str(n), px, Color(Style.CREAM, tint.a), 1, 7)
	elif more > 0:
		Style.text(on, "fat", corner, "+%d" % more, px, Color(Style.SKY, tint.a), 1, 7)
	else:
		Style.text(on, "fat", corner, "0", px, Color(Style.CORAL, tint.a), 1, 7)


## What is left of a tool.
static func wear(on: CanvasItem, r: Rect2, share: float) -> void:
	Style.pill(on, r.grow(3), Style.INK)
	var c := Style.CORAL.lerp(Style.SUN, smoothstep(0.1, 0.35, share)).lerp(Style.SLIME, smoothstep(0.35, 0.7, share))
	Style.pill(on, Rect2(r.position, Vector2(maxf(r.size.x * share, r.size.y), r.size.y)), c)


## "10 [wood]  5 [stone]" in small, red where something is missing. Shrinks to fit into "wide".
static func price(on: CanvasItem, mid: Vector2, me: Player, c: Dictionary, px := 20, wide := 0.0) -> void:
	var same := c.size() > 2
	for what: String in c:
		same = same and c[what] == c.values()[0]
	var total := 0.0
	var pic := px * 1.25
	for what: String in c:
		total += pic + (0.0 if same else Style.width("fat", str(c[what]), px) + 7.0)
	if same:
		total += Style.width("fat", str(c.values()[0]), px) + 2.0
	if wide > 0.0 and total > wide and px > 12:
		price(on, mid, me, c, px - 1, wide)
		return
	var x := mid.x - total * 0.5
	if same:
		x += Style.text(on, "fat", Vector2(x, mid.y), str(c.values()[0]), px, Style.CREAM if me.game.can_pay(me.id, c) else Style.CORAL, -1, 6) + 2.0
	for what: String in c:
		if not same:
			x += Style.text(on, "fat", Vector2(x, mid.y), str(c[what]), px, Style.CREAM if me.game.have(me.id, what) >= int(c[what]) else Style.CORAL, -1, 6)
		Style.picture(on, coin(what), Vector2(x + pic * 0.5, mid.y - px * 0.38), pic)
		x += pic + (0.0 if same else 7.0)


## Picture of points, wood, stone or metal.
static func coin(what: String) -> String:
	return "pk_coin" if what == "points" else what


# ------------------------------------------------------------------------------- trading
## Something that is up for a trade: its picture, how many, the level of a gun and how worn a tool is.
## state: see Game.condition
static func ware(on: CanvasItem, r: Rect2, what: String, n: int, state: Array, colour := Style.CREAM, tint := Color.WHITE, zoom := 1.0) -> void:
	var k := r.size.y / 88.0
	var tool := Weapons.tooly(what)
	var foot := Style.commas(n)
	if Weapons.is_gun(what):
		foot = Weapons.LEVEL_NAMES[state[0]].strip_edges() if not state.is_empty() else ""
		colour = Style.SUN
	elif tool and n < 2:
		foot = ""
	var low := 28.0 if foot != "" else 18.0 if tool else 7.0
	Style.picture_in(on, coin(what) if what in Game.GOODS else Pack.icon(what), Rect2(r.position + Vector2(8, 6) * k, r.size - Vector2(16, 6 + low) * k), tint, 0.0, zoom)
	var right := r.end.x - 12.0 * k
	if foot != "":
		var px := Style.fit("fat", foot, int(25 * k), r.size.x - 14.0 * k)
		if tool:
			right -= Style.text(on, "fat", Vector2(r.end.x - 8.0 * k, r.end.y - 9.0 * k), "x" + foot, px, Color(colour, tint.a), 1, 7) + 4.0 * k
		else:
			Style.text(on, "fat", Vector2(r.get_center().x, r.end.y - 9.0 * k), foot, px, Color(colour, tint.a), 0, 8)
	if tool:
		var from := r.position.x + 12.0 * k
		wear(on, Rect2(from, r.end.y - 18.0 * k, right - from, 7.0 * k), float(state[0]) / float(Weapons.TOOLS[what].uses) if not state.is_empty() else 1.0)


static func offer_size(game: Game, o: Dictionary) -> Vector2:
	return Vector2(470, (318.0 if maxi(o.give.size(), o.want.size()) <= 2 else 374.0) + (30.0 if not game.hitch(o.by, game.me.id, o.give, o.want).is_empty() else 0.0))


## An offer from a friend: what we would get on the left, what we would give on the right, and how long it stands.
## The lowest 60 pixels are left for the answers.
static func offer(on: CanvasItem, r: Rect2, game: Game, o: Dictionary) -> void:
	Style.card(on, r, Color("#4a3480"), 22, 6, Style.SUN, 6)
	var who: String = Net.look_of(o.by).get("name", "A friend")
	Style.text(on, "fat", Vector2(r.get_center().x, r.position.y + 46), "%s offers" % who, 30, Style.SUN, 0, 9)
	var h := game.hitch(o.by, game.me.id, o.give, o.want)
	var bottom := r.end.y - (86.0 if h.is_empty() else 116.0)
	for side in 2:
		var d: Dictionary = o.give if side == 0 else o.want
		var owner: int = o.by if side == 0 else game.me.id
		var area := Rect2(r.position.x + 24.0 + side * 222.0, r.position.y + 90, 200, bottom - r.position.y - 102.0)
		Style.text(on, "body", Vector2(area.get_center().x, area.position.y - 10), "You get" if side == 0 else "You give", 21, Style.SLIME if side == 0 else Style.CORAL, 0, 6)
		if d.is_empty():
			Style.text(on, "fat", area.get_center() + Vector2(0, 10), "Nothing", 30, Style.CREAM, 0, 9)
			continue
		var list := d.keys()
		if list.size() == 1:           # room for its name
			area.size.y -= 25.0
			var name_of := title_of(list[0], game.condition(owner, list[0], d[list[0]]))
			Style.text(on, "body", Vector2(area.get_center().x, area.end.y + 22), name_of, Style.fit("body", name_of, 21, 200.0), Style.CREAM, 0, 6)
		var cols := mini(list.size(), 2)
		var rows := ceili(list.size() / 2.0)
		var step := (area.size + Vector2(8, 8)) / Vector2(cols, rows)
		for i in list.size():
			var what: String = list[i]
			var q := Rect2(area.position + step * Vector2(i % 2, i / 2), step - Vector2(8, 8))
			Style.card(on, q, Color("#33215f"), 12, 3, Style.INK, 0)
			ware(on, q, what, d[what], game.condition(owner, what, d[what]), Style.CORAL if side == 1 and game.have(owner, what) < d[what] else Style.STUFF.get(what, Style.CREAM))
	if not h.is_empty():
		var s := game.hud.trade_words(h)
		Style.text(on, "body", Vector2(r.get_center().x, bottom + 24), s, Style.fit("body", s, 22, r.size.x - 40.0), Style.CORAL, 0, 7)
	Style.meter(on, Rect2(r.position.x + 30, r.end.y - 78, r.size.x - 60, 11), o.left / Game.OFFER_SECS, Style.SUN)


static func title_of(what: String, state := []) -> String:
	if Weapons.is_gun(what):
		return Weapons.title(what, state[0] if not state.is_empty() else 1)
	return what.capitalize() if what in Game.GOODS else Pack.title(what)
