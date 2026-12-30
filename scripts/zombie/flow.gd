# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Flow
extends RefCounted
## Distance-to-nearest-player field shared by the whole horde.
## Solved on a worker thread with a bucket queue; distances are in 0.2 m steps.
## Nodes are those of BuildNav: the island's cells first, then the floors and ramps people built.

const N := BuildNav.N
const N2 := BuildNav.N2
const FAR := 1 << 28

var dist := PackedInt32Array()     ## latest finished field, for the ground
var up := {}                       ## the same for everything built: node -> distance
var solve_ms := 0.0
var busy := false

var _task := -1
var _result := PackedInt32Array()
var _result_up := {}
# what the running task looks at, copied so building can go on meanwhile
var _paths: PackedByteArray
var _mask := PackedByteArray()
var _ways := {}
var _falls := {}
var _seen := -1


func _init() -> void:
	dist.resize(N2)
	dist.fill(FAR)


## Distance from a node to the nearest player.
func at(n: int) -> int:
	if n < 0:
		return FAR
	return dist[n] if n < N2 else up.get(n, FAR)


## Starts a new solve unless one is still running. sources: node, head start, node, head start...
func request(sources: PackedInt32Array, nav: BuildNav, limit := 520) -> void:
	if busy:
		return
	busy = true
	if _seen != nav.version:
		_seen = nav.version
		_paths = nav.paths.duplicate()
		_mask = nav.mask.duplicate()
		_ways = nav.ways.duplicate()       # the lists inside are replaced, never edited
		_falls = nav.falls.duplicate()
	_task = WorkerThreadPool.add_task(_solve.bind(sources, limit), false, "horde flow field")


## Call every frame. Returns true when a fresh field just arrived.
func poll() -> bool:
	if not busy or not WorkerThreadPool.is_task_completed(_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_task)
	busy = false
	dist = _result
	up = _result_up
	return true


func finish() -> void:
	if busy:
		WorkerThreadPool.wait_for_task_completion(_task)
		busy = false


func _solve(sources: PackedInt32Array, limit: int) -> void:
	var t0 := Time.get_ticks_usec()
	var d := PackedInt32Array()
	d.resize(N2)
	d.fill(FAR)
	var u := {}
	var links := _paths
	var mask := _mask
	var buckets: Array[PackedInt32Array] = []
	buckets.resize(limit + 520)
	for i in range(0, sources.size(), 2):
		_offer(sources[i], sources[i + 1], d, u, buckets)
	for b in limit:
		var q := buckets[b]
		var i := 0
		var s5 := b + 5
		var s7 := b + 7
		while i < q.size():
			var c := q[i]
			i += 1
			if c >= N2:
				if u[c] == b:
					_relax_built(c, b, d, u, buckets)
				continue
			if d[c] != b:
				continue
			if mask[c]:
				_relax_built(c, b, d, u, buckets)
				continue
			var bits := links[c]
			if bits & 1 and d[c + 1] > s5:
				d[c + 1] = s5
				buckets[s5].append(c + 1)
			if bits & 2 and d[c + N] > s5:
				d[c + N] = s5
				buckets[s5].append(c + N)
			if bits & 4 and d[c - 1] > s5:
				d[c - 1] = s5
				buckets[s5].append(c - 1)
			if bits & 8 and d[c - N] > s5:
				d[c - N] = s5
				buckets[s5].append(c - N)
			if bits & 16 and d[c + N + 1] > s7:
				d[c + N + 1] = s7
				buckets[s7].append(c + N + 1)
			if bits & 32 and d[c + N - 1] > s7:
				d[c + N - 1] = s7
				buckets[s7].append(c + N - 1)
			if bits & 64 and d[c - N - 1] > s7:
				d[c - N - 1] = s7
				buckets[s7].append(c - N - 1)
			if bits & 128 and d[c - N + 1] > s7:
				d[c - N + 1] = s7
				buckets[s7].append(c - N + 1)
	_result = d
	_result_up = u
	solve_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _offer(n: int, v: int, d: PackedInt32Array, u: Dictionary, buckets: Array[PackedInt32Array]) -> void:
	if n < 0 or v >= buckets.size():
		return
	if n < N2:
		if v < d[n]:
			d[n] = v
			buckets[v].append(n)
	elif v < u.get(n, FAR):
		u[n] = v
		buckets[v].append(n)


func _relax_built(c: int, b: int, d: PackedInt32Array, u: Dictionary, buckets: Array[PackedInt32Array]) -> void:
	for k in 4:
		var s := BuildNav.hop_in(c, k, _paths, _mask, _ways)
		if s >= 0 and not s & BuildNav.DROP:         # where they drop down, nobody climbs back up
			_offer(s >> 10, b + (s & 511), d, u, buckets)
	for k in range(4, 8):
		_offer(BuildNav.diagonal_in(c, k, _paths, _mask, _ways), b + 7, d, u, buckets)
	var f: PackedInt32Array = _falls.get(c, BuildNav.NONE)
	for i in range(0, f.size(), 2):
		_offer(f[i], b + f[i + 1], d, u, buckets)
