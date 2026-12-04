extends CharacterBody3D
class_name ArcadeCar

signal stats_updated(speed_kmh: float, slots: Array[String], active_slot: int, is_drifting: bool, lap: int, health: float, nitro_gauge: float, race_pos: int, total_racers: int, wrong_way: bool, gear_label: String, rpm_norm: float, shield_ratio: float, nitro_ratio: float, locked_target: Node3D, incoming_threat: bool)
signal shockwave_triggered(car_node: Node3D)
signal lightning_triggered(car_node: Node3D, target_node: Node3D, is_rear: bool)
signal mine_dropped(origin: Vector3)
signal powerup_collected(p_type: String)
signal powerup_used(p_type: String)
signal lap_changed(new_lap: int)
signal race_finished()

# Tuned Realistic Sports-Arcade Parameters (Readable Pace, Progressive Accel & Realistic Braking!)
@export var engine_accel: float = 6.8        # Progressive 0-100 km/h in ~4.2s, weighty feel
@export var brake_decel: float = 15.5        # Realistic braking distance requiring corner anticipation
@export var coast_drag: float = 2.6
@export var max_speed_ms: float = 28.5       # Readable street-racing pace (~165 km/h, ~205 km/h on Nitro)
@export var reverse_max_ms: float = 10.5
@export var wheelbase: float = 2.72
@export var max_steer_deg_low: float = 25.0
@export var max_steer_deg_high: float = 8.5
@export var max_lateral_g: float = 13.8

const CAR_HALF_WIDTH := 1.02
const CAR_HALF_LENGTH := 2.22
const BUMPER_CORNERS := [
	Vector3(-1.00, 0.45, -2.18),
	Vector3(1.00, 0.45, -2.18),
	Vector3(-1.00, 0.45, 2.18),
	Vector3(1.00, 0.45, 2.18),
]

var track_curve: Curve3D
var track_ref: Node = null
var track_half_width: float = 10.5
var rival_refs: Array = []
var race_started: bool = false
var player_index: int = 0 # 0 = Player 1 (ZQSD / Joy 0), 1 = Player 2 (Arrows / Joy 1 in Split-Screen!)
var split_screen_mode: bool = false
var paint_color: Color = Color(0.86, 0.14, 0.16)
var model_path: String = "res://assets/car/sport_car.glb"
var damage_mult: float = 1.0
var headlights_enabled: bool = false
var total_drift_time: float = 0.0

var visuals: Node3D
var wheel_pivots: Dictionary = {}
var steer_pivots: Dictionary = {}
var brake_mats: Array[StandardMaterial3D] = []
var brake_lights: Array = []
var shield_mesh: MeshInstance3D
var nitro_glow: Node3D
var drift_particles: GPUParticles3D
var wall_sparks: GPUParticles3D
var damage_smoke: GPUParticles3D
var bumper_slots: Array[MeshInstance3D] = []
var bumper_mats: Array = []

var camera: Camera3D
var mirror_camera: Camera3D

var engine_sfx: AudioStreamPlayer
var engine_bass_sfx: AudioStreamPlayer
var road_roll_sfx: AudioStreamPlayer
var scrape_sfx: AudioStreamPlayer
var skid_sfx: AudioStreamPlayer
var wind_sfx: AudioStreamPlayer
var sfx_pool: Array[AudioStreamPlayer] = []
var sfx_pool_idx: int = 0
var weapon_sfx_pool: Array[AudioStreamPlayer] = []
var weapon_sfx_idx: int = 0
var bumper_label: Label3D

const SFX_SKID = preload("res://assets/audio/loops/tire_skid_loop.wav")
const SFX_WIND = preload("res://assets/audio/loops/wind_loop.wav")
const SFX_GLASS = preload("res://assets/audio/packs/impacts/impactGlass_heavy_000.ogg")
const SFX_CRASH_LIST = [
	preload("res://assets/audio/packs/impacts/impactMetal_heavy_000.ogg"),
	preload("res://assets/audio/packs/impacts/impactMetal_heavy_001.ogg"),
	preload("res://assets/audio/packs/impacts/impactMetal_heavy_002.ogg"),
]
const SFX_ENGINE = preload("res://assets/audio/packs/vehicles/real_engine_loop.wav")
const SFX_ENGINE_BASS = preload("res://assets/audio/packs/engines_nitro/spaceEngineLow_000.ogg")
const SFX_SCRAPE = preload("res://assets/audio/scrape.wav")
const SFX_PICKUP = preload("res://assets/audio/packs/combat_powerups/powerUp7.ogg")
const SFX_NITRO = preload("res://assets/audio/packs/engines_nitro/spaceEngineLarge_000.ogg")
const SFX_IMPACT = preload("res://assets/audio/packs/impacts/impactMetal_heavy_000.ogg")
const SFX_SHOCKWAVE = preload("res://assets/audio/packs/combat_powerups/phaserUp4.ogg")
const SFX_ZAP = preload("res://assets/audio/packs/combat_powerups/zap1.ogg")

# Explicit Kinematic State (never fights physics triangle seams!)
var yaw_angle: float = 0.0
var yaw_rate_current: float = 0.0
var road_pitch: float = 0.0
var forward_speed: float = 0.0
var lateral_speed: float = 0.0
var external_vel: Vector3 = Vector3.ZERO
var steer_filtered: float = 0.0
var visual_roll: float = 0.0
var visual_pitch: float = 0.0
var visual_heave: float = 0.0
var visual_heave_vel: float = 0.0
var cam_roll: float = 0.0
var cam_yaw: float = 0.0
var cam_jolt: Vector3 = Vector3.ZERO

var is_drifting: bool = false
var was_scraping_wall: bool = false
var drift_duration: float = 0.0
var launch_rev: float = 0.0
var impact_cooldown: float = 0.0
var body_mass: float = 1.0
var impact_yaw_vel: float = 0.0
var car_rub_timer: float = 0.0
var spark_hold_timer: float = 0.0
var cam_trauma: float = 0.0
var shake_time: float = 0.0
var cam_noise: FastNoiseLite
var cam_base_pos: Vector3 = Vector3.ZERO
var long_accel_s: float = 0.0
var prev_gear_idx: int = 0
var shift_dip: float = 0.0

var powerup_slots: Array[String] = ["", "", ""]
var active_slot: int = 0
var nitro_timer: float = 0.0
var shield_timer: float = 0.0
var health: float = 100.0
var nitro_gauge: float = 0.0

