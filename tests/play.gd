# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends "res://tests/base.gd"
## Plays scripted scenes through the real game and takes pictures.
##   test=play do=menu,wardrobe,... out=/tmp/dir

func do_menu() -> void:
	await shot("menu")

func do_wardrobe() -> void:
	main.menu._open_wardrobe(); await wait(1.4); await shot("wardrobe"); main.menu._close_sheet()

func do_settings() -> void:
	main.menu._open_settings(); await wait(0.3); await shot("settings"); main.menu._close_sheet()

func do_host() -> void:
	main.menu._open_host(); await wait(0.3); await shot("host"); main.menu._close_sheet()

func do_join() -> void:
	main.menu._open_join(); await wait(0.3); await shot("join"); main.menu._close_sheet()

func do_credits() -> void:
	main.menu._open_credits(); await wait(0.3); await shot("credits"); main.menu._close_sheet()

func do_day() -> void:
	await wait(2.0); await shot("day")
	await wait(3.0); await shot("day2")

func do_walk() -> void:
	var p := me().global_position
	me().bot = {move = Vector2(0, 1)}
	await wait(1.0)
	print("walked ", p.distance_to(me().global_position))
	me().bot = {move = Vector2(0, 1), sprint = true}
	await wait(0.6); await shot("sprint")
	me().bot = {idle = true}

# --------------------------------------------------------------------------------- fights
func do_fight() -> void:
	quiet()
	await stand(-1.5, 79, 0.0)
	var a := spawn(Foes.WALKER, Vector3(-2.4, 0, 73.6))
	var b := spawn(Foes.WALKER, Vector3(-0.6, 0, 72.4))
	var c := spawn(Foes.WALKER, Vector3(1.0, 0, 74.0))
	await wait(0.8)
	await shot("fight0")
	await aim(a.head_at())
	print("on head: ", me().sight_foe == a, " ", me().sight_foe.ray(me().cam.global_position, -me().cam.global_basis.z, 99.0) if me().sight_foe else {})
	await pull()
	await wait(0.12)
	await shot("fight_head")
	print("a alive ", a.alive(), " hp ", a.hp, " lost ", a.lost)
	if a.alive():
		await aim(a.head_at()); await pull(); await wait(0.1)
		print("second: a alive ", a.alive(), " lost ", a.lost)
	await wait(0.35)
	await shot("fight_head2")
	for i in 3:
		await aim(b.bone_at(Zombie.SHIN_L) - Vector3(0, 0.1, 0))
		await pull(); await wait(0.1)
	print("leg off: ", b.lost, " crawling ", b.crawling, " alive ", b.alive(), " hp ", b.hp, "/", b.max_hp)
	await shot("fight_leg")
	b.pace_want = 1.6
	await wait(1.3)
	await aim(b.middle())
	await shot("fight_crawl")
	for i in 3:
		await aim(c.bone_at(Zombie.FORE_R))
		await pull(); await wait(0.12)
	print("arm: ", c.lost, " alive ", c.alive())
	await shot("fight_arm")
	print("points ", g().points(1), " kills ", g().stats[1].kills, " heads ", g().stats[1].heads)
	await wait(0.6)

func do_bat() -> void:
	quiet()
	await stand(-1.5, 79, 0.0)
	var a := spawn(Foes.WALKER, Vector3(-1.4, 0, 77.4))
	await wait(0.3)
	me().bot["melee!"] = true
	await wait(0.22); await shot("bat1")
	await wait(0.2); await shot("bat2")
	print("bat: alive ", a.alive(), " hp ", a.hp)

func do_guns() -> void:
	quiet()
	await stand(-1.5, 79, 0.0)
	var list := Weapons.ORDER.duplicate()
	for id: String in list:
		me().arsenal.give(id)
	for id: String in list:
		if args.has("gun") and args.gun != id: continue
		me().arsenal.pick(id)
		var row := []
		for i in 5: row.append(spawn(Foes.WALKER, Vector3(-3.6 + i * 1.0, 0, 73.5 - i % 2)))
		await wait(0.5)
		await aim(row[2].middle())
		if id == "minigun":
			me().bot = {"idle": true, "fire": true}; await wait(0.8)
		else:
			me().bot = {"idle": true, "fire": true, "fire!": true}
		await wait(0.05 if id not in ["flamer"] else 0.5)
		await shot("gun_" + id)
		await wait(0.5)
		me().bot = {idle = true}
		var left := 0
		for z: Zombie in row:
			if z.alive(): left += 1
		print(id, " alive after half a second: ", left, " clip ", me().arsenal.guns[id].clip)
		g().horde.clear()
		await wait(0.2)

func do_drum() -> void:
	quiet()
	var d := g().loot.drums[0]
	var at: Vector3 = d.at
	var from := at + Vector3(9, 0, 0)
	for a in 32:
		var q := at + Vector3(cos(a * 0.2), 0, sin(a * 0.2)) * 9.0
		var h := Island.data.height(q.x, q.z)
		if absf(h - at.y) > 0.6: continue
		var r := PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 1.4, q.z), at + Vector3(0, 0.6, 0), 3)
		var hit := g().get_world_3d().direct_space_state.intersect_ray(r)
		if hit and hit.collider == d.body:
			from = Vector3(q.x, h, q.z); break
	await stand(from.x, from.z, 0.0)
	var w := spawn(Foes.WALKER, at + (from - at).normalized() * 2.0 + Vector3(0.8, 0, 0.8))
	await aim(at + Vector3(0, 0.6, 0))
	await wait(0.4)
	if me().sight and me().sight.collider != d.body:
		for a in 40:
			var q := at + Vector3(cos(a * 0.16), 0, sin(a * 0.16)) * 7.0
			if absf(Island.data.height(q.x, q.z) - at.y) > 0.8: continue
			me().put(Vector3(q.x, Island.data.height(q.x, q.z) + 0.05, q.z))
			await aim(at + Vector3(0, 0.6, 0)); await get_tree().process_frame
			if me().sight and me().sight.collider == d.body: break
		w.position = at + (me().global_position - at).normalized() * 1.6 + Vector3(0.7, 0, 0.7)
	print("aiming at ", me().sight.collider if me().sight else null)
	for i in 6:
		if d.there: await pull(); await wait(0.3); print("  drum hp ", d.get("hp"), " clip ", me().arsenal.guns.pistol.clip)
	await shot("drum")
	await wait(0.5)
	print("drum there: ", d.there, " zombie alive ", w.alive())

