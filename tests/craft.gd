# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends "res://tests/base.gd"
## Gathering, crafting, building, two hands, shopping. Everything goes through the same clicks a player makes.
##   test=craft do=solo,hands,chop,mine,wear,craft,bag,place,tower,pry,board,door,shop,clock,vendor,fruit

func hand(i: int) -> Arsenal.Hand: return me().arsenal.hands[i]
func has(item: String) -> int: return me().pack.count(item)
func own(what: String) -> int: return g().have(1, what)

func do_start() -> void:
	print("  hotbar ", me().pack.slots.slice(0, 9), "  hands ", me().pack.slots.slice(36))
	ok(hand(0).item == "pistol" and hand(1).item == "axe_wood", "starts with a pistol and an axe")
	ok(g().left > 595.0 and g().left <= 600.0, "the day is ten minutes long", g().left)
	ok(g().grid.pieces.is_empty(), "nothing is built yet")
	ok(me().global_position.distance_to(Vector3(0, 4, 90)) < 6.0, "starts in the middle of the clearing", me().global_position)

# --------------------------------------------------------------------------------- two hands
func do_hands() -> void:
	quiet(); await stand(0, 80, 0.0)
	var a := me().arsenal
	var clip: int = a.guns.pistol.clip
	ok(a.sel == 0, "left hand is the chosen one at first")
	await press("fire", 0.1)
	ok(a.guns.pistol.clip == clip - 1, "left click shoots", a.guns.pistol.clip)
	await press("fire2", 0.3)
	ok(a.sel == 1 and hand(1).due < 0.0 and me().rig.hands[1].swing_t < 0.0, "first right click only chooses that hand")
	await press("fire2", 0.05)
	ok(me().rig.hands[1].swing_t >= 0.0, "second right click swings the axe")
	await wait(0.7)
	clip = a.guns.pistol.clip
	await press("fire", 0.2)
	ok(a.sel == 0 and a.guns.pistol.clip == clip, "first left click only chooses the left hand again")
	await press("fire", 0.2)
	ok(a.guns.pistol.clip == clip - 1, "second left click shoots")
	# number keys swap with the chosen hand
	var third: String = me().pack.slots[2]
	await press("slot_3")
	ok(hand(0).item == third and me().pack.slots[2] == "pistol", "3 swaps the left hand with slot 3", [hand(0).item, me().pack.slots.slice(0, 5)])
	await press("fire2")
	await press("slot_3")
	ok(hand(1).item == "pistol" and me().pack.slots[2] == "axe_wood", "after a right click 3 swaps the right hand", me().pack.slots.slice(0, 5))
	# the button has to come up before a new thing works
	await press("fire"); await press("slot_1")
	print("  hands ", me().pack.slots.slice(36), " hotbar ", me().pack.slots.slice(0, 9))
	# the wheel
	var before: Array = me().pack.slots.duplicate()
	var seen := []
	for i in 8:
		await press("next_weapon", 0.05); seen.append(hand(a.sel).item)
	print("  wheel: ", seen)
	for i in 8: await press("prev_weapon", 0.05)
	ok(me().pack.slots == before, "wheel forth and back leaves everything where it was", me().pack.slots.slice(0, 9))
	me().arsenal.reset(); await wait(0.4)
	# two guns
	a.give("smg"); await grab("smg", 1)
	await press("fire2"); clip = a.guns.smg.clip
	await press("fire2", 0.2)
	ok(a.guns.smg.clip < clip and a.both_guns(), "two guns, one in each hand", [a.guns.smg.clip, clip])
	# aiming with an empty right hand
	me().pack.swap(Pack.HAND + 1, me().pack.free_slot()); await wait(0.2)
	ok(hand(1).item == "", "right hand is empty", hand(1).item)
	me().bot = {"idle": true, "fire2": true, "fire2!": true}
	await wait(0.5)
	ok(me().aiming and a.gun == "pistol", "holding the right button aims")
	clip = a.guns.pistol.clip
	me().bot["fire!"] = true; await wait(0.15)
	ok(a.guns.pistol.clip == clip - 1, "while aiming the first click fires", [a.guns.pistol.clip, clip])
	me().bot = {idle = true}; await wait(0.2)
	ok(not me().aiming, "letting go stops aiming")
	me().arsenal.reset(); await wait(0.4)

# --------------------------------------------------------------------------------- gathering
## Walks up to the nearest tree, boulder or ore of a kind.
func go_to(kind: int, small := false) -> int:
	var w := g().wilds
	var best := -1
	var low := INF
	for i in w.size():
		if w.kind_of(i) != kind or w.gone.has(i): continue
		if small and w._full[i] > 9.0: continue
		var d := w.foot(i).distance_to(Vector3(0, 4, 88))
		if d < low: low = d; best = i
	var p := w.foot(best)
	var out_ := Vector3(0, 0, 88) - p; out_.y = 0.0
	await face(p, w.girth(best) + 0.9, p + out_)
	me().put(ground(me().global_position.x, me().global_position.z) + Vector3(0, 0.05, 0))
	await wait(0.3)
	return best

func fell(i: int, hand_: int, most := 60) -> int:
	var n := 0
	while not g().wilds.gone.has(i) and n < most:
		await click(hand_, 0.0)
		n += 1
		await wait(0.55)
	return n

