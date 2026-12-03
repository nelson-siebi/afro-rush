extends Node

const TrackDatabase = preload("res://scripts/data/track_database.gd")

const GAME_PORT: int = 47777
const DISCOVERY_PORT: int = 47778
const MAX_PLAYERS: int = 6
const BROADCAST_INTERVAL: float = 0.60
const HOST_EXPIRE_SEC: float = 3.5

signal lan_hosts_updated(hosts: Array)
signal lobby_updated(players: Dictionary, session_cfg: Dictionary)
signal connected_to_lobby()
signal connection_error(reason: String)
signal host_disconnected(reason: String)
signal player_left_race(peer_id: int, player_name: String)
signal race_launch_requested()
signal remote_state_received(peer_id: int, state: Dictionary)
signal remote_weapon_received(peer_id: int, weapon_type: String, origin: Vector3, is_rear: bool)
signal remote_sticker_received(peer_id: int, player_name: String, sticker_text: String)

var is_lan_active: bool = false
var is_host: bool = false
var in_race: bool = false

# peer_id (int) -> { "name": String, "car_id": String, "color": Array[float], "ready": bool, "slot": int }
var players: Dictionary = {}
var session_config: Dictionary = {
	"track_id": "douala_port",
	"time_of_day": "DAY",
	"laps": 3,
	"powerups": true,
	"ai_count": 2,
	"ai_diff": "NORMAL",
	"step": "LOBBY", # "LOBBY" -> "VEHICLES"
}

# ip -> { "ip": String, "host_name": String, "track_id": String, "track_name": String, "players": int, "max_players": int, "port": int, "state": String, "last_seen": float }
var discovered_hosts: Dictionary = {}

var _udp_broadcaster: PacketPeerUDP = null
var _udp_listener: PacketPeerUDP = null
var _broadcast_timer: float = 0.0
var _discovery_active: bool = false


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	# 1. Host UDP Beacon Broadcast (only while hosting in Lobby!)
	if is_lan_active and is_host and _udp_broadcaster != null:
		_broadcast_timer += delta
		if _broadcast_timer >= BROADCAST_INTERVAL:
			_broadcast_timer = 0.0
			_send_lan_beacon()

	# 2. Client UDP Auto-Discovery Listener (zero IP typing!)
	if _discovery_active and _udp_listener != null:
		var changed := false
		while _udp_listener.get_available_packet_count() > 0:
			var pkt := _udp_listener.get_packet()
			var sender_ip := _udp_listener.get_packet_ip()
			var txt := pkt.get_string_from_utf8()
			var parsed = JSON.parse_string(txt)
			if parsed is Dictionary and str(parsed.get("game", "")) == "LUZOR":
				if str(parsed.get("state", "LOBBY")) == "LOBBY":
					var info: Dictionary = parsed
					info["ip"] = sender_ip
					info["last_seen"] = Time.get_ticks_msec() * 0.001
					discovered_hosts[sender_ip] = info
					changed = true
				elif discovered_hosts.has(sender_ip):
					discovered_hosts.erase(sender_ip)
					changed = true

		# Expire stale hosts automatically if host closes or disconnects
		var now_s := Time.get_ticks_msec() * 0.001
		var to_remove: Array[String] = []
		for ip in discovered_hosts.keys():
			if now_s - float(discovered_hosts[ip].get("last_seen", 0.0)) > HOST_EXPIRE_SEC:
				to_remove.append(ip)
		for ip in to_remove:
			discovered_hosts.erase(ip)
			changed = true

		if changed:
			emit_signal("lan_hosts_updated", get_discovered_hosts_list())


func start_lan_discovery() -> void:
	stop_lan_discovery()
	discovered_hosts.clear()
	_udp_listener = PacketPeerUDP.new()
	var err := _udp_listener.bind(DISCOVERY_PORT)
	if err != OK:
		# Fallback if another local instance already bound DISCOVERY_PORT on same PC
		_udp_listener.close()
		_udp_listener = null
		_discovery_active = false
		return
	_discovery_active = true
	emit_signal("lan_hosts_updated", [])


func stop_lan_discovery() -> void:
	_discovery_active = false
	if _udp_listener != null:
		_udp_listener.close()
		_udp_listener = null


func get_discovered_hosts_list() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for k in discovered_hosts.keys():
		arr.append(discovered_hosts[k])
	return arr


func host_lan_game() -> bool:
	leave_session(false)
	stop_lan_discovery()

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(GAME_PORT, MAX_PLAYERS - 1)
	if err != OK:
		emit_signal("connection_error", "Impossible d'héberger sur le port %d (déjà utilisé)." % GAME_PORT)
		return false

	multiplayer.multiplayer_peer = peer
	is_lan_active = true
	is_host = true
	in_race = false
	players.clear()

	session_config = {
		"track_id": GameState.selected_track_id,
		"time_of_day": GameState.selected_time_of_day,
		"laps": GameState.custom_laps,
		"powerups": GameState.custom_powerups_enabled,
		"ai_count": mini(GameState.custom_ai_count, 4),
		"ai_diff": GameState.custom_ai_difficulty,
		"step": "LOBBY",
	}

	players[1] = _make_local_player_dict(0)

	_udp_broadcaster = PacketPeerUDP.new()
	_udp_broadcaster.set_broadcast_enabled(true)
	_broadcast_timer = BROADCAST_INTERVAL

	emit_signal("lobby_updated", players, session_config)
	return true


