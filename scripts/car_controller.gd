extends CharacterBody3D
class_name ArcadeCar

signal stats_updated(speed_kmh: float, slots: Array[String], active_slot: int, is_drifting: bool, lap: int, health: float, nitro_gauge: float, race_pos: int, total_racers: int, wrong_way: bool)
signal shockwave_triggered(car_node: Node3D)
signal lightning_triggered(car_node: Node3D)
signal mine_dropped(origin: Vector3)

# Tuned Kinematic Blur Arcade-Sim Parameters (Weighty, Controllable & Competitive!)
@export var engine_accel: float = 13.5       # Weighty 0-100 km/h in ~4.6s
@export var brake_decel: float = 34.0
@export var coast_drag: float = 4.2
@export var max_speed_ms: float = 33.5       # ~170 km/h street pace, ~212 km/h on Nitro
@export var reverse_max_ms: float = 13.0
@export var wheelbase: float = 2.72
@export var max_steer_deg_low: float = 26.0
@export var max_steer_deg_high: float = 9.0
@export var max_lateral_g: float = 15.2

const CAR_HALF_WIDTH := 1.02
const CAR_HALF_LENGTH := 2.22
const BUMPER_CORNERS := [
	Vector3(-1.00, 0.45, -2.18),
	Vector3(1.00, 0.45, -2.18),
	Vector3(-1.00, 0.45, 2.18),
	Vector3(1.00, 0.45, 2.18),
]

var track_curve: Curve3D
var track_half_width: float = 10.5
var rival_refs: Array = []
var race_started: bool = false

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
var scrape_sfx: AudioStreamPlayer
var sfx_player: AudioStreamPlayer

const SFX_ENGINE = preload("res://assets/audio/engine.wav")
const SFX_SCRAPE = preload("res://assets/audio/scrape.wav")
const SFX_PICKUP = preload("res://assets/audio/pickup.wav")
const SFX_NITRO = preload("res://assets/audio/nitro.wav")
const SFX_IMPACT = preload("res://assets/audio/impact.wav")
const SFX_SHOCKWAVE = preload("res://assets/audio/shockwave.wav")
const SFX_ZAP = preload("res://assets/audio/zap.wav")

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

var powerup_slots: Array[String] = ["SHOCKWAVE", "LIGHTNING", "NITRO"]
var active_slot: int = 0
var nitro_timer: float = 0.0
var shield_timer: float = 0.0
var health: float = 100.0
var nitro_gauge: float = 55.0

var current_lap: int = 1
var last_checkpoint: int = 0
var race_position: int = 6
var total_racers: int = 6
var last_safe_transform: Transform3D
var cam_look_pos: Vector3 = Vector3.ZERO
var prev_fire_down: bool = false
var prev_boost_down: bool = false
var prev_cycle_down: bool = false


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

	var built := CarMeshFactory.build_car_visuals(Color(0.30, 0.04, 0.08), true)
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
	add_child(visuals)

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

	engine_sfx = AudioStreamPlayer.new()
	var eng_stream := SFX_ENGINE.duplicate() as AudioStreamWAV
	if eng_stream:
		eng_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		engine_sfx.stream = eng_stream
	else:
		engine_sfx.stream = SFX_ENGINE
	engine_sfx.volume_db = -12.0
	add_child(engine_sfx)
	engine_sfx.play()

	scrape_sfx = AudioStreamPlayer.new()
	var scr_stream := SFX_SCRAPE.duplicate() as AudioStreamWAV
	if scr_stream:
		scr_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		scrape_sfx.stream = scr_stream
	else:
		scrape_sfx.stream = SFX_SCRAPE
	scrape_sfx.volume_db = -80.0
	add_child(scrape_sfx)
	scrape_sfx.play()

	sfx_player = AudioStreamPlayer.new()
	sfx_player.volume_db = -4.0
	add_child(sfx_player)

	last_safe_transform = global_transform
	_update_bumper_hud()


func set_spawn_transform(xf: Transform3D) -> void:
	global_transform = xf
	last_safe_transform = xf
	yaw_angle = xf.basis.get_euler().y
	cam_yaw = yaw_angle
	cam_look_pos = xf.origin - xf.basis.z * 6.0 + Vector3(0, 0.85, 0)
	if camera:
		camera.global_position = xf.origin + xf.basis.z * 5.2 + Vector3(0, 1.68, 0)
		camera.look_at(cam_look_pos, Vector3.UP)


func trigger_race_go() -> void:
	race_started = true
	if launch_rev > 0.35:
		nitro_timer = 1.15
		forward_speed = 9.0
		_play_sfx(SFX_NITRO)