func do_perf() -> void:
	quiet()
	await stand(-1.5, 79, 0.0)
	await gauge("yard", 3.0)
	g().hud.visible = false
	await gauge("no hud", 2.0)
	g().hud.visible = true
	for i in 30:
		var a := i * 0.4
		var z := spawn(Foes.WALKER if i % 4 else Foes.RUNNER, Vector3(-1.5 + sin(a) * (6 + i % 5), 0, 70.0 + cos(a) * 5.0), false)
	for round_n in 2:
		for z in g().horde.zombies: z.body.lod_bias = 1.0
		await gauge("30 zombies", 2.0)
		for z in g().horde.zombies: z.body.lod_bias = 0.45
		await gauge("  coarser", 2.0)
	await shot("crowd")
	for z in g().horde.zombies: z.body.lod_bias = 1.0
	await shot("crowd_fine")
	for z in g().horde.zombies: z.visible = false
	await gauge("  hidden", 2.0)
	for z in g().horde.zombies: z.visible = true; z.body.material_override = load("res://materials/toon_far.tres")
	await gauge("  no lines", 2.0)
	g().horde.clear()
	await house(0, 5)
	await stand(-1.5, 79, PI)
	await gauge("facing house", 2.0)
	big_base(8, 5)
	await wait(0.3); await shot("village")
	await gauge("a big base", 2.0)
	grid().clear()

func do_costs() -> void:
	quiet()
	await stand(-1.5, 79, 0.0)
	var n := int(args.get("n", "40"))
	for i in n:
		var a := i * 0.4
		spawn([Foes.WALKER, Foes.WALKER, Foes.RUNNER, Foes.SPITTER, Foes.BRUTE][i % 5], Vector3(-1.5 + sin(a) * (6 + i % 7), 0, 68.0 + cos(a) * 7.0), false).cool = 5.0
	await wait(1.0)
	var h := g().horde
	var eye := me().cam.global_position
	var ahead := -me().cam.global_basis.z
	var list := g().living()
	clock_it("horde whole", 20, func() -> void: h._process(0.001))
	clock_it("simulate", 20, func() -> void: h._simulate(0.001))
	clock_it("animate all", 20, func() -> void:
		for z in h.zombies: z.animate(0.001, eye, ahead))
	clock_it("pose all", 20, func() -> void:
		for z in h.zombies: z._pose())
	clock_it("separate", 20, func() -> void: h._separate())
	clock_it("step all", 20, func() -> void:
		for z in h.zombies: h._step(z, 0.001, list))
	clock_it("think all", 20, func() -> void:
		for z in h.zombies: z.think = 9.0; h._think(z, list))
	clock_it("player frame", 20, func() -> void: me()._process(0.001))
	clock_it("player look", 20, func() -> void: me()._look())
	clock_it("player focus", 20, func() -> void: me()._find_focus())
	clock_it("player physics", 20, func() -> void: me()._physics_process(0.001))
	clock_it("rig", 20, func() -> void: me().rig._process(0.001))
	clock_it("fx", 20, func() -> void: g().fx._process(0.001))
	clock_it("loot", 20, func() -> void: g().loot._process(0.001))
	clock_it("grid", 20, func() -> void: g().grid._process(0.001))
	clock_it("game", 20, func() -> void: g()._process(0.001))
	clock_it("hud", 20, func() -> void: g().hud._process(0.001))
	clock_it("island", 20, func() -> void: Island.current._process(0.001))

func do_pause() -> void:
	quiet()
	g().hud.pause(); await wait(0.3); await shot("pause")
	print("paused ", get_tree().paused)
	g().hud.panel._open_settings(); await wait(0.3); await shot("pause_settings")
	g().hud.resume(); await wait(0.2)

func do_map() -> void:
	quiet()
	for i in 5: spawn(Foes.WALKER, Vector3(-10 + i * 6.0, 0, 50.0))
	g().hud.map_open = true; await wait(0.3); await shot("map")
	g().hud.map_open = false; g().horde.clear(); await wait(0.2)

func do_results() -> void:
	me()._mercy = 0.0
	me().ouch(60.0, me().global_position + Vector3(2, 0, 0), 3.0)
	await wait(0.15); await shot("hurt")
	me()._mercy = 0.0
	me().ducks = 0
	me().ouch(9999.0, me().global_position + Vector3(2, 0, 0), 3.0)
	await wait(0.8); await shot("down")
	print("life ", me().life, " phase ", g().phase)
	await wait(3.2)
	print("phase after ", g().phase, " result ", g().result)
	await wait(2.4); await shot("results")
	g().begin(); await wait(0.6)
	print("again: phase ", g().phase, " points ", g().points(1), " life ", me().life, " panel ", g().hud.panel)

## An evening and a night at a house of our own: from outside, from inside, and with company.
func do_home() -> void:
	quiet()
	await house(int(args.get("mat", "0")), 5)
	for x: float in [-4.5, 4.5]: put("torch", 0, x, 94.5)
	put("turret", 1, 0.0, 96.5)
	await stand(-8.5, 101.0, 0.62)
	await shot("home_day")
	g()._set_phase.rpc(Game.NIGHT, 5, 0.0)
	Island.current.change_look("night", 0.01)
	await wait(1.2)
	for i in 9: spawn([0, 1, 0, 3, 0, 4, 0, 1, 0][i], Vector3(-7.0 + i * 1.9, 0, 98.0 - (i % 3) * 1.4), i % 2 == 0)
	await wait(0.8)
	await shot("home_night")
	me().put(Vector3(-2.0, 4.1, 86.2)); me().yaw = PI + 0.35; me().pitch = -0.05
	await wait(1.6)
	await shot("home_inside")
	await gauge("night inside", 2.0)
	g().horde.clear(); grid().clear()
	Island.current.change_look("day", 0.01)

