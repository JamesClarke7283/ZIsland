# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Player
extends CharacterBody3D
## One survivor. The peer that owns it reads the controls and moves it; everybody else
## watches it glide between updates. Health belongs to the owner, damage comes from the host.

enum {ALIVE, DOWN, DEAD}

const WALK := 4.6
const SPRINT := 7.2
const AIMING := 2.9
const CRAWL := 0.9
const JUMP := 6.3
const GRAVITY := 17.0
const STEP := 0.46              ## tallest ledge walked up without jumping
const WADE := -1.12             ## deepest ground a survivor walks into
const SEND_GAP := 0.05
const BLEED := 40.0             ## seconds a downed survivor holds on
const REGEN_AFTER := 4.5
const MASK := 1 | 2

var id := 1
var mine := false
var game: Game
var rig: Rig
var arsenal: Arsenal
var builder: Builder
var pack := Pack.new()
var cam: Camera3D

var life := ALIVE
var downed: bool:
	get: return life != ALIVE
var hp := 100.0
var max_hp := 100.0
var ducks := 0                  ## second chances in the bag
var stamina := 1.0
var yaw := 0.0
var pitch := 0.0
var aiming := false
var sprinting := false
var bleed := 0.0
var helped := 0.0               ## 0..1, how far a teammate got with picking us up
var held := "pistol"            ## what the left hand shows, the one for the left mouse button
var held2 := "axe_wood"         ## and what the right hand shows
var side := -1.0                ## camera over the right (1) or left (-1) shoulder
var focus := {}                 ## what E would do right now, see _find_focus()
var hold_t := 0.0               ## 0..1 progress of holding E
var sight := {}                 ## world hit under the crosshair
var sight_from := Vector3.ZERO
var sight_foe: Zombie
var sight_at := Vector3.ZERO
var quarry := -1                ## tree or rock in front of us, see Wilds
var loose: Piece                ## the part our pickaxe would knock loose
var watching: Player            ## who a fallen survivor's camera follows
var bot := {}                   ## tests drive the survivor through this instead of the keyboard

var _spot := Vector3.ZERO       ## smoothed position the body and camera use
var _was := Vector3.ZERO
var _hurt_ago := 99.0
var _mercy := 0.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _airtime := 0.0
var _send := 0.0
var _aim_t := 0.0
var _down_t := 0.0
var _dist := 2.9
var _side := -1.0
var _hand_side := -1.0
var _over := 1.0
var _kick := Vector2.ZERO       ## recoil still to be applied to the view
var _trauma := 0.0
var _shake_t := 0.0
var _fov := 72.0
var _stride := 0.0
var _focus_wait := 0.0
var _hold_armed := false
var _hold_done := false
var _hold_for := 0.0
var _tag_kick := 0.0
var _net_from := Vector3.ZERO
var _net_to := Vector3.ZERO
var _net_t := 1.0
var _net_vel := Vector3.ZERO
var _net_yaw := 0.0
var _net_pitch := 0.0
var _ball := SphereShape3D.new()
var _cast := PhysicsShapeQueryParameters3D.new()
var _push := Vector3.ZERO
var _air_now := false


func _init() -> void:
	collision_layer = 4
	collision_mask = MASK
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.42
	wall_min_slide_angle = deg_to_rad(6.0)
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.32
	s.height = 1.6
	c.shape = s
	c.position.y = 0.8
	add_child(c)
	_ball.radius = 0.17
	_cast.shape = _ball
	_cast.collision_mask = MASK


func _ready() -> void:
	mine = id == multiplayer.get_unique_id()
	rig = Rig.new()
	add_child(rig)
	rig.dress(Net.look_of(id))
	rig.equip(held, 0)
	rig.equip(held2, 1)
	arsenal = Arsenal.new()
	arsenal.me = self
	arsenal.game = game
	arsenal.name = "Arsenal"
	arsenal.set_multiplayer_authority(id)
	add_child(arsenal)
	_spot = global_position
	_was = global_position
	_net_from = global_position
	_net_to = global_position
	if mine:
		builder = Builder.new()
		builder.me = self
		builder.game = game
		add_child(builder)
		cam = Camera3D.new()
		cam.top_level = true
		cam.near = 0.06
		cam.far = 1500.0
		cam.fov = Settings.values.fov
		add_child(cam)
		cam.current = true
		if Fx.current:
			Fx.current.shook.connect(_on_boom)