var current_lap: int = 1
var total_laps: int = 3
var input_device: String = "AUTO" # "AUTO", "KB1", "KB2", "JOY0", "JOY1", "JOY2", "JOY3"
var driver_tag: String = ""
var last_checkpoint: int = 0
var race_position: int = 6
var total_racers: int = 6
var last_safe_transform: Transform3D
var cam_look_pos: Vector3 = Vector3.ZERO
var prev_fire_down: bool = false
var prev_rear_fire_down: bool = false
var prev_boost_down: bool = false
var prev_cycle_down: bool = false
var prev_discard_down: bool = false
var prev_slot_keys: Array[bool] = [false, false, false]
var touch_input: Dictionary = {
	"gas": false,
	"brake": false,
	"left": false,
	"right": false,
	"drift": false,
	"fire": false,
	"rear_fire": false,
	"boost": false,
	"cycle": false,
}
var current_gear_label: String = "N"
var current_rpm_norm: float = 0.22
var locked_rival: Node3D = null
var incoming_threat: bool = false
var wrecked_timer: float = 0.0
var wreck_spin_vel: float = 0.0
const SHIELD_MAX_DURATION := 6.0
const NITRO_MAX_DURATION := 3.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 # Triggers Area3D pickups/checkpoints cleanly; car-vs-car & walls handled by exact OBB solver!

	# Full-size raised BoxShape3D for Area3D trigger detection (well above road y=0.02!)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(CAR_HALF_WIDTH * 2.0, 1.10, CAR_HALF_LENGTH * 2.0)
	col.shape = box
	col.position = Vector3(0.0, 0.78, 0.0)
	add_child(col)

	var built := CarMeshFactory.build_car_visuals(paint_color, true, model_path)
	visuals = built["root"]
	wheel_pivots = built["wheel_pivots"]
	steer_pivots = built["steer_pivots"]
	brake_mats = built["brake_mats"]
	brake_lights = built["brake_lights"]
	shield_mesh = built["shield"]
	nitro_glow = built["nitro_glow"]
	drift_particles = built["drift_particles"]
	wall_sparks = built["wall_sparks"]
	damage_smoke = built["damage_smoke"]
	bumper_slots = built["bumper_slots"]
	bumper_mats = built["bumper_mats"]
	bumper_label = built.get("bumper_label") as Label3D
	add_child(visuals)

	if driver_tag != "":
		var tag_3d := Label3D.new()
		tag_3d.text = driver_tag.to_upper()
		tag_3d.position = Vector3(0.0, 2.05, 0.0)
		tag_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag_3d.font_size = 34
		tag_3d.outline_size = 8
		tag_3d.modulate = Color(0.96, 0.98, 1.0)
		add_child(tag_3d)

	if drift_particles and GameState.selected_track_id == "savane_nord":
		var pm := drift_particles.process_material as ParticleProcessMaterial
		if pm:
			pm.color = Color(0.76, 0.44, 0.24, 0.65)
		max_lateral_g *= 0.86

	if headlights_enabled:
		for hx: float in [-0.66, 0.66]:
			var hl := SpotLight3D.new()
			hl.position = Vector3(hx, 0.68, -2.18)
			hl.light_color = Color(0.95, 0.96, 1.0)
			hl.light_energy = 8.5
			hl.spot_range = 62.0
			hl.spot_angle = 34.0
			hl.rotation_degrees = Vector3(-6.0, 0.0, 0.0)
			visuals.add_child(hl)

	camera = Camera3D.new()
	camera.name = "ChaseCamera"
	camera.top_level = true
	camera.fov = 62.0
	camera.far = 750.0
	camera.current = true
	add_child(camera)

	mirror_camera = Camera3D.new()
	mirror_camera.name = "MirrorCamera"
	mirror_camera.fov = 66.0
	mirror_camera.far = 190.0
	add_child(mirror_camera)

	# Continuous looping layers (engine high, engine sub-bass, road roll, wind, tyres, scrape)
	engine_sfx = AudioUtils.make_loop_player(self, SFX_ENGINE, "Engine", -6.0)
	engine_bass_sfx = AudioUtils.make_loop_player(self, SFX_ENGINE_BASS, "Engine", -12.0)
	road_roll_sfx = AudioUtils.make_loop_player(self, SFX_SKID, "SFX", -45.0)
	wind_sfx = AudioUtils.make_loop_player(self, SFX_WIND, "SFX", -50.0)
	skid_sfx = AudioUtils.make_loop_player(self, SFX_SKID, "SFX", -80.0)
	scrape_sfx = AudioUtils.make_loop_player(self, SFX_SCRAPE, "SFX", -80.0)

	# Dedicated weapon SFX players on Weapons bus (smooth ducking with music)
	for i in range(4):
		var wp := AudioStreamPlayer.new()
		wp.bus = "Weapons"
		add_child(wp)
		weapon_sfx_pool.append(wp)

	# Pool of one-shot players: sounds no longer cut each other off abruptly
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		sfx_pool.append(p)

	cam_noise = FastNoiseLite.new()
	cam_noise.seed = 7
	cam_noise.frequency = 1.0

	last_safe_transform = global_transform
	_update_bumper_hud()


func set_spawn_transform(xf: Transform3D) -> void:
	global_transform = xf
	last_safe_transform = xf
	yaw_angle = xf.basis.get_euler().y
	cam_yaw = yaw_angle
	cam_look_pos = xf.origin - xf.basis.z * 6.0 + Vector3(0, 0.85, 0)
	cam_base_pos = xf.origin + xf.basis.z * 5.45 + Vector3(0, 1.88, 0)
	if camera:
		camera.global_position = cam_base_pos
		camera.look_at(cam_look_pos, Vector3.UP)


func trigger_race_go() -> void:
	race_started = true
	forward_speed = 0.5
	if launch_rev > 0.4:
		forward_speed = 2.8
		nitro_gauge = minf(100.0, nitro_gauge + 10.0)
		_play_sfx(SFX_SKID, -18.0)


func get_planar_velocity() -> Vector3:
	var fwd := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle))
	var right := Vector3(cos(yaw_angle), 0.0, -sin(yaw_angle))
	return fwd * forward_speed + right * lateral_speed + external_vel


func get_yaw_rate() -> float:
	return yaw_rate_current + impact_yaw_vel


# Called by the car-vs-car solver in main.gd (impulse based, aware of the contact point)
func apply_collision_response(push_offset: Vector3, delta_vel: Vector3, yaw_vel_kick: float, intensity: float, contact_world: Vector3, rub_speed: float) -> void:
	global_position += Vector3(push_offset.x, 0.0, push_offset.z)
	var fwd := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle))
	var dv_fwd := delta_vel.dot(fwd)
	forward_speed += dv_fwd
	# Sideways part of the hit becomes a sliding push that the tyres progressively absorb
	external_vel += (Vector3(delta_vel.x, 0.0, delta_vel.z) - fwd * dv_fwd) * 0.72
	impact_yaw_vel = clampf(impact_yaw_vel + yaw_vel_kick * 0.35, -1.25, 1.25)

	if rub_speed > 1.2:
		car_rub_timer = 0.18

	if intensity > 0.8:
		var local_c := global_transform.affine_inverse() * contact_world
		cam_trauma = minf(1.0, cam_trauma + clampf(intensity * 0.06, 0.07, 0.45))
		visual_heave_vel -= clampf(intensity * 0.22, 0.2, 1.4)
		var local_impulse := global_transform.basis.inverse() * delta_vel
		cam_jolt += Vector3(-local_impulse.x * 0.032, 0.06, -local_impulse.z * 0.038).clamp(Vector3(-0.3, -0.15, -0.3), Vector3(0.3, 0.3, 0.3))
		if wall_sparks:
			wall_sparks.position = Vector3(clampf(local_c.x, -1.0, 1.0), 0.45, clampf(local_c.z, -2.1, 2.1))
			wall_sparks.emitting = true
			spark_hold_timer = 0.25
		if impact_cooldown <= 0.0:
			impact_cooldown = 0.16
			var vol := lerpf(-16.0, -2.0, clampf(intensity / 9.0, 0.0, 1.0))
			_play_sfx(SFX_CRASH_LIST[randi() % SFX_CRASH_LIST.size()], vol, 0.08)
			if intensity > 7.0:
				_play_sfx(SFX_GLASS, vol - 4.0, 0.1)
		if shield_timer <= 0.0:
			health = maxf(5.0, health - intensity * 0.45)


