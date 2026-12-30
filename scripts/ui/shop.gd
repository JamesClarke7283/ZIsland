# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Shop
extends SlotBoard
## The Brain-O-Matic: guns, snacks and gadgets, wood, stone and metal to buy and to sell, and a slot that makes
## the gun you put into it stronger.

const MOTTO := "Open all night. Especially at night."
const GUN := Vector2(176, 142)
const GOOD := Vector2(144, 132)
const GOODS := ["fruit", "max", "burger", "duck", "andy", "clock"]
const PICTURE := {"fruit": "w_grenade", "burger": "burger", "duck": "duck", "max": "pk_max", "andy": "andy", "clock": "clock"}

var pick := "smg"                 ## the gun the details are about
var bench := ""                   ## the gun in the upgrade slot


func _init() -> void:
	super()
	name = "Shop"


func open() -> void:
	super()
	bench = ""
	Sfx.ui("shop", -6.0)


func _lay_out() -> void:
	panel = Rect2(((size - Vector2(1500, 880)) * 0.5).round(), Vector2(1500, 880))
	var o := panel.position + Vector2(36, 104)
	add("close", Rect2(panel.end.x - 84, panel.position.y + 22, 56, 56))
	for i in Weapons.ORDER.size():
		add("gun", Rect2(o + Vector2((i % 5) * (GUN.x + 12.0), (i / 5) * (GUN.y + 12.0)), GUN), Weapons.ORDER[i])
	for i in GOODS.size():
		add("good", Rect2(o + Vector2(i * (GOOD.x + 12.8), 310), GOOD), GOODS[i])
	for i in Game.STUFF.size():
		var x := o.x + i * 313.5
		add("get", Rect2(x + 84, o.y + 506, 100, 54), Game.STUFF[i])
		add("sell", Rect2(x + 192, o.y + 506, 100, 54), Game.STUFF[i])
	var x := o.x + 960.0
	add("buy", Rect2(x + 20, o.y + 208, 428, 56))
	add("ammo", Rect2(x + 20, o.y + 208, 206, 56))
	add("lift", Rect2(x + 236, o.y + 208, 212, 56))
	add("bench", Rect2(x + 24, o.y + 344, 148, 148))
	add("upgrade", Rect2(x + 20, o.y + 506, 428, 60))
	add_row(Vector2(o.x, o.y + 630), 0)
	for n in 2:
		add("slot", Rect2(o.x + 1180 + n * 124.0, o.y + 618, 108, 108), "", Pack.HAND + n)


## Buy and ammo share a place, so only the one that makes sense is there.
func _there(c: Cell) -> bool:
	match c.kind:
		"buy": return not game.me.arsenal.has(pick)
		"ammo", "lift": return game.me.arsenal.has(pick)
	return true


func _click(c: Cell, shift: bool, again: bool) -> void:
	if again and not c.kind in ["get", "sell"]:
		return
	match c.kind:
		"close":
			close()
		"gun":
			if pick == c.id and not game.me.arsenal.has(c.id):
				ask("gun", c.id)
			pick = c.id
			Sfx.ui("tick", -10.0)
		"buy":
			ask("gun", pick)
		"ammo":
			ask("ammo", pick)
		"lift":
			put_in(pick)
		"bench":
			if bench != "":
				bench = ""
				Sfx.ui("swap", -10.0)
			else:
				_say_how()
		"upgrade":
			if bench == "":
				_say_how()
			else:
				ask("up", bench)
		"good":
			ask(c.id)
		"get":
			for i in 4 if shift else 1:
				ask(c.id)
		"sell":
			var n := int(Game.GOODIES[c.id].n) * (4 if shift else 1)
			if game.have(game.me.id, c.id) <= 0:
				Sfx.ui("nope", -8.0)
			else:
				game.ask_sell.rpc_id(1, c.id, n)


func _say_how() -> void:
	Sfx.ui("nope", -10.0)
	game.hud.toast("Drag a gun into the slot first")


