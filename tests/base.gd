# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node3D
## What every scripted test needs: starts the real game, moves the survivor about, takes pictures.
## A test is a scene of steps:  godot --path . res://tests/run.tscn -- test=<file> do=<step>,<step> out=<folder>
## Works with --headless too, only without the pictures.

var args := {}
var main: Main
var out := OS.get_temp_dir()
var bad := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args(): args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	out = args.get("out", out)
	await run()

func run() -> void:
	seed(int(args.get("seed", "5")))
	Settings.values.auto_scale = false
	Settings.values.render_scale = float(args.get("scale", "1.0"))
	Settings.values.quality = int(args.get("q", "1"))
	Settings.values.master = 0.0
	Settings.set_process(false)
	Best.keep = args.has("keep")          # tests never touch the player's own record and settings
	Settings.keep = Best.keep
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	get_viewport().disable_3d = args.has("flat")          # pictures of the screens alone, next to no work for the graphics chip
	while main.menu == null: await get_tree().process_frame
	await wait(0.4 if DisplayServer.get_name() == "headless" else 1.6)
	for s: String in String(args.get("do", "menu")).split(","):
		print("== ", s)
		await call("do_" + s)
	print("CHECKS %s" % ("all fine" if bad == 0 else "%d FAILED" % bad))
	print("@@DONE")
	get_tree().quit(mini(bad, 1))

func ok(fine: bool, what: String, more: Variant = "") -> bool:
	if not fine: bad += 1
	print("  ", "ok   " if fine else "FAIL ", what, "  ", more)
	return fine

## In the time of the game: a slow frame counts no longer than it does for everything that moves.
func wait(secs: float) -> void:
	await get_tree().create_timer(secs * Engine.time_scale).timeout

## Until something is true, or for this long.
func until(what: Callable, secs: float) -> bool:
	while secs > 0.0:
		if what.call(): return true
		await get_tree().process_frame
		secs -= get_process_delta_time() / Engine.time_scale
	return false

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func shot(n: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])

func g() -> Game: return main.game
func me() -> Player: return main.game.me
func grid() -> BuildGrid: return main.game.grid
func ground(x: float, z: float) -> Vector3: return Vector3(x, Island.data.height(x, z), z)

func do_solo() -> void:
	main.play_solo()
	me().bot = {idle = true}
	await wait(0.2)
	print("phase ", g().phase, " wave ", g().wave, " pos ", me().global_position)

# ------------------------------------------------------------------------------ moving about
## Points the camera at a place in the world.
func aim(p: Vector3) -> void:
	for i in 5:
		var d := p - me().cam.global_position
		me().yaw = atan2(-d.x, -d.z)
		me().pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await get_tree().process_frame

func stand(x: float, z: float, yaw := 0.0) -> void:
	me().put(ground(x, z) + Vector3(0, 0.05, 0))
	me().yaw = yaw
	me().pitch = -0.05
	me()._mercy = 99999.0
	await wait(0.4)

## Stands [param back] metres from a spot, looking at it.
func face(p: Vector3, back: float, inside := Vector3.ZERO) -> void:
	var o := (inside - p) if inside != Vector3.ZERO else Vector3(0, 0, 1)
	o.y = 0.0
	var at := p + o.normalized() * back
	me().put(Vector3(at.x, p.y, at.z))
	me()._mercy = 99999.0
	me().yaw = atan2(-(p.x - at.x), -(p.z - at.z))
	me().pitch = -0.1
	await wait(0.5)

func press(what: String, pause := 0.12) -> void:
	me().bot[what + "!"] = true
	await wait(pause)

## One click with the left hand (0) or the right one (1), chosen first if need be.
func click(hand := 0, pause := 0.12) -> void:
	if me().arsenal.sel != hand: await press(["fire", "fire2"][hand], 0.05)
	await press(["fire", "fire2"][hand], pause)

func pull() -> void:
	me().bot["fire!"] = true
	await get_tree().process_frame
	await get_tree().process_frame

func hold_e(secs: float) -> void:
	me().bot = {"idle": true, "interact": true, "interact!": true}
	await wait(secs)
	me().bot = {"idle": true}
	await wait(0.2)

func quiet() -> void:
	g().hud.headline = {}

# ----------------------------------------------------------------------------------- goods
func rich(points := 99999, stuff := 900) -> void:
	for s: Dictionary in g().stats.values():
		s.points = points
		s.wood = stuff; s.stone = stuff; s.metal = stuff
	g()._dirty = true

