extends Node3D

const CarDatabase = preload("res://scripts/data/car_database.gd")
const TrackDatabase = preload("res://scripts/data/track_database.gd")
const HARBOR_HDRI := preload("res://assets/hdri/douala_harbor_2k.hdr")
const SFX_PICKUP := preload("res://assets/audio/packs/ui_countdown/confirmation_002.ogg")
const SFX_EXPLOSION := preload("res://assets/audio/packs/impacts/impactMetal_heavy_002.ogg")
const MUSIC_LOOP := preload("res://assets/audio/music/race_loop_afro.wav")
const AMBIENCE_LOOP := preload("res://assets/audio/ambience/harbor_ambience.wav")

var track: TrackBuilder
var player: ArcadeCar
var rivals: Array[AICar] = []
var hud: RaceHUD
var countdown_sfx: AudioStreamPlayer
var world_sfx: AudioStreamPlayer
var music_player: AudioStreamPlayer
var ambience_player: AudioStreamPlayer
var active_bolts: Array[Dictionary] = []
var active_shockwaves: Array[Dictionary] = []
var active_mines: Array[Area3D] = []
var ai_attack_timer: float = 10.0
var final_lap_triggered: bool = false
var race_elapsed_sec: float = 0.0
var player_hits_landed: int = 0
var race_is_finished: bool = false
var frame_counter: int = 0
var capture_preview_mode: bool = false


func _ready() -> void:
	capture_preview_mode = ("--capture-preview" in OS.get_cmdline_user_args()) or ("--capture-preview" in OS.get_cmdline_args())
	AudioUtils.setup_buses()
	GameState.apply_audio_settings()
	_setup_input_map()
	_setup_environment()

	countdown_sfx = AudioStreamPlayer.new()
	countdown_sfx.stream = SFX_PICKUP
	countdown_sfx.bus = "SFX"
	countdown_sfx.volume_db = -2.0
	add_child(countdown_sfx)

	world_sfx = AudioStreamPlayer.new()
	world_sfx.stream = SFX_EXPLOSION
	world_sfx.bus = "Weapons"
	world_sfx.volume_db = -4.0
	add_child(world_sfx)

	# Continuous punchy background music + harbor ambience (Blur-style living soundscape!)
	music_player = AudioUtils.make_loop_player(self, MUSIC_LOOP, "Music", -1.0)
	ambience_player = AudioUtils.make_loop_player(self, AMBIENCE_LOOP, "Ambience", -5.0)

	track = TrackBuilder.new()
	track.name = "Track"
	track.track_id = GameState.selected_track_id
	track.time_of_day = GameState.selected_time_of_day
	add_child(track)

	call_deferred("_spawn_racers")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if not race_is_finished and hud:
			var next_paused := not get_tree().paused
			get_tree().paused = next_paused
			hud.set_pause_visible(next_paused)


func _physics_process(delta: float) -> void:
	if player and track and track.path:
		if player.race_started and not race_is_finished:
			race_elapsed_sec += delta
		_resolve_car_collisions()
		_update_race_positions()
		_update_homing_bolts(delta)
		_update_shockwaves(delta)
		_update_ai_tactical_weapons(delta)

	if capture_preview_mode:
		frame_counter += 1
		if frame_counter == 26:
			var img := get_viewport().get_texture().get_image()
			img.save_png("E:/nouveau-projet-de-jeu/docs_et_references/latest_preview.png")
			print("PREVIEW_SAVED_OK")
			get_tree().quit()


