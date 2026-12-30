# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends "res://tests/base.gd"
## Several copies of the game play together on this computer.
##   test=pair part=build|trade|barter|swap|fight|night role=host|join|late out=/shared/dir port=24599
var role := "host"
var last_note := ""

func run() -> void:
	role = args.get("role", "host")
	Best.keep = false
	Settings.keep = false
	Engine.max_fps = 60
	Settings.values.auto_scale = false
	Settings.values.master = 0.0
	Settings.set_process(false)
	Settings.values.player_name = {"host": "Hosty", "join": "Joiner", "late": "Latecomer"}[role]
	Settings.values.shirt = {"host": 0, "join": 2, "late": 3}[role]
	Settings.values.hat = {"host": 0, "join": 1, "late": 2}[role]
	Settings.values.port = int(args.get("port", "24599"))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	get_viewport().disable_3d = args.has("flat")
	while main.menu == null: await get_tree().process_frame
	await wait(0.5)
	await call("%s_%s" % [args.get("part", "build"), role])
	var f := FileAccess.open("%s/heard_%s.txt" % [out, role], FileAccess.WRITE)
	f.store_string("\n".join(Sfx.heard.keys()))
	print("RESULT ", args.get("part"), " ", role, ": ", "all good" if bad == 0 else "%d PROBLEMS" % bad)
	print("@@DONE")
	get_tree().quit(mini(bad, 1))

func port() -> int: return int(Settings.values.port)

func check(label: String, fine: bool, more: Variant = "") -> void:
	if not fine: bad += 1
	print("%s  %-5s %s   %s" % ["ok " if fine else "BAD", role, label, more])

func other() -> Player:
	for p in g().everyone():
		if p != me(): return p
	return null

## Everybody waits here for everybody else.
func meet(n: String, who := ["host", "join"]) -> void:
	FileAccess.open("%s/%s.%s" % [out, n, role], FileAccess.WRITE).store_string("here")
	for w: String in who:
		if not await until(func() -> bool: return FileAccess.file_exists("%s/%s.%s" % [out, n, w]), 25.0):
			check("waiting for %s at %s" % [w, n], false)

## Both sides write down what they see; both compare.
func same(n: String, mine: Variant, with: String, close := 0.0) -> void:
	var s := var_to_str(mine)
	var tmp := "%s/%s.%s.part" % [out, n, role]
	FileAccess.open(tmp, FileAccess.WRITE).store_string(s)
	DirAccess.rename_absolute(tmp, "%s/%s.%s.txt" % [out, n, role])
	var path := "%s/%s.%s.txt" % [out, n, with]
	if not await until(func() -> bool: return FileAccess.file_exists(path), 20.0):
		check(n, false, "no answer from " + with); return
	await wait(0.05)
	var theirs: Variant = str_to_var(FileAccess.get_file_as_string(path))
	if close <= 0.0:
		check("same " + n, var_to_str(theirs) == s, "" if var_to_str(theirs) == s else "\n   me:   %s\n   them: %s" % [s.substr(0, 700), var_to_str(theirs).substr(0, 700)])
		return
	var worst := 0.0
	var missing := 0
	for k: Variant in mine:
		if theirs.has(k): worst = maxf(worst, (mine[k] as Vector3).distance_to(theirs[k]))
		else: missing += 1
	check("same " + n, worst < close and missing <= 1 and theirs.size() > 0, "%d here, %d there, %d unmatched, furthest apart %.2f m" % [mine.size(), theirs.size(), missing, worst])

func slot(type: int, x: float, z: float) -> int:
	var u := 1.5 if type == BuildGrid.SPOT else 3.0
	var a := floori((x - BuildGrid.ORIGIN) / u)
	var b := roundi((z - BuildGrid.ORIGIN) / u)
	return BuildGrid.key(type, BuildGrid.ground_notch("wall" if type != BuildGrid.SPOT else "spikes", type, a, b, 0), a, b)

func pieces() -> Dictionary:
	var d := {}
	var keys := []
	for p: Piece in g().grid.pieces.values(): keys.append(p.slot)
	keys.sort()
	for k: int in keys:
		var p: Piece = g().grid.slots[k]
		d[k] = "%s %d planks %d hp %d %s" % [p.kind, p.tier, p.planks, int(p.hp), "open" if p.open else ""]
	return d

func herd() -> Dictionary:
	var d := {}
	for z in g().horde.zombies: d[z.id] = Vector3(z.position.x, z.position.y, z.position.z)
	return d

func lost_parts() -> Dictionary:
	var d := {}
	var ids := g().horde.by_id.keys()
	ids.sort()
	for i: int in ids: d[i] = [g().horde.by_id[i].lost, g().horde.by_id[i].crawling]
	return d

func money() -> Dictionary:
	var d := {}
	var ids := g().stats.keys()
	ids.sort()
	for i: int in ids: d[i] = [g().stats[i].points, g().stats[i].score, g().stats[i].kills]
	return d

func names() -> Array:
	var a := []
	for i: int in Net.roster: a.append("%s %d %d" % [Net.roster[i].name, Net.roster[i].shirt, Net.roster[i].hat])
	a.sort()
	return a

func heard(n: String) -> int:
	return int(Sfx.heard.get(n, 0))

func in_game() -> bool:
	return g() != null and g().me != null and g().phase != Game.WAIT

func call_in() -> void:
	await until(func() -> bool: return FileAccess.file_exists(out + "/open.host"), 30.0)
	if role == "join": await pick_from_list()
	if main.game == null: main.join("127.0.0.1", port())
	check("joined", await until(in_game, 20.0))
	check("only the host works out paths and what falls down", grid().nav == null and g().horde.nav == null)
	me().bot = {idle = true}
	me()._mercy = 99999.0
	await wait(0.6)

## The way in for a player: the game shows up on the page by itself, and a click on it joins.
func pick_from_list() -> void:
	main.menu._open_join()
	if Net._ear == null: print("     another program listens for games here, so this one types in the address"); return
	var b: Array[Button] = [null]
	check("the game is in the list", await until(func() -> bool:
		for c in main.menu._list.get_children():
			if c is Button and c.get_meta("game").port == port(): b[0] = c
		return b[0] != null, 5.0))
	await wait(0.3)
	if b[0]: await click_on(b[0], b[0].size * 0.5)
	check("a click on it joins", main.game != null, b[0].text if b[0] else "")

func open_up(n: int) -> void:
	check("hosting", main.host(port(), false) == "", Net.local_addresses())
	FileAccess.open(out + "/open.host", FileAccess.WRITE).store_string("x")
	me().bot = {idle = true}
	me()._mercy = 99999.0
	check("friend arrives", await until(func() -> bool: return g().player_count() == n, 30.0))
	await wait(0.8)

func line_up(n: int, z: float, kind := Foes.WALKER) -> void:
	for i in n:
		var x := 2.0 + (i - (n - 1) * 0.5) * 1.5
		var f := g().horde.spawn(kind, Vector3(x, Island.data.height(x, z), z))
		f.begin(Zombie.WALK, 1.0); f.pace_want = 0.01

