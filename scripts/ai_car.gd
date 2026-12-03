extends CharacterBody3D
class_name AICar

@export var base_speed: float = 35.8
@export var lane_offset: float = 0.0
@export var paint_color: Color = Color(0.12, 0.35, 0.85)
@export var model_path: String = "res://assets/car/sport_car.glb"
@export var driver_name: String = "Rival"

const CAR_HALF_WIDTH := 1.02
const CAR_HALF_LENGTH := 2.22

var track_path: Path3D
var track_half_width: float = 10.5
var player_ref: Node3D
var all_cars_ref: Array = []
var race_started: bool = false
var start_transform: Transform3D

var visuals: Node3D
var wheel_pivots: Dictionary = {}
var steer_pivots: Dictionary = {}
var brake_mats: Array[StandardMaterial3D] = []
var wall_sparks: GPUParticles3D
var damage_smoke: GPUParticles3D
var shield_mesh: MeshInstance3D
var tag_label: Label3D
var engine_sfx_3d: AudioStreamPlayer3D
var personality: String = "CONSISTENT" # "AGGRESSIVE", "DEFENSIVE", "CONSISTENT"
var shield_timer: float = 0.0
var shield_cooldown: float = 0.0

const SFX_ENGINE = preload("res://assets/audio/packs/vehicles/real_engine_loop.wav")

var yaw_angle: float = 0.0
var road_pitch: float = 0.0
var visual_roll: float = 0.0
var forward_speed: float = 0.0
var knockback_vel: Vector3 = Vector3.ZERO
var vertical_pop_y: float = 0.0
var vertical_pop_vel: float = 0.0
var spin_vel_yaw: float = 0.0
var impact_yaw_vel: float = 0.0
var body_mass: float = 1.05
var dynamic_lane: float = 0.0

var health: float = 100.0
var stun_timer: float = 0.0
var smoke_timer: float = 0.0
var wrecked_timer: float = 0.0
var spark_flash_timer: float = 0.0
var current_lap: int = 1
var last_checkpoint: int = 0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(CAR_HALF_WIDTH * 2.0, 1.10, CAR_HALF_LENGTH * 2.0)
	col.shape = box
	col.position = Vector3(0.0, 0.78, 0.0)
	add_child(col)

	var built := CarMeshFactory.build_car_visuals(paint_color, false, model_path)
	visuals = built["root"]
	wheel_pivots = built["wheel_pivots"]
	steer_pivots = built["steer_pivots"]
	brake_mats = built["brake_mats"]
	wall_sparks = built["wall_sparks"]
	damage_smoke = built["damage_smoke"]
	shield_mesh = built["shield"]
	add_child(visuals)

	tag_label = Label3D.new()
	tag_label.position = Vector3(0.0, 1.82, 0.0)
	tag_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag_label.pixel_size = 0.0042
	tag_label.font_size = 42
	tag_label.outline_size = 10
	tag_label.modulate = Color(0.92, 0.96, 1.0, 0.92)
	tag_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.9)
	add_child(tag_label)
	_refresh_tag()

	engine_sfx_3d = AudioUtils.make_3d_loop_player(self, SFX_ENGINE, "Engine", -14.0, 48.0)


func setup(path_node: Path3D, start_xf: Transform3D, lane: float, color: Color, d_name: String, p_ref: Node3D) -> void:
	track_path = path_node
	lane_offset = lane
	dynamic_lane = lane
	paint_color = color
	driver_name = d_name
	player_ref = p_ref
	start_transform = start_xf
	global_transform = start_xf
	yaw_angle = start_xf.basis.get_euler().y
	_refresh_tag()


func get_planar_velocity() -> Vector3:
	var fwd := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle))
	return fwd * forward_speed + Vector3(knockback_vel.x, 0.0, knockback_vel.z)


func get_yaw_rate() -> float:
	return spin_vel_yaw + impact_yaw_vel