func _read_simultaneous_inputs() -> Dictionary:
	# Never read keyboard or gamepad if this window is in the background (prevents 2 local windows sharing 1 pad!)
	if not split_screen_mode and get_window() != null and not get_window().has_focus():
		return {
			"gas": 0.0,
			"brake": 0.0,
			"steer": 0.0,
			"drift": false,
			"fire_just": false,
			"rear_fire_just": false,
			"boost_just": false,
			"cycle_just": false,
			"discard_just": false,
			"slot_select": -1,
		}
	# Flexible per-player input routing: supports 1-4 players with ANY mix of Keyboards & Gamepads!
	var dev := input_device
	if dev == "AUTO" and split_screen_mode:
		dev = GameState.player_devices[player_index] if player_index < GameState.player_devices.size() else "KB1"

	var use_kb := (dev == "AUTO" or dev == "KB1" or dev == "KB2")
	var prefix := "p2_" if dev == "KB2" else "p1_"
	var joy_id := -1
	if dev == "AUTO":
		joy_id = 0
	elif dev.begins_with("JOY"):
		joy_id = int(dev.substr(3))
	var has_joy := (joy_id >= 0 and Input.get_connected_joypads().has(joy_id))

	var k_gas := false
	var k_brk := false
	var k_left := false
	var k_right := false
	var k_drift := false
	var k_fire := false
	var k_rear := false
	var k_boost := false
	var k_cycle := false
	var k_disc := false

	if use_kb:
		k_gas = Input.is_key_pressed(GameState.get_key_binding(prefix + "gas"))
		k_brk = Input.is_key_pressed(GameState.get_key_binding(prefix + "brake"))
		k_left = Input.is_key_pressed(GameState.get_key_binding(prefix + "left"))
		k_right = Input.is_key_pressed(GameState.get_key_binding(prefix + "right"))
		k_drift = Input.is_key_pressed(GameState.get_key_binding(prefix + "drift"))
		k_fire = Input.is_key_pressed(GameState.get_key_binding(prefix + "fire"))
		k_rear = Input.is_key_pressed(GameState.get_key_binding(prefix + "rear_fire"))
		k_boost = Input.is_key_pressed(GameState.get_key_binding(prefix + "boost"))
		k_cycle = Input.is_key_pressed(GameState.get_key_binding(prefix + "cycle"))
		k_disc = Input.is_key_pressed(GameState.get_key_binding(prefix + "discard"))

	# Merge Mobile / Web Touchscreen Controls seamlessly!
	if not split_screen_mode:
		k_gas = k_gas or bool(touch_input.get("gas", false))
		k_brk = k_brk or bool(touch_input.get("brake", false))
		k_left = k_left or bool(touch_input.get("left", false))
		k_right = k_right or bool(touch_input.get("right", false))
		k_drift = k_drift or bool(touch_input.get("drift", false))
		k_fire = k_fire or bool(touch_input.get("fire", false))
		k_rear = k_rear or bool(touch_input.get("rear_fire", false))
		k_boost = k_boost or bool(touch_input.get("boost", false))
		k_cycle = k_cycle or bool(touch_input.get("cycle", false))

	# In 1-Player AUTO mode, keep convenient Arrow/WASD/Mouse fallbacks so AZERTY, QWERTY & Arrows all work out of the box!
	if dev == "AUTO" and not split_screen_mode:
		k_gas = k_gas or Input.is_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_W)
		k_brk = k_brk or Input.is_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S)
		k_left = k_left or Input.is_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_A)
		k_right = k_right or Input.is_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)
		k_drift = k_drift or Input.is_key_pressed(KEY_CTRL)
		k_fire = k_fire or Input.is_key_pressed(KEY_F) or Input.is_key_pressed(KEY_ENTER) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		k_boost = k_boost or Input.is_key_pressed(KEY_ALT)
		k_cycle = k_cycle or Input.is_key_pressed(KEY_C) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		k_disc = k_disc or Input.is_key_pressed(KEY_BACKSPACE)

	# Analog Gamepad (Triggers RT/LT + Left Stick + Remappable Face/Shoulder Buttons!)
	var gas_val := 1.0 if k_gas else 0.0
	var brk_val := 1.0 if k_brk else 0.0
	var steer_val := (1.0 if k_left else 0.0) - (1.0 if k_right else 0.0)
	if has_joy:
		var rt := Input.get_joy_axis(joy_id, JOY_AXIS_TRIGGER_RIGHT)
		var lt := Input.get_joy_axis(joy_id, JOY_AXIS_TRIGGER_LEFT)
		if rt > 0.08:
			gas_val = maxf(gas_val, clampf(rt, 0.0, 1.0))
		if lt > 0.08:
			brk_val = maxf(brk_val, clampf(lt, 0.0, 1.0))
		var lx := Input.get_joy_axis(joy_id, JOY_AXIS_LEFT_X)
		if absf(lx) > 0.14:
			steer_val = clampf(-lx, -1.0, 1.0)
		k_drift = k_drift or Input.is_joy_button_pressed(joy_id, GameState.get_joy_binding("drift"))
		k_fire = k_fire or Input.is_joy_button_pressed(joy_id, GameState.get_joy_binding("fire"))
		k_rear = k_rear or Input.is_joy_button_pressed(joy_id, GameState.get_joy_binding("rear_fire"))
		k_boost = k_boost or Input.is_joy_button_pressed(joy_id, GameState.get_joy_binding("boost"))
		k_cycle = k_cycle or Input.is_joy_button_pressed(joy_id, GameState.get_joy_binding("cycle"))
		k_disc = k_disc or Input.is_joy_button_pressed(joy_id, GameState.get_joy_binding("discard"))

	var drift_key := k_drift or (gas_val > 0.5 and brk_val > 0.5 and absf(steer_val) > 0.2)

	var slot_select := -1
	if dev == "AUTO" or dev == "KB1":
		var s0 := Input.is_physical_key_pressed(KEY_1) or Input.is_key_pressed(KEY_KP_1) or Input.is_key_pressed(KEY_1)
		var s1 := Input.is_physical_key_pressed(KEY_2) or Input.is_key_pressed(KEY_KP_2) or Input.is_key_pressed(KEY_2)
		var s2 := Input.is_physical_key_pressed(KEY_3) or Input.is_key_pressed(KEY_KP_3) or Input.is_key_pressed(KEY_3)
		if s0 and not prev_slot_keys[0]:
			slot_select = 0
		elif s1 and not prev_slot_keys[1]:
			slot_select = 1
		elif s2 and not prev_slot_keys[2]:
			slot_select = 2
		prev_slot_keys[0] = s0
		prev_slot_keys[1] = s1
		prev_slot_keys[2] = s2

	var fire_just := k_fire and not prev_fire_down
	var rear_fire_just := k_rear and not prev_rear_fire_down
	var boost_just := k_boost and not prev_boost_down
	var cycle_just := k_cycle and not prev_cycle_down
	var discard_just := k_disc and not prev_discard_down
	prev_fire_down = k_fire
	prev_rear_fire_down = k_rear
	prev_boost_down = k_boost
	prev_cycle_down = k_cycle
	prev_discard_down = k_disc

	return {
		"gas": gas_val,
		"brake": brk_val,
		"steer": steer_val,
		"drift": drift_key,
		"fire_just": fire_just,
		"rear_fire_just": rear_fire_just,
		"boost_just": boost_just,
		"cycle_just": cycle_just,
		"discard_just": discard_just,
		"slot_select": slot_select,
	}


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("reset_car"):
		_reset_to_safe()

	if impact_cooldown > 0.0:
		impact_cooldown = maxf(0.0, impact_cooldown - delta)
	car_rub_timer = maxf(0.0, car_rub_timer - delta)
	spark_hold_timer = maxf(0.0, spark_hold_timer - delta)
	cam_jolt = cam_jolt.lerp(Vector3.ZERO, minf(1.0, delta * 12.0))
	# Collision push decays with realistic tire grip
	external_vel = external_vel.lerp(Vector3.ZERO, minf(1.0, delta * 9.5))
	impact_yaw_vel = lerpf(impact_yaw_vel, 0.0, minf(1.0, delta * 4.5))

	var inp := _read_simultaneous_inputs()
	var gas: float = inp["gas"]
	var brk: float = inp["brake"]
	var steer_raw: float = inp["steer"]

	# Direct slot selection [1] [2] [3]
	var slot_sel: int = int(inp["slot_select"])
	if slot_sel >= 0 and slot_sel < 3 and slot_sel != active_slot:
		active_slot = slot_sel
		_update_bumper_hud()
		_play_sfx(preload("res://assets/audio/packs/ui_countdown/click_002.ogg"), -10.0, 0.04)

	# Smart cycle: skips empty slots so you never switch onto nothing!
	if inp["cycle_just"]:
		var found := -1
		for step in range(1, 4):
			var cand := (active_slot + step) % 3
			if powerup_slots[cand] != "":
				found = cand
				break
		if found != -1 and found != active_slot:
			active_slot = found
			_update_bumper_hud()
			_play_sfx(preload("res://assets/audio/packs/ui_countdown/click_002.ogg"), -10.0, 0.04)

	# Tactical discard [X] to free a slot for a better powerup ahead
	if inp["discard_just"] and powerup_slots[active_slot] != "":
		powerup_slots[active_slot] = ""
		for i in range(3):
			if powerup_slots[i] != "":
				active_slot = i
				break
		_update_bumper_hud()
		_play_sfx(preload("res://assets/audio/packs/ui_countdown/click_002.ogg"), -12.0, 0.08)

	var fwd_vec := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle)).normalized()
	var right_vec := Vector3(cos(yaw_angle), 0.0, -sin(yaw_angle)).normalized()

	if not race_started:
		forward_speed = 0.0
		lateral_speed = 0.0
		global_transform = last_safe_transform
		launch_rev = lerpf(launch_rev, gas, delta * 6.0)
		long_accel_s = 0.0
		current_gear_label = "N"
		current_rpm_norm = clampf(0.18 + launch_rev * 0.68, 0.15, 0.96)
		if engine_sfx:
			engine_sfx.pitch_scale = lerpf(engine_sfx.pitch_scale, 0.75 + launch_rev * 0.45, minf(1.0, delta * 8.0))
			engine_sfx.volume_db = lerpf(engine_sfx.volume_db, lerpf(-15.0, -8.0, launch_rev), minf(1.0, delta * 6.0))
		if engine_bass_sfx:
			engine_bass_sfx.pitch_scale = lerpf(engine_bass_sfx.pitch_scale, 0.72 + launch_rev * 0.35, minf(1.0, delta * 8.0))
			engine_bass_sfx.volume_db = lerpf(engine_bass_sfx.volume_db, lerpf(-26.0, -16.0, launch_rev), minf(1.0, delta * 6.0))
		_update_cameras_and_hud(delta, fwd_vec, Vector3.UP, 0.0, false)
		return

	# Realistic Wreck Spin-Out (ALWAYS stays safely clamped inside track barriers!)
	if wrecked_timer > 0.0:
		wrecked_timer -= delta
		forward_speed = move_toward(forward_speed, 0.0, 14.0 * delta)
		lateral_speed = move_toward(lateral_speed, 0.0, 12.0 * delta)
		yaw_angle += wreck_spin_vel * delta
		wreck_spin_vel = move_toward(wreck_spin_vel, 0.0, 3.2 * delta)
		fwd_vec = Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle)).normalized()
		global_position += (fwd_vec * forward_speed + external_vel) * delta
		if track_curve != null:
			var w_off := track_curve.get_closest_offset(global_position)
			var w_xf := track_curve.sample_baked_with_rotation(w_off)
			var w_right := (-w_xf.basis.z).cross(Vector3.UP).normalized()
			global_position.y = lerpf(global_position.y, w_xf.origin.y + 0.02, minf(1.0, delta * 20.0))
			var w_lat := (global_position - w_xf.origin).dot(w_right)
			var w_max := track_half_width - CAR_HALF_WIDTH - 0.15
			if absf(w_lat) > w_max:
				global_position -= w_right * signf(w_lat) * (absf(w_lat) - w_max)
		global_transform.basis = Basis.from_euler(Vector3(road_pitch, yaw_angle, 0.0))
		if damage_smoke:
			damage_smoke.emitting = true
		_update_car_audio(delta, 0.0, 1.0, clampf(absf(forward_speed) / max_speed_ms, 0.0, 1.0))
		_update_cameras_and_hud(delta, fwd_vec, Vector3.UP, clampf(absf(forward_speed) / max_speed_ms, 0.0, 1.0), false)
		if wrecked_timer <= 0.0:
			health = 100.0
			_reset_to_safe()
		return

	# Power-up trigger (Forward [E] or Rear Tactical Fire [V] / Brake+E) — NEVER triggers free turbo when empty!
	if inp["fire_just"] or inp["rear_fire_just"]:
		if powerup_slots[active_slot] != "":
			var is_rear := bool(inp["rear_fire_just"]) or (brk > 0.5 and powerup_slots[active_slot] == "LIGHTNING")
			_activate_powerup(is_rear)

	# Dedicated Drift-Nitro Boost button [Shift / Y] only when drift nitro gauge is charged!
	if inp["boost_just"] and nitro_gauge >= 25.0 and nitro_timer <= 0.0:
		nitro_gauge -= 25.0
		nitro_timer = 1.9
		cam_jolt += Vector3(0, 0.06, 0.22)
		_play_sfx(SFX_NITRO)

	if nitro_timer > 0.0:
		nitro_timer = maxf(0.0, nitro_timer - delta)
	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
	shield_mesh.visible = shield_timer > 0.0
	nitro_glow.visible = nitro_timer > 0.0
	if damage_smoke:
		damage_smoke.emitting = health < 65.0

	var abs_speed := sqrt(forward_speed * forward_speed + lateral_speed * lateral_speed)
	var speed_ratio := clampf(abs_speed / max_speed_ms, 0.0, 1.0)

	# Optional beginner Steering Assist (GDD §2.2) gently aligns with upcoming track curve
	if GameState.steer_assist and absf(steer_raw) < 0.05 and track_curve != null and forward_speed > 5.0:
		var a_off := track_curve.get_closest_offset(global_position)
		var a_xf := track_curve.sample_baked_with_rotation(fmod(a_off + 16.0, track_curve.get_baked_length()))
		var to_ahead := (a_xf.origin - global_position)
		to_ahead.y = 0.0
		if to_ahead.length() > 0.5:
			var align_cross := fwd_vec.cross(to_ahead.normalized()).y
			steer_raw = clampf(align_cross * 1.15, -0.55, 0.55)

	# 1. SILKY-SMOOTH, WEIGHTED BLUR STEERING (Scaled by user sensitivity setting!)
	var sens: float = clampf(GameState.steer_sensitivity, 0.70, 1.35)
	if absf(steer_raw) > 0.01:
		var rate := (8.2 if (steer_raw * steer_filtered < 0.0) else 5.4) * sens
		steer_filtered = move_toward(steer_filtered, steer_raw, delta * rate)
	else:
		steer_filtered = move_toward(steer_filtered, 0.0, delta * 7.4)

	var steer_shaped := signf(steer_filtered) * pow(absf(steer_filtered), 1.38)

	var was_drifting := is_drifting
	is_drifting = bool(inp["drift"]) and forward_speed > 9.5 and (absf(steer_filtered) > 0.12 or absf(lateral_speed) > 2.0)

	if is_drifting:
		drift_duration += delta
		total_drift_time += delta
		nitro_gauge = minf(100.0, nitro_gauge + delta * 22.0)
	else:
		if was_drifting and drift_duration >= 0.8:
			nitro_timer = maxf(nitro_timer, 0.85)
		drift_duration = 0.0

	if drift_particles:
		var is_dirt := (GameState.selected_track_id == "savane_nord")
		drift_particles.emitting = is_drifting or (is_dirt and abs_speed > 8.5)

	# Slipstream behind rivals
	var slipstream_bonus := 0.0
	for r_car in rival_refs:
		if is_instance_valid(r_car):
			var to_rival: Vector3 = (r_car as Node3D).global_position - global_position
			var dist_ahead := to_rival.dot(fwd_vec)
			var lat_off := absf(to_rival.dot(right_vec))
			if dist_ahead > 4.2 and dist_ahead < 22.0 and lat_off < 2.2:
				slipstream_bonus = 3.2
				nitro_gauge = minf(100.0, nitro_gauge + delta * 6.0)
				break

	var prev_forward_speed := forward_speed

	# 2. LONGITUDINAL ACCELERATION, BRAKING, DAMAGE WEAR & NATURAL DRAG
	var damage_perf := 0.92 if health < 35.0 else (0.97 if health < 65.0 else 1.0)
	var cur_max := (max_speed_ms * damage_perf) + slipstream_bonus + (6.8 if nitro_timer > 0.0 else 0.0)
	if nitro_timer > 0.0:
		forward_speed = move_toward(forward_speed, cur_max, engine_accel * 1.45 * delta)
	elif gas > 0.0 and (not brk > 0.0 or is_drifting):
		if forward_speed < 0.0:
			forward_speed = move_toward(forward_speed, 0.0, brake_decel * delta)
		else:
			var accel_curve := lerpf(1.15, 0.62, clampf(forward_speed / cur_max, 0.0, 1.0)) * damage_perf
			if is_drifting:
				accel_curve *= 0.92
			# Subtle torque dip during gear upshift
			accel_curve *= (1.0 - shift_dip * 0.22)
			forward_speed = move_toward(forward_speed, cur_max, engine_accel * accel_curve * delta)
	elif brk > 0.0:
		if forward_speed > 0.5:
			forward_speed = move_toward(forward_speed, 0.0, brake_decel * delta)
		else:
			forward_speed = move_toward(forward_speed, -reverse_max_ms, engine_accel * 0.72 * delta)
	else:
		forward_speed = move_toward(forward_speed, 0.0, coast_drag * delta)

	# Longitudinal G (drives the camera inertia on braking / acceleration)
	var inst_accel := (forward_speed - prev_forward_speed) / maxf(delta, 0.001)
	long_accel_s = lerpf(long_accel_s, inst_accel, minf(1.0, delta * 6.0))

	# 3. ACKERMANN GEOMETRY + HIGH LATERAL FRICTION ARCADE GRIP
	var max_wheel_rad := deg_to_rad(lerpf(max_steer_deg_low, max_steer_deg_high, speed_ratio))
	var front_wheel_angle := steer_shaped * max_wheel_rad

	var ackermann_yaw := (forward_speed / wheelbase) * tan(front_wheel_angle)
	var lat_g_cap := (max_lateral_g * 1.28) if is_drifting else max_lateral_g
	if absf(forward_speed) > 3.0:
		var max_grip_yaw := lat_g_cap / absf(forward_speed)
		ackermann_yaw = clampf(ackermann_yaw, -max_grip_yaw, max_grip_yaw)

	yaw_rate_current = lerpf(yaw_rate_current, ackermann_yaw, minf(1.0, delta * 10.5))
	yaw_angle += (yaw_rate_current + impact_yaw_vel) * delta

	# 4. HIGH LATERAL FRICTION (Grippy, nervous arcade feel; controlled slide in drift!)
	if is_drifting:
		lateral_speed += -steer_shaped * absf(forward_speed) * 0.85 * delta
		lateral_speed = clampf(lateral_speed, -13.5, 13.5)
		lateral_speed = move_toward(lateral_speed, 0.0, 10.5 * delta)
	else:
		lateral_speed = move_toward(lateral_speed, 0.0, 32.0 * delta)
		lateral_speed = lerpf(lateral_speed, 0.0, minf(1.0, delta * 24.0))

	# 4. APPLY PLANAR MOTION & EXACT ROAD SURFACE GROUNDING (Tires 100% Glued to Tarmac!)
	fwd_vec = Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle)).normalized()
	right_vec = Vector3(cos(yaw_angle), 0.0, -sin(yaw_angle)).normalized()
	var move_vel := fwd_vec * forward_speed + right_vec * lateral_speed + external_vel
	global_position += Vector3(move_vel.x, 0.0, move_vel.z) * delta

	var wrong_way := false
	var wall_lean := 0.0
	var is_scraping := false
	var deepest_corner_local := Vector3.ZERO
	var max_penetration := -999.0

	if track_curve != null:
		var closest_off := track_curve.get_closest_offset(global_position)
		var total_len := track_curve.get_baked_length()
		var road_xf := track_curve.sample_baked_with_rotation(closest_off)
		var ahead_xf := track_curve.sample_baked_with_rotation(fmod(closest_off + 2.5, total_len))
		var road_fwd := -road_xf.basis.z.normalized()
		var road_right := road_fwd.cross(Vector3.UP).normalized()

		# Exact road height & smooth slope pitch (zero bouncing, zero floating!)
		var prev_y := global_position.y
		var target_y := road_xf.origin.y + 0.02
		global_position.y = lerpf(global_position.y, target_y, minf(1.0, delta * 28.0))
		visual_heave_vel += (prev_y - global_position.y) * 12.0

		var slope_vec := (ahead_xf.origin - road_xf.origin).normalized()
		var car_align := fwd_vec.dot(road_fwd)
		road_pitch = lerpf(road_pitch, asin(clampf(slope_vec.y, -0.4, 0.4)) * car_align, delta * 10.0)

		if car_align < -0.35 and abs_speed > 3.0:
			wrong_way = true

		# Align body transform before checking 4 bumper corners
		global_transform.basis = Basis.from_euler(Vector3(road_pitch, yaw_angle, 0.0))

		# 5. REALISTIC 4-CORNER CONCRETE BARRIER RUBBING & SPARKS
		var wall_limit := track_half_width - 0.12
		for c_local: Vector3 in BUMPER_CORNERS:
			var c_world: Vector3 = global_transform * c_local
			var c_lat: float = (c_world - road_xf.origin).dot(road_right)
			var pen: float = absf(c_lat) - wall_limit
			if pen > 0.0:
				is_scraping = true
				var side_sign := signf(c_lat)
				var wall_outward := road_right * side_sign

				if pen > max_penetration:
					max_penetration = pen
					deepest_corner_local = c_local

				# Push car flush against inner concrete face
				global_position -= wall_outward * pen

				var cur_planar := get_planar_velocity()
				var out_speed := cur_planar.dot(wall_outward)
				# Play heavy impact thud ONLY on initial contact (never machine-gun while rubbing!)
				if not was_scraping_wall and out_speed > 3.2 and impact_cooldown <= 0.0:
					impact_cooldown = 0.45
					_play_sfx(SFX_CRASH_LIST[randi() % SFX_CRASH_LIST.size()], lerpf(-16.0, -4.0, clampf(out_speed / 14.0, 0.0, 1.0)), 0.08)
					cam_trauma = minf(1.0, cam_trauma + clampf(out_speed * 0.03, 0.1, 0.45))
					var local_outward := global_transform.basis.inverse() * wall_outward
					cam_jolt += -local_outward * clampf(out_speed * 0.035, 0.05, 0.22) + Vector3(0, 0.06, 0)
					var hit_sin := clampf(out_speed / maxf(5.0, abs_speed), 0.0, 1.0)
					forward_speed *= (1.0 - hit_sin * 0.24)

				# Remove outward velocity & smoothly guide nose along concrete barrier!
				lateral_speed *= (1.0 - 10.0 * delta)
				forward_speed *= (1.0 - 0.28 * delta)
				var align_dir := road_fwd if car_align >= -0.1 else -road_fwd
				var yaw_diff := fwd_vec.cross(align_dir).y
				yaw_angle += yaw_diff * 5.8 * delta
				wall_lean = -side_sign * 0.042

		was_scraping_wall = is_scraping
		# Continuous barrier rubbing wears chassis health (reduced 80% when Shield active)
		if is_scraping and abs_speed > 5.0:
			var scrape_dmg := 2.4 * (0.2 if shield_timer > 0.0 else 1.0)
			health = maxf(0.0, health - scrape_dmg * delta)
			if health <= 0.0 and wrecked_timer <= 0.0:
				_trigger_wreck()

		# Re-clamp center as absolute guarantee against ever leaving track
		var center_lat := (global_position - road_xf.origin).dot(road_right)
		var center_max := track_half_width - CAR_HALF_WIDTH
		if absf(center_lat) > center_max:
			global_position -= road_right * signf(center_lat) * (absf(center_lat) - center_max)

		# Split-Route Central Median Island collision (choose Left OR Right fork cleanly!)
		if track_ref != null and track_ref.has_method("get_split_island_half_width"):
			var island_hw: float = float(track_ref.call("get_split_island_half_width", closest_off))
			if island_hw > 0.25:
				var min_clear := island_hw + CAR_HALF_WIDTH
				if absf(center_lat) < min_clear:
					var push_side := 1.0 if center_lat >= 0.0 else -1.0
					global_position += road_right * push_side * (min_clear - absf(center_lat))
					lateral_speed *= 0.4
					forward_speed *= (1.0 - 0.15 * delta)

		global_transform.basis = Basis.from_euler(Vector3(road_pitch, yaw_angle, 0.0))

	# Spring-damper visual suspension heave, roll & pitch on CarVisuals
	visual_heave_vel += (-visual_heave * 45.0 - visual_heave_vel * 8.5) * delta
	visual_heave = clampf(visual_heave + visual_heave_vel * delta, -0.06, 0.06)

	# Dynamic sport-suspension roll (subtle, grounded, zero boat-rocking):
	var lat_force := (yaw_rate_current * forward_speed) / max_lateral_g
	var target_roll := -clampf(steer_shaped * 0.045 * speed_ratio + lat_force * 0.025, -0.068, 0.068) + wall_lean
	visual_roll = lerpf(visual_roll, target_roll, delta * 8.0)

	# Dynamic pitch driven by actual longitudinal G-forces + gear shift kick!
	var accel_pitch := clampf(-long_accel_s * 0.0024, -0.055, 0.072)
	var shift_pitch := shift_dip * 0.018
	var target_pitch := accel_pitch + shift_pitch
	if nitro_timer > 0.0:
		target_pitch -= 0.022
	visual_pitch = lerpf(visual_pitch, target_pitch, delta * 10.5)

	var slip_vis_yaw := clampf(-lateral_speed * 0.042, -0.42, 0.42) if is_drifting else 0.0

	if visuals:
		visuals.position = Vector3(0.0, visual_heave, 0.0)
		visuals.rotation = Vector3(visual_pitch, slip_vis_yaw, visual_roll)

	if wall_sparks:
		if is_scraping and abs_speed > 4.0:
			wall_sparks.position = Vector3(signf(deepest_corner_local.x) * 0.98, 0.42, deepest_corner_local.z * 0.6)
			wall_sparks.emitting = true
		elif spark_hold_timer <= 0.0:
			wall_sparks.emitting = false

	if scrape_sfx:
		if (is_scraping or car_rub_timer > 0.0) and abs_speed > 3.5:
			scrape_sfx.volume_db = lerpf(scrape_sfx.volume_db, lerpf(-15.0, -4.0, speed_ratio), delta * 18.0)
			scrape_sfx.pitch_scale = lerpf(0.88, 1.35, speed_ratio)
		else:
			scrape_sfx.volume_db = lerpf(scrape_sfx.volume_db, -80.0, delta * 20.0)

	var wheel_steer_angle := front_wheel_angle
	for key in steer_pivots.keys():
		(steer_pivots[key] as Node3D).rotation.y = wheel_steer_angle
	for key in wheel_pivots.keys():
		(wheel_pivots[key] as Node3D).rotate_x(-forward_speed * delta / 0.34)

	var braking_vis := (brk > 0.05 and forward_speed > 0.5) or is_drifting
	for bm in brake_mats:
		bm.emission_energy_multiplier = 6.5 if braking_vis else 1.0
	for bl in brake_lights:
		(bl as OmniLight3D).light_energy = 2.6 if braking_vis else 0.0

	_update_car_audio(delta, gas, brk, speed_ratio)

	_update_cameras_and_hud(delta, fwd_vec, global_transform.basis.y, speed_ratio, wrong_way)