# ------------------------------------------------------------------ meeting and building
func build_host() -> void:
	await open_up(2)
	var pal := other()
	await meet("in")
	await same("names", names(), "join")
	check("friend's outfit", Net.look_of(pal.id).shirt == 2 and Net.look_of(pal.id).name == "Joiner")
	check("join sound", heard("join") == 1, heard("join"))
	await stand(-5.0, 76.0)
	await wait(1.2)
	await same("spots", {1: me().global_position, 2: pal.global_position}, "join", 0.35)
	rich(5000, 300)
	await house(0, 3)
	for m: String in ["plank_stone", "window_wood", "spikes"]: g().give_item(1, m, 3); g().give_item(pal.id, m, 3)
	await meet("rich")
	await wait(0.4)
	grid().ask_place.rpc_id(1, "wall", 1, slot(BuildGrid.EDGE_X, -6, 72), 0)
	await meet("built")
	await wait(0.8)
	await same("pieces", pieces(), "join")
	await same("money", money(), "join")
	# damage done here shows up over there, the friend mends it
	var win: Piece = null
	for p: Piece in g().grid.pieces.values():
		if p.kind == "window" and p.planks >= 2 and p.position.z > 78.0: win = p; break
	g().grid.damage(win, 9999.0); g().grid.damage(win, 9999.0)
	for p: Piece in g().grid.pieces.values():
		if p.kind == "wall" and p.position.z < 73.0: g().grid.damage(p, p.max_hp * 0.4)
	await wait(1.2)
	await meet("damaged")
	await same("pieces damaged", pieces(), "join")
	await meet("mended")
	await wait(0.6)
	await same("pieces mended", pieces(), "join")
	check("nailing heard", heard("plank_on") > 0, heard("plank_on"))
	await meet("fiddled")
	await wait(0.6)
	await same("pieces after", pieces(), "join")
	var open := []
	for i in g().loot.boxes.size():
		if g().loot.boxes[i].open: open.append(i)
	await same("open boxes", open, "join")
	# an airdrop and something lying about
	g().loot.airdrop()
	await wait(1.0)
	await meet("dropped")
	await same("airdrop", (g().loot.boxes[g().loot.parcel].at as Vector3).snapped(Vector3.ONE * 0.1), "join")
	for k: String in ["insta", "double"]: g().loot.drop(k, pal.global_position)
	check("friend's power-ups work here", await until(func() -> bool: return g().insta_kill > 0.0 and g().double_up > 0.0, 4.0))
	g().loot.drop("coin", pal.global_position)
	await wait(0.8)
	await meet("powered")
	await same("money after coin", money(), "join")
	await meet("end")

func build_join() -> void:
	var found := []
	Net.games_found.connect(func(list: Array) -> void: found.assign(list))
	Net.listen(true)
	await until(func() -> bool: return FileAccess.file_exists(out + "/open.host"), 30.0)
	await until(func() -> bool: return found.any(func(f: Dictionary) -> bool: return f.port == port()), 8.0)
	await wait(1.6)
	var here := found.filter(func(f: Dictionary) -> bool: return f.port == port())
	check("game listed once", here.size() == 1, here)
	Net.listen(false)
	await call_in()
	await meet("in")
	await same("names", names(), "host")
	await stand(2.0, 77.0)
	await wait(1.2)
	await same("spots", {1: other().global_position, 2: me().global_position}, "host", 0.35)
	await meet("rich")
	await wait(0.6)
	grid().ask_place.rpc_id(1, "window", 0, slot(BuildGrid.EDGE_X, 3, 72), 0)
	grid().ask_place.rpc_id(1, "spikes", 0, slot(BuildGrid.SPOT, 6, 76), 0)
	await wait(0.6)
	check("one window and one row of spikes used up", me().pack.count("window_wood") == 2 and me().pack.count("spikes") == 2, me().pack.counts)
	await meet("built")
	await wait(0.8)
	await same("pieces", pieces(), "host")
	await same("money", money(), "host")
	await meet("damaged")
	await same("pieces damaged", pieces(), "host")
	var fixed := 0
	for p: Piece in g().grid.pieces.values():
		if (p.kind == "window" and p.planks < Parts.PLANKS) or p.hp < p.max_hp * 0.9:
			me().put(p.centre() + Vector3(1.2, -1.0, 1.2)); await wait(0.25)
			for i in 6: g().grid.ask_fix.rpc_id(1, p.id); await wait(0.05)
			fixed += 1
			if fixed >= 6: break
	await wait(0.4)
	await meet("mended")
	await wait(0.6)
	await same("pieces mended", pieces(), "host")
	var door: Piece = null
	for p: Piece in g().grid.pieces.values():
		if p.kind == "door" and p.position.z < 86.0: door = p
	me().put(Vector3(door.position.x, 4.1, 82.6)); await wait(0.4)
	var was := door.open
	g().grid.ask_door.rpc_id(1, door.id)
	check("door moved", await until(func() -> bool: return door.open != was, 2.0))
	var near := 0
	for i in g().loot.boxes.size():
		if g().loot.boxes[i].kind == "crate": near = i; break
	me().put(g().loot.boxes[near].at + Vector3(0.9, 0.1, 0)); await wait(0.5)
	g().loot.ask_open.rpc_id(1, near)
	await wait(0.6)
	check("crate opened", g().loot.boxes[near].open)
	await meet("fiddled")
	await wait(0.6)
	await same("pieces after", pieces(), "host")
	var open := []
	for i in g().loot.boxes.size():
		if g().loot.boxes[i].open: open.append(i)
	await same("open boxes", open, "host")
	await stand(2.0, 77.0)
	await meet("dropped")
	await same("airdrop", (g().loot.boxes[g().loot.parcel].at as Vector3).snapped(Vector3.ONE * 0.1) if g().loot.parcel >= 0 else null, "host")
	check("power-ups arrive", await until(func() -> bool: return g().insta_kill > 0.0 and g().double_up > 0.0, 5.0))
	await meet("powered")
	await same("money after coin", money(), "host")
	await meet("end")

# ---------------------------------------------------------- gathering, trading and building together
func near_wild(n: int, kind := Wilds.TREE) -> int:
	var list := []
	for i in g().wilds.size():
		if g().wilds.kind_of(i) == kind: list.append([g().wilds.foot(i).distance_to(Vector3(0, 4, 80)), i])
	list.sort()
	return list[n][1]

## Goes to a tree or a boulder, on the side away from the fence.
func walk_to(i: int) -> void:
	var p := g().wilds.foot(i)
	var side := Vector3(1, 0, 0)
	me().put(ground(p.x + g().wilds.girth(i) + 0.9, p.z) + Vector3(0, 0.05, 0))
	me().yaw = PI * 0.5; me().pitch = -0.1; me()._mercy = 99999.0
	await wait(0.5)

func goods() -> Dictionary:
	var d := {}
	var ids := g().stats.keys(); ids.sort()
	for i: int in ids: d[i] = [g().have(i, "points"), g().have(i, "wood"), g().have(i, "stone"), g().have(i, "metal")]
	return d

func lefts(list: Array) -> Array:
	return list.map(func(i: int) -> String: return "%d %.1f %s" % [i, g().wilds.left[i], g().wilds.gone.has(i)])

