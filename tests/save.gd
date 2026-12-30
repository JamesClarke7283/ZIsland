# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends "res://tests/base.gd"
## The one thing the game remembers: best score and best wave. Runs only with a data folder of its own:
##   XDG_DATA_HOME=/tmp/somewhere godot --headless --path . res://tests/run.tscn -- test=save keep=1 do=saving
func file() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(Best.FILE)) if FileAccess.file_exists(Best.FILE) else {}

func score(n: int, wave: int, phase := Game.NIGHT) -> void:
	g().stats[1].score = n; g().wave = wave; g().phase = phase

func do_saving() -> void:
	var home := OS.get_environment("XDG_DATA_HOME")
	if home == "" or not OS.get_user_data_dir().begins_with(home):
		print("  not here: this would touch the player's own record"); return
	print("  data folder ", OS.get_user_data_dir())
	ok(file().is_empty() and Best.score == 0, "a fresh start knows no record")
	# closing the window in the middle of a night
	main.play_solo(); me().bot = {idle = true}; await wait(0.2)
	score(500, 3)
	main.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	ok(file() == {"score": 500.0, "wave": 3.0}, "closing the window keeps the record", file())
	# leaving during the day before wave 6: five waves done
	score(400, 6, Game.PREP)
	main._back(""); await wait(0.3)
	ok(file() == {"score": 500.0, "wave": 5.0}, "leaving keeps the better of each", file())
	# the end of a run
	main.play_solo(); me().bot = {idle = true}; await wait(0.2)
	g()._set_phase.rpc(Game.NIGHT, 2, 0.0); await wait(0.2)
	g().stats[1].score = 900
	me()._mercy = 0.0; me().ducks = 0
	me().ouch(9999.0, me().global_position + Vector3(2, 0, 0), 3.0)
	for i in 80:
		await wait(0.1)
		if g().phase == Game.OVER: break
	ok(g().phase == Game.OVER and file() == {"score": 900.0, "wave": 5.0}, "so does losing", file())
	ok(g().result.new_score and not g().result.new_wave, "the end page knows which record fell", g().result)
	# a worse run changes nothing
	g().begin(); await wait(0.2)
	score(100, 1); main._back(""); await wait(0.2)
	ok(file() == {"score": 900.0, "wave": 5.0}, "a worse run changes nothing", file())
	# and the next start finds it
	Best.score = 0; Best.wave = 0; Best._loaded = false; Best.fetch()
	ok(Best.score == 900 and Best.wave == 5, "the next start finds it", [Best.score, Best.wave])
	var kept := []
	for f in DirAccess.get_files_at("user://"): kept.append(f)
	print("  files kept: ", kept, "  folders: ", DirAccess.get_directories_at("user://"))
