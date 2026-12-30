# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node
## Sound playback: pooled 3D and flat voices, random takes, fading loops and cross-faded music.
## Files live in assets/audio/<name>.* or <name>_1.*, <name>_2.* ... for different takes.

const DIR := "res://assets/audio/"
const VOICES_3D := 26
const VOICES_2D := 12
const SILENT := -60.0
const TRIM := -2.5              ## keeps gunfights from drowning the music

var _bank := {}                 ## name -> Array of streams (paths until first used)
var heard := {}                 ## name -> times played, read by the sound test
var _last := {}                 ## name -> the take played last, so it is not repeated
var _busy_until := {}           ## name -> msec, stops a hundred copies in one frame
var _spatial: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _loops := {}                ## id -> {p, want, speed}
var _music: Array[Dictionary] = []      ## two decks: {p, amp, want, speed, db}
var _deck := 0
var _music_now := ""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_scan()
	for i in VOICES_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"Effects"
		p.unit_size = 7.0
		p.max_db = 0.0
		p.max_distance = 90.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 0.8
		add_child(p)
		_spatial.append(p)
	for i in VOICES_2D:
		_flat.append(_player(&"Effects"))
	for i in 2:
		_music.append({p = _player(&"Music"), amp = 0.0, want = 0.0, speed = 1.0, db = 0.0})


func _exit_tree() -> void:
	for n: String in _bank:         # collect whatever was still loading
		for f: Variant in _bank[n]:
			if f is String and not n.begins_with("music_"):
				ResourceLoader.load_threaded_get(f)


func _player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _scan() -> void:
	for f in ResourceLoader.list_directory(DIR):
		if not (f.ends_with(".ogg") or f.ends_with(".wav") or f.ends_with(".mp3")):
			continue
		var n := f.get_basename()
		var cut := n.rfind("_")
		if cut > 0 and n.substr(cut + 1).is_valid_int():
			n = n.substr(0, cut)
		if not _bank.has(n):
			_bank[n] = []
		_bank[n].append(DIR + f)
		if not n.begins_with("music_"):
			ResourceLoader.load_threaded_request(DIR + f)       # ready before the first shot


func _pick(n: String) -> AudioStream:
	var list: Array = _bank.get(n, [])
	if list.is_empty():
		return null
	var i := _rng.randi() % list.size()
	if list.size() > 1 and i == int(_last.get(n, -1)):
		i = (i + 1) % list.size()
	_last[n] = i
	heard[n] = int(heard.get(n, 0)) + 1
	if list[i] is String:
		list[i] = load(list[i]) if n.begins_with("music_") else ResourceLoader.load_threaded_get(list[i])
	return list[i]


func has(n: String) -> bool:
	return _bank.has(n)


## Plays a sound at a place in the world.
func at(n: String, p: Vector3, db := 0.0, pitch := 1.0, gap_ms := 28) -> void:
	var t := Time.get_ticks_msec()
	if t < int(_busy_until.get(n, 0)):
		return
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_squared_to(p) > 8100.0:
		return
	var s := _pick(n)
	if s == null:
		return
	_busy_until[n] = t + gap_ms
	var v := _spatial[0]
	var best := INF
	for k in _spatial:
		if not k.playing:
			v = k
			break
		var left := k.stream.get_length() - k.get_playback_position()
		if left < best:
			best = left
			v = k
	v.stream = s
	v.position = p
	v.volume_db = db + TRIM
	v.pitch_scale = pitch * _rng.randf_range(0.93, 1.07)
	v.play()


## Plays a sound straight into the player's ears.
func ui(n: String, db := 0.0, pitch := 1.0, vary := 0.0) -> void:
	for v in _flat:
		if v.playing:
			continue
		var s := _pick(n)
		if s:
			v.stream = s
			v.volume_db = db + TRIM
			v.pitch_scale = pitch * (1.0 + _rng.randf_range(-vary, vary))
			v.play()
		return


## Starts, updates or (volume below -50) fades out a named looping sound. Speed is in dB per second.
func hold(id: String, n: String, db: float, pitch := 1.0, speed := 500.0) -> void:
	if not _loops.has(id):
		if db < -50.0:
			return
		_loops[id] = {p = _player(&"Effects"), want = SILENT, speed = speed}
	var l: Dictionary = _loops[id]
	var p: AudioStreamPlayer = l.p
	l.want = maxf(db, SILENT)
	l.speed = speed
	p.pitch_scale = pitch
	if db >= -50.0 and not p.playing:
		var s := _pick(n)
		if s == null:
			return
		if s is AudioStreamOggVorbis:
			s.loop = true
		p.stream = s
		p.volume_db = SILENT if speed < 100.0 else db
		p.play()


func stop_loops() -> void:
	for l: Dictionary in _loops.values():
		l.want = SILENT
		l.speed = 200.0


func music(n: String, fade := 1.5, db := -7.0) -> void:
	if n == _music_now:
		return
	_music_now = n
	_music[_deck].want = 0.0
	_music[_deck].speed = 1.0 / maxf(fade, 0.01)
	_deck = 1 - _deck
	var d := _music[_deck]
	var p: AudioStreamPlayer = d.p
	p.stop()
	d.amp = 0.0
	d.want = 0.0
	var s := _pick(n)
	if s == null:
		return
	if s is AudioStreamOggVorbis or s is AudioStreamMP3:
		s.loop = true
	d.want = 1.0
	d.speed = 1.0 / maxf(fade, 0.01)
	d.db = db
	p.stream = s
	p.volume_db = SILENT
	p.play()


func _process(dt: float) -> void:
	for d in _music:
		var p: AudioStreamPlayer = d.p
		if not p.playing:
			continue
		d.amp = move_toward(d.amp, d.want, dt * d.speed)
		p.volume_db = maxf(d.db + linear_to_db(sqrt(maxf(d.amp, 0.000001))), SILENT)
		if d.amp <= 0.0 and d.want <= 0.0:
			p.stop()
	for l: Dictionary in _loops.values():
		var p: AudioStreamPlayer = l.p
		if not p.playing:
			continue
		p.volume_db = move_toward(p.volume_db, l.want, dt * l.speed)
		if p.volume_db <= -50.0 and l.want <= -50.0:
			p.stop()