func trade_host() -> void:
	await open_up(2)
	var pal := other()
	await meet("in")
	check("the same clock on both sides", g().left > 400.0); await same("clock", int(g().left / 4.0), "join")
	# the friend chops and mines, both see it
	var trees := [near_wild(0), near_wild(1)]
	var rocks := [near_wild(0, Wilds.ROCK), near_wild(0, Wilds.ORE)]
	await meet("chopped")
	await wait(0.4)
	await same("trees", lefts(trees), "join")
	await same("rocks", lefts(rocks), "join")
	check("chopping heard", heard("chop") + heard("mine") > 0 or not Sfx._bank.has("chop"), [heard("chop"), heard("mine")])
	check("one of them is down", g().wilds.gone.has(trees[0]))
	await same("goods after chopping", goods(), "join")
	for i: int in g().wilds.gone: g().wilds.gone[i] = 0.5
	await wait(2.5)
	await meet("regrown")
	await same("trees again", lefts(trees), "join")
	check("grown back", not g().wilds.gone.has(trees[0]))
	# trading: we offer, the friend says yes
	await stand(-5.0, 76.0)
	for i: int in g().stats: g().stats[i].points = 1000; g().stats[i].wood = 100; g().stats[i].stone = 100; g().stats[i].metal = 0
	g()._dirty = true
	await meet("ready")
	await wait(0.5)
	check("friend in reach", me().nearest_friend(4.0) == pal)
	g().ask_trade.rpc_id(1, pal.id, {"wood": 40}, {"stone": 30})
	await meet("deal 1")
	await wait(0.6)
	check("deal went through", g().have(1, "wood") == 60 and g().have(1, "stone") == 130 and g().have(pal.id, "wood") == 140 and g().have(pal.id, "stone") == 70, goods())
	await same("goods 1", goods(), "join")
	# the friend offers, we say no
	check("an offer arrives", await until(func() -> bool: return not g().hud.offers.is_empty(), 5.0), g().hud.offers)
	await shot("offer_host")
	g().hud._answer(false)
	await meet("deal 2")
	await wait(0.5)
	check("nothing changed hands", g().have(1, "points") == 1000 and g().have(pal.id, "wood") == 140, goods())
	await same("goods 2", goods(), "join")
	# more than the friend has
	check("another offer", await until(func() -> bool: return not g().hud.offers.is_empty(), 5.0), g().hud.offers)
	g().stats[1].stone = 10; g()._dirty = true; await wait(0.3)
	g().hud._answer(true)
	await meet("deal 3")
	await wait(0.5)
	check("can't pay, no deal", g().have(1, "stone") == 10 and g().have(pal.id, "points") == 1000, goods())
	await same("goods 3", goods(), "join")
	# building together
	rich(5000, 300)
	await meet("rich")
	await meet("built")
	await wait(0.6)
	await same("pieces", pieces(), "join")
	check("friend's shop stands", grid().vendors.size() == 1, grid().pieces.size())
	await same("goods 4", goods(), "join")
	await meet("pried")
	await wait(0.4)
	await same("pieces after prying", pieces(), "join")
	check("friend's shop is gone again", grid().vendors.is_empty())
	# a tall thing falls down on both sides
	for k in 6: put("wall", k % 3, 0, 72, 0, 0, {q = k * BuildGrid.STOREY})
	await wait(0.8)
	await meet("tower")
	await same("tower", pieces(), "join")
	grid().damage(parts("wall").filter(func(p: Piece) -> bool: return p.grounded and absf(p.position.z - 72.0) < 0.1)[0], 1.0e6)
	await wait(3.0)
	await meet("fallen")
	await same("after the fall", pieces(), "join")
	# more time
	var left0 := g().left
	await meet("snoozed")
	await wait(0.4)
	check("five more minutes", g().left > left0 + 290.0, [left0, g().left])
	await same("clock again", int(g().left / 4.0), "join")
	await meet("end")

func trade_join() -> void:
	await call_in()
	await meet("in")
	await same("clock", int(g().left / 4.0), "host")
	var trees := [near_wild(0), near_wild(1)]
	var rocks := [near_wild(0, Wilds.ROCK), near_wild(0, Wilds.ORE)]
	var wood := g().have(me().id, "wood")
	await walk_to(trees[0])
	check("tree in front of us", me().quarry == trees[0], [me().quarry, trees[0]])
	for i in 24:
		if g().wilds.gone.has(trees[0]): break
		await click(1, 0.55)
	await walk_to(trees[1]); await click(1, 0.6)
	check("wood in the bag", g().have(me().id, "wood") > wood + 10, g().have(me().id, "wood") - wood)
	await grab("pickaxe_wood", 1, 1)
	for r: int in rocks:
		await walk_to(r); await click(1, 0.6); await click(1, 0.6)
	check("stone and metal too", g().have(me().id, "stone") > 0 and g().have(me().id, "metal") > 0, goods())
	await wait(0.3)
	await meet("chopped")
	await wait(0.4)
	await same("trees", lefts(trees), "host")
	await same("rocks", lefts(rocks), "host")
	await same("goods after chopping", goods(), "host")
	await stand(-3.0, 76.0)
	await meet("regrown")
	await same("trees again", lefts(trees), "host")
	await meet("ready")
	check("an offer arrives", await until(func() -> bool: return not g().hud.offers.is_empty(), 6.0), g().hud.offers)
	g().hud._answer(true)
	await wait(0.5)
	await meet("deal 1")
	await wait(0.6)
	await same("goods 1", goods(), "host")
	g().ask_trade.rpc_id(1, 1, {"wood": 50}, {"points": 500})
	await meet("deal 2")
	await wait(0.5)
	check("told that they said no", not g().hud.toasts.is_empty(), g().hud.toasts.map(func(t: Dictionary) -> String: return t.text))
	await same("goods 2", goods(), "host")
	g().ask_trade.rpc_id(1, 1, {"points": 200}, {"stone": 60})
	await meet("deal 3")
	await wait(0.5)
	await same("goods 3", goods(), "host")
	await meet("rich")
	await wait(0.4)
	# crafting and building as a guest, with real clicks
	g().ask_craft.rpc_id(1, "vendor", 1); g().ask_craft.rpc_id(1, "plank_metal", 3); g().ask_craft.rpc_id(1, "window_stone", 1)
	check("crafted", await until(func() -> bool: return me().pack.count("vendor") == 1 and me().pack.count("plank_metal") == 3 and me().pack.count("window_stone") == 1, 3.0), me().pack.counts)
	await stand(0.0, 90.0)
	await grab("vendor", 0, 1); await aim(ground(0.4, 87.4)); await wait(0.15); await click(0, 0.5)
	await stand(6.4, 90.0)
	await grab("plank_metal", 0, 3); await aim(ground(7.2, 87.2)); await wait(0.15); await click(0, 0.5)
	await stand(9.4, 90.0)
	await grab("window_stone", 0, 1); await aim(ground(10.2, 87.2)); await wait(0.15); await click(0, 0.5)
	check("three parts stand", grid().pieces.size() == 3, pieces())
	check("used up", me().pack.count("vendor") == 0 and me().pack.count("plank_metal") == 2, me().pack.counts)
	await meet("built")
	await wait(0.6)
	await same("pieces", pieces(), "host")
	await same("goods 4", goods(), "host")
	# our own shop sells to us, then it moves house
	var v: Piece = grid().vendors[0]
	await stand(v.position.x, v.position.z + 1.5)
	check("E opens our shop", me().focus.get("what") == "shop", me().focus.get("text", ""))
	await grab("pickaxe_wood", 1, 1)
	await aim(v.centre()); await wait(0.2)
	for i in 8:
		if grid().vendors.is_empty(): break
		await click(1, 0.6)
	check("knocked loose, back in the bag", me().pack.count("vendor") == 1, me().pack.counts)
	await meet("pried")
	await wait(0.4)
	await same("pieces after prying", pieces(), "host")
	await meet("tower")
	await same("tower", pieces(), "host")
	await meet("fallen")
	await same("after the fall", pieces(), "host")
	g().ask_buy.rpc_id(1, "clock", "", 0)
	check("bought a Snooze Button", await until(func() -> bool: return me().pack.count("clock") == 1, 3.0), me().pack.counts)
	await grab("clock", 0, 1); await click(0, 0.6)
	check("used it", me().pack.count("clock") == 0, me().pack.counts)
	await meet("snoozed")
	await wait(0.4)
	await same("clock again", int(g().left / 4.0), "host")
	await meet("end")