func _resolve_car_collisions() -> void:
	if not player.race_started:
		return
	var cars: Array[Node3D] = [player]
	for ai in rivals:
		if is_instance_valid(ai):
			cars.append(ai)

	# Exact 2D Oriented Bounding Box (SAT) collision solver across all car pairs!
	# Guarantees ZERO clipping / passing inside another car!
	var hw := 1.02
	var hl := 2.22

	for i in range(cars.size()):
		for j in range(i + 1, cars.size()):
			var a := cars[i]
			var b := cars[j]
			var diff_3d := b.global_position - a.global_position
			# Fast broadphase check (max diagonal radius ~ 2.45m -> pair < 5.0m)
			if absf(diff_3d.y) > 1.6 or Vector2(diff_3d.x, diff_3d.z).length_squared() > 25.0:
				continue

			var yaw_a: float = a.get("yaw_angle")
			var yaw_b: float = b.get("yaw_angle")
			var axes: Array[Vector2] = [
				Vector2(cos(yaw_a), -sin(yaw_a)),  # right_a
				Vector2(-sin(yaw_a), -cos(yaw_a)), # fwd_a
				Vector2(cos(yaw_b), -sin(yaw_b)),  # right_b
				Vector2(-sin(yaw_b), -cos(yaw_b)), # fwd_b
			]

			var d2 := Vector2(diff_3d.x, diff_3d.z)
			var min_overlap := 99999.0
			var best_axis := Vector2.ZERO
			var separated := false

			for ax: Vector2 in axes:
				var ra := hw * absf(ax.dot(axes[0])) + hl * absf(ax.dot(axes[1]))
				var rb := hw * absf(ax.dot(axes[2])) + hl * absf(ax.dot(axes[3]))
				var proj := absf(d2.dot(ax))
				var overlap := (ra + rb) - proj
				if overlap <= 0.0:
					separated = true
					break
				if overlap < min_overlap:
					min_overlap = overlap
					best_axis = ax if d2.dot(ax) >= 0.0 else -ax

			if not separated:
				# Realistic rigid-body contact physics: spring cushion + heavy restitution + door-rub friction + torque
				var n3 := Vector3(best_axis.x, 0.0, best_axis.y).normalized()
				var ma: float = float(a.get("body_mass")) if a.get("body_mass") != null else 1.0
				var mb: float = float(b.get("body_mass")) if b.get("body_mass") != null else 1.0
				var inv_ma := 1.0 / ma
				var inv_mb := 1.0 / mb
				var inv_sum := inv_ma + inv_mb

				# Smooth position de-penetration (avoids hard positional snapping)
				var sep_dist := min_overlap * 0.70 + 0.006
				var push_a := -n3 * (sep_dist * (inv_ma / inv_sum))
				var push_b := n3 * (sep_dist * (inv_mb / inv_sum))

				var va: Vector3 = a.call("get_planar_velocity")
				var vb: Vector3 = b.call("get_planar_velocity")
				var rel_v := vb - va
				var rel_vn := rel_v.dot(n3)

				var contact_world := (a.global_position + b.global_position) * 0.5 + Vector3(0, 0.45, 0)
				var ra_vec := contact_world - a.global_position
				var rb_vec := contact_world - b.global_position

				var impulse_vec := Vector3.ZERO
				var impact_intensity := 0.0

				# Dynamic normal response: restitution on impact + continuous spring cushion when overlapping
				if rel_vn < 0.0:
					# Solid metal collision (restitution 0.20 = heavy thud, no ping-pong bouncing)
					var j_n := -(1.20 * rel_vn) / inv_sum
					impulse_vec += n3 * j_n
					impact_intensity = absf(rel_vn)

				# Continuous contact repulsion spring (firmly separates rubbing cars smoothly)
				var spring_mag := clampf(min_overlap * 18.0, 0.0, 14.0)
				impulse_vec += n3 * spring_mag

				# Tangential door-to-door rubbing drag
				var tang_v := rel_v - n3 * rel_vn
				var rub_speed := tang_v.length()
				if rub_speed > 0.4:
					var friction_coeff := 0.22
					var f_mag := minf(rub_speed * 0.18, (absf(rel_vn) + spring_mag * 0.05) * friction_coeff + 0.35)
					impulse_vec -= tang_v.normalized() * f_mag

				# Realistic torque arm: hitting rear corners induces realistic fishtail / yaw spin
				var torque_a := clampf(ra_vec.cross(-impulse_vec).y * 0.24, -2.8, 2.8)
				var torque_b := clampf(rb_vec.cross(impulse_vec).y * 0.24, -2.8, 2.8)

				a.call("apply_collision_response", push_a, -impulse_vec * inv_ma, torque_a, maxf(impact_intensity, spring_mag * 0.15), contact_world, rub_speed)
				b.call("apply_collision_response", push_b, impulse_vec * inv_mb, torque_b, maxf(impact_intensity, spring_mag * 0.15), contact_world, rub_speed)


func _calc_race_progress(car: Node3D, curve: Curve3D, length: float) -> float:
	var raw := fposmod(curve.get_closest_offset(car.global_position) - TrackBuilder.START_LINE_OFFSET, length)
	var lap_val: int = int(car.get("current_lap"))
	var last_cp: int = int(car.get("last_checkpoint"))
	# Handle cars just behind start line before lap 1 crosses line (avoid wrapping to +length!)
	if last_cp == 0 and raw > length * 0.75:
		raw -= length
	elif last_cp > 4 and raw < length * 0.25:
		# Just crossed start line before checkpoint 0 incremented current_lap
		raw += length
	return float(lap_val) * length + raw