## Puts something into a hand, whatever it takes.
func grab(item: String, hand := 0, n := 5) -> void:
	if Weapons.is_gun(item):
		if not me().arsenal.has(item): me().arsenal.give(item)
	elif me().pack.count(item) < n:
		if multiplayer.is_server(): g().give_item(me().id, item, n - me().pack.count(item))
		else: g().ask_craft.rpc_id(1, item, n - me().pack.count(item)); await wait(0.4)
	await frames(2)
	if me().pack.slots[Pack.HAND + hand] != item: me().arsenal.hold(item, hand)
	await wait(0.36)

func spawn(kind: int, at: Vector3, still := true) -> Zombie:
	at.y = Island.data.height(at.x, at.z)
	var z := g().horde.spawn(kind, at)
	z.begin(Zombie.WALK, 1.0)
	if still: z.pace_want = 0.01
	return z

# --------------------------------------------------------------------------------- building
## Sets a part down without asking anybody. x and z are any spot inside the square or next to the edge.
func put(kind: String, tier: int, x: float, z: float, turn := 0, lift := 0, more := {}) -> Piece:
	var s: String = Parts.DATA[kind].slot
	var type := BuildGrid.FLAT if s == "flat" else BuildGrid.SLOPE if s == "slope" else BuildGrid.SPOT if s == "spot" else BuildGrid.EDGE_X if turn % 2 == 0 else BuildGrid.EDGE_Z
	var u := 1.5 if type == BuildGrid.SPOT else 3.0
	var a := roundi((x - BuildGrid.ORIGIN) / u) if type == BuildGrid.EDGE_Z else floori((x - BuildGrid.ORIGIN) / u)
	var b := roundi((z - BuildGrid.ORIGIN) / u) if type == BuildGrid.EDGE_X else floori((z - BuildGrid.ORIGIN) / u)
	var q: int = more.get("q", BuildGrid.ground_notch(kind, type, a, b, turn)) + lift
	if Net.online:          # friends have to see it as well
		var id := grid().next_id
		grid()._spawned.rpc(id, kind, tier, BuildGrid.key(type, q, a, b), turn, more.get("planks", 0))
		return grid().piece_at(id)
	return grid().spawn(grid().next_id, kind, tier, BuildGrid.key(type, q, a, b), turn, -1.0, more.get("planks", 0), more.get("open", false))

## The test house in the middle of the clearing, 12 x 9 m: a door in the north and one in the south, eight windows
## and a flat roof. mat: 0 wood, 1 stone, 2 metal.
const HOUSE := Rect2(-6, 84, 12, 9)
func house(mat := 0, boards := 5, roof := true) -> void:
	var h := HOUSE
	for i in 4:
		var x := h.position.x + 1.5 + i * 3.0
		put("door" if i == 1 else "window", mat, x, h.position.y, 0, 0, {planks = 0 if i == 1 else boards})
		put("door" if i == 2 else "window", mat, x, h.end.y, 2, 0, {planks = 0 if i == 2 else boards})
	for i in 3:
		var z := h.position.y + 1.5 + i * 3.0
		put("window" if i == 1 else "wall", mat, h.position.x, z, 1, 0, {planks = boards if i == 1 else 0})
		put("window" if i == 1 else "wall", mat, h.end.x, z, 3, 0, {planks = boards if i == 1 else 0})
	if roof:
		for i in 4:
			for j in 3: put("floor", mat, h.position.x + 1.5 + i * 3.0, h.position.y + 1.5 + j * 3.0, 0, BuildGrid.STOREY, {q = 0})
	await frames(3)

## A block of rooms, wide x wide squares and tall storeys, to see what a lot of building costs.
func big_base(wide: int, tall: int) -> void:
	for k in tall:
		for i in wide + 1:
			for j in wide:
				var kind: String = ["wall", "window", "door", "wall"][(i + j + k) % 4]
				if i % 2 == 0: put(kind, (i + k) % 3, -12.0 + i * 3.0, 85.5 + j * 3.0 - wide, 1, 0, {q = k * BuildGrid.STOREY, planks = 3 if kind == "window" else 0})
				if i % 2 == 0: put(kind, (j + k) % 3, -10.5 + j * 3.0, 84.0 + i * 3.0 - wide, 0, 0, {q = k * BuildGrid.STOREY, planks = 3 if kind == "window" else 0})
		for i in wide:
			for j in wide: put("floor", (i + j) % 3, -10.5 + i * 3.0, 85.5 + j * 3.0 - wide, 0, 0, {q = (k + 1) * BuildGrid.STOREY})
	print("  %d parts" % grid().pieces.size())