func apply_collision_response(push_offset: Vector3, delta_vel: Vector3, yaw_vel_kick: float, intensity: float, contact_world: Vector3, _rub_speed: float) -> void:
	global_position += Vector3(push_offset.x, 0.0, push_offset.z)
	var fwd := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle))
	var right := Vector3(cos(yaw_angle), 0.0, -sin(yaw_angle))
	forward_speed += delta_vel.dot(fwd) * 0.78
	var lat_push := delta_vel.dot(right)
	knockback_vel += right * lat_push * 0.85
	dynamic_lane = clampf(dynamic_lane + lat_push * 0.18 + push_offset.dot(right) * 0.65, -track_half_width + 1.8, track_half_width - 1.8)
	impact_yaw_vel = clampf(impact_yaw_vel + yaw_vel_kick * 0.65, -2.8, 2.8)
	visual_roll = clampf(visual_roll - lat_push * 0.015, -0.15, 0.15)
	if wall_sparks and intensity > 0.8:
		var local_c := global_transform.affine_inverse() * contact_world
		wall_sparks.position = Vector3(clampf(local_c.x, -1.0, 1.0), 0.45, clampf(local_c.z, -2.1, 2.1))
		wall_sparks.emitting = true
		spark_flash_timer = 0.22
	if intensity > 4.5:
		health = maxf(0.0, health - intensity * 0.60)
		_refresh_tag()


func _refresh_tag() -> void:
	if tag_label == null:
		return
	if wrecked_timer > 0.0:
		tag_label.text = "%s\n[ DÉTRUIT ! ]" % driver_name
		tag_label.modulate = Color(1.0, 0.3, 0.25, 0.95)
		return
	var bars := int(ceil((health / 100.0) * 5.0))
	var bar_str := ""
	for i in range(5):
		bar_str += "■" if i < bars else "□"
	tag_label.text = "%s\n%s" % [driver_name, bar_str]
	tag_label.modulate = Color(0.35, 1.0, 0.55, 0.92) if health > 40.0 else Color(1.0, 0.55, 0.2, 0.95)


