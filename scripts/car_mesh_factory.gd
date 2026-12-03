extends RefCounted
class_name CarMeshFactory

const SPORT_CAR_GLB := "res://assets/car/sport_car.glb"
const CAR_SHADOW_TEX := preload("res://assets/textures/car_shadow.png")


static func build_car_visuals(paint_color: Color, is_player: bool = true, model_path: String = SPORT_CAR_GLB) -> Dictionary:
	var root := Node3D.new()
	root.name = "CarVisuals"

	var wheel_pivots: Dictionary = {}
	var steer_pivots: Dictionary = {}
	var brake_mats: Array[StandardMaterial3D] = []

	var chosen_path := model_path if (model_path != "" and ResourceLoader.exists(model_path)) else SPORT_CAR_GLB
	var scene: PackedScene = load(chosen_path) as PackedScene
	if scene == null and chosen_path != SPORT_CAR_GLB:
		chosen_path = SPORT_CAR_GLB
		scene = load(SPORT_CAR_GLB) as PackedScene
	if scene != null:
			var model: Node3D = scene.instantiate()
			model.name = "SportCarModel"
			if chosen_path == SPORT_CAR_GLB:
				model.rotation_degrees = Vector3(0.0, 180.0, 0.0)
				root.add_child(model)
			else:
				# Auto-normalize any new GLB vehicle to exact LUZOR racing dimensions (~4.45m long, resting at y=0.0)!
				var wrapper := Node3D.new()
				wrapper.add_child(model)
				var meshes: Array[MeshInstance3D] = []
				_collect_meshes(model, meshes)
				if not meshes.is_empty():
					var aabb := _compute_local_aabb(wrapper, meshes)
					var sz := aabb.size
					# Lay upright Z-up/Y-length exports flat onto their 4 wheels (right-side up!)
					if sz.y > sz.x * 1.15 and sz.y > sz.z * 1.15:
						model.rotation_degrees = Vector3(-90.0, 0.0, 90.0) if sz.x < sz.z else Vector3(90.0, 0.0, 0.0)
						aabb = _compute_local_aabb(wrapper, meshes)
						sz = aabb.size
					# Align longest horizontal axis along -Z (forward)
					if sz.x > sz.z * 1.15:
						model.rotation_degrees.y += 90.0
						aabb = _compute_local_aabb(wrapper, meshes)
						sz = aabb.size
					var max_len := maxf(0.1, maxf(sz.x, sz.z))
					var scale_f := 4.45 / max_len
					model.scale = Vector3.ONE * scale_f
					aabb = _compute_local_aabb(wrapper, meshes)
					var center := aabb.get_center()
					model.position = Vector3(-center.x, -aabb.position.y, -center.z)
				root.add_child(wrapper)
			_enhance_materials_and_wheels(model, paint_color, wheel_pivots, steer_pivots, brake_mats)

	# Realistic brake light glow
	var brake_omni_l := OmniLight3D.new()
	brake_omni_l.position = Vector3(-0.68, 0.72, 2.05)
	brake_omni_l.light_color = Color(1.0, 0.08, 0.04)
	brake_omni_l.light_energy = 0.0
	brake_omni_l.omni_range = 3.2
	root.add_child(brake_omni_l)

	var brake_omni_r := OmniLight3D.new()
	brake_omni_r.position = Vector3(0.68, 0.72, 2.05)
	brake_omni_r.light_color = Color(1.0, 0.08, 0.04)
	brake_omni_r.light_energy = 0.0
	brake_omni_r.omni_range = 3.2
	root.add_child(brake_omni_r)

	# Iconic Blur horizontal crimson tail-light lens flare streaks!
	var flare_shader := Shader.new()
	flare_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float h_streak = exp(-abs(p.y) * 9.0) * exp(-abs(p.x) * 2.4);
	float core = exp(-length(p * vec2(1.4, 3.8)) * 3.5);
	ALBEDO = vec3(1.0, 0.10, 0.06) * (h_streak * 1.4 + core * 2.5);
	ALPHA = clamp(h_streak * 0.72 + core * 0.85, 0.0, 1.0);
}
"""
	var flare_mat := ShaderMaterial.new()
	flare_mat.shader = flare_shader
	for fx: float in [-0.66, 0.66]:
		var fq := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.45, 0.24)
		fq.mesh = qm
		fq.position = Vector3(fx, 0.74, 2.26)
		fq.material_override = flare_mat
		fq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fq)

	# BLUR-GRADE CRYSTAL-CLEAR FRESNEL ENERGY SHIELD (100% transparent center, glowing rim only!)
	var shield := MeshInstance3D.new()
	var sh_sph := SphereMesh.new()
	sh_sph.radius = 1.42
	sh_sph.height = 2.84
	sh_sph.radial_segments = 40
	sh_sph.rings = 20
	shield.mesh = sh_sph
	shield.position = Vector3(0, 0.70, 0.0)
	shield.scale = Vector3(0.95, 0.68, 1.88) # Sleek aerodynamic ellipsoid, zero pole seams at back!
	shield.visible = false
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var sh_shader := Shader.new()
	sh_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
void fragment() {
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.4);
	float pulse = 0.75 + 0.25 * sin(TIME * 5.0 + UV.y * 12.0);
	float rings = smoothstep(0.92, 0.99, sin(UV.y * 42.0 - TIME * 4.0) * 0.5 + 0.5) * fresnel;
	vec3 col = mix(vec3(0.06, 0.95, 0.52), vec3(0.18, 0.90, 1.0), fresnel);
	ALBEDO = col * (1.8 * pulse + rings * 1.5);
	ALPHA = clamp(fresnel * 0.78 + rings * 0.35, 0.0, 0.85);
}
"""
	var sh_mat := ShaderMaterial.new()
	sh_mat.shader = sh_shader
	shield.material_override = sh_mat
	root.add_child(shield)

	# BLUR-GRADE TAPERED JET AFTERBURNER NITRO CONES (No flat white rectangles!)
	var nitro_glow := Node3D.new()
	nitro_glow.visible = false
	var nitro_shader := Shader.new()
	nitro_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