# ------------------------------------------------------------------------------- fighting
func fight_host() -> void:
	await open_up(2)
	var pal := other()
	await meet("in")
	await stand(-6.0, 77.0)
	rich(5000, 100)
	await wait(0.4)
	await meet("rich")
	await meet("armed")
	check("gun seen in friend's hands", pal.held == "rifle", pal.held)
	line_up(3, 72.0)
	await wait(0.4)
	Sfx.heard.erase("flesh"); Sfx.heard.erase("rifle"); Sfx.heard.erase("zombie_hurt"); Sfx.heard.erase("zombie_die"); Sfx.heard.erase("headshot")
	await meet("targets")
	await meet("shot")
	await wait(0.5)
	check("friend's kills counted", g().stats[pal.id].kills == 3, g().stats[pal.id])
	check("friend's shots heard", heard("rifle") > 3, heard("rifle"))
	# three hits each and none of them may get lost: 9 smacks, a yelp now and then, three last groans
	check("every hit of the friend is heard", heard("flesh") >= 7 and heard("zombie_hurt") > 2 and heard("zombie_die") + heard("headshot") >= 3, [heard("flesh"), heard("zombie_hurt"), heard("zombie_die"), heard("headshot")])
	check("the friend's eye is where the friend is", pal.eye().distance_to(pal.global_position) < 1.6, [pal.eye(), pal.global_position])
	g().horde.clear()
	# the other way round: we shoot, the friend listens
	me().arsenal.give("rifle"); me().arsenal.pick("rifle"); await wait(0.6)
	line_up(3, 72.0)
	await wait(0.4)
	await meet("targets 2")
	await gun_down()
	await meet("shot 2")
	g().horde.clear()
	line_up(1, 72.0, Foes.BRUTE); g().horde.zombies[0].hp = 99999.0
	await wait(0.4)
	for s: String in ["whack", "swing", "zombie_hurt"]: Sfx.heard.erase(s)
	await meet("brute")
	await meet("batted")
	check("the friend's bat is heard", heard("whack") == 3 and heard("swing") == 3 and heard("zombie_hurt") > 0, [heard("whack"), heard("swing"), heard("zombie_hurt")])
	g().horde._kill(g().horde.zombies[0], 1, Zombie.FALL_BACK, Vector3(0, 0, -1), 1.0, Foes.BODY)
	await wait(0.3)
	for i in 8:
		var z := g().horde.spawn(Foes.WALKER if i % 2 else Foes.RUNNER, Vector3(-8.0 + i * 2.0, Island.data.height(0, 50.0), 50.0))
		z.begin(Zombie.WALK, 1.0)
	await wait(0.3)
	var victim := g().horde.zombies[1]
	victim.limb_hp[Foes.LEG_L] = 1.0
	g().horde.damage(victim, Foes.LEG_L, 5.0, Vector3(0, 0, -1), 0, 1)
	victim = g().horde.zombies[3]
	victim.limb_hp[Foes.ARM_R] = 1.0
	g().horde.damage(victim, Foes.ARM_R, 5.0, Vector3(0, 0, -1), 0, 1)
	await wait(1.2)
	await meet("walking")
	await same("zombies", herd(), "join", 0.9)
	await same("missing limbs", lost_parts(), "join")
	for z: Zombie in g().horde.zombies.duplicate(): g().horde.damage(z, Foes.HEAD, 99999.0, Vector3(0, 0, -1), 0, 1)
	await wait(0.5)
	await meet("cleared")
	Sfx.heard.erase("flamer_puff")
	await meet("fire")
	await wait(0.9)
	await meet("fire over")
	check("friend's flames heard", heard("flamer_puff") > 0, heard("flamer_puff"))
	var booms := heard("boom")
	await meet("fruit over")
	check("friend's fruit goes off here", heard("boom") > booms, [booms, heard("boom")])
	# a boss
	var b := g().horde.spawn(Foes.BOSS, Vector3(2.0, Island.data.height(2.0, 48.0), 48.0))
	await wait(0.6)
	g().horde.damage(b, Foes.BODY, b.max_hp * 0.4, Vector3(0, 0, -1), 0, 1)
	await wait(1.0)
	await meet("boss")
	await same("boss bar", snappedf(g().horde.boss_ratio, 0.01), "join")
	await wait(0.4)
	g().horde._kill(b, 1, Zombie.FALL_BACK, Vector3(0, 0, -1), 1.0, Foes.BODY)
	await meet("boss over")
	# down and up again
	await meet("downing")
	check("friend goes down", await until(func() -> bool: return pal.life == Player.DOWN, 5.0))
	me().put(pal.global_position + Vector3(1.0, 0.05, 0)); await wait(0.4)
	var f := me()._find_focus()
	check("offer to help", f.get("what") == "help", f.get("text", ""))
	me().bot = {"idle": true, "interact": true, "interact!": true}
	check("friend back up", await until(func() -> bool: return pal.life == Player.ALIVE, 6.0))
	me().bot = {"idle": true}
	check("revive sound", heard("revive") > 0)
	await meet("revived")
	# the other way round: this side falls, the friend helps
	me()._mercy = 0.0; me().ducks = 0
	me().ouch(9999.0, me().global_position + Vector3(2, 0, 0), 1.0)
	await meet("downing 2")
	check("host helped up", await until(func() -> bool: return me().life == Player.ALIVE, 10.0), "hp %.0f" % me().hp)
	await meet("end")

func gun_down() -> void:
	for go in 14:
		if g().horde.zombies.is_empty(): break
		await aim(g().horde.zombies[0].middle())
		me().bot = {"idle": true, "fire": true, "fire!": true}
		await wait(0.3)
		me().bot = {idle = true}
	check("shot all three", g().horde.zombies.is_empty(), "left %d" % g().horde.zombies.size())
	await wait(0.3)

func fight_join() -> void:
	await call_in()
	await meet("in")
	await stand(2.0, 77.0)
	await meet("rich")
	g().ask_buy.rpc_id(1, "gun", "rifle", 0)
	check("bought a rifle", await until(func() -> bool: return me().arsenal.has("rifle"), 3.0), g().points(me().id))
	await wait(0.6)
	await meet("armed")
	await meet("targets")
	await gun_down()
	await meet("shot")
	for s: String in ["flesh", "zombie_hurt", "zombie_die", "headshot"]: Sfx.heard.erase(s)
	await meet("targets 2")
	await meet("shot 2")
	check("every hit of the host is heard here", heard("flesh") >= 7 and heard("zombie_hurt") > 2 and heard("zombie_die") + heard("headshot") >= 3, [heard("flesh"), heard("zombie_hurt"), heard("zombie_die"), heard("headshot")])
	# the bat, on somebody who can take it
	await meet("brute")
	var foe: Zombie = g().horde.zombies[0]
	for k in 3:
		me().put(foe.position + Vector3(0, 0.05, 1.5)); me().yaw = 0.0; me().pitch = 0.0; await wait(0.1)
		me().bot = {"idle": true, "melee!": true}; await wait(0.9); me().bot = {idle = true}
	await meet("batted")
	await stand(2.0, 77.0)
	await meet("walking")
	await same("zombies", herd(), "host", 0.9)
	await same("missing limbs", lost_parts(), "host")
	await meet("cleared")
	await wait(0.3)
	check("field empty", g().horde.zombies.is_empty(), g().horde.zombies.size())
	me().arsenal.give("flamer"); me().arsenal.pick("flamer"); await wait(0.6)
	await meet("fire")
	me().bot = {"idle": true, "fire": true}; await wait(0.8)
	me().bot = {idle = true}
	await meet("fire over")
	me().yaw = 0.0; me().pitch = 0.0
	await grab("grenade", 1, 1)
	await click(1, 0.4)
	await wait(2.8)
	check("fruit thrown", me().pack.count("grenade") == 1, me().pack.count("grenade"))
	await meet("fruit over")
	await meet("boss")
	check("boss here too", g().horde.boss != null and g().horde.boss_ratio < 0.9, g().horde.boss_ratio)
	await same("boss bar", snappedf(g().horde.boss_ratio, 0.01), "host")
	await meet("boss over")
	me()._mercy = 0.0; me().ducks = 0
	me().ouch(9999.0, me().global_position + Vector3(2, 0, 0), 1.0)
	await meet("downing")
	check("helped up", await until(func() -> bool: return me().life == Player.ALIVE, 10.0), "hp %.0f" % me().hp)
	await meet("revived")
	await meet("downing 2")
	check("sees host down", await until(func() -> bool: return other().life == Player.DOWN, 4.0))
	me().put(other().global_position + Vector3(1.0, 0.05, 0)); await wait(0.4)
	me().bot = {"idle": true, "interact": true, "interact!": true}
	check("host back up", await until(func() -> bool: return other().life == Player.ALIVE, 8.0))
	me().bot = {"idle": true}
	await meet("end")