func title() -> String:
	return Net.look_of(id).get("name", "Survivor")


# --------------------------------------------------------------------------- controls
func _free() -> bool:
	return bot.is_empty() and game.controls_on()


func _down(action: String) -> bool:
	if not bot.is_empty():
		return bot.get(action, false)
	return Input.is_action_pressed(action) and game.controls_on()


func _hit(action: String) -> bool:
	if not bot.is_empty():
		var v: bool = bot.get(action + "!", false)
		bot.erase(action + "!")
		return v
	return Input.is_action_just_pressed(action) and game.controls_on()


func _unhandled_input(e: InputEvent) -> void:
	if not mine or not _free():
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		turn(e.relative * 0.0023)


func turn(by: Vector2) -> void:
	var k := float(Settings.values.sensitivity) * lerpf(1.0, 0.75, _aim_t) * (cam.fov / float(Settings.values.fov) if cam else 1.0)
	yaw = wrapf(yaw - by.x * k, -PI, PI)
	pitch = clampf(pitch - by.y * k * (-1.0 if Settings.values.invert_y else 1.0), -1.35, 1.35)


# --------------------------------------------------------------------------- movement
func _physics_process(dt: float) -> void:
	if not mine:
		return
	_was = global_position
	if life == DEAD:
		velocity = Vector3.ZERO
		return
	var want := Vector2.ZERO
	if not bot.is_empty():
		want = bot.get("move", Vector2.ZERO)
	elif _free():
		want = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	if want.length() > 1.0:
		want = want.normalized()
	var ahead := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var dir := ahead * want.y + right * want.x
	aiming = life == ALIVE and (_down("aim") or _down("fire2") and arsenal.right_aims()) and arsenal.can_aim()
	var wants_sprint := _down("sprint") and want.y > 0.35 and not aiming and life == ALIVE and arsenal.calm() and hold_t <= 0.0
	if wants_sprint and stamina > (0.02 if sprinting else 0.22):
		sprinting = true
		stamina = maxf(stamina - dt / 7.5, 0.0)
	else:
		sprinting = false
		stamina = minf(stamina + dt / (4.0 if want == Vector2.ZERO else 5.5), 1.0)
	var top := SPRINT if sprinting else AIMING if aiming else WALK
	if want.y < -0.2:
		top *= 0.86
	top *= arsenal.weight()
	if life == DOWN:
		top = CRAWL
	var ground := Island.data.height(global_position.x, global_position.z)
	var wet := global_position.y < -0.3
	if wet:
		top *= 0.7
	var on_floor := is_on_floor()
	var flat := Vector3(velocity.x, 0, velocity.z)
	flat = flat.lerp(dir * top, 1.0 - exp(-(13.0 if on_floor else 3.2) * dt))
	_push = _push.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * dt))
	velocity.x = flat.x
	velocity.z = flat.z

	_coyote = 0.11 if on_floor else _coyote - dt
	_jump_buffer = 0.13 if _hit("jump") else _jump_buffer - dt
	if _jump_buffer > 0.0 and _coyote > 0.0 and life == ALIVE:
		velocity.y = JUMP * (0.8 if wet else 1.0)
		_coyote = 0.0
		_jump_buffer = 0.0
		Sfx.at("jump", global_position, -12.0)
	elif not on_floor:
		velocity.y -= GRAVITY * dt
	_shove_out(dt)
	var pushed := velocity + _push
	var saved := velocity
	velocity = pushed
	if on_floor and saved.y <= 0.0:
		_step_up(dt)
	move_and_slide()
	velocity = Vector3(velocity.x - _push.x, velocity.y, velocity.z - _push.z)

	# never fall through the world, never swim off
	ground = Island.data.height(global_position.x, global_position.z)
	if global_position.y < ground - 0.6:
		global_position.y = ground + 0.05
		velocity.y = 0.0
	if ground < WADE and global_position.y < -0.55:
		_back_ashore()

	if is_on_floor():
		if _airtime > 0.35:
			Sfx.at("land", global_position, -8.0)
			if Fx.current and ground > 0.0:
				Fx.current.puff(global_position, 4, 0.5, Color(0.86, 0.8, 0.68))
		_airtime = 0.0
	else:
		_airtime += dt
	_footsteps(dt, wet)


