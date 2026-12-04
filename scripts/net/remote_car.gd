extends Node3D
class_name RemoteCar

var peer_id: int = 0
var driver_name: String = "Pilote"
var paint_color: Color = Color(0.12, 0.44, 0.92)
var model_path: String = "res://assets/car/sport_car.glb"
var yaw_angle: float = 0.0
var forward_speed: float = 0.0
var current_lap: int = 1
var last_checkpoint: int = 0
var body_mass: float = 1.0
var health: float = 100.0
var wrecked_timer: float = 0.0

var target_pos: Vector3 = Vector3.ZERO
var target_yaw: float = 0.0
var target_steer: float = 0.0
var has_received_state: bool = false

var visuals: Node3D
var wheel_pivots: Dictionary = {}
var steer_pivots: Dictionary = {}
var shield_mesh: MeshInstance3D
var nitro_glow: MeshInstance3D
var drift_particles: GPUParticles3D
var name_label: Label3D
var sticker_label: Label3D
var sticker_timer: float = 0.0


func setup(p_id: int, p_name: String, m_path: String, col: Color, spawn_xf: Transform3D) -> void:
	peer_id = p_id
	driver_name = p_name
	model_path = m_path
	paint_color = col
	global_transform = spawn_xf
	target_pos = spawn_xf.origin
	yaw_angle = spawn_xf.basis.get_euler().y
	target_yaw = yaw_angle

	var built := CarMeshFactory.build_car_visuals(paint_color, false, model_path)
	visuals = built["root"]
	wheel_pivots = built["wheel_pivots"]
	steer_pivots = built["steer_pivots"]
	shield_mesh = built["shield"]
	nitro_glow = built["nitro_glow"]
	drift_particles = built["drift_particles"]
	add_child(visuals)

	name_label = Label3D.new()
	name_label.text = driver_name.to_upper()
	name_label.position = Vector3(0.0, 2.05, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.font_size = 34
	name_label.outline_size = 8
	name_label.modulate = Color(0.96, 0.98, 1.0)
	add_child(name_label)

	sticker_label = Label3D.new()
	sticker_label.text = ""
	sticker_label.position = Vector3(0.0, 2.55, 0.0)
	sticker_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sticker_label.font_size = 40
	sticker_label.outline_size = 10
	sticker_label.modulate = Color(0.14, 0.90, 0.30)
	sticker_label.visible = false
	add_child(sticker_label)


func show_sticker_bubble(txt: String) -> void:
	if sticker_label:
		sticker_label.text = "[ %s ]" % txt.to_upper()
		sticker_label.visible = true
		sticker_timer = 2.8


func apply_network_state(st: Dictionary) -> void:
	var new_pos: Vector3 = st.get("pos", target_pos)
	target_yaw = float(st.get("yaw", target_yaw))
	forward_speed = float(st.get("speed", forward_speed))
	# Dead-reckoning compensation for half-RTT network latency (capped at 0.15s)
	var half_rtt_s := clampf(float(NetworkManager.online_ping_ms) * 0.0005, 0.0, 0.15) if NetworkManager.is_online_active else 0.015
	var fwd := Vector3(-sin(target_yaw), 0.0, -cos(target_yaw))
	target_pos = new_pos + fwd * (forward_speed * half_rtt_s)
	target_steer = float(st.get("steer", 0.0))
	health = float(st.get("hp", health))
	current_lap = int(st.get("lap", current_lap))
	if shield_mesh:
		shield_mesh.visible = bool(st.get("shield", false))
	if nitro_glow:
		nitro_glow.visible = bool(st.get("nitro", false))
	if drift_particles:
		drift_particles.emitting = bool(st.get("drifting", false))
	if not has_received_state:
		has_received_state = true
		global_position = target_pos
		yaw_angle = target_yaw


func _physics_process(delta: float) -> void:
	if sticker_timer > 0.0:
		sticker_timer -= delta
		if sticker_timer <= 0.0 and sticker_label:
			sticker_label.visible = false
	if not has_received_state:
		return
	# Advance target smoothly along heading between 20Hz packets (Dead Reckoning!)
	if absf(forward_speed) > 0.4:
		var pred_fwd := Vector3(-sin(target_yaw), 0.0, -cos(target_yaw))
		target_pos += pred_fwd * (forward_speed * delta * 0.85)
	# Smooth anti-lag interpolation (snap if teleported > 22m)
	if global_position.distance_to(target_pos) > 22.0:
		global_position = target_pos
		yaw_angle = target_yaw
	else:
		global_position = global_position.lerp(target_pos, minf(1.0, delta * 14.0))
		yaw_angle = lerp_angle(yaw_angle, target_yaw, minf(1.0, delta * 14.0))
	global_transform.basis = Basis.from_euler(Vector3(0.0, yaw_angle, 0.0))

	for k in steer_pivots.keys():
		(steer_pivots[k] as Node3D).rotation.y = target_steer * 0.38
	for k in wheel_pivots.keys():
		(wheel_pivots[k] as Node3D).rotate_x(-forward_speed * delta / 0.34)


func get_planar_velocity() -> Vector3:
	var fwd := Vector3(-sin(yaw_angle), 0.0, -cos(yaw_angle)).normalized()
	return fwd * forward_speed


func apply_collision_response(_push: Vector3, _impulse: Vector3, _torque: float, _intensity: float, _contact: Vector3, _rub: float) -> void:
	# Authoritative position comes from remote peer; local car receives full SAT bounce!
	pass


func take_weapon_hit(_dmg: float, _impulse: Vector3, _spin: float, _stun: float) -> void:
	pass
