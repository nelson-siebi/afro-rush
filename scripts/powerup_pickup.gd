extends Area3D
class_name PowerupPickup

@export_enum("NITRO", "SHIELD", "SHOCKWAVE", "LIGHTNING", "MINE") var powerup_type: String = "NITRO"
@export var respawn_time: float = 4.0

var ring_mesh: MeshInstance3D
var core_mesh: MeshInstance3D
var light: OmniLight3D
var is_active: bool = true
var base_y: float = 0.0
var time_acc: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	base_y = position.y

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.75
	col.shape = sphere
	add_child(col)

	var color := _get_color()

	# Blur-style glowing holographic outer torus ring standing upright on the road!
	ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.62
	torus.outer_radius = 0.78
	ring_mesh.mesh = torus
	ring_mesh.rotation_degrees = Vector3(90, 0, 0)
	add_child(ring_mesh)

	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	rmat.emission_enabled = true
	rmat.emission = color
	rmat.emission_energy_multiplier = 3.2
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mesh.material_override = rmat

	core_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.48, 0.48, 0.12)
	core_mesh.mesh = box
	core_mesh.rotation_degrees = Vector3(0, 0, 45)
	core_mesh.material_override = rmat
	add_child(core_mesh)

	light = OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.6
	light.omni_range = 6.5
	add_child(light)

	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if not is_active:
		return
	time_acc += delta
	core_mesh.rotate_y(delta * 2.4)
	position.y = base_y + sin(time_acc * 3.0) * 0.14


func _get_color() -> Color:
	match powerup_type:
		"NITRO":
			return Color(1.0, 0.55, 0.15)
		"SHIELD":
			return Color(0.2, 0.95, 0.55)
		"SHOCKWAVE":
			return Color(0.95, 0.35, 0.95)
		"LIGHTNING":
			return Color(0.25, 0.82, 1.0)
		"MINE":
			return Color(1.0, 0.2, 0.25)
	return Color.WHITE


func _on_body_entered(body: Node3D) -> void:
	if not is_active:
		return
	if body.has_method("collect_powerup"):
		if body.collect_powerup(powerup_type):
			is_active = false
			ring_mesh.visible = false
			core_mesh.visible = false
			light.visible = false
			await get_tree().create_timer(respawn_time).timeout
			is_active = true
			ring_mesh.visible = true
			core_mesh.visible = true
			light.visible = true
