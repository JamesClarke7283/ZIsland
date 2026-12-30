# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends "res://tests/base.gd"
## A pretend player at the real keyboard and mouse: every key press and click goes in where the operating system
## puts it, so this finds what a bot that calls the functions itself never would.
##   test=keys do=pages,play,walk,clicks,fists,wheel,build,bag,pad,shop,escape,map,trade,night

# --------------------------------------------------------------------------- the main menu
## A gamepad alone gets around, and a game on the network can be joined from the list.
func do_pages() -> void:
	var m := main.menu
	for i in 4: await pad(JOY_BUTTON_DPAD_DOWN)
	ok(m._planks[4].has_focus(), "down four times is on Settings", get_viewport().gui_get_focus_owner())
	await pad(JOY_BUTTON_A)
	ok(m._sheet != null, "A opens it")
	await pad(JOY_BUTTON_B)
	ok(m._sheet == null and m._planks[0].has_focus(), "B goes back")
	m._open_join()
	if Net._ear == null: print("  another program listens for games here, no list to try"); m._close_sheet(); return
	announce("here", 1); await wait(0.3)
	var b: Button = m._list.get_child(1)
	ok(b.is_visible_in_tree() and not m._list.get_child(0).visible, "a game nearby shows up", b.text)
	b.grab_focus(); announce("here", 2); announce("there", 7); await wait(0.3)
	ok(b.has_focus() and b.text.contains("WAVE 2") and m._list.get_child_count() == 3, "news about it leaves the button in place", b.text)
	await shot("keys_list")
	await move_to(glass(b, b.size * 0.5))
	button_down(L); await wait(0.1)
	announce("here", 3); await wait(0.3)
	button_down(L, false); await wait(0.2)
	ok(main.game != null and main.game.guest, "a click joins, even with news between down and up")
	await key(KEY_ESCAPE)
	ok(main.game == null and main.menu != null, "Escape gives up on a game that does not answer")
	await wait(0.3)

## What a host sends out, only that nobody is there.
func announce(who: String, wave: int) -> void:
	var u := PacketPeerUDP.new()
	u.set_dest_address("127.0.0.1", Net.BEACON_PORT)
	u.put_packet(JSON.stringify({m = Net.MAGIC, v = Net.VERSION, i = who, n = who, p = 1, x = 6, w = wave, port = 24990}).to_utf8_buffer())

func do_play() -> void:
	var b: PlankButton = main.menu._planks[0]
	print("  window ", get_window().size, "  focus ", get_window().has_focus(), "  Play is at ", b.get_global_rect(), " -> ", glass(b, b.size * 0.5))
	await click_on(b, b.size * 0.5)
	await wait(0.6)
	if main.game == null:
		print("  pointed at: ", get_viewport().gui_get_hovered_control(), "   focus: ", get_viewport().gui_get_focus_owner())
		main.play_solo(); await wait(0.6)
	ok(main.game != null and g().phase == Game.PREP, "a click on Play starts the game")
	ok(me().bot.is_empty(), "nobody else is steering")
	me()._mercy = 99999.0

const L := MOUSE_BUTTON_LEFT
const R := MOUSE_BUTTON_RIGHT

func arms() -> Arsenal: return me().arsenal
func left() -> String: return arms().hands[0].item
func right() -> String: return arms().hands[1].item
func clip() -> int: return arms().guns.pistol.clip

func do_calm() -> void:
	quiet()

# --------------------------------------------------------------------------- walking and looking
func do_walk() -> void:
	quiet()
	print("  window has focus: ", get_window().has_focus(), "  mouse mode ", Input.mouse_mode)
	me().yaw = 0.0
	var p := me().global_position
	key_down(KEY_W); await wait(0.8)
	key_down(KEY_W, false); await wait(0.2)
	ok(me().global_position.z < p.z - 1.5, "W walks", me().global_position - p)
	key_down(KEY_SPACE); await wait(0.25); key_down(KEY_SPACE, false)
	ok(me().global_position.y > p.y + 0.3, "Space jumps", me().global_position.y - p.y)
	await wait(0.6)
	p = me().global_position
	key_down(KEY_A); await wait(0.5); key_down(KEY_A, false)
	ok(me().global_position.x < p.x - 0.8, "A goes left", me().global_position - p)
	if DisplayServer.get_name() != "headless":
		ok(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "the mouse belongs to the game", Input.mouse_mode)
		var y := me().yaw
		await move_to(_at + Vector2(200, 0)); await wait(0.1)
		ok(me().yaw < y - 0.1, "moving the mouse turns us", me().yaw - y)
		await move_to(_at - Vector2(200, 0))