func _back_ashore() -> void:
	var g := Vector2(Island.data.height(global_position.x + 1.0, global_position.z) - Island.data.height(global_position.x - 1.0, global_position.z),
		Island.data.height(global_position.x, global_position.z + 1.0) - Island.data.height(global_position.x, global_position.z - 1.0))
	if g.length() < 0.001:
		g = -Vector2(global_position.x, global_position.z)
	g = g.normalized()
	for i in 12:
		if Island.data.height(global_position.x, global_position.z) >= WADE:
			break
		global_position.x += g.x * 0.05
		global_position.z += g.y * 0.05
	velocity.x = 0.0
	velocity.z = 0.0


## Climbs small ledges such as kerbs, porches and dock edges.
func _step_up(dt: float) -> void:
	var h := Vector3(velocity.x, 0, velocity.z)
	if h.length() < 0.6:
		return
	var go := h.normalized() * maxf(h.length() * dt, 0.10)
	if not test_move(global_transform, go):
		return
	var lift := Vector3(0, STEP, 0)
	if test_move(global_transform, lift):
		return
	var up := global_transform.translated(lift)
	if test_move(up, go):
		return
	var over := up.translated(go)
	var hit := KinematicCollision3D.new()
	if test_move(over, -lift, hit) and hit.get_normal().y > 0.7:
		var y := over.origin.y + hit.get_travel().y
		if y - global_position.y > 0.03:
			global_position.y = y


## Zombies are not physics bodies, so keep a survivor from walking through them.
func _shove_out(dt: float) -> void:
	for z in game.horde.zombies:
		if z.act == Zombie.RISE and z.act_t < z.act_len * 0.6:
			continue
		var o := global_position - z.position
		if absf(o.y) > 1.6:
			continue
		o.y = 0.0
		var r := float(z.info.radius) * (0.75 if z.crawling else 1.0) + 0.30
		var l := o.length()
		if l < r and l > 0.01:
			_push += o / l * (r - l) * 60.0 * dt
	_push = _push.limit_length(5.0)


func _footsteps(dt: float, wet: bool) -> void:
	var v := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor() or v < 1.0 or life != ALIVE:
		return
	_stride += v * dt
	if _stride > lerpf(1.45, 2.3, clampf((v - 4.0) / 3.0, 0.0, 1.0)):
		_stride = 0.0
		step_sound(wet)


func step_sound(wet: bool) -> void:
	var p := global_position
	if wet:
		Sfx.at("step_water", p, -9.0)
		if Fx.current:
			Fx.current.puff(Vector3(p.x, 0.05, p.z), 3, 0.4, Color(0.85, 0.96, 1.0))
		return
	var above := p.y - Island.data.height(p.x, p.z)
	var n := "step_wood" if above > 0.04 else "step_grass"
	Sfx.at(n, p, -14.0 if not sprinting else -11.0)


# -------------------------------------------------------------------------- each frame
func _process(dt: float) -> void:
	_down_t = move_toward(_down_t, 1.0 if life != ALIVE else 0.0, dt * 3.0)
	if mine:
		_owner_frame(dt)
	else:
		_mirror_frame(dt)
	rig.rotation.y = yaw
	var v := Basis(Vector3.UP, -yaw) * (velocity if mine else _net_vel)
	rig.move = Vector2(v.x, -v.z)
	rig.aim_pitch = pitch
	rig.aiming = aiming
	rig.downed = life == DOWN
	rig.raised = lerpf(rig.raised, 0.0 if sprinting else 1.0, 1.0 - exp(-14.0 * dt))
	rig.visible = life != DEAD
	if _tag_kick > 0.0:
		_tag_kick = maxf(_tag_kick - dt * 4.0, 0.0)
		rig.flash(_tag_kick * 0.8)


