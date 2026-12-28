extends Node

const PORT := 8910
const DISC_PORT := 8911
const TAG := "HAUNTEDDORM"

var peer: ENetMultiplayerPeer
var udp: PacketPeerUDP
var discovered: Array = [] # list of {ip, name}
var _disc_timer := 0.0

signal peer_connected(id)
signal peer_disconnected(id)
signal discovered_changed()

func host():
	peer = ENetMultiplayerPeer.new()
	var err = peer.create_server(PORT, 7)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	GameState.is_host = true
	GameState.local_id = 1
	_start_udp_broadcast()
	return OK

func join(ip: String):
	peer = ENetMultiplayerPeer.new()
	var err = peer.create_client(ip, PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	GameState.is_host = false
	_start_udp_listen()
	return OK

func _on_peer_connected(id):
	GameState.players[id] = {"name": "Player%d" % id, "is_bot": false, "room": -1}
	peer_connected.emit(id)

func _on_peer_disconnected(id):
	GameState.players.erase(id)
	peer_disconnected.emit(id)

func _start_udp_broadcast():
	udp = PacketPeerUDP.new()
	udp.set_broadcast_enabled(true)
	udp.bind(DISC_PORT)
	# send broadcast periodically in _process

func _start_udp_listen():
	udp = PacketPeerUDP.new()
	udp.bind(DISC_PORT)

func _process(delta):
	if GameState.is_host and udp:
		_disc_timer += delta
		if _disc_timer >= 1.0:
			_disc_timer = 0.0
			var msg = TAG.to_utf8_buffer()
			udp.set_dest_address("255.255.255.255", DISC_PORT)
			udp.put_packet(msg)
	# listen
	if udp:
		while udp.get_available_packet_count() > 0:
			var pkt = udp.get_packet()
			var txt = pkt.get_string_from_utf8()
			if txt == TAG:
				var sender = udp.get_packet_ip()
				if sender not in discovered.map(func(d): return d["ip"]):
					discovered.append({"ip": sender, "name": "Host"})
					discovered_changed.emit()

func stop():
	if peer:
		peer.close()
		peer = null
	if udp:
		udp.close()
		udp = null
	multiplayer.multiplayer_peer = null
