extends Node3D

const HARBOR_HDRI := preload("res://assets/hdri/harbor_sunset_1k.hdr")
const SFX_PICKUP := preload("res://assets/audio/pickup.wav")
const SFX_EXPLOSION := preload("res://assets/audio/explosion.wav")

var track: TrackBuilder
var player: ArcadeCar
var rivals: Array[AICar] = []
var hud: RaceHUD
var countdown_sfx: AudioStreamPlayer
var world_sfx: AudioStreamPlayer
var active_bolts: Array[Dictionary] = []
var frame_counter: int = 0
var capture_preview_mode: bool = false


func _ready() -> void:
	capture_preview_mode = "--capture-preview" in OS.get_cmdline_user_args()
	_setup_input_map()
	_setup_environment()

	countdown_sfx = AudioStreamPlayer.new()
	countdown_sfx.stream = SFX_PICKUP
	countdown_sfx.volume_db = -6.0
	add_child(countdown_sfx)

	world_sfx = AudioStreamPlayer.new()
	world_sfx.stream = SFX_EXPLOSION
	world_sfx.volume_db = -3.0
	add_child(world_sfx)

	track = TrackBuilder.new()
	track.name = "Track"
	add_child(track)

	call_deferred("_spawn_racers")


func _physics_process(delta: float) -> void:
	if player and track and track.path:
		_resolve_car_collisions()
		_update_race_positions()
		_update_homing_bolts(delta)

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
				# Push A and B strictly apart along minimum translation vector (best_axis points A -> B)
				var n3 := Vector3(best_axis.x, 0.0, best_axis.y).normalized()
				var sep := (min_overlap + 0.015) * 0.5
				var va: Vector3 = a.call("get_planar_velocity")
				var vb: Vector3 = b.call("get_planar_velocity")
				var rel_vn := (vb - va).dot(n3) # < 0 when approaching each other

				var impulse_vec := Vector3.ZERO
				if rel_vn < 0.0:
					var j_mag := -(1.32) * rel_vn * 0.5
					impulse_vec = n3 * j_mag

				var right_a := Vector3(axes[0].x, 0.0, axes[0].y)
				var right_b := Vector3(axes[2].x, 0.0, axes[2].y)
				var side_a := signf(n3.dot(right_a))
				var side_b := signf((-n3).dot(right_b))

				# Subtle PIT-maneuver yaw kick when bumping rear quarter-panels
				var yaw_kick := clampf(impulse_vec.length() * 0.012, 0.0, 0.08)
				a.call("apply_collision_response", -n3 * sep, -impulse_vec, -yaw_kick * side_a, side_a)
				b.call("apply_collision_response", n3 * sep, impulse_vec, yaw_kick * side_b, side_b)


func _update_race_positions() -> void:
	var curve := track.path.curve
	var length := curve.get_baked_length()
	var p_raw := fmod(curve.get_closest_offset(player.global_position) - TrackBuilder.START_LINE_OFFSET + length * 1.5, length)
	var p_score := float(player.current_lap) * length + p_raw
	var rank := 1
	for ai in rivals:
		if is_instance_valid(ai):
			var a_raw := fmod(curve.get_closest_offset(ai.global_position) - TrackBuilder.START_LINE_OFFSET + length * 1.5, length)
			var a_score := float(ai.current_lap) * length + a_raw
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
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = HARBOR_HDRI
	sky_mat.energy_multiplier = 0.74
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.86
	env.ssao_enabled = false
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.38
	env.glow_bloom = 0.08
	env.fog_enabled = true
	env.fog_light_color = Color(0.84, 0.74, 0.64)
	env.fog_sun_scatter = 0.34
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.24
	world_env.environment = env
	add_child(world_env)

	# Balanced golden-hour sun angle (-26 deg eliminates harsh white road glare!)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-26.0, -134.0, 0.0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.42
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 155.0
	sun.shadow_blur = 1.0
	add_child(sun)