func _owner_frame(dt: float) -> void:
	if _free():
		var pad := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		if pad != Vector2.ZERO:
			turn(pad * pad.length() * dt * 2.6)
	var k := Engine.get_physics_interpolation_fraction()
	_spot = _was.lerp(global_position, k) if _was.distance_squared_to(global_position) < 4.0 else global_position
	rig.global_position = _spot
	rig.airborne = _airtime > 0.12

	# recoil climbs quickly and settles back part of the way
	var up := _kick * (1.0 - exp(-22.0 * dt))
	_kick -= up
	pitch = clampf(pitch + up.y, -1.35, 1.35)
	yaw += up.x

	_mercy -= dt
	_hurt_ago += dt
	if life == ALIVE and hp < max_hp and _hurt_ago > REGEN_AFTER:
		hp = minf(hp + 17.0 * dt, max_hp)
	if life == DOWN:
		bleed -= dt
		helped = maxf(helped - dt * 0.35, 0.0)
		if bleed <= 0.0:
			_set_life.rpc(DEAD)
	_camera(dt)
	_look()
	if life == ALIVE and not builder.on and _hit("swap_shoulder"):
		_over = -_over
	_shoulder()
	_hotbar()
	_interact(dt)
	RenderingServer.global_shader_parameter_set("pusher", Vector4(_spot.x, _spot.y, _spot.z, 0.75))
	_send -= dt
	if _send <= 0.0 and game.player_count() > 1:
		_send = SEND_GAP
		var f := (1 if aiming else 0) | (2 if sprinting else 0) | (4 if rig.airborne else 0) | (8 if rig.reload_t >= 0.0 else 0)
		for to in game.friends():
			_state.rpc_id(to, global_position, velocity, yaw, pitch, f, clampi(int(hp / max_hp * 255.0), 0, 255), Pack.code(held) | Pack.code(held2) << 8)


## Number keys swap the hand used last with a slot, the wheel walks through all of them.
func _hotbar() -> void:
	if life != ALIVE:
		return
	for i in Parts.HOTBAR:
		if _hit("slot_%d" % (i + 1)):
			arsenal.trade_slot(i)
	var by := (1 if _hit("next_weapon") else 0) - (1 if _hit("prev_weapon") else 0)
	if by != 0:
		arsenal.cycle(by)


## Over which shoulder the camera looks. Our own back would hide what the hand on the far side does, so it goes to
## the side of the hand in use: the chosen one, or the one with the gun while aiming. Q asks for the other shoulder.
func _shoulder() -> void:
	var l := arsenal.hands[0].item
	var r := arsenal.hands[1].item
	var use := arsenal.sel
	if aiming:
		use = arsenal.hand_of(arsenal.gun)
	elif (l == "") != (r == ""):
		use = 1 if l == "" else 0
	if not arsenal.both_guns():
		_hand_side = 1.0 if use == 1 else -1.0
	side = _hand_side * _over


