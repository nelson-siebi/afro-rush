extends Node3D
class_name TrackBuilder

signal checkpoint_passed(car: Node3D, checkpoint_index: int)
signal lap_completed(car: Node3D)

@export var track_width: float = 21.0
var track_id: String = "douala_port"
var time_of_day: String = "DAY"
var enable_powerups: bool = true
var track_spec: Dictionary = {}

var path: Path3D
var checkpoints: Array[Area3D] = []
var spawn_transforms: Array[Transform3D] = []
var multi_spawn_transforms: Array[Transform3D] = []
var gantry_light_mats: Array[StandardMaterial3D] = []

const TrackDatabase = preload("res://scripts/data/track_database.gd")
const POWERUP_SCRIPT = preload("res://scripts/powerup_pickup.gd")
const ROAD_DIFF = preload("res://assets/textures/pbr/harbor_road_uv_diff.jpg")
const ROAD_NOR = preload("res://assets/textures/pbr/asphalt_nor.jpg")
const ROAD_ROUGH = preload("res://assets/textures/pbr/harbor_road_uv_rough.jpg")
const CONC_DIFF = preload("res://assets/textures/pbr/concrete_diff.jpg")
const CONC_NOR = preload("res://assets/textures/pbr/concrete_nor.jpg")
const CONC_ROUGH = preload("res://assets/textures/pbr/concrete_rough.jpg")
const CONT_DIFF = preload("res://assets/textures/pbr/container_base.png")
const CONT_NOR = preload("res://assets/textures/pbr/container_nor.png")
const BLDG_TEX = preload("res://assets/textures/building_day.png")

const START_LINE_OFFSET := 68.0


func _ready() -> void:
	track_spec = TrackDatabase.get_track(track_id)
	track_width = float(track_spec.get("track_width", 21.0))
	var theme: String = str(track_spec.get("theme", "HARBOR"))

	_build_curve()
	_build_harbor_ground_and_water()
	_build_ribbon_road_and_walls()
	_build_start_gantry_and_grid()

	match theme:
		"HARBOR":
			_build_coastal_ocean_seafront()
			_build_container_stacks_multimesh()
			_build_gantry_cranes()
			_build_city_buildings_and_corner_signs()
			_build_douala_roadside_markets()
			_build_track_tunnel(0.56, 0.67, Color(0.14, 0.90, 0.30))
		"NEON_CITY":
			_build_city_buildings_and_corner_signs()
			_build_neon_expressway_arches()
			_build_highway_overpass_viaduct()
			_build_track_tunnel(0.24, 0.35, Color(0.10, 0.88, 1.0))
		"SAVANNA":
			_build_savanna_mesas()

	_build_regional_overhead_signs()
	_build_split_route_divider()
	_build_blur_corner_chevrons()
	_build_floodlight_towers()
	_build_checkpoints()
	if enable_powerups:
		_build_powerup_rows()


func _build_curve() -> void:
	path = Path3D.new()
	path.name = "TrackPath"
	add_child(path)

	var curve := Curve3D.new()
	curve.bake_interval = 1.5

	var pts: Array = track_spec.get("points", [])
	for p in pts:
		curve.add_point(p as Vector3)

	curve.closed = true
	for i in range(curve.point_count):
		var prev_p := curve.get_point_position((i - 1 + curve.point_count) % curve.point_count)
		var next_p := curve.get_point_position((i + 1) % curve.point_count)
		var tangent := (next_p - prev_p).normalized() * 32.0
		curve.set_point_in(i, -tangent)
		curve.set_point_out(i, tangent)

	# Keep straightaway 0->1 dead straight along -Z for clean 2x2 grid alignment!
	curve.set_point_out(0, Vector3(0, 0, -45))
	curve.set_point_in(1, Vector3(0, 0, 45))

	path.curve = curve


func _build_harbor_ground_and_water() -> void:
	var ground := StaticBody3D.new()
	ground.name = "HarborApron"
	ground.collision_layer = 1
	add_child(ground)

	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1400, 1400)
	mesh_inst.mesh = plane
	mesh_inst.position = Vector3(120, -0.16, -20)

	var mat := StandardMaterial3D.new()
	if str(track_spec.get("theme", "")) == "SAVANNA" and ResourceLoader.exists("res://assets/textures/pbr_2k/savanna_dirt_diff.jpg"):
		mat.albedo_texture = load("res://assets/textures/pbr_2k/savanna_dirt_diff.jpg")
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/pbr_2k/savanna_dirt_nor.jpg")
		mat.roughness_texture = load("res://assets/textures/pbr_2k/savanna_dirt_rough.jpg")
		mat.albedo_color = Color(0.95, 0.85, 0.72)
		mat.uv1_scale = Vector3(85.0, 85.0, 1.0)
	else:
		mat.albedo_texture = CONC_DIFF
		mat.normal_enabled = true
		mat.normal_texture = CONC_NOR
		mat.roughness_texture = CONC_ROUGH
		mat.albedo_color = track_spec.get("ground_color", Color(0.60, 0.57, 0.52))
		mat.uv1_scale = Vector3(100.0, 100.0, 1.0)
	mesh_inst.material_override = mat
	ground.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1400, 0.5, 1400)
	col.shape = shape
	col.position = Vector3(120, -0.42, -20)
	ground.add_child(col)

	var water := MeshInstance3D.new()
	var wplane := PlaneMesh.new()
	wplane.size = Vector2(700, 1400)
	water.mesh = wplane
	water.position = Vector3(-395, -0.08, -20)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.08, 0.16, 0.22)
	wmat.metallic = 0.65
	wmat.roughness = 0.14
	water.material_override = wmat
	add_child(water)