void fragment() {
	float tip = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.6);
	float flicker = 0.78 + 0.22 * sin(TIME * 65.0 + UV.y * 22.0);
	vec3 col = mix(vec3(1.0, 0.42, 0.05), vec3(0.25, 0.78, 1.0), clamp(1.0 - UV.y * 1.4, 0.0, 1.0));
	ALBEDO = col * 2.8 * flicker;
	ALPHA = clamp(tip * 0.85, 0.0, 1.0);
}
"""
	var ng_mat := ShaderMaterial.new()
	ng_mat.shader = nitro_shader
	for ex_x: float in [-0.46, 0.46]:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.015
		cm.bottom_radius = 0.14
		cm.height = 1.05
		cm.cap_top = false
		cm.cap_bottom = false
		cone.mesh = cm
		cone.rotation_degrees = Vector3(90, 0, 0)
		cone.position = Vector3(ex_x, 0.30, 2.68)
		cone.material_override = ng_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nitro_glow.add_child(cone)

	var nitro_light := OmniLight3D.new()
	nitro_light.position = Vector3(0, 0.42, 2.75)
	nitro_light.light_color = Color(1.0, 0.55, 0.18)
	nitro_light.light_energy = 4.5
	nitro_light.omni_range = 7.0
	nitro_glow.add_child(nitro_light)
	root.add_child(nitro_glow)

	# Realistic tire smoke particles (left & right rear tires)
	var drift_particles := GPUParticles3D.new()
	drift_particles.name = "DriftSmoke"
	drift_particles.position = Vector3(0, 0.12, 1.45)
	drift_particles.emitting = false
	drift_particles.amount = 56
	drift_particles.lifetime = 0.7
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(0.85, 0.05, 0.15)
	pmat.direction = Vector3(0, 0.22, 1.0)
	pmat.spread = 20.0
	pmat.initial_velocity_min = 2.0
	pmat.initial_velocity_max = 5.0
	pmat.gravity = Vector3(0, 0.7, 0)
	pmat.damping_min = 2.0
	pmat.damping_max = 4.0
	pmat.scale_min = 0.45
	pmat.scale_max = 1.25
	drift_particles.process_material = pmat
	var p_mesh := SphereMesh.new()
	p_mesh.radius = 0.30
	p_mesh.height = 0.60
	var pm_mat := StandardMaterial3D.new()
	pm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm_mat.albedo_color = Color(0.84, 0.83, 0.81, 0.24)
	p_mesh.material = pm_mat
	drift_particles.draw_pass_1 = p_mesh
	root.add_child(drift_particles)

	# Grounded soft contact shadow decal under chassis
	var shadow_quad := MeshInstance3D.new()
	var sq := PlaneMesh.new()
	sq.size = Vector2(2.35, 4.75)
	shadow_quad.mesh = sq
	shadow_quad.position = Vector3(0, 0.03, 0.05)
	var sq_mat := StandardMaterial3D.new()
	sq_mat.albedo_texture = CAR_SHADOW_TEX
	sq_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sq_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sq_mat.albedo_color = Color(0, 0, 0, 0.76)
	shadow_quad.material_override = sq_mat
	root.add_child(shadow_quad)

	# High-intensity hot metallic wall-grind sparks!
	var wall_sparks := GPUParticles3D.new()
	wall_sparks.name = "WallSparks"
	wall_sparks.emitting = false
	wall_sparks.amount = 48
	wall_sparks.lifetime = 0.32
	var sp_mat := ParticleProcessMaterial.new()
	sp_mat.direction = Vector3(0, 0.45, 1.0)
	sp_mat.spread = 32.0
	sp_mat.initial_velocity_min = 7.0
	sp_mat.initial_velocity_max = 16.0
	sp_mat.gravity = Vector3(0, -16.0, 0)
	sp_mat.scale_min = 0.05
	sp_mat.scale_max = 0.13
	wall_sparks.process_material = sp_mat
	var sp_mesh := BoxMesh.new()
	sp_mesh.size = Vector3(0.04, 0.04, 0.36)
	var sp_mmat := StandardMaterial3D.new()
	sp_mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mmat.albedo_color = Color(1.0, 0.76, 0.25)
	sp_mmat.emission_enabled = true
	sp_mmat.emission = Color(1.0, 0.62, 0.12)
	sp_mmat.emission_energy_multiplier = 4.0
	sp_mesh.material = sp_mmat
	wall_sparks.draw_pass_1 = sp_mesh
	root.add_child(wall_sparks)

	# Engine/Hit dark damage smoke (active when hit or low HP)
	var dmg_smoke := GPUParticles3D.new()
	dmg_smoke.name = "DamageSmoke"
	dmg_smoke.position = Vector3(0, 0.65, -1.4)
	dmg_smoke.emitting = false
	dmg_smoke.amount = 28
	dmg_smoke.lifetime = 0.85
	var dmat := ParticleProcessMaterial.new()
	dmat.direction = Vector3(0, 1.0, 0.6)
	dmat.spread = 25.0
	dmat.initial_velocity_min = 1.5
	dmat.initial_velocity_max = 3.5
	dmat.gravity = Vector3(0, 1.8, 0)
	dmat.scale_min = 0.4
	dmat.scale_max = 1.1
	dmg_smoke.process_material = dmat
	var dm_mesh := SphereMesh.new()
	dm_mesh.radius = 0.28
	dm_mesh.height = 0.56
	var dm_mat := StandardMaterial3D.new()
	dm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm_mat.albedo_color = Color(0.14, 0.14, 0.15, 0.45)
	dm_mesh.material = dm_mat
	dmg_smoke.draw_pass_1 = dm_mesh
	root.add_child(dmg_smoke)

	# Iconic Blur 3 holographic bumper power-up slots (player only)
	var bumper_slots: Array[MeshInstance3D] = []
	var bumper_mats: Array = []
	var bumper_label: Label3D = null
	if is_player:
		var slot_holder := Node3D.new()
		slot_holder.name = "BlurBumperHUD"
		slot_holder.position = Vector3(0, 0.42, 2.38)
		root.add_child(slot_holder)

		var offsets := [
			Vector3(-0.54, 0.0, 0.0),
			Vector3(0.0, 0.0, 0.04),
			Vector3(0.54, 0.0, 0.0),
		]
		var sizes := [Vector2(0.38, 0.28), Vector2(0.38, 0.28), Vector2(0.38, 0.28)]
		var icon_shader := Shader.new()
		icon_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 glow_color : source_color = vec4(0.8, 0.4, 1.0, 0.0);
uniform int glyph_id = 0;

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	if (glow_color.a < 0.05) { discard; }
	vec2 p = (UV - 0.5) * 2.0;
	float box_d = sd_round_box(p, vec2(0.86, 0.82), 0.24);
	float border = smoothstep(0.09, 0.0, abs(box_d));
	float fill = smoothstep(0.02, -0.04, box_d) * 0.22;

	float glyph = 0.0;
	if (glyph_id == 1) {
		float d = abs(p.x) * 0.75 + abs(p.y);
		glyph = smoothstep(0.08, 0.0, abs(d - 0.48)) + smoothstep(0.22, 0.16, d);
	} else if (glyph_id == 2) {
		float c1 = abs(p.y + 0.15 - abs(p.x) * 0.85);
		float c2 = abs(p.y - 0.20 - abs(p.x) * 0.85);
		glyph = (smoothstep(0.09, 0.02, c1) + smoothstep(0.09, 0.02, c2)) * step(abs(p.x), 0.48);
	} else if (glyph_id == 3) {
		vec2 q = abs(p);
		float hex = max(q.x * 0.866 + q.y * 0.5, q.y) - 0.44;
		glyph = smoothstep(0.09, 0.01, abs(hex));
	} else if (glyph_id == 4) {
		float line = abs(p.x + p.y * 0.45);
		glyph = smoothstep(0.11, 0.02, line) * step(abs(p.y), 0.52);
	} else if (glyph_id == 5) {
		float r = length(p);
		glyph = smoothstep(0.08, 0.01, abs(r - 0.42)) + smoothstep(0.16, 0.10, r);
	}

	float alpha = clamp((border * 0.95 + fill + glyph * 0.95) * glow_color.a, 0.0, 1.0);
	ALBEDO = mix(glow_color.rgb, vec3(1.0), clamp(glyph * 0.65 + border * 0.35, 0.0, 1.0));
	ALPHA = alpha;
}
"""
		for i in range(3):
			var q := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = sizes[i]
			q.mesh = quad
			q.position = offsets[i]
			q.rotation_degrees = Vector3(-10, 0, 0)
			var sm := ShaderMaterial.new()
			sm.shader = icon_shader
			q.material_override = sm
			slot_holder.add_child(q)
			bumper_slots.append(q)
			bumper_mats.append(sm)

		bumper_label = Label3D.new()
		bumper_label.position = Vector3(0.0, -0.25, 0.08)
		bumper_label.font_size = 38
		bumper_label.pixel_size = 0.0022
		bumper_label.outline_size = 8
		bumper_label.outline_modulate = Color(0.02, 0.04, 0.08, 0.92)
		bumper_label.no_depth_test = true
		slot_holder.add_child(bumper_label)

	return {
		"root": root,
		"wheel_pivots": wheel_pivots,
		"steer_pivots": steer_pivots,
		"brake_mats": brake_mats,
		"brake_lights": [brake_omni_l, brake_omni_r],
		"shield": shield,
		"nitro_glow": nitro_glow,
		"drift_particles": drift_particles,
		"wall_sparks": wall_sparks,
		"damage_smoke": dmg_smoke,
		"bumper_slots": bumper_slots,
		"bumper_mats": bumper_mats,
		"bumper_label": bumper_label,
	}