func _update_car_audio(delta: float, gas: float, brk: float, speed_ratio: float) -> void:
	var abs_fs := absf(forward_speed)
	var speed_kmh_phys := abs_fs * 5.8

	# Realistic 6-speed progressive gear ratios (short punchy 1st/2nd, tall 5th/6th)
	var gear_thresholds := [0.0, 48.0, 86.0, 124.0, 158.0, 190.0, 245.0]
	var gear_idx := 0
	if forward_speed < -0.5:
		current_gear_label = "R"
		gear_idx = 0
	else:
		for g in range(6):
			if speed_kmh_phys >= gear_thresholds[g]:
				gear_idx = g
		current_gear_label = str(gear_idx + 1)

	if gear_idx > prev_gear_idx and gas > 0.0 and forward_speed > 1.0:
		shift_dip = 1.0
	prev_gear_idx = gear_idx
	shift_dip = move_toward(shift_dip, 0.0, delta * 5.0)

	var g_low: float = gear_thresholds[gear_idx]
	var g_high: float = gear_thresholds[gear_idx + 1]
	var gear_frac := clampf((speed_kmh_phys - g_low) / maxf(1.0, g_high - g_low), 0.0, 1.0)
	var rpm := clampf(0.24 + gear_frac * 0.68 + (0.08 if nitro_timer > 0.0 else 0.0) - shift_dip * 0.14, 0.18, 1.0)
	current_rpm_norm = lerpf(current_rpm_norm, rpm, minf(1.0, delta * 14.0))

	# 1. Main engine whine & revs (Balanced cleanly with music)
	if engine_sfx:
		var target_pitch := (0.76 + rpm * 0.58) * (1.0 - 0.10 * shift_dip)
		engine_sfx.pitch_scale = lerpf(engine_sfx.pitch_scale, target_pitch, minf(1.0, delta * 9.0))
		var engine_load := 1.0 if nitro_timer > 0.0 else (gas if brk <= 0.0 else 0.15)
		var target_vol := lerpf(-14.0, -8.5, engine_load) - 3.5 * shift_dip
		if nitro_timer > 0.0:
			target_vol += 2.0
		engine_sfx.volume_db = lerpf(engine_sfx.volume_db, target_vol, minf(1.0, delta * 7.0))

	# 2. Deep sub-bass engine growl (warm, subtle, never muddy)
	if engine_bass_sfx:
		var bass_load := 1.0 if nitro_timer > 0.0 else (gas if brk <= 0.0 else 0.1)
		var bass_pitch := 0.72 + rpm * 0.35
		engine_bass_sfx.pitch_scale = lerpf(engine_bass_sfx.pitch_scale, bass_pitch, minf(1.0, delta * 8.0))
		var bass_vol := lerpf(-26.0, -16.5, bass_load)
		engine_bass_sfx.volume_db = lerpf(engine_bass_sfx.volume_db, bass_vol, minf(1.0, delta * 6.0))

	# 3. Continuous tarmac road-roll rumble (tire rolling surface noise)
	if road_roll_sfx:
		var roll_ratio := clampf(abs_fs / max_speed_ms, 0.0, 1.0)
		var roll_vol := lerpf(-38.0, -20.0, roll_ratio) if abs_fs > 1.0 else -80.0
		road_roll_sfx.volume_db = lerpf(road_roll_sfx.volume_db, roll_vol, minf(1.0, delta * 6.0))
		road_roll_sfx.pitch_scale = lerpf(0.65, 1.35, roll_ratio)

	# 4. Progressive tyre friction scrub (cornering G + brake bite + drift)
	if skid_sfx:
		var cornering_scrub := (absf(yaw_rate_current) * 0.30 + absf(lateral_speed) * 0.12) * clampf(abs_fs * 0.05, 0.0, 1.0)
		var brake_scrub := 0.55 if (brk > 0.1 and abs_fs > 5.0) else 0.0
		var drift_scrub := (0.80 + absf(lateral_speed) * 0.08) if is_drifting else 0.0
		var total_scrub := clampf(maxf(cornering_scrub, maxf(brake_scrub, drift_scrub)), 0.0, 1.2)
		if total_scrub > 0.12:
			var skid_target := lerpf(-26.0, -8.0, clampf(total_scrub, 0.0, 1.0))
			skid_sfx.volume_db = lerpf(skid_sfx.volume_db, skid_target, minf(1.0, delta * 15.0))
			skid_sfx.pitch_scale = lerpf(0.86, 1.15, speed_ratio)
		else:
			skid_sfx.volume_db = lerpf(skid_sfx.volume_db, -80.0, minf(1.0, delta * 8.0))

	# 5. Wind velocity rush
	if wind_sfx:
		wind_sfx.volume_db = lerpf(wind_sfx.volume_db, lerpf(-42.0, -12.0, speed_ratio * speed_ratio), minf(1.0, delta * 4.5))
		wind_sfx.pitch_scale = lerpf(0.75, 1.30, speed_ratio)