func _build_ribbon_road_and_walls() -> void:
	var total_len := path.curve.get_baked_length()
	var step_len := 2.0
	var steps := maxi(16, int(round(total_len / step_len)))
	var hw := track_width * 0.5

	# Sample ring transforms around the closed loop
	var xforms: Array[Transform3D] = []
	var dists: Array[float] = []
	for i in range(steps + 1):
		var d := fmod(float(i) * (total_len / float(steps)), total_len)
		if i == steps:
			xforms.append(xforms[0])
			dists.append(total_len)
		else:
			var xf := path.curve.sample_baked_with_rotation(d)
			# Flatten roll so road surface is level side-to-side (prevents unwanted tilt)
			var fwd := -xf.basis.z.normalized()
			var right := fwd.cross(Vector3.UP).normalized()
			var up := right.cross(fwd).normalized()
			xf.basis = Basis(right, up, -fwd)
			xforms.append(xf)
			dists.append(d)

	# 1. Single-draw-call UV-exact Road ArrayMesh + Layer 1 Road Collider
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var road_faces := PackedVector3Array()

	for i in range(steps):
		var xf0 := xforms[i]
		var xf1 := xforms[i + 1]
		var v0 := dists[i] / 20.0
		var v1 := dists[i + 1] / 20.0

		var p0_l := xf0.origin + xf0.basis.x * (-hw) + Vector3(0, 0.02, 0)
		var p0_r := xf0.origin + xf0.basis.x * (hw) + Vector3(0, 0.02, 0)
		var p1_l := xf1.origin + xf1.basis.x * (-hw) + Vector3(0, 0.02, 0)
		var p1_r := xf1.origin + xf1.basis.x * (hw) + Vector3(0, 0.02, 0)
		var n0 := xf0.basis.y
		var n1 := xf1.basis.y

		# Tri 1: p0_l -> p1_l -> p1_r
		st.set_normal(n0); st.set_uv(Vector2(0.0, v0)); st.add_vertex(p0_l)
		st.set_normal(n1); st.set_uv(Vector2(0.0, v1)); st.add_vertex(p1_l)
		st.set_normal(n1); st.set_uv(Vector2(1.0, v1)); st.add_vertex(p1_r)

		# Tri 2: p0_l -> p1_r -> p0_r
		st.set_normal(n0); st.set_uv(Vector2(0.0, v0)); st.add_vertex(p0_l)
		st.set_normal(n1); st.set_uv(Vector2(1.0, v1)); st.add_vertex(p1_r)
		st.set_normal(n0); st.set_uv(Vector2(1.0, v0)); st.add_vertex(p0_r)

		road_faces.append_array([p0_l, p1_l, p1_r, p0_l, p1_r, p0_r])

	st.generate_tangents()
	var road_mesh := st.commit()

	var road_inst := MeshInstance3D.new()
	road_inst.name = "HarborRoadMesh"
	road_inst.mesh = road_mesh
	var rmat := StandardMaterial3D.new()
	var theme_str := str(track_spec.get("theme", "HARBOR"))
	if theme_str == "NEON_CITY" and ResourceLoader.exists("res://assets/textures/pbr_2k/city_asphalt_diff.jpg"):
		rmat.albedo_texture = load("res://assets/textures/pbr_2k/city_asphalt_diff.jpg")
		rmat.normal_enabled = true
		rmat.normal_texture = load("res://assets/textures/pbr_2k/city_asphalt_nor.jpg")
		rmat.roughness_texture = load("res://assets/textures/pbr_2k/city_asphalt_rough.jpg")
		rmat.roughness = 0.36
		rmat.metallic = 0.16
		rmat.metallic_specular = 0.72
		rmat.albedo_color = Color(0.68, 0.72, 0.82)
	elif theme_str == "SAVANNA" and ResourceLoader.exists("res://assets/textures/pbr_2k/savanna_dirt_diff.jpg"):
		rmat.albedo_texture = load("res://assets/textures/pbr_2k/savanna_dirt_diff.jpg")
		rmat.normal_enabled = true
		rmat.normal_texture = load("res://assets/textures/pbr_2k/savanna_dirt_nor.jpg")
		rmat.normal_scale = 0.45
		rmat.roughness_texture = load("res://assets/textures/pbr_2k/savanna_dirt_rough.jpg")
		rmat.roughness = 0.88
		rmat.metallic = 0.0
		rmat.albedo_color = Color(0.92, 0.64, 0.42)
	else:
		rmat.albedo_texture = ROAD_DIFF
		rmat.albedo_color = track_spec.get("road_tint", Color(0.68, 0.70, 0.74))
		rmat.normal_enabled = true
		rmat.normal_texture = ROAD_NOR
		rmat.normal_scale = 0.26
		rmat.roughness_texture = ROAD_ROUGH
		rmat.roughness = 0.56
		rmat.metallic = 0.06
		rmat.metallic_specular = 0.48
	road_inst.material_override = rmat
	add_child(road_inst)

	var road_body := StaticBody3D.new()
	road_body.name = "RoadStaticBody"
	road_body.collision_layer = 1 # Layer 1 = Driveable road ONLY
	road_body.collision_mask = 0
	var road_col := CollisionShape3D.new()
	var road_shape := ConcavePolygonShape3D.new()
	road_shape.set_faces(road_faces)
	road_col.shape = road_shape
	road_body.add_child(road_col)
	add_child(road_body)

	# 2. Visual Concrete Jersey Barriers + Catch Fence Top Rail (1 draw call!)
	var bst := SurfaceTool.new()
	bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Jersey profile points (inner x -> outer x)
	var prof_l := [Vector2(-hw, 0.0), Vector2(-hw - 0.12, 0.28), Vector2(-hw - 0.28, 1.15), Vector2(-hw - 0.65, 1.15), Vector2(-hw - 0.78, 0.0)]
	var prof_r := [Vector2(hw + 0.78, 0.0), Vector2(hw + 0.65, 1.15), Vector2(hw + 0.28, 1.15), Vector2(hw + 0.12, 0.28), Vector2(hw, 0.0)]

	for prof: Array in [prof_l, prof_r]:
		for i in range(steps):
			var xf0 := xforms[i]
			var xf1 := xforms[i + 1]
			var u0 := dists[i] / 6.0
			var u1 := dists[i + 1] / 6.0
			for seg in range(prof.size() - 1):
				var a0: Vector2 = prof[seg]
				var b0: Vector2 = prof[seg + 1]
				var v00 := xf0.origin + xf0.basis.x * a0.x + xf0.basis.y * a0.y
				var v01 := xf0.origin + xf0.basis.x * b0.x + xf0.basis.y * b0.y
				var v10 := xf1.origin + xf1.basis.x * a0.x + xf1.basis.y * a0.y
				var v11 := xf1.origin + xf1.basis.x * b0.x + xf1.basis.y * b0.y
				var n := (v10 - v00).cross(v01 - v00).normalized()
				bst.set_normal(n); bst.set_uv(Vector2(u0, float(seg) * 0.25)); bst.add_vertex(v00)
				bst.set_normal(n); bst.set_uv(Vector2(u1, float(seg) * 0.25)); bst.add_vertex(v10)
				bst.set_normal(n); bst.set_uv(Vector2(u1, float(seg + 1) * 0.25)); bst.add_vertex(v11)
				bst.set_normal(n); bst.set_uv(Vector2(u0, float(seg) * 0.25)); bst.add_vertex(v00)
				bst.set_normal(n); bst.set_uv(Vector2(u1, float(seg + 1) * 0.25)); bst.add_vertex(v11)
				bst.set_normal(n); bst.set_uv(Vector2(u0, float(seg + 1) * 0.25)); bst.add_vertex(v01)

	bst.generate_tangents()
	var b_inst := MeshInstance3D.new()
	b_inst.name = "JerseyBarriersVisual"
	b_inst.mesh = bst.commit()
	var bmat := StandardMaterial3D.new()
	bmat.albedo_texture = CONC_DIFF
	bmat.normal_enabled = true
	bmat.normal_texture = CONC_NOR
	bmat.roughness_texture = CONC_ROUGH
	var b_style := str(track_spec.get("barrier_style", "DOUALA_CURB"))
	if b_style == "TOKYO_METAL":
		bmat.albedo_color = Color(0.28, 0.40, 0.56)
		bmat.metallic = 0.72
		bmat.roughness = 0.30
	elif b_style == "SAVANNA_TIMBER":
		bmat.albedo_color = Color(0.54, 0.32, 0.16)
		bmat.metallic = 0.05
		bmat.roughness = 0.92
	else:
		bmat.albedo_color = Color(0.88, 0.76, 0.48)
		bmat.roughness = 0.82
	b_inst.material_override = bmat
	add_child(b_inst)

	# 3. ZERO-ESCAPE FRICTIONLESS VERTICAL WALL COLLIDER (Layer 4, 5.5m high, friction = 0!)
	# Wheels only raycast Layer 1, so cars can NEVER climb this wall — they glide/scrape along it!
	var wall_faces := PackedVector3Array()
	for i in range(steps):
		var xf0 := xforms[i]
		var xf1 := xforms[i + 1]
		for side_sign: float in [-1.0, 1.0]:
			var wx := side_sign * hw
			var w0_bot := xf0.origin + xf0.basis.x * wx - Vector3(0, 1.0, 0)
			var w0_top := xf0.origin + xf0.basis.x * wx + Vector3(0, 5.5, 0)
			var w1_bot := xf1.origin + xf1.basis.x * wx - Vector3(0, 1.0, 0)
			var w1_top := xf1.origin + xf1.basis.x * wx + Vector3(0, 5.5, 0)
			# Double-sided vertical triangles so Jolt never lets any fast collider tunnel through!
			wall_faces.append_array([
				w0_bot, w1_bot, w1_top, w0_bot, w1_top, w0_top,
				w0_bot, w1_top, w1_bot, w0_bot, w0_top, w1_top,
			])

	var wall_body := StaticBody3D.new()
	wall_body.name = "ZeroEscapeTrackWalls"
	wall_body.collision_layer = 4 # Layer 4 = Track Walls
	wall_body.collision_mask = 0
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.0   # Pure smooth wall-sliding!
	pmat.bounce = 0.04
	wall_body.physics_material_override = pmat

	var wall_col := CollisionShape3D.new()
	var wall_shape := ConcavePolygonShape3D.new()
	wall_shape.backface_collision = true
	wall_shape.set_faces(wall_faces)
	wall_col.shape = wall_shape
	wall_body.add_child(wall_col)
	add_child(wall_body)


