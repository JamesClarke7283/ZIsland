# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node3D
## Contact sheet of the survivor holding every weapon.  test=rig_test out=/tmp/x.png mode=guns|moves|zombies|attacks
var args := {}
func _ready() -> void:
	for a in OS.get_cmdline_user_args(): args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8fd3e8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("8f8ad6")
	env.environment.ambient_light_energy = 0.75
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff1d0"); sun.light_energy = 1.15
	sun.rotation_degrees = Vector3(-48, 30, 0); sun.shadow_enabled = true
	add_child(sun)
	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); floor_m.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("a8d96a"); floor_m.material_override = fm
	add_child(floor_m)
	Island.data = load(Island.DATA)
	var mode: String = args.get("mode", "guns")
	var list := []
	var cols := 6
	if mode == "guns":
		for g: String in Weapons.ORDER + ["hammer", ""]: list.append(g)
	elif mode == "moves":
		list = ["idle", "walk", "run", "sprint", "strafe", "back", "jump", "downed", "reload", "bat1", "bat2", "throw"]
	elif mode == "zombies":
		for k in 6: list.append([k, "walk"])
		for k in 6: list.append([k, "attack"])
	else:
		for t: String in ["crawl", "crawl2", "rise", "vault", "noarm", "headless", "fall1", "fall2", "front", "spit", "slam", "noleg"]: list.append([0 if t != "spit" and t != "slam" else (4 if t == "spit" else 5), t])
	var spots := []
	for i in list.size():
		var at := Vector3((i % cols - (cols - 1) * 0.5) * 1.9, 0, (i / cols) * -3.2)
		spots.append(at)
		if mode == "guns" or mode == "moves":
			var r := Rig.new()
			add_child(r)
			r.dress({shirt = i, skin = i % 5, hair = i, hat = i % 5, pants = i})
			r.position = at
			r.rotation.y = PI + float(args.get("turn", "0.6"))
			if mode == "guns":
				r.equip(list[i]); r.aiming = i % 2 == 0
			else:
				r.equip("rifle" if i != 3 else "smg")
				match list[i]:
					"walk": r.move = Vector2(0, 3)
					"run": r.move = Vector2(0, 4.8)
					"sprint": r.move = Vector2(0, 7.2); r.raised = 0.0
					"strafe": r.move = Vector2(4, 1)
					"back": r.move = Vector2(1, -4)
					"jump": r.airborne = true
					"downed": r.downed = true
					"reload": r.reload_t = 0.4
					"bat1": r.set_meta("sw", 0.12)
					"bat2": r.set_meta("sw", 0.38)
					"throw": r.throw_t = 0.45
		else:
			var z := Zombie.new()
			z.build(list[i][0])
			add_child(z)
			z.revive(i + 1, at, PI + float(args.get("turn", "0.5")), i * 7 + int(args.get("seed", "3")))
			z.begin(Zombie.WALK, 1.0)
			z.set_meta("mode", list[i][1])
			z.set_meta("at", at)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = float(args.get("fov", "18"))
	cam.look_at_from_position(Vector3(0, 6.0, 19.5), Vector3(float(args.get("cx", "0")), float(args.get("cy", "0.9")), -1.6))
	cam.current = true
	for f in 40:
		await get_tree().process_frame
		for n in get_children():
			if n is Rig and n.has_meta("sw"): n.swing_t = n.get_meta("sw")
			if n is Rig and mode == "moves" and n.reload_t >= 0.0: n.reload_t = 0.4
			if n is Rig and n.throw_t >= 0.0: n.throw_t = 0.45
			if n is Zombie:
				var m: String = n.get_meta("mode")
				var walk := {0: 1.5, 1: 5.0, 2: 1.5, 3: 1.2, 4: 1.6, 5: 1.9}[n.kind] as float
				if m in ["attack", "spit", "slam", "vault", "rise"]:
					var a: int = {"attack": Zombie.ATTACK, "spit": Zombie.SPIT, "slam": Zombie.SLAM, "vault": Zombie.VAULT, "rise": Zombie.RISE}[m]
					n.act = a; n.act_len = 1.0; n.act_t = {"attack": 0.33, "spit": 0.4, "slam": 0.62, "vault": 0.5, "rise": 0.55}[m]
				elif f == 3 and m.begins_with("crawl"): n.sever(Foes.LEG_L, Vector3.UP, 0.1)
				elif f == 3 and m == "noarm": n.sever(Foes.ARM_R, Vector3.UP, 0.1)
				elif f == 3 and m == "noleg": n.sever(Foes.LEG_R, Vector3.UP, 0.1); n.sever(Foes.ARM_L, Vector3.UP, 0.1)
				elif f == 3 and m == "headless": n.sever(Foes.HEAD, Vector3.UP, 0.1); n.die(Zombie.HEADLESS, Vector3.BACK, 1.0)
				elif f == 3 and m.begins_with("fall"): n.die(Zombie.FALL_BACK, Vector3.BACK, 1.0)
				elif f == 3 and m == "front": n.die(Zombie.FALL_FRONT, Vector3.BACK, 1.0)
				if m in ["fall1"] and n.act_t > 0.3: n.act_t = 0.3
				n._last = n.position - Vector3(0, 0, walk * 0.016)
				n.animate(0.016, Vector3(0, 2, 6), Vector3(0, 0, -1))
				if m != "headless": n.position = n.get_meta("at")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/rig.png"))
	print("@@DONE"); get_tree().quit()