func _take(c: Cell, slot: int) -> void:
	if c.kind != "bench" and c.kind != "upgrade":
		return
	var item := game.me.pack.slots[slot]
	if Weapons.is_gun(item):
		put_in(item)
	else:
		Sfx.ui("nope", -8.0)
		game.hud.toast("Only guns fit in there")


## Puts a gun into the upgrade slot. It stays ours all the time, so closing the shop can't lose it.
func put_in(id: String) -> void:
	if not game.me.arsenal.has(id):
		return
	bench = id
	pick = id
	cell("bench").jolt = 1.0
	Sfx.ui("reload_in", -6.0)


## Asks the host to sell us something.
func ask(what: String, id := "") -> void:
	var a := game.me.arsenal
	var lv := a.level(id)
	if not worth(what, id) or game.points(game.me.id) < cost(what, id):
		Sfx.ui("nope", -8.0)
		return
	game.ask_buy.rpc_id(1, what, id, lv)


func cost(what: String, id := "") -> int:
	return game.price(what, id, int((game.me.max_hp - 100.0) / 25.0) if what == "burger" else game.me.arsenal.level(id))


## Is there any use in buying this?
func worth(what: String, id := "") -> bool:
	var me := game.me
	var a := me.arsenal
	match what:
		"gun": return not a.has(id)
		"up": return a.has(id) and a.level(id) < Weapons.MAX_LEVEL
		"ammo": return a.has(id) and a.guns[id].spare >= 0 and a.guns[id].spare < Weapons.reserve_size(id, a.level(id))
		"fruit": return me.pack.count("grenade") < Parts.most("grenade")
		"burger": return me.max_hp < 200.0
		"duck": return me.ducks < 3
	return true


## Word from the host that we got it.
func bought(item: String, arg: String) -> void:
	for c in cells:
		if c.id == (arg if item in ["gun", "ammo"] else item) or item == "up" and c.kind == "bench":
			c.jolt = 1.0


# ------------------------------------------------------------------------------- painting
func _draw() -> void:
	if game == null or game.me == null:
		return
	var me := game.me
	var points := game.points(me.id)
	var left := _frame("Brain-O-Matic", Style.PINK) + 18.0
	_button(cell("close"), "X", Style.CORAL)
	var purse := _purse(panel.end.x - 104.0, panel.position.y + 66.0, left)
	if left + Style.width("body", MOTTO, 24) < purse:
		Style.text(self, "body", Vector2(left, panel.position.y + 68.0), MOTTO, 24, Color(Style.CREAM, 0.85), -1, 0)
	for c in cells:
		match c.kind:
			"gun":
				var lv := me.arsenal.level(c.id)
				_tile(c, "w_" + c.id, Weapons.DATA[c.id].title, "" if lv > 0 else Style.commas(Weapons.DATA[c.id].cost), "" if lv == 0 else "Yours" if lv == 1 else "Level %d" % lv, points >= int(Weapons.DATA[c.id].cost), lv > 0, c.id == pick)
			"good":
				var n := me.pack.count("grenade") if c.id == "fruit" else me.pack.count("clock") if c.id == "clock" else me.ducks if c.id == "duck" else 0
				_tile(c, PICTURE[c.id], Game.GOODIES[c.id].title, Style.commas(cost(c.id)), "" if worth(c.id) else "Full", worth(c.id) and points >= cost(c.id), false, false, n)
	_materials(points)
	_about(points)
	_bench(points)
	var row := cell("slot").rect
	Style.text(self, "fat", row.position + Vector2(2, -13), "Your hotbar", 24, Style.SUN, -1, 8)
	_paint_slots()
	_hand_labels()
	if over and over.kind == "good":
		_note(over.rect, Game.GOODIES[over.id].blurb)
	_paint_carried()