func _build_start_gantry_and_grid() -> void:
	# Start/Finish Overhead Gantry at START_LINE_OFFSET (68m along the straightaway)
	var start_xf := path.curve.sample_baked_with_rotation(START_LINE_OFFSET)
	var gantry := Node3D.new()
	gantry.name = "StartFinishGantry"
	gantry.transform = start_xf
	add_child(gantry)

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.18, 0.20, 0.23)
	steel_mat.metallic = 0.72
	steel_mat.roughness = 0.38

	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.95, 0.95, 0.95)
	line_mat.roughness = 0.55

	var hw := track_width * 0.5
	for side: float in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.75, 7.6, 0.75)
		leg.mesh = box
		leg.position = Vector3(side * (hw + 0.55), 3.8, 0)
		leg.material_override = steel_mat
		gantry.add_child(leg)

	var bridge := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(track_width + 2.2, 1.15, 0.9)
	bridge.mesh = bbox
	bridge.position = Vector3(0, 7.2, 0)
	bridge.material_override = steel_mat
	gantry.add_child(bridge)

	# 5 Starting Signal Pods on the Gantry (Red -> Amber -> Green on GO!)
	gantry_light_mats.clear()
	for i in range(5):
		var pod := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.32
		cyl.bottom_radius = 0.32
		cyl.height = 0.16
		pod.mesh = cyl
		pod.rotation_degrees = Vector3(90, 0, 0)
		pod.position = Vector3(float(i - 2) * 1.45, 7.15, 0.50)

		var lmat := StandardMaterial3D.new()
		lmat.albedo_color = Color(0.15, 0.15, 0.15)
		lmat.emission_enabled = true
		lmat.emission = Color(0.9, 0.1, 0.1)
		lmat.emission_energy_multiplier = 0.0
		pod.material_override = lmat
		gantry.add_child(pod)
		gantry_light_mats.append(lmat)

	# High-Contrast Checkered Black & White Start/Finish Strip + Side Plaques ("DÉPART / ARRIVÉE")
	var dark_sq_mat := StandardMaterial3D.new()
	dark_sq_mat.albedo_color = Color(0.05, 0.06, 0.08)
	dark_sq_mat.roughness = 0.65

	var road_span := track_width - 1.4
	var cols_n := 14
	var sq_w := road_span / float(cols_n)
	for row_i in range(2):
		for col_i in range(cols_n):
			var sq := MeshInstance3D.new()
			var sbox := BoxMesh.new()
			sbox.size = Vector3(sq_w, 0.014, 0.95)
			sq.mesh = sbox
			var x_pos := -road_span * 0.5 + (float(col_i) + 0.5) * sq_w
			var z_pos := -0.48 + float(row_i) * 0.96
			sq.position = Vector3(x_pos, 0.036, z_pos)
			sq.material_override = line_mat if ((row_i + col_i) % 2 == 0) else dark_sq_mat
			gantry.add_child(sq)

	# Overhead Gantry Banner + 2 Side Plaques ("DÉPART / ARRIVÉE")
	var top_banner := Label3D.new()
	top_banner.text = "LUZOR   •   DÉPART / ARRIVÉE"
	top_banner.position = Vector3(0.0, 8.15, 0.52)
	top_banner.font_size = 54
	top_banner.outline_size = 10
	top_banner.modulate = Color(0.96, 0.98, 1.0)
	gantry.add_child(top_banner)

	var plaque_mat := StandardMaterial3D.new()
	plaque_mat.albedo_color = Color(0.06, 0.08, 0.11)
	plaque_mat.roughness = 0.35
	plaque_mat.metallic = 0.45
	for side_s: float in [-1.0, 1.0]:
		var plaque := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(2.8, 1.15, 0.18)
		plaque.mesh = pbox
		plaque.position = Vector3(side_s * (hw + 1.85), 2.55, 0.30)
		plaque.material_override = plaque_mat
		gantry.add_child(plaque)

		var pl_lbl := Label3D.new()
		pl_lbl.text = "DÉPART\nARRIVÉE"
		pl_lbl.position = Vector3(side_s * (hw + 1.85), 2.55, 0.42)
		pl_lbl.font_size = 38
		pl_lbl.outline_size = 8
		pl_lbl.modulate = Color(0.14, 0.90, 0.30)
		gantry.add_child(pl_lbl)

	# Authentic BLUR 2x2 Staggered Starting Grid (Solo: Player at P6; Multi/LAN: Players Side-by-Side on Front Row!)
	spawn_transforms.clear()
	multi_spawn_transforms.clear()
	var p_slots := [
		Vector2(3.4, START_LINE_OFFSET - 38.0),  # Solo Player = P6 (back row)
		Vector2(-3.4, START_LINE_OFFSET - 6.5),  # P1 Front Left
		Vector2(3.4, START_LINE_OFFSET - 12.5),  # P2 Front Right
		Vector2(-3.4, START_LINE_OFFSET - 19.0), # P3 Row 2 Left
		Vector2(3.4, START_LINE_OFFSET - 25.0),  # P4 Row 2 Right
		Vector2(-3.4, START_LINE_OFFSET - 31.5), # P5 Row 3 Left
	]
	var m_slots := [
		Vector2(-3.4, START_LINE_OFFSET - 6.5),  # Multi J1 = Front Row Left (side-by-side with J2!)
		Vector2(3.4, START_LINE_OFFSET - 6.5),   # Multi J2 = Front Row Right (exact same starting line!)
		Vector2(-3.4, START_LINE_OFFSET - 14.0), # Multi J3 = Row 2 Left
		Vector2(3.4, START_LINE_OFFSET - 14.0),  # Multi J4 = Row 2 Right
		Vector2(-3.4, START_LINE_OFFSET - 21.5), # Multi Slot 5 = Row 3 Left
		Vector2(3.4, START_LINE_OFFSET - 21.5),  # Multi Slot 6 = Row 3 Right
	]

	for slot: Vector2 in m_slots:
		var mxf := path.curve.sample_baked_with_rotation(slot.y)
		var mfwd := -mxf.basis.z.normalized()
		var mright := mfwd.cross(Vector3.UP).normalized()
		mxf.basis = Basis(mright, Vector3.UP, -mfwd)
		mxf.origin += mright * slot.x + Vector3(0, 0.04, 0)
		multi_spawn_transforms.append(mxf)

	for slot: Vector2 in p_slots:
		var xf := path.curve.sample_baked_with_rotation(slot.y)
		var fwd := -xf.basis.z.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		xf.basis = Basis(right, Vector3.UP, -fwd)

		# Paint crisp F1/Blur white starting grid U-bracket on tarmac under each slot!
		var bracket := Node3D.new()
		bracket.transform = xf
		bracket.position += right * slot.x + Vector3(0, 0.032, 0)
		add_child(bracket)

		var front_bar := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(2.5, 0.008, 0.18)
		front_bar.mesh = fb
		front_bar.position = Vector3(0, 0, -2.35)
		front_bar.material_override = line_mat
		bracket.add_child(front_bar)

		for sx: float in [-1.16, 1.16]:
			var side_bar := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.16, 0.008, 1.6)
			side_bar.mesh = sb
			side_bar.position = Vector3(sx, 0, -1.6)
			side_bar.material_override = line_mat
			bracket.add_child(side_bar)

		var car_xf := xf
		car_xf.origin += right * slot.x + Vector3(0, 0.04, 0)
		spawn_transforms.append(car_xf)


