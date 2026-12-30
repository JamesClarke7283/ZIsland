# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Best
## The only progress ZIsland keeps: the highest score and the highest wave ever reached.

const FILE := "user://best.json"

static var score := 0
static var wave := 0
static var keep := true         ## tests switch this off so they never touch the real record
static var _loaded := false


static func fetch() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(FILE):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if d is Dictionary:
		score = maxi(int(d.get("score", 0)), 0)
		wave = maxi(int(d.get("wave", 0)), 0)


## Stores a result if it beats the record. Returns which records fell.
static func submit(new_score: int, new_wave: int) -> Dictionary:
	fetch()
	var out := {score = new_score > score, wave = new_wave > wave}
	if out.score or out.wave:
		score = maxi(score, new_score)
		wave = maxi(wave, new_wave)
		if not keep:
			return out
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify({score = score, wave = wave}))
	return out
