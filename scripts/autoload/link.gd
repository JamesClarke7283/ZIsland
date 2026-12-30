# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Link extends MultiplayerPeerExtension
## The line to the other players. It works like Godot's ENetMultiplayerPeer, except for one thing: that one closes the game
## for everybody as soon as a packet cannot be sent, so a host whose Wi-Fi is gone for a second loses the run. Here ENet
## sends again what got lost, and only a player who stays silent for long counts as gone.

const CHANNELS := 4                ## how many @rpc can choose from
const PATIENCE := 15000            ## milliseconds of silence before somebody can be given up, after twice as many they are
const BYE := 1                     ## sent along by everybody who leaves on purpose
const FLAGS := {
	TRANSFER_MODE_UNRELIABLE: ENetPacketPeer.FLAG_UNSEQUENCED | ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT,
	TRANSFER_MODE_UNRELIABLE_ORDERED: ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT,
	TRANSFER_MODE_RELIABLE: ENetPacketPeer.FLAG_RELIABLE,
}

var broken := false                ## the host is gone without a goodbye
var heard := 0                     ## when the last message came, in milliseconds
var stubborn := OS.get_name() == "macOS"      ## keeps knocking: a Mac blocks the game until the player has allowed it
var _net := ENetConnection.new()
var _peers := {}                   ## id -> ENetPacketPeer. A guest only knows the host, number 1
var _inbox: Array[Dictionary] = []
var _id := 0
var _state := CONNECTION_DISCONNECTED
var _target := 0
var _channel := 0
var _mode := TRANSFER_MODE_RELIABLE


func host(port: int, guests: int) -> Error:
	var err := _net.create_host_bound("*", port, guests, CHANNELS + 2)
	if err == OK:
		_net.compress(ENetConnection.COMPRESS_RANGE_CODER)
		_id = 1
		_state = CONNECTION_CONNECTED
	return err


func join(address: String, port: int) -> Error:
	var err := _net.create_host(1)
	if err != OK:
		return err
	_net.compress(ENetConnection.COMPRESS_RANGE_CODER)
	_id = generate_unique_id()
	var p := _net.connect_to_host(address, port, CHANNELS + 2, _id)
	if p == null:
		return ERR_CANT_RESOLVE
	_peers[1] = p
	_state = CONNECTION_CONNECTING
	return OK


func _poll() -> void:
	var lost := 0
	while _state != CONNECTION_DISCONNECTED:
		var e := _net.service()
		var p: ENetPacketPeer = e[1]
		match e[0]:
			ENetConnection.EVENT_CONNECT:
				_come(p, e[2])
			ENetConnection.EVENT_DISCONNECT:
				_go(p, e[2])
			ENetConnection.EVENT_RECEIVE:
				heard = Time.get_ticks_msec()
				var flags := p.get_packet_flags()
				var mode := TRANSFER_MODE_RELIABLE if flags & ENetPacketPeer.FLAG_RELIABLE else (TRANSFER_MODE_UNRELIABLE if flags & ENetPacketPeer.FLAG_UNSEQUENCED else TRANSFER_MODE_UNRELIABLE_ORDERED)
				var data := p.get_packet()
				if p.has_meta("id") and not data.is_empty():
					_inbox.append({from = p.get_meta("id"), channel = maxi(e[3] - 1, 0), mode = mode, data = data})
			ENetConnection.EVENT_ERROR:             # one of them could not be reached, the next ones are still to come
				lost += 1
				if _state == CONNECTION_CONNECTING and not stubborn:
					_close()
				elif lost > _peers.size():
					return
			_:
				return


func _come(p: ENetPacketPeer, id: int) -> void:
	if _id != 1:
		id = 1
		_state = CONNECTION_CONNECTED
	elif id < 2 or id > 0x7FFFFFFF or _peers.has(id) or is_refusing_new_connections():
		p.reset()
		return
	heard = Time.get_ticks_msec()
	p.set_timeout(32, PATIENCE, 2 * PATIENCE)
	p.throttle_configure(5000, 2, 0)       # never hold anything back: ENet would drop most positions for seconds after every stutter
	p.set_meta("id", id)
	_peers[id] = p
	peer_connected.emit(id)


func _go(p: ENetPacketPeer, how: int) -> void:
	var id: int = p.get_meta("id", 0)
	if _id != 1:
		broken = how != BYE
		if id:
			peer_disconnected.emit(id)
		_close()
	elif _peers.erase(id):
		peer_disconnected.emit(id)


func _close() -> void:
	if _state == CONNECTION_DISCONNECTED:
		return
	for p: ENetPacketPeer in _peers.values():
		if p.get_state() == ENetPacketPeer.STATE_CONNECTED:
			p.peer_disconnect_now(BYE)
	_net.flush()
	_net.destroy()
	_peers.clear()
	_inbox.clear()
	_id = 0
	_state = CONNECTION_DISCONNECTED


func _disconnect_peer(id: int, force: bool) -> void:
	if _peers.has(id):
		_peers[id].peer_disconnect(BYE)
		_net.flush()
		if force:
			_peers.erase(id)


func _put_packet_script(data: PackedByteArray) -> Error:
	if _state != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	var channel := _channel + 1 if _channel > 0 else int(_mode != TRANSFER_MODE_RELIABLE)
	for id: int in ([_target] if _target > 0 else _peers.keys()):         # 0 means everybody, -5 everybody but 5
		if id != -_target and _peers.has(id):
			_peers[id].send(channel, data, FLAGS[_mode])
	_net.flush()
	return OK


func _get_packet_script() -> PackedByteArray:
	return _inbox.pop_front().data


# These three are about the packet that comes next
func _get_packet_peer() -> int: return _inbox[0].from
func _get_packet_channel() -> int: return _inbox[0].channel
func _get_packet_mode() -> TransferMode: return _inbox[0].mode

func _get_available_packet_count() -> int: return _inbox.size()
func _get_max_packet_size() -> int: return 1 << 24
func _set_target_peer(id: int) -> void: _target = id
func _set_transfer_channel(channel: int) -> void: _channel = channel
func _get_transfer_channel() -> int: return _channel
func _set_transfer_mode(mode: TransferMode) -> void: _mode = mode
func _get_transfer_mode() -> TransferMode: return _mode
func _get_unique_id() -> int: return _id
func _get_connection_status() -> ConnectionStatus: return _state
func _is_server() -> bool: return _id == 1
func _is_server_relay_supported() -> bool: return true