func set_gantry_lights(stage: int) -> void:
	# stage: 3 -> 2 red, 2 -> 4 red, 1 -> 5 amber, 0 -> 5 bright green (GO!), -1 -> off
	for i in range(gantry_light_mats.size()):
		var m := gantry_light_mats[i]
		if stage == 3:
			var on := i < 2
			m.emission = Color(1.0, 0.12, 0.08)
			m.emission_energy_multiplier = 5.5 if on else 0.0
		elif stage == 2:
			var on := i < 4
			m.emission = Color(1.0, 0.12, 0.08)
			m.emission_energy_multiplier = 5.5 if on else 0.0
		elif stage == 1:
			m.emission = Color(1.0, 0.62, 0.08)
			m.emission_energy_multiplier = 5.5
		elif stage == 0:
			m.emission = Color(0.12, 1.0, 0.38)
			m.emission_energy_multiplier = 7.0
		else:
			m.emission_energy_multiplier = 0.0


func _build_container_stacks_multimesh() -> void:
	var palette: Array[Color] = [
		Color(0.72, 0.18, 0.14),
		Color(0.14, 0.36, 0.58),
		Color(0.16, 0.44, 0.26),
		Color(0.82, 0.48, 0.14),
		Color(0.76, 0.64, 0.22),
		Color(0.28, 0.32, 0.36),
	]
	var buckets: Array = [[], [], [], [], [], []]

	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var length := path.curve.get_baked_length()
	var steps := 44

	for i in range(steps):
		var dist := float(i) * (length / float(steps))
		var xf := path.curve.sample_baked_with_rotation(dist)

		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.22:
				continue
			var lat_dist: float = side * (track_width * 0.5 + rng.randf_range(4.4, 11.5))
			var base_pos := xf.origin + xf.basis * Vector3(lat_dist, 0.0, 0.0)
			if base_pos.distance_to(path.curve.get_closest_point(base_pos)) < track_width * 0.66:
				continue

			var stack_h := rng.randi_range(1, 3)
			var yaw := xf.basis.get_euler().y + rng.randf_range(-0.03, 0.03)
			for level in range(stack_h):
				var c_xf := Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), Vector3(base_pos.x, 1.3 + float(level) * 2.62, base_pos.z))
				var b_idx := rng.randi() % palette.size()
				buckets[b_idx].append(c_xf)

	var cont_mesh := BoxMesh.new()
	cont_mesh.size = Vector3(2.45, 2.6, 12.2)

	# 1 GPU MultiMeshInstance3D per color (6 draw calls total instead of ~150!)
	for b_idx in range(palette.size()):
		var list: Array = buckets[b_idx]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cont_mesh
		mm.instance_count = list.size()
		for j in range(list.size()):
			mm.set_instance_transform(j, list[j])

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "ContainersBatch_%d" % b_idx
		mmi.multimesh = mm
		var m := StandardMaterial3D.new()
		m.albedo_texture = CONT_DIFF
		m.albedo_color = palette[b_idx]
		m.normal_enabled = true
		m.normal_texture = CONT_NOR
		m.normal_scale = 1.35
		m.metallic = 0.35
		m.roughness = 0.58
		mmi.material_override = m
		add_child(mmi)


func _build_gantry_cranes() -> void:
	var crane_steel := StandardMaterial3D.new()
	crane_steel.albedo_color = Color(0.58, 0.24, 0.18)
	crane_steel.metallic = 0.55
	crane_steel.roughness = 0.48

	var dark_steel := StandardMaterial3D.new()
	dark_steel.albedo_color = Color(0.24, 0.27, 0.30)
	dark_steel.metallic = 0.65
	dark_steel.roughness = 0.42

	for z_pos: float in [-15.0, -80.0, -145.0, -210.0]:
		var crane := _create_sts_crane(crane_steel, dark_steel)
		crane.position = Vector3(-26.0, 0.0, z_pos)
		add_child(crane)

	var rtg_positions: Array[Vector3] = [
		Vector3(25.0, 0.0, -45.0),
		Vector3(26.0, 0.0, -115.0),
		Vector3(198.0, 0.0, -45.0),
		Vector3(135.0, 0.0, 175.0),
	]
	for rpos: Vector3 in rtg_positions:
		if rpos.distance_to(path.curve.get_closest_point(rpos)) < track_width * 0.72:
			continue
		var rtg := _create_rtg_gantry(dark_steel)
		rtg.position = rpos
		add_child(rtg)