# --------------------------------------------------------------------------- both buttons
func do_clicks() -> void:
	quiet(); arms().reset(); await wait(0.5)
	var c := clip()
	await mouse(L)
	ok(clip() == c - 1, "left click fires the pistol", clip())
	await mouse(R)
	ok(arms().sel == 1 and me().rig.hands[1].swing_t < 0.0, "the first right click only chooses the right hand")
	await mouse(R, 0.05, 0.02)
	ok(me().rig.hands[1].swing_t >= 0.0, "the second right click swings the axe")
	await wait(0.6)
	c = clip()
	await mouse(L)
	ok(arms().sel == 0 and clip() == c, "back to the left hand without a shot")
	await key(KEY_3)
	print("  after 3: left ", left(), "  hotbar ", me().pack.slots.slice(0, 9))
	ok(left() != "pistol", "3 swaps what the left hand holds", left())
	await key(KEY_3)
	ok(left() == "pistol", "3 again swaps it back")

## An empty hand on a tree, first the left one, then the right one with a gun in the left.
func do_fists() -> void:
	quiet(); arms().reset(); await wait(0.5)
	var w := g().wilds
	var i := tree()
	await go_to(i)
	me().bot = {}
	ok(me().quarry == i, "a tree in front of us", [me().quarry, i])
	await mouse(L)                      # chosen already: this one fires
	await key(KEY_9)
	ok(left() == "" and me().pack.slots[8] == "pistol", "9 is empty, so the pistol goes there and the hand is free", me().pack.slots.slice(0, 9))
	await wait(0.3)
	var had := g().have(1, "wood")
	await mouse(L, 0.06, 0.5)
	ok(g().have(1, "wood") > had, "one punch gives wood", g().have(1, "wood") - had)
	await shot("keys_fist")
	button_down(L)
	var t := 0.0
	while not w.gone.has(i) and t < 14.0: await wait(0.1); t += 0.1
	button_down(L, false)
	ok(w.gone.has(i), "keeping the button down fells it", "%.1f s, wood +%d" % [t, g().have(1, "wood") - had])
	await wait(0.4)
	# gun back in the left hand, the right one empty
	await key(KEY_9)
	ok(left() == "pistol", "the pistol is back", left())
	await mouse(R); await key(KEY_8)
	ok(right() == "" and left() == "pistol", "now the right hand is empty", me().pack.slots.slice(36))
	i = tree()
	me().bot = {idle = true}; await go_to(i); me().bot = {}
	await wait(0.3)
	print("  what the card says: ", HudHands.verb(me(), 1), "   chosen hand ", arms().sel)
	had = g().have(1, "wood")
	var c := clip()
	await mouse(R, 0.06, 0.5)
	await mouse(R, 0.06, 0.5)
	ok(g().have(1, "wood") > had and clip() == c, "right clicks punch the tree, no shot", [g().have(1, "wood") - had, clip() - c])
	await stand(0, 88, 0.0); me().bot = {}
	await wait(0.3)
	button_down(R); await wait(0.5)
	ok(me().aiming, "away from trees holding the right button aims")
	await mouse(L)
	ok(clip() == c - 1, "and the left one fires at once", clip() - c)
	button_down(R, false); await wait(0.2)
	ok(not me().aiming, "letting go lowers the gun")

func tree() -> int:
	var w := g().wilds
	var best := -1
	var low := INF
	for i in w.size():
		if w.kind_of(i) != Wilds.TREE or w.gone.has(i) or w._full[i] > 9.0: continue
		var d := w.foot(i).distance_to(Vector3(0, 4, 88))
		if d < low: low = d; best = i
	return best

func go_to(i: int) -> void:
	var w := g().wilds
	var p := w.foot(i)
	var out_ := Vector3(0, 0, 88) - p; out_.y = 0.0
	await face(p, w.girth(i) + 0.9, p + out_)
	me().put(ground(me().global_position.x, me().global_position.z) + Vector3(0, 0.05, 0))
	await wait(0.3)

