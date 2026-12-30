# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends Node
## Connection handling: hosting, joining, the player roster, and finding games on the local network.
## The host runs the world; everyone else sends what they do and mirrors the result.

signal roster_changed
signal joined
signal failed(reason: String)
signal closed(reason: String)
signal peer_ready(id: int)
signal peer_gone(id: int)
signal games_found(list: Array)

const VERSION := 3                 ## goes up whenever the rules or the island change, see _hello
const PORT := 24565
const BEACON_PORT := 24566
const MAX_PLAYERS := 6
const MAGIC := "zisland-beacon"
const LEASE := 24 * 3600           ## seconds until a router closes the port by itself, should the game ever crash

var roster := {}          ## peer id -> look dictionary
var online := false
var port_note := ""
var wave_now := 0         ## shown in the server browser
var _beacon: PacketPeerUDP
var _ear: PacketPeerUDP
var _beat := 0.0
var _around := {}         ## where the beacon goes: to this computer and to everyone near it
var _found := {}
var _tag := ""            ## tells our own beacons apart when they arrive over several network cards
var _router: Router       ## lets friends in from the internet, if the host wants that
var _leaving: Array[Router] = []      ## still being asked, but their game is over


## A request to open a port, and the port once it is open.
class Router extends RefCounted:
	var port := 0
	var note := "Your router did not answer. Friends on your network can still join."
	var open := false
	var over := false
	var asking := Thread.new()
	var upnp := UPNP.new()

	## Takes a few seconds, so it runs in its thread.
	func ask() -> void:
		if upnp.discover(2000, 2) != UPNP.UPNP_RESULT_SUCCESS or not upnp.get_gateway() or not upnp.get_gateway().is_valid_gateway():
			return
		for secs: int in [LEASE, 0]:          # some routers only open a port for good
			if over:
				return
			if upnp.add_port_mapping(port, port, "ZIsland", "UDP", secs) == UPNP.UPNP_RESULT_SUCCESS:
				open = true
				note = "Friends can join at %s, port %d" % [upnp.query_external_address(), port]
				return

	func close() -> void:
		if open:
			upnp.delete_port_mapping(port, "UDP")
			open = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_disconnected.connect(_on_gone)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _drop("Could not reach that game." + (" If your Mac asked about the network, allow it and try again." if OS.get_name() == "macOS" else "")))
	multiplayer.server_disconnected.connect(func() -> void: _drop("The connection to the host broke." if multiplayer.multiplayer_peer.broken else "The host closed the game.", true))
	solo()


## Quitting and closing the window both end here. Nobody is left waiting, and no port stays open.
func _exit_tree() -> void:
	if online:
		multiplayer.multiplayer_peer.close()
	_shut_router()
	var until := Time.get_ticks_msec() + 3000
	for r in _leaving:
		while r.asking.is_alive() and Time.get_ticks_msec() < until:
			OS.delay_msec(10)
		if not r.asking.is_alive():
			r.asking.wait_to_finish()
			r.close()


func me() -> int:
	return multiplayer.get_unique_id()


func is_host() -> bool:
	return multiplayer.is_server()


## For how many seconds a guest has not heard from the host, who normally has something to say all the time.
func silence() -> float:
	return 0.0 if is_host() else (Time.get_ticks_msec() - multiplayer.multiplayer_peer.heard) / 1000.0


## Fresh single-player roster.
func solo() -> void:
	online = false
	roster = {1: Settings.look()}


func host(port: int, share := false) -> String:
	leave()
	var line := Link.new()
	if line.host(port, MAX_PLAYERS - 1) != OK:
		return "Port %d is busy. Try another one." % port
	multiplayer.multiplayer_peer = line
	online = true
	roster = {1: Settings.look()}
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_around = {"255.255.255.255": true, "127.0.0.1": true}
	for a in local_addresses(true):       # the first one leaves over a single network card, which can be the wrong one
		_around[a.get_basename() + ".255"] = true
	_tag = "%x" % (randi() ^ Time.get_ticks_usec())
	port_note = ""
	if share:
		_open_router(port)
	roster_changed.emit()
	return ""


func join(address: String, port: int) -> String:
	leave()
	var line := Link.new()
	if line.join(address.strip_edges(), port) != OK:
		return "That address does not look right."
	multiplayer.multiplayer_peer = line
	online = true
	return ""


func leave() -> void:
	if online:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_beacon = null
	_shut_router()
	solo()
	roster_changed.emit()


func _drop(reason: String, was_in := false) -> void:
	leave()
	if was_in:
		closed.emit(reason)
	else:
		failed.emit(reason)


func _on_connected() -> void:
	_hello.rpc_id(1, VERSION, Settings.look())


func _on_gone(id: int) -> void:
	if not is_host():
		return
	roster.erase(id)
	_roster.rpc(roster)
	peer_gone.emit(id)