func _create_sts_crane(red_steel: Material, grey_steel: Material) -> Node3D:
	var root := Node3D.new()
	for lx: float in [-5.5, 5.5]:
		for lz: float in [-5.0, 5.0]:
			var leg := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.95, 34.0, 0.95)
			leg.mesh = box
			leg.position = Vector3(lx, 17.0, lz)
			leg.rotation_degrees = Vector3(0, 0, -lx * 0.6)
			leg.material_override = red_steel
			root.add_child(leg)

	for h: float in [14.0, 28.0]:
		var cross := MeshInstance3D.new()
		var cbox := BoxMesh.new()
		cbox.size = Vector3(13.0, 1.3, 11.2)
		cross.mesh = cbox
		cross.position = Vector3(0, h, 0)
		cross.material_override = grey_steel
		root.add_child(cross)

	var boom := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(68.0, 1.6, 2.8)
	boom.mesh = bbox
	boom.position = Vector3(-8.0, 31.5, 0)
	boom.material_override = red_steel
	root.add_child(boom)

	var mast := MeshInstance3D.new()
	var mbox := BoxMesh.new()
	mbox.size = Vector3(1.4, 14.0, 2.4)
	mast.mesh = mbox
	mast.position = Vector3(0, 38.5, 0)
	mast.material_override = red_steel
	root.add_child(mast)

	for stay_dir: float in [-1.0, 1.0]:
		var stay := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(26.0, 0.28, 0.28)
		stay.mesh = sbox
		stay.position = Vector3(stay_dir * 11.5, 38.0, 0)
		stay.rotation_degrees = Vector3(0, 0, -stay_dir * 24.0)
		stay.material_override = grey_steel
		root.add_child(stay)

	return root


func _create_rtg_gantry(steel_mat: Material) -> Node3D:
	var root := Node3D.new()
	for sx: float in [-9.0, 9.0]:
		for sz: float in [-4.0, 4.0]:
			var col := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.85, 19.0, 0.85)
			col.mesh = box
			col.position = Vector3(sx, 9.5, sz)
			col.material_override = steel_mat
			root.add_child(col)
	var top := MeshInstance3D.new()
	var tbox := BoxMesh.new()
	tbox.size = Vector3(20.5, 1.8, 9.5)
	top.mesh = tbox
	top.position = Vector3(0, 19.2, 0)
	top.material_override = steel_mat
	root.add_child(top)
	return root


func _build_coastal_ocean_seafront() -> void:
	# Shimmering animated ocean waterfront along the Douala Port seafront straightaway!
	var sea := MeshInstance3D.new()
	sea.name = "CoastalOceanSeafront"
	var pm := PlaneMesh.new()
	pm.size = Vector2(360.0, 520.0)
	sea.mesh = pm
	sea.position = Vector3(-196.0, -0.45, -120.0)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
void fragment() {
	vec2 uv = UV * 26.0;
	float w = sin(uv.x * 2.4 + TIME * 1.6) * cos(uv.y * 2.1 - TIME * 1.2) * 0.5 + 0.5;
	vec3 deep = vec3(0.03, 0.16, 0.28);
	vec3 shallow = vec3(0.08, 0.34, 0.48);
	vec3 foam = vec3(0.75, 0.88, 0.94);
	vec3 col = mix(deep, shallow, w);
	col = mix(col, foam, smoothstep(0.86, 0.98, w) * 0.35);
	ALBEDO = col;
	ROUGHNESS = 0.16;
	METALLIC = 0.25;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	sea.material_override = smat
	add_child(sea)

	# Concrete waterfront seawall parapet separating the coastal road from the ocean!
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.56, 0.58, 0.60)
	wall_mat.roughness = 0.82
	var seawall := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(2.4, 1.35, 360.0)
	seawall.mesh = sbox
	seawall.position = Vector3(-15.5, 0.55, -110.0)
	seawall.material_override = wall_mat
	add_child(seawall)


func _build_track_tunnel(start_frac: float, end_frac: float, accent_col: Color) -> void:
	# Authentic drivable 3D underground tunnel section with concrete ribs & luminous LED ceiling strips!
	var total_len := path.curve.get_baked_length()
	var d0 := start_frac * total_len
	var d1 := end_frac * total_len
	var step := 7.5
	var hw := track_width * 0.5 + 1.35
	var tunnel_h := 7.6

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.14, 0.16, 0.19)
	wall_mat.roughness = 0.85

	var rib_mat := StandardMaterial3D.new()
	rib_mat.albedo_color = Color(0.24, 0.27, 0.31)
	rib_mat.roughness = 0.65
	rib_mat.metallic = 0.25

	var led_mat := StandardMaterial3D.new()
	led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	led_mat.albedo_color = accent_col

	var seg_i := 0
	var d := d0
	while d <= d1:
		var xf := path.curve.sample_baked_with_rotation(d)
		var seg := Node3D.new()
		seg.transform = xf

		# Side concrete tunnel walls + solid ceiling slab
		for sx: float in [-hw, hw]:
			var w := MeshInstance3D.new()
			var wb := BoxMesh.new()
			wb.size = Vector3(1.1, tunnel_h, step + 0.8)
			w.mesh = wb
			w.position = Vector3(sx, tunnel_h * 0.5, 0.0)
			w.material_override = wall_mat
			seg.add_child(w)

		var roof := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(hw * 2.0 + 1.2, 1.15, step + 0.8)
		roof.mesh = rb
		roof.position = Vector3(0.0, tunnel_h + 0.35, 0.0)
		roof.material_override = wall_mat
		seg.add_child(roof)

		# Alternating structural concrete rib & overhead LED strip
		if seg_i % 2 == 0:
			var led := MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(track_width * 0.55, 0.22, 0.55)
			led.mesh = lb
			led.position = Vector3(0.0, tunnel_h - 0.32, 0.0)
			led.material_override = led_mat
			seg.add_child(led)
		else:
			var rib := MeshInstance3D.new()
			var rib_b := BoxMesh.new()
			rib_b.size = Vector3(hw * 2.0, 0.55, 0.75)
			rib.mesh = rib_b
			rib.position = Vector3(0.0, tunnel_h - 0.15, 0.0)
			rib.material_override = rib_mat
			seg.add_child(rib)

		add_child(seg)
		d += step
		seg_i += 1


func _build_highway_overpass_viaduct() -> void:
	# Elevated expressway overpass & twin concrete highway viaducts crossing above Tokyo Néon!
	var total_len := path.curve.get_baked_length()
	var conc := StandardMaterial3D.new()
	conc.albedo_color = Color(0.28, 0.30, 0.34)
	conc.roughness = 0.78
	var rail := StandardMaterial3D.new()
	rail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rail.albedo_color = Color(0.95, 0.62, 0.14)

	for frac: float in [0.14, 0.62, 0.82]:
		var xf := path.curve.sample_baked_with_rotation(frac * total_len)
		var ov := Node3D.new()
		ov.transform = xf
		var deck := MeshInstance3D.new()
		var db := BoxMesh.new()
		db.size = Vector3(72.0, 1.8, 12.0)
		deck.mesh = db
		deck.position = Vector3(0.0, 10.6, 0.0)
		deck.material_override = conc
		ov.add_child(deck)
		for sx: float in [-20.0, 20.0]:
			var pier := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(2.4, 10.5, 4.2)
			pier.mesh = pb
			pier.position = Vector3(sx, 5.2, 0.0)
			pier.material_override = conc
			ov.add_child(pier)
		var strip := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(72.0, 0.25, 0.35)
		strip.mesh = sb
		strip.position = Vector3(0.0, 9.8, 6.05)
		strip.material_override = rail
		ov.add_child(strip)
		add_child(ov)


