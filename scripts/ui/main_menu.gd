extends Node3D

const CarDatabase = preload("res://scripts/data/car_database.gd")
const TrackDatabase = preload("res://scripts/data/track_database.gd")
const LuzorTheme = preload("res://scripts/ui/luzor_theme.gd")
const HARBOR_HDRI := preload("res://assets/hdri/douala_harbor_2k.hdr")
const MUSIC_LOOP := preload("res://assets/audio/music/race_loop_afro.wav")
const SFX_CLICK := preload("res://assets/audio/packs/ui_countdown/click_002.ogg")
const SFX_CONFIRM := preload("res://assets/audio/packs/ui_countdown/confirmation_002.ogg")

const PAINT_SWATCHES := [
	{"name": "Rouge Douala", "color": Color(0.86, 0.12, 0.14)},
	{"name": "Or Solaire", "color": Color(0.95, 0.62, 0.08)},
	{"name": "Émeraude", "color": Color(0.06, 0.68, 0.36)},
	{"name": "Bleu Wouri", "color": Color(0.08, 0.34, 0.82)},
	{"name": "Carbone", "color": Color(0.11, 0.12, 0.15)},
	{"name": "Blanc Perle", "color": Color(0.88, 0.90, 0.92)},
	{"name": "Violet Néon", "color": Color(0.56, 0.12, 0.86)},
]

enum Page { HOME, CIRCUITS, GARAGE, PROFILE, SETTINGS }

var turntable: Node3D
var showroom_car: Node3D
var cam_pivot: Node3D
var camera: Camera3D
var ui_sfx: AudioStreamPlayer
var music_player: AudioStreamPlayer

var current_page: Page = Page.HOME
var cam_yaw: float = 0.55
var cam_dist: float = 6.2
var cam_height: float = 1.75
var is_dragging: bool = false
var preview_car_id: String = "kora_swift"

# UI Shell
var ui_layer: CanvasLayer
var frosted_bg: ColorRect
var nav_tabs: Dictionary = {}
var pages: Dictionary = {}
var header_level_lbl: Label
var header_coins_lbl: Label
var header_fans_lbl: Label

# Home Page refs
var home_summary_lbl: Label

# Circuits Page refs
var circuit_cards: Dictionary = {}
var day_btn: Button
var night_btn: Button

# Garage Page refs
var car_name_lbl: Label
var car_brand_lbl: Label
var stat_bars: Dictionary = {}
var action_btn: Button
var status_toast_lbl: Label

# Profile Page refs
var prof_stats_lbl: Label
var prof_records_lbl: Label
var prof_xp_bar: ProgressBar

# Settings Page refs
var music_val_lbl: Label
var sfx_val_lbl: Label
var assist_btn: Button
var sens_btn: Button
var fx_btn: Button
var fs_btn: Button


func _ready() -> void:
	get_tree().paused = false
	AudioUtils.setup_buses()
	GameState.apply_audio_settings()

	ui_sfx = AudioStreamPlayer.new()
	ui_sfx.bus = "SFX"
	ui_sfx.volume_db = -5.0
	add_child(ui_sfx)

	music_player = AudioUtils.make_loop_player(self, MUSIC_LOOP, "Music", -7.5)

	preview_car_id = GameState.equipped_car_id
	_build_3d_showroom()
	_build_ui_shell()
	_spawn_showroom_car(preview_car_id)
	_switch_page(Page.HOME, false)

	if not GameState.intro_shown:
		GameState.intro_shown = true
		_play_studio_intro()


