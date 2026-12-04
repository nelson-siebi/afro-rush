extends Node

const CarDatabase = preload("res://scripts/data/car_database.gd")
const CareerDatabase = preload("res://scripts/data/career_database.gd")
const SAVE_PATH := "user://afro_rush_save.json"

var player_name: String = "Pilote Douala"
var level: int = 1
var xp: int = 0
var coins: int = 12000
var fans: int = 0
var owned_cars: Array[String] = ["kora_swift"]
var equipped_car_id: String = "kora_swift"
var car_custom_colors: Dictionary = {}
var car_upgrades: Dictionary = {}
var selected_track_id: String = "douala_port"
var selected_time_of_day: String = "DAY" # "DAY" or "NIGHT"
var game_mode: String = "QUICK_RACE" # "QUICK_RACE", "CAREER", "TIME_TRIAL", "SPLIT_SCREEN"
var local_player_count: int = 1 # 1, 2, 3, or 4 local players!
var solo_lan_device: String = "AUTO" # "AUTO", "KB1", "JOY0".."JOY3"
var online_server_url: String = "wss://luzor.izyboost.site/ws"
var pending_menu_page: String = ""
var player_devices: Array[String] = ["KB1", "KB2", "JOY0", "JOY1"] # KB1, KB2, JOY0..JOY3
var player_car_ids: Array[String] = ["kora_swift", "kora_thunder_v8", "neon_kaze_spectre", "vantor_gt_s"]
var custom_ai_count: int = 5 # 0 (Sans IA), 2, 4, 5
var custom_ai_difficulty: String = "NORMAL" # "EASY", "NORMAL", "PRO"
var custom_powerups_enabled: bool = true
var custom_laps: int = 3 # 1, 3, 5
var active_career_event_id: String = ""
var completed_career_events: Array[String] = []
var music_volume: float = 0.85
var sfx_volume: float = 0.90
var steer_assist: bool = false
var steer_sensitivity: float = 1.0 # 0.75 (Douce), 1.0 (Normale), 1.25 (Nerveuse)
var graphics_quality: String = "MEDIUM" # "LOW", "MEDIUM", "HIGH"
var fullscreen: bool = false
var speed_fx_enabled: bool = true
var intro_shown: bool = false
var tutorial_completed: bool = false
var stickers_muted: bool = false
var key_bindings: Dictionary = {}
var joy_bindings: Dictionary = {}
var races_completed: int = 0

const DEFAULT_KEY_BINDINGS := {
	"p1_gas": KEY_Z,
	"p1_brake": KEY_S,
	"p1_left": KEY_Q,
	"p1_right": KEY_D,
	"p1_drift": KEY_SPACE,
	"p1_fire": KEY_E,
	"p1_rear_fire": KEY_V,
	"p1_boost": KEY_SHIFT,
	"p1_cycle": KEY_TAB,
	"p1_discard": KEY_X,
	"p2_gas": KEY_UP,
	"p2_brake": KEY_DOWN,
	"p2_left": KEY_LEFT,
	"p2_right": KEY_RIGHT,
	"p2_drift": KEY_KP_0,
	"p2_fire": KEY_ENTER,
	"p2_rear_fire": KEY_BACKSPACE,
	"p2_boost": KEY_KP_1,
	"p2_cycle": KEY_SLASH,
	"p2_discard": KEY_DELETE,
}

const DEFAULT_JOY_BINDINGS := {
	"drift": JOY_BUTTON_A,        # Cross / A
	"fire": JOY_BUTTON_X,         # Square / X
	"rear_fire": JOY_BUTTON_B,    # Circle / B
	"boost": JOY_BUTTON_Y,        # Triangle / Y
	"cycle": JOY_BUTTON_RIGHT_SHOULDER, # RB / R1
	"discard": JOY_BUTTON_LEFT_SHOULDER,# LB / L1
}
var wins: int = 0
var best_times: Dictionary = {}


func _ready() -> void:
	AudioUtils.setup_buses()
	_reset_default_bindings()
	load_profile()
	apply_audio_settings()
	apply_display_settings()


func _reset_default_bindings() -> void:
	key_bindings = DEFAULT_KEY_BINDINGS.duplicate(true)
	joy_bindings = DEFAULT_JOY_BINDINGS.duplicate(true)


func get_key_binding(action_id: String) -> int:
	return int(key_bindings.get(action_id, DEFAULT_KEY_BINDINGS.get(action_id, KEY_NONE)))


func set_key_binding(action_id: String, keycode: int) -> void:
	key_bindings[action_id] = keycode
	save_profile()