func _build_neon_expressway_arches() -> void:
	# Luminous Tokyo Néon overhead light gates (cyan & magenta alternating!)
	var length := path.curve.get_baked_length()
	var hw := track_width * 0.5 + 1.2
	var arch_count := 16
	for i in range(arch_count):
		var d := fmod(TrackBuilder.START_LINE_OFFSET + 45.0 + float(i) * (length / float(arch_count)), length)
		var xf := path.curve.sample_baked_with_rotation(d)
		var col := Color(0.10, 0.88, 1.0) if i % 2 == 0 else Color(1.0, 0.18, 0.68)
		var arch := Node3D.new()
		arch.transform = xf
		var nmat := StandardMaterial3D.new()
		nmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		nmat.albedo_color = col
		for sx: float in [-hw, hw]:
			var pil := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.55, 9.0, 0.55)
			pil.mesh = b
			pil.position = Vector3(sx, 4.5, 0)
			pil.material_override = nmat
			arch.add_child(pil)
		var beam := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(hw * 2.0 + 0.6, 0.55, 0.65)
		beam.mesh = bb
		beam.position = Vector3(0, 9.0, 0)
		beam.material_override = nmat
		arch.add_child(beam)
		add_child(arch)


func _build_savanna_mesas() -> void:
	# Sculpted terracotta sandstone canyon mesas around the Savanna circuit!
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var length := path.curve.get_baked_length()
	var mesa_mat := StandardMaterial3D.new()
	mesa_mat.albedo_color = Color(0.68, 0.36, 0.18)
	mesa_mat.roughness = 0.92
	for i in range(34):
		var dist := float(i) * (length / 34.0)
		var xf := path.curve.sample_baked_with_rotation(dist)
		var side: float = 1.0 if i % 2 == 0 else -1.0
		var lat := side * (track_width * 0.5 + rng.randf_range(34.0, 82.0))
		var pos := xf.origin + xf.basis * Vector3(lat, 0.0, 0.0)
		if pos.distance_to(path.curve.get_closest_point(pos)) < track_width * 1.3:
			continue
		var m := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = rng.randf_range(8.0, 18.0)
		cyl.bottom_radius = cyl.top_radius * rng.randf_range(1.25, 1.55)
		cyl.height = rng.randf_range(12.0, 34.0)
		cyl.radial_segments = 7
		m.mesh = cyl
		m.position = Vector3(pos.x, cyl.height * 0.5 - 0.5, pos.z)
		m.rotation.y = rng.randf_range(0, TAU)
		m.material_override = mesa_mat
		add_child(m)


	# Scatter real photoscanned 3D boulders & Jacaranda trees along Savanna!
	var boulder_scene: PackedScene = load("res://assets/environment/props/boulder_01/boulder_01.gltf") if ResourceLoader.exists("res://assets/environment/props/boulder_01/boulder_01.gltf") else null
	var tree_scene: PackedScene = load("res://assets/environment/props/jacaranda_tree/jacaranda_tree.gltf") if ResourceLoader.exists("res://assets/environment/props/jacaranda_tree/jacaranda_tree.gltf") else null
	for j in range(28):
		var d2 := float(j) * (length / 28.0)
		var xf2 := path.curve.sample_baked_with_rotation(d2)
		var s2: float = 1.0 if j % 2 == 0 else -1.0
		var lat2 := s2 * (track_width * 0.5 + rng.randf_range(6.5, 22.0))
		var p2 := xf2.origin + xf2.basis * Vector3(lat2, 0.0, 0.0)
		if p2.distance_to(path.curve.get_closest_point(p2)) < track_width * 0.65:
			continue
		if j % 2 == 0:
			if tree_scene:
				var tr: Node3D = tree_scene.instantiate()
				tr.position = Vector3(p2.x, -0.1, p2.z)
				tr.rotation.y = rng.randf_range(0, TAU)
				var sc := rng.randf_range(1.1, 1.8)
				tr.scale = Vector3.ONE * sc
				add_child(tr)
			else:
				_spawn_procedural_savanna_tree(Vector3(p2.x, 0.0, p2.z), rng.randf_range(0.95, 1.45), rng.randf_range(0, TAU))
		elif boulder_scene:
			var br: Node3D = boulder_scene.instantiate()
			br.position = Vector3(p2.x, -0.1, p2.z)
			br.rotation.y = rng.randf_range(0, TAU)
			var sc := rng.randf_range(1.6, 3.8)
			br.scale = Vector3.ONE * sc
			add_child(br)


func _spawn_procedural_savanna_tree(pos: Vector3, sc: float, yaw: float) -> void:
	var tr := Node3D.new()
	tr.position = pos
	tr.rotation.y = yaw
	tr.scale = Vector3.ONE * sc

	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.28, 0.19, 0.12)
	bark.roughness = 0.90
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.24
	tm.bottom_radius = 0.42
	tm.height = 4.6
	trunk.mesh = tm
	trunk.position = Vector3(0, 2.3, 0)
	trunk.material_override = bark
	tr.add_child(trunk)

	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.24, 0.38, 0.14)
	leaf.roughness = 0.85
	for off: Vector3 in [Vector3(0, 4.9, 0), Vector3(-1.4, 4.4, 0.6), Vector3(1.3, 4.5, -0.5)]:
		var crown := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 2.6 if off.x == 0.0 else 1.8
		cm.bottom_radius = 1.6 if off.x == 0.0 else 1.1
		cm.height = 1.1
		cm.radial_segments = 10
		crown.mesh = cm
		crown.position = off
		crown.material_override = leaf
		tr.add_child(crown)
	add_child(tr)


func get_split_island_half_width(offset: float) -> float:
	if not bool(track_spec.get("has_split_route", false)) or path == null:
		return 0.0
	var total_len := path.curve.get_baked_length()
	var s0 := float(track_spec.get("split_start_frac", 0.40)) * total_len
	var s1 := float(track_spec.get("split_end_frac", 0.53)) * total_len
	if offset < s0 or offset > s1:
		return 0.0
	# Smoothly tapers in/out over 14m at entry & exit so cars never snag on a flat corner!
	var ramp_in := clampf((offset - s0) / 14.0, 0.0, 1.0)
	var ramp_out := clampf((s1 - offset) / 14.0, 0.0, 1.0)
	return 2.05 * minf(ramp_in, ramp_out)


func _build_regional_overhead_signs() -> void:
	# Authentic overhead highway/neighborhood gantries (Douala/Ndokoti, Tokyo, Savane!)
	var signs: Array = track_spec.get("signs", [])
	if signs.is_empty():
		return
	var total_len := path.curve.get_baked_length()
	var hw := track_width * 0.5 + 0.9
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.28, 0.30, 0.34)
	steel.metallic = 0.75
	steel.roughness = 0.38

	for i in range(signs.size()):
		var frac := fmod(0.18 + float(i) * 0.28, 0.92)
		var d := frac * total_len
		var xf := path.curve.sample_baked_with_rotation(d)
		var sdata: Dictionary = signs[i]
		_spawn_overhead_sign_gantry(xf, hw, str(sdata["title"]), sdata["bg"], steel)