func _camera(dt: float) -> void:
	_aim_t = move_toward(_aim_t, 1.0 if aiming else 0.0, dt * 6.5)
	var e := smoothstep(0.0, 1.0, _aim_t)
	var wide := lerpf(0.78, 0.68, e)
	var was := _side
	_side = lerpf(_side, side, 1.0 - exp(-9.0 * dt))
	if life == ALIVE:
		_swing(was * wide, _side * wide)
	var spot := _spot
	var low := _down_t
	if life == DEAD:
		if watching == null or not is_instance_valid(watching) or watching.life == DEAD:
			watching = null
			for p in game.living():
				watching = p
		if watching:
			spot = watching.rig.global_position
			low = 0.0
	var b := Basis.from_euler(Vector3(pitch, yaw, 0))
	var head := spot + Vector3(0, lerpf(1.56, 0.95, low), 0)
	var off := _side * wide
	var c := head + b.x * off * _sweep(head, b.x * off)
	var far := lerpf(2.95, 1.95, e)
	if builder.on and not aiming:
		far = 3.7
	if life == DEAD:
		far = 4.4
	var room := _sweep(c, b.z * far) * far
	_dist = room if room < _dist else lerpf(_dist, room, 1.0 - exp(-7.0 * dt))
	_shake_t += dt
	_trauma = maxf(_trauma - dt * 1.7, 0.0)
	var s := _trauma * _trauma * float(Settings.values.shake)
	var rock := Vector3(sin(_shake_t * 47.0) + sin(_shake_t * 31.0), sin(_shake_t * 41.0 + 2.0) + sin(_shake_t * 29.0), sin(_shake_t * 37.0 + 4.0)) * s * 0.035
	cam.global_transform = Transform3D(b * Basis.from_euler(rock), c + b.z * _dist)
	var goal := float(Settings.values.fov)
	var scope := arsenal.scope()
	if aiming:
		goal = scope if scope > 0.0 else goal * 0.72
	elif sprinting:
		goal += 5.0
	_fov = lerpf(_fov, goal, 1.0 - exp(-(16.0 if aiming else 9.0) * dt))
	cam.fov = _fov
	rig.set_ghost(_dist < 0.75 or (aiming and scope > 0.0 and _aim_t > 0.6))


## Keeps the crosshair on whatever it points at while the camera slides from one shoulder to the other.
func _swing(from: float, to: float) -> void:
	if absf(to - from) < 0.0002 or not (sight or sight_foe):
		return
	var o := sight_at - _spot
	var ahead := Vector2(o.x, o.z).dot(Vector2(-sin(yaw), -cos(yaw)))
	if ahead < 1.0:
		return
	ahead = maxf(ahead, 2.0)
	yaw += atan2(to, sqrt(ahead * ahead + from * from - to * to)) - atan2(from, ahead)


## True while looking through a sniper scope.
func scoped() -> bool:
	return aiming and arsenal.scope() > 0.0 and _aim_t > 0.6


func _sweep(from: Vector3, motion: Vector3) -> float:
	_cast.transform = Transform3D(Basis.IDENTITY, from)
	_cast.motion = motion
	return get_world_3d().direct_space_state.cast_motion(_cast)[0]


## Where shots start: in front of the chest, on the camera's side.
func eye() -> Vector3:
	return _spot + Vector3(0, lerpf(1.42, 0.72, _down_t), 0) + Vector3(cos(yaw), 0, -sin(yaw)) * 0.22 * _side


## Works out what sits under the crosshair.
func _look() -> void:
	var d := -cam.global_basis.z
	var from := cam.global_position + d * maxf((eye() - cam.global_position).dot(d), 0.0)
	var reach := 260.0
	sight_from = from
	sight = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * reach, MASK))
	var stop := from.distance_to(sight.position) if sight else reach
	sight_foe = null
	sight_at = from + d * stop
	for z in game.horde.zombies:
		var r := z.ray(from, d, stop)
		if r:
			stop = r.t
			sight_foe = z
			sight_at = r.at


func kick(up: float) -> void:
	_kick += Vector2(randf_range(-0.35, 0.35), 1.0) * up * 0.0105


func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


func _on_boom(at: Vector3, strength: float) -> void:
	var d := at.distance_to(global_position)
	shake(strength * clampf(1.0 - d / 32.0, 0.0, 1.0))


## The built part under the crosshair, if it is within arm's reach.
func near_piece() -> Piece:
	var from := global_position + Vector3(0, 1.1, 0)
	if sight and sight.collider is Piece and sight.position.distance_to(from) < 3.5:
		return sight.collider
	# mats of spikes and wire can't be bumped into, so look for them around the spot we look at
	if sight and sight.position.distance_to(from) < 3.5:
		return game.grid.nearest(sight.position, 0.95, func(q: Piece) -> bool: return q.collision_layer == 0)
	return null