# ------------------------------------------------------- a night, a latecomer, the end, again
func night_host() -> void:
	await open_up(2)
	await meet("in")
	await house(1, 2)
	for i in 3: g().wilds.left[near_wild(i)] = 0.5; g().wilds.ask_hit(near_wild(i), 1.0)
	g()._set_phase.rpc(Game.NIGHT, 3, 0.0)
	await stand(-1.5, 80.0)
	await wait(5.0)
	await meet("night")
	check("latecomer arrives", await until(func() -> bool: return g().player_count() == 3, 20.0))
	await wait(1.5)
	await meet("settled", ["host", "join", "late"])
	await same("zombies late", herd(), "late", 1.6)
	await same("pieces late", pieces(), "late")
	await same("wave late", [g().wave, g().phase, g().foes_total], "late")
	await same("names late", names(), "late")
	await same("bags late", bags(), "late")
	check("the friend's rifle among them", g().kits.values().any(func(k: Dictionary) -> bool: return k.has("rifle")), g().kits)
	await meet("bye")
	check("friend gone", await until(func() -> bool: return g().player_count() == 2, 6.0), g().stats.keys())
	await meet("falling", ["host", "late"])
	me()._mercy = 0.0; me().ducks = 0
	me().ouch(9999.0, me().global_position + Vector3(1, 0, 0), 1.0)
	check("run ends", await until(func() -> bool: return g().phase == Game.OVER, 45.0), "phase %d" % g().phase)
	await same("final scores", money(), "late")
	# somebody turns up on the results screen, then everybody goes again
	await meet("over", ["host", "late"])
	check("friend comes back", await until(func() -> bool: return g().player_count() == 3, 15.0))
	await wait(1.0)
	await meet("all in", ["host", "join", "late"])
	g().begin()
	await wait(1.0)
	check("again: fresh start", g().phase == Game.PREP and g().wave == 1 and g().horde.count() == 0 and g().points(1) == Game.START_POINTS, money())
	await same("again money", money(), "join")
	await same("again pieces", pieces(), "late")
	await wait(1.2)
	await same("again bags", bags(), "late")
	await meet("closing", ["host", "join", "late"])
	main._back("")
	await wait(1.0)
	check("host back at menu", main.menu != null and main.game == null)

func night_join() -> void:
	await call_in()
	await meet("in")
	me().arsenal.give("rifle", 2); me().arsenal.wear["axe_wood"] = [12]
	await stand(1.5, 80.0)
	await meet("night")
	await meet("settled", ["host", "join", "late"])
	await meet("bye")
	main._back("")
	await wait(1.0)
	check("back at the menu", main.menu != null and main.game == null and not Net.online)
	await until(func() -> bool: return FileAccess.file_exists(out + "/over.host") and FileAccess.file_exists(out + "/over.late"), 40.0)
	main.join("127.0.0.1", port())
	check("joined at the results", await until(func() -> bool: return g() != null and g().me != null and g().phase == Game.OVER, 15.0))
	await wait(0.5)
	await meet("all in", ["host", "join", "late"])
	check("pulled into the new run", await until(func() -> bool: return g().phase == Game.PREP and g().wave == 1, 5.0), g().phase)
	await wait(0.6)
	check("controls back", g().controls_on())
	await same("again money", money(), "host")
	await meet("closing", ["host", "join", "late"])
	check("back at the menu again", await until(func() -> bool: return main.menu != null and main.game == null, 8.0))

func night_late() -> void:
	if not await until(func() -> bool: return FileAccess.file_exists(out + "/night.host"), 58.0):
		check("night never came", false); return
	main.join("127.0.0.1", port())
	check("joined at night", await until(func() -> bool: return g() != null and g().me != null and g().phase == Game.NIGHT, 20.0))
	me().bot = {idle = true}
	me()._mercy = 99999.0
	await wait(1.0)
	await meet("settled", ["host", "join", "late"])
	await same("zombies late", herd(), "host", 1.6)
	await same("pieces late", pieces(), "host")
	await same("wave late", [g().wave, g().phase, g().foes_total], "host")
	await same("names late", names(), "host")
	await same("bags late", bags(), "host")
	check("pocket money", g().points(me().id) >= 400, g().points(me().id))
	await meet("falling", ["host", "late"])
	me()._mercy = 0.0; me().ducks = 0
	me().ouch(9999.0, me().global_position + Vector3(1, 0, 0), 1.0)
	check("run ends", await until(func() -> bool: return g().phase == Game.OVER, 45.0), "phase %d" % g().phase)
	await same("final scores", money(), "host")
	await meet("over", ["host", "late"])
	await meet("all in", ["host", "join", "late"])
	check("again here too", await until(func() -> bool: return g().phase == Game.PREP and g().wave == 1, 5.0), g().phase)
	await wait(0.6)
	check("on our feet", me().life == Player.ALIVE and g().controls_on(), [me().life, me().hp])
	await same("again pieces", pieces(), "host")
	await wait(1.2)
	await same("again bags", bags(), "host")
	Net.closed.connect(func(why: String) -> void: last_note = why)
	await meet("closing", ["host", "join", "late"])
	check("told the host left", await until(func() -> bool: return last_note != "", 8.0), last_note)
	await wait(0.6)
	check("back at the menu", main.menu != null and main.game == null)

# ------------------------------------------------------------------------ trading with the mouse
func eye_to_eye(p: Player) -> void:
	var d := p.global_position - me().global_position
	me().yaw = atan2(-d.x, -d.z); me().pitch = -0.05
	await wait(0.5)

func press_on(t: SlotBoard, kind: String, id := "", times := 1, which := MOUSE_BUTTON_LEFT) -> void:
	if t is Trade and t.cell(kind, id) == null: await leaf_to(t, kind, id)
	for i in times: await click_on(t, t.cell(kind, id).rect.get_center(), which)

## Turns the pages of the trading panel with its arrows until something shows up.
func leaf_to(t: Trade, side: String, id: String) -> void:
	for dir: int in [1, -1]:
		while t.cell(side, id) == null and t._leads_on(side, dir): await press_no(t, side + "_go", dir)

## The same with the wheel, over the middle of the squares.
func wheel(t: Trade, side: String, dir: int) -> void:
	await move_to(glass(t, Vector2(t._left(side) + Trade.HALF * 0.5, t.panel.position.y + Trade.THINGS + 120.0)))
	await mouse(MOUSE_BUTTON_WHEEL_DOWN if dir > 0 else MOUSE_BUTTON_WHEEL_UP)
	await wait(0.2)

## The buttons with - and +, and the places on the table.
func press_no(t: SlotBoard, kind: String, i: int, times := 1, which := MOUSE_BUTTON_LEFT) -> void:
	for k in times:
		for c in t.cells:
			if c.kind == kind and c.i == i: await click_on(t, c.rect.get_center(), which); break

## What everybody carries, guns and worn tools included.
func bags() -> Dictionary:
	var d := {}
	var ids := g().items.keys(); ids.sort()
	for i: int in ids:
		var bag: Dictionary = g().items[i].duplicate(); bag.sort()
		var kit: Dictionary = g().kits.get(i, {}).duplicate(); kit.sort()
		for k: String in kit.keys(): if kit[k].is_empty(): kit.erase(k)
		d[i] = [bag, kit]
	return d