func _spawn_overhead_sign_gantry(xf: Transform3D, hw: float, title_txt: String, bg_col: Color, steel_mat: Material) -> void:
	var g := Node3D.new()
	g.transform = xf
	for sx: float in [-hw, hw]:
		var p := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.42, 7.6, 0.42)
		p.mesh = pb
		p.position = Vector3(sx, 3.8, 0)
		p.material_override = steel_mat
		g.add_child(p)
	var beam := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(hw * 2.0 + 0.6, 0.45, 0.45)
	beam.mesh = bb
	beam.position = Vector3(0, 7.4, 0)
	beam.material_override = steel_mat
	g.add_child(beam)

	var board := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(13.5, 1.95, 0.22)
	board.mesh = bmesh
	board.position = Vector3(0, 6.95, 0.25)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = bg_col
	bmat.roughness = 0.35
	bmat.emission_enabled = true
	bmat.emission = bg_col
	bmat.emission_energy_multiplier = 0.45
	board.material_override = bmat
	g.add_child(board)

	var lbl := Label3D.new()
	lbl.text = title_txt
	lbl.position = Vector3(0, 6.95, 0.40)
	lbl.font_size = 54
	lbl.pixel_size = 0.0085
	lbl.outline_size = 8
	lbl.modulate = Color.WHITE
	lbl.outline_modulate = Color(0.02, 0.04, 0.06, 0.9)
	g.add_child(lbl)
	add_child(g)


func _build_douala_roadside_markets() -> void:
	# Vibrant Douala / Ndokoti roadside market awnings & street storefronts along the perimeter!
	var rng := RandomNumberGenerator.new()
	rng.seed = 237
	var length := path.curve.get_baked_length()
	var awning_colors: Array[Color] = [
		Color(0.92, 0.38, 0.08),
		Color(0.10, 0.68, 0.34),
		Color(0.94, 0.76, 0.12),
		Color(0.14, 0.48, 0.86),
		Color(0.84, 0.16, 0.20),
	]
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.82, 0.75, 0.64)
	wall_mat.roughness = 0.85

	for i in range(24):
		var d := fmod(120.0 + float(i) * (length / 24.0), length)
		var xf := path.curve.sample_baked_with_rotation(d)
		var side: float = 1.0 if i % 2 == 0 else -1.0
		var lat := side * (track_width * 0.5 + 4.8)
		var pos := xf.origin + xf.basis * Vector3(lat, 0.0, 0.0)
		if pos.distance_to(path.curve.get_closest_point(pos)) < track_width * 0.62:
			continue
		var stall := Node3D.new()
		stall.position = pos
		stall.basis = xf.basis

		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(4.2, 3.4, 7.5)
		body.mesh = bm
		body.position = Vector3(0, 1.7, 0)
		body.material_override = wall_mat
		stall.add_child(body)

		var awning := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(2.4, 0.18, 7.8)
		awning.mesh = am
		awning.position = Vector3(-side * 2.4, 2.75, 0)
		awning.rotation_degrees = Vector3(0, 0, side * 14.0)
		var amat := StandardMaterial3D.new()
		amat.albedo_color = awning_colors[i % awning_colors.size()]
		amat.roughness = 0.65
		awning.material_override = amat
		stall.add_child(awning)
		add_child(stall)


func _build_split_route_divider() -> void:
	# Blur-style Split Route / Forked Road with illuminated Central Median Island & Overhead Sign!
	if not bool(track_spec.get("has_split_route", false)):
		return
	var total_len := path.curve.get_baked_length()
	var s0 := float(track_spec.get("split_start_frac", 0.40)) * total_len
	var s1 := float(track_spec.get("split_end_frac", 0.53)) * total_len
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.24, 0.28, 0.34)
	steel.metallic = 0.78

	# Overhead Split Decision Sign 18m before the fork!
	var pre_xf := path.curve.sample_baked_with_rotation(fmod(s0 - 18.0 + total_len, total_len))
	var split_txt := str(track_spec.get("split_sign", "◄ VOIE GAUCHE   |   VOIE DROITE ►"))
	_spawn_overhead_sign_gantry(pre_xf, track_width * 0.5 + 0.9, split_txt, Color(0.75, 0.28, 0.04), steel)

	# Glowing Central Divider Blocks along the split zone
	var med_mat := StandardMaterial3D.new()
	med_mat.albedo_color = Color(0.18, 0.20, 0.24)
	med_mat.roughness = 0.55
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = Color(1.0, 0.55, 0.10)

	var d := s0 + 4.0
	while d < s1 - 4.0:
		var hw_i := get_split_island_half_width(d)
		if hw_i > 0.35:
			var xf := path.curve.sample_baked_with_rotation(d)
			var seg := Node3D.new()
			seg.transform = xf
			var blk := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(hw_i * 1.9, 1.35, 6.2)
			blk.mesh = bm
			blk.position = Vector3(0, 0.68, 0)
			blk.material_override = med_mat
			seg.add_child(blk)

			var strip := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(hw_i * 1.96, 0.20, 6.24)
			strip.mesh = sm
			strip.position = Vector3(0, 1.38, 0)
			strip.material_override = glow_mat
			seg.add_child(strip)
			add_child(seg)
		d += 6.5

	# Place extra tactical Power-Up Pickups on the Right Fork (+6.2m) to reward taking the Bonus route!
	if enable_powerups:
		var bonus_types := ["NITRO", "SHIELD", "SHOCKWAVE"]
		for k in range(3):
			var bd := lerpf(s0 + 18.0, s1 - 18.0, float(k) / 2.0)
			var bxf := path.curve.sample_baked_with_rotation(bd)
			var p_node: Area3D = POWERUP_SCRIPT.new()
			p_node.powerup_type = bonus_types[k]
			p_node.position = bxf.origin + bxf.basis * Vector3(6.2, 1.0, 0.0)
			add_child(p_node)


func _build_blur_corner_chevrons() -> void:
	# Iconic Blur holographic illuminated corner chevron walls (>>>) along sharp turns!
	var chevron_shader := Shader.new()
	chevron_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