func _physics_process(delta: float) -> void:
	if track_path == null:
		return

	if tag_label and is_instance_valid(player_ref):
		tag_label.visible = global_position.distance_to(player_ref.global_position) < 45.0

	if not race_started:
		forward_speed = 0.0
		knockback_vel = Vector3.ZERO
		global_transform = start_transform
		return

	if smoke_timer > 0.0:
		smoke_timer = maxf(0.0, smoke_timer - delta)
	if spark_flash_timer > 0.0:
		spark_flash_timer = maxf(0.0, spark_flash_timer - delta)
	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
	if shield_cooldown > 0.0:
		shield_cooldown = maxf(0.0, shield_cooldown - delta)
	if shield_mesh:
		shield_mesh.visible = shield_timer > 0.0
	if damage_smoke:
		damage_smoke.emitting = health < 50.0 or smoke_timer > 0.0 or wrecked_timer > 0.0

	knockback_vel = knockback_vel.lerp(Vector3.ZERO, minf(1.0, delta * 3.8))
	impact_yaw_vel = lerpf(impact_yaw_vel, 0.0, minf(1.0, delta * 4.2))
	yaw_angle += impact_yaw_vel * delta

	# Airborne pop physics when hit by Mine / Bolt!
	if vertical_pop_y > 0.0 or vertical_pop_vel != 0.0:
		vertical_pop_vel -= 22.0 * delta
		vertical_pop_y += vertical_pop_vel * delta
		if vertical_pop_y <= 0.0:
			vertical_pop_y = 0.0
			vertical_pop_vel = 0.0

	var curve := track_path.curve
	var total_len := curve.get_baked_length()
	var closest := curve.get_closest_offset(global_position)
	var cur_xf := curve.sample_baked_with_rotation(closest)
	var ahead_xf := curve.sample_baked_with_rotation(fmod(closest + 2.5, total_len))
	var r_fwd := -cur_xf.basis.z.normalized()
	var r_right := r_fwd.cross(Vector3.UP).normalized()

	# Wrecked state
	if wrecked_timer > 0.0:
		wrecked_timer -= delta
		forward_speed = move_toward(forward_speed, 0.0, 22.0 * delta)
		yaw_angle += spin_vel_yaw * delta
		spin_vel_yaw = move_toward(spin_vel_yaw, 0.0, 5.0 * delta)
		var mv := get_planar_velocity()
		global_position += Vector3(mv.x, 0.0, mv.z) * delta
		_clamp_to_road(cur_xf, ahead_xf, r_fwd, r_right, delta)
		if wrecked_timer <= 0.0:
			health = 100.0
			stun_timer = 0.0
			spin_vel_yaw = 0.0
			forward_speed = 14.0
			yaw_angle = atan2(-r_fwd.x, -r_fwd.z)
			global_position = cur_xf.origin + r_right * lane_offset + Vector3(0, 0.02, 0)
			_refresh_tag()
		return

	# Stunned / fishtailing state after weapon hit
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
		forward_speed = move_toward(forward_speed, base_speed * 0.45, 18.0 * delta)
		yaw_angle += spin_vel_yaw * delta
		spin_vel_yaw = move_toward(spin_vel_yaw, 0.0, 6.5 * delta)
		var mv := get_planar_velocity()
		global_position += Vector3(mv.x, 0.0, mv.z) * delta
		_clamp_to_road(cur_xf, ahead_xf, r_fwd, r_right, delta)
		return

	# Smart Overtaking / Obstacle Avoidance so AI steers around cars ahead instead of ramming blindly!
	var desired_lane := lane_offset
	var fwd_vec := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle))
	for other in all_cars_ref:
		if other == self or not is_instance_valid(other):
			continue
		var diff: Vector3 = (other as Node3D).global_position - global_position
		var ahead_d := diff.dot(r_fwd)
		if ahead_d > 0.5 and ahead_d < 15.0:
			var other_lane := ((other as Node3D).global_position - cur_xf.origin).dot(r_right)
			if absf(other_lane - dynamic_lane) < 2.5:
				# Shift smoothly to opposite side to overtake cleanly!
				desired_lane = -4.2 if other_lane >= 0.0 else 4.2
				break
	# Keep AI cleanly in Left or Right lane inside any Split-Route fork!
	var parent_track := track_path.get_parent() if track_path else null
	if parent_track and parent_track.has_method("get_split_island_half_width"):
		var ihw: float = float(parent_track.call("get_split_island_half_width", closest))
		if ihw > 0.2:
			var safe_fork := ihw + CAR_HALF_WIDTH + 1.4
			desired_lane = safe_fork if lane_offset >= 0.0 else -safe_fork
	dynamic_lane = move_toward(dynamic_lane, desired_lane, delta * 4.5)

	# Competitive Pack Rubber-Banding
	var pace_mult := 1.0
	if is_instance_valid(player_ref) and "current_lap" in player_ref:
		var p_off := fposmod(curve.get_closest_offset(player_ref.global_position) - TrackBuilder.START_LINE_OFFSET, total_len)
		var a_off := fposmod(closest - TrackBuilder.START_LINE_OFFSET, total_len)
		var p_prog := float(player_ref.get("current_lap")) * total_len + p_off
		var a_prog := float(current_lap) * total_len + a_off
		var lead := a_prog - p_prog
		if lead > 55.0:
			pace_mult = 0.78
		elif lead > 28.0:
			pace_mult = 0.90
		elif lead < -24.0:
			pace_mult = 1.10

	var lookahead_dist := fmod(closest + 20.0, total_len)
	var target_xf := curve.sample_baked_with_rotation(lookahead_dist)
	var t_fwd := -target_xf.basis.z.normalized()
	var t_right := t_fwd.cross(Vector3.UP).normalized()
	var target_pos := target_xf.origin + t_right * dynamic_lane

	var to_target := target_pos - global_position
	to_target.y = 0.0
	var dir := to_target.normalized()

	var target_yaw := atan2(-dir.x, -dir.z)
	yaw_angle = lerp_angle(yaw_angle, target_yaw, minf(1.0, delta * 4.2))

	var corner_sharpness := 1.0 - clampf(absf(r_fwd.dot(t_fwd)), 0.0, 1.0)
	var target_spd := base_speed * pace_mult * lerpf(1.0, 0.85, clampf(corner_sharpness * 3.0, 0.0, 1.0))
	forward_speed = move_toward(forward_speed, target_spd, 8.2 * delta)

	fwd_vec = Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle))
	var move_v := fwd_vec * forward_speed + Vector3(knockback_vel.x, 0.0, knockback_vel.z)
	global_position += move_v * delta

	visual_roll = lerpf(visual_roll, 0.0, delta * 6.0)
	_clamp_to_road(cur_xf, ahead_xf, r_fwd, r_right, delta)

	if engine_sfx_3d:
		var spd_ratio := clampf(forward_speed / base_speed, 0.0, 1.3)
		engine_sfx_3d.pitch_scale = lerpf(0.65, 1.35, spd_ratio)
		var target_vol := lerpf(-24.0, -4.0, clampf(forward_speed / 12.0, 0.0, 1.0))
		engine_sfx_3d.volume_db = lerpf(engine_sfx_3d.volume_db, target_vol, delta * 8.0)

	for key in wheel_pivots.keys():
		(wheel_pivots[key] as Node3D).rotate_x(-forward_speed * delta / 0.34)