func join_lan_game(host_ip: String, port: int = GAME_PORT) -> bool:
	leave_session(false)
	stop_lan_discovery()

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host_ip, port)
	if err != OK:
		emit_signal("connection_error", "Impossible de se connecter à %s." % host_ip)
		return false

	multiplayer.multiplayer_peer = peer
	is_lan_active = true
	is_host = false
	in_race = false
	players.clear()
	return true


func leave_session(notify_menu: bool = true) -> void:
	if _udp_broadcaster != null:
		_udp_broadcaster.close()
		_udp_broadcaster = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_lan_active = false
	is_host = false
	in_race = false
	players.clear()
	if notify_menu:
		emit_signal("lobby_updated", players, session_config)


func update_host_config(track_id: String, tod: String, laps: int, powerups: bool, ai_count: int, ai_diff: String) -> void:
	if not is_host or not is_lan_active:
		return
	session_config["track_id"] = track_id
	session_config["time_of_day"] = tod
	session_config["laps"] = laps
	session_config["powerups"] = powerups
	session_config["ai_count"] = ai_count
	session_config["ai_diff"] = ai_diff
	_sync_lobby_to_all()


func host_set_lobby_step(step_name: String) -> void:
	if not is_host or not is_lan_active:
		return
	session_config["step"] = step_name
	_sync_lobby_to_all()


func update_my_car(car_id: String) -> void:
	if not is_lan_active or multiplayer.multiplayer_peer == null:
		return
	var col := GameState.get_car_color(car_id)
	var col_arr := [col.r, col.g, col.b]
	if is_host:
		if players.has(1):
			players[1]["car_id"] = car_id
			players[1]["color"] = col_arr
			_sync_lobby_to_all()
	else:
		_rpc_update_player_car.rpc_id(1, car_id, col_arr)


func host_start_race() -> void:
	if not is_host or not is_lan_active:
		return
	in_race = true
	_send_lan_beacon() # Advertise IN_RACE so new browsers hide this lobby
	_rpc_start_race.rpc(session_config)


func get_my_peer_id() -> int:
	if not is_lan_active or multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()


func get_my_spawn_slot() -> int:
	var pid := get_my_peer_id()
	if players.has(pid):
		return int(players[pid].get("slot", 0))
	return 0


func send_local_car_state(pos: Vector3, yaw: float, spd: float, steer: float, drifting: bool, hp: float, shield_on: bool, nitro_on: bool, lap: int) -> void:
	if not is_lan_active or not in_race or multiplayer.multiplayer_peer == null:
		return
	_rpc_car_state.rpc(pos, yaw, spd, steer, drifting, hp, shield_on, nitro_on, lap)


func send_local_weapon_event(weapon_type: String, origin: Vector3, is_rear: bool) -> void:
	if not is_lan_active or not in_race or multiplayer.multiplayer_peer == null:
		return
	_rpc_weapon_event.rpc(weapon_type, origin, is_rear)


func send_local_sticker(sticker_text: String) -> void:
	if not is_lan_active or not in_race or multiplayer.multiplayer_peer == null:
		return
	_rpc_sticker.rpc(GameState.player_name, sticker_text)


func _make_local_player_dict(slot_idx: int) -> Dictionary:
	var col := GameState.get_car_color(GameState.equipped_car_id)
	return {
		"name": GameState.player_name,
		"car_id": GameState.equipped_car_id,
		"color": [col.r, col.g, col.b],
		"ready": true,
		"slot": slot_idx,
	}


func get_local_lan_ip() -> String:
	for addr in IP.get_local_addresses():
		if addr.begins_with("192.168.") or addr.begins_with("10.") or addr.begins_with("172."):
			return addr
	return "127.0.0.1"


func _send_lan_beacon() -> void:
	if _udp_broadcaster == null:
		return
	var spec: Dictionary = TrackDatabase.get_track(str(session_config["track_id"]))
	var payload := {
		"game": "LUZOR",
		"host_name": GameState.player_name,
		"track_id": str(session_config["track_id"]),
		"track_name": str(spec["name"]),
		"players": players.size(),
		"max_players": MAX_PLAYERS,
		"port": GAME_PORT,
		"state": "IN_RACE" if in_race else "LOBBY",
	}
	var bytes := JSON.stringify(payload).to_utf8_buffer()
	var targets: Array[String] = ["255.255.255.255", "127.0.0.1"]
	for addr in IP.get_local_addresses():
		if addr.find(".") != -1 and not addr.begins_with("127.") and addr.find(":") == -1:
			var octs := addr.split(".")
			if octs.size() == 4:
				var bcast := "%s.%s.%s.255" % [octs[0], octs[1], octs[2]]
				if not (bcast in targets):
					targets.append(bcast)
	for dst in targets:
		_udp_broadcaster.set_dest_address(dst, DISCOVERY_PORT)
		_udp_broadcaster.put_packet(bytes)