func _process(delta: float) -> void:
	if not is_dragging:
		var rot_spd := 0.24 if current_page == Page.HOME else (0.15 if current_page == Page.GARAGE else 0.10)
		cam_yaw += delta * rot_spd

	var target_dist := 6.3
	var target_h := 1.72
	var look_x := 0.85
	match current_page:
		Page.HOME:
			target_dist = 6.2; target_h = 1.65; look_x = 1.15
		Page.GARAGE:
			target_dist = 5.4; target_h = 1.62; look_x = 0.45
		Page.CIRCUITS, Page.PROFILE, Page.SETTINGS:
			target_dist = 7.0; target_h = 2.15; look_x = 0.0

	cam_dist = lerpf(cam_dist, target_dist, minf(1.0, delta * 4.5))
	cam_height = lerpf(cam_height, target_h, minf(1.0, delta * 4.5))
	if cam_pivot and camera:
		cam_pivot.rotation.y = cam_yaw
		camera.position = Vector3(0.0, cam_height, cam_dist)
		camera.look_at(Vector3(look_x, 0.68, 0.0), Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if current_page == Page.GARAGE or current_page == Page.HOME:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			is_dragging = event.pressed
		elif event is InputEventMouseMotion and is_dragging:
			cam_yaw -= event.relative.x * 0.008


func _build_3d_showroom() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = HARBOR_HDRI
	sky_mat.energy_multiplier = 0.66
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.94
	env.glow_enabled = true
	env.glow_intensity = 0.48
	env.glow_bloom = 0.12
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, -125, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.65
	sun.shadow_enabled = true
	add_child(sun)

	var rim_light := OmniLight3D.new()
	rim_light.position = Vector3(-3.8, 2.8, -3.5)
	rim_light.light_color = LuzorTheme.COL_CYAN
	rim_light.light_energy = 6.0
	rim_light.omni_range = 15.0
	add_child(rim_light)

	var warm_light := OmniLight3D.new()
	warm_light.position = Vector3(4.2, 2.4, 3.2)
	warm_light.light_color = LuzorTheme.COL_ORANGE
	warm_light.light_energy = 5.5
	warm_light.omni_range = 15.0
	add_child(warm_light)

	var floor_m := MeshInstance3D.new()
	var fp := PlaneMesh.new()
	fp.size = Vector2(95, 95)
	floor_m.mesh = fp
	floor_m.position = Vector3(0, -0.18, 0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.05, 0.06, 0.09)
	fmat.metallic = 0.50
	fmat.roughness = 0.16
	floor_m.material_override = fmat
	add_child(floor_m)

	turntable = Node3D.new()
	add_child(turntable)

	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 3.45
	cyl.bottom_radius = 3.75
	cyl.height = 0.20
	cyl.radial_segments = 48
	disc.mesh = cyl
	disc.position = Vector3(0, -0.10, 0)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.09, 0.11, 0.16)
	dmat.metallic = 0.80
	dmat.roughness = 0.20
	disc.material_override = dmat
	turntable.add_child(disc)

	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 3.40
	tor.outer_radius = 3.55
	tor.rings = 48
	rim.mesh = tor
	rim.position = Vector3(0, 0.01, 0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = LuzorTheme.COL_CYAN
	rim.material_override = rmat
	turntable.add_child(rim)

	cam_pivot = Node3D.new()
	add_child(cam_pivot)
	camera = Camera3D.new()
	camera.fov = 48.0
	camera.current = true
	cam_pivot.add_child(camera)


func _spawn_showroom_car(car_id: String) -> void:
	if showroom_car and is_instance_valid(showroom_car):
		showroom_car.queue_free()
	var spec: Dictionary = CarDatabase.get_car(car_id)
	var col: Color = GameState.get_car_color(car_id)
	var mpath: String = str(spec.get("model", "res://assets/car/sport_car.glb"))
	var built := CarMeshFactory.build_car_visuals(col, false, mpath)
	showroom_car = built["root"]
	showroom_car.position = Vector3(0, 0.02, 0)
	turntable.add_child(showroom_car)


func _build_ui_shell() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	# Full-screen GPU Frosted Glass backdrop (enabled cleanly on full-page screens: Circuits, Profile, Settings)
	frosted_bg = LuzorTheme.make_frosted_backdrop()
	frosted_bg.visible = false
	ui_layer.add_child(frosted_bg)

	# PERSISTENT TOP NAVIGATION BAR (LUZOR • NELSIUS STUDIO + 5 Tabs + Wallet)
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.offset_left = 24
	top_bar.offset_right = -24
	top_bar.offset_top = 16
	top_bar.offset_bottom = 82
	top_bar.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_CYAN, 0.72, 12, 14))
	ui_layer.add_child(top_bar)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 18)
	top_bar.add_child(th)

	var brand_v := VBoxContainer.new()
	brand_v.alignment = BoxContainer.ALIGNMENT_CENTER
	th.add_child(brand_v)

	var b_title := Label.new()
	b_title.text = "LUZOR"
	b_title.add_theme_font_size_override("font_size", 28)
	b_title.add_theme_color_override("font_color", Color.WHITE)
	brand_v.add_child(b_title)

	var b_sub := Label.new()
	b_sub.text = "NELSIUS STUDIO"
	b_sub.add_theme_font_size_override("font_size", 10)
	b_sub.add_theme_color_override("font_color", LuzorTheme.COL_CYAN)
	brand_v.add_child(b_sub)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	th.add_child(tab_row)

	var tab_defs := [
		[Page.HOME, "ACCUEIL"],
		[Page.CIRCUITS, "CIRCUITS"],
		[Page.GARAGE, "GARAGE 3D"],
		[Page.PROFILE, "PROFIL"],
		[Page.SETTINGS, "PARAMÈTRES"],
	]
	for td in tab_defs:
		var tb := LuzorTheme.make_nav_tab(td[1])
		tb.pressed.connect(_switch_page.bind(td[0], true))
		tab_row.add_child(tb)
		nav_tabs[td[0]] = tb

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(sp)

	header_level_lbl = Label.new()
	header_level_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_level_lbl.add_theme_font_size_override("font_size", 14)
	header_level_lbl.add_theme_color_override("font_color", Color.WHITE)
	th.add_child(header_level_lbl)

	header_coins_lbl = Label.new()
	header_coins_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_coins_lbl.add_theme_font_size_override("font_size", 15)
	header_coins_lbl.add_theme_color_override("font_color", LuzorTheme.COL_GOLD)
	th.add_child(header_coins_lbl)

	header_fans_lbl = Label.new()
	header_fans_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_fans_lbl.add_theme_font_size_override("font_size", 14)
	header_fans_lbl.add_theme_color_override("font_color", LuzorTheme.COL_EMERALD)
	th.add_child(header_fans_lbl)

	# Build each dedicated full-screen page cleanly!
	pages[Page.HOME] = _build_page_home()
	pages[Page.CIRCUITS] = _build_page_circuits()
	pages[Page.GARAGE] = _build_page_garage()
	pages[Page.PROFILE] = _build_page_profile()
	pages[Page.SETTINGS] = _build_page_settings()

	for p in pages.values():
		ui_layer.add_child(p)

	# Subtle studio footer
	var foot := Label.new()
	foot.anchor_left = 0.0; foot.anchor_right = 1.0
	foot.anchor_top = 1.0; foot.anchor_bottom = 1.0
	foot.offset_top = -24; foot.offset_bottom = -4
	foot.offset_left = 28; foot.offset_right = -28
	foot.text = "LUZOR • Développé par NELSIUS STUDIO  |  Glissez la souris sur l'Accueil ou le Garage pour tourner autour du véhicule"
	foot.add_theme_font_size_override("font_size", 11)
	foot.add_theme_color_override("font_color", Color(0.65, 0.75, 0.86, 0.72))
	ui_layer.add_child(foot)