## Close-ups of the survivor with every gun, standing and aiming.
func do_hold() -> void:
	quiet()
	await stand(-1.5, 79, 0.0)
	for id: String in Weapons.ORDER: me().arsenal.give(id)
	var tiles: Array[Image] = []
	for id: String in Weapons.ORDER:
		me().arsenal.pick(id)
		for pose in 2:
			me().bot = {"idle": true, "aim": pose == 1}
			await wait(0.42)
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			tiles.append(im.get_region(Rect2i(330 if me().side > 0.0 else 570, 230 if pose == 0 else 200, 380, 380)))
	me().bot = {idle = true}
	var sheet := Image.create(380 * 5, 380 * 4, false, tiles[0].get_format())
	for i in tiles.size():
		sheet.blit_rect(tiles[i], Rect2i(0, 0, 380, 380), Vector2i((i / 2 % 5) * 380, (i / 10 * 2 + i % 2) * 380))
	sheet.save_png(out + "/hold.png")

## What the two hands look like together, from where the player sees it.
func do_grips() -> void:
	quiet()
	await stand(-1.5, 79, 0.0)
	for id: String in ["smg", "rifle", "shotgun", "zapper"]: me().arsenal.give(id)
	for item: String in ["axe_metal", "pickaxe_stone", "plank_stone", "door_metal"]: g().give_item(1, item, 3)
	await wait(0.2)
	var tiles: Array[Image] = []
	# left, right, chosen hand, aiming, what to press
	for row: Array in [["pistol", "axe_metal", 0, false], ["pistol", "axe_metal", 1, false], ["pistol", "axe_metal", 1, true], ["pistol", "axe_metal", 1, false, "fire2!"],
			["pistol", "", 0, false], ["pistol", "", 0, true], ["rifle", "", 0, false], ["rifle", "", 0, true],
			["smg", "shotgun", 0, false], ["smg", "shotgun", 1, true], ["axe_metal", "pickaxe_stone", 0, false], ["axe_metal", "pickaxe_stone", 1, false, "fire2!"],
			["plank_stone", "pickaxe_stone", 0, false], ["door_metal", "zapper", 1, false], ["", "", 0, false, "fire!"], ["", "rifle", 0, true]]:
		for h in 2:
			var item: String = row[h]
			var at := Pack.HAND + h
			if me().pack.slots[at] == item: continue
			if item == "": me().pack.swap(at, me().pack.free_slot())
			else: me().pack.swap(me().pack.slots.find(item), at)
		await wait(0.1)
		me().arsenal.sel = row[2]
		for h in me().arsenal.hands: h.wait = false
		me().bot = {"idle": true, "aim": row[3]}
		await wait(0.75)
		if row.size() > 4: me().bot[row[4]] = true; await wait(0.2)
		await RenderingServer.frame_post_draw
		tiles.append(get_viewport().get_texture().get_image().get_region(Rect2i(330 if me().side > 0.0 else 490, 200, 460, 420)))
	me().bot = {idle = true}
	var sheet := Image.create(460 * 4, 420 * 4, false, tiles[0].get_format())
	for i in tiles.size(): sheet.blit_rect(tiles[i], Rect2i(0, 0, 460, 420), Vector2i(i % 4 * 460, i / 4 * 420))
	sheet.save_png(out + "/grips.png")

# --------------------------------------------------------------------------- whole waves
## A simple stand-in player: turns to the nearest zombie, shoots, bats, keeps backing off.
func autoplay(secs: float, until: Callable, snap_every := 0.0, label := "auto") -> float:
	var t := 0.0
	var snap := snap_every
	var shots := 0
	while t < secs and not until.call():
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		if me() == null or me().life != Player.ALIVE:
			me().bot = {idle = true}
			continue
		var best: Zombie = null
		var bd := INF
		for z in g().horde.zombies:
			if z.act == Zombie.RISE: continue
			var d := z.position.distance_squared_to(me().global_position)
			if d < bd: bd = d; best = z
		var b := {"idle": true}
		if best:
			var aim_at := best.head_at() if best.has_part(Foes.HEAD) and bd > 9.0 else best.middle()
			var o := aim_at - me().cam.global_position
			var y := atan2(-o.x, -o.z)
			me().yaw = lerp_angle(me().yaw, y, 1.0 - exp(-14.0 * dt))
			me().pitch = lerpf(me().pitch, atan2(o.y, Vector2(o.x, o.z).length()), 1.0 - exp(-14.0 * dt))
			if me().sight_foe:
				b["fire"] = true
				b["fire!"] = true
			if bd < 6.0: b["melee!"] = true
			if bd < 30.0: b["move"] = Vector2(0.25, -0.8)
		me().bot = b
		if snap_every > 0.0:
			snap -= dt
			if snap <= 0.0:
				snap = snap_every
				await shot("%s%d" % [label, shots])
				shots += 1
	me().bot = {idle = true}
	return t

func do_night() -> void:
	var w := int(args.get("wave", "1"))
	for id: String in String(args.get("own", "")).split("+", false): me().arsenal.give(id); me().arsenal.pick(id)
	if args.has("god"): me().max_hp = 9999.0; me().hp = 9999.0
	g()._set_phase.rpc(Game.NIGHT, w, 0.0)
	await stand(float(args.get("x", "-1.5")), float(args.get("z", "76")), 0.0)
	me()._mercy = 0.0
	var secs := await autoplay(float(args.get("secs", "60")), func() -> bool: return g().phase != Game.NIGHT, float(args.get("every", "6")), "night")
	print("night %d: phase %d after %.0f s  left %d/%d  hp %.0f  stats %s" % [w, g().phase, secs, g().foes_left, g().foes_total, me().hp, g().stats[1]])
	await wait(1.0); await shot("night_end")
	if args.has("gauge"): await gauge("night", 1.0)

func do_bag() -> void:
	quiet(); rich(12345, 88)
	await stand(-1.5, 79, PI)
	for id: String in ["revolver", "smg", "shotgun", "rifle", "sniper", "flamer", "launcher", "minigun", "zapper"]: me().arsenal.give(id)
	me().ducks = 2
	me().arsenal.pick("rifle")
	g().insta_kill = 12.0; g().double_up = 18.0
	await wait(0.5); await shot("bag")
	g().insta_kill = 0.0; g().double_up = 0.0

