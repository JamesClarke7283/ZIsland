# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node3D
## Compiles every script in the project.
func _ready() -> void:
	var bad := 0
	var stack := ["res://scripts", "res://tools", "res://tests"]
	while stack.size() > 0:
		var d: String = stack.pop_back()
		for s in DirAccess.get_directories_at(d): stack.append(d + "/" + s)
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				var s: Variant = load(d + "/" + f)
				if s == null or not (s as GDScript).can_instantiate():
					if s == null or not (s as GDScript).is_tool():
						print("BAD ", d + "/" + f); bad += 1
	print("checked, bad: ", bad)
	print("@@DONE")
	get_tree().quit(mini(bad, 1))