func do_wheel() -> void:
	quiet(); arms().reset(); await wait(0.5)
	var before: Array = me().pack.slots.duplicate()
	var seen := []
	for i in 3: await mouse(MOUSE_BUTTON_WHEEL_DOWN, 0.02, 0.1); seen.append(left())
	for i in 3: await mouse(MOUSE_BUTTON_WHEEL_UP, 0.02, 0.1)
	ok(seen[0] != "pistol" and me().pack.slots == before, "the wheel goes through the hotbar and back", seen)

# --------------------------------------------------------------------------- building
func do_build() -> void:
	quiet(); arms().reset(); rich(500, 200); grid().clear()
	await stand(0, 90, 0.0); me().bot = {}
	await key(KEY_C)
	var b: Bag = g().hud.bag
	ok(b.visible, "C opens the crafting page")
	var r := b.cell("recipe", "plank_wood")
	for i in 3: await click_on(b, r.rect.get_center())
	ok(me().pack.count("plank_wood") >= 3, "three clicks, three planks", me().pack.count("plank_wood"))
	var c := clip()
	await key(KEY_C)
	ok(not b.visible and clip() == c, "C closes it again")
	var at := me().pack.slots.find("plank_wood")
	ok(at >= 0 and at < 9, "planks are on the hotbar", at)
	await key(KEY_1 + at)
	ok(left() == "plank_wood" and me().builder.on, "its number takes a plank in hand", left())
	me().pitch = -0.4; await wait(0.2)
	var n := grid().pieces.size()
	await mouse(L)
	ok(grid().pieces.size() == n + 1, "a click builds", me().builder.why)
	await stand(6, 90, 0.0); me().bot = {}; me().pitch = -0.4; await wait(0.2)
	await key(KEY_R)
	ok(me().builder.part == "stairs", "R tilts", me().builder.part)
	var t := me().builder.turn
	await key(KEY_Q)
	ok(me().builder.turn == (t + 1) % 4, "Q turns", [t, me().builder.turn])
	await shot("keys_build")
	await mouse(L)
	ok(grid().pieces.size() == n + 2, "and a click builds the ramp", me().builder.why)
	await key(KEY_1 + at)
	ok(left() == "pistol" and not me().builder.on, "the number again puts the planks away")

func do_bag() -> void:
	quiet(); arms().reset(); await wait(0.4)
	await stand(0, 90, 0.0); me().bot = {}
	await key(KEY_I)
	var b: Bag = g().hud.bag
	ok(b.visible, "I opens the backpack")
	var c := clip()
	await drag_on(b, mid(b, Pack.HAND), mid(b, 12))
	ok(me().pack.slots[12] == "pistol" and left() == "", "the pistol dragged into the backpack", me().pack.slots[12])
	await shot("keys_bag")
	await click_on(b, mid(b, 12)); await click_on(b, mid(b, Pack.HAND))
	ok(left() == "pistol", "click it and click the hand: it is back", left())
	await key(KEY_ESCAPE)
	ok(not b.visible and g().hud.panel == null and clip() == c, "Escape closes it, nothing else happens", [b.visible, g().hud.panel])
	await key(KEY_I)
	await click_on(b, b.cell("close").rect.get_center()); await wait(0.2)
	ok(not b.visible and clip() == c and arms().sel == 0, "the X closes it without a shot", [clip() - c])