func _make_page_root() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_top = 96
	c.offset_bottom = -28
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.visible = false
	return c


# ==============================================================================
# PAGE 1 : ACCUEIL (Clean Cinematic Hero over 3D Showroom — Zero Clutter!)
# ==============================================================================
func _build_page_home() -> Control:
	var root := _make_page_root()

	var hero := PanelContainer.new()
	hero.anchor_top = 0.5; hero.anchor_bottom = 0.5
	hero.offset_left = 36; hero.offset_right = 430
	hero.offset_top = -175; hero.offset_bottom = 185
	hero.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_ORANGE, 0.66, 18, 24))
	root.add_child(hero)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	hero.add_child(v)

	var tag := Label.new()
	tag.text = "NELSIUS STUDIO PRÉSENTE"
	tag.add_theme_font_size_override("font_size", 11)
	tag.add_theme_color_override("font_color", LuzorTheme.COL_CYAN)
	v.add_child(tag)

	var big := Label.new()
	big.text = "LUZOR"
	big.add_theme_font_size_override("font_size", 46)
	big.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(big)

	v.add_child(LuzorTheme.make_accent_line(LuzorTheme.COL_ORANGE))

	home_summary_lbl = Label.new()
	home_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	home_summary_lbl.add_theme_font_size_override("font_size", 13)
	home_summary_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
	v.add_child(home_summary_lbl)

	var b_play := LuzorTheme.make_button("▶  COURSE RAPIDE", LuzorTheme.COL_ORANGE, Vector2(340, 56), 20)
	b_play.pressed.connect(_on_play_pressed)
	v.add_child(b_play)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)

	var b_circ := LuzorTheme.make_button("🌍 CIRCUITS", LuzorTheme.COL_CYAN, Vector2(165, 44), 14)
	b_circ.pressed.connect(_switch_page.bind(Page.CIRCUITS, true))
	row.add_child(b_circ)

	var b_gar := LuzorTheme.make_button("🔧 GARAGE 3D", LuzorTheme.COL_EMERALD, Vector2(165, 44), 14)
	b_gar.pressed.connect(_switch_page.bind(Page.GARAGE, true))
	row.add_child(b_gar)

	var b_quit := LuzorTheme.make_button("QUITTER LE JEU", Color(0.55, 0.20, 0.24), Vector2(340, 38), 13)
	b_quit.pressed.connect(_on_quit_pressed)
	v.add_child(b_quit)

	return root