static func _enhance_materials_and_wheels(
	model: Node3D,
	paint_color: Color,
	wheel_pivots: Dictionary,
	steer_pivots: Dictionary,
	brake_mats: Array[StandardMaterial3D]
) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)

	for m in meshes:
		if m.mesh == null:
			continue
		for s_idx in range(m.mesh.get_surface_count()):
			var mat := m.get_active_material(s_idx)
			if not (mat is StandardMaterial3D):
				continue
			var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			var mname := mat.resource_name.to_lower()

			if "paint 1" in mname or "paint 2" in mname:
				sm.albedo_texture = null
				sm.normal_enabled = false
				sm.albedo_color = paint_color
				sm.metallic = 0.85
				sm.metallic_texture = null
				sm.roughness = 0.14
				sm.roughness_texture = null
				sm.clearcoat_enabled = true
				sm.clearcoat = 1.0
				sm.clearcoat_roughness = 0.04
				m.set_surface_override_material(s_idx, sm)
			elif "glass" in mname or "window" in mname:
				sm.albedo_color = Color(0.05, 0.07, 0.10, 0.86)
				sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				sm.roughness = 0.06
				sm.metallic = 0.35
				m.set_surface_override_material(s_idx, sm)
			elif "brakelight" in mname or "taillight" in mname:
				sm.emission_enabled = true
				sm.emission = Color(1.0, 0.06, 0.03)
				sm.emission_energy_multiplier = 1.2
				m.set_surface_override_material(s_idx, sm)
				brake_mats.append(sm)

	var wheel_map := {
		"FL": "WheelFrontL",
		"FR": "WheelFrontR",
		"RL": "WheelRearL",
		"RR": "WheelRearR",
	}
	for key in wheel_map.keys():
		var wnode := model.find_child(wheel_map[key], true, false) as Node3D
		if wnode == null or wnode.get_parent() == null:
			continue
		var wmeshes: Array[MeshInstance3D] = []
		_collect_meshes(wnode, wmeshes)
		if wmeshes.is_empty():
			continue
		var aabb := _compute_local_aabb(wnode, wmeshes)
		var center := aabb.get_center()

		var parent := wnode.get_parent()
		var steer_pivot := Node3D.new()
		steer_pivot.name = key + "_SteerPivot"
		parent.add_child(steer_pivot)
		steer_pivot.transform = wnode.transform
		steer_pivot.position += steer_pivot.basis * center

		var spin_pivot := Node3D.new()
		spin_pivot.name = key + "_SpinPivot"
		steer_pivot.add_child(spin_pivot)

		wnode.owner = null
		wnode.reparent(spin_pivot, false)
		wnode.transform = Transform3D(Basis.IDENTITY, -center)

		wheel_pivots[key] = spin_pivot
		if key == "FL" or key == "FR":
			steer_pivots[key] = steer_pivot


static func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		_collect_meshes(child, out)


static func _compute_local_aabb(root: Node3D, meshes: Array[MeshInstance3D]) -> AABB:
	var first := true
	var total := AABB()
	for m in meshes:
		if m.mesh == null:
			continue
		var aabb := m.get_aabb()
		var xf := Transform3D.IDENTITY
		var cur: Node = m
		while cur != null and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		for ix in [0, 1]:
			for iy in [0, 1]:
				for iz in [0, 1]:
					var pt := xf * (aabb.position + Vector3(aabb.size.x * ix, aabb.size.y * iy, aabb.size.z * iz))
					if first:
						total = AABB(pt, Vector3.ZERO)
						first = false
					else:
						total = total.expand(pt)
	return total