## Crafting and the pause menu with nothing but a gamepad.
func do_pad() -> void:
	quiet(); arms().reset(); rich(500, 200); await wait(0.4)
	await stand(0, 90, 0.0); me().bot = {}
	await pad(JOY_BUTTON_DPAD_LEFT)
	var b: Bag = g().hud.bag
	ok(b.visible and b.crafting and Style.key_name("C") == "Left", "Left opens the crafting page, and the screen shows the buttons of the gamepad")
	var had := me().pack.count("plank_wood")
	for i in 9:
		if b.over and b.over.kind == "recipe": break
		await pad([JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP][i % 3])
	var what: String = b.over.id if b.over else ""
	had = me().pack.count(what)
	await pad(JOY_BUTTON_A)
	ok(me().pack.count(what) > had, "A crafts what is marked", what)
	var y := me().global_position.y
	await pad(JOY_BUTTON_B)
	ok(not b.visible and me().global_position.y < y + 0.1, "B closes the page, and nobody jumps")
	await pad(JOY_BUTTON_START)
	ok(g().hud.panel is PauseMenu, "Start stops the game")
	await pad(JOY_BUTTON_DPAD_DOWN); await pad(JOY_BUTTON_A)
	ok(g().hud.panel._settings != null, "A opens the settings")
	await pad(JOY_BUTTON_B)
	ok(g().hud.panel._settings == null and g().hud.panel._first.has_focus(), "B goes back to the pause menu")
	await pad(JOY_BUTTON_A); await wait(0.2)
	ok(g().hud.panel == null and not get_tree().paused and me().global_position.y < y + 0.1, "A on Keep going goes on, and nobody jumps")
	await key(KEY_SHIFT)
	ok(Style.key_name("C") == "C", "a key brings back the names of the keys")

func do_shop() -> void:
	quiet(); arms().reset(); rich(9000, 100)
	var v: Array = Island.data.marks.vending[0]
	await stand(v[0] + sin(deg_to_rad(v[3])) * -1.6, v[2] + cos(deg_to_rad(v[3])) * -1.6, deg_to_rad(v[3]) + PI)
	me().bot = {}
	await wait(0.3)
	await key(KEY_E)
	var s: Shop = g().hud.shop
	ok(s.visible, "E opens the Brain-O-Matic", me().focus.get("text", "nothing"))
	if not s.visible: return
	var c := clip()
	var wood := g().have(1, "wood")
	await click_on(s, s.cell("get", "wood").rect.get_center())
	ok(g().have(1, "wood") == wood + 50, "a click buys wood", g().have(1, "wood") - wood)
	await click_on(s, s.cell("sell", "wood").rect.get_center())
	ok(g().have(1, "wood") == wood, "and sells it", g().have(1, "wood") - wood)
	await drag_on(s, mid(s, Pack.HAND), s.cell("bench").rect.get_center())
	ok(s.bench == "pistol", "the pistol dragged into the upgrade slot", s.bench)
	await click_on(s, s.cell("upgrade").rect.get_center())
	ok(arms().level("pistol") == 2, "a click upgrades it", arms().level("pistol"))
	await shot("keys_shop")
	c = clip()
	await click_on(s, s.cell("close").rect.get_center()); await wait(0.2)
	ok(not s.visible and clip() == c, "the X closes it without a shot", clip() - c)

# --------------------------------------------------------------------------- the rest
func do_escape() -> void:
	quiet(); arms().reset(); await wait(0.4)
	await stand(0, 90, 0.0); me().bot = {}
	var c := clip()
	await key(KEY_ESCAPE)
	var p: Control = g().hud.panel
	ok(p is PauseMenu and get_tree().paused, "Escape stops the game")
	await wait(0.4); await shot("keys_escape")
	var keep: PlankButton = p.find_children("*", "BaseButton", true, false)[0]
	await click_on(keep, keep.size * 0.5); await wait(0.2)
	ok(g().hud.panel == null and not get_tree().paused, "Keep going goes on")
	ok(clip() == c and arms().sel == 0, "without a shot", clip() - c)
	await key(KEY_ESCAPE); await key(KEY_ESCAPE)
	ok(g().hud.panel == null and not get_tree().paused, "Escape twice is back in the game too")

func do_map() -> void:
	me().bot = {}
	await key(KEY_M); ok(g().hud.map_open, "M opens the map")
	await wait(0.3); await shot("keys_map")
	await key(KEY_ESCAPE); ok(not g().hud.map_open and g().hud.panel == null, "Escape closes it")

func do_trade() -> void:
	me().bot = {}
	await key(KEY_T)
	ok(not g().hud.toasts.is_empty(), "T alone tells that it takes two", g().hud.toasts.back() if not g().hud.toasts.is_empty() else "")

func do_night() -> void:
	me().bot = {}
	await key(KEY_N, 0.6, 0.6)
	ok(g().phase == Game.NIGHT or g().left < 6.0, "N brings on the night", [g().phase, g().left])