func do_chop() -> void:
	quiet()
	var w := g().wilds
	print("  %d trees, boulders and ores" % w.size())
	var i := await go_to(Wilds.TREE)
	ok(me().quarry == i, "tree in front of us", [me().quarry, i, w.title(i), w._full[i]])
	var had := own("wood")
	await shot("chop0")
	await click(1, 0.24); await shot("chop1")
	await wait(0.4)
	ok(own("wood") > had and w.share(i) < 1.0, "a blow with the axe gives wood", [own("wood") - had, w.share(i)])
	var n := await fell(i, 1)
	ok(w.gone.has(i), "tree came down after %d blows" % (n + 1), "wood +%d" % (own("wood") - had))
	await wait(0.5); await shot("chop2"); await wait(1.0); await shot("chop3")
	# it does not block the way any more, and it grows back
	var p := w.foot(i)
	var side := Vector3(1, 0, 0)            # a fence runs past some of them
	me().put(p + side * 1.6 + Vector3(0, 0.1, 0)); me().yaw = PI * 0.5; me().bot = {move = Vector2(0, 1)}
	for k in 45: await get_tree().physics_frame          # counted, so that a slow computer walks just as far
	me().bot = {idle = true}
	ok(me().global_position.x < p.x - 0.4, "we can walk where it stood", me().global_position - p)
	w.gone[i] = 0.5
	await wait(2.0)
	ok(w.gone.has(i), "it does not grow back on our toes")
	me().put(ground(p.x + 9.0, p.z + 6.0)); w.gone[i] = 0.5
	await wait(3.4)
	ok(not w.gone.has(i) and w.share(i) == 1.0, "it has grown back")
	# with bare hands
	i = await go_to(Wilds.TREE, true)
	me().pack.swap(Pack.HAND + 1, me().pack.free_slot()); await wait(0.4)
	me().pack.swap(Pack.HAND, me().pack.free_slot()); await wait(0.4)
	had = own("wood")
	await click(0, 0.18); await shot("chop_fist"); await wait(0.4)
	ok(own("wood") > had, "a punch gives wood too", own("wood") - had)
	n = await fell(i, 0)
	ok(w.gone.has(i), "bare hands took %d punches" % (n + 1), "wood +%d" % (own("wood") - had))
	me().arsenal.reset(); await wait(0.4)

func do_mine() -> void:
	quiet()
	var w := g().wilds
	for kind: int in [Wilds.ROCK, Wilds.ORE]:
		var i := await go_to(kind)
		var what: String = Wilds.GIVES[kind]
		ok(me().quarry == i, w.title(i) + " in front of us", [me().quarry, i, w._full[i], w.girth(i)])
		await grab("axe_wood", 1, 1)
		var had := own(what)
		await click(1, 0.5)
		ok(own(what) == had and w.share(i) == 1.0, "an axe does nothing to it")
		await grab("pickaxe_wood", 1, 1)
		await click(1, 0.24); await shot("mine_" + what); await wait(0.3)
		ok(own(what) > had, "a pickaxe gives " + what, own(what) - had)
		var free0 := g().grid.nav.paths.duplicate()
		var n := await fell(i, 1)
		ok(w.gone.has(i), "gone after %d blows" % (n + 1), "%s +%d" % [what, own(what) - had])
		var opened := 0
		for c in free0.size():
			if g().grid.nav.paths[c] != free0[c]: opened += 1
		ok(opened > 0, "the horde may cross there now", "%d cells" % opened)
		await wait(0.3); await shot("mined_" + what)
		me().put(ground(0, 88)); w.gone[i] = 0.5
		await wait(3.0)
		ok(not w.gone.has(i) and g().grid.nav.paths == free0, "it is back and blocks the way again")

func do_wear() -> void:
	quiet()
	var a := me().arsenal
	var i := await go_to(Wilds.TREE)
	await grab("axe_wood", 1, 2)
	a.wear["axe_wood"] = [2]
	await click(1, 0.6)
	ok(a.wear["axe_wood"] == [1], "every blow wears the axe down", a.wear)
	await click(1, 0.7)
	ok(has("axe_wood") == 1 and hand(1).item == "axe_wood" and a.edge("axe_wood") == 1.0, "it broke, the spare one takes over", [has("axe_wood"), a.wear])
	a.wear["axe_wood"] = [1]
	await wait(0.5); await click(1, 0.7)
	ok(has("axe_wood") == 0 and hand(1).item == "", "the last one broke, the hand is empty", me().pack.slots.slice(36))
	me().arsenal.reset(); await wait(0.3)

# --------------------------------------------------------------------------------- crafting
func do_craft() -> void:
	quiet(); await stand(0, 80, 0.0)
	rich(5000, 0)
	g().ask_craft("axe_stone", 1); await wait(0.1)
	ok(has("axe_stone") == 0, "nothing without materials")
	rich(5000, 900)
	for row: Array in Parts.RECIPES:
		for item: String in row:
			var c := Parts.cost(item)
			var had := has(item)
			var stuff := {}
			for w: String in c: stuff[w] = own(w)
			g().ask_craft(item, 1); await wait(0.06)
			var fine := has(item) == had + 1
			for w: String in c: fine = fine and own(w) == stuff[w] - int(c[w])
			ok(fine, "craft " + item, c)
	print("  hotbar ", me().pack.slots.slice(0, 9), " backpack ", me().pack.slots.slice(9, 36).filter(func(s: String) -> bool: return s != "").size(), " things")
	rich(5000, 0); g().stats[1].wood = 25
	g().ask_craft("plank_wood", 5); await wait(0.1)
	ok(own("wood") == 5, "five at once stop when the wood is gone", own("wood"))

