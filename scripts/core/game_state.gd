extends Node

const CarDatabase = preload("res://scripts/data/car_database.gd")
const SAVE_PATH := "user://afro_rush_save.json"

var player_name: String = "Pilote Douala"
var level: int = 1
var xp: int = 0
var coins: int = 12000
var fans: int = 0
var owned_cars: Array[String] = ["kora_swift"]
var equipped_car_id: String = "kora_swift"
var car_custom_colors: Dictionary = {}
var selected_track_id: String = "douala_port"
var selected_time_of_day: String = "DAY" # "DAY" or "NIGHT"
var music_volume: float = 0.85
var sfx_volume: float = 0.90
var steer_assist: bool = false
var steer_sensitivity: float = 1.0 # 0.75 (Douce), 1.0 (Normale), 1.25 (Nerveuse)
var fullscreen: bool = false
var speed_fx_enabled: bool = true
var intro_shown: bool = false
var races_completed: int = 0
var wins: int = 0
var best_times: Dictionary = {}


func _ready() -> void:
	load_profile()
	apply_audio_settings()
	apply_display_settings()


func apply_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)


func apply_audio_settings() -> void:
	var m_idx := AudioServer.get_bus_index("Music")
	if m_idx >= 0:
		AudioServer.set_bus_volume_db(m_idx, linear_to_db(maxf(0.001, music_volume)) - 2.0)
	for bname in ["SFX", "Engine", "Weapons", "Ambience"]:
		var idx := AudioServer.get_bus_index(bname)
		if idx >= 0:
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(0.001, sfx_volume)) - 3.5)


func xp_for_next_level(lvl: int) -> int:
	# GDD §3.3: 500 + 150 * n
	return 500 + 150 * lvl


func get_equipped_car_spec() -> Dictionary:
	return CarDatabase.get_car(equipped_car_id)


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
		"selected_track_id": selected_track_id,
		"selected_time_of_day": selected_time_of_day,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"steer_assist": steer_assist,
		"steer_sensitivity": steer_sensitivity,
		"fullscreen": fullscreen,
		"speed_fx_enabled": speed_fx_enabled,
		"races_completed": races_completed,
		"wins": wins,
		"best_times": best_times,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()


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
	fullscreen = bool(d.get("fullscreen", fullscreen))
	speed_fx_enabled = bool(d.get("speed_fx_enabled", speed_fx_enabled))
	races_completed = int(d.get("races_completed", races_completed))
	wins = int(d.get("wins", wins))
	if d.get("car_custom_colors") is Dictionary:
		car_custom_colors = d["car_custom_colors"]
	if d.get("best_times") is Dictionary:
		best_times = d["best_times"]
	if d.get("owned_cars") is Array:
		owned_cars.clear()
		for cid in d["owned_cars"]:
			owned_cars.append(str(cid))
		if owned_cars.is_empty():
			owned_cars.append("kora_swift")
