# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node
## Loads one test by name:  godot --path . res://tests/run.tscn -- test=flow_test
func _ready() -> void:
	Best.keep = false               # no test touches the player's own record and settings, unless it asks for that, see base.gd
	Settings.keep = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("test="):
			var n := Node3D.new()
			n.name = "Test"
			n.set_script(load("res://tests/%s.gd" % a.get_slice("=", 1)))
			add_child(n)