## The backpack and the crafting page, with the mouse.
func do_bag() -> void:
	quiet(); rich(3000, 200)
	await stand(0, 80, 0.0)
	for id: String in ["smg", "shotgun", "zapper"]: me().arsenal.give(id)
	for item: String in ["door_stone", "window_wood", "roof_metal", "turret", "spikes", "clock", "axe_metal"]: g().give_item(1, item, 2)
	await wait(0.2)
	g().hud.bag.start(false)
	await wait(0.5)
	var b: Bag = g().hud.bag
	ok(b.visible, "I opens the backpack")
	await shot("bag_i")
	var from := -1
	for i in range(9, 36):
		if me().pack.slots[i] != "": from = i; break
	var thing: String = me().pack.slots[from]
	var there: String = me().pack.slots[Pack.HAND]
	await drag(b, slot_mid(b, from), slot_mid(b, Pack.HAND))
	ok(me().pack.slots[Pack.HAND] == thing and me().pack.slots[from] == there, "dragging swaps the hand with a backpack slot", [thing, there])
	b.close(); await wait(0.3)
	g().hud.bag.start(true); await wait(0.5)
	b = g().hud.bag
	await shot("bag_c")
	var had := has("plank_metal")
	var c := b.cell("recipe", "plank_metal")
	ok(c != null, "the metal plate is on the list")
	if c:
		await tap(b, c.rect.get_center()); await wait(0.1)
		await tap(b, c.rect.get_center()); await wait(0.2)
		ok(has("plank_metal") > had, "clicking a recipe crafts it", has("plank_metal") - had)
	await shot("bag_c2")
	b.close(); await wait(0.3)
	ok(not g().hud.busy(), "closed again")

func slot_mid(b: SlotBoard, i: int) -> Vector2:
	for c in b.cells:
		if c.kind == "slot" and c.i == i: return c.rect.get_center()
	return Vector2.ZERO