# ==============================================================================
# PAGE 2 : CIRCUITS (Dedicated Full-Page Circuit & Day/Night Selector)
# ==============================================================================
func _build_page_circuits() -> Control:
	var root := _make_page_root()

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 40; vbox.offset_right = -40
	vbox.offset_top = 12; vbox.offset_bottom = -16
	vbox.add_theme_constant_override("separation", 18)
	root.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "SÉLECTION DU CIRCUIT"
	hdr.add_theme_font_size_override("font_size", 26)
	hdr.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(hdr)

	var cards_row := HBoxContainer.new()
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_row.add_theme_constant_override("separation", 18)
	vbox.add_child(cards_row)

	for t in TrackDatabase.TRACKS:
		var tid: String = t["id"]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_CYAN, 0.62, 16, 20))
		cards_row.add_child(card)
		circuit_cards[tid] = card

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 10)
		card.add_child(cv)

		var reg := Label.new()
		reg.text = str(t["region"]).to_upper()
		reg.add_theme_font_size_override("font_size", 11)
		reg.add_theme_color_override("font_color", LuzorTheme.COL_CYAN)
		cv.add_child(reg)

		var nm := Label.new()
		nm.text = t["name"]
		nm.add_theme_font_size_override("font_size", 24)
		nm.add_theme_color_override("font_color", Color.WHITE)
		cv.add_child(nm)

		cv.add_child(LuzorTheme.make_accent_line(LuzorTheme.COL_ORANGE))

		var sub := Label.new()
		sub.text = t["subtitle"]
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sub.add_theme_font_size_override("font_size", 13)
		sub.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		cv.add_child(sub)

		var meta := Label.new()
		meta.text = "Difficulté : %s  •  %d Tours" % [t["difficulty"], int(t["laps"])]
		meta.add_theme_font_size_override("font_size", 13)
		meta.add_theme_color_override("font_color", LuzorTheme.COL_GOLD)
		cv.add_child(meta)

		var sel_b := LuzorTheme.make_button("CHOISIR CE CIRCUIT", LuzorTheme.COL_CYAN, Vector2(0, 44), 14)
		sel_b.pressed.connect(_on_select_track.bind(tid))
		cv.add_child(sel_b)

	# Bottom Atmosphere + Launch Bar
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_ORANGE, 0.70, 14, 14))
	vbox.add_child(bar)

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 14)
	bar.add_child(bh)

	var atm_lbl := Label.new()
	atm_lbl.text = "AMBIANCE :"
	atm_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	atm_lbl.add_theme_font_size_override("font_size", 14)
	bh.add_child(atm_lbl)

	day_btn = LuzorTheme.make_button("☀ JOUR / COUCHANT", LuzorTheme.COL_GOLD, Vector2(195, 44), 14)
	day_btn.pressed.connect(_on_set_time_of_day.bind("DAY"))
	bh.add_child(day_btn)

	night_btn = LuzorTheme.make_button("🌙 NUIT NÉON", LuzorTheme.COL_CYAN, Vector2(175, 44), 14)
	night_btn.pressed.connect(_on_set_time_of_day.bind("NIGHT"))
	bh.add_child(night_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(sp)

	var go_b := LuzorTheme.make_button("▶  LANCER LA COURSE", LuzorTheme.COL_ORANGE, Vector2(260, 48), 18)
	go_b.pressed.connect(_on_play_pressed)
	bh.add_child(go_b)

	return root


# ==============================================================================
# PAGE 3 : GARAGE 3D (Interactive 360° Showroom + 8 GDD Cars + Paint Studio)
# ==============================================================================
func _build_page_garage() -> Control:
	var root := _make_page_root()

	var spec_box := PanelContainer.new()
	spec_box.anchor_left = 1.0; spec_box.anchor_right = 1.0
	spec_box.anchor_top = 0.0; spec_box.anchor_bottom = 1.0
	spec_box.offset_left = -380; spec_box.offset_right = -28
	spec_box.offset_top = 8; spec_box.offset_bottom = -114
	spec_box.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_ORANGE, 0.74, 16, 20))
	root.add_child(spec_box)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 9)
	spec_box.add_child(sv)

	car_name_lbl = Label.new()
	car_name_lbl.add_theme_font_size_override("font_size", 24)
	car_name_lbl.add_theme_color_override("font_color", Color.WHITE)
	sv.add_child(car_name_lbl)

	car_brand_lbl = Label.new()
	car_brand_lbl.add_theme_font_size_override("font_size", 13)
	car_brand_lbl.add_theme_color_override("font_color", LuzorTheme.COL_GOLD)
	sv.add_child(car_brand_lbl)

	sv.add_child(LuzorTheme.make_accent_line(LuzorTheme.COL_ORANGE))

	var stat_defs := [
		["speed", "Vitesse Max"],
		["accel", "Accélération"],
		["handling", "Maniabilité"],
		["resistance", "Résistance"],
		["nitro", "Nitro"],
	]
	for sd in stat_defs:
		var row := HBoxContainer.new()
		sv.add_child(row)
		var lbl := Label.new()
		lbl.text = sd[1]
		lbl.custom_minimum_size = Vector2(115, 0)
		lbl.add_theme_font_size_override("font_size", 13)
		row.add_child(lbl)
		var bar := ProgressBar.new()
		bar.max_value = 10.0
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(140, 12)
		row.add_child(bar)
		stat_bars[sd[0]] = bar

	var paint_lbl := Label.new()
	paint_lbl.text = "PEINTURE CARROSSERIE"
	paint_lbl.add_theme_font_size_override("font_size", 11)
	paint_lbl.add_theme_color_override("font_color", LuzorTheme.COL_CYAN)
	sv.add_child(paint_lbl)

	var swatch_row := HBoxContainer.new()
	swatch_row.add_theme_constant_override("separation", 8)
	sv.add_child(swatch_row)
	for sw in PAINT_SWATCHES:
		var sb := Button.new()
		sb.custom_minimum_size = Vector2(34, 28)
		sb.tooltip_text = sw["name"]
		var sst := StyleBoxFlat.new()
		sst.bg_color = sw["color"]
		sst.border_color = Color.WHITE
		sst.set_border_width_all(2)
		sst.set_corner_radius_all(6)
		sb.add_theme_stylebox_override("normal", sst)
		sb.add_theme_stylebox_override("hover", sst)
		sb.pressed.connect(_on_paint_selected.bind(sw["color"]))
		swatch_row.add_child(sb)

	action_btn = LuzorTheme.make_button("ÉQUIPER", LuzorTheme.COL_EMERALD, Vector2(0, 48), 16)
	action_btn.pressed.connect(_on_garage_action_pressed)
	sv.add_child(action_btn)

	status_toast_lbl = Label.new()
	status_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_toast_lbl.add_theme_font_size_override("font_size", 12)
	status_toast_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ORANGE)
	sv.add_child(status_toast_lbl)

	# Bottom 8-Car Selector Strip
	var strip_panel := PanelContainer.new()
	strip_panel.anchor_left = 0.0; strip_panel.anchor_right = 1.0
	strip_panel.anchor_top = 1.0; strip_panel.anchor_bottom = 1.0
	strip_panel.offset_left = 26; strip_panel.offset_right = -26
	strip_panel.offset_top = -96; strip_panel.offset_bottom = -8
	strip_panel.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_CYAN, 0.72, 14, 12))
	root.add_child(strip_panel)

	var strip_h := HBoxContainer.new()
	strip_h.alignment = BoxContainer.ALIGNMENT_CENTER
	strip_h.add_theme_constant_override("separation", 8)
	strip_panel.add_child(strip_h)

	for c in CarDatabase.CARS:
		var cid: String = c["id"]
		var cb := LuzorTheme.make_button("%s\nClasse %s" % [c["name"], c["car_class"]], c["color"], Vector2(138, 56), 12)
		cb.pressed.connect(_on_car_selected.bind(cid))
		strip_h.add_child(cb)

	return root


