# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Batch
extends MultiMeshInstance3D
## One draw call for many copies of the same mesh. Slots are handed out and recycled,
## so live objects (walls, crates, coins) stay cheap however many there are.

const GONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -900, 0))

var _xf: Array[Transform3D] = []
var _data: Array[Color] = []
var _free: Array[int] = []


func setup(mesh: Mesh, mat: Material, offset := Transform3D.IDENTITY) -> Batch:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 16
	mm.visible_instance_count = 0
	multimesh = mm
	material_override = mat
	set_meta("offset", offset)
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return self


## Builds a batch from the first (or named) mesh inside a model file.
static func from_model(path: String, mat: Material, part := "") -> Batch:
	var sc: Node = (load(path) as PackedScene).instantiate()
	var b := Batch.new()
	for n: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		var is_part := n.name.begins_with("leaf") or n.name.begins_with("lid") or n.name.begins_with("head") or n.name.begins_with("flame") or n.name.begins_with("sign")
		if (part == "" and not is_part) or (part != "" and n.name.begins_with(part)):
			b.setup(n.mesh, mat)
			b.name = path.get_file().get_basename() + ("_" + part if part else "")
			break
	sc.free()
	return b


func add(xf: Transform3D, data := Color(0, 0, 0, 0)) -> int:
	var i: int
	if _free.is_empty():
		i = _xf.size()
		_xf.append(xf)
		_data.append(data)
		if i >= multimesh.instance_count:
			multimesh.instance_count = maxi(16, multimesh.instance_count * 2)
			for k in _xf.size():
				multimesh.set_instance_transform(k, _xf[k])
				multimesh.set_instance_custom_data(k, _data[k])
		multimesh.visible_instance_count = _xf.size()
	else:
		i = _free.pop_back()
	move(i, xf)
	tag(i, data)
	return i


func remove(i: int) -> void:
	if i < 0 or i >= _xf.size() or _free.has(i):
		return
	move(i, GONE)
	_free.append(i)


func move(i: int, xf: Transform3D) -> void:
	_xf[i] = xf
	multimesh.set_instance_transform(i, xf)


func where(i: int) -> Transform3D:
	return _xf[i]


func tag(i: int, data: Color) -> void:
	_data[i] = data
	multimesh.set_instance_custom_data(i, data)


func clear() -> void:
	_xf.clear()
	_data.clear()
	_free.clear()
	multimesh.visible_instance_count = 0