## A floor or a ramp just appeared where we stand: up we go.
func lift_onto(p: Piece) -> void:
	if life == DEAD or not p.type in [BuildGrid.FLAT, BuildGrid.SLOPE]:
		return
	var o := global_position - p.position
	if absf(o.x) > 1.8 or absf(o.z) > 1.8:
		return
	var top := BuildGrid.top_at(p, clampf(global_position.x, p.position.x - 1.5, p.position.x + 1.5), clampf(global_position.z, p.position.z - 1.5, p.position.z + 1.5))
	var bottom := top - 0.25 if p.kind == "floor" else p.position.y
	if global_position.y < top and global_position.y + 1.62 > bottom:
		global_position.y = top + 0.04
		velocity.y = maxf(velocity.y, 0.0)


# --------------------------------------------------------------------------- the E key
func _find_focus() -> Dictionary:
	if life != ALIVE:
		return {}
	var here := global_position
	var look := Vector3(-sin(yaw), 0, -cos(yaw))
	for p in game.everyone():
		if p != self and p.life == DOWN and p.global_position.distance_to(here) < 2.3:
			return {what = "help", who = p, text = "Hold [E] to pick up " + p.title(), secs = 2.6}
	# whatever is closest to the middle of the view wins
	var out := {}
	var score := 2.9
	var thing := game.loot.nearest(here, 2.3, look)
	if thing:
		out = thing
		score = _intent(game.loot.boxes[thing.id].at, look)
	for v: Array in Island.data.marks.vending:
		var at := Vector3(v[0], v[1], v[2])
		if at.distance_to(here) < 2.5 and (at - here).normalized().dot(look) > 0.1 and _intent(at, look) < score:
			score = _intent(at, look)
			out = {what = "shop", at = at, text = "[E]  Brain-O-Matic"}
	if game.grid.pieces.is_empty() and game.grid.ruins.is_empty():
		return out if not out.is_empty() else _find_friend()
	var best: Piece = null
	for p in game.grid.around(here):
		var c := p.centre()
		if absf(c.y - (here.y + 1.0)) > 2.0 or Vector2(c.x - here.x, c.z - here.z).length() > 2.6:
			continue
		if not (p.kind == "vendor" or p.is_barricade() or p.hp < p.max_hp - 1.0):
			continue
		var s := _intent(c, look)
		if s < score:
			score = s
			best = p
	if best == null:
		var k := game.grid.ruin_near(here, look, minf(score, 3.0))
		if k >= 0:
			var r: Array = game.grid.ruins[k]
			var item := Parts.item_of(r[0], r[1])
			return {what = "ruin", id = k, secs = 0.7, cost = {} if pack.count(item) > 0 else Parts.cost(item),
				text = "Hold [E] to rebuild the %s  (%s)" % [Parts.title(r[0], r[1]).to_lower(), "you have one" if pack.count(item) > 0 else Parts.cost_text(Parts.cost(item))]}
		return out if not out.is_empty() else _find_friend()
	if best.kind == "vendor":
		return {what = "shop", at = best.position, piece = best, text = "[E]  Brain-O-Matic"}
	var bits := PackedStringArray()
	out = {what = "piece", piece = best, secs = 0.0, cost = {}}
	if best.kind == "door":
		out.tap = true
		bits.append("[E]  %s door" % ("Close" if best.open else "Open") if best.planks == 0 else "Boarded up")
	if best.is_barricade() and best.planks < Parts.PLANKS and not (best.kind == "door" and best.open):
		out.secs = 0.5
		out.cost = {wood = Parts.PLANK_WOOD}
		bits.append("Hold [E] to board up  %d/%d  (%d wood)" % [best.planks, Parts.PLANKS, Parts.PLANK_WOOD])
	elif best.hp < best.max_hp - 1.0:
		out.secs = 0.5
		out.cost = Parts.mend_cost(best.kind, best.tier)
		bits.append("Hold [E] to repair  %d%%  (%s)" % [int(best.health_ratio() * 100.0), Parts.cost_text(out.cost)])
	if bits.is_empty():
		return {}
	out.text = "    ".join(bits)
	return out


