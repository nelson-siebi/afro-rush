extends RefCounted
class_name CarDatabase

# Modular GDD V1 Car Roster (afro-rush-gdd.md §3.1)
# Stats on 1..10 scale -> mapped cleanly into physical vehicle parameters
const CARS := [
	{
		"id": "kora_swift",
		"name": "Kora Swift",
		"brand": "Kora Motors",
		"car_class": "C",
		"speed": 5, "accel": 6, "handling": 8, "resistance": 5, "nitro": 6,
		"price": 0,
		"color": Color(0.86, 0.14, 0.16),
		"model": "res://assets/car/sport_car.glb",
	},
	{
		"id": "sahel_hatch_r",
		"name": "Sahel Hatch R",
		"brand": "Sahel Racing",
		"car_class": "C",
		"speed": 6, "accel": 7, "handling": 7, "resistance": 5, "nitro": 5,
		"price": 8000,
		"color": Color(0.08, 0.52, 0.32),
		"model": "res://assets/car/sport_car.glb",
	},
	{
		"id": "baobab_street",
		"name": "Baobab Street",
		"brand": "Baobab Performance",
		"car_class": "C",
		"speed": 6, "accel": 5, "handling": 6, "resistance": 8, "nitro": 5,
		"price": 10000,
		"color": Color(0.84, 0.44, 0.08),
		"model": "res://assets/car/armored_vehicle.glb",
	},
	{
		"id": "neon_kaze_86",
		"name": "Neon Kaze 86",
		"brand": "Neon Kaze",
		"car_class": "C",
		"speed": 7, "accel": 6, "handling": 8, "resistance": 4, "nitro": 6,
		"price": 15000,
		"color": Color(0.10, 0.72, 0.90),
		"model": "res://assets/car/sport_car.glb",
	},
	{
		"id": "vantor_gt_s",
		"name": "Vantor GT-S",
		"brand": "Vantor",
		"car_class": "B",
		"speed": 8, "accel": 7, "handling": 6, "resistance": 5, "nitro": 7,
		"price": 30000,
		"color": Color(0.11, 0.12, 0.14),
		"model": "res://assets/car/sport_car.glb",
	},
	{
		"id": "kora_thunder_v8",
		"name": "Kora Thunder V8",
		"brand": "Kora Motors",
		"car_class": "B",
		"speed": 9, "accel": 8, "handling": 4, "resistance": 7, "nitro": 6,
		"price": 40000,
		"color": Color(0.08, 0.30, 0.74),
		"model": "res://assets/car/armored_vehicle.glb",
	},
	{
		"id": "baobab_coupe_rs",
		"name": "Baobab Coupé RS",
		"brand": "Baobab Performance",
		"car_class": "B",
		"speed": 8, "accel": 8, "handling": 7, "resistance": 5, "nitro": 6,
		"price": 45000,
		"color": Color(0.88, 0.48, 0.06),
		"model": "res://assets/car/sport_car.glb",
	},
	{
		"id": "neon_kaze_spectre",
		"name": "Neon Kaze Spectre",
		"brand": "Neon Kaze",
		"car_class": "B",
		"speed": 8, "accel": 7, "handling": 8, "resistance": 4, "nitro": 8,
		"price": 50000,
		"color": Color(0.84, 0.86, 0.88),
		"model": "res://assets/car/sport_car.glb",
	},
]


static func get_car(car_id: String) -> Dictionary:
	for c in CARS:
		if c["id"] == car_id:
			return c
	return CARS[0]


static func to_physics_params(spec: Dictionary) -> Dictionary:
	var spd := float(spec.get("speed", 6))
	var acc := float(spec.get("accel", 6))
	var hnd := float(spec.get("handling", 7))
	var res := float(spec.get("resistance", 5))
	return {
		"max_speed_ms": lerpf(26.5, 31.2, (spd - 4.0) / 6.0),
		"engine_accel": lerpf(6.0, 7.8, (acc - 4.0) / 6.0),
		"max_lateral_g": lerpf(12.2, 15.2, (hnd - 4.0) / 6.0),
		"damage_mult": lerpf(1.15, 0.78, (res - 4.0) / 5.0),
	}