## The trade panel itself: T, its buttons, Y and N, with real keys and clicks on both sides.
func barter_host() -> void:
	await open_up(2)
	var pal := other()
	await stand(-1.0, 79.0)
	for i: int in g().stats:
		g().stats[i].points = 1000; g().stats[i].wood = 100; g().stats[i].stone = 100; g().stats[i].metal = 40
	g()._dirty = true
	await meet("side by side")
	await wait(0.6)
	await eye_to_eye(pal)
	check("the screen says T", me().focus.get("what") == "friend", me().focus.get("text", "nothing"))
	await snap("barter_hint")
	me().bot = {}
	await key(KEY_T)
	var t: Trade = g().hud.trade
	check("T opens the trade", t.visible and t.with == pal.id)
	await press_on(t, "give", "stone"); await press_no(t, "give_by", 1, 3)
	await press_on(t, "want", "metal"); await press_no(t, "want_by", 10); await press_no(t, "want_by", -1, 2)
	await press_on(t, "give", "wood", 2); await press_on(t, "give", "wood", 1, MOUSE_BUTTON_RIGHT)
	check("the right button takes back", t.deal.give == {"stone": 40, "wood": 10}, t.deal)
	await press_no(t, "give_on", 1, 1, MOUSE_BUTTON_RIGHT)
	check("40 stone for 20 metal", t.deal == {"give": {"stone": 40}, "want": {"metal": 20}}, t.deal)
	await snap("barter_panel")
	await press_on(t, "offer")
	await wait(0.4); await snap("barter_wait")
	check("waiting for an answer", t._waiting > 0.0, t._news)
	await meet("offered 1"); await meet("answered 1")
	await wait(0.5); await snap("barter_done")
	check("the goods changed hands", g().have(1, "stone") == 60 and g().have(1, "metal") == 60 and g().have(pal.id, "stone") == 140 and g().have(pal.id, "metal") == 20, goods())
	check("the panel closes by itself", await until(func() -> bool: return not t.visible, 3.0))
	check("an offer arrives", await until(func() -> bool: return not g().hud.offers.is_empty(), 8.0), g().hud.offers)
	await wait(0.3); await snap("barter_offer")
	await key(KEY_N)
	check("N says no", g().hud.offers.is_empty())
	await key(KEY_N, 0.05, 0.0)
	await meet("answered 2")
	await wait(0.4)
	check("and does not bring on the night", g().phase == Game.PREP and g().left > 60.0, g().left)
	check("nobody lost anything", g().have(pal.id, "wood") == 100 and g().have(1, "points") == 1000, goods())
	# the same with a fortune: far more than 999, and Shift for big steps
	for i: int in g().stats:
		g().stats[i].points = 1234567; g().stats[i].wood = 123456; g().stats[i].stone = 1500; g().stats[i].metal = 23456
	g()._dirty = true
	await meet("rich")
	await wait(0.4)
	me().bot = {idle = true}; await eye_to_eye(pal); me().bot = {}
	await key(KEY_T)
	check("a new deal starts with an empty table", t.deal == {"give": {}, "want": {}}, t.deal)
	shifted = true
	await press_on(t, "give", "wood", 10); await press_no(t, "give_by", 10, 11); await press_on(t, "want", "stone", 2); await press_no(t, "want_by", 10)
	shifted = false
	check("Shift makes big steps: 12,000 wood for 1,200 stone", t.deal == {"give": {"wood": 12000}, "want": {"stone": 1200}}, t.deal)
	await snap("barter_rich")
	await press_on(t, "offer")
	await meet("offered 3"); await meet("answered 3")
	await wait(0.4)
	check("a pile of stone grows past 999 by trading", g().have(1, "stone") == 2700 and g().have(1, "wood") == 111456 and g().have(pal.id, "wood") == 135456, goods())
	await meet("end")

func barter_join() -> void:
	await call_in()
	await stand(-2.4, 76.8)
	await meet("side by side")
	await meet("offered 1")
	check("an offer on the screen", await until(func() -> bool: return g().hud.offers.size() == 1, 3.0), g().hud.offers)
	me().bot = {}
	await key(KEY_Y)
	await wait(0.4)
	await meet("answered 1")
	await wait(2.4)
	me().bot = {idle = true}; await eye_to_eye(other()); me().bot = {}
	await key(KEY_T)
	var t: Trade = g().hud.trade
	check("T opens the trade here too", t.visible)
	await press_on(t, "give", "wood"); await press_no(t, "give_by", 10, 2)
	await press_on(t, "want", "points", 2); await press_no(t, "want_by", 10, 3)
	check("no more than we have", t.deal == {"give": {"wood": g().have(me().id, "wood")}, "want": {"points": 320}}, t.deal)
	await press_on(t, "offer")
	await meet("answered 2")
	await wait(0.4)
	check("they said no", t._waiting <= 0.0 and not t._news_good, t._news)
	await press_on(t, "close")
	check("X closes it", not t.visible)
	await meet("rich")
	await meet("offered 3")
	check("a big offer on the screen", await until(func() -> bool: return g().hud.offers.size() == 1, 3.0), g().hud.offers)
	await wait(0.3); await snap("barter_rich_offer")
	await key(KEY_Y)
	await wait(0.4)
	await meet("answered 3")
	check("the pile arrived here", g().have(me().id, "wood") == 135456 and g().have(me().id, "stone") == 300, goods())
	await wait(0.3); await snap("barter_rich_after")
	await meet("end")

