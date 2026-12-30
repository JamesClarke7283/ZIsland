# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Piece
extends StaticBody3D
## One built part. Visuals live in shared batches owned by [BuildGrid]; this node is
## the collision shape plus state.

var id := 0
var kind := "wall"
var tier := 0
var type := 0          ## where it goes: BuildGrid.EDGE_X, EDGE_Z, FLAT, SLOPE or SPOT
var q := 0             ## height in notches
var a := 0             ## grid column
var b := 0             ## grid row
var turn := 0          ## quarter turns around Y
var slot := 0          ## unique slot key, see BuildGrid.key()
var grounded := false  ## stands on the island itself
var hp := 100.0
var max_hp := 100.0
var planks := 0
var plank_hp := 0.0
var open := false
var look := Transform3D.IDENTITY   ## where its picture stands, fences lean with the hill
var body_index := -1   ## slot in the main batch
var part_index := -1   ## slot in the door-leaf batch
var plank_index: Array[int] = []
var flash := 0.0
var wobble := 0.0
var glow := 0.0
var swing := 0.0       ## door leaf angle, 0 = shut
var head: Node3D       ## turret head
var cooldown := 0.0
var target_id := -1

var leaf_shape: CollisionShape3D


func _box(size: Vector3, at: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.position = at
	add_child(c)
	return c


## Parts that carry others: walls, floors, ramps and roofs.
func frame() -> bool:
	return Parts.DATA[kind].frame


func build_shapes() -> void:
	collision_layer = 2
	collision_mask = 0
	match kind:
		"wall":
			_box(Vector3(3.0, 3.0, 0.22), Vector3(0, 1.5, 0))
		"window":
			_box(Vector3(0.84, 3.0, 0.24), Vector3(-1.08, 1.5, 0))
			_box(Vector3(0.84, 3.0, 0.24), Vector3(1.08, 1.5, 0))
			_box(Vector3(1.32, 1.0, 0.24), Vector3(0, 0.5, 0))
			_box(Vector3(1.32, 0.85, 0.24), Vector3(0, 2.575, 0))
		"door":
			_box(Vector3(0.84, 3.0, 0.24), Vector3(-1.08, 1.5, 0))
			_box(Vector3(0.84, 3.0, 0.24), Vector3(1.08, 1.5, 0))
			_box(Vector3(1.32, 0.6, 0.24), Vector3(0, 2.7, 0))
			leaf_shape = _box(Vector3(1.32, 2.4, 0.16), Vector3(0, 1.2, 0))
		"fence":
			_box(Vector3(3.0, 1.0, 0.18), Vector3(0, 0.5, 0))
		"floor":
			_box(Vector3(3.0, 0.2, 3.0), Vector3(0, -0.1, 0))
		"stairs":
			var c := CollisionShape3D.new()
			var s := ConvexPolygonShape3D.new()
			# exactly 45 degrees, so one ramp runs into the next without a bump
			s.points = PackedVector3Array([Vector3(-1.5, 0, 1.5), Vector3(1.5, 0, 1.5), Vector3(-1.5, 0, -1.5), Vector3(1.5, 0, -1.5), Vector3(-1.5, 3.05, -1.5), Vector3(1.5, 3.05, -1.5), Vector3(-1.5, 0.05, 1.5), Vector3(1.5, 0.05, 1.5)])
			c.shape = s
			add_child(c)
		"roof":
			var c := CollisionShape3D.new()
			var s := ConvexPolygonShape3D.new()
			s.points = PackedVector3Array([Vector3(-1.5, 0, 1.5), Vector3(1.5, 0, 1.5), Vector3(-1.5, 0, -1.5), Vector3(1.5, 0, -1.5), Vector3(-1.5, 0.12, 1.5), Vector3(1.5, 0.12, 1.5), Vector3(-1.5, 0.12, -1.5), Vector3(1.5, 0.12, -1.5), Vector3(0, 1.5, 0)])
			c.shape = s
			add_child(c)
		"turret":
			_box(Vector3(0.8, 1.2, 0.8), Vector3(0, 0.6, 0))
		"torch":
			_box(Vector3(0.2, 1.8, 0.2), Vector3(0, 0.9, 0))
		"vendor":
			_box(Vector3(1.4, 2.3, 0.74), Vector3(0, 1.15, 0))
	if get_child_count() == 0:
		collision_layer = 0


func health_ratio() -> float:
	return clampf(hp / max_hp, 0.0, 1.0)


func is_barricade() -> bool:
	return kind == "window" or kind == "door"


## True when a zombie can climb straight through.
func vaultable() -> bool:
	return kind == "window" and planks == 0


func blocks_path() -> bool:
	match kind:
		"wall", "fence":
			return true
		"door":
			return not open or planks > 0
		"window":
			return true
	return false


func title() -> String:
	return Parts.title(kind, tier)


func centre() -> Vector3:
	return global_position + Vector3(0, {"floor": 0.0, "stairs": 1.5, "roof": 0.7, "fence": 0.6, "wire": 0.5, "spikes": 0.3, "mine": 0.1, "turret": 0.8, "torch": 1.4, "vendor": 1.2}.get(kind, 1.5), 0)