func get_planar_velocity() -> Vector3:
	var fwd := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle))
	var right := Vector3(cos(yaw_angle), 0.0, -sin(yaw_angle))
	return fwd * forward_speed + right * lateral_speed + external_vel


func apply_collision_response(push_offset: Vector3, delta_vel: Vector3, yaw_kick: float, spark_side: float) -> void:
	global_position += push_offset
	var fwd := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle))
	var right := Vector3(cos(yaw_angle), 0.0, -sin(yaw_angle))
	forward_speed += delta_vel.dot(fwd)
	lateral_speed += delta_vel.dot(right)
	yaw_angle += yaw_kick

	if impact_cooldown <= 0.0 and delta_vel.length() > 2.2:
		impact_cooldown = 0.22
		cam_jolt += Vector3(randf_range(-0.08, 0.08), 0.06, 0.08)
		visual_heave_vel -= 1.2
		_play_sfx(SFX_IMPACT)
		if wall_sparks:
			wall_sparks.position = Vector3(spark_side * 0.96, 0.45, 0.0)
			wall_sparks.emitting = true


func _read_simultaneous_inputs() -> Dictionary:
	# Poll BOTH physical scan codes (position on keyboard) AND logical keycodes + arrow keys!
	# Works identically on AZERTY (ZQSD), QWERTY (WASD), and Arrow keys with zero conflicts!
	var gas := (
		Input.is_key_pressed(KEY_UP)
		or Input.is_physical_key_pressed(KEY_W)
		or Input.is_key_pressed(KEY_Z)
		or Input.is_key_pressed(KEY_W)
	)
	var brk := (
		Input.is_key_pressed(KEY_DOWN)
		or Input.is_physical_key_pressed(KEY_S)
		or Input.is_key_pressed(KEY_S)
	)
	var left := (
		Input.is_key_pressed(KEY_LEFT)
		or Input.is_physical_key_pressed(KEY_A)
		or Input.is_key_pressed(KEY_Q)
		or Input.is_key_pressed(KEY_A)
	)
	var right := (
		Input.is_key_pressed(KEY_RIGHT)
		or Input.is_physical_key_pressed(KEY_D)
		or Input.is_key_pressed(KEY_D)
	)

	var drift_key := Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_CTRL) or (gas and brk and (left != right))
	var fire_down := Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_F) or Input.is_key_pressed(KEY_ENTER) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var boost_down := Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_ALT)
	var cycle_down := Input.is_key_pressed(KEY_TAB) or Input.is_key_pressed(KEY_C) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)

	var fire_just := fire_down and not prev_fire_down
	var boost_just := boost_down and not prev_boost_down
	var cycle_just := cycle_down and not prev_cycle_down
	prev_fire_down = fire_down
	prev_boost_down = boost_down
	prev_cycle_down = cycle_down

	return {
		"gas": 1.0 if gas else 0.0,
		"brake": 1.0 if brk else 0.0,
		"steer": (1.0 if left else 0.0) - (1.0 if right else 0.0),
		"drift": drift_key,
		"fire_just": fire_just,
		"boost_just": boost_just,
		"cycle_just": cycle_just,
	}


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("reset_car"):
		_reset_to_safe()

	if impact_cooldown > 0.0:
		impact_cooldown = maxf(0.0, impact_cooldown - delta)
	cam_jolt = cam_jolt.lerp(Vector3.ZERO, minf(1.0, delta * 12.0))
	external_vel = external_vel.move_toward(Vector3.ZERO, delta * 18.0)

	var inp := _read_simultaneous_inputs()
	var gas: float = inp["gas"]
	var brk: float = inp["brake"]
	var steer_raw: float = inp["steer"]

	if inp["cycle_just"]:
		active_slot = (active_slot + 1) % 3
		_update_bumper_hud()

	var fwd_vec := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle)).normalized()
	var right_vec := Vector3(cos(yaw_angle), 0.0, -sin(yaw_angle)).normalized()

	if not race_started:
		forward_speed = 0.0
		lateral_speed = 0.0
		global_transform = last_safe_transform
		launch_rev = lerpf(launch_rev, gas, delta * 6.0)
		if engine_sfx:
			engine_sfx.pitch_scale = 0.75 + launch_rev * 0.90
		_update_cameras_and_hud(delta, fwd_vec, Vector3.UP, 0.0, false)
		return

	# Power-up & Boost triggers
	if inp["fire_just"]:
		if powerup_slots[active_slot] != "":
			_activate_powerup()
		elif nitro_gauge >= 25.0 and nitro_timer <= 0.0:
			nitro_gauge -= 25.0
			nitro_timer = 2.0
			cam_jolt += Vector3(0, 0.06, 0.22)
			_play_sfx(SFX_NITRO)

	if inp["boost_just"] and nitro_gauge >= 22.0 and nitro_timer <= 0.0:
		nitro_gauge -= 22.0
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
		damage_smoke.emitting = health < 45.0

	var abs_speed := sqrt(forward_speed * forward_speed + lateral_speed * lateral_speed)
	var speed_ratio := clampf(abs_speed / max_speed_ms, 0.0, 1.0)

	# 1. CRISP, ZERO-LAG KEYBOARD STEERING (Immediate response, smooth counter-steer!)
	if absf(steer_raw) > 0.01:
		var rate := 11.5 if (steer_raw * steer_filtered < 0.0) else 6.8
		steer_filtered = move_toward(steer_filtered, steer_raw, delta * rate)
	else:
		steer_filtered = move_toward(steer_filtered, 0.0, delta * 11.0)

	# Gentle precision curve (responds immediately without sluggish delay!)
	var steer_shaped := signf(steer_filtered) * pow(absf(steer_filtered), 1.15)

	var was_drifting := is_drifting
	is_drifting = bool(inp["drift"]) and forward_speed > 9.5 and (absf(steer_filtered) > 0.12 or absf(lateral_speed) > 2.0)

	if is_drifting:
		drift_duration += delta
		nitro_gauge = minf(100.0, nitro_gauge + delta * 22.0)
	else:
		if was_drifting and drift_duration >= 0.8:
			nitro_timer = maxf(nitro_timer, 0.85)
		drift_duration = 0.0

	if drift_particles:
		drift_particles.emitting = is_drifting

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

	# 2. LONGITUDINAL ACCELERATION, BRAKING & NATURAL DRAG
	var cur_max := max_speed_ms + slipstream_bonus + (9.5 if nitro_timer > 0.0 else 0.0)
	if nitro_timer > 0.0:
		forward_speed = move_toward(forward_speed, cur_max, engine_accel * 1.55 * delta)
	elif gas > 0.0 and (not brk > 0.0 or is_drifting):
		if forward_speed < 0.0:
			forward_speed = move_toward(forward_speed, 0.0, brake_decel * delta)
		else:
			var accel_curve := lerpf(1.22, 0.68, clampf(forward_speed / cur_max, 0.0, 1.0))
			if is_drifting:
				accel_curve *= 0.92
			forward_speed = move_toward(forward_speed, cur_max, engine_accel * accel_curve * delta)
	elif brk > 0.0:
		if forward_speed > 0.5:
			forward_speed = move_toward(forward_speed, 0.0, brake_decel * delta)
		else:
			forward_speed = move_toward(forward_speed, -reverse_max_ms, engine_accel * 0.72 * delta)
	else:
		forward_speed = move_toward(forward_speed, 0.0, coast_drag * delta)

	# 3. TRUE ACKERMANN BICYCLE GEOMETRY + LATERAL TIRE G-LIMIT + ROTATIONAL INERTIA
	var max_wheel_rad := deg_to_rad(lerpf(max_steer_deg_low, max_steer_deg_high, speed_ratio))
	var front_wheel_angle := steer_shaped * max_wheel_rad

	# Geometric Ackermann yaw rate: omega = (v / wheelbase) * tan(delta)
	var ackermann_yaw := (forward_speed / wheelbase) * tan(front_wheel_angle)

	# Cap yaw rate by physical tire lateral G-force envelope (v * omega <= max_lateral_g) so high speed is never abrupt!
	var lat_g_cap := (max_lateral_g * 1.28) if is_drifting else max_lateral_g
	if absf(forward_speed) > 3.0:
		var max_grip_yaw := lat_g_cap / absf(forward_speed)
		ackermann_yaw = clampf(ackermann_yaw, -max_grip_yaw, max_grip_yaw)

	# Fast, crisp rotational response (eliminates sluggish steering feel!)
	yaw_rate_current = lerpf(yaw_rate_current, ackermann_yaw, minf(1.0, delta * 16.0))
	yaw_angle += yaw_rate_current * delta

	# Natural tire slip angle: subtle 2-3 deg rubber flex in hard corners, deeper controlled slide in Drift!
	if is_drifting:
		lateral_speed += -steer_shaped * absf(forward_speed) * 0.72 * delta
		lateral_speed = clampf(lateral_speed, -12.0, 12.0)
		lateral_speed = move_toward(lateral_speed, 0.0, 6.8 * delta)
	else:
		var natural_slip := -yaw_rate_current * clampf(absf(forward_speed) * 0.045, 0.0, 1.4)
		lateral_speed = lerpf(lateral_speed, natural_slip, minf(1.0, delta * 12.0))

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
					_play_sfx(SFX_IMPACT)
					cam_jolt += -wall_outward * clampf(out_speed * 0.035, 0.05, 0.25) + Vector3(0, 0.07, 0)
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

		# Re-clamp center as absolute guarantee against ever leaving track
		var center_lat := (global_position - road_xf.origin).dot(road_right)
		var center_max := track_half_width - CAR_HALF_WIDTH
		if absf(center_lat) > center_max:
			global_position -= road_right * signf(center_lat) * (absf(center_lat) - center_max)

		global_transform.basis = Basis.from_euler(Vector3(road_pitch, yaw_angle, 0.0))

	# Spring-damper visual suspension heave, roll & pitch on CarVisuals
	visual_heave_vel += (-visual_heave * 45.0 - visual_heave_vel * 8.5) * delta
	visual_heave = clampf(visual_heave + visual_heave_vel * delta, -0.06, 0.06)

	var target_roll := -steer_filtered * 0.045 * speed_ratio + wall_lean
	visual_roll = lerpf(visual_roll, target_roll, delta * 10.0)
	var target_pitch := -0.025 if nitro_timer > 0.0 else (0.024 if brk > 0.0 and forward_speed > 2.0 else (-0.012 if gas > 0.0 else 0.0))
	visual_pitch = lerpf(visual_pitch, target_pitch, delta * 8.0)
	var slip_vis_yaw := clampf(-lateral_speed * 0.028, -0.32, 0.32) if is_drifting else 0.0

	if visuals:
		visuals.position = Vector3(0.0, visual_heave, 0.0)
		visuals.rotation = Vector3(visual_pitch, slip_vis_yaw, visual_roll)

	if wall_sparks:
		if is_scraping and abs_speed > 4.0:
			wall_sparks.position = Vector3(signf(deepest_corner_local.x) * 0.98, 0.42, deepest_corner_local.z * 0.6)
			wall_sparks.emitting = true
		elif impact_cooldown <= 0.05:
			wall_sparks.emitting = false

	if scrape_sfx:
		if is_scraping and abs_speed > 3.5:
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

	if engine_sfx:
		var gear_span := 7.2
		var gear_spd := fmod(absf(forward_speed), gear_span) / gear_span
		var gear_idx := mini(5, int(absf(forward_speed) / gear_span))
		var rpm := clampf(0.32 + gear_spd * 0.62 + float(gear_idx) * 0.07, 0.32, 1.38)
		if nitro_timer > 0.0:
			rpm += 0.20
		engine_sfx.pitch_scale = lerpf(engine_sfx.pitch_scale, 0.72 + rpm * 1.25, delta * 10.0)

	_update_cameras_and_hud(delta, fwd_vec, global_transform.basis.y, speed_ratio, wrong_way)