func get_joy_binding(action_id: String) -> int:
	return int(joy_bindings.get(action_id, DEFAULT_JOY_BINDINGS.get(action_id, JOY_BUTTON_A)))


func set_joy_binding(action_id: String, joy_btn: int) -> void:
	joy_bindings[action_id] = joy_btn
	save_profile()


func reset_controls_to_default() -> void:
	_reset_default_bindings()
	save_profile()


func apply_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)


func apply_audio_settings() -> void:
	AudioUtils.setup_buses()
	var m_idx := AudioServer.get_bus_index("Music")
	if m_idx >= 0:
		AudioServer.set_bus_mute(m_idx, music_volume <= 0.01)
		AudioServer.set_bus_volume_db(m_idx, linear_to_db(maxf(0.01, music_volume)) - 2.0)
	for bname in ["SFX", "Engine", "Weapons", "Ambience"]:
		var idx := AudioServer.get_bus_index(bname)
		if idx >= 0:
			AudioServer.set_bus_mute(idx, sfx_volume <= 0.01)
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(0.01, sfx_volume)) - 3.5)


func xp_for_next_level(lvl: int) -> int:
	# GDD §3.3: 500 + 150 * n
	return 500 + 150 * lvl


func get_equipped_car_spec() -> Dictionary:
	return get_effective_car_spec(equipped_car_id)


func get_car_upgrades(car_id: String) -> Dictionary:
	var raw = car_upgrades.get(car_id, {})
	if not (raw is Dictionary):
		raw = {}
	return {
		"engine": int(raw.get("engine", 0)),
		"transmission": int(raw.get("transmission", 0)),
		"tires": int(raw.get("tires", 0)),
		"chassis": int(raw.get("chassis", 0)),
		"nitro": int(raw.get("nitro", 0)),
	}


func get_upgrade_cost(cur_lvl: int) -> int:
	return 800 * (cur_lvl + 1)


func buy_car_upgrade(car_id: String, part_key: String) -> bool:
	if not is_car_owned(car_id):
		return false
	var ups := get_car_upgrades(car_id)
	var cur := int(ups.get(part_key, 0))
	if cur >= 5:
		return false
	var cost := get_upgrade_cost(cur)
	if coins < cost:
		return false
	coins -= cost
	ups[part_key] = cur + 1
	car_upgrades[car_id] = ups
	save_profile()
	return true


func get_effective_car_spec(car_id: String) -> Dictionary:
	# GDD §2.8: 5 upgrade levels per part, capped by class so paying never breaks fairness!
	var base: Dictionary = CarDatabase.get_car(car_id).duplicate(true)
	var ups := get_car_upgrades(car_id)
	var cap := 8.5 if str(base.get("car_class", "C")) == "C" else 10.0
	base["speed"] = minf(cap, float(base.get("speed", 5)) + float(ups["engine"]) * 0.35)
	base["accel"] = minf(cap, float(base.get("accel", 5)) + float(ups["transmission"]) * 0.35)
	base["handling"] = minf(cap, float(base.get("handling", 5)) + float(ups["tires"]) * 0.35)
	base["resistance"] = minf(cap, float(base.get("resistance", 5)) + float(ups["chassis"]) * 0.35)
	base["nitro"] = minf(cap, float(base.get("nitro", 5)) + float(ups["nitro"]) * 0.35)
	return base


func apply_graphics_to_env(env: Environment, sun: DirectionalLight3D = null) -> void:
	if env == null:
		return
	# Native Godot 4.6 AgX Tonemapping for authentic AAA filmic highlights!
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	match graphics_quality:
		"LOW":
			env.glow_enabled = false
			env.ssao_enabled = false
			env.ssr_enabled = false
			env.fog_enabled = true
			if sun:
				sun.shadow_enabled = false
		"HIGH":
			env.glow_enabled = true
			env.ssao_enabled = true
			env.ssao_radius = 1.6
			env.ssao_intensity = 1.2
			env.ssr_enabled = false # Kept off to stay stable on integrated GPUs while SSAO+AgX+Shadows shine
			env.fog_enabled = true
			if sun:
				sun.shadow_enabled = true
				sun.directional_shadow_max_distance = 195.0
		_: # MEDIUM (balanced default for Intel HD 620 & mid-range mobile)
			env.glow_enabled = true
			env.ssao_enabled = false
			env.ssr_enabled = false
			env.fog_enabled = true
			if sun:
				sun.shadow_enabled = true
				sun.directional_shadow_max_distance = 150.0