func _tile(c: Cell, pic: String, title: String, price: String, note: String, can: bool, have: bool, chosen: bool, n := 0) -> void:
	var up := 4.0 * c.hot
	var r := Rect2(c.rect.position - Vector2(0, up), c.rect.size).grow(4.0 * sin(c.jolt * PI))
	var fill := Color("#8a62d8") if chosen else Color("#4f3a86") if have else Color("#33215f")
	Style.card(self, r, fill.lightened(0.12 * c.hot), 16, 5 if chosen else 4, Style.SUN if chosen else Style.INK, 4 + int(up))
	Style.picture_in(self, pic, Rect2(r.position + Vector2(14, 32), r.size - Vector2(28, 66)), Color.WHITE if can or have else Color(0.62, 0.58, 0.75), 0.0, 1.0 + 0.08 * c.hot)
	var px := mini(21, int(21.0 * (r.size.x - 18.0) / maxf(Style.width("body", title, 21), 1.0)))
	Style.text(self, "body", Vector2(r.get_center().x, r.position.y + 25), title, px, Style.CREAM, 0, 7)
	Style.text(self, "fat", Vector2(r.get_center().x, r.end.y - 11), note if note != "" else price, 24, Style.SLIME if note != "" else Style.SUN if can else Style.CORAL, 0, 8)
	if n > 0:
		Style.text(self, "fat", Vector2(r.end.x - 9, r.position.y + 54), "x%d" % n, 22, Style.CREAM, 1, 7)
	_ring(c, r)


func _materials(points: int) -> void:
	for i in Game.STUFF.size():
		var what: String = Game.STUFF[i]
		var g: Dictionary = Game.GOODIES[what]
		var get_it := cell("get", what)
		var sell_it := cell("sell", what)
		var r := Rect2(get_it.rect.position - Vector2(84, 50), Vector2(301, 114))
		Style.card(self, r, Color("#33215f"), 16, 4, Style.INK, 4)
		Style.picture(self, what, r.position + Vector2(44, 46), 72)
		var own := Style.commas(game.have(game.me.id, what))
		Style.text(self, "fat", r.position + Vector2(44, 103), own, Style.fit("fat", own, 24, 72.0), Style.STUFF[what], 0, 8)
		var each: int = g.n
		Style.text(self, "body", Vector2(get_it.rect.get_center().x, r.position.y + 28), "Get %d" % each, 20, Style.CREAM, 0, 6)
		Style.text(self, "body", Vector2(sell_it.rect.get_center().x, r.position.y + 28), "Sell %d" % each, 20, Style.CREAM, 0, 6)
		_button(get_it, "-%d" % g.cost, Style.SUN, points >= int(g.cost) and worth(what), 26)
		_button(sell_it, "+%d" % g.sell, Style.SLIME, game.have(game.me.id, what) > 0, 26)


## The gun picked from the list.
func _about(points: int) -> void:
	var a := game.me.arsenal
	var d: Dictionary = Weapons.DATA[pick]
	var o := panel.position + Vector2(996, 104)
	Style.card(self, Rect2(o, Vector2(468, 280)), Color("#1c0f38"), 18, 4, Style.INK, 0)
	var lv := a.level(pick)
	Style.text(self, "fat", o + Vector2(22, 44), Weapons.title(pick, maxi(lv, 1)), 32, Style.SUN, -1, 9)
	Style.text(self, "body", o + Vector2(22, 74), d.blurb, 22, Color(Style.CREAM, 0.85), -1, 0)
	var per: float = float(d.damage) * float(d.get("pellets", 1)) * Weapons.damage_scale(maxi(lv, 1))
	var rows := [
		["Damage", clampf(log(per / 15.0) / log(80.0), 0.05, 1.0), Style.CORAL],
		["Speed", clampf(float(d.rate) / 22.0, 0.04, 1.0) if d.rate > 1.0 else 0.06, Style.SUN],
		["Reach", clampf(sqrt(float(d.range) / 260.0), 0.08, 1.0), Style.SKY],
	]
	for i in rows.size():
		var y := o.y + 106.0 + i * 32.0
		Style.text(self, "body", Vector2(o.x + 22, y + 8), rows[i][0], 23, Style.CREAM, -1, 0)
		Style.meter(self, Rect2(o.x + 128, y - 8, 314, 15), rows[i][1], rows[i][2])
	if lv == 0:
		_button(cell("buy"), "Buy for %s" % Style.commas(int(d.cost)), Style.SLIME, points >= int(d.cost), 28)
		return
	var g: Dictionary = a.guns[pick]
	var price := Weapons.ammo_cost(pick)
	_button(cell("ammo"), "Endless ammo" if g.spare < 0 else "Ammo full" if not worth("ammo", pick) else "Ammo %s" % Style.commas(price), Style.SUN, worth("ammo", pick) and points >= price, 24)
	_button(cell("lift"), "Into the slot", Style.SKY, bench != pick, 24)