func _update_cameras_and_hud(delta: float, fwd_vec: Vector3, up_vec: Vector3, speed_ratio: float, wrong_way: bool) -> void:
	# Blur-style springy camera yaw lag: reveals car's side profile when drifting through corners!
	var yaw_lag_speed := 3.6 if is_drifting else 6.8
	cam_yaw = lerp_angle(cam_yaw, yaw_angle, minf(1.0, delta * yaw_lag_speed))
	var cam_fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw)).normalized()

	var boost_vib := Vector3(randf_range(-0.02, 0.02), randf_range(-0.016, 0.016), 0.0) if nitro_timer > 0.0 else Vector3.ZERO
	var cam_dist := 5.45 if nitro_timer <= 0.0 else 4.95
	var desired_cam := global_position - cam_fwd * cam_dist + Vector3(0.0, 1.88, 0.0) + cam_jolt + boost_vib
	camera.global_position = camera.global_position.lerp(desired_cam, minf(1.0, delta * 18.0))

	var desired_look := global_position + fwd_vec * 6.5 + Vector3(0.0, 0.86, 0.0) + cam_jolt * 0.4
	cam_look_pos = cam_look_pos.lerp(desired_look, minf(1.0, delta * 22.0))
	camera.look_at(cam_look_pos, Vector3.UP)

	cam_roll = lerpf(cam_roll, -steer_filtered * deg_to_rad(1.5) * speed_ratio, delta * 6.5)
	camera.rotation.z = cam_roll

	var target_fov := 74.0 if nitro_timer > 0.0 else lerpf(60.0, 67.5, speed_ratio)
	camera.fov = lerpf(camera.fov, target_fov, delta * 6.0)

	if mirror_camera and mirror_camera.get_parent() != self:
		mirror_camera.global_position = global_position + up_vec * 1.48 - fwd_vec * 2.15
		mirror_camera.look_at(global_position - fwd_vec * 30.0 + Vector3(0, 1.35, 0), Vector3.UP)

	var speed_kmh := get_planar_velocity().length() * 5.05 if race_started else 0.0
	emit_signal("stats_updated", speed_kmh, powerup_slots, active_slot, is_drifting, current_lap, health, nitro_gauge, race_position, total_racers, wrong_way)