# ----------------------------------------------------- planks, doors, worn tools and guns change hands
func swap_host() -> void:
	await open_up(2)
	var pal := other()
	var a := me().arsenal
	await stand(-1.0, 79.0)
	for i: int in g().stats:
		g().stats[i].points = 1000; g().stats[i].wood = 100; g().stats[i].stone = 100; g().stats[i].metal = 40
	g()._dirty = true
	g().give_item(1, "plank_stone", 7); g().give_item(1, "door_metal", 2); g().give_item(1, "turret", 1)
	a.give("shotgun", 3); a.guns.shotgun.clip = 2; a.guns.shotgun.spare = 11
	a.give("smg", 2)
	await meet("stocked")
	await wait(1.8)                              # they tell each other once a second
	await same("bags", bags(), "join")
	check("the friend's gun and worn axe are known here", g().have(pal.id, "smg") == 1 and g().condition(pal.id, "axe_wood", 1) == [33], g().kits)
	await eye_to_eye(pal); me().bot = {}
	await key(KEY_T)
	var t: Trade = g().hud.trade
	check("the panel is open", t.visible)
	await move_to(glass(t, t.cell("give", "shotgun").rect.get_center())); await wait(0.2); await snap("swap_empty")
	# three slabs and a door for 250 points
	await press_on(t, "give", "plank_stone", 2); await press_no(t, "give_by", 1); await press_on(t, "give", "door_metal")
	await press_on(t, "want", "points", 5); await press_no(t, "want_by", 10, 2)
	check("three slabs and a door for 250 points", t.deal == {"give": {"plank_stone": 3, "door_metal": 1}, "want": {"points": 250}}, t.deal)
	await press_on(t, "give", "wood"); await press_on(t, "give", "torch" if t.cell("give", "torch") else "plank_wood")
	await press_on(t, "give", "turret")
	check("four things fit on the table, a fifth doesn't", t.deal.give.size() == 4 and not t.deal.give.has("turret"), [t.deal, t._news])
	await snap("swap_full")
	await press_no(t, "give_on", 3, 1, MOUSE_BUTTON_RIGHT); await press_no(t, "give_on", 2, 1, MOUSE_BUTTON_RIGHT)
	await move_to(glass(t, t.cell("want", "smg").rect.get_center())); await wait(0.2); await snap("swap_panel")
	await press_on(t, "offer"); await wait(0.4); await snap("swap_waiting")
	await meet("slabs offered"); await meet("slabs taken"); await wait(0.5)
	check("they changed hands", g().count(1, "plank_stone") == 4 and g().count(1, "door_metal") == 1 and g().count(pal.id, "plank_stone") == 3 and g().count(pal.id, "door_metal") == 1 and g().points(1) == 1250 and g().points(pal.id) == 750, [bags(), goods()])
	check("and left the backpack", me().pack.count("plank_stone") == 4, me().pack.counts)
	await same("bags 1", bags(), "join")
	await until(func() -> bool: return not t.visible, 3.0)
	# with the panel open the friend's offer lies on top of it, here it is a click that takes it
	await key(KEY_T)
	await press_on(t, "give", "metal")
	await meet("panel open")
	check("an offer on top of the panel", await until(func() -> bool: return t._top.has_area(), 6.0), g().hud.offers)
	await click_on(t, t.cell("yes").rect.get_center())
	check("no answer by accident right after it popped up", g().hud.offers.size() == 1)
	await wait(0.7); await snap("swap_on_top")
	await press_on(t, "yes"); await wait(0.6)
	await meet("axe given"); await wait(0.4)
	check("a worn axe stays worn", me().pack.count("axe_wood") == 2 and a.wear.get("axe_wood") == [33] and a.edge("axe_wood") < 0.42, [me().pack.counts, a.wear])
	await same("bags 2", bags(), "join")
	await until(func() -> bool: return not t.visible, 3.0)
	# a gun goes with its level and what is left in it, for a pickaxe
	await grab("shotgun", 1); me().bot = {}
	await key(KEY_T)
	await press_on(t, "give", "shotgun"); await press_on(t, "want", "pickaxe_wood")
	await snap("swap_gun")
	await press_on(t, "offer")
	await meet("gun offered"); await meet("gun taken"); await wait(0.5)
	check("the gun is gone, from the hand as well", not a.has("shotgun") and not me().pack.slots.has("shotgun") and me().pack.slots[Pack.HAND + 1] == "", me().pack.slots)
	check("two pickaxes now", me().pack.count("pickaxe_wood") == 2, me().pack.counts)
	await same("bags 3", bags(), "join")
	await until(func() -> bool: return not t.visible, 3.0)
	# nobody carries two of the same gun, but two of the same kind can be swapped
	await key(KEY_T)
	await press_on(t, "give", "smg"); await wait(0.1)
	check("no second one for somebody who has it", not t._ready_to_go() and g().hud.trade_words(t._hitch()) == "Buzz Bee: Joiner already has one", g().hud.trade_words(t._hitch()) if not t._hitch().is_empty() else "no trouble?")
	await snap("swap_has_one")
	await press_on(t, "want", "smg")
	check("one for the other is fine", t._ready_to_go(), t._hitch())
	await press_on(t, "offer")
	await meet("same gun offered"); await meet("same gun taken"); await wait(0.5)
	check("our level two for a level one", a.level("smg") == 1 and me().pack.slots.count("smg") == 1, a.guns)
	await same("bags 4", bags(), "join")
	await until(func() -> bool: return not t.visible, 3.0)
	# taking it back
	await key(KEY_T)
	await press_on(t, "give", "wood", 3); await press_on(t, "offer"); await wait(0.3)
	check("waiting", t._waiting > 0.0)
	await meet("offer out")
	await meet("offer seen")
	await press_on(t, "offer"); await wait(0.3)
	await meet("taken back")
	check("not waiting any more", t._waiting <= 0.0 and g().offers.is_empty(), g().offers)
	await press_on(t, "close")
	# what the host does not go along with, whatever a client sends
	for bad_one: Array in [[{"pistol": 1}, {}], [{"nonsense": 5}, {}], [{"wood": -5}, {}], [{"wood": 1.5}, {}], [{}, {}], [{"wood": 1, "stone": 1, "metal": 1, "points": 1, "plank_wood": 1}, {}], [{7: 7}, {}]]:
		g().ask_trade.rpc_id(1, pal.id, bad_one[0], bad_one[1])
	await wait(0.2)
	check("nonsense goes nowhere", g().offers.is_empty(), g().offers)
	g().hud.toasts.clear()
	g().give_item(pal.id, "plank_wood", 200)
	g().ask_trade.rpc_id(1, pal.id, {"plank_wood": 1}, {}); await wait(0.3)
	check("nobody can carry more than 99", g().offers.is_empty() and not g().hud.toasts.is_empty() and g().hud.toasts.back().text == "Wood Plank: Joiner can't carry that many", g().hud.toasts)
	# an answer to an offer that has been replaced meanwhile
	g().ask_trade.rpc_id(1, pal.id, {"wood": 10}, {}); g().ask_trade.rpc_id(1, pal.id, {}, {"wood": 10}); await wait(0.3)
	await meet("two offers"); await meet("old one answered"); await wait(0.3)
	check("a late yes does not count for the new offer", g().offers.size() == 1 and g().have(1, "wood") == 100, [g().offers, goods()])
	# somebody who owns everything there is
	for item: String in Parts.ITEMS.keys() + Weapons.TOOLS.keys(): g().give_item(1, item, 5)
	for id: String in Weapons.ORDER: if not a.has(id): a.give(id, 1 + randi() % 5)
	a.wear["axe_metal"] = [120]; a.wear["pickaxe_stone"] = [20, 90]
	g().stats[1].points = 1234567; g().stats[1].wood = 123456; g()._dirty = true
	me().bot = {idle = true}; await eye_to_eye(pal); me().bot = {}
	await key(KEY_T)
	await until(func() -> bool: return t._stock.give.size() > 35, 3.0)
	# across all the pages with the arrows
	var odd := []; var seen := []; var tall := t.panel.size.y
	check("starts on the first of three pages", t.page.give == 0 and t._pages("give") == 3 and t._pages("want") == 1 and t.cell("want_go") == null, [t.page, t._stock.give.size()])
	await press_no(t, "give_go", -1)
	check("nothing before the first page", t.page.give == 0, t.page)
	for k in t._pages("give"):
		if k > 0: await press_no(t, "give_go", 1)
		if t.page.give != k or t.panel.size.y != tall: odd.append(["page", t.page.give, k, t.panel])
		for c in t.cells:
			if c.kind in ["yes", "no"]: continue
			if not t.panel.encloses(c.rect): odd.append([c.kind, c.id, "outside"])
			if c.kind == "give" and not c.id in Game.GOODS:
				seen.append(c.id)
				if c.rect.size.x < 80.0: odd.append([c.id, "small"])
			for d in t.cells:
				if d != c and not d.kind in ["yes", "no"] and c.rect.grow(-1.0).intersects(d.rect): odd.append([c.kind, c.id, d.kind, d.id])
		await wait(0.25); await snap("swap_page_%d" % (k + 1))
	check("all %d things are on one of the pages" % seen.size(), seen == t._stock.give and seen.size() == Parts.ITEMS.size() + Weapons.TOOLS.size() + Weapons.ORDER.size() - 1 and odd.is_empty() and t.panel.position.y > 0.0, [t.panel, odd])
	await press_no(t, "give_go", 1)
	check("nothing after the last one", t.page.give == 2, t.page)
	await wheel(t, "give", -1); var once: int = t.page.give
	await wheel(t, "give", -1); await wheel(t, "give", -1); await wheel(t, "want", 1)
	check("the wheel turns them too, one page a notch", once == 1 and t.page == {"give": 0, "want": 0}, [once, t.page])
	# the arrow keys get there as well
	t._walking = true; t._point(t.cell("give", seen[4])); t._at = t.over.rect.get_center()
	await key(KEY_RIGHT); var on_arrow: bool = t.over.kind == "give_go"
	await key(KEY_ENTER); await key(KEY_LEFT)
	check("keys: right from the last square is the arrow, Enter turns the page", on_arrow and t.page.give == 1 and t.over.kind == "give" and t.over.id in seen.slice(15, 30), [on_arrow, t.page, t.over.kind, t.over.id])
	for k: String in ["points", "shotgun" if not g().have(pal.id, "shotgun") else "minigun", "axe_metal", "vendor"]: await press_on(t, "give", k)
	shifted = true; await press_no(t, "give_on", 0); await press_no(t, "give_by", 10, 9); shifted = false
	for k: String in ["wood", "smg", "plank_wood", "grenade"]: await press_on(t, "want", k)
	await leaf_to(t, "give", "vendor"); await move_to(glass(t, t.cell("give", "vendor").rect.get_center())); await wait(0.3)
	await snap("swap_all")
	check("what lies on the table stays there on every page", t.deal.give.size() == 4 and t.deal.want.size() == 4, t.deal)
	check("no swap of a gun both have for something else", not t._ready_to_go(), t._hitch())
	await press_no(t, "want_on", 1, 1, MOUSE_BUTTON_RIGHT); await press_on(t, "want", "door_wood")
	await press_on(t, "offer")
	await meet("big one"); await meet("big one seen")
	await meet("end")

