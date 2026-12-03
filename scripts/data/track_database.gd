extends RefCounted
class_name TrackDatabase

# Modular Data-Driven Circuit Registry (GDD §2.6 — V1: 3 Circuits + Jour / Nuit Néon)
# Adding a new circuit later only requires adding one Dictionary entry here!
const TRACKS := [
	{
		"id": "douala_port",
		"name": "Port de Douala",
		"region": "Cameroun • Wouri",
		"subtitle": "Quais portuaires, grues géantes & grandes courbes rapides",
		"difficulty": "NORMAL",
		"theme": "HARBOR",
		"default_time": "DAY",
		"hdri": "res://assets/hdri/douala_harbor_2k.hdr",
		"music": "res://assets/audio/music/race_loop_afro.wav",
		"ambience": "res://assets/audio/ambience/harbor_ambience.wav",
		"music_title": "Douala Afro-Électro",
		"track_width": 21.0,
		"laps": 3,
		"ground_color": Color(0.58, 0.55, 0.50),
		"road_tint": Color(0.66, 0.65, 0.64),
		"barrier_style": "DOUALA_CURB",
		"has_split_route": true,
		"split_start_frac": 0.40,
		"split_end_frac": 0.53,
		"signs": [
			{"title": "NDOKOTI  ←  |  ↑  PORT DE DOUALA  |  →  AKWA", "bg": Color(0.05, 0.42, 0.22)},
			{"title": "PONT DU WOURI  ↑  2 km   •   BONABÉRI  →", "bg": Color(0.05, 0.42, 0.22)},
			{"title": "CARREFOUR NDOKOTI  •  RALENTIR VIRAGE", "bg": Color(0.08, 0.26, 0.62)},
		],
		"split_sign": "◄ VOIE RAPIDE (NDOKOTI)   |   VOIE BONUS (QUAIS) ►",
		"points": [
			Vector3(0, 0, 80),
			Vector3(0, 0, -140),
			Vector3(55, 0, -245),
			Vector3(165, 2.2, -265),
			Vector3(260, 2.2, -200),
			Vector3(285, 0, -85),
			Vector3(235, 0, 20),
			Vector3(260, 0, 125),
			Vector3(195, 0, 210),
			Vector3(80, 0, 210),
			Vector3(10, 0, 155),
		],
	},
	{
		"id": "tokyo_neon",
		"name": "Tokyo Néon",
		"region": "Japon • Expressway",
		"subtitle": "Autoroute urbaine lumineuse, enchaînement de virages rapides",
		"difficulty": "DIFFICILE",
		"theme": "NEON_CITY",
		"default_time": "NIGHT",
		"hdri": "res://assets/hdri/tokyo_night_2k.hdr",
		"music": "res://assets/audio/music/race_loop_tokyo.wav",
		"ambience": "res://assets/audio/ambience/tokyo_ambience.wav",
		"music_title": "Tokyo Néon Synthwave",
		"track_width": 20.0,
		"laps": 3,
		"ground_color": Color(0.10, 0.11, 0.16),
		"road_tint": Color(0.52, 0.56, 0.64),
		"barrier_style": "TOKYO_METAL",
		"has_split_route": true,
		"split_start_frac": 0.36,
		"split_end_frac": 0.49,
		"signs": [
			{"title": "SHIBUYA  ←  |  ↑  BAYSIDE EXPRESS  |  →  SHINJUKU", "bg": Color(0.04, 0.22, 0.56)},
			{"title": "TOKYO RING C1  •  SPEEDWAY ZONE", "bg": Color(0.06, 0.36, 0.26)},
			{"title": "RAINBOW BRIDGE  ↑  1.5 km", "bg": Color(0.04, 0.22, 0.56)},
		],
		"split_sign": "◄ VOIE EXPRESS C1   |   VOIE NÉON BONUS ►",
		"points": [
			Vector3(0, 0, 90),
			Vector3(0, 0, -150),
			Vector3(-65, 2.5, -260),
			Vector3(25, 4.0, -340),
			Vector3(155, 3.0, -310),
			Vector3(225, 0.5, -210),
			Vector3(150, 0.0, -110),
			Vector3(230, 0.0, 15),
			Vector3(185, 0.0, 155),
			Vector3(75, 0.0, 210),
			Vector3(0, 0.0, 165),
		],
	},
	{
		"id": "savane_nord",
		"name": "Savane du Nord",
		"region": "Afrique • Grand Canyon",
		"subtitle": "Pistes rapides à ciel ouvert, poussière dorée & courbes larges",
		"difficulty": "FACILE",
		"theme": "SAVANNA",
		"default_time": "DAY",
		"hdri": "res://assets/hdri/savane_sunset_2k.hdr",
		"music": "res://assets/audio/music/race_loop_savane.wav",
		"ambience": "res://assets/audio/ambience/savane_ambience.wav",
		"music_title": "Savane Percussions Rally",
		"track_width": 23.0,
		"laps": 3,
		"ground_color": Color(0.66, 0.44, 0.24),
		"road_tint": Color(0.88, 0.62, 0.40),
		"barrier_style": "SAVANNA_TIMBER",
		"has_split_route": false,
		"signs": [
			{"title": "SAVANE DU NORD  •  PISTE LATÉRITE", "bg": Color(0.45, 0.24, 0.10)},
			{"title": "COL DES ROCHERS  ↑  •  ATTENTION POUSSIÈRE", "bg": Color(0.56, 0.30, 0.10)},
			{"title": "GRAND CANYON  →  •  PISTE RAPIDE", "bg": Color(0.45, 0.24, 0.10)},
		],
		"points": [
			Vector3(0, 0, 85),
			Vector3(0, 0, -155),
			Vector3(75, 1.5, -260),
			Vector3(210, 4.5, -280),
			Vector3(320, 3.5, -180),
			Vector3(330, 1.0, -20),
			Vector3(270, 0.0, 130),
			Vector3(165, 0.0, 220),
			Vector3(45, 0.0, 195),
		],
	},
]


static func get_track(track_id: String) -> Dictionary:
	for t in TRACKS:
		if t["id"] == track_id:
			return t
	return TRACKS[0]


static func get_lighting_preset(theme: String, time_of_day: String) -> Dictionary:
	if time_of_day == "NIGHT":
		return {
			"sky_energy": 0.16,
			"exposure": 0.96,
			"sun_color": Color(0.42, 0.56, 0.92),
			"sun_energy": 0.42,
			"sun_rot": Vector3(-35.0, -110.0, 0.0),
			"fog_color": Color(0.06, 0.09, 0.18),
			"fog_density": 0.0022,
			"glow_intensity": 0.68,
			"glow_bloom": 0.18,
			"headlights_on": true,
		}
	elif theme == "SAVANNA":
		return {
			"sky_energy": 0.84,
			"exposure": 0.88,
			"sun_color": Color(1.0, 0.78, 0.50),
			"sun_energy": 1.58,
			"sun_rot": Vector3(-22.0, -148.0, 0.0),
			"fog_color": Color(0.88, 0.68, 0.46),
			"fog_density": 0.0018,
			"glow_intensity": 0.40,
			"glow_bloom": 0.08,
			"headlights_on": false,
		}
	return {
		"sky_energy": 0.74,
		"exposure": 0.86,
		"sun_color": Color(1.0, 0.86, 0.68),
		"sun_energy": 1.42,
		"sun_rot": Vector3(-26.0, -134.0, 0.0),
		"fog_color": Color(0.84, 0.74, 0.64),
		"fog_density": 0.0016,
		"glow_intensity": 0.38,
		"glow_bloom": 0.08,
		"headlights_on": false,
	}