func collect_powerup(p_type: String) -> bool:
	for i in range(3):
		if powerup_slots[i] == "":
			powerup_slots[i] = p_type
			_play_sfx(SFX_PICKUP)
			_update_bumper_hud()
			return true
	return false


func _activate_powerup() -> void:
	var p_type := powerup_slots[active_slot]
	powerup_slots[active_slot] = ""
	var forward_dir := -global_transform.basis.z.normalized()

	match p_type:
		"NITRO":
			nitro_timer = 3.0
			cam_jolt += Vector3(0, 0.08, 0.30)
			_play_sfx(SFX_NITRO)
		"SHIELD":
			shield_timer = 6.0
			_play_sfx(SFX_PICKUP)
		"SHOCKWAVE":
			cam_jolt += Vector3(0, 0.14, 0.18)
			emit_signal("shockwave_triggered", self)
			_play_sfx(SFX_SHOCKWAVE)
		"LIGHTNING":
			cam_jolt += Vector3(0, 0.05, 0.12)
			emit_signal("lightning_triggered", self)
			_play_sfx(SFX_ZAP)
		"MINE":
			emit_signal("mine_dropped", global_position - forward_dir * 3.8)
			_play_sfx(SFX_PICKUP)

	for i in range(3):
		if powerup_slots[i] != "":
			active_slot = i
			break
	_update_bumper_hud()