# ==============================================================================
# PAGE 4 : PROFIL (Dedicated Driver License, Career Stats & Track Records)
# ==============================================================================
func _build_page_profile() -> Control:
	var root := _make_page_root()

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 48; hbox.offset_right = -48
	hbox.offset_top = 24; hbox.offset_bottom = -32
	hbox.add_theme_constant_override("separation", 24)
	root.add_child(hbox)

	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_EMERALD, 0.68, 16, 24))
	hbox.add_child(left)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 14)
	left.add_child(lv)

	var lt := Label.new()
	lt.text = "LICENCE PILOTE LUZOR"
	lt.add_theme_font_size_override("font_size", 22)
	lt.add_theme_color_override("font_color", LuzorTheme.COL_EMERALD)
	lv.add_child(lt)
	lv.add_child(LuzorTheme.make_accent_line(LuzorTheme.COL_EMERALD))

	prof_xp_bar = ProgressBar.new()
	prof_xp_bar.custom_minimum_size = Vector2(0, 14)
	prof_xp_bar.show_percentage = false
	lv.add_child(prof_xp_bar)

	prof_stats_lbl = Label.new()
	prof_stats_lbl.add_theme_font_size_override("font_size", 16)
	prof_stats_lbl.add_theme_color_override("font_color", Color.WHITE)
	lv.add_child(prof_stats_lbl)

	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_GOLD, 0.68, 16, 24))
	hbox.add_child(right)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 14)
	right.add_child(rv)

	var rt := Label.new()
	rt.text = "RECORDS PAR CIRCUIT"
	rt.add_theme_font_size_override("font_size", 22)
	rt.add_theme_color_override("font_color", LuzorTheme.COL_GOLD)
	rv.add_child(rt)
	rv.add_child(LuzorTheme.make_accent_line(LuzorTheme.COL_GOLD))

	prof_records_lbl = Label.new()
	prof_records_lbl.add_theme_font_size_override("font_size", 16)
	prof_records_lbl.add_theme_color_override("font_color", Color.WHITE)
	rv.add_child(prof_records_lbl)

	return root


