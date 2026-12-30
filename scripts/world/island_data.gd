# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name IslandData
extends Resource
## Everything the game needs to know about the baked island besides its meshes:
## ground heights, a walkability grid for the horde, colliders and points of interest.

const SAMPLES := 257          ## height samples per side
const STEP := 2.0             ## metres between samples
const HALF := 256.0
const NAV := 384              ## navigation cells per side, 1 m each
const NAV_HALF := 192

## Neighbour order used by [member links]: bit n is set when a zombie can step that way.
const DX: Array[int] = [1, 0, -1, 0, 1, -1, -1, 1]
const DZ: Array[int] = [0, 1, 0, -1, 1, 1, -1, -1]

@export var heights: PackedFloat32Array
@export var floors: PackedFloat32Array      ## standing height per nav cell (docks and bridges included)
@export var links: PackedByteArray          ## 8 direction bits per nav cell, 0 = blocked
@export var trunks: PackedFloat32Array      ## x, z, radius of thin round obstacles
@export var shapes: Array[Shape3D]
@export var shape_ids: PackedInt32Array
@export var shape_xf: PackedFloat32Array    ## 12 floats per collider: basis columns, origin
@export var marks: Dictionary
@export var yard: Array
# everything that can be chopped or mined, one entry each, see Wilds
@export var wild_batches: PackedStringArray      ## batches that hold them, as paths inside the geometry scene
@export var wild_batch: PackedInt32Array
@export var wild_slot: PackedInt32Array          ## index inside that batch
@export var wild_shape: PackedInt32Array         ## its collider, an index in shape_ids, -1 for soft ones
@export var wild_kind: PackedByteArray           ## Wilds.TREE, ROCK or ORE
@export var wild_at: PackedFloat32Array          ## x, y, z, yaw in degrees, scale, radius
@export var dig := PackedInt32Array()             ## boulders, then ore, that can be reached on foot: what the maps show


## Ground height at a world position. Matches the triangles of the terrain mesh.
func height(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / STEP, 0.0, SAMPLES - 1.001)
	var fz := clampf((z + HALF) / STEP, 0.0, SAMPLES - 1.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	var k := j * SAMPLES + i
	var h10 := heights[k + 1]
	var h01 := heights[k + SAMPLES]
	if u + v <= 1.0:
		var h00 := heights[k]
		return h00 + (h10 - h00) * u + (h01 - h00) * v
	var h11 := heights[k + SAMPLES + 1]
	return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)


func normal(x: float, z: float) -> Vector3:
	return Vector3(height(x - 1.0, z) - height(x + 1.0, z), 2.0, height(x, z - 1.0) - height(x, z + 1.0)).normalized()


static func cell(x: float, z: float) -> int:
	var i := int(floorf(x)) + NAV_HALF
	var j := int(floorf(z)) + NAV_HALF
	if i < 0 or j < 0 or i >= NAV or j >= NAV:
		return -1
	return j * NAV + i


static func cell_pos(c: int) -> Vector2:
	return Vector2(c % NAV - NAV_HALF + 0.5, c / NAV - NAV_HALF + 0.5)
