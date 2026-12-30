# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Bag
extends SlotBoard
## C: crafting. I: the backpack. Both show everything we carry: three rows of nine, the hotbar and the two hands.

const S := 88.0
const G := 8.0
const TILE := Vector2(88, 112)

var crafting := true
var _shown := ""                  ## the item the details are about
var _pops := {}                   ## item -> [how many were made, seconds ago]


func _init() -> void:
	super()
	name = "Bag"


func start(craft: bool) -> void:
	if visible and crafting == craft:
		close()
		return
	crafting = craft
	_shown = "plank_wood" if craft else game.me.pack.slots[Pack.HAND + game.me.arsenal.sel]
	Sfx.ui("click", -9.0, 1.1 if craft else 0.95)
	open()


## Word from the host that something was made.
func crafted(item: String, n: int) -> void:
	var had: Array = _pops.get(item, [0, 9.0])
	_pops[item] = [n + (int(had[0]) if had[1] < 0.6 else 0), 0.0]
	var c := cell("recipe", item)
	if c:
		c.jolt = 1.0


func _lay_out() -> void:
	var wide := 9.0 * S + 8.0 * G
	var side := 380.0
	var upper := 3.0 * TILE.y + 2.0 * G if crafting else 168.0
	var lower := 3.0 * S + 2.0 * G + 24.0 + S
	var w := wide + 40.0 + side + 72.0
	var h := 104.0 + upper + 58.0 + lower + 34.0
	panel = Rect2(((size - Vector2(w, h)) * 0.5).round(), Vector2(w, h))
	var o := panel.position + Vector2(36, 104)
	add("close", Rect2(panel.end.x - 84, panel.position.y + 22, 56, 56))
	add("tab", Rect2(panel.position.x + 34, panel.position.y + 22, 214, 60), "craft")
	add("tab", Rect2(panel.position.x + 260, panel.position.y + 22, 254, 60), "bag")
	if crafting:
		for r in Parts.RECIPES.size():
			for k in Parts.RECIPES[r].size():
				add("recipe", Rect2(o + Vector2(k * (S + G), r * (TILE.y + G)), TILE), Parts.RECIPES[r][k])
	var y := o.y + upper + 58.0
	for r in 3:
		add_row(Vector2(o.x, y + r * (S + G)), Parts.HOTBAR * (r + 1), S, G)
	add_row(Vector2(o.x, y + 3.0 * (S + G) - G + 24.0), 0, S, G)
	var hx := o.x + wide + 40.0
	for n in 2:
		add("slot", Rect2(hx + n * 198.0, y + 34.0, 182, 182), "", Pack.HAND + n)


func _click(c: Cell, shift: bool, again: bool) -> void:
	match c.kind:
		"close":
			close()
		"tab":
			if crafting != (c.id == "craft"):
				start(c.id == "craft")
		"recipe":
			_shown = c.id
			if not game.can_pay(game.me.id, Parts.cost(c.id)) or game.me.pack.count(c.id) >= Parts.most(c.id):
				if not again:
					Sfx.ui("nope", -9.0)
				return
			game.ask_craft.rpc_id(1, c.id, 5 if shift else 1)


func _process(dt: float) -> void:
	super(dt)
	for k: String in _pops:
		_pops[k][1] += dt
	if visible and over and game.me:
		var item := over.id if over.kind == "recipe" else game.me.pack.slots[over.i] if over.kind == "slot" else ""
		if item != "":
			_shown = item


func _draw() -> void:
	if game == null or game.me == null:
		return
	_frame("", Style.SUN)
	for c in cells:
		if c.kind == "tab":
			var on := (c.id == "craft") == crafting
			Style.card(self, c.rect, Style.SUN if on else Color("#4a3480").lightened(0.15 * c.hot), 15, 5, Style.INK, 2 if on else 5)
			Style.tokens(self, Vector2(c.rect.get_center().x, c.rect.get_center().y + 10), "[C] Craft" if c.id == "craft" else "[I] Inventory", 28)
			_ring(c, c.rect)
	_purse(panel.end.x - 104.0, panel.position.y + 66.0, cell("tab", "bag").rect.end.x + 20.0)
	_button(cell("close"), "X", Style.CORAL)
	var first := cell("slot")
	var o := panel.position + Vector2(36, 104)
	var wide := 9.0 * S + 8.0 * G
	if crafting:
		_recipes()
		_details(Rect2(o.x + wide + 40.0, o.y, 380, 3.0 * TILE.y + 2.0 * G))
	else:
		_details(Rect2(o.x, o.y, wide + 420.0, 168))
	Style.text(self, "fat", first.rect.position + Vector2(2, -14), "Backpack", 26, Style.SUN, -1, 8)
	_paint_slots()
	_hand_labels()
	_tips(first.rect.position.y + 252.0, o.x + wide + 40.0)
	_paint_carried()