func _clamp_to_road(cur_xf: Transform3D, ahead_xf: Transform3D, _r_fwd: Vector3, r_right: Vector3, delta: float) -> void:
	var lat := (global_position - cur_xf.origin).dot(r_right)
	var max_lat := track_half_width - CAR_HALF_WIDTH
	if absf(lat) >= max_lat:
		var sgn := signf(lat)
		global_position -= r_right * sgn * (absf(lat) - max_lat)
		if wall_sparks:
			wall_sparks.position = Vector3(sgn * 0.96, 0.45, 0.0)
			wall_sparks.emitting = forward_speed > 5.0
	elif spark_flash_timer <= 0.0 and wall_sparks:
		wall_sparks.emitting = false

	var slope_vec := (ahead_xf.origin - cur_xf.origin).normalized()
	road_pitch = lerpf(road_pitch, asin(clampf(slope_vec.y, -0.4, 0.4)), delta * 10.0)
	global_position.y = cur_xf.origin.y + 0.02 + vertical_pop_y
	var tilt_roll := clampf(spin_vel_yaw * 0.04 + visual_roll, -0.25, 0.25)
	global_transform.basis = Basis.from_euler(Vector3(road_pitch + vertical_pop_y * 0.08, yaw_angle, tilt_roll))


func on_checkpoint_entered(idx: int, total_cp: int) -> void:
	if idx == (last_checkpoint + 1) % total_cp:
		last_checkpoint = idx
		if idx == 0:
			current_lap += 1


func activate_shield(dur: float = 5.5) -> void:
	if shield_cooldown > 0.0 or wrecked_timer > 0.0:
		return
	shield_timer = dur
	shield_cooldown = 16.0


func take_weapon_hit(damage: float, world_impulse: Vector3, yaw_spin: float, stun_dur: float = 1.15) -> void:
	if wrecked_timer > 0.0:
		return
	if shield_timer > 0.0:
		shield_timer = 0.0
		spark_flash_timer = 0.45
		if wall_sparks:
			wall_sparks.position = Vector3(0, 0.7, 0)
			wall_sparks.emitting = true
		return
	health = maxf(0.0, health - damage)
	smoke_timer = 2.4
	stun_timer = maxf(stun_timer, stun_dur)
	spark_flash_timer = 0.65
	if wall_sparks:
		wall_sparks.position = Vector3(0, 0.6, 0)
		wall_sparks.emitting = true

	knockback_vel += Vector3(world_impulse.x, 0.0, world_impulse.z) * 0.85
	vertical_pop_vel = maxf(vertical_pop_vel, clampf(world_impulse.y * 1.15, 2.5, 9.5))
	spin_vel_yaw = yaw_spin

	if health <= 0.0:
		wrecked_timer = 1.85
		spin_vel_yaw = signf(yaw_spin) * 8.5
	_refresh_tag()