func _update_bumper_hud() -> void:
	if bumper_mats.size() < 3:
		return
	var order := [active_slot, (active_slot + 1) % 3, (active_slot + 2) % 3]
	for vis_idx in range(3):
		var slot_idx: int = order[vis_idx]
		var item := powerup_slots[slot_idx]
		var sm := bumper_mats[vis_idx] as ShaderMaterial
		if sm == null:
			continue
		if item == "":
			sm.set_shader_parameter("glow_color", Color(0.75, 0.82, 0.95, 0.26))
			sm.set_shader_parameter("glyph_id", 0)
		else:
			var c := _powerup_color(item)
			c.a = 0.95 if vis_idx == 0 else 0.72
			sm.set_shader_parameter("glow_color", c)
			sm.set_shader_parameter("glyph_id", _powerup_glyph_id(item))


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
		"NITRO": return Color(1.0, 0.55, 0.15)
		"SHIELD": return Color(0.2, 0.95, 0.55)
		"SHOCKWAVE": return Color(0.82, 0.38, 1.0)
		"LIGHTNING": return Color(0.25, 0.85, 1.0)
		"MINE": return Color(1.0, 0.22, 0.3)
	return Color.WHITE


func take_damage(amount: float) -> void:
	if shield_timer > 0.0:
		shield_timer = 0.0
		_play_sfx(SFX_SHOCKWAVE)
		return
	health = maxf(0.0, health - amount)
	cam_jolt += Vector3(randf_range(-0.18, 0.18), 0.16, 0.2)
	_play_sfx(SFX_IMPACT)
	if health <= 0.0:
		health = 100.0
		_reset_to_safe()


func _play_sfx(stream: AudioStream) -> void:
	if sfx_player and stream:
		sfx_player.stream = stream
		sfx_player.play()


func on_checkpoint_entered(idx: int, total_cp: int) -> void:
	if idx == (last_checkpoint + 1) % total_cp:
		last_checkpoint = idx
		last_safe_transform = Transform3D(global_transform.basis, global_position)
		if idx == 0:
			current_lap += 1


func _reset_to_safe() -> void:
	forward_speed = 0.0
	lateral_speed = 0.0
	external_vel = Vector3.ZERO
	global_transform = last_safe_transform
	yaw_angle = last_safe_transform.basis.get_euler().y