## The slot that makes guns stronger.
func _bench(points: int) -> void:
	var a := game.me.arsenal
	var o := panel.position + Vector2(996, 398)
	Style.card(self, Rect2(o, Vector2(468, 286)), Color("#3b1450"), 18, 5, Style.PINK, 0)
	Style.text(self, "fat", o + Vector2(22, 38), "Upgrade a gun", 28, Style.PINK, -1, 8)
	var c := cell("bench")
	var r := c.rect.grow(5.0 * sin(c.jolt * PI))
	var wants := carry >= 0 and Weapons.is_gun(game.me.pack.slots[carry])
	var glow := 0.5 + 0.5 * sin(_t * 6.0)
	Style.card(self, r, Color("#1a0a2c").lerp(Style.PINK, 0.25 * c.hot + (0.3 * glow if wants else 0.0)), 18, 6, Style.PINK if wants or bench != "" else Color("#7a4a90"), 0)
	var x := o.x + 196.0
	if bench == "" or not a.has(bench):
		Style.text(self, "fat", r.get_center() + Vector2(0, 18), "+", 64, Color(Style.PINK, 0.55 + 0.4 * glow), 0, 12)
		Style.lines(self, Vector2(x, o.y + 88), "Drag a gun in here from your hotbar or your hands, or click it in the list and press Into the slot.", 254, 23, Color(Style.CREAM, 0.9))
		_button(cell("upgrade"), "Upgrade", Style.PINK, false, 30)
		_ring(c, r)
		return
	Style.picture_in(self, "w_" + bench, r.grow(-10.0), Color.WHITE, 0.03 * sin(_t * 3.0), 1.0 + 0.12 * c.jolt)
	_ring(c, r)
	var lv := a.level(bench)
	var top := lv >= Weapons.MAX_LEVEL
	var d: Dictionary = Weapons.DATA[bench]
	Style.text(self, "fat", Vector2(x, o.y + 82), "Level %d" % lv + ("" if top else "  >  %d" % (lv + 1)), 30, Style.SUN, -1, 9)
	var rows := [["Damage", roundi(float(d.damage) * Weapons.damage_scale(lv)), roundi(float(d.damage) * Weapons.damage_scale(lv + 1))],
		["Magazine", Weapons.mag_size(bench, lv), Weapons.mag_size(bench, lv + 1)]]
	if int(d.reserve) > 0:
		rows.append(["Spare", Weapons.reserve_size(bench, lv), Weapons.reserve_size(bench, lv + 1)])
	for i in rows.size():
		var y := o.y + 116.0 + i * 30.0
		Style.text(self, "body", Vector2(x, y), rows[i][0], 23, Style.CREAM, -1, 0)
		var w := Style.text(self, "body", Vector2(x + 116, y), str(rows[i][1]), 23, Style.CREAM, -1, 0)
		if not top and rows[i][2] != rows[i][1]:
			Style.text(self, "body", Vector2(x + 124 + w, y), "> %d" % rows[i][2], 23, Style.SLIME, -1, 0)
	var price := Weapons.upgrade_cost(bench, lv)
	_button(cell("upgrade"), "Top level!" if top else "Upgrade for %s" % Style.commas(price), Style.PINK, not top and points >= price, 30)


## A small speech bubble above a tile.
func _note(at: Rect2, s: String) -> void:
	var w := Style.width("body", s, 22) + 36.0
	var r := Rect2(clampf(at.get_center().x - w * 0.5, panel.position.x + 10.0, panel.end.x - w - 10.0), at.position.y - 50.0, w, 42)
	Style.card(self, r, Style.CREAM, 14, 4, Style.INK, 2)
	draw_string(Style.font(), r.position + Vector2(18, 29), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Style.INK)