## Somebody to trade with.
func nearest_friend(reach: float) -> Player:
	var best: Player = null
	for p in game.everyone():
		if p != self and p.life == ALIVE and p.global_position.distance_to(global_position) < reach:
			reach = p.global_position.distance_to(global_position)
			best = p
	return best


func _find_friend() -> Dictionary:
	var p := nearest_friend(3.4)
	return {what = "friend", who = p, text = "[T]  Trade with " + p.title()} if p else {}


## How much we seem to mean a spot: near and straight ahead scores low.
func _intent(at: Vector3, look: Vector3) -> float:
	var o := Vector3(at.x - global_position.x, 0, at.z - global_position.z)
	return o.length() + (1.0 - o.normalized().dot(look)) * 1.6


func _interact(dt: float) -> void:
	_focus_wait -= dt
	if _focus_wait <= 0.0:
		_focus_wait = 0.08
		var f := _find_focus()
		if f.get("piece") != focus.get("piece") or f.get("what") != focus.get("what") or f.get("id") != focus.get("id"):
			_hold_for = 0.0
			_hold_done = false
		focus = f
		var p := near_piece()
		quarry = -1 if p else game.wilds.target(self)
		loose = p if arsenal.hands[arsenal.sel].item.begins_with("pickaxe") else null
	if _hit("interact"):
		_hold_armed = true
		_hold_done = false
		_hold_for = 0.0
		if not focus.is_empty() and float(focus.get("secs", 0.0)) <= 0.0:
			_hold_armed = false
			if focus.get("tap", false):
				_use_tap(focus)
			else:
				_use(focus)
	var pressed := _down("interact")
	if not pressed:
		if _hold_armed and not _hold_done and focus.get("tap", false) and _hold_for < 0.28:
			_use_tap(focus)
		_hold_armed = false
		_hold_for = 0.0
	var secs := float(focus.get("secs", 0.0))
	if pressed and _hold_armed and secs > 0.0:
		_hold_for += dt
		hold_t = clampf(_hold_for / secs, 0.0, 1.0)
		if focus.what == "help":
			focus.who.help_from.rpc_id(focus.who.id, hold_t)
		if _hold_for >= secs:
			_hold_for = 0.0
			_hold_done = true
			_use(focus)
			_focus_wait = 0.0
	else:
		hold_t = 0.0
	var tool: bool = hold_t > 0.0 and focus.get("what") in ["piece", "ruin"] and _hold_for > 0.12
	var show: String = "hammer" if tool else pack.slots[Pack.HAND]
	if show != held:
		held = show
		rig.equip(held, 0)
	if pack.slots[Pack.HAND + 1] != held2:
		held2 = pack.slots[Pack.HAND + 1]
		rig.equip(held2, 1)
	if tool:
		rig.recoil = maxf(rig.recoil, absf(sin(_hold_for * 12.0)))


func _use_tap(f: Dictionary) -> void:
	if f.what == "piece" and is_instance_valid(f.piece) and f.piece.planks == 0:
		game.grid.ask_door.rpc_id(1, f.piece.id)


func _use(f: Dictionary) -> void:
	var cost: Dictionary = f.get("cost", {})
	if not game.can_pay(id, cost):
		game.hud.toast("You need %s" % Parts.cost_text(cost))
		Sfx.ui("nope", -9.0)
		return
	match f.what:
		"piece":
			if is_instance_valid(f.piece):
				game.grid.ask_fix.rpc_id(1, f.piece.id)
		"ruin":
			game.grid.ask_rebuild.rpc_id(1, f.id)
		"help":
			game.ask_revive.rpc_id(1, f.who.id)
		"shop":
			game.hud.open_shop()
		"loot":
			game.loot.ask_open.rpc_id(1, f.id)


