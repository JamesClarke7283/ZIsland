# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
@tool
extends EditorScenePostImport
## Runs on every GLB: swaps the glTF material for the shared cel-shaded one.
## Plants get the wind material, everything else the toon material with an ink outline.

func _post_import(scene: Node) -> Object:
	var file := get_source_file()
	var mat := "res://materials/toon.tres"
	if file.contains("/nature/"):
		var n := file.get_file().get_basename()
		mat = "res://materials/plant.tres"
		for p in ["tree_", "palm_", "bush", "hedge", "banana", "mushroom", "lily"]:
			if n.begins_with(p):
				mat = "res://materials/tree.tres"
		for p in ["rock_", "ore_", "cloud_", "pebbles", "log", "stump", "driftwood", "shells", "pumpkin", "cabbage"]:
			if n.begins_with(p):
				mat = "res://materials/static.tres"
	elif file.contains("/weapons/"):
		mat = "res://materials/toon_shiny.tres"
	_apply(scene, load(mat))
	return scene


func _apply(n: Node, m: Material) -> void:
	if n is MeshInstance3D and n.mesh:
		for i in n.mesh.get_surface_count():
			n.mesh.surface_set_material(i, m)
		n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for c in n.get_children():
		_apply(c, m)