func do_use() -> void:
	rich(); quiet()
	grid().clear(); await house(0, 0)
	var gr := grid()
	var home := Vector3(HOUSE.get_center().x, 0, HOUSE.get_center().y)
	var win := parts("window")[0]
	var door := parts("door")[0]
	var wall := parts("wall")[0]
	# planks on a window
	await face(Vector3(win.centre().x, win.position.y, win.centre().z), 1.2, home)
	print("focus: ", me().focus.get("text", "nothing"))
	me().bot = {"idle": true, "interact": true, "interact!": true}
	await wait(0.8); await shot("use_board")
	print("holding: ", me().held)
	await wait(1.1)
	me().bot = {"idle": true}
	print("planks on the window: ", win.planks, "  points for it: ", g().stats[1].score)
	await wait(0.3); await shot("use_boarded")
	gr.damage(win, 150.0); await wait(0.2)
	print("planks after a thump: ", win.planks)
	# a broken wall
	gr.damage(wall, wall.max_hp * 0.6); await wait(0.2)
	await face(Vector3(wall.centre().x, wall.position.y, wall.centre().z), 1.2, home)
	print("focus: ", me().focus.get("text", "nothing"), "  hp ", wall.hp)
	var had := g().have(1, "wood")
	await hold_e(1.2)
	print("wall hp ", wall.hp, "/", wall.max_hp, "  wood ", had - g().have(1, "wood"))
	# the door
	await face(Vector3(door.centre().x, door.position.y, door.centre().z), 1.3, home)
	print("focus: ", me().focus.get("text", "nothing"))
	for i in 2:
		me().bot = {"idle": true, "interact": true, "interact!": true}
		await wait(0.1)
		me().bot = {"idle": true}
		await wait(0.7)
		print("door open: ", door.open)
		if i == 0: await shot("use_door")
	# boxes
	var seen := {}
	for i in g().loot.boxes.size():
		var b: Dictionary = g().loot.boxes[i]
		if seen.has(b.kind): continue
		seen[b.kind] = true
		await face(b.at, 1.3)
		print("focus: ", me().focus.get("text", "nothing"))
		await hold_e(0.3 if b.kind == "crate" else 1.0)
		await wait(0.4); await shot("use_" + b.kind)
		print(b.kind, " open: ", b.open)
	gr.damage(wall, 99999.0); await wait(0.3)
	grid().clear()

func do_traps() -> void:
	rich(); quiet()
	grid().clear()
	await stand(-1.5, 76, 0.0)
	for a: Array in [["spikes", -5.0, 72.0], ["wire", -1.5, 72.0], ["mine", 3.5, 71.0]]:
		put(a[0], 0, a[1], a[2])
	await wait(0.4)
	for p: Piece in grid().pieces.values().duplicate():
		var kind: String = p.kind
		var z := spawn(Foes.WALKER, p.centre())
		z.position.y = p.position.y
		var hp := z.hp
		await wait(0.9 if kind != "mine" else 0.4)
		print(kind, ": zombie hp %.0f -> %.0f  slowed %.2f  alive %s  trap left %s" % [hp, z.hp, z.get_meta("slow", 0.0), z.alive(), is_instance_valid(p) and not p.is_queued_for_deletion()])
		ok(z.hp < hp or z.get_meta("slow", 0.0) > 0.0, kind + " works")
		if kind == "wire": await shot("traps")
		g().horde.clear(); await wait(0.1)
	var t := put("turret", 0, 1.0, 74.0)
	await wait(0.3)
	var z := spawn(Foes.WALKER, Vector3(-2, 0, 66), false)
	await wait(1.4); await shot("turret")
	ok(z.hp < z.max_hp, "the turret shoots", "zombie hp %.0f alive %s" % [z.hp, z.alive()])
	g().horde.clear(); grid().remove(t.id, false); await wait(0.4)
	# every material breaking
	for tier in 3:
		var p := put("wall", tier, -1.5 + 3.0 * tier, 75.0); await wait(0.3)
		g().horde._thump.rpc(p.centre(), Parts.TIERS[p.tier]); await wait(0.2)
		if tier == 1: await shot("crack")
		grid().damage(p, 1.0e6); await wait(0.1)
		if tier == 1: await shot("rubble")
		await wait(0.3)
	grid().clear()

func do_powers() -> void:
	quiet()
	await stand(-1.5, 79, 0.0)
	for i in 5: spawn(Foes.WALKER, Vector3(-4 + i, 0, 66))
	me().hp = 40.0
	for k: String in ["ammo", "health", "coin", "insta", "double", "max", "nuke"]:
		g().loot.drop(k, me().global_position + Vector3(0, 0, -3.0))
		await wait(0.5)
		if k == "insta": await shot("drop")
		me().put(me().global_position + Vector3(0, 0, -2.6)); await wait(0.35)
		me().put(me().global_position + Vector3(0, 0, 2.6))
		print(k, " still lying there: ", g().loot.drops.size(), "  hp %.0f insta %.0f double %.0f zombies %d points %d" % [me().hp, g().insta_kill, g().double_up, g().horde.count(), g().points(1)])
	await wait(0.4); await shot("nuke")
	g().loot.airdrop()
	await wait(0.6)
	var b: Dictionary = g().loot.boxes[g().loot.parcel]
	print("airdrop at ", b.at, " high ", b.high)
	b.high = 4.0
	var home := b.at + Vector3(7, 0, 7) as Vector3
	await stand(home.x, home.z, 0.0); await aim(b.at + Vector3(0, 2.5, 0)); await wait(0.1); await shot("airdrop")
	await wait(1.6)
	await face(b.at, 1.3); print("focus: ", me().focus.get("text", "nothing"))
	await hold_e(1.0); print("parcel open: ", b.open)
	await stand(-1.5, 79, 0.0)
	me().ducks = 1; me()._mercy = 0.0
	spawn(Foes.WALKER, Vector3(-1.5, 0, 76))
	me().ouch(9999.0, me().global_position + Vector3(2, 0, 0), 3.0)
	await wait(0.25); await shot("duck")
	print("duck: life ", me().life, " hp ", me().hp, " ducks ", me().ducks)
	g().horde.clear(); await wait(0.3)

## The special zombies, one after another, doing what they do best.
func do_zoo() -> void:
	quiet()
	for k: int in [Foes.RUNNER, Foes.SPITTER, Foes.BLOATER, Foes.BRUTE, Foes.BOSS]:
		g().horde._puddles.clear()
		await stand(-1.5, 79, 0.0)
		me().max_hp = 500.0; me().hp = 500.0; me()._mercy = 0.0
		var z := spawn(k, Vector3(-1.5, 0, 71.0), false)
		var t := 0.0
		while t < 6.0 and me().hp >= 500.0:
			await wait(0.1); t += 0.1
			if is_instance_valid(z): await aim(z.middle())
		print(Foes.DATA[k].name if Foes.DATA[k].has("name") else k, ": hurt me after %.1f s, hp %.0f" % [t, me().hp])
		await shot("zoo%d" % k)
		if z.alive(): g().horde.damage(z, Foes.BODY, 1.0e6, Vector3(0, 0, -1), 0, 1)
		await wait(0.9)
	me().max_hp = 100.0; me().hp = 100.0
	g().horde.clear(); await wait(0.2)