func _update_cameras_and_hud(delta: float, fwd_vec: Vector3, up_vec: Vector3, speed_ratio: float, wrong_way: bool) -> void:
	# Blur-style springy camera yaw lag: smooth, never jerky!
	var yaw_lag_speed := 3.8 if is_drifting else 5.2
	cam_yaw = lerp_angle(cam_yaw, yaw_angle, minf(1.0, delta * yaw_lag_speed))
	var cam_fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw)).normalized()
	var right_vec := Vector3(cos(yaw_angle), 0.0, -sin(yaw_angle)).normalized()

	# Weight transfer felt through the camera:
	var la := clampf(long_accel_s, -36.0, 24.0)
	var dist_off := 0.0
	var height_off := 0.0
	var look_pitch_off := 0.0
	if la < 0.0:
		var b_factor := clampf(-la / 34.0, 0.0, 1.0)
		dist_off = -b_factor * 0.38
		height_off = b_factor * 0.22
		look_pitch_off = -b_factor * 0.12
	else:
		var a_factor := clampf(la / 22.0, 0.0, 1.0)
		dist_off = a_factor * 0.55
		height_off = -a_factor * 0.12
		look_pitch_off = a_factor * 0.06

	var world_cam_jolt := global_transform.basis * cam_jolt

	cam_trauma = maxf(0.0, cam_trauma - delta * 1.5)
	shake_time += delta
	var shake := cam_trauma * cam_trauma
	var shake_off := Vector3.ZERO
	var shake_roll := 0.0
	if shake > 0.0001 and cam_noise:
		var nt := shake_time * 26.0
		shake_off = Vector3(cam_noise.get_noise_2d(nt, 0.0), cam_noise.get_noise_2d(nt, 40.0), cam_noise.get_noise_2d(nt, 80.0)) * 0.50 * shake
		shake_roll = cam_noise.get_noise_2d(nt, 120.0) * 0.06 * shake

	var speed_vibe := Vector3.ZERO
	if speed_ratio > 0.65:
		var v_mag := (speed_ratio - 0.65) * 0.016
		speed_vibe = Vector3(randf_range(-v_mag, v_mag), randf_range(-v_mag * 0.8, v_mag * 0.8), 0.0)
	var boost_vib := Vector3(randf_range(-0.02, 0.02), randf_range(-0.016, 0.016), 0.0) if nitro_timer > 0.0 else Vector3.ZERO

	var cam_dist := (4.95 if nitro_timer <= 0.0 else 4.68) + dist_off
	var desired_cam := global_position - cam_fwd * cam_dist + Vector3(0.0, 1.66 + height_off, 0.0) + world_cam_jolt + boost_vib + speed_vibe
	# Smoothed Blur chase camera tracking
	cam_base_pos = cam_base_pos.lerp(desired_cam, minf(1.0, delta * 10.5))
	camera.global_position = cam_base_pos + shake_off

	# Apex anticipation (smoothed corner lead)
	var corner_lead := right_vec * (-steer_filtered * 0.85 * speed_ratio)
	var desired_look := global_position + fwd_vec * 6.8 + corner_lead + Vector3(0.0, 0.78 + look_pitch_off, 0.0) + world_cam_jolt * 0.25
	cam_look_pos = cam_look_pos.lerp(desired_look, minf(1.0, delta * 11.5))
	camera.look_at(cam_look_pos + shake_off * 0.30, Vector3.UP)

	cam_roll = lerpf(cam_roll, -steer_filtered * deg_to_rad(1.5) * speed_ratio, delta * 6.0)
	camera.rotation.z = cam_roll + shake_roll

	# Dynamic FOV directly tied to velocity (60° base -> 74° top speed -> 82° on Nitro)
	var speed_t := clampf(absf(forward_speed) / max_speed_ms, 0.0, 1.0)
	var dynamic_fov := lerpf(60.0, 74.0, pow(speed_t, 1.15))
	if nitro_timer > 0.0:
		dynamic_fov = lerpf(dynamic_fov, 82.0, clampf(nitro_timer / 0.8, 0.0, 1.0))
	var brake_compression := clampf(-la * 0.08, 0.0, 3.5) if la < 0.0 else 0.0
	var target_fov := dynamic_fov - brake_compression
	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 5.5))

	if mirror_camera and mirror_camera.get_parent() != self:
		mirror_camera.global_position = global_position + up_vec * 1.48 - fwd_vec * 2.15
		mirror_camera.look_at(global_position - fwd_vec * 30.0 + Vector3(0, 1.35, 0), Vector3.UP)

	# Live target lock-on when LIGHTNING is selected!
	locked_rival = _find_locked_rival() if (race_started and powerup_slots[active_slot] == "LIGHTNING") else null

	var speed_kmh := get_planar_velocity().length() * 5.8 if race_started else 0.0
	var shield_ratio := clampf(shield_timer / SHIELD_MAX_DURATION, 0.0, 1.0)
	var nitro_ratio := clampf(nitro_timer / NITRO_MAX_DURATION, 0.0, 1.0)
	emit_signal("stats_updated", speed_kmh, powerup_slots, active_slot, is_drifting, current_lap, health, nitro_gauge, race_position, total_racers, wrong_way, current_gear_label, current_rpm_norm, shield_ratio, nitro_ratio, locked_rival, incoming_threat)