func _recipes() -> void:
	var me := game.me
	for c in cells:
		if c.kind != "recipe":
			continue
		var cost := Parts.cost(c.id)
		var can := game.can_pay(me.id, cost)
		var r := c.rect.grow(4.0 * sin(c.jolt * PI))
		Style.card(self, r, Color("#33215f").lerp(Color("#5d469b"), maxf(c.hot, c.jolt * 0.6)) if can else Color("#241546"), 14, 4, Style.INK, 3)
		Style.picture_in(self, Pack.icon(c.id), Rect2(r.position + Vector2(8, 8), Vector2(r.size.x - 16, r.size.y - 42)), Color.WHITE if can else Color(0.62, 0.56, 0.78, 0.8), 0.0, 1.0 + 0.1 * c.hot)
		SlotArt.price(self, Vector2(r.get_center().x, r.end.y - 13), me, cost, 19, r.size.x - 14.0)
		var n := me.pack.count(c.id)
		if n > 0:
			Style.text(self, "fat", Vector2(r.end.x - 7, r.position.y + 24), str(n), 20, Style.SLIME, 1, 7)
		_ring(c, r)
	for c in cells:
		if c.kind == "recipe" and _pops.has(c.id) and _pops[c.id][1] < 0.8:
			var t: float = _pops[c.id][1]
			Style.text(self, "fat", c.rect.get_center() + Vector2(0, -20.0 - 50.0 * t), "+%d" % _pops[c.id][0], 40, Color(Style.SLIME, 1.0 - smoothstep(0.5, 0.8, t)), 0, 12)


## Everything worth knowing about one thing.
func _details(r: Rect2) -> void:
	Style.card(self, r, Color("#1c0f38"), 18, 4, Style.INK, 0)
	var me := game.me
	if _shown == "":
		Style.text(self, "body", r.get_center() + Vector2(0, 8), "Point at something to see what it does", 26, Color(Style.CREAM, 0.7), 0, 0)
		return
	var item := _shown
	var x := r.position.x + 24.0
	var tall := r.size.y > 240.0
	if tall:
		Style.picture_in(self, Pack.icon(item), Rect2(r.position + Vector2(20, 14), Vector2(r.size.x - 40, 118)))
	else:
		Style.picture_in(self, Pack.icon(item), Rect2(r.position + Vector2(18, 16), Vector2(190, r.size.y - 32)))
		x += 214.0
	var y := r.position.y + (172.0 if tall else 48.0)
	var level := me.arsenal.level(item)
	Style.text(self, "fat", Vector2(x, y), Weapons.title(item, level) if Weapons.is_gun(item) else Pack.title(item), 32, Style.SUN, -1, 9)
	var w := r.size.x - 48.0 if tall else 520.0
	y += 32.0
	y += Style.lines(self, Vector2(x, y), Pack.blurb(item), w, 23, Color(Style.CREAM, 0.88)) + 4.0
	var facts := facts_of(me, item)
	if tall:
		for f: String in facts:
			Style.text(self, "body", Vector2(x, y), f, 23, Style.SKY, -1, 0)
			y += 28.0
		var c := Parts.cost(item) if Pack.counted(item) else {}
		var k := 0
		for what: String in c:
			var have := game.have(me.id, what)
			var enough := have >= int(c[what])
			var at := Vector2(x + 14 + (k % 2) * 168.0, r.end.y - (66.0 if k / 2 == 0 and c.size() > 2 else 28.0))
			Style.picture(self, SlotArt.coin(what), at, 34)
			var s := "%s / %d" % [Style.commas(have), c[what]]
			Style.text(self, "body", at + Vector2(24, 9), s, Style.fit("body", s, 24, 126.0), Style.SLIME if enough else Style.CORAL, -1, 0)
			k += 1
	else:
		x = r.position.x + 800.0
		y = r.position.y + 48.0
		for f: String in facts:
			Style.text(self, "body", Vector2(x, y), f, 24, Style.SKY, -1, 0)
			y += 32.0


## Short facts for the details.
static func facts_of(me: Player, item: String) -> PackedStringArray:
	var out := PackedStringArray()
	if Weapons.is_gun(item):
		var d: Dictionary = Weapons.DATA[item]
		var g: Dictionary = me.arsenal.guns.get(item, {level = 1, clip = d.mag, spare = d.reserve})
		out.append("Level %d of %d" % [g.level, Weapons.MAX_LEVEL])
		out.append("Damage %d%s" % [roundi(float(d.damage) * Weapons.damage_scale(g.level)), "  x%d" % d.pellets if d.has("pellets") else ""])
		out.append("Loaded %d,  spare %s" % [g.clip, "endless" if g.spare < 0 else str(g.spare)])
	elif Weapons.tooly(item):
		var t: Dictionary = Weapons.TOOLS[item]
		out.append("Lasts %d blows" % t.uses)
		if me.pack.count(item) > 0:
			out.append("Yours has %d left" % int(round(me.arsenal.edge(item) * float(t.uses))))
	elif Pack.is_part(item):
		var it: Dictionary = Parts.ITEMS[item]
		if Parts.proof(it.parts[0], it.tier):
			out.append("Zombie-proof!")
		else:
			out.append("%s health" % Style.commas(int(Parts.hp(it.parts[0], it.tier))))
		if it.parts.size() > 1:
			out.append("Wall, ramp or ceiling")
	return out


func _tips(y: float, x: float) -> void:
	var list: Array[String]
	if crafting:
		list = ["[LMB] craft one, hold for more", "[Shift] + [LMB] craft five"]
	else:
		list = ["Drag things from slot to slot", "[RMB] send to hotbar or backpack"]
	list.append("[1-9] swap with the hotbar" if not Style.pad else "D-pad walks, A picks up")
	for s: String in list:
		Style.tokens(self, Vector2(x, y), s, 22, Color(Style.CREAM, 0.9), -1)
		y += 40.0