func swap_join() -> void:
	await call_in()
	await stand(-2.4, 76.8)
	var a := me().arsenal
	a.wear["axe_wood"] = [33]
	a.give("smg", 1)
	await meet("stocked")
	await wait(1.8)
	await same("bags", bags(), "host")
	await meet("slabs offered")
	check("an offer with things in it", await until(func() -> bool: return g().hud.offers.size() == 1, 3.0) and g().hud.offers[0].give == {"plank_stone": 3, "door_metal": 1}, g().hud.offers)
	await wait(0.3); await snap("swap_offer")
	me().bot = {}; await key(KEY_Y); await wait(0.4)
	await meet("slabs taken"); await wait(0.5)
	check("slabs and a door in the backpack", me().pack.count("plank_stone") == 3 and me().pack.count("door_metal") == 1 and me().pack.slots.has("plank_stone") and me().pack.slots.has("door_metal"), me().pack.counts)
	await same("bags 1", bags(), "host")
	await meet("panel open")
	me().bot = {idle = true}; await eye_to_eye(other()); me().bot = {}
	await key(KEY_T)
	var t: Trade = g().hud.trade
	await press_on(t, "give", "axe_wood"); await wait(0.1)
	await snap("swap_axe")
	await press_on(t, "offer")
	await meet("axe given"); await wait(0.4)
	check("our axe is gone, from the hand as well", me().pack.count("axe_wood") == 0 and me().pack.slots[Pack.HAND + 1] == "", me().pack.slots)
	await same("bags 2", bags(), "host")
	await until(func() -> bool: return not t.visible, 3.0)
	await meet("gun offered")
	await until(func() -> bool: return g().hud.offers.size() == 1, 3.0)
	await wait(0.3); await snap("swap_gun_offer")
	await key(KEY_Y); await wait(0.4)
	await meet("gun taken"); await wait(0.5)
	check("a Boomstick III with thirteen shots", a.guns.get("shotgun") == {level = 3, clip = 2, spare = 11} and me().pack.slots.has("shotgun"), a.guns)
	await same("bags 3", bags(), "host")
	await grab("shotgun", 0); me().bot = {idle = true}
	await click(0, 0.3); await click(0, 0.3)
	check("and it shoots", a.guns.shotgun.clip < 2, a.guns.shotgun)
	a.guns.shotgun.clip = 2; a.guns.shotgun.spare = 11
	me().bot = {}
	await meet("same gun offered")
	await until(func() -> bool: return g().hud.offers.size() == 1, 3.0)
	await key(KEY_Y); await wait(0.4)
	await meet("same gun taken"); await wait(0.5)
	check("a level two for our level one", a.level("smg") == 2 and me().pack.slots.count("smg") == 1, a.guns)
	await same("bags 4", bags(), "host")
	await meet("offer out")
	check("an offer is here", await until(func() -> bool: return g().hud.offers.size() == 1, 3.0))
	await meet("offer seen")
	await meet("taken back")
	check("and gone again", g().hud.offers.is_empty(), g().hud.offers)
	await meet("two offers")
	check("only the newest one is on the screen", g().hud.offers.size() == 1 and g().hud.offers[0].want == {"wood": 10}, g().hud.offers)
	g().answer_trade.rpc_id(1, 1, int(g().hud.offers[0].no) - 1, true)
	await meet("old one answered")
	await meet("big one")
	check("four things on both sides", await until(func() -> bool: return g().hud.offers.size() == 1 and g().hud.offers[0].give.size() == 4 and g().hud.offers[0].want.size() == 4, 3.0), g().hud.offers)
	await wait(0.4); await snap("swap_big_offer")
	g().stats[me().id].wood = 3; await wait(0.2); await snap("swap_poor_offer")
	g()._dirty = true; await key(KEY_N)
	# through the pages of a friend who owns everything
	me().bot = {idle = true}; await eye_to_eye(other()); me().bot = {}
	await key(KEY_T)
	check("three pages on the friend's side, one on ours", t.visible and t._pages("want") == 3 and t._pages("give") == 1, [t._stock.want.size(), t._stock.give.size()])
	await press_on(t, "want", "turret"); var there: int = t.page.want
	await press_on(t, "want", "door_metal"); await press_on(t, "want", "points", 3)
	await press_on(t, "give", "plank_wood", 5)
	check("things from two of their pages are on the table", there == 2 and t.page == {"give": 0, "want": 1} and t.deal == {"give": {"plank_wood": 5}, "want": {"turret": 1, "door_metal": 1, "points": 30}}, [there, t.page, t.deal])
	await wait(0.3); await snap("swap_their_pages")
	await press_on(t, "close")
	await meet("big one seen")
	await meet("end")

# ------------------------------------------------------------------------ holiday snaps
func snap(n: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args.get("shots", out), n])

func photo_host() -> void:
	await open_up(2)
	var pal := other()
	await meet("in")
	rich(5000, 100)
	await stand(-3.2, 79.5)
	me().yaw = -0.55; me().pitch = -0.04
	await meet("posed")
	await wait(1.0)
	await snap("mp_friend")
	line_up(4, 71.0)
	await wait(0.3)
	await meet("targets")
	for i in 3:
		await wait(0.28)
		await snap("mp_shoot%d" % i)
	await meet("shot")
	g().horde.clear()
	await meet("downing")
	await until(func() -> bool: return pal.life == Player.DOWN, 5.0)
	me().put(pal.global_position + Vector3(-1.5, 0.05, 1.9)); me().yaw = -0.6
	await wait(1.4)
	await snap("mp_down")
	g()._set_phase.rpc(Game.NIGHT, 2, 0.0)
	await wait(0.4)
	me()._mercy = 0.0; me().ducks = 0
	me().ouch(9999.0, me().global_position + Vector3(1, 0, 0), 1.0)
	await until(func() -> bool: return g().phase == Game.OVER, 12.0)
	await wait(2.6)
	await snap("mp_results")
	await meet("end")

func photo_join() -> void:
	await call_in()
	await meet("in")
	await stand(-0.6, 75.2)
	me().yaw = 0.4
	g().ask_buy.rpc_id(1, "gun", "rifle", 0)
	await until(func() -> bool: return me().arsenal.has("rifle"), 3.0)
	await wait(0.6)
	await meet("posed")
	await meet("targets")
	for go in 6:
		if g().horde.zombies.is_empty(): break
		await aim(g().horde.zombies[go % g().horde.zombies.size()].middle())
		me().bot = {"idle": true, "fire": true, "fire!": true}
		await wait(0.22)
		me().bot = {idle = true}
	await meet("shot")
	me()._mercy = 0.0; me().ducks = 0
	me().ouch(9999.0, me().global_position + Vector3(2, 0, 0), 1.0)
	await meet("downing")
	await meet("end")