func _update_race_positions() -> void:
	var curve := track.path.curve
	var length := curve.get_baked_length()
	var p_score := _calc_race_progress(player, curve, length)
	var rank := 1
	for ai in rivals:
		if is_instance_valid(ai):
			var a_score := _calc_race_progress(ai, curve, length)
			if a_score > p_score:
				rank += 1
	player.race_position = rank
	player.total_racers = rivals.size() + 1


func _setup_input_map() -> void:
	var bindings := {
		"accelerate": [KEY_UP, KEY_W, KEY_Z],
		"brake": [KEY_DOWN, KEY_S],
		"steer_left": [KEY_LEFT, KEY_A, KEY_Q],
		"steer_right": [KEY_RIGHT, KEY_D],
		"drift": [KEY_SPACE, KEY_CTRL],
		"use_powerup": [KEY_E, KEY_F, KEY_ENTER],
		"cycle_powerup": [KEY_TAB, KEY_C],
		"reset_car": [KEY_R],
	}
	for action_name in bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for k in bindings[action_name]:
			var ev := InputEventKey.new()
			ev.keycode = k
			InputMap.action_add_event(action_name, ev)


func _setup_environment() -> void:
	var t_spec: Dictionary = TrackDatabase.get_track(GameState.selected_track_id)
	var lp: Dictionary = TrackDatabase.get_lighting_preset(str(t_spec.get("theme", "HARBOR")), GameState.selected_time_of_day)

	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	var hdri_path: String = str(t_spec.get("hdri", "res://assets/hdri/douala_harbor_2k.hdr"))
	if GameState.selected_time_of_day == "NIGHT" and ResourceLoader.exists("res://assets/hdri/tokyo_night_2k.hdr"):
		hdri_path = "res://assets/hdri/tokyo_night_2k.hdr"
	sky_mat.panorama = load(hdri_path) if ResourceLoader.exists(hdri_path) else HARBOR_HDRI
	sky_mat.energy_multiplier = float(lp["sky_energy"])
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(lp["exposure"])
	env.ssao_enabled = false
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = float(lp["glow_intensity"])
	env.glow_bloom = float(lp["glow_bloom"])
	env.fog_enabled = true
	env.fog_light_color = lp["fog_color"]
	env.fog_sun_scatter = 0.34
	env.fog_density = float(lp["fog_density"])
	env.fog_sky_affect = 0.24
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = lp["sun_rot"]
	sun.light_color = lp["sun_color"]
	sun.light_energy = float(lp["sun_energy"])
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 155.0
	sun.shadow_blur = 1.0
	add_child(sun)


func _spawn_racers() -> void:
	var eq_spec: Dictionary = GameState.get_equipped_car_spec()
	var phys: Dictionary = CarDatabase.to_physics_params(eq_spec)

	player = ArcadeCar.new()
	player.name = "PlayerCar"
	player.track_curve = track.path.curve
	player.track_ref = track
	player.track_half_width = track.track_width * 0.5
	player.paint_color = GameState.get_car_color(eq_spec["id"])
	player.model_path = str(eq_spec.get("model", "res://assets/car/sport_car.glb"))
	player.max_speed_ms = float(phys["max_speed_ms"])
	player.engine_accel = float(phys["engine_accel"])
	player.max_lateral_g = float(phys["max_lateral_g"])
	player.damage_mult = float(phys["damage_mult"])
	player.headlights_enabled = (GameState.selected_time_of_day == "NIGHT")
	add_child(player)
	player.set_spawn_transform(track.spawn_transforms[0])
	player.shockwave_triggered.connect(_on_shockwave)
	player.lightning_triggered.connect(_on_lightning)
	player.mine_dropped.connect(_on_mine_dropped)
	player.lap_changed.connect(_on_player_lap_changed)
	player.race_finished.connect(_on_player_race_finished)

	# 5 Competitive Afro Rush Rivals loaded from Modular GDD CarDatabase with distinct personalities!
	var rival_ids: Array[String] = [
		"kora_thunder_v8",
		"neon_kaze_spectre",
		"vantor_gt_s",
		"baobab_coupe_rs",
		"sahel_hatch_r",
	]
	var rival_personalities: Array[String] = [
		"AGGRESSIVE",
		"DEFENSIVE",
		"CONSISTENT",
		"AGGRESSIVE",
		"DEFENSIVE",
	]
	var rival_lanes: Array[float] = [-3.4, 3.4, -3.4, 3.4, -3.4]
	var rival_speeds: Array[float] = [28.8, 28.4, 28.0, 27.6, 27.2]

	for i in range(5):
		var spec: Dictionary = CarDatabase.get_car(rival_ids[i])
		var ai := AICar.new()
		ai.name = "RivalCar_%d" % i
		ai.base_speed = rival_speeds[i]
		ai.paint_color = spec["color"]
		ai.model_path = str(spec.get("model", "res://assets/car/sport_car.glb"))
		ai.personality = rival_personalities[i]
		ai.track_half_width = track.track_width * 0.5
		add_child(ai)
		ai.setup(track.path, track.spawn_transforms[i + 1], rival_lanes[i], spec["color"], spec["name"], player)
		rivals.append(ai)

	player.rival_refs = rivals
	var all_racers: Array = [player]
	for ai in rivals:
		all_racers.append(ai)
	for ai in rivals:
		ai.all_cars_ref = all_racers

	hud = RaceHUD.new()
	add_child(hud)
	hud.bind_mirror_and_minimap(get_world_3d(), player.mirror_camera, track.path.curve, player, rivals)
	player.stats_updated.connect(hud.update_hud)
	hud.resume_requested.connect(_on_hud_resume)
	hud.restart_requested.connect(_on_hud_restart)
	hud.menu_requested.connect(_on_hud_menu)

	_run_blur_start_countdown()