func get_car_color(car_id: String) -> Color:
	if car_custom_colors.has(car_id):
		var arr = car_custom_colors[car_id]
		if arr is Array and arr.size() >= 3:
			return Color(float(arr[0]), float(arr[1]), float(arr[2]))
	var spec: Dictionary = CarDatabase.get_car(car_id)
	return spec.get("color", Color(0.86, 0.14, 0.16))


func set_car_color(car_id: String, col: Color) -> void:
	car_custom_colors[car_id] = [col.r, col.g, col.b]
	save_profile()


func is_car_owned(car_id: String) -> bool:
	return car_id in owned_cars


func buy_car(car_id: String) -> bool:
	if is_car_owned(car_id):
		return true
	var spec: Dictionary = CarDatabase.get_car(car_id)
	var price: int = int(spec.get("price", 0))
	if coins < price:
		return false
	coins -= price
	owned_cars.append(car_id)
	equipped_car_id = car_id
	save_profile()
	return true


func equip_car(car_id: String) -> bool:
	if not is_car_owned(car_id):
		return false
	equipped_car_id = car_id
	save_profile()
	return true


func award_race_rewards(rank: int, _total_racers: int, drift_seconds: float, hits_landed: int, race_time_sec: float) -> Dictionary:
	# Exact GDD §3.3 XP, Coins & Fans progression formulas
	var xp_rank := 50 if rank == 1 else (30 if rank == 2 else (20 if rank == 3 else 0))
	var xp_earned := 100 + xp_rank + (hits_landed * 5) + int(round(drift_seconds * 2.0))

	var coin_mult := 2.0 if rank == 1 else (1.5 if rank == 2 else (1.2 if rank == 3 else 1.0))
	var coins_earned := int(round(200.0 * coin_mult))
	if rank == 1 and wins == 0:
		coins_earned += 250 # First victory bonus!

	var fans_rank := 120 if rank == 1 else (80 if rank == 2 else (50 if rank == 3 else 25))
	var fans_earned := fans_rank + (hits_landed * 10) + int(round(drift_seconds * 4.0))

	coins += coins_earned
	fans += fans_earned
	xp += xp_earned
	races_completed += 1
	if rank == 1:
		wins += 1

	var leveled_up := false
	while level < 50 and xp >= xp_for_next_level(level):
		xp -= xp_for_next_level(level)
		level += 1
		leveled_up = true
		coins += 500 # Level-up milestone reward

	var is_new_record := false
	if race_time_sec > 5.0:
		var prev_best: float = float(best_times.get(selected_track_id, 99999.0))
		if race_time_sec < prev_best:
			best_times[selected_track_id] = race_time_sec
			is_new_record = true

	save_profile()
	return {
		"xp_earned": xp_earned,
		"coins_earned": coins_earned,
		"fans_earned": fans_earned,
		"leveled_up": leveled_up,
		"new_level": level,
		"is_new_record": is_new_record,
	}


func evaluate_career_event(event_id: String, rank: int, hits: int, drift_sec: float) -> Dictionary:
	var ev: Dictionary = CareerDatabase.get_event(event_id)
	var passed: bool = (
		rank <= int(ev.get("req_rank", 3))
		and hits >= int(ev.get("req_hits", 0))
		and drift_sec >= float(ev.get("req_drift", 0.0))
	)
	var first_clear := false
	var bonus_coins := 0
	var bonus_fans := 0
	if passed and not (event_id in completed_career_events):
		completed_career_events.append(event_id)
		first_clear = true
		bonus_coins = int(ev.get("reward_coins", 0))
		bonus_fans = int(ev.get("reward_fans", 0))
		coins += bonus_coins
		fans += bonus_fans
		save_profile()
	return {
		"passed": passed,
		"first_clear": first_clear,
		"bonus_coins": bonus_coins,
		"bonus_fans": bonus_fans,
		"objective_text": str(ev.get("objective_text", "")),
	}


func save_ghost(track_id: String, samples: Array) -> void:
	var path := "user://ghost_%s.json" % track_id
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(samples))
		f.close()


func load_ghost(track_id: String) -> Array:
	var path := "user://ghost_%s.json" % track_id
	if not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Array else []