static func _clean_look(l: Dictionary) -> Dictionary:
	var out := {name = Settings.clean_name(str(l.get("name", "")))}
	for k: String in ["shirt", "skin", "hair", "hat", "pants"]:
		out[k] = clampi(int(l.get(k, 0)), 0, 15)
	return out


@rpc("any_peer", "call_remote", "reliable")
func _hello(version: int, look: Dictionary) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != VERSION:
		_kicked.rpc_id(id, "Different game version. Update both copies.")
		return
	roster[id] = _clean_look(look)
	_roster.rpc(roster)
	peer_ready.emit(id)


@rpc("authority", "call_remote", "reliable")
func _kicked(reason: String) -> void:
	_drop(reason)


@rpc("authority", "call_local", "reliable")
func _roster(r: Dictionary) -> void:
	var first := not is_host() and not roster.has(me())
	roster = r
	if first or (not is_host() and roster.size() > 0 and not has_meta("in")):
		set_meta("in", true)
		joined.emit()
	roster_changed.emit()


func look_of(id: int) -> Dictionary:
	return roster.get(id, {name = "Survivor", shirt = 0, skin = 0, hair = 0, hat = 0, pants = 0})


# ------------------------------------------------------------------- local network list
## False if this computer does not let the game listen.
func listen(on: bool) -> bool:
	if not on:
		if _ear:
			_ear.close()
			_ear = null
		return true
	_found.clear()
	_ear = PacketPeerUDP.new()
	if _ear.bind(BEACON_PORT) != OK:
		_ear = null
	return _ear != null


func _process(dt: float) -> void:
	_beat -= dt
	if _beacon and _beat <= 0.0:
		_beat = 1.0
		var msg := JSON.stringify({m = MAGIC, v = VERSION, i = _tag, n = Settings.values.player_name, p = roster.size(), x = MAX_PLAYERS, w = wave_now, port = int(Settings.values.port)})
		for to: String in _around:
			_beacon.set_dest_address(to, BEACON_PORT)
			_beacon.put_packet(msg.to_utf8_buffer())
	if _ear:
		var news := false
		while _ear.get_available_packet_count() > 0:
			var raw := _ear.get_packet()
			if raw.size() > 512:
				continue
			var d: Variant = JSON.parse_string(raw.get_string_from_utf8())
			if d is Dictionary and d.get("m") == MAGIC:
				var ip := _ear.get_packet_ip()
				var port := int(d.get("port", PORT))
				var tag := str(d.get("i", "")).left(20)
				var known: Dictionary = _found.get(tag, {})
				if known.has("ip") and known.ip != ip and ip != "127.0.0.1" and Time.get_ticks_msec() - int(known.seen) < 2500:
					continue      # same game, heard over another network card
				_found[tag] = {ip = ip, port = port, name = Settings.clean_name(str(d.get("n", ""))), players = int(d.get("p", 1)), room = int(d.get("x", 6)), wave = int(d.get("w", 0)), seen = Time.get_ticks_msec(), same = int(d.get("v", 0)) == VERSION}
				news = true
		for k: String in _found.keys():
			if Time.get_ticks_msec() - int(_found[k].seen) > 4000:
				_found.erase(k)
				news = true
		if news:
			games_found.emit(_found.values())


## Asks the router to forward the port. Only runs when the player ticks the box.
func _open_router(port: int) -> void:
	port_note = "Asking your router to open port %d..." % port
	var r := Router.new()
	r.port = port
	_router = r
	r.asking.start(func() -> void:
		r.ask()
		_router_done.call_deferred(r))


func _router_done(r: Router) -> void:
	r.asking.wait_to_finish()
	if r == _router:
		port_note = r.note
		roster_changed.emit()
	else:
		r.close()
		_leaving.erase(r)


func _shut_router() -> void:
	if _router == null:
		return
	_router.over = true
	if _router.asking.is_started():
		_leaving.append(_router)      # _router_done closes it as soon as there is an answer
	else:
		_router.close()
	_router = null


## Addresses friends on the same network can type in, most likely one first. home: without tunnels and virtual cards.
static func local_addresses(home := false) -> PackedStringArray:
	var ranked := []
	for i: Dictionary in IP.get_local_interfaces():
		var n := (String(i.name) + " " + String(i.friendly)).to_lower()
		var score := 1
		for k: String in ["wl", "en", "eth", "wi-fi", "wifi", "ethernet"]:
			if n.begins_with(k) or n.contains(" " + k):
				score = 0
		for k: String in ["docker", "veth", "br-", "virbr", "vmnet", "vbox", "tun", "tap", "wg", "tailscale", "zt", "virtual", "loopback"]:
			if n.contains(k):
				score = 2
		if home and score == 2:
			continue
		for a: String in i.addresses:
			if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"):
				ranked.append([score, a])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out := PackedStringArray()
	for r: Array in ranked:
		out.append(r[1])
	return out