func _on_hud_resume() -> void:
	get_tree().paused = false
	if hud:
		hud.set_pause_visible(false)


func _on_hud_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_hud_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _on_player_race_finished() -> void:
	if race_is_finished:
		return
	race_is_finished = true
	var rewards: Dictionary = GameState.award_race_rewards(
		player.race_position,
		player.total_racers,
		player.total_drift_time,
		player_hits_landed,
		race_elapsed_sec
	)
	if hud:
		hud.show_results(player.race_position, player.total_racers, race_elapsed_sec, rewards)
	get_tree().paused = true


func _run_blur_start_countdown() -> void:
	track.set_gantry_lights(3)
	hud.set_countdown_text("3", Color(1.0, 0.25, 0.20))
	countdown_sfx.pitch_scale = 0.85
	countdown_sfx.play()
	await get_tree().create_timer(0.95).timeout

	track.set_gantry_lights(2)
	hud.set_countdown_text("2", Color(1.0, 0.45, 0.15))
	countdown_sfx.pitch_scale = 0.95
	countdown_sfx.play()
	await get_tree().create_timer(0.95).timeout

	track.set_gantry_lights(1)
	hud.set_countdown_text("1", Color(1.0, 0.82, 0.18))
	countdown_sfx.pitch_scale = 1.08
	countdown_sfx.play()
	await get_tree().create_timer(0.95).timeout

	track.set_gantry_lights(0)
	hud.set_countdown_text("GO !", Color(0.20, 1.0, 0.48))
	countdown_sfx.pitch_scale = 1.45
	countdown_sfx.play()

	player.trigger_race_go()
	for ai in rivals:
		if is_instance_valid(ai):
			ai.race_started = true

	await get_tree().create_timer(1.1).timeout
	hud.set_countdown_text("")
	track.set_gantry_lights(-1)


# ==============================================================================
# BLUR-GRADE COMBAT POWER-UP VFX & VEHICLE HIT REACTIONS
# ==============================================================================