func tap(on: Control, at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down: bool in [true, false]:
		var m := InputEventMouseMotion.new(); m.position = at; on._gui_input(m)
		var e := InputEventMouseButton.new(); e.button_index = button; e.pressed = down; e.position = at
		on._gui_input(e); await get_tree().process_frame

func drag(on: Control, from: Vector2, to: Vector2) -> void:
	var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = true; e.position = from
	on._gui_input(e); await get_tree().process_frame
	for i in 6:
		var m := InputEventMouseMotion.new(); m.position = from.lerp(to, (i + 1) / 6.0); m.button_mask = MOUSE_BUTTON_MASK_LEFT
		on._gui_input(m); await get_tree().process_frame
	if on is SlotBoard: await shot("drag")
	e = InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = false; e.position = to
	on._gui_input(e); await get_tree().process_frame

# --------------------------------------------------------------------------------- building
## Looks at a place and clicks. Returns the new part.
func build_at(p: Vector3, hand_ := 0) -> Piece:
	var n := grid().next_id
	await aim(p); await wait(0.12)
	await click(hand_, 0.25)
	return grid().piece_at(n)

func do_place() -> void:
	quiet(); rich(0, 900)
	grid().clear()
	await stand(0, 90, 0.0)
	var b := me().builder
	await grab("plank_wood", 0, 8)
	await wait(0.2)
	ok(b.on and b.part == "wall", "a plank in the hand shows where it would go", [b.part, b.why, b.slot])
	await shot("place1")
	var had := has("plank_wood")
	var p := await build_at(Vector3(0.5, 4.0, 87.1))
	ok(p != null and p.kind == "wall" and p.turn == 0 and p.position.is_equal_approx(Vector3(1.5, 4, 87)), "a click builds a wall", [p.kind if p else "", p.position if p else ""])
	ok(has("plank_wood") == had - 1, "one plank less", has("plank_wood"))
	await stand(3.4, 90, 0.0)
	p = await build_at(Vector3(4.2, 4.0, 87.3))
	ok(p != null and p.kind == "wall" and p.position.is_equal_approx(Vector3(4.5, 4, 87)), "the next one snaps beside it", p.position if p else b.why)
	p = await build_at(Vector3(4.2, 6.8, 87.1))
	ok(p != null and p.kind == "wall" and p.position.is_equal_approx(Vector3(4.5, 7, 87)), "aimed at its top another one goes on top", p.position if p else b.why)
	await press("reload", 0.15)
	ok(b.part == "stairs", "R tilts it into a ramp", b.part)
	await shot("place2")
	await press("reload", 0.15)
	ok(b.part == "floor", "R again lays it flat", b.part)
	await stand(0.6, 90.6, 0.0)
	p = await build_at(Vector3(1.0, 6.9, 87.12))
	ok(p != null and p.kind == "floor" and p.position.is_equal_approx(Vector3(1.5, 7.0 + BuildGrid.LIFT, 88.5)), "flat it becomes a ceiling on top of the wall, on our side", [p.position if p else b.why])
	await shot("place3")
	await press("reload", 0.15)
	var t0 := b.turn
	await press("turn", 0.15)
	ok(b.part == "wall" and b.turn == (t0 + 1) % 4, "Q turns it", [t0, b.turn])
	await shot("place4")
	await aim(Vector3(0.1, 4.0, 88.2)); await wait(0.12)
	print("  yaw %.2f turn %d spin %d spot %s why %s" % [me().yaw, b.turn, b.spin, b._spot, b.why])
	p = await build_at(Vector3(0.1, 4.0, 88.2))
	ok(p != null and p.type == BuildGrid.EDGE_Z and p.position.is_equal_approx(Vector3(0, 4, 88.5)), "a wall at a right angle", p.position if p else b.why)
	await press("turn", 0.05); await press("turn", 0.05); await press("turn", 0.15)
	# building on when they have run out: made on the spot from the wood we carry
	g().items[1]["plank_wood"] = 0; g()._items.rpc(1, g().items[1]); await wait(0.1)
	var wood := own("wood")
	await stand(-3.4, 90, 0.0)
	p = await build_at(Vector3(-4.2, 4.0, 87.2))
	ok(p != null and own("wood") == wood - 10, "out of planks: the next one is made from ten wood", own("wood") - wood)
	g().stats[1].wood = 3; g()._dirty = true; await wait(0.1)
	var before := grid().pieces.size()
	await stand(-6.4, 90, 0.0)
	await build_at(Vector3(-7.2, 4.0, 87.2))
	ok(grid().pieces.size() == before, "without wood nothing happens", b.why)
	await wait(0.2); await shot("place5")
	# a tougher slab replaces a plank
	rich(0, 900)
	await grab("plank_stone", 0, 3)
	await stand(-3.4, 90, 0.0)
	var w := grid().slots[BuildGrid.key(BuildGrid.EDGE_X, 0, floori((-4.5 - BuildGrid.ORIGIN) / 3.0), roundi((87.0 - BuildGrid.ORIGIN) / 3.0))] as Piece
	await aim(w.centre()); await wait(0.15)
	ok(b.better == w, "a slab over a plank offers to replace it", b.why)
	await click(0, 0.3)
	ok(w.tier == 1 and w.hp == Parts.hp("wall", 1), "now it is stone", w.tier)
	# held down while looking along: one after the other
	grid().clear(); await wait(0.2)
	await stand(0.0, 90, 0.0)
	await grab("plank_wood", 0, 30)
	if me().arsenal.sel != 0: await press("fire")
	me().pitch = -0.42
	me().bot = {"idle": true, "fire": true, "fire!": true}
	for i in 40:
		me().yaw = 0.7 - i * 0.035; await wait(0.04)
	me().bot = {idle = true}
	print("  held down while turning: %d walls" % grid().pieces.size())
	ok(grid().pieces.size() >= 3, "holding the button builds a row", grid().pieces.size())
	await shot("place6")
	grid().clear(); await wait(0.2)

## Up and up: a tower with ramps inside, climbed on foot, then its feet are cut off.
func do_tower() -> void:
	quiet(); rich(0, 900)
	var t0 := Time.get_ticks_usec()
	var tall := int(args.get("tall", "20"))
	await stand(0, 82, 0.0)
	var b0 := BuildGrid
	var a := floori((0.5 - b0.ORIGIN) / 3.0)
	var b := floori((73.0 - b0.ORIGIN) / 3.0)
	var refused := 0
	for k in tall:
		var q := b0.ground_notch("wall", b0.EDGE_X, a, b, 0) + k * b0.STOREY
		me().put(b0.place_of(b0.key(b0.FLAT, q, a, b), 0).origin + Vector3(5, 0, 5))
		g().give_item(1, "plank_wood", 5)
		for s: Array in [["wall", b0.EDGE_X, a, b, 0], ["wall", b0.EDGE_X, a, b + 1, 2], ["wall", b0.EDGE_Z, a, b, 1], ["wall", b0.EDGE_Z, a + 1, b, 3], ["floor", b0.FLAT, a + 1, b, 0]]:
			var n := grid().pieces.size()
			var up := b0.STOREY if s[0] == "floor" else 0
			grid().ask_place(s[0], 0, b0.key(s[1], q + up, s[2], s[3]), s[4])
			if grid().pieces.size() == n: refused += 1
	await wait(0.2)
	var top := 0.0
	for p: Piece in grid().pieces.values(): top = maxf(top, p.position.y)
	ok(refused == 0 and grid().pieces.size() == tall * 5, "%d storeys, %d parts, %.0f m high" % [tall, grid().pieces.size(), top], "refused %d, %.0f ms" % [refused, (Time.get_ticks_usec() - t0) / 1000.0])
	me().put(ground(-9, 82)); me().yaw = -0.6; me().pitch = 0.45; await wait(0.4); await shot("tower")
	# take the feet away
	t0 = Time.get_ticks_usec()
	for p: Piece in grid().pieces.values().duplicate():
		if p.grounded: grid().damage(p, 1.0e6)
	await get_tree().process_frame; await get_tree().process_frame
	print("  finding what falls took %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	await wait(1.0); await shot("tower_fall"); await wait(2.4)
	ok(grid().pieces.is_empty(), "without feet it all comes down", grid().pieces.size())
	grid().clear()

## Walks up a ramp through the hole in the ceiling, on real legs.
func do_ramp() -> void:
	quiet()
	grid().clear()
	put("stairs", 0, 0.5, 82.5, 0)
	put("stairs", 1, 0.5, 79.5, 0, BuildGrid.STOREY)
	put("floor", 2, 0.5, 76.5, 0, BuildGrid.STOREY * 2)
	await stand(0.5, 86.0, 0.0)
	me().bot = {move = Vector2(0, 1)}
	for i in 60:
		await wait(0.1)
		if me().global_position.z < 77.0: break
	me().bot = {idle = true}
	ok(me().global_position.y > 9.7, "walked up two ramps onto the ceiling", me().global_position)
	await wait(0.2); await shot("ramp")
	me().yaw = PI; me().bot = {move = Vector2(0, 1)}
	for i in 60:
		await wait(0.1)
		if me().global_position.z > 85.0: break
	me().bot = {idle = true}
	ok(me().global_position.y < 4.1, "and down again", me().global_position)
	grid().clear(); await wait(0.1)

## Parts knocked loose with the pickaxe go back into the bag.
func do_pry() -> void:
	quiet(); rich(0, 100)
	for kind: Array in [["wall", 0, 86.0], ["wall", 2, 86.0], ["spikes", 0, 87.5], ["door", 1, 86.0]]:
		grid().clear()
		var p := put(kind[0], kind[1], 0.5, kind[2] - 3.0)
		var item := Parts.item_of(p.kind, p.tier)
		await stand(p.position.x, p.position.z + 1.6, 0.0)
		await grab("pickaxe_wood", 1, 1)
		if me().arsenal.sel != 1: await press("fire2")
		await aim(p.centre() if kind[0] != "spikes" else p.position + Vector3(0, 0.1, 0)); await wait(0.15)
		ok(me().loose == p, "pickaxe is about the %s" % p.title(), me().loose)
		var had := has(item)
		var n := 0
		var id := p.id
		while grid().pieces.has(id) and n < 12:
			await click(1, 0.55); n += 1
			if n == 2: await shot("pry")
		ok(has(item) == had + 1, "%s came loose after %d blows and is back in the bag" % [item, n], n)
	grid().clear()
	# far too weak to be worth keeping
	var p := put("wall", 0, 0.5, 84.0); p.hp = 100.0
	await stand(p.position.x, p.position.z + 1.6, 0.0); await aim(p.centre()); await wait(0.15)
	var wood := own("wood"); var had := has("plank_wood")
	var weak := p.id
	for i in 5:
		if grid().pieces.has(weak): await click(1, 0.55)
	ok(has("plank_wood") == had and own("wood") == wood + 5, "a battered one only gives half its wood", own("wood") - wood)
	grid().clear()

func do_board() -> void:
	quiet(); rich(0, 20)
	grid().clear()
	var w := put("window", 0, 0.5, 84.0)
	await stand(w.position.x, w.position.z + 1.3, 0.0)
	print("  focus: ", me().focus.get("text", "nothing"))
	ok(me().focus.get("piece") == w, "window in reach")
	var pts := g().points(1); var wood := own("wood")
	await hold_e(0.8)
	ok(w.planks == 1 and own("wood") == wood - 2 and g().points(1) == pts + Parts.PLANK_POINTS, "one board: 2 wood, %d points" % (g().points(1) - pts), own("wood"))
	await hold_e(2.6)
	ok(w.planks == 5, "boarded up", w.planks)
	await wait(0.2); await shot("board")
	g().stats[1].wood = 0; grid().damage(w, 200.0); await wait(0.1)
	ok(w.planks == 4, "zombies tear them off one by one", w.planks)
	await hold_e(0.8)
	ok(w.planks == 4, "no wood, no board")
	grid().clear()

func do_door() -> void:
	quiet(); rich(0, 100)
	grid().clear()
	var d := put("door", 0, 0.5, 84.0)
	await stand(d.position.x, d.position.z + 1.3, 0.0)
	print("  focus: ", me().focus.get("text", "nothing"))
	for want: bool in [true, false]:
		me().bot = {"idle": true, "interact": true, "interact!": true}; await wait(0.08); me().bot = {"idle": true}
		await wait(0.6)
		ok(d.open == want, "door is %s" % ("open" if want else "shut"))
	ok(d.max_hp == 2600.0, "doors are tough", d.max_hp)
	grid().damage(d, 800.0); await wait(0.1)
	await hold_e(0.7)
	print("  after a hammer blow: planks %d hp %.0f" % [d.planks, d.hp])
	var id := d.id
	for i in 8:
		if grid().pieces.has(id): grid().damage(grid().pieces[id], 1.0e6)
	await wait(0.3)
	ok(grid().pieces.is_empty() and grid().ruins.size() == 1, "smashed, and remembered", grid().ruins)
	print("  focus: ", me().focus.get("text", "nothing"))
	await shot("ruin")
	var wood := own("wood"); var had := has("door_wood")
	await hold_e(1.0)
	ok(grid().pieces.size() == 1 and grid().ruins.is_empty(), "rebuilt by holding E", "doors %d -> %d, wood %d -> %d" % [had, has("door_wood"), wood, own("wood")])
	grid().clear()

# --------------------------------------------------------------------------------- the shop
func do_shop() -> void:
	quiet(); rich(50000, 100)
	var v: Array = Island.data.marks.vending[0]
	print("  vending ", v)
	await stand(v[0] + sin(deg_to_rad(v[3])) * -1.6, v[2] + cos(deg_to_rad(v[3])) * -1.6, deg_to_rad(v[3]) + PI)
	print("  focus: ", me().focus.get("text", "nothing"))
	ok(me().focus.get("what") == "shop", "the Brain-O-Matic by the gate")
	await press("interact", 0.5)
	var s: Shop = g().hud.shop
	ok(s != null and s.visible, "E opens it")
	await shot("shop1")
	var pts := g().points(1)
	await tap(s, s.cell("gun", "shotgun").rect.get_center()); await wait(0.1)
	await tap(s, s.cell("buy").rect.get_center()); await wait(0.3)
	ok(me().arsenal.has("shotgun"), "bought a shotgun", pts - g().points(1))
	var at := me().pack.slots.find("shotgun")
	await drag(s, slot_mid(s, at), s.cell("bench").rect.get_center())
	ok(s.bench == "shotgun", "dragged into the upgrade slot", s.bench)
	await shot("shop2")
	await tap(s, s.cell("upgrade").rect.get_center()); await wait(0.3)
	await tap(s, s.cell("upgrade").rect.get_center()); await wait(0.3)
	ok(me().arsenal.level("shotgun") == 3, "two upgrades later it is level 3", me().arsenal.level("shotgun"))
	for what: String in ["wood", "stone", "metal"]:
		pts = g().points(1); var had := own(what)
		await tap(s, s.cell("get", what).rect.get_center()); await wait(0.15)
		var good: Dictionary = Game.GOODIES[what]
		ok(own(what) == had + int(good.n) and g().points(1) == pts - int(good.cost), "bought %d %s for %d" % [own(what) - had, what, pts - g().points(1)])
		pts = g().points(1); had = own(what)
		await tap(s, s.cell("sell", what).rect.get_center()); await wait(0.15)
		ok(own(what) == had - int(good.n) and g().points(1) == pts + int(good.sell), "sold %d %s for %d" % [had - own(what), what, g().points(1) - pts])
	g().stats[1].stone = 20; g()._dirty = true; await wait(0.1); pts = g().points(1)
	await tap(s, s.cell("sell", "stone").rect.get_center()); await wait(0.15)
	ok(own("stone") == 0 and g().points(1) == pts + 50, "selling the last 20 stone pays for 20", g().points(1) - pts)
	var fruit := has("grenade")
	for x: String in ["fruit", "burger", "duck", "max", "andy", "clock"]:
		await tap(s, s.cell("good", x).rect.get_center()); await wait(0.15)
	ok(has("grenade") > fruit and has("clock") == 1 and me().max_hp == 125.0 and me().ducks == 1, "snacks and gadgets", [has("grenade"), has("clock"), me().max_hp, me().ducks])
	await shot("shop3")
	g().stats[1].points = 10; g()._dirty = true; await wait(0.1)
	await tap(s, s.cell("upgrade").rect.get_center()); await wait(0.2)
	ok(me().arsenal.level("shotgun") == 3, "no points, no upgrade")
	s.close(); await wait(0.3)
	ok(not g().hud.busy(), "closed")

func do_clock() -> void:
	quiet(); await stand(0, 80, 0.0)
	await grab("clock", 1, 2)
	g().left = 40.0
	await wait(0.2); await shot("clock")
	await click(1, 0.3)
	ok(g().left > 335.0 and has("clock") == 1, "a Snooze Button adds five minutes", g().left)
	await wait(0.3); await click(1, 0.3)
	ok(g().left > 630.0 and has("clock") == 0 and hand(1).item == "", "and another one, now it is used up", g().left)
	await shot("clock2")
	g().left = 600.0
	me().arsenal.reset(); await wait(0.3)

## A Brain-O-Matic of our own.
func do_vendor() -> void:
	quiet(); rich(3000, 100)
	grid().clear()
	g().ask_craft("vendor", 1); await wait(0.1)
	ok(has("vendor") == 1 and own("wood") == 60 and own("stone") == 60 and own("metal") == 60, "crafted from 40 wood, 40 stone and 40 metal")
	await stand(0, 90, 0.0)
	await grab("vendor", 0, 1)
	var p := await build_at(Vector3(0.4, 4.05, 87.4))
	ok(p != null and p.kind == "vendor", "set down with a click", p.position if p else me().builder.why)
	if p == null: return
	await wait(0.3); await shot("vendor")
	print("  it faces ", -p.global_basis.z, " we stand at ", me().global_position - p.position)
	await stand(p.position.x, p.position.z + 1.5, 0.0)
	print("  focus: ", me().focus.get("text", "nothing"))
	ok(me().focus.get("what") == "shop", "E would open it")
	await press("interact", 0.4)
	ok(g().hud.shop and g().hud.shop.visible, "it sells things")
	g().hud.shop.close(); await wait(0.3)
	await grab("pickaxe_stone", 1, 1)
	if me().arsenal.sel != 1: await press("fire2")
	await aim(p.centre()); await wait(0.15)
	var n := 0
	var id := p.id
	while grid().pieces.has(id) and n < 12: await click(1, 0.55); n += 1
	ok(has("vendor") == 1, "the pickaxe knocks it loose after %d blows" % n, has("vendor"))
	me().arsenal.reset(); await wait(0.2)

## Choosing the other hand moves the camera over the other shoulder. What we point at has to stay under the crosshair.
func do_shoulder() -> void:
	quiet(); grid().clear()
	await stand(0, 88, 0.0)
	await grab("pickaxe_stone", 0, 1); await grab("axe_stone", 1, 1)
	for spot: Vector3 in [Vector3(0.3, 5.2, 85.2), Vector3(-1.5, 5.0, 81.0), Vector3(4.0, 5.5, 72.0)]:
		var post := StaticBody3D.new()
		var c := CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.3
		c.shape = ball
		post.add_child(c)
		g().add_child(post)
		post.position = spot
		if me().arsenal.sel != 0: await press("fire", 0.6)
		await wait(0.5)
		await aim(spot); await wait(0.1)
		var worst := 0.0
		for turn: String in ["fire2", "fire", "fire2"]:
			me().bot[turn + "!"] = true
			for i in 45:
				await wait(0.016)
				var d := -me().cam.global_basis.z
				var o := spot - me().cam.global_position
				worst = maxf(worst, (o - d * o.dot(d)).length())
		ok(worst < 0.3, "crosshair stays on something %.0f m away" % spot.distance_to(me().global_position), "%.2f m off at worst, camera at side %.2f" % [worst, me()._side])
		post.queue_free()
	me().arsenal.reset(); await wait(0.2)

## More than 999 of everything, and every number still inside its frame.
func do_rich() -> void:
	quiet()
	g().stats[1].stone = 990; g().give(1, "stone", 50)
	ok(own("stone") == 1040, "a pile grows past 999", own("stone"))
	rich(500, 0); g().stats[1].metal = 5000; g().stats[1].stone = 1040
	g().ask_buy("stone", "", 0); await wait(0.1)
	ok(own("stone") == 1090 and g().stats[1].points == 250, "the machine still sells stone to somebody with 1,040", own("stone"))
	g().ask_sell("metal", 3000); await wait(0.1)
	ok(own("metal") == 2000 and g().stats[1].points == 250 + 24000, "3,000 metal sold in one go", g().stats[1].points)
	for n: int in [7, 999, 1000, 12345, 123456, 1234567]:
		var s := Style.commas(n)
		var px := Style.fit("fat", s, 38, 84.0)
		ok(Style.width("fat", s, px) <= 84.0 and px >= 13, "%s fits next to its picture" % s, "%d px high, %.0f wide" % [px, Style.width("fat", s, px)])
	g().stats[1].points = 1234567
	for what: String in Game.STUFF: g().stats[1][what] = 123456
	g()._dirty = true
	await wait(0.5); await shot("rich_hud")
	for page: String in ["shop", "bag", "craft"]:
		if page == "shop": g().hud.open_shop()
		else: g().hud.bag.start(page == "craft")
		await wait(0.3)
		var b: SlotBoard = g().hud.board()
		if ok(b != null, "%s opens" % page):
			ok(b._purse_width(34) > 500.0, "a fortune this big has to be written smaller", "%.0f px at full size" % b._purse_width(34))
			await shot("rich_" + page)
			b.close()
		await wait(0.3)
	g().stats[1].points = 400
	for what: String in Game.STUFF: g().stats[1][what] = 100
	g()._dirty = true

## Stone and metal on the maps: everything somebody can walk up to, and nothing else.
func do_marks() -> void:
	var w := g().wilds
	var n := [0, 0, 0]; var all := [0, 0, 0]
	for i in w.size(): all[w.kind_of(i)] += 1
	var dig := w.deposits()
	for i in dig: n[w.kind_of(i)] += 1
	print("  boulders on the map %d of %d, ore %d of %d" % [n[Wilds.ROCK], all[Wilds.ROCK], n[Wilds.ORE], all[Wilds.ORE]])
	ok(n[Wilds.TREE] == 0 and n[Wilds.ROCK] > 120 and n[Wilds.ORE] > 80, "boulders and ore are listed, trees are not")
	# walk up to every single one and see whether a pickaxe would hit it
	var no := []
	var crowded := 0
	for i in dig:
		var at := w.foot(i)
		var best := -1; var low := INF
		var r := ceili(w.girth(i) + 1.0)
		for z in range(-r, r + 1):
			for x in range(-r, r + 1):
				var c := IslandData.cell(at.x + x, at.z + z)
				if c < 0 or Island.data.links[c] == 0 or absf(Island.data.floors[c] - at.y) >= 2.4: continue
				var d := IslandData.cell_pos(c).distance_to(Vector2(at.x, at.z))
				if d < low: low = d; best = c
		var m := IslandData.cell_pos(best)
		me().position = Vector3(m.x, Island.data.floors[best], m.y)
		me().yaw = atan2(-(at.x - m.x), -(at.z - m.y))
		var t := w.target(me())
		if t != i and t in dig: crowded += 1
		elif t != i: no.append(at.snapped(Vector3.ONE * 0.1))
	ok(no.size() < 4, "all of them can be mined", "%d can't %s, %d stand right behind another one" % [no.size(), no.slice(0, 8), crowded])
	var i := await go_to(Wilds.ROCK)
	ok(i in dig, "the nearest boulder is one of them")
	await grab("pickaxe_metal", 1, 1)
	for k in 14:
		if w.gone.has(i): break
		await click(1, 0.5)
	ok(w.gone.has(i), "mined: its mark is gone until it has grown back")
	await wait(0.3); await shot("marks_small")
	g().hud.map_open = true; await wait(0.5); await shot("marks_big"); g().hud.map_open = false
	me().arsenal.reset(); await wait(0.2)

func do_fruit() -> void:
	quiet(); await stand(0, 82, 0.0)
	await grab("grenade", 0, 3)
	for i in 6: spawn(Foes.WALKER, Vector3(-2.6 + i * 1.1, 0, 72.0 + (i % 2)))
	await wait(0.3)
	await aim(g().horde.zombies[3].middle() + Vector3(0, 0.6, 0))
	await shot("fruit0")
	await click(0, 0.0)
	var flew := false
	var last := Vector3.ZERO
	for i in 60:
		await wait(0.05)
		if g()._shells.size() > 0:
			flew = true
			last = g()._shells[0].node.position
			if i == 9: await shot("fruit1")
		elif flew:
			await wait(0.05); await shot("fruit2"); break
	await wait(0.3)
	print("  last seen at ", last, "  zombies at ", g().horde.zombies.map(func(z: Zombie) -> Vector3: return z.position.snapped(Vector3.ONE * 0.1)))
	ok(flew and has("grenade") == 2, "thrown with a click from the hand", has("grenade"))
	ok(g().horde.count() < 6, "boom", "%d of 6 left" % g().horde.count())
	await wait(0.6); await click(0, 0.6); await wait(0.6); await click(0, 0.6)
	ok(has("grenade") == 0 and hand(0).item == "", "the last one leaves the hand empty", hand(0).item)
	g().horde.clear(); me().arsenal.reset(); await wait(1.6)

## Metal plates: zombies walk around, and give up when there is no way in.
func do_metal() -> void:
	quiet()
	grid().clear()
	var secs := float(args.get("secs", "14"))
	for gap: bool in [true, false]:
		grid().clear(); g().horde.clear()
		await house(2, 5, false)
		for p in parts("door") + parts("window"):
			grid().spawn(grid().next_id, "wall", 2, p.slot, p.turn)
		if gap: grid().remove(grid().slots[BuildGrid.edge_at(4.5, 93.0)].id, false)
		await stand(0, 88.5, 0.0)
		g().phase = Game.NIGHT; g().foes_left = 99; g()._to_spawn = 0
		var hp0 := 0.0
		for p: Piece in grid().pieces.values(): hp0 += p.hp
		for i in 10: spawn(Foes.WALKER if i % 3 else Foes.RUNNER, Vector3(-9 + i * 2.0, 0, 70.0), false)
		me().max_hp = 9999.0; me().hp = 9999.0; me()._mercy = 0.0
		var t := 0.0
		var inside := {}
		var blows := {}
		while t < (secs * 2.0 if gap else secs) and not (gap and inside.size() >= 6):
			await wait(0.1); t += 0.1
			for z in g().horde.zombies:
				if HOUSE.grow(-0.4).has_point(Vector2(z.position.x, z.position.z)): inside[z.id] = true
				if z.act == Zombie.ATTACK and z.prey == 0: blows[z.id] = true
		var hp1 := 0.0
		for p: Piece in grid().pieces.values(): hp1 += p.hp
		if gap: ok(inside.size() >= 6, "metal walls with one gap: they find it", "%d of 10 inside after %.0f s" % [inside.size(), t])
		else: ok(inside.is_empty() and hp0 == hp1, "closed metal box: nobody gets in and nothing breaks", "%d try it, health %.0f of %.0f" % [blows.size(), hp1, hp0])
		await shot("metal_%s" % ("gap" if gap else "shut"))
	g().horde.clear(); grid().clear(); g().phase = Game.PREP; g().left = 600.0
	await wait(0.2)

## Pictures of the first minutes, the way a player sees them.
func do_look() -> void:
	await stand(0, 90, 0.0); me().pitch = -0.02
	await wait(3.0); await shot("look_start")
	quiet(); rich(850, 0)
	g().stats[1].wood = 35; g().stats[1].stone = 12; g().stats[1].metal = 7; g()._dirty = true
	await wait(0.6)
	var i := await go_to(Wilds.TREE)
	await wait(0.4); await shot("look_tree")
	await go_to(Wilds.ORE)
	await grab("pickaxe_wood", 1, 1); await wait(0.5); await shot("look_ore")
	await click(1, 0.22); await shot("look_mine")

func do_all() -> void:
	for s: String in ["start", "hands", "chop", "mine", "wear", "craft", "place", "ramp", "pry", "board", "door", "shop", "clock", "vendor", "fruit"]:
		print("== ", s); await call("do_" + s)