## Guns that need more than one shot to show everything they do.
func do_reloads() -> void:
	quiet()
	await stand(-1.5, 79, 0.0)
	for id: String in ["pistol", "shotgun", "zapper"]:
		me().arsenal.give(id); me().arsenal.pick(id); await wait(0.5)
		me().arsenal.guns[id].clip = 1 if id != "shotgun" else 4
		me().bot["reload!"] = true
		var t := 0.0
		while t < 3.0 and me().arsenal.guns[id].clip < Weapons.mag_size(id, 1): await wait(0.1); t += 0.1
		print("%s full again after %.1f s" % [id, t])
		await wait(0.3)
	for i in 3: spawn(Foes.WALKER, Vector3(-3.0 + i * 1.5, 0, 72.0))
	await wait(0.2); await aim(g().horde.zombies[1].middle())
	await pull(); await wait(0.3)
	print("zapper: zombies left ", g().horde.count())
	var gun: Dictionary = me().arsenal.guns.zapper
	gun.clip = 0; gun.spare = 0
	await pull(); await wait(0.4)
	print("dry, so now holding ", me().arsenal.gun)
	g().loot.ask_drum.rpc_id(1, 0, 500.0); await wait(0.5)
	g().horde.clear()

func do_sundown() -> void:
	quiet()
	me().hp = 18.0; me()._hurt_ago = -99.0
	g().left = 5.4
	await wait(3.0); await shot("sundown")
	print("seconds left %.1f" % g().left)
	await wait(3.0)
	print("phase ", g().phase)
	me().hp = 100.0

func do_move() -> void:
	quiet()
	await stand(-1.5, 72, 0.0)
	for i in 2:
		me().bot = {"move": Vector2(0.2, 1), "sprint": true, "jump!": true}; await wait(0.9)
	me().put(Vector3(-1.5, 4.1, 84)); me().bot = {"move": Vector2(0.4, 1)}; await wait(0.9)
	# out to where the ground meets the sea
	for r in range(60, 200):
		var y := Island.data.height(0, 60.0 + r)
		if y < -0.15:
			me().put(Vector3(0, 0.1, 60.0 + r)); break
	me().bot = {"move": Vector2(1, 0)}; await wait(1.0); await shot("wade")
	me().bot = {idle = true}

func do_music() -> void:
	for n: String in ["music_menu", "music_day", "music_night", "music_boss", "music_over"]:
		Sfx.music(n, 0.2, -9.0); await wait(0.5)
		var d: Dictionary = Sfx._music[Sfx._deck]
		print("%s: playing %s  %.0f s  loops %s  volume %.1f dB" % [n, d.p.playing, d.p.stream.get_length(), d.p.stream.loop, d.p.volume_db])

## Which sounds has nobody heard yet?
func do_heard() -> void:
	var names := []
	for n: String in Sfx._bank:
		if not Sfx.heard.has(n): names.append(n)
	names.sort()
	print("HEARD ", Sfx.heard.size(), " of ", Sfx._bank.size(), "\nNEVER ", ", ".join(names))
	var f := FileAccess.open("%s/heard_%s.txt" % [out, args.get("tag", "all")], FileAccess.WRITE)
	f.store_string("\n".join(Sfx.heard.keys()))

## Records what comes out of the speakers during a fight, bus by bus.
func do_mix() -> void:
	Settings.values.master = 0.9; Settings.values.music = 0.8; Settings.values.effects = 0.9; Settings.apply()
	quiet()
	for id: String in ["smg", "shotgun", "rifle"]: me().arsenal.give(id)
	var rec := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, rec, 0)
	var peaks := {}
	var meter := func(label: String, secs: float, each: Callable) -> void:
		var t := 0.0
		var top := {"Master": [], "Music": [], "Effects": []}
		while t < secs:
			await get_tree().process_frame
			t += get_process_delta_time()
			each.call(t)
			for b: String in top:
				var i := AudioServer.get_bus_index(b)
				top[b].append(maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)))
		var row := label + ": "
		for b: String in top:
			top[b].sort()
			var n: int = top[b].size()
			row += "%s typical %.0f loud %.0f max %.0f dB   " % [b, top[b][n / 2], top[b][int(n * 0.95)], top[b][n - 1]]
		print(row)
	rec.set_recording_active(true)
	await meter.call("day, standing", 4.0, func(_t: float) -> void: pass)
	g()._set_phase.rpc(Game.NIGHT, 4, 0.0)
	me().max_hp = 9999.0; me().hp = 9999.0
	await stand(-1.5, 76, 0.0)
	me()._mercy = 0.0
	await wait(1.5)
	for i in 14: spawn(Foes.WALKER if i % 3 else Foes.RUNNER, Vector3(-9 + i * 1.3, 0, 64.0 + (i % 3) * 2.0), false)
	var guns := ["pistol", "smg", "shotgun", "rifle"]
	me().bot = {idle = true}
	for id: String in guns:
		me().arsenal.pick(id)
		var one := func(_t: float) -> void:
			var best: Zombie = null
			var bd := INF
			for z in g().horde.zombies:
				var d := z.position.distance_squared_to(me().global_position)
				if z.act != Zombie.RISE and d < bd: bd = d; best = z
			if best == null: return
			var o := best.middle() - me().cam.global_position
			me().yaw = atan2(-o.x, -o.z); me().pitch = atan2(o.y, Vector2(o.x, o.z).length())
			me().bot = {"idle": true, "fire": true, "fire!": true}
		await meter.call(id, 4.0, one)
	me().bot = {idle = true}
	await meter.call("letting them in", 3.0, func(_t: float) -> void: pass)
	rec.set_recording_active(false)
	rec.get_recording().save_to_wav(out + "/mix.wav")
	print("voices in use: 3d %d  flat %d" % [Sfx._spatial.filter(func(p: AudioStreamPlayer3D) -> bool: return p.playing).size(), Sfx._flat.filter(func(p: AudioStreamPlayer) -> bool: return p.playing).size()])