# ==============================================================================
# PAGE 5 : PARAMÈTRES (Full-Page 3-Column Configuration — No Tiny Popups!)
# ==============================================================================
func _build_page_settings() -> Control:
	var root := _make_page_root()

	var main_v := VBoxContainer.new()
	main_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_v.offset_left = 42; main_v.offset_right = -42
	main_v.offset_top = 16; main_v.offset_bottom = -24
	main_v.add_theme_constant_override("separation", 18)
	root.add_child(main_v)

	var tit := Label.new()
	tit.text = "CONFIGURATION SYSTÈME — LUZOR"
	tit.add_theme_font_size_override("font_size", 24)
	tit.add_theme_color_override("font_color", Color.WHITE)
	main_v.add_child(tit)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 20)
	main_v.add_child(cols)

	# COLUMN 1: AUDIO
	var c1 := PanelContainer.new()
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c1.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_CYAN, 0.66, 16, 22))
	cols.add_child(c1)
	var v1 := VBoxContainer.new()
	v1.add_theme_constant_override("separation", 14)
	c1.add_child(v1)
	var h1 := Label.new()
	h1.text = "AUDIO"
	h1.add_theme_font_size_override("font_size", 18)
	h1.add_theme_color_override("font_color", LuzorTheme.COL_CYAN)
	v1.add_child(h1)
	v1.add_child(LuzorTheme.make_accent_line(LuzorTheme.COL_CYAN))

	var mr := HBoxContainer.new()
	v1.add_child(mr)
	var ml := Label.new(); ml.text = "Musique"; ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL; mr.add_child(ml)
	music_val_lbl = Label.new(); music_val_lbl.add_theme_color_override("font_color", LuzorTheme.COL_CYAN); mr.add_child(music_val_lbl)
	var m_sl := LuzorTheme.make_slider(GameState.music_volume, LuzorTheme.COL_CYAN)
	m_sl.value_changed.connect(_on_music_vol_changed)
	v1.add_child(m_sl)

	var fxr := HBoxContainer.new()
	v1.add_child(fxr)
	var fxl := Label.new(); fxl.text = "Moteur & Effets"; fxl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; fxr.add_child(fxl)
	sfx_val_lbl = Label.new(); sfx_val_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ORANGE); fxr.add_child(sfx_val_lbl)
	var fx_sl := LuzorTheme.make_slider(GameState.sfx_volume, LuzorTheme.COL_ORANGE)
	fx_sl.value_changed.connect(_on_sfx_vol_changed)
	v1.add_child(fx_sl)

	# COLUMN 2: PILOTAGE & CAMÉRA
	var c2 := PanelContainer.new()
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c2.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_ORANGE, 0.66, 16, 22))
	cols.add_child(c2)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 14)
	c2.add_child(v2)
	var h2 := Label.new()
	h2.text = "PILOTAGE & CAMÉRA"
	h2.add_theme_font_size_override("font_size", 18)
	h2.add_theme_color_override("font_color", LuzorTheme.COL_ORANGE)
	v2.add_child(h2)
	v2.add_child(LuzorTheme.make_accent_line(LuzorTheme.COL_ORANGE))

	assist_btn = LuzorTheme.make_button("", LuzorTheme.COL_EMERALD, Vector2(0, 44), 14)
	assist_btn.pressed.connect(_on_toggle_assist)
	v2.add_child(assist_btn)

	sens_btn = LuzorTheme.make_button("", LuzorTheme.COL_ORANGE, Vector2(0, 44), 14)
	sens_btn.pressed.connect(_on_cycle_sensitivity)
	v2.add_child(sens_btn)

	fx_btn = LuzorTheme.make_button("", LuzorTheme.COL_CYAN, Vector2(0, 44), 14)
	fx_btn.pressed.connect(_on_toggle_speed_fx)
	v2.add_child(fx_btn)

	# COLUMN 3: AFFICHAGE & STUDIO
	var c3 := PanelContainer.new()
	c3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c3.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(LuzorTheme.COL_EMERALD, 0.66, 16, 22))
	cols.add_child(c3)
	var v3 := VBoxContainer.new()
	v3.add_theme_constant_override("separation", 14)
	c3.add_child(v3)
	var h3 := Label.new()
	h3.text = "AFFICHAGE & STUDIO"
	h3.add_theme_font_size_override("font_size", 18)
	h3.add_theme_color_override("font_color", LuzorTheme.COL_EMERALD)
	v3.add_child(h3)
	v3.add_child(LuzorTheme.make_accent_line(LuzorTheme.COL_EMERALD))

	fs_btn = LuzorTheme.make_button("", LuzorTheme.COL_EMERALD, Vector2(0, 44), 14)
	fs_btn.pressed.connect(_on_toggle_fullscreen)
	v3.add_child(fs_btn)

	var cred := Label.new()
	cred.text = "LUZOR • Edition Prototype AAA\nCréé par NELSIUS STUDIO\n\nCommandes :\nZQSD / Flèches : Conduire\nEspace : Drift • Shift : Nitro\nE : Pouvoir • V : Tir Arrière\n1/2/3 ou Tab : Slot • X : Jeter"
	cred.add_theme_font_size_override("font_size", 12)
	cred.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	v3.add_child(cred)

	return root