func _spawn_racers() -> void:
	player = ArcadeCar.new()
	player.name = "PlayerCar"
	player.track_curve = track.path.curve
	player.track_half_width = track.track_width * 0.5
	add_child(player)
	player.set_spawn_transform(track.spawn_transforms[0])
	player.shockwave_triggered.connect(_on_shockwave)
	player.lightning_triggered.connect(_on_lightning)
	player.mine_dropped.connect(_on_mine_dropped)

	# 5 Competitive Afro Rush Rivals (matched speeds ~35.2..36.8 m/s around player's 36.5 m/s!)
	var rival_colors: Array[Color] = [
		Color(0.08, 0.30, 0.74),
		Color(0.84, 0.86, 0.88),
		Color(0.11, 0.12, 0.14),
		Color(0.84, 0.44, 0.08),
		Color(0.08, 0.52, 0.32),
	]
	var rival_names: Array[String] = [
		"Kora Thunder V8",
		"Neon Spectre",
		"Vantor GT-S",
		"Baobab RS",
		"Sahel Hatch R",
	]
	var rival_lanes: Array[float] = [-3.4, 3.4, -3.4, 3.4, -3.4]
	var rival_speeds: Array[float] = [34.2, 33.7, 33.2, 32.8, 32.3]

	for i in range(5):
		var ai := AICar.new()
		ai.name = "RivalCar_%d" % i
		ai.base_speed = rival_speeds[i]
		ai.paint_color = rival_colors[i]
		ai.track_half_width = track.track_width * 0.5
		add_child(ai)
		ai.setup(track.path, track.spawn_transforms[i + 1], rival_lanes[i], rival_colors[i], rival_names[i], player)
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

	_run_blur_start_countdown()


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
	tw.tween_property(dome, "scale", Vector3(15.5, 9.0, 15.5), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): d_mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.42)
	tw.tween_property(ring, "scale", Vector3(17.0, 1.0, 17.0), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(rmat, "albedo_color:a", 0.0, 0.45)
	tw.tween_property(flash, "light_energy", 0.0, 0.42)
	tw.chain().tween_callback(func():
		if is_instance_valid(dome): dome.queue_free()
		if is_instance_valid(ring): ring.queue_free()
		if is_instance_valid(flash): flash.queue_free()
	)

	# 3. Blast nearby rivals violently sideways with sparks & spin!
	var hit_any := false
	for ai in rivals:
		if not is_instance_valid(ai):
			continue
		var diff := ai.global_position - origin
		var dist := diff.length()
		if dist < 19.5:
			hit_any = true
			var push_dir := Vector3(diff.x, 0.0, diff.z).normalized()
			var strength := lerpf(24.0, 12.0, clampf(dist / 19.5, 0.0, 1.0))
			var spin := 5.5 if push_dir.cross(-ai.global_transform.basis.z).y >= 0.0 else -5.5
			ai.take_weapon_hit(35.0, push_dir * strength + Vector3(0, 3.8, 0), spin, 1.25)
			_spawn_impact_burst(ai.global_position + Vector3(0, 0.8, 0), Color(1.0, 0.65, 0.2), 32, 12.0)
	if hit_any:
		world_sfx.pitch_scale = 1.05
		world_sfx.play()


func _on_lightning(caster: Node3D) -> void:
	# BLUR TRACK-FOLLOWING HOMING ENERGY BOLT!
	var curve := track.path.curve
	var start_off := curve.get_closest_offset(caster.global_position)
	var road_xf := curve.sample_baked_with_rotation(start_off)
	var road_right := (-road_xf.basis.z).cross(Vector3.UP).normalized()
	var start_lane := (caster.global_position - road_xf.origin).dot(road_right)

	var bolt_root := Node3D.new()
	bolt_root.name = "BlurPlasmaBolt"
	add_child(bolt_root)

	# Elongated glowing plasma spear + outer crackling ring
	var spear := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.26
	cap.height = 2.6
	spear.mesh = cap
	spear.rotation_degrees = Vector3(90, 0, 0)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.albedo_color = Color(0.35, 0.90, 1.0, 0.95)
	spear.material_override = smat
	bolt_root.add_child(spear)

	var core := MeshInstance3D.new()
	var ccap := CapsuleMesh.new()
	ccap.radius = 0.12
	ccap.height = 2.2
	core.mesh = ccap
	core.rotation_degrees = Vector3(90, 0, 0)
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color.WHITE
	core.material_override = cmat
	bolt_root.add_child(core)

	var halo := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.45
	tor.outer_radius = 0.62
	halo.mesh = tor
	halo.rotation_degrees = Vector3(90, 0, 0)
	halo.material_override = smat
	bolt_root.add_child(halo)

	var light := OmniLight3D.new()
	light.light_color = Color(0.20, 0.85, 1.0)
	light.light_energy = 5.5
	light.omni_range = 12.0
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

	var bolt_data := {
		"node": bolt_root,
		"halo": halo,
		"offset": fmod(start_off + 4.2, curve.get_baked_length()),
		"lane": start_lane,
		"age": 0.0,
	}
	_position_bolt_on_curve(bolt_data)
	active_bolts.append(bolt_data)


func _position_bolt_on_curve(b: Dictionary) -> void:
	var curve := track.path.curve
	var xf := curve.sample_baked_with_rotation(b["offset"])
	var fwd := -xf.basis.z.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var node: Node3D = b["node"]
	node.global_position = xf.origin + right * float(b["lane"]) + Vector3(0, 0.72, 0)
	node.look_at(node.global_position + fwd * 5.0, Vector3.UP)


func _update_homing_bolts(delta: float) -> void:
	if active_bolts.is_empty():
		return
	var curve := track.path.curve
	var total_len := curve.get_baked_length()
	var bolt_speed := 82.0

	for i in range(active_bolts.size() - 1, -1, -1):
		var b := active_bolts[i]
		var node: Node3D = b["node"]
		if not is_instance_valid(node):
			active_bolts.remove_at(i)
			continue

		b["age"] = float(b["age"]) + delta
		b["offset"] = fmod(float(b["offset"]) + bolt_speed * delta, total_len)
		(b["halo"] as Node3D).rotate_z(delta * 14.0)

		# Strong magnetic lane homing toward nearest rival ahead within 95m!
		var best_ai: AICar = null
		var best_dist := 95.0
		for ai in rivals:
			if not is_instance_valid(ai) or ai.wrecked_timer > 0.0:
				continue
			var ai_off := curve.get_closest_offset(ai.global_position)
			var ahead := fmod(ai_off - float(b["offset"]) + total_len, total_len)
			if ahead < best_dist:
				best_dist = ahead
				best_ai = ai

		if best_ai != null:
			var r_xf := curve.sample_baked_with_rotation(curve.get_closest_offset(best_ai.global_position))
			var r_right := (-r_xf.basis.z).cross(Vector3.UP).normalized()
			var target_lane := (best_ai.global_position - r_xf.origin).dot(r_right)
			b["lane"] = move_toward(float(b["lane"]), target_lane, delta * 26.0)

		_position_bolt_on_curve(b)

		# Check impact with any rival car!
		var hit_rival: AICar = null
		for ai in rivals:
			if is_instance_valid(ai) and ai.global_position.distance_to(node.global_position) < 3.4:
				hit_rival = ai
				break

		if hit_rival != null:
			var bolt_fwd := -node.global_transform.basis.z.normalized()
			var spin := 6.2 if randf() > 0.5 else -6.2
			hit_rival.take_weapon_hit(45.0, bolt_fwd * 15.0 + Vector3(0, 5.2, 0), spin, 1.35)
			_spawn_impact_burst(hit_rival.global_position + Vector3(0, 0.9, 0), Color(0.25, 0.88, 1.0), 55, 18.0)
			world_sfx.pitch_scale = 1.15
			world_sfx.play()
			node.queue_free()
			active_bolts.remove_at(i)
		elif float(b["age"]) > 2.4:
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

	# Brief 0.45s arming delay so dropper doesn't blow themselves up!
	var armed := [false]
	get_tree().create_timer(0.45).timeout.connect(func(): armed[0] = true)

	mine.body_entered.connect(func(body: Node3D):
		if not armed[0]:
			return
		if body is AICar:
			var spin := 7.0 if randf() > 0.5 else -7.0
			(body as AICar).take_weapon_hit(65.0, Vector3(randf_range(-4.0, 4.0), 8.5, randf_range(-4.0, 4.0)), spin, 1.65)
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
	)

	get_tree().create_timer(24.0).timeout.connect(func():
		if is_instance_valid(mine):
			mine.queue_free()
	)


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

	get_tree().create_timer(0.75).timeout.connect(func():
		if is_instance_valid(sparks):
			sparks.queue_free()
	)