## What makes the night slow? Switches one thing at a time.
func do_dark() -> void:
	quiet()
	await stand(-1.5, 76, 0.0)
	var isl := Island.current
	await gauge("day", 1.2)
	isl.change_look(args.get("look", "blood"), 0.0); await wait(0.3)
	await gauge("night", 1.2)
	for l in isl._lamps: l.light_energy = 0.0
	isl.set_process(false)
	for l in isl._lamps: l.visible = false
	await gauge("- lamps", 1.2)
	for l in isl._lamps: l.visible = true
	isl.sun.shadow_enabled = false
	await gauge("- shadows", 1.2)
	isl.sun.shadow_enabled = true
	isl._bugs.visible = false
	await gauge("- fireflies", 1.2)
	isl._bugs.visible = true
	var halo: Node3D = null
	for c in isl.get_children():
		if c is GeometryInstance3D and c.visible and c.name in ["Halos", "Halo", "Glow", "Fires", "Beam"]:
			c.visible = false; await gauge("- " + c.name, 1.2); c.visible = true
	isl.set_process(true)
	isl.change_look("day", 0.0); await wait(0.3)
	await gauge("day again", 1.2)

# --------------------------------------------------------------------- the house under attack
## Hides in the living room behind closed doors and boarded windows and writes down what the zombies do.
func do_siege() -> void:
	var w := int(args.get("wave", "3"))
	if grid().pieces.is_empty(): await house(int(args.get("mat", "0")), 0)
	var box := AABB()
	for p: Piece in g().grid.pieces.values():
		if p.kind == "wall": box = AABB(p.position, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(p.position)
	var mid := box.get_center()
	for p: Piece in g().grid.pieces.values():
		if p.kind == "door": g().grid._door.rpc(p.id, false)
		if p.is_barricade() and (p.kind == "window" or args.has("boards")): g().grid._plank_count.rpc(p.id, Parts.PLANKS, false)
	me().put(Vector3(mid.x, 4.1, mid.z)); me().bot = {idle = true}; me()._mercy = 99999.0
	await wait(0.5)
	print("house %s, survivor at %s" % [box, me().global_position])
	g()._set_phase.rpc(Game.NIGHT, w, 0.0)
	var planks := func() -> int:
		var n := 0
		for p: Piece in g().grid.pieces.values(): n += p.planks
		return n
	var p0: int = planks.call()
	var n0 := g().grid.pieces.size()
	var vaults := {}; var bites := {}; var smashers := {}; var inside := {}; var seen := {}
	var spots := {}; var stuck := {}; var kinds := {}
	var first_in := -1.0; var first_plank := -1.0; var first_broken := -1.0; var first_there := -1.0
	var t := 0.0; var cost := 0.0; var worst := 0.0; var frames := 0
	var secs := float(args.get("secs", "45"))
	var most := 0
	var worst_at := ""
	var version := g().grid.version
	var had := {}
	for p: Piece in g().grid.pieces.values(): had[p.id] = "%s at %s" % [p.kind, p.position.snapped(Vector3.ONE * 0.1)]
	g().horde.set_process(false)          # run and timed by hand below
	if args.has("seed"): g().horde._rng.seed = int(args.seed)
	while t < secs:
		await get_tree().process_frame
		var dt := minf(get_process_delta_time(), 0.06)
		t += dt; frames += 1
		var u := Time.get_ticks_usec()
		g().horde._process(dt)
		var ms := (Time.get_ticks_usec() - u) / 1000.0
		cost += ms
		if ms > worst: worst = ms; worst_at = "%.1f s, grid changed %s, zombies %d" % [t, g().grid.version != version, g().horde.zombies.size()]
		version = g().grid.version
		most = maxi(most, g().horde.zombies.size())
		for z in g().horde.zombies:
			seen[z.id] = true; kinds[z.kind] = int(kinds.get(z.kind, 0)) + (0 if spots.has(z.id) else 1)
			if z.act == Zombie.VAULT: vaults[z.id] = true
			if z.act == Zombie.ATTACK and z.prey > 0: bites[z.id] = true
			if z.act == Zombie.ATTACK and z.prey == 0 and z.block: smashers[z.id] = true
			if box.grow(1.6).has_point(z.position + Vector3(0, 1.0, 0)) and first_there < 0.0: first_there = t
			if z.position.x > box.position.x + 0.6 and z.position.x < box.end.x - 0.6 and z.position.z > box.position.z + 0.6 and z.position.z < box.end.z - 0.6:
				inside[z.id] = true
				if first_in < 0.0: first_in = t
			var s: Array = spots.get(z.id, [z.position, t])
			if (s[0] as Vector3).distance_to(z.position) > 0.6 or z.act != Zombie.WALK or z.block: s = [z.position, t]
			spots[z.id] = s
			if t - float(s[1]) > 6.0 and z.position.distance_to(me().global_position) > 3.0: stuck[z.id] = z.position.snapped(Vector3.ONE * 0.1)
		if first_plank < 0.0 and planks.call() < p0: first_plank = t
		if first_broken < 0.0 and g().grid.pieces.size() < n0: first_broken = t
	g().horde.set_process(true)
	for i: int in g().grid.pieces: had.erase(i)
	var hurt := []
	for p: Piece in g().grid.pieces.values():
		var top := Parts.PLANK_HP - p.plank_hp if p.planks > 0 else 0.0
		if p.max_hp - p.hp + top > 1.0 or (p.kind == "window" and p.planks < Parts.PLANKS):
			hurt.append("%s at %s lost %.0f of %.0f, planks %d, the top one lost %.0f" % [p.kind, p.position.snapped(Vector3.ONE * 0.1), p.max_hp - p.hp, p.max_hp, p.planks, top])
	print("  took a beating: ", "\n    ".join(hurt))
	print("  broken: ", had.values(), "   worst frame: ", worst_at)
	for i: int in stuck:
		var z: Zombie = g().horde.by_id.get(i)
		if z: print("  stuck #%d kind %d at %s goal %s act %d node %d cost here %d crawling %s stagger %.1f pace %.1f" % [i, z.kind, z.position, z.goal, z.act, z.node, g().horde.flow.at(z.node), z.crawling, z.stagger, z.pace_want])
	print("SIEGE wave %d, %.0f s: %d zombies seen (most at once %d) %s\n  at the house %.0f s, first plank off %.0f s, first inside %.0f s, first part smashed %.0f s\n  planks %d -> %d, parts %d -> %d, %d smashed walls, %d climbed in, %d got inside, %d bit the survivor\n  stuck: %s\n  zombie code %.2f ms a frame (worst %.1f), %.0f fps" % [w, t, seen.size(), most, kinds, first_there, first_plank, first_in, first_broken, p0, planks.call(), n0, g().grid.pieces.size(), smashers.size(), vaults.size(), inside.size(), bites.size(), stuck, cost / frames, worst, frames / t])

## What is standing around a spot, and which way do zombies think is free?
func do_around() -> void:
	var c := Vector3(float(args.get("x", "3.2")), 0, float(args.get("z", "62.4")))
	c.y = Island.data.height(c.x, c.z)
	var b := BoxShape3D.new(); b.size = Vector3(5, 3, 5)
	var q := PhysicsShapeQueryParameters3D.new(); q.shape = b; q.transform.origin = c + Vector3(0, 1.5, 0); q.collision_mask = 0xffff
	for h in get_world_3d().direct_space_state.intersect_shape(q, 60):
		var at := PhysicsServer3D.body_get_shape_transform(h.rid, h.shape).origin
		var st: Transform3D = PhysicsServer3D.body_get_state(h.rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
		var sh := PhysicsServer3D.body_get_shape(h.rid, h.shape)
		print("  body layer ", PhysicsServer3D.body_get_collision_layer(h.rid), " kind ", PhysicsServer3D.shape_get_type(sh), " at ", (st * at).snapped(Vector3.ONE * 0.01), " size ", PhysicsServer3D.shape_get_data(sh) if PhysicsServer3D.shape_get_type(sh) < 7 else "mesh")
	for k: int in g().horde._trunks:
		var a: PackedFloat32Array = g().horde._trunks[k]
		for i in range(0, a.size(), 3):
			if Vector2(a[i] - c.x, a[i + 1] - c.z).length() < 4.0: print("  trunk in cell ", k, " at ", a[i], " ", a[i + 1], " r ", a[i + 2])
	var d := Island.data
	for z in range(int(c.z) - 5, int(c.z) + 6):
		var line := "%4d  " % z
		for x in range(int(c.x) - 7, int(c.x) + 8):
			var n := IslandData.cell(x + 0.5, z + 0.5)
			var f := g().horde.flow.dist[n]
			line += "%s%4s " % ["#" if g().horde._trunks.has(n) else ("." if d.links[n] == 255 else "%02x" % d.links[n]), "FAR" if f >= Flow.FAR else str(f)]
		print(line)

## Sends hundreds of zombies in from everywhere and notes each place where one stops getting closer.
func do_stuck() -> void:
	var h := g().horde
	var secs := float(args.get("secs", "40"))
	var homes := [Vector2(0.0, 80.0), Vector2(-60.0, 40.0), Vector2(70.0, 20.0), Vector2(10.0, -40.0), Vector2(-20.0, 118.0), Vector2(60.0, -90.0), Vector2(-7.0, 57.0), Vector2(-9.5, 148.0)]
	var pick := String(args.get("home", ""))
	me().bot = {idle = true}
	seed(int(args.get("seed", "5"))); h._rng.seed = int(args.get("seed", "5"))
	h.set_process(false)
	g().phase = Game.PREP; g().left = 9999.0
	var walks := 0; var arrived := 0; var jams := {}; var steps := 0
	var t0 := Time.get_ticks_msec()
	var track := {}
	var home_i := int(pick) if pick != "" else 0
	var next_home := 0.0
	var clock := 0.0
	var kinds := [Foes.WALKER, Foes.RUNNER, Foes.WALKER, Foes.BRUTE, Foes.SPITTER]
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		if clock >= next_home:
			var at: Vector2 = homes[home_i % homes.size()]
			home_i += 1
			next_home = clock + 80.0
			var n := g().grid.nav.node_for(ground(at.x, at.y))
			var w := g().grid.nav.xz(n)
			me().put(Vector3(w.x, Island.data.height(w.x, w.y) + 0.05, w.y)); me()._mercy = 999999.0
			h.clear(); track.clear()
			await wait(0.1)
			for i in 40: h._process(0.05); await get_tree().process_frame
		for sub in 5:
			clock += 0.05; steps += 1
			while h.zombies.size() < 30:
				var z := h.spawn(kinds[walks % kinds.size()])
				if z == null: break
				z.begin(Zombie.WALK, 1.0); z.pace_want = 3.6; z.cool = 9999.0
				walks += 1
				track[z.id] = [z.position, clock, 0]
			h._process(0.05)
			for z: Zombie in h.zombies.duplicate():
				var s: Array = track.get(z.id, [z.position, clock, 0])
				if z.position.distance_to(me().global_position) < 7.0:
					arrived += 1
					h.zombies.erase(z); h.by_id.erase(z.id); h._shelve(z)
					continue
				if z.act != Zombie.WALK or z.position.distance_to(s[0]) > 1.0:
					track[z.id] = [z.position, clock, 0]
				elif clock - float(s[1]) > 3.0:
					var k := Vector2i(roundi(z.position.x), roundi(z.position.z))
					jams[k] = int(jams.get(k, 0)) + 1
					if jams[k] <= 3:
						var u := g().grid.nav.xz(z.node)
						print("  jam: kind %d at (%.2f %.2f) node (%.1f %.1f) goal (%.2f %.2f) want-dist %.2f vel (%.2f %.2f) push (%.2f %.2f) field %d links %s crawling %s block %s from (%.1f %.1f)" % [z.kind, z.position.x, z.position.z, u.x, u.y, z.goal.x, z.goal.y, Vector2(z.position.x, z.position.z).distance_to(z.goal), z.vel.x, z.vel.y, z.push.x, z.push.y, h.flow.at(z.node), String.num_int64(Island.data.links[z.node], 2) if z.node < BuildNav.N2 else "built", z.crawling, z.block, s[0].x, s[0].z])
					track[z.id] = [z.position, clock, 1]
		await get_tree().process_frame
	var list := []
	for k: Vector2i in jams: list.append([jams[k], k])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var total := 0
	for e: Array in list: total += e[0]
	print("STUCK %d walks, %d arrived, %.0f s of walking; 3-second jams: %d at %d places  %s" % [walks, arrived, clock, total, list.size(), list.slice(0, 26)])
	h.clear()
	h.set_process(true)

func do_pocket() -> void:
	var c := Vector2(float(args.get("x", "3.2")), float(args.get("z", "62.4")))
	var h := g().horde
	me().bot = {idle = true}; me()._mercy = 99999.0
	me().put(Vector3(-1.5, 4.06, 79.0))
	await wait(1.5)
	var d := Island.data
	for z in range(int(c.y) - 3, int(c.y) + 4):
		var line := "%4d  " % z
		for x in range(int(c.x) - 5, int(c.x) + 7):
			var n := IslandData.cell(x + 0.5, z + 0.5)
			var f := h.flow.dist[n]
			var names := ""
			for k in 8: if d.links[n] >> k & 1: names += ["E", "S", "W", "N", "se", "sw", "nw", "ne"][k]
			line += "%s%4s %-13s|" % ["#" if h._trunks.has(n) else " ", "FAR" if f >= Flow.FAR else str(f), names]
		print(line)
	print("columns from x ", int(c.x) - 5)
	for s: Vector2 in [Vector2(3.5, 61.0), Vector2(4.5, 60.8), Vector2(2.6, 61.0)]:
		h.clear()
		var z := spawn(Foes.WALKER, Vector3(s.x, 0, s.y), false)
		z.pace_want = 3.0
		var line := ""
		for i in 14:
			line += "(%.2f %.2f n%d,%d>%.1f %.1f) " % [z.position.x, z.position.z, z.node % Flow.N - IslandData.NAV_HALF, z.node / Flow.N - IslandData.NAV_HALF, z.goal.x, z.goal.y]
			await wait(0.3)
		print("from ", s, ": ", line)

## The yard sale by the road and the living room on the beach, seen from all sides.
func do_places() -> void:
	quiet()
	for spot: Array in [["sale", Vector2(-9.4, 57.6), 7.5], ["beach", Vector2(-9.5, 146.0), 7.0]]:
		for k in 4:
			var a := k * PI * 0.5 + 0.4
			var at: Vector2 = spot[1] + Vector2(sin(a), cos(a)) * float(spot[2])
			await stand(at.x, at.y, a)
			me().pitch = -0.12
			quiet()
			await wait(0.5)
			await shot("%s_%d" % [spot[0], k])
			print(spot[0], k, " ", me().global_position)

## A plank floor on the grass and a room above it: nothing green may stick through.
func do_rug() -> void:
	quiet()
	for i in 3:
		for j in 3: put("floor", [0, 1, 2][j], -4.5 + i * 3.0, 73.5 + j * 3.0)
	await stand(-1.5, 86.0, 0.0); me().pitch = -0.3
	await wait(0.8); await shot("rug_1")
	await stand(-1.5, 78.0, 0.6); me().pitch = -0.6
	await wait(0.5); await shot("rug_2")

func do_sky() -> void:
	quiet()
	await stand(-1.5, 76, 0.0)
	for look: String in ["night", "day"]:
		Island.current.change_look(look, 0.01)
		me().pitch = 0.22; me().yaw = 0.7
		await wait(1.0)
		await shot("sky_" + look)

## Many days and nights in a hurry: builds, chops, mines, fights and tears things down again while watching for
## errors and for anything that keeps growing.
func do_soak() -> void:
	var secs := float(args.get("secs", "60"))
	Engine.time_scale = float(args.get("speed", "4"))
	for id: String in ["minigun", "launcher", "shotgun", "zapper"]: me().arsenal.give(id, 5)
	me().arsenal.pick("minigun")
	me().max_hp = 1.0e7; me().hp = 1.0e7
	var t0 := Time.get_ticks_msec()
	var first := {}
	var w := g().wilds
	if args.has("from"): g().wave = int(args.from)
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		# a day: some building, some gathering
		rich(20000, 900)
		var i := g().wave
		me().put(ground(0, 98)); me().bot = {idle = true}
		await wait(0.1)
		await house(i % 3, i % 6)
		for k in 4: put(["turret", "spikes", "torch", "vendor"][k], k % 3, -7.5 + k * 5.0, 96.5)
		for k in 6:
			var n := randi() % w.size()
			if not w.gone.has(n):
				for hit in 30:
					if w.gone.has(n): break
					w.ask_strike(n, 3.0) if w.has_method("ask_strike") else w.strike(n, me(), 3.0)
		for item: String in ["plank_metal", "axe_stone", "clock", "grenade"]: g().ask_craft(item, 1)
		await wait(0.2)
		g().left = 1.0
		await until_(func() -> bool: return g().phase == Game.NIGHT, 4.0)
		for id: String in me().arsenal.guns: me().arsenal.guns[id].clip = 9999; me().arsenal.guns[id].spare = 9999
		me().hp = 1.0e7
		me().put(ground(0, 80))
		await autoplay(70.0, func() -> bool: return g().phase != Game.NIGHT or Time.get_ticks_msec() - t0 > secs * 1000.0)
		me().bot = {idle = true}
		if g().phase == Game.NIGHT:
			for z in g().horde.zombies.duplicate(): g().horde.hit(PackedInt32Array([z.id]), PackedByteArray([Foes.BODY]), PackedFloat32Array([1.0e6]), Vector3.FORWARD, 0)
		var now := {nodes = Performance.get_monitor(Performance.OBJECT_NODE_COUNT), objects = Performance.get_monitor(Performance.OBJECT_COUNT), orphans = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), mb = snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1), bodies = Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), parts = grid().pieces.size(), boxes = g().loot.boxes.size(), pool = g().horde._pool.reduce(func(a: int, b: Array) -> int: return a + b.size(), 0), res = Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)}
		if first.is_empty(): first = now
		print("  wave %d over at %.0f s  %s" % [i, (Time.get_ticks_msec() - t0) / 1000.0, now])
		for p: Piece in grid().pieces.values().slice(0, 12): grid().damage(p, 1.0e6)
		await wait(0.3)
		grid().clear()
		await until_(func() -> bool: return g().phase == Game.PREP, 12.0)
	Engine.time_scale = 1.0
	print("SOAK reached wave ", g().wave, "  first ", first)

func until_(what: Callable, secs: float) -> void:
	var t := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < t and not what.call(): await get_tree().process_frame