func _find_locked_rival() -> Node3D:
	if track_curve == null:
		return null
	var total_len := track_curve.get_baked_length()
	var my_off := track_curve.get_closest_offset(global_position)
	var best_rival: Node3D = null
	var best_dist := 95.0
	for r_car in rival_refs:
		if not is_instance_valid(r_car):
			continue
		if "wrecked_timer" in r_car and float(r_car.get("wrecked_timer")) > 0.0:
			continue
		var r_off := track_curve.get_closest_offset((r_car as Node3D).global_position)
		var ahead := fmod(r_off - my_off + total_len, total_len)
		if ahead > 3.0 and ahead < best_dist:
			best_dist = ahead
			best_rival = r_car as Node3D
	return best_rival


func _find_rear_rival() -> Node3D:
	if track_curve == null:
		return null
	var total_len := track_curve.get_baked_length()
	var my_off := track_curve.get_closest_offset(global_position)
	var best_rival: Node3D = null
	var best_dist := 85.0
	for r_car in rival_refs:
		if not is_instance_valid(r_car):
			continue
		if "wrecked_timer" in r_car and float(r_car.get("wrecked_timer")) > 0.0:
			continue
		var r_off := track_curve.get_closest_offset((r_car as Node3D).global_position)
		var behind := fmod(my_off - r_off + total_len, total_len)
		if behind > 3.0 and behind < best_dist:
			best_dist = behind
			best_rival = r_car as Node3D
	return best_rival