func _play_studio_intro() -> void:
	var splash := ColorRect.new()
	splash.set_anchors_preset(Control.PRESET_FULL_RECT)
	splash.color = Color(0.02, 0.03, 0.06, 1.0)
	ui_layer.add_child(splash)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	splash.add_child(cc)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	cc.add_child(vb)

	var st_lbl := Label.new()
	st_lbl.text = "NELSIUS STUDIO PRÉSENTE"
	st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st_lbl.add_theme_font_size_override("font_size", 16)
	st_lbl.add_theme_color_override("font_color", LuzorTheme.COL_CYAN)
	vb.add_child(st_lbl)

	var g_lbl := Label.new()
	g_lbl.text = "LUZOR"
	g_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g_lbl.add_theme_font_size_override("font_size", 76)
	g_lbl.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(g_lbl)

	var tw := create_tween()
	tw.tween_interval(1.1)
	tw.tween_property(splash, "modulate:a", 0.0, 0.65)
	tw.chain().tween_callback(splash.queue_free)


func _switch_page(page: Page, play_sound: bool = true) -> void:
	if play_sound:
		_play_ui_sfx(SFX_CLICK)
	current_page = page
	for k in pages.keys():
		(pages[k] as Control).visible = (k == page)
	for k in nav_tabs.keys():
		LuzorTheme.set_nav_tab_active(nav_tabs[k] as Button, k == page)

	# Full frosted-glass backdrop ONLY on full-page data views (keeps Home & Garage 3D crystal clear!)
	frosted_bg.visible = (page == Page.CIRCUITS or page == Page.PROFILE or page == Page.SETTINGS)

	if page == Page.GARAGE:
		preview_car_id = GameState.equipped_car_id
		_spawn_showroom_car(preview_car_id)
		_refresh_garage_info()
	else:
		_spawn_showroom_car(GameState.equipped_car_id)

	_refresh_header()
	_refresh_home_summary()
	_refresh_circuits_page()
	_refresh_profile_page()
	_refresh_settings_page()


func _play_ui_sfx(s: AudioStream) -> void:
	if ui_sfx and s:
		ui_sfx.stream = s
		ui_sfx.play()


func _refresh_header() -> void:
	header_level_lbl.text = "NIV. %d • %s" % [GameState.level, GameState.player_name]
	header_coins_lbl.text = "%d PIÈCES" % GameState.coins
	header_fans_lbl.text = "★ %d FANS" % GameState.fans


func _refresh_home_summary() -> void:
	var c_spec: Dictionary = GameState.get_equipped_car_spec()
	var t_spec: Dictionary = TrackDatabase.get_track(GameState.selected_track_id)
	var tod := "Nuit Néon" if GameState.selected_time_of_day == "NIGHT" else "Jour / Couchant"
	home_summary_lbl.text = "Voiture équipée : %s (Classe %s)\nCircuit prêt : %s • %s" % [c_spec["name"], c_spec["car_class"], t_spec["name"], tod]


func _refresh_circuits_page() -> void:
	for tid in circuit_cards.keys():
		var is_sel: bool = (tid == GameState.selected_track_id)
		var card: PanelContainer = circuit_cards[tid]
		var col := LuzorTheme.COL_ORANGE if is_sel else LuzorTheme.COL_CYAN
		card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(col, 0.78 if is_sel else 0.56, 16, 20))
	day_btn.modulate = Color.WHITE if GameState.selected_time_of_day == "DAY" else Color(0.6, 0.65, 0.72)
	night_btn.modulate = Color.WHITE if GameState.selected_time_of_day == "NIGHT" else Color(0.6, 0.65, 0.72)


func _refresh_garage_info() -> void:
	var spec: Dictionary = CarDatabase.get_car(preview_car_id)
	car_name_lbl.text = spec["name"]
	car_brand_lbl.text = "%s  •  CLASSE %s" % [spec["brand"], spec["car_class"]]
	for key in stat_bars.keys():
		(stat_bars[key] as ProgressBar).value = float(spec.get(key, 5))
	status_toast_lbl.text = ""
	if preview_car_id == GameState.equipped_car_id:
		action_btn.text = "✓  VOITURE ÉQUIPÉE"
	elif GameState.is_car_owned(preview_car_id):
		action_btn.text = "ÉQUIPER CETTE VOITURE"
	else:
		action_btn.text = "ACHETER (%d PIÈCES)" % int(spec["price"])