# ----------------------------------------------------------------------------- health
## From the host: something hit us.
@rpc("any_peer", "call_local", "reliable", 1)
func ouch(dmg: float, from: Vector3, knock: float) -> void:
	if not mine or multiplayer.get_remote_sender_id() > 1 or life != ALIVE or _mercy > 0.0:
		return
	hp -= dmg
	_hurt_ago = 0.0
	_tag_kick = 1.0
	shake(clampf(dmg / 45.0, 0.12, 0.7))
	var d := global_position - from
	d.y = 0.0
	if d.length() > 0.05:
		_push += d.normalized() * knock
	game.hud.hurt_from(from, dmg)
	Sfx.ui("hurt", -4.0, 1.0, 0.08)
	if hp <= 0.0:
		if ducks > 0:
			ducks -= 1
			hp = max_hp
			_mercy = 3.0
			game.quack.rpc_id(1)
			return
		hp = 0.0
		_set_life.rpc(DOWN)


@rpc("authority", "call_local", "reliable", 1)
func _set_life(l: int) -> void:
	life = l
	helped = 0.0
	if l == DOWN:
		bleed = BLEED
		Sfx.at("down", global_position, 0.0)
		game.note_down(self)
	elif l == DEAD:
		if Fx.current:
			Fx.current.puff(global_position + Vector3(0, 0.5, 0), 10, 1.2, Color(0.95, 0.95, 1.0))


## From the host: back on our feet, either picked up on the spot or at the start of a day.
@rpc("any_peer", "call_local", "reliable", 1)
func rise(at: Vector3, health: float) -> void:
	if multiplayer.get_remote_sender_id() > 1:
		return
	life = ALIVE
	helped = 0.0
	rig.cheer = 0.0
	if at != Vector3.INF:
		put(at)
	if mine:
		hp = max_hp * health
		_mercy = 2.5
		_hurt_ago = 0.0
	if Fx.current:
		Fx.current.sparkle(global_position + Vector3(0, 1, 0), 18, Color(0.6, 1.0, 0.7))
	Sfx.at("revive", global_position, -2.0)


@rpc("any_peer", "call_local", "unreliable", 1)
func help_from(t: float) -> void:
	helped = maxf(helped, t)


func put(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	_was = at
	_spot = at
	_net_from = at
	_net_to = at


func reset() -> void:
	life = ALIVE
	max_hp = 100.0
	hp = 100.0
	ducks = 0
	stamina = 1.0
	_mercy = 1.0
	quarry = -1
	arsenal.reset()


# ------------------------------------------------------------------------- networking
@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _state(p: Vector3, v: Vector3, y: float, x: float, f: int, h: int, w: int) -> void:
	_net_from = global_position
	_net_to = p
	if _net_from.distance_squared_to(p) > 25.0:
		_net_from = p
	_net_t = 0.0
	_net_vel = v
	_net_yaw = y
	_net_pitch = x
	aiming = f & 1 != 0
	sprinting = f & 2 != 0
	_air_now = f & 4 != 0
	if f & 8 and rig.reload_t < 0.0:
		rig.reload_t = 0.0
	hp = h / 255.0 * max_hp
	var a := Pack.decode(w & 255)
	var b := Pack.decode(w >> 8 & 255)
	if a != held:
		held = a
		rig.equip(a, 0)
	if b != held2:
		held2 = b
		rig.equip(b, 1)


func _mirror_frame(dt: float) -> void:
	_net_t += dt / (SEND_GAP * 1.25)
	global_position = _net_from.lerp(_net_to, minf(_net_t, 1.0)) + _net_vel * maxf(minf(_net_t, 3.0) - 1.0, 0.0) * SEND_GAP
	_spot = global_position
	velocity = _net_vel
	yaw = lerp_angle(yaw, _net_yaw, 1.0 - exp(-18.0 * dt))
	pitch = lerpf(pitch, _net_pitch, 1.0 - exp(-18.0 * dt))
	rig.airborne = _air_now
	if rig.reload_t >= 0.0:
		rig.reload_t += dt / 1.5
		if rig.reload_t >= 1.0:
			rig.reload_t = -1.0
	if life == DOWN:
		bleed = maxf(bleed - dt, 0.0)
	var v := Vector2(_net_vel.x, _net_vel.z).length()
	if v > 1.0 and not _air_now and life == ALIVE:
		_stride += v * dt
		if _stride > 2.0:
			_stride = 0.0
			step_sound(global_position.y < -0.3)