void fragment() {
	vec2 uv = fract(UV * vec2(3.0, 1.0) - vec2(TIME * 0.9, 0.0));
	float chev = abs(uv.x - 0.52 - abs(uv.y - 0.5) * 0.65);
	float line = smoothstep(0.14, 0.04, chev);
	float fade_edge = smoothstep(0.0, 0.15, UV.y) * smoothstep(1.0, 0.85, UV.y);
	vec3 col = mix(vec3(1.0, 0.62, 0.14), vec3(1.0, 0.95, 0.85), line);
	ALBEDO = col * 2.2;
	ALPHA = clamp(line * fade_edge * 0.78, 0.0, 0.85);
}
"""
	var cmat := ShaderMaterial.new()
	cmat.shader = chevron_shader
	var length := path.curve.get_baked_length()
	var hw := track_width * 0.5 + 0.35
	var step := 14.0
	var d := 0.0
	while d < length:
		var xf0 := path.curve.sample_baked_with_rotation(d)
		var xf1 := path.curve.sample_baked_with_rotation(fmod(d + 16.0, length))
		var fwd0 := -xf0.basis.z.normalized()
		var fwd1 := -xf1.basis.z.normalized()
		var cross_y := fwd0.cross(fwd1).y
		# Only place glowing chevrons on noticeable curves (outer barrier!)
		if absf(cross_y) > 0.13:
			var outer_side := 1.0 if cross_y > 0.0 else -1.0
			var right := fwd0.cross(Vector3.UP).normalized()
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(10.5, 2.4)
			q.mesh = qm
			q.material_override = cmat
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var pos := xf0.origin + right * (outer_side * hw) + Vector3(0, 2.2, 0)
			add_child(q)
			q.look_at_from_position(pos, pos - right * outer_side * 5.0, Vector3.UP)
		d += step


func _build_city_buildings_and_corner_signs() -> void:
	# 1. Distant Douala City Skyline & Port Warehouses (MultiMesh -> 1 draw call!)
	var bldg_list: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var length := path.curve.get_baked_length()

	for i in range(42):
		var dist := float(i) * (length / 42.0)
		var xf := path.curve.sample_baked_with_rotation(dist)
		var side: float = 1.0 if i % 2 == 0 else -1.0
		var lat := side * (track_width * 0.5 + rng.randf_range(28.0, 68.0))
		var pos := xf.origin + xf.basis * Vector3(lat, 0.0, 0.0)
		if pos.distance_to(path.curve.get_closest_point(pos)) < track_width * 1.15:
			continue
		var h := rng.randf_range(18.0, 52.0)
		var w := rng.randf_range(14.0, 26.0)
		var b_xf := Transform3D(Basis.from_euler(Vector3(0, rng.randf_range(0, PI), 0)).scaled(Vector3(w, h, w)), Vector3(pos.x, h * 0.5 - 0.3, pos.z))
		bldg_list.append(b_xf)

	if not bldg_list.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 1.0, 1.0)
		mm.mesh = box
		mm.instance_count = bldg_list.size()
		for j in range(bldg_list.size()):
			mm.set_instance_transform(j, bldg_list[j])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "CitySkylineBatch"
		mmi.multimesh = mm
		var bmat := StandardMaterial3D.new()
		bmat.albedo_texture = BLDG_TEX
		bmat.albedo_color = Color(0.75, 0.78, 0.82)
		bmat.roughness = 0.42
		bmat.metallic = 0.25
		bmat.uv1_scale = Vector3(2.0, 4.0, 1.0)
		mmi.material_override = bmat
		add_child(mmi)

	# 2. Glowing Blur-style Corner Chevron Arrows along sharp turns (visual brake/turn cues!)
	var chev_mat := StandardMaterial3D.new()
	chev_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	chev_mat.albedo_color = Color(1.0, 0.85, 0.22)
	var sample_count := 64
	for i in range(sample_count):
		var d0 := float(i) * (length / float(sample_count))
		var d1 := fmod(d0 + 18.0, length)
		var xf0 := path.curve.sample_baked_with_rotation(d0)
		var xf1 := path.curve.sample_baked_with_rotation(d1)
		var f0 := -xf0.basis.z.normalized()
		var f1 := -xf1.basis.z.normalized()
		var turn_cross := f0.cross(f1).y
		if absf(turn_cross) > 0.24:
			# Outer barrier side of the turn
			var outer_side := 1.0 if turn_cross > 0.0 else -1.0
			var right := f0.cross(Vector3.UP).normalized()
			var sign_panel := MeshInstance3D.new()
			var pbox := BoxMesh.new()
			pbox.size = Vector3(0.25, 1.4, 2.8)
			sign_panel.mesh = pbox
			sign_panel.position = xf0.origin + right * (outer_side * (track_width * 0.5 + 0.65)) + Vector3(0, 1.85, 0)
			sign_panel.rotation.y = atan2(-f0.x, -f0.z)
			sign_panel.material_override = chev_mat
			add_child(sign_panel)


func _build_floodlight_towers() -> void:
	var length := path.curve.get_baked_length()
	var count := 10
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.32, 0.34, 0.36)
	pole_mat.metallic = 0.6

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.95, 0.82)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.92, 0.75)
	bulb_mat.emission_energy_multiplier = 3.5

	for i in range(count):
		var dist := float(i) * (length / float(count))
		var xf := path.curve.sample_baked_with_rotation(dist)
		var side := 1.0 if i % 2 == 0 else -1.0

		var holder := Node3D.new()
		holder.transform = xf
		add_child(holder)

		var pole := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.16
		cyl.bottom_radius = 0.28
		cyl.height = 14.0
		pole.mesh = cyl
		pole.position = Vector3(side * (track_width * 0.5 + 2.0), 7.0, 0)
		pole.material_override = pole_mat
		holder.add_child(pole)

		var head := MeshInstance3D.new()
		var hbox := BoxMesh.new()
		hbox.size = Vector3(1.8, 0.45, 0.7)
		head.mesh = hbox
		head.position = Vector3(side * (track_width * 0.5 + 1.4), 14.1, 0)
		head.material_override = bulb_mat
		holder.add_child(head)


func _build_checkpoints() -> void:
	var length := path.curve.get_baked_length()
	var num_cp := 6
	for i in range(num_cp):
		var dist := fmod(START_LINE_OFFSET + float(i) * (length / float(num_cp)), length)
		var xf := path.curve.sample_baked_with_rotation(dist)

		var area := Area3D.new()
		area.name = "Checkpoint_%d" % i
		area.transform = xf
		area.collision_layer = 0
		area.collision_mask = 2
		add_child(area)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(track_width + 4.0, 6.0, 4.5)
		col.shape = box
		col.position = Vector3(0, 3.0, 0)
		area.add_child(col)

		var idx := i
		area.body_entered.connect(_on_checkpoint_body_entered.bind(idx, num_cp))
		checkpoints.append(area)


func _on_checkpoint_body_entered(body: Node3D, idx: int, num_cp: int) -> void:
	if not is_instance_valid(body):
		return
	if body.has_method("on_checkpoint_entered"):
		body.on_checkpoint_entered(idx, num_cp)
	emit_signal("checkpoint_passed", body, idx)
	if idx == 0:
		emit_signal("lap_completed", body)


func _build_powerup_rows() -> void:
	var length := path.curve.get_baked_length()
	var row_fractions := [0.16, 0.36, 0.58, 0.80]
	var types := ["SHOCKWAVE", "NITRO", "SHIELD", "LIGHTNING", "MINE"]

	for r_idx in range(row_fractions.size()):
		var dist := fmod(START_LINE_OFFSET + length * row_fractions[r_idx], length)
		var xf := path.curve.sample_baked_with_rotation(dist)
		for lane in range(-1, 2):
			var pickup: Area3D = POWERUP_SCRIPT.new()
			pickup.powerup_type = types[(r_idx * 2 + lane + 5) % types.size()]
			var local_pos := Vector3(float(lane) * 5.0, 0.95, 0.0)
			pickup.position = xf.origin + xf.basis * local_pos
			pickup.rotation = xf.basis.get_euler()
			add_child(pickup)