func _refresh_profile_page() -> void:
	var next_xp := GameState.xp_for_next_level(GameState.level)
	prof_xp_bar.max_value = float(next_xp)
	prof_xp_bar.value = float(GameState.xp)
	var wr := int(round(100.0 * float(GameState.wins) / maxf(1.0, float(GameState.races_completed))))
	prof_stats_lbl.text = "Pilote : %s\nNiveau : %d  (%d / %d XP)\n\nCourses terminées : %d\nVictoires : %d (%d%%)\nGarage : %d / %d voitures\nPièces : %d  •  Fans : ★ %d" % [
		GameState.player_name, GameState.level, GameState.xp, next_xp,
		GameState.races_completed, GameState.wins, wr,
		GameState.owned_cars.size(), CarDatabase.CARS.size(),
		GameState.coins, GameState.fans,
	]
	var lines: Array[String] = []
	for t in TrackDatabase.TRACKS:
		var tid: String = t["id"]
		if GameState.best_times.has(tid):
			var sec: float = float(GameState.best_times[tid])
			lines.append("• %s : %02d:%05.2f" % [t["name"], int(sec / 60.0), fmod(sec, 60.0)])
		else:
			lines.append("• %s : Aucun record" % t["name"])
	prof_records_lbl.text = "\n\n".join(lines)


func _refresh_settings_page() -> void:
	music_val_lbl.text = "%d%%" % int(round(GameState.music_volume * 100.0))
	sfx_val_lbl.text = "%d%%" % int(round(GameState.sfx_volume * 100.0))
	assist_btn.text = "AIDE DIRECTION : ● ACTIVÉE" if GameState.steer_assist else "AIDE DIRECTION : ○ DÉSACTIVÉE"
	var s_txt := "DOUCE" if GameState.steer_sensitivity < 0.9 else ("NERVEUSE" if GameState.steer_sensitivity > 1.1 else "NORMALE")
	sens_btn.text = "SENSIBILITÉ VOLANT : %s" % s_txt
	fx_btn.text = "EFFETS VITESSE HUD : ● ACTIVÉS" if GameState.speed_fx_enabled else "EFFETS VITESSE HUD : ○ DÉSACTIVÉS"
	fs_btn.text = "MODE ÉCRAN : PLEIN ÉCRAN" if GameState.fullscreen else "MODE ÉCRAN : FENÊTRÉ"


func _on_select_track(tid: String) -> void:
	_play_ui_sfx(SFX_CONFIRM)
	GameState.selected_track_id = tid
	var t_spec: Dictionary = TrackDatabase.get_track(tid)
	GameState.selected_time_of_day = t_spec["default_time"]
	GameState.save_profile()
	_refresh_circuits_page()
	_refresh_home_summary()


func _on_set_time_of_day(tod: String) -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.selected_time_of_day = tod
	GameState.save_profile()
	_refresh_circuits_page()
	_refresh_home_summary()


func _on_car_selected(car_id: String) -> void:
	_play_ui_sfx(SFX_CLICK)
	preview_car_id = car_id
	_spawn_showroom_car(car_id)
	_refresh_garage_info()


func _on_paint_selected(col: Color) -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.set_car_color(preview_car_id, col)
	_spawn_showroom_car(preview_car_id)


func _on_garage_action_pressed() -> void:
	if preview_car_id == GameState.equipped_car_id:
		_play_ui_sfx(SFX_CLICK)
		return
	if GameState.is_car_owned(preview_car_id):
		GameState.equip_car(preview_car_id)
		_play_ui_sfx(SFX_CONFIRM)
		_refresh_garage_info()
		_refresh_home_summary()
	else:
		if GameState.buy_car(preview_car_id):
			_play_ui_sfx(SFX_CONFIRM)
			_refresh_header()
			_refresh_garage_info()
			_refresh_home_summary()
			status_toast_lbl.text = "Voiture achetée et équipée !"
		else:
			_play_ui_sfx(SFX_CLICK)
			status_toast_lbl.text = "Pas assez de pièces ! Gagne des courses."


func _on_music_vol_changed(val: float) -> void:
	GameState.music_volume = val
	GameState.apply_audio_settings()
	GameState.save_profile()
	_refresh_settings_page()


func _on_sfx_vol_changed(val: float) -> void:
	GameState.sfx_volume = val
	GameState.apply_audio_settings()
	GameState.save_profile()
	_refresh_settings_page()


func _on_toggle_assist() -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.steer_assist = not GameState.steer_assist
	GameState.save_profile()
	_refresh_settings_page()


func _on_cycle_sensitivity() -> void:
	_play_ui_sfx(SFX_CLICK)
	if GameState.steer_sensitivity < 0.9:
		GameState.steer_sensitivity = 1.0
	elif GameState.steer_sensitivity < 1.1:
		GameState.steer_sensitivity = 1.25
	else:
		GameState.steer_sensitivity = 0.75
	GameState.save_profile()
	_refresh_settings_page()


func _on_toggle_speed_fx() -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.speed_fx_enabled = not GameState.speed_fx_enabled
	GameState.save_profile()
	_refresh_settings_page()


func _on_toggle_fullscreen() -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.fullscreen = not GameState.fullscreen
	GameState.apply_display_settings()
	GameState.save_profile()
	_refresh_settings_page()


func _on_play_pressed() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()
