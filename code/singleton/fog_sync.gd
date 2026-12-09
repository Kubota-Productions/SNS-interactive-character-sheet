extends Node
## Network relay for the fog of war of the 3D maps. The Lobby autoload creates this node as
## /root/Lobby/FogSync, so it sits at the same node path on every machine. That matters: Godot finds
## the target of an RPC by node path, and the map itself lives in different scenes (the GM screen on
## the host, the character sheet for the players).
##
## This script only carries messages. The rules (who may change what) are in fog_of_war.gd.
##
## The rules in short: only the GM (the host) ever changes the fog. The fog is a tiny picture, one
## pixel per square, so the host simply sends the whole thing whenever it changes.
##
## Player -> host:  request_mask  (just "please send me the fog", the host answers only that player)
## Host -> everybody: rpc_mask  (only the host can send this, Godot refuses it from anyone else)

## The fog nodes that are open on this machine: map key -> FogOfWar node.
var fogs: Dictionary = {}


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	var lobby := get_parent()
	if lobby != null and lobby.has_signal("lobby_left"):
		lobby.connect("lobby_left", _on_lobby_left)


# ------------------------------------------------------------------ who is who

## True while this game is hosting or has joined a lobby.
func is_online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null \
		and not (peer is OfflineMultiplayerPeer) \
		and peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED


## The GM (the host), or anyone playing without a lobby.
func is_authority() -> bool:
	return not is_online() or multiplayer.is_server()


func _has_remote_peers() -> bool:
	return not multiplayer.get_peers().is_empty()


## A player can only send requests once the connection to the host is fully up.
func _can_send_to_host() -> bool:
	var peer := multiplayer.multiplayer_peer
	return is_online() and not multiplayer.is_server() \
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _fog(key: String):
	var fog = fogs.get(key)
	if fog != null and is_instance_valid(fog):
		return fog
	return null


# ------------------------------------------------------------------ a map opens or closes

func register_fog(fog) -> void:
	var key: String = fog.map_key
	fogs[key] = fog  # a new scene replaces the old one of the same map
	if is_authority():
		fog.net_authority_ready()
	else:
		send_request(key)


func unregister_fog(fog) -> void:
	var key: String = fog.map_key
	if fogs.get(key) == fog:
		fogs.erase(key)


# ------------------------------------------------------------------ connection events

func _on_connected_to_server() -> void:
	for key in fogs.keys():
		var fog = _fog(key)
		if fog != null:
			fog.net_refresh()
			send_request(key)


func _on_lobby_left(was_host: bool, was_client: bool) -> void:
	for key in fogs.keys():
		var fog = _fog(key)
		if fog != null:
			fog.net_on_left_lobby(was_host, was_client)


# ------------------------------------------------------------------ player -> host

func send_request(key: String) -> void:
	if _can_send_to_host():
		request_mask.rpc_id(1, key)


## A player's map just opened: send them the fog. Only the host answers, and only the player who
## asked is sent anything.
@rpc("any_peer", "call_remote", "reliable")
func request_mask(key: String) -> void:
	if not multiplayer.is_server():
		return
	var fog = _fog(key)
	if fog != null:
		fog.net_peer_requested(multiplayer.get_remote_sender_id())


# ------------------------------------------------------------------ host -> players

func broadcast_mask(key: String, columns: int, rows: int, data: PackedByteArray) -> void:
	if multiplayer.is_server() and _has_remote_peers():
		rpc_mask.rpc(key, columns, rows, data)


func send_mask(peer_id: int, key: String, columns: int, rows: int, data: PackedByteArray) -> void:
	if multiplayer.is_server():
		rpc_mask.rpc_id(peer_id, key, columns, rows, data)


@rpc("authority", "call_remote", "reliable")
func rpc_mask(key: String, columns: int, rows: int, data: PackedByteArray) -> void:
	var fog = _fog(key)
	if fog != null:
		fog.net_apply_mask(columns, rows, data)