func collect_powerup(p_type: String) -> bool:
	for i in range(3):
		if powerup_slots[i] == "":
			powerup_slots[i] = p_type
			# Auto-select newly acquired powerup if current slot was empty!
			if powerup_slots[active_slot] == "":
				active_slot = i
			_play_sfx(SFX_PICKUP, -9.0)
			_update_bumper_hud()
			emit_signal("powerup_collected", p_type)
			return true
	return false


func _activate_powerup(is_rear: bool = false) -> void:
	var p_type := powerup_slots[active_slot]
	powerup_slots[active_slot] = ""
	emit_signal("powerup_used", p_type)
	var forward_dir := -global_transform.basis.z.normalized()

	match p_type:
		"NITRO":
			if is_rear:
				# Authentic Blur Air-Brake (Rear Nitro): instant deceleration for sharp hairpin dives!
				forward_speed *= 0.42
				lateral_speed *= 0.35
				cam_jolt += Vector3(0, -0.06, -0.22)
				cam_trauma = minf(1.0, cam_trauma + 0.16)
				_play_weapon_sfx(SFX_SHOCKWAVE, -6.0, 0.08)
			else:
				nitro_timer = NITRO_MAX_DURATION
				cam_jolt += Vector3(0, 0.06, 0.26)
				_play_weapon_sfx(SFX_NITRO, -4.0)
		"SHIELD":
			shield_timer = SHIELD_MAX_DURATION
			_play_weapon_sfx(SFX_PICKUP, -5.0)
		"SHOCKWAVE":
			cam_jolt += Vector3(0, 0.12, 0.16)
			cam_trauma = minf(1.0, cam_trauma + 0.28)
			emit_signal("shockwave_triggered", self)
			_play_weapon_sfx(SFX_SHOCKWAVE, -5.5)
		"LIGHTNING":
			cam_jolt += Vector3(0, 0.04, -0.10 if is_rear else 0.10)
			var tgt := _find_rear_rival() if is_rear else locked_rival
			emit_signal("lightning_triggered", self, tgt, is_rear)
			_play_weapon_sfx(SFX_ZAP, -5.5)
		"MINE":
			var drop_pos := (global_position - forward_dir * 4.0) if is_rear else (global_position + forward_dir * 22.0)
			if not is_rear and track_curve:
				var ahead_off := fmod(track_curve.get_closest_offset(global_position) + 22.0, track_curve.get_baked_length())
				drop_pos = track_curve.sample_baked(ahead_off)
			emit_signal("mine_dropped", drop_pos)
			_play_weapon_sfx(SFX_PICKUP, -6.5)

	for i in range(3):
		if powerup_slots[i] != "":
			active_slot = i
			break
	_update_bumper_hud()