func save_profile() -> void:
	var data := {
		"player_name": player_name,
		"level": level,
		"xp": xp,
		"coins": coins,
		"fans": fans,
		"owned_cars": owned_cars,
		"equipped_car_id": equipped_car_id,
		"car_custom_colors": car_custom_colors,
		"car_upgrades": car_upgrades,
		"selected_track_id": selected_track_id,
		"selected_time_of_day": selected_time_of_day,
		"completed_career_events": completed_career_events,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"steer_assist": steer_assist,
		"steer_sensitivity": steer_sensitivity,
		"graphics_quality": graphics_quality,
		"fullscreen": fullscreen,
		"speed_fx_enabled": speed_fx_enabled,
		"tutorial_completed": tutorial_completed,
		"stickers_muted": stickers_muted,
		"key_bindings": key_bindings,
		"joy_bindings": joy_bindings,
		"races_completed": races_completed,
		"wins": wins,
		"custom_ai_count": custom_ai_count,
		"custom_ai_difficulty": custom_ai_difficulty,
		"custom_powerups_enabled": custom_powerups_enabled,
		"custom_laps": custom_laps,
		"local_player_count": local_player_count,
		"online_server_url": online_server_url,
		"player_devices": player_devices,
		"player_car_ids": player_car_ids,
		"best_times": best_times,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()


func get_ai_speed_multiplier() -> float:
	match custom_ai_difficulty:
		"EASY": return 0.86
		"PRO": return 1.12
		_: return 1.0


static func device_display_name(dev: String) -> String:
	match dev:
		"KB1": return "CLAVIER 1 (ZQSD)"
		"KB2": return "CLAVIER 2 (FLÈCHES)"
		"JOY0": return "MANETTE 1"
		"JOY1": return "MANETTE 2"
		"JOY2": return "MANETTE 3"
		"JOY3": return "MANETTE 4"
		_: return "AUTO (CLAVIER + MANETTE)"


func cycle_player_device(p_idx: int) -> void:
	if p_idx < 0 or p_idx >= player_devices.size():
		return
	var opts := ["KB1", "KB2", "JOY0", "JOY1", "JOY2", "JOY3"]
	var cur := opts.find(player_devices[p_idx])
	player_devices[p_idx] = opts[(cur + 1) % opts.size()]
	save_profile()


func cycle_player_car(p_idx: int) -> void:
	if p_idx < 0 or p_idx >= player_car_ids.size():
		return
	var cur_id := equipped_car_id if p_idx == 0 else player_car_ids[p_idx]
	var cur_idx := 0
	for i in range(CarDatabase.CARS.size()):
		if str(CarDatabase.CARS[i]["id"]) == cur_id:
			cur_idx = i
			break
	var next_id := str(CarDatabase.CARS[(cur_idx + 1) % CarDatabase.CARS.size()]["id"])
	player_car_ids[p_idx] = next_id
	if p_idx == 0 and is_car_owned(next_id):
		equipped_car_id = next_id
	save_profile()


func is_device_connected(dev: String) -> bool:
	if dev == "AUTO" or dev == "KB1" or dev == "KB2":
		return true
	if dev.begins_with("JOY"):
		var jid := int(dev.substr(3))
		return Input.get_connected_joypads().has(jid)
	return false


func validate_active_players() -> Dictionary:
	# Returns { "ok": bool, "error": String, "statuses": Array[String] }
	var p_cnt := 1 if (game_mode != "SPLIT_SCREEN") else clampi(local_player_count, 2, 4)
	var statuses: Array[String] = []
	var seen: Dictionary = {}
	var first_err := ""

	for i in range(p_cnt):
		var dev := "AUTO" if p_cnt == 1 else (player_devices[i] if i < player_devices.size() else "KB1")
		if not is_device_connected(dev):
			statuses.append("NON BRANCHÉE")
			if first_err == "":
				first_err = "Joueur %d : %s n'est pas branchée. Branchez-la ou changez de périphérique." % [i + 1, device_display_name(dev)]
		elif p_cnt >= 2 and seen.has(dev):
			statuses.append("CONFLIT (J%d)" % (int(seen[dev]) + 1))
			if first_err == "":
				first_err = "Conflit : Joueur %d et Joueur %d utilisent le même périphérique (%s)." % [int(seen[dev]) + 1, i + 1, device_display_name(dev)]
		else:
			seen[dev] = i
			statuses.append("PRÊT")

	return {"ok": first_err == "", "error": first_err, "statuses": statuses}


func swap_player_slots(idx_a: int, idx_b: int) -> void:
	if idx_a < 0 or idx_b < 0 or idx_a >= 4 or idx_b >= 4 or idx_a == idx_b:
		return
	var tmp_d := player_devices[idx_a]
	player_devices[idx_a] = player_devices[idx_b]
	player_devices[idx_b] = tmp_d
	var tmp_c := player_car_ids[idx_a]
	player_car_ids[idx_a] = player_car_ids[idx_b]
	player_car_ids[idx_b] = tmp_c
	save_profile()


func auto_assign_devices() -> void:
	# Smartly assigns connected gamepads first, then fills remaining slots with KB1 / KB2!
	var pads := Input.get_connected_joypads()
	var pool: Array[String] = []
	for pid in pads:
		if pid >= 0 and pid <= 3:
			pool.append("JOY%d" % pid)
	pool.append("KB1")
	pool.append("KB2")
	for j in range(4):
		var jtok := "JOY%d" % j
		if not (jtok in pool):
			pool.append(jtok)
	for i in range(4):
		player_devices[i] = pool[i]
	save_profile()


func cycle_solo_lan_device() -> void:
	var pool: Array[String] = ["AUTO", "KB1"]
	for pid in Input.get_connected_joypads():
		pool.append("JOY%d" % pid)
	var cur := pool.find(solo_lan_device)
	solo_lan_device = pool[(cur + 1) % pool.size()]
	save_profile()


func get_active_controls_summary() -> String:
	if game_mode == "SPLIT_SCREEN" and local_player_count >= 2:
		var parts: Array[String] = []
		for i in range(clampi(local_player_count, 2, 4)):
			var d := player_devices[i] if i < player_devices.size() else "KB1"
			parts.append("J%d: %s" % [i + 1, device_display_name(d)])
		return "%d JOUEURS  •  %s" % [local_player_count, " | ".join(parts)]
	var pads := Input.get_connected_joypads().size()
	if solo_lan_device != "AUTO":
		return "1 JOUEUR  •  %s" % device_display_name(solo_lan_device).to_upper()
	return "1 JOUEUR  •  %s" % ("MANETTE 1 + CLAVIER" if pads > 0 else "CLAVIER (MANETTE AUTO)")


func load_profile() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	player_name = str(d.get("player_name", player_name))
	level = int(d.get("level", level))
	xp = int(d.get("xp", xp))
	coins = int(d.get("coins", coins))
	fans = int(d.get("fans", fans))
	equipped_car_id = str(d.get("equipped_car_id", equipped_car_id))
	selected_track_id = str(d.get("selected_track_id", selected_track_id))
	selected_time_of_day = str(d.get("selected_time_of_day", selected_time_of_day))
	music_volume = float(d.get("music_volume", music_volume))
	sfx_volume = float(d.get("sfx_volume", sfx_volume))
	steer_assist = bool(d.get("steer_assist", steer_assist))
	steer_sensitivity = float(d.get("steer_sensitivity", steer_sensitivity))
	graphics_quality = str(d.get("graphics_quality", graphics_quality))
	fullscreen = bool(d.get("fullscreen", fullscreen))
	speed_fx_enabled = bool(d.get("speed_fx_enabled", speed_fx_enabled))
	tutorial_completed = bool(d.get("tutorial_completed", tutorial_completed))
	stickers_muted = bool(d.get("stickers_muted", stickers_muted))
	custom_ai_count = int(d.get("custom_ai_count", custom_ai_count))
	custom_ai_difficulty = str(d.get("custom_ai_difficulty", custom_ai_difficulty))
	custom_powerups_enabled = bool(d.get("custom_powerups_enabled", custom_powerups_enabled))
	custom_laps = int(d.get("custom_laps", custom_laps))
	local_player_count = clampi(int(d.get("local_player_count", local_player_count)), 1, 4)
	online_server_url = str(d.get("online_server_url", online_server_url))
	if d.get("player_devices") is Array and (d["player_devices"] as Array).size() >= 4:
		player_devices.clear()
		for dv in d["player_devices"]:
			player_devices.append(str(dv))
	if d.get("player_car_ids") is Array and (d["player_car_ids"] as Array).size() >= 4:
		player_car_ids.clear()
		for cid in d["player_car_ids"]:
			player_car_ids.append(str(cid))
	races_completed = int(d.get("races_completed", races_completed))
	wins = int(d.get("wins", wins))
	if d.get("car_custom_colors") is Dictionary:
		car_custom_colors = d["car_custom_colors"]
	if d.get("car_upgrades") is Dictionary:
		car_upgrades = d["car_upgrades"]
	if d.get("key_bindings") is Dictionary:
		for k in d["key_bindings"].keys():
			key_bindings[k] = int(d["key_bindings"][k])
	if d.get("joy_bindings") is Dictionary:
		for k in d["joy_bindings"].keys():
			joy_bindings[k] = int(d["joy_bindings"][k])
	if d.get("best_times") is Dictionary:
		best_times = d["best_times"]
	if d.get("completed_career_events") is Array:
		completed_career_events.clear()
		for eid in d["completed_career_events"]:
			completed_career_events.append(str(eid))
	if d.get("owned_cars") is Array:
		owned_cars.clear()
		for cid in d["owned_cars"]:
			owned_cars.append(str(cid))
		if owned_cars.is_empty():
			owned_cars.append("kora_swift")