func _reassign_slots() -> void:
	var ids: Array = players.keys()
	ids.sort()
	for i in range(ids.size()):
		players[ids[i]]["slot"] = i


func _sync_lobby_to_all() -> void:
	if is_host and is_lan_active:
		_reassign_slots()
		_rpc_sync_lobby.rpc(players, session_config)
		emit_signal("lobby_updated", players, session_config)


# ==============================================================================
# MULTIPLAYER SIGNALS & GRACEFUL DISCONNECT HANDLING
# ==============================================================================
func _on_peer_connected(peer_id: int) -> void:
	if is_host:
		if in_race or players.size() >= MAX_PLAYERS:
			# Reject mid-race or full-lobby joins cleanly
			multiplayer.multiplayer_peer.disconnect_peer(peer_id)
			return
		# Assign provisional slot until client sends its profile info
		players[peer_id] = {
			"name": "Pilote #%d" % peer_id,
			"car_id": "kora_swift",
			"color": [0.12, 0.44, 0.92],
			"ready": true,
			"slot": players.size(),
		}
		_sync_lobby_to_all()


func _on_peer_disconnected(peer_id: int) -> void:
	var left_name := "Pilote"
	if players.has(peer_id):
		left_name = str(players[peer_id].get("name", "Pilote"))
		players.erase(peer_id)
	if in_race:
		# Gracefully notify race scene so game NEVER freezes or crashes!
		emit_signal("player_left_race", peer_id, left_name)
	if is_host:
		_sync_lobby_to_all()
	else:
		emit_signal("lobby_updated", players, session_config)


func _on_connected_to_server() -> void:
	var my_info := _make_local_player_dict(1)
	_rpc_register_player.rpc_id(1, my_info)
	emit_signal("connected_to_lobby")


func _on_connection_failed() -> void:
	leave_session(false)
	emit_signal("connection_error", "Connexion échouée : salon introuvable ou délai dépassé.")


func _on_server_disconnected() -> void:
	var was_racing := in_race
	leave_session(false)
	var msg := "L'hôte a quitté la course (connexion perdue)." if was_racing else "L'hôte a fermé le salon LAN."
	emit_signal("host_disconnected", msg)


# ==============================================================================
# RPCS (LOBBY + REALTIME RACE SYNC)
# ==============================================================================
@rpc("any_peer", "reliable")
func _rpc_register_player(p_info: Dictionary) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	players[sender] = p_info
	_sync_lobby_to_all()


@rpc("any_peer", "reliable")
func _rpc_update_player_car(car_id: String, col_arr: Array) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if players.has(sender):
		players[sender]["car_id"] = car_id
		players[sender]["color"] = col_arr
		_sync_lobby_to_all()


@rpc("authority", "reliable")
func _rpc_sync_lobby(p_dict: Dictionary, cfg: Dictionary) -> void:
	players = p_dict
	session_config = cfg
	emit_signal("lobby_updated", players, session_config)


@rpc("authority", "call_local", "reliable")
func _rpc_start_race(cfg: Dictionary) -> void:
	session_config = cfg
	in_race = true
	GameState.game_mode = "LAN"
	GameState.selected_track_id = str(cfg.get("track_id", "douala_port"))
	GameState.selected_time_of_day = str(cfg.get("time_of_day", "DAY"))
	GameState.custom_laps = int(cfg.get("laps", 3))
	GameState.custom_powerups_enabled = bool(cfg.get("powerups", true))
	GameState.custom_ai_count = int(cfg.get("ai_count", 2))
	GameState.custom_ai_difficulty = str(cfg.get("ai_diff", "NORMAL"))
	emit_signal("race_launch_requested")


@rpc("any_peer", "unreliable_ordered")
func _rpc_car_state(pos: Vector3, yaw: float, spd: float, steer: float, drifting: bool, hp: float, shield_on: bool, nitro_on: bool, lap: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender == get_my_peer_id():
		return
	emit_signal("remote_state_received", sender, {
		"pos": pos,
		"yaw": yaw,
		"speed": spd,
		"steer": steer,
		"drifting": drifting,
		"hp": hp,
		"shield": shield_on,
		"nitro": nitro_on,
		"lap": lap,
	})


@rpc("any_peer", "reliable")
func _rpc_weapon_event(weapon_type: String, origin: Vector3, is_rear: bool) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender == get_my_peer_id():
		return
	emit_signal("remote_weapon_received", sender, weapon_type, origin, is_rear)


@rpc("any_peer", "reliable")
func _rpc_sticker(p_name: String, sticker_text: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender == get_my_peer_id():
		return
	emit_signal("remote_sticker_received", sender, p_name, sticker_text)