func _play_weapon_sfx(stream: AudioStream, vol_db: float = -4.0, pitch_var: float = 0.03) -> void:
	if stream == null or weapon_sfx_pool.is_empty():
		return
	var chosen: AudioStreamPlayer = null
	for p in weapon_sfx_pool:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = weapon_sfx_pool[weapon_sfx_idx]
		weapon_sfx_idx = (weapon_sfx_idx + 1) % weapon_sfx_pool.size()
	chosen.stream = stream
	chosen.volume_db = vol_db
	chosen.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	chosen.play()


func _update_bumper_hud() -> void:
	if bumper_mats.size() < 3:
		return
	for slot_idx in range(3):
		var item := powerup_slots[slot_idx]
		var sm := bumper_mats[slot_idx] as ShaderMaterial
		var mesh_inst := bumper_slots[slot_idx] as MeshInstance3D
		if sm == null or mesh_inst == null:
			continue
		var is_selected := (slot_idx == active_slot)
		mesh_inst.scale = Vector3(1.25, 1.25, 1.25) if is_selected else Vector3(0.85, 0.85, 0.85)
		if item == "":
			sm.set_shader_parameter("glow_color", Color(0.75, 0.82, 0.95, 0.12 if not is_selected else 0.35))
			sm.set_shader_parameter("glyph_id", 0)
		else:
			var c := _powerup_color(item)
			c.a = 1.0 if is_selected else 0.55
			sm.set_shader_parameter("glow_color", c)
			sm.set_shader_parameter("glyph_id", _powerup_glyph_id(item))
	if bumper_label:
		bumper_label.text = "" # Cleanly moved to the dedicated 2D Power-Up Deck HUD!


func _powerup_glyph_id(item: String) -> int:
	match item:
		"SHOCKWAVE": return 1
		"NITRO": return 2
		"SHIELD": return 3
		"LIGHTNING": return 4
		"MINE": return 5
	return 0


func _powerup_color(item: String) -> Color:
	match item:
		"NITRO": return Color(1.0, 0.42, 0.05)
		"SHIELD": return Color(0.08, 1.0, 0.45)
		"SHOCKWAVE": return Color(0.85, 0.18, 1.0)
		"LIGHTNING": return Color(0.10, 0.90, 1.0)
		"MINE": return Color(1.0, 0.15, 0.22)
	return Color.WHITE


func take_damage(amount: float) -> void:
	if shield_timer > 0.0:
		shield_timer = 0.0
		_play_weapon_sfx(SFX_SHOCKWAVE, -5.0)
		cam_trauma = minf(1.0, cam_trauma + 0.18)
		return
	health = maxf(0.0, health - amount * damage_mult)
	# Controllable realistic fishtail kick (never flips the car backwards!)
	var kick_dir := 1.0 if randf() > 0.5 else -1.0
	lateral_speed += kick_dir * 3.4
	forward_speed *= 0.84
	impact_yaw_vel = clampf(impact_yaw_vel + kick_dir * 0.85, -1.35, 1.35)
	visual_heave_vel -= 0.55
	cam_jolt += Vector3(kick_dir * 0.12, 0.10, 0.16)
	cam_trauma = minf(1.0, cam_trauma + 0.36)
	_play_sfx(SFX_IMPACT, -3.5)
	if health <= 0.0 and wrecked_timer <= 0.0:
		_trigger_wreck()


func _trigger_wreck() -> void:
	wrecked_timer = 1.45
	wreck_spin_vel = 3.2 if randf() > 0.5 else -3.2
	cam_trauma = 0.85
	_play_sfx(SFX_GLASS, -2.0)
	_play_sfx(SFX_IMPACT, -1.5)


func _play_sfx(stream: AudioStream, vol_db: float = -6.0, pitch_var: float = 0.04) -> void:
	if stream == null or sfx_pool.is_empty():
		return
	var chosen: AudioStreamPlayer = null
	for p in sfx_pool:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = sfx_pool[sfx_pool_idx]
		sfx_pool_idx = (sfx_pool_idx + 1) % sfx_pool.size()
	chosen.stream = stream
	chosen.volume_db = vol_db
	chosen.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	chosen.play()


func on_checkpoint_entered(idx: int, total_cp: int) -> void:
	if idx == (last_checkpoint + 1) % total_cp:
		last_checkpoint = idx
		last_safe_transform = Transform3D(global_transform.basis, global_position)
		if idx == 0:
			current_lap += 1
			emit_signal("lap_changed", current_lap)
			if current_lap > total_laps:
				emit_signal("race_finished")


func _reset_to_safe() -> void:
	forward_speed = 0.0
	lateral_speed = 0.0
	external_vel = Vector3.ZERO
	global_transform = last_safe_transform
	yaw_angle = last_safe_transform.basis.get_euler().y
