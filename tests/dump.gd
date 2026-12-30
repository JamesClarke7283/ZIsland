# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node3D
func _ready() -> void:
	for m in ["characters/z_walker", "characters/player", "weapons/minigun"]:
		var s: Node = (load("res://assets/models/%s.glb" % m) as PackedScene).instantiate()
		for n in s.find_children("*", "", true, false):
			print(m, "  ", s.get_path_to(n), "  ", n.get_class(), "  ", (n.get_blend_shape_count() if n is MeshInstance3D else ""), " mat=", (n.mesh.surface_get_material(0).resource_path if n is MeshInstance3D else ""))
			if n is Skeleton3D:
				var o := []
				for i in n.get_bone_count(): o.append(n.get_bone_name(i))
				print("   bones ", o)
		s.free()
	print("@@DONE"); get_tree().quit()