func parts(kind: String) -> Array[Piece]:
	var list: Array[Piece] = []
	for p: Piece in grid().pieces.values():
		if p.kind == kind: list.append(p)
	return list

# -------------------------------------------------------------------------------- how fast
class Tick:
	extends Node
	static var t0 := 0
	static var total := 0
	static var p0 := 0
	static var ptotal := 0
	var last := false
	func _process(_dt: float) -> void:
		if last: total += Time.get_ticks_usec() - t0
		else: t0 = Time.get_ticks_usec()
	func _physics_process(_dt: float) -> void:
		if last: ptotal += Time.get_ticks_usec() - p0
		else: p0 = Time.get_ticks_usec()

## Measures real frame times for a while and says where the time goes.
func gauge(label: String, secs: float) -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	if not has_node("tick0"):
		for i in 2:
			var k := Tick.new()
			k.name = "tick%d" % i
			k.last = i == 1
			k.process_priority = 9999 * (i * 2 - 1)
			k.process_physics_priority = 9999 * (i * 2 - 1)
			add_child(k)
	await wait(0.4)
	var t0 := Time.get_ticks_usec()
	var last := t0
	var n := 0
	var worst := 0.0
	var game_secs := 0.0
	var sum := {proc = 0.0, phys = 0.0, gpu = 0.0, cpu = 0.0}
	Tick.total = 0
	Tick.ptotal = 0
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		worst = maxf(worst, (t - last) / 1000.0)
		last = t
		n += 1
		game_secs += get_process_delta_time()
		sum.gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		sum.cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	sum.proc = Tick.total / 1000.0
	sum.phys = Tick.ptotal / 1000.0
	var real := (Time.get_ticks_usec() - t0) / 1e6
	print("PERF %-12s %5.1f fps  worst %5.0f ms  script %4.1f  physics %4.1f  draw-cpu %4.1f  gpu %4.1f  game/real %.2f  draws %d  prims %dk  mem %d MB  tex %d MB" % [label, n / real, worst, sum.proc / n, sum.phys / n, sum.cpu / n, sum.gpu / n, game_secs / real,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])

## Times single systems by calling their frame function many times.
func clock_it(label: String, times: int, what: Callable) -> void:
	var t := Time.get_ticks_usec()
	for i in times: what.call()
	print("COST %-22s %.2f ms" % [label, (Time.get_ticks_usec() - t) / 1000.0 / times])

# ------------------------------------------------------------------------------ a real keyboard and mouse
func send(e: InputEvent) -> void:
	Input.parse_input_event(e)

func key_down(code: int, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code as Key; e.keycode = code as Key; e.pressed = down
	send(e)

func key(code: int, secs := 0.05, after := 0.15) -> void:
	key_down(code); await wait(secs)
	key_down(code, false); await wait(after)

var _at := Vector2(640, 360)

var shifted := false          ## clicks count as made with Shift held

func button_down(which: int, down := true) -> void:
	var e := InputEventMouseButton.new()
	e.shift_pressed = shifted
	e.button_index = which as MouseButton; e.pressed = down; e.position = _at; e.global_position = _at
	if down: e.button_mask = (1 << (which - 1)) as MouseButtonMask
	send(e)

func pad(which: int) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = which as JoyButton; e.pressed = down
		send(e); await wait(0.1)

func mouse(which: int, secs := 0.05, after := 0.15) -> void:
	button_down(which); await wait(secs)
	button_down(which, false); await wait(after)

func move_to(p: Vector2, mask := 0) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p; e.global_position = p; e.relative = p - _at; e.button_mask = mask as MouseButtonMask
	_at = p
	send(e)
	await frames(1)

## Where a spot on a control is on the glass.
func glass(c: Control, p: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * (c.get_global_transform_with_canvas() * p)

func click_on(c: Control, p: Vector2, which := MOUSE_BUTTON_LEFT) -> void:
	await move_to(glass(c, p))
	await mouse(which)

func drag_on(c: Control, from: Vector2, to: Vector2) -> void:
	await move_to(glass(c, from))
	button_down(MOUSE_BUTTON_LEFT); await frames(2)
	for i in 5: await move_to(glass(c, from.lerp(to, (i + 1) / 5.0)), 1)
	button_down(MOUSE_BUTTON_LEFT, false); await wait(0.15)

## The middle of a slot on a panel.
func mid(b: SlotBoard, i: int) -> Vector2:
	for c in b.cells:
		if c.kind == "slot" and c.i == i: return c.rect.get_center()
	return Vector2.ZERO