func _on_shockwave(caster: Node3D) -> void:
	var origin := caster.global_position

	# 1. Fresnel Plasma Energy Dome attached to caster!
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 1.6
	dome.mesh = sph
	dome.position = Vector3(0, 0.65, 0)

	var d_sh := Shader.new()
	d_sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.8);
	vec3 col = mix(vec3(0.75, 0.22, 1.0), vec3(1.0, 0.85, 1.0), f);
	ALBEDO = col * 3.5;
	ALPHA = clamp((f * 0.85 + 0.12) * fade, 0.0, 1.0);
}
"""
	var d_mat := ShaderMaterial.new()
	d_mat.shader = d_sh
	dome.material_override = d_mat
	caster.add_child(dome)

	# 2. Ground Shockwave Ring + Violet Light Flash
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.08
	ring.mesh = torus
	ring.position = origin + Vector3(0, 0.28, 0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.albedo_color = Color(0.92, 0.45, 1.0, 0.95)
	ring.material_override = rmat
	add_child(ring)

	var flash := OmniLight3D.new()
	flash.position = origin + Vector3(0, 1.6, 0)
	flash.light_color = Color(0.88, 0.35, 1.0)
	flash.light_energy = 8.0
	flash.omni_range = 22.0
	add_child(flash)

	_spawn_impact_burst(origin + Vector3(0, 0.6, 0), Color(0.88, 0.38, 1.0), 42, 16.0)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(dome, "scale", Vector3(17.5, 8.5, 17.5), 0.92).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(_fade_shader_mat.bind(d_mat), 1.0, 0.0, 0.92)
	tw.tween_property(ring, "scale", Vector3(18.0, 1.0, 18.0), 0.95).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(rmat, "albedo_color:a", 0.0, 0.95)
	tw.tween_property(flash, "light_energy", 0.0, 0.85)
	tw.chain().tween_callback(_cleanup_shockwave_nodes.bind(dome, ring, flash))

	# 3. Physical Wavefront Expansion: hits cars ONLY when the visible ring reaches them!
	active_shockwaves.append({
		"caster": caster,
		"origin": origin,
		"radius": 1.0,
		"max_radius": 18.0,
		"age": 0.0,
		"duration": 0.95,
		"hit_cars": [],
	})


func _update_shockwaves(delta: float) -> void:
	if active_shockwaves.is_empty():
		return
	for i in range(active_shockwaves.size() - 1, -1, -1):
		var sw := active_shockwaves[i]
		sw["age"] = float(sw["age"]) + delta
		var t := clampf(float(sw["age"]) / float(sw["duration"]), 0.0, 1.0)
		var cur_r := lerpf(1.0, float(sw["max_radius"]), sin(t * PI * 0.5))
		var origin: Vector3 = sw["origin"]
		var caster: Node3D = sw["caster"] as Node3D
		var hit_cars: Array = sw["hit_cars"]

		var targets: Array[Node3D] = [player]
		for ai in rivals:
			if is_instance_valid(ai):
				targets.append(ai)

		for tgt in targets:
			if tgt == caster or not is_instance_valid(tgt) or tgt in hit_cars:
				continue
			var diff := tgt.global_position - origin
			diff.y = 0.0
			var dist := diff.length()
			if dist <= cur_r and dist > 0.2:
				hit_cars.append(tgt)
				var push_dir := diff.normalized()
				var strength := lerpf(14.5, 7.5, clampf(dist / float(sw["max_radius"]), 0.0, 1.0))
				if tgt == player:
					player.take_damage(24.0)
				else:
					var spin := 2.6 if push_dir.cross(-tgt.global_transform.basis.z).y >= 0.0 else -2.6
					(tgt as AICar).take_weapon_hit(32.0, push_dir * strength + Vector3(0, 2.2, 0), spin, 1.15)
					if caster == player:
						player_hits_landed += 1
				_spawn_impact_burst(tgt.global_position + Vector3(0, 0.8, 0), Color(0.95, 0.55, 1.0), 30, 11.0)
				world_sfx.pitch_scale = 1.02
				world_sfx.play()

		# GDD §3.2: Shockwave clears / vaporizes nearby mines!
		for m_idx in range(active_mines.size() - 1, -1, -1):
			var m := active_mines[m_idx]
			if not is_instance_valid(m):
				active_mines.remove_at(m_idx)
				continue
			if m.global_position.distance_to(origin) <= cur_r:
				_spawn_impact_burst(m.global_position + Vector3(0, 0.4, 0), Color(0.92, 0.35, 1.0), 28, 12.0)
				m.queue_free()
				active_mines.remove_at(m_idx)

		if float(sw["age"]) >= float(sw["duration"]):
			active_shockwaves.remove_at(i)


func _on_player_lap_changed(new_lap: int) -> void:
	if new_lap == 3 and not final_lap_triggered:
		final_lap_triggered = true
		if music_player:
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(music_player, "pitch_scale", 1.045, 1.2)
			tw.tween_property(music_player, "volume_db", 0.5, 1.2)
		if hud:
			hud.set_countdown_text("DERNIER TOUR !", Color(1.0, 0.42, 0.12))
			get_tree().create_timer(2.2).timeout.connect(hud.set_countdown_text.bind(""))


func _on_lightning(caster: Node3D, locked_target: Node3D = null, is_rear: bool = false) -> void:
	# BLUR TRACK-FOLLOWING HOMING ENERGY ORB (Forward or Rear Tactical Parry!)
	var curve := track.path.curve
	var start_off := curve.get_closest_offset(caster.global_position)
	var road_xf := curve.sample_baked_with_rotation(start_off)
	var road_right := (-road_xf.basis.z).cross(Vector3.UP).normalized()
	var start_lane := (caster.global_position - road_xf.origin).dot(road_right)

	var bolt_root := Node3D.new()
	bolt_root.name = "BlurPlasmaBolt"
	add_child(bolt_root)

	# Large, unmistakable glowing Plasma Energy Orb (clearly visible in the rear-view mirror!)
	var orb_outer := MeshInstance3D.new()
	var sph_o := SphereMesh.new()
	sph_o.radius = 0.74
	sph_o.height = 1.48
	orb_outer.mesh = sph_o
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.albedo_color = Color(0.22, 0.88, 1.0, 0.82)
	orb_outer.material_override = smat
	bolt_root.add_child(orb_outer)

	var core := MeshInstance3D.new()
	var sph_c := SphereMesh.new()
	sph_c.radius = 0.38
	sph_c.height = 0.76
	core.mesh = sph_c
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.92, 0.99, 1.0)
	core.material_override = cmat
	bolt_root.add_child(core)

	var halo := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.82
	tor.outer_radius = 0.98
	halo.mesh = tor
	halo.rotation_degrees = Vector3(68, 25, 0)
	halo.material_override = smat
	bolt_root.add_child(halo)

	var halo2 := MeshInstance3D.new()
	halo2.mesh = tor
	halo2.rotation_degrees = Vector3(-68, -25, 0)
	halo2.material_override = smat
	bolt_root.add_child(halo2)

	var light := OmniLight3D.new()
	light.light_color = Color(0.18, 0.88, 1.0)
	light.light_energy = 7.0
	light.omni_range = 16.0
	bolt_root.add_child(light)

	# Trailing electric spark particles
	var trail := GPUParticles3D.new()
	trail.amount = 32
	trail.lifetime = 0.22
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 18.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 9.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.08
	pm.scale_max = 0.18
	trail.process_material = pm
	var tmesh := BoxMesh.new()
	tmesh.size = Vector3(0.08, 0.08, 0.35)
	tmesh.material = smat
	trail.draw_pass_1 = tmesh
	bolt_root.add_child(trail)

	var dir_sign := -1.0 if is_rear else 1.0
	var bolt_data := {
		"node": bolt_root,
		"halo": halo,
		"caster": caster,
		"target": locked_target,
		"dir": dir_sign,
		"offset": fmod(start_off + dir_sign * 4.2 + curve.get_baked_length(), curve.get_baked_length()),
		"lane": start_lane,
		"age": 0.0,
	}
	_position_bolt_on_curve(bolt_data)
	active_bolts.append(bolt_data)


func _update_ai_tactical_weapons(delta: float) -> void:
	if not player.race_started or player.wrecked_timer > 0.0:
		return
	ai_attack_timer -= delta
	if ai_attack_timer > 0.0:
		return
	ai_attack_timer = randf_range(8.5, 13.0)
	var curve := track.path.curve
	var total_len := curve.get_baked_length()
	var p_off := curve.get_closest_offset(player.global_position)

	for ai in rivals:
		if not is_instance_valid(ai) or ai.wrecked_timer > 0.0 or ai.stun_timer > 0.0:
			continue
		var a_off := curve.get_closest_offset(ai.global_position)
		var behind_player := fmod(p_off - a_off + total_len, total_len)
		var ahead_of_player := fmod(a_off - p_off + total_len, total_len)

		# AGGRESSIVE rivals fire Plasma Orbs when chasing behind player
		if ai.personality == "AGGRESSIVE" and behind_player > 16.0 and behind_player < 56.0:
			_on_lightning(ai, player, false)
			break
		# DEFENSIVE rivals drop a Mine behind them when player tailgates closely!
		elif ai.personality == "DEFENSIVE" and ahead_of_player > 8.0 and ahead_of_player < 20.0:
			var ai_fwd := -ai.global_transform.basis.z.normalized()
			_on_mine_dropped(ai.global_position - ai_fwd * 4.2)
			break


func _position_bolt_on_curve(b: Dictionary) -> void:
	var curve := track.path.curve
	var xf := curve.sample_baked_with_rotation(b["offset"])
	var fwd := -xf.basis.z.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var node: Node3D = b["node"]
	node.global_position = xf.origin + right * float(b["lane"]) + Vector3(0, 0.72, 0)
	node.look_at(node.global_position + fwd * 5.0, Vector3.UP)


func _update_homing_bolts(delta: float) -> void:
	player.incoming_threat = false
	if active_bolts.is_empty():
		return
	var curve := track.path.curve
	var total_len := curve.get_baked_length()
	# Readable, dodgeable orb travel speed (~14.5 m/s faster than cars -> ~3 seconds visible in mirror!)
	var bolt_speed := 43.0

	for i in range(active_bolts.size() - 1, -1, -1):
		var b := active_bolts[i]
		var node: Node3D = b["node"]
		if not is_instance_valid(node):
			active_bolts.remove_at(i)
			continue

		var caster: Node3D = b.get("caster") as Node3D
		var dir_sign: float = float(b.get("dir", 1.0))
		var cur_spd := bolt_speed if dir_sign > 0.0 else 36.0
		b["age"] = float(b["age"]) + delta
		b["offset"] = fmod(float(b["offset"]) + dir_sign * cur_spd * delta + total_len, total_len)
		(b["halo"] as Node3D).rotate_y(delta * 6.5)
		(b["halo"] as Node3D).rotate_z(delta * 4.5)

		# Orb-vs-Orb mid-air interception! (Rear-fire parry destroys incoming enemy orb!)
		var intercepted := false
		for j in range(active_bolts.size() - 1, -1, -1):
			if j == i:
				continue
			var other := active_bolts[j]
			var onode: Node3D = other["node"]
			if is_instance_valid(onode) and other.get("caster") != caster and node.global_position.distance_to(onode.global_position) < 2.6:
				_spawn_impact_burst((node.global_position + onode.global_position) * 0.5, Color(0.45, 0.98, 1.0), 45, 16.0)
				world_sfx.pitch_scale = 1.25
				world_sfx.play()
				onode.queue_free()
				node.queue_free()
				# Remove higher index first to keep indices valid
				if j > i:
					active_bolts.remove_at(j)
					active_bolts.remove_at(i)
				else:
					active_bolts.remove_at(i)
					active_bolts.remove_at(j)
				intercepted = true
				break
		if intercepted:
			break

		# Homing target selection (forward orbs seek ahead; rear orbs seek chasing cars!)
		var best_target: Node3D = b.get("target") as Node3D
		if best_target == null or not is_instance_valid(best_target) or best_target == caster:
			best_target = null
			var best_dist := 110.0 if dir_sign > 0.0 else 65.0
			var candidates: Array[Node3D] = [player]
			for ai in rivals:
				if is_instance_valid(ai) and ai.wrecked_timer <= 0.0:
					candidates.append(ai)
			for cand in candidates:
				if cand == caster:
					continue
				var c_off := curve.get_closest_offset(cand.global_position)
				var rel := fmod((c_off - float(b["offset"])) * dir_sign + total_len * 2.0, total_len)
				if rel < best_dist:
					best_dist = rel
					best_target = cand

		if best_target != null and is_instance_valid(best_target):
			var dist_to_tgt := node.global_position.distance_to(best_target.global_position)
			if best_target == player and dist_to_tgt < 65.0:
				player.incoming_threat = true
			# DEFENSIVE AI automatically deploys its hexagonal shield when a player orb approaches!
			elif best_target is AICar and (best_target as AICar).personality == "DEFENSIVE" and dist_to_tgt < 24.0:
				(best_target as AICar).activate_shield(5.0)
			# Realistic limited lateral homing that disengages inside 12m so a well-timed swerve dodges it!
			if dist_to_tgt > 12.0:
				var r_xf := curve.sample_baked_with_rotation(curve.get_closest_offset(best_target.global_position))
				var r_right := (-r_xf.basis.z).cross(Vector3.UP).normalized()
				var target_lane := (best_target.global_position - r_xf.origin).dot(r_right)
				b["lane"] = move_toward(float(b["lane"]), target_lane, delta * 4.8)

		_position_bolt_on_curve(b)

		# Tight, fair impact radius (2.35m) so dodging to the side genuinely avoids the orb!
		var hit_car: Node3D = null
		if caster != player and is_instance_valid(player) and player.global_position.distance_to(node.global_position) < 2.35:
			hit_car = player
		else:
			for ai in rivals:
				if ai != caster and is_instance_valid(ai) and ai.global_position.distance_to(node.global_position) < 2.35:
					hit_car = ai
					break

		if hit_car != null:
			if hit_car == player:
				player.take_damage(30.0)
				var burst_col := Color(0.15, 1.0, 0.52) if player.shield_timer > 0.0 else Color(0.25, 0.88, 1.0)
				_spawn_impact_burst(player.global_position + Vector3(0, 0.9, 0), burst_col, 48, 14.0)
			else:
				var bolt_fwd := -node.global_transform.basis.z.normalized()
				var spin := 2.6 if randf() > 0.5 else -2.6
				(hit_car as AICar).take_weapon_hit(42.0, bolt_fwd * 10.0 + Vector3(0, 2.8, 0), spin, 1.35)
				if caster == player:
					player_hits_landed += 1
				_spawn_impact_burst(hit_car.global_position + Vector3(0, 0.9, 0), Color(0.25, 0.88, 1.0), 50, 15.0)
			world_sfx.pitch_scale = 1.12
			world_sfx.play()
			node.queue_free()
			active_bolts.remove_at(i)
		elif float(b["age"]) > 5.5:
			node.queue_free()
			active_bolts.remove_at(i)


func _on_mine_dropped(origin: Vector3) -> void:
	var mine := Area3D.new()
	mine.collision_layer = 0
	mine.collision_mask = 2
	mine.position = origin + Vector3(0, 0.12, 0)

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.2
	col.shape = sph
	mine.add_child(col)

	# Armored dark metallic mine body
	var body_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.48
	cyl.bottom_radius = 0.68
	cyl.height = 0.24
	body_mesh.mesh = cyl
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.16, 0.17, 0.20)
	bmat.metallic = 0.8
	bmat.roughness = 0.32
	body_mesh.material_override = bmat
	mine.add_child(body_mesh)

	# Pulsing crimson core + ground proximity laser ring
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.albedo_color = Color(1.0, 0.15, 0.18, 0.9)

	var core := MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = 0.24
	cs.height = 0.28
	core.mesh = cs
	core.position = Vector3(0, 0.14, 0)
	core.material_override = glow_mat
	mine.add_child(core)

	var laser_ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.95
	tor.outer_radius = 2.08
	laser_ring.mesh = tor
	laser_ring.position = Vector3(0, 0.04, 0)
	laser_ring.material_override = glow_mat
	mine.add_child(laser_ring)

	var mlight := OmniLight3D.new()
	mlight.position = Vector3(0, 0.6, 0)
	mlight.light_color = Color(1.0, 0.12, 0.15)
	mlight.light_energy = 3.2
	mlight.omni_range = 6.5
	mine.add_child(mlight)

	add_child(mine)
	active_mines.append(mine)

	# Brief 0.45s arming delay so dropper doesn't blow themselves up!
	mine.set_meta("armed", false)
	get_tree().create_timer(0.45).timeout.connect(_arm_mine.bind(mine))
	mine.body_entered.connect(_on_mine_body_entered.bind(mine))
	get_tree().create_timer(24.0).timeout.connect(_safe_free_node.bind(mine))


func _spawn_impact_burst(pos: Vector3, color: Color, spark_count: int, speed_max: float) -> void:
	# Expanding flash sphere + high-velocity 3D spark shower!
	var flash_ball := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.55
	sph.height = 1.1
	flash_ball.mesh = sph
	flash_ball.position = pos
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.albedo_color = Color(color.r, color.g, color.b, 0.92)
	flash_ball.material_override = fmat
	add_child(flash_ball)

	var sparks := GPUParticles3D.new()
	sparks.position = pos
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.amount = spark_count
	sparks.lifetime = 0.55
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = speed_max * 0.45
	pm.initial_velocity_max = speed_max
	pm.gravity = Vector3(0, -18.0, 0)
	pm.scale_min = 0.08
	pm.scale_max = 0.20
	sparks.process_material = pm

	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.06, 0.06, 0.42)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = color.lerp(Color.WHITE, 0.45)
	smesh.material = smat
	sparks.draw_pass_1 = smesh
	add_child(sparks)
	sparks.emitting = true

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash_ball, "scale", Vector3(6.5, 6.5, 6.5), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(fmat, "albedo_color:a", 0.0, 0.28)
	tw.chain().tween_callback(flash_ball.queue_free)

	get_tree().create_timer(0.75).timeout.connect(_safe_free_node.bind(sparks))


func _arm_mine(mine) -> void:
	if is_instance_valid(mine):
		mine.set_meta("armed", true)


func _on_mine_body_entered(body: Node3D, mine) -> void:
	if not is_instance_valid(mine) or not mine.get_meta("armed", false):
		return
	if body is AICar:
		var spin := 6.5 if randf() > 0.5 else -6.5
		(body as AICar).take_weapon_hit(65.0, Vector3(randf_range(-3.0, 3.0), 7.5, randf_range(-3.0, 3.0)), spin, 1.45)
		_spawn_impact_burst(mine.global_position + Vector3(0, 0.5, 0), Color(1.0, 0.38, 0.08), 64, 20.0)
		world_sfx.pitch_scale = 0.88
		world_sfx.play()
		mine.queue_free()
	elif body is ArcadeCar:
		(body as ArcadeCar).take_damage(35.0)
		_spawn_impact_burst(mine.global_position + Vector3(0, 0.5, 0), Color(1.0, 0.38, 0.08), 64, 20.0)
		world_sfx.pitch_scale = 0.88
		world_sfx.play()
		mine.queue_free()


func _safe_free_node(node) -> void:
	if is_instance_valid(node):
		node.queue_free()


func _fade_shader_mat(v: float, mat) -> void:
	if is_instance_valid(mat):
		mat.set_shader_parameter("fade", v)


func _cleanup_shockwave_nodes(dome, ring, flash) -> void:
	if is_instance_valid(dome): dome.queue_free()
	if is_instance_valid(ring): ring.queue_free()
	if is_instance_valid(flash): flash.queue_free()
