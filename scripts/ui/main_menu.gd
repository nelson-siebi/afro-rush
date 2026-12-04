extends Node3D

const CarDatabase = preload("res://scripts/data/car_database.gd")
const TrackDatabase = preload("res://scripts/data/track_database.gd")
const CareerDatabase = preload("res://scripts/data/career_database.gd")
const LuzorTheme = preload("res://scripts/ui/luzor_theme.gd")
const HARBOR_HDRI := preload("res://assets/hdri/douala_harbor_2k.hdr")
const MUSIC_LOOP := preload("res://assets/audio/music/race_loop_afro.wav")
const SFX_CLICK := preload("res://assets/audio/packs/ui_countdown/click_002.ogg")
const SFX_CONFIRM := preload("res://assets/audio/packs/ui_countdown/confirmation_002.ogg")
const LOGO_PATH := "res://assets/ui/luzor_logo.png"

const PAINT_SWATCHES := [
	{"name": "Rouge Douala", "color": Color(0.86, 0.12, 0.14)},
	{"name": "Or Solaire", "color": Color(0.92, 0.62, 0.10)},
	{"name": "Vert Luzor", "color": Color(0.10, 0.72, 0.30)},
	{"name": "Bleu Wouri", "color": Color(0.08, 0.34, 0.80)},
	{"name": "Carbone Mat", "color": Color(0.10, 0.11, 0.14)},
	{"name": "Blanc Perle", "color": Color(0.90, 0.92, 0.95)},
	{"name": "Anthracite", "color": Color(0.28, 0.32, 0.38)},
]
const LOADING_TIPS := [
	"ASTUCE : Appuyez sur V (ou B Manette) pour tirer une Orbe vers l'arrière et parer une attaque.",
	"ASTUCE : Maintenez ESPACE (ou A Manette) en virage pour déraper et charger votre jauge Nitro.",
	"ASTUCE : Le Bouclier vous protège des ondes de choc et des mines pendant 5 secondes.",
	"ASTUCE : Sur Douala Port et Tokyo Néon, surveillez les zones vertes pour emprunter le tracé alternatif.",
]

enum Page { HOME, CAREER, CIRCUITS, RACE_SETUP, LAN, ONLINE, GARAGE, PROFILE, SETTINGS }


class TrackPreviewMap extends Control:
	var track_spec: Dictionary = {}
	var anim_t: float = 0.0

	func set_track(spec: Dictionary) -> void:
		track_spec = spec
		queue_redraw()

	func _process(delta: float) -> void:
		if visible:
			anim_t = fmod(anim_t + delta * 0.14, 1.0)
			queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.03, 0.05, 0.08, 0.55), true)
		# Subtle technical blueprint grid
		var grid_col := Color(1.0, 1.0, 1.0, 0.04)
		for gx in range(0, int(size.x), 32):
			draw_line(Vector2(gx, 0), Vector2(gx, size.y), grid_col, 1.0)
		for gy in range(0, int(size.y), 32):
			draw_line(Vector2(0, gy), Vector2(size.x, gy), grid_col, 1.0)

		var raw_pts: Array = track_spec.get("points", [])
		if raw_pts.size() < 3:
			return

		# Build smooth closed Curve3D identical to TrackBuilder!
		var curve := Curve3D.new()
		curve.bake_interval = 4.0
		for p in raw_pts:
			curve.add_point(p as Vector3)
		curve.closed = true
		for i in range(curve.point_count):
			var prev_p := curve.get_point_position((i - 1 + curve.point_count) % curve.point_count)
			var next_p := curve.get_point_position((i + 1) % curve.point_count)
			var tan_v := (next_p - prev_p).normalized() * 32.0
			curve.set_point_in(i, -tan_v)
			curve.set_point_out(i, tan_v)

		var baked := curve.get_baked_points()
		if baked.size() < 4:
			return

		var min_v := Vector2(baked[0].x, baked[0].z)
		var max_v := min_v
		for bp in baked:
			min_v.x = minf(min_v.x, bp.x)
			min_v.y = minf(min_v.y, bp.z)
			max_v.x = maxf(max_v.x, bp.x)
			max_v.y = maxf(max_v.y, bp.z)

		var span := max_v - min_v
		var pad := 34.0
		var scale_f := minf((size.x - pad * 2.0) / maxf(1.0, span.x), (size.y - pad * 2.0) / maxf(1.0, span.y))
		var mid := (min_v + max_v) * 0.5
		var center := size * 0.5

		var poly := PackedVector2Array()
		for bp in baked:
			poly.append(center + (Vector2(bp.x, bp.z) - mid) * scale_f)
		poly.append(poly[0])

		# Outer soft track shadow + crisp track ribbon
		draw_polyline(poly, Color(0.14, 0.90, 0.30, 0.20), 11.0, true)
		draw_polyline(poly, Color(0.92, 0.95, 0.98, 0.92), 3.5, true)

		# Highlight Split-Route bifurcation segment if present!
		if bool(track_spec.get("has_split_route", false)):
			var s0 := int(float(track_spec.get("split_start_frac", 0.40)) * float(poly.size() - 1))
			var s1 := int(float(track_spec.get("split_end_frac", 0.53)) * float(poly.size() - 1))
			var split_poly := PackedVector2Array()
			for idx in range(clampi(s0, 0, poly.size() - 1), clampi(s1 + 1, 0, poly.size())):
				split_poly.append(poly[idx])
			if split_poly.size() >= 2:
				draw_polyline(split_poly, Color(0.14, 0.90, 0.30, 0.95), 6.0, true)

		# Start/Finish gate marker
		var start_p := poly[0]
		draw_circle(start_p, 6.5, Color.WHITE)
		draw_circle(start_p, 3.5, Color(0.14, 0.90, 0.30))

		# Animated preview dot racing along the circuit silhouette
		var dot_idx := int(anim_t * float(poly.size() - 1)) % poly.size()
		draw_circle(poly[dot_idx], 5.0, Color(0.14, 0.90, 0.30, 0.95))

var turntable: Node3D
var showroom_car: Node3D
var showroom_sky_mat: PanoramaSkyMaterial
var showroom_env: Environment
var showroom_sun: DirectionalLight3D
var cam_pivot: Node3D
var camera: Camera3D
var ui_sfx: AudioStreamPlayer
var music_player: AudioStreamPlayer
var logo_tex: Texture2D = null

var current_page: Page = Page.HOME
var cam_yaw: float = 0.52
var cam_dist: float = 6.2
var cam_height: float = 1.68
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
var home_car_lbl: Label
var home_track_lbl: Label

# Career Page refs
var career_cards: Dictionary = {}
var career_status_lbls: Dictionary = {}
var career_progress_lbl: Label

# Circuits Page refs
var circuit_cards: Dictionary = {}
var circuit_btns: Dictionary = {}
var preview_aerial_rect: TextureRect
var preview_map: TrackPreviewMap
var preview_title_lbl: Label
var preview_region_lbl: Label
var preview_desc_lbl: Label
var preview_specs_lbl: Label
var day_btn: Button
var night_btn: Button
var mode_quick_btn: Button
var mode_tt_btn: Button
var mode_split_btn: Button
var custom_row: Control
var custom_ai_btn: Button
var custom_diff_btn: Button
var custom_pwr_btn: Button
var custom_laps_btn: Button

# Dedicated Page 2B: Race Setup (Airy Console Wizard: Overview -> 1-Player Editor / Race Rules)
var setup_track_lbl: Label
var setup_circuit_btn: Button
var setup_mode_btns: Dictionary = {}
var setup_pad_status_lbl: Label
var setup_warn_lbl: Label
var setup_launch_btn: Button
var setup_rules_summary_btn: Button
var setup_overview_view: Control
var setup_player_editor_view: Control
var setup_rules_view: Control
var editing_player_idx: int = 0
var pe_title_lbl: Label
var pe_status_lbl: Label
var pe_car_btn: Button
var pe_dev_btn: Button
var pe_swap_btn: Button
var pe_keys_btn: Button
var return_to_player_editor: bool = false
var return_to_lan: bool = false
var player_dev_rows: Array[Control] = []
var player_dev_btns: Array[Button] = []
var player_car_btns: Array[Button] = []
var player_status_lbls: Array[Label] = []
var player_summary_lbls: Array[Label] = []

# Intro & Policies Sequence refs
var intro_overlay: Control = null
var waiting_policy_accept: bool = false
var is_loading_race: bool = false
var capture_hold_loader: bool = false
var loading_tip_lbl: Label = null
var loading_tip_idx: int = 0
var footer_hints_lbl: Label = null

# LAN Browser, Lobby & Vehicle Select refs (3-Step Console Flow!)
var lan_browser_view: Control
var lan_lobby_view: Control
var lan_vehicles_view: Control
var lan_hosts_list: VBoxContainer
var lan_status_lbl: Label
var lan_players_list: VBoxContainer
var lan_veh_players_list: VBoxContainer
var lan_lobby_title_lbl: Label
var lan_my_car_lbl: Label
var lan_cfg_track_btn: Button
var lan_cfg_tod_btn: Button
var lan_cfg_ai_btn: Button
var lan_cfg_laps_btn: Button
var lan_cfg_pwr_btn: Button
var lan_next_veh_btn: Button
var lan_lobby_wait_lbl: Label
var lan_back_lobby_btn: Button
var lan_launch_btn: Button
var lan_wait_lbl: Label
var lan_dev_btn: Button
var lan_keys_btn: Button
var lan_title_lbl: Label
var lan_ready_btn: Button
var lan_stat_bars: Dictionary = {}
var lan_track_preview_rect: TextureRect

# Online v1 Browser refs
var online_url_edit: LineEdit
var online_code_edit: LineEdit
var online_status_lbl: Label
var online_rooms_list: VBoxContainer

# Controls Remapping refs
var settings_main_cols: Control
var controls_subpanel: Control
var remap_help_lbl: Label
var remap_live_test_lbl: Label
var remap_target_mode: String = "P1" # "P1", "P2", "JOY"
var waiting_remap_action: String = ""
var remap_btns: Dictionary = {}
var remap_mode_btns: Dictionary = {}
var capture_frames: int = 0
var capture_out_path: String = ""

# Garage Page refs
var car_name_lbl: Label
var car_brand_lbl: Label
var stat_bars: Dictionary = {}
var upgrade_btns: Dictionary = {}
var action_btn: Button
var status_toast_lbl: Label
var car_strip_btns: Dictionary = {}
var garage_submode: String = "SPECS"
var garage_tab_btns: Dictionary = {}
var garage_specs_box: Control
var garage_paint_box: Control
var garage_upgrades_box: Control
var garage_paint_name_lbl: Label

# Profile Page refs
var prof_name_edit: LineEdit
var prof_save_btn: Button
var prof_name_status_lbl: Label
var prof_stats_lbl: Label
var prof_records_lbl: Label
var prof_xp_bar: ProgressBar

# Settings Page refs
var music_val_lbl: Label
var sfx_val_lbl: Label
var assist_btn: Button
var sens_btn: Button
var fx_btn: Button
var qual_btn: Button
var fs_btn: Button


func _ready() -> void:
	get_tree().paused = false
	AudioUtils.setup_buses()
	GameState.apply_audio_settings()

	if ResourceLoader.exists(LOGO_PATH):
		logo_tex = load(LOGO_PATH) as Texture2D

	ui_sfx = AudioStreamPlayer.new()
	ui_sfx.bus = "SFX"
	ui_sfx.volume_db = -5.0
	add_child(ui_sfx)

	music_player = AudioUtils.make_loop_player(self, MUSIC_LOOP, "Music", -7.5)

	preview_car_id = GameState.equipped_car_id
	_build_3d_showroom()
	_build_ui_shell()
	_spawn_showroom_car(preview_car_id)
	_apply_showroom_sky_for_selected_track()
	_connect_network_signals()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_switch_page(Page.HOME, false)
	if GameState.pending_menu_page == "garage":
		GameState.pending_menu_page = ""
		_switch_page(Page.GARAGE, false)

	if not GameState.intro_shown:
		GameState.intro_shown = true
		if not ("--capture-menu" in OS.get_cmdline_user_args() or "--capture-menu" in OS.get_cmdline_args()):
			_play_studio_intro()

	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for idx in range(args.size() - 1):
		if args[idx] == "--capture-menu":
			capture_out_path = args[idx + 1]
			GameState.intro_shown = true
		elif args[idx] == "--open-page" or args[idx] == "--page":
			match args[idx + 1].to_lower():
				"circuits": _switch_page(Page.CIRCUITS, false)
				"setup": _switch_page(Page.RACE_SETUP, false)
				"setup4p":
					GameState.game_mode = "SPLIT_SCREEN"
					GameState.local_player_count = 4
					_switch_page(Page.RACE_SETUP, false)
				"player_edit":
					GameState.game_mode = "SPLIT_SCREEN"
					GameState.local_player_count = 4
					_switch_page(Page.RACE_SETUP, false)
					_on_open_player_editor(1)
				"lan": _switch_page(Page.LAN, false)
				"lan_host":
					_switch_page(Page.LAN, false)
					_on_lan_host_pressed()
				"lan_vehicles":
					_switch_page(Page.LAN, false)
					_on_lan_host_pressed()
					NetworkManager.host_set_lobby_step("VEHICLES")
				"policies": _play_studio_intro(true)
				"garage": _switch_page(Page.GARAGE, false)
				"garage_paint":
					_switch_page(Page.GARAGE, false)
					_set_garage_submode("PAINT")
				"career": _switch_page(Page.CAREER, false)
				"settings": _switch_page(Page.SETTINGS, false)
				"controls":
					_switch_page(Page.SETTINGS, false)
					_on_open_controls_remap()
				"gamepad":
					_switch_page(Page.SETTINGS, false)
					_on_open_controls_remap()
					_on_select_remap_mode("JOY")
				"loading":
					capture_hold_loader = (capture_out_path != "")
					_launch_race_with_loader()
				"online":
					_switch_page(Page.ONLINE, false)


func _process(delta: float) -> void:
	if not is_dragging:
		var rot_spd := 0.20 if current_page == Page.HOME else (0.14 if current_page == Page.GARAGE else 0.08)
		cam_yaw += delta * rot_spd

	var target_dist := 6.2
	var target_h := 1.62
	var look_x := 1.05
	match current_page:
		Page.HOME:
			target_dist = 6.2; target_h = 1.58; look_x = 1.15
		Page.GARAGE:
			target_dist = 5.3; target_h = 1.56; look_x = 0.45
		Page.CAREER, Page.CIRCUITS, Page.RACE_SETUP, Page.LAN, Page.ONLINE, Page.PROFILE, Page.SETTINGS:
			target_dist = 7.2; target_h = 2.10; look_x = 0.0

	cam_dist = lerpf(cam_dist, target_dist, minf(1.0, delta * 4.2))
	cam_height = lerpf(cam_height, target_h, minf(1.0, delta * 4.2))
	if cam_pivot and camera:
		cam_pivot.rotation.y = cam_yaw
		camera.position = Vector3(0.0, cam_height, cam_dist)
		camera.look_at(Vector3(look_x, 0.68, 0.0), Vector3.UP)

	if capture_out_path != "":
		capture_frames += 1
		if capture_frames == 22:
			var img := get_viewport().get_texture().get_image()
			img.save_png(capture_out_path)
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	# Policies & Warnings Screen: Accept on ANY key, gamepad button, or mouse click!
	if waiting_policy_accept:
		var accepted := false
		if event is InputEventKey and event.pressed and not event.echo:
			accepted = true
		elif event is InputEventJoypadButton and event.pressed:
			accepted = true
		elif event is InputEventMouseButton and event.pressed:
			accepted = true
		if accepted:
			waiting_policy_accept = false
			_play_ui_sfx(SFX_CONFIRM)
			if intro_overlay and is_instance_valid(intro_overlay):
				var tw := create_tween()
				tw.tween_property(intro_overlay, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_CUBIC)
				tw.chain().tween_callback(intro_overlay.queue_free)
			get_viewport().set_input_as_handled()
		return

	# Active Key / Gamepad Remapping Capture!
	if waiting_remap_action != "":
		if remap_target_mode == "JOY" and event is InputEventJoypadButton and event.pressed:
			var b_idx := (event as InputEventJoypadButton).button_index
			GameState.set_joy_binding(waiting_remap_action, b_idx)
			waiting_remap_action = ""
			_play_ui_sfx(SFX_CONFIRM)
			_refresh_remap_ui()
			if remap_help_lbl:
				remap_help_lbl.text = "ENREGISTRÉ ! Bouton manette assigné : %s" % _joy_btn_name(b_idx)
			get_viewport().set_input_as_handled()
			return
		elif remap_target_mode != "JOY" and event is InputEventKey and event.pressed and not event.echo:
			var kc := (event as InputEventKey).keycode
			if kc != KEY_ESCAPE:
				GameState.set_key_binding(waiting_remap_action, kc)
				_play_ui_sfx(SFX_CONFIRM)
			waiting_remap_action = ""
			_refresh_remap_ui()
			if remap_help_lbl and kc != KEY_ESCAPE:
				remap_help_lbl.text = "ENREGISTRÉ ! Touche clavier assignée : %s" % OS.get_keycode_string(kc)
			get_viewport().set_input_as_handled()
			return

	# Live Gamepad Tester readout when Controls Subpanel is open!
	if controls_subpanel and controls_subpanel.visible and remap_live_test_lbl:
		if event is InputEventJoypadButton and event.pressed:
			var jb := event as InputEventJoypadButton
			remap_live_test_lbl.text = "TEST EN DIRECT : Manette %d (%s)  •  Bouton pressé : %s" % [jb.device + 1, Input.get_joy_name(jb.device), _joy_btn_name(jb.button_index)]
		elif event is InputEventJoypadMotion:
			var jm := event as InputEventJoypadMotion
			if absf(jm.axis_value) > 0.35:
				remap_live_test_lbl.text = "TEST EN DIRECT : Manette %d (%s)  •  Axe %d = %.2f" % [jm.device + 1, Input.get_joy_name(jm.device), jm.axis, jm.axis_value]

	# Console-Grade Gamepad & Keyboard Menu Navigation (LB/RB/Q/E/PageUp/Down tabs, B/Esc smart back!)
	if is_loading_race:
		var cycle_tip: bool = (event is InputEventKey and event.pressed and not event.echo and ((event as InputEventKey).keycode == KEY_T or (event as InputEventKey).keycode == KEY_SPACE)) or (event is InputEventJoypadButton and event.pressed and ((event as InputEventJoypadButton).button_index == JOY_BUTTON_X or (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y))
		if cycle_tip:
			_cycle_loading_tip()
			get_viewport().set_input_as_handled()
		return

	var focus_owner := get_viewport().gui_get_focus_owner()
	var editing_text := (focus_owner is LineEdit)

	var is_back: bool = (event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B) or (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE)
	if is_back:
		if editing_text and prof_save_btn:
			prof_save_btn.grab_focus()
			get_viewport().set_input_as_handled()
			return
		if current_page == Page.GARAGE and garage_submode != "SPECS":
			_set_garage_submode("SPECS")
			get_viewport().set_input_as_handled()
			return
		if current_page == Page.SETTINGS and controls_subpanel and controls_subpanel.visible:
			_on_close_controls_remap()
			get_viewport().set_input_as_handled()
			return
		elif current_page == Page.RACE_SETUP and ((setup_player_editor_view and setup_player_editor_view.visible) or (setup_rules_view and setup_rules_view.visible)):
			_show_setup_subview("OVERVIEW")
			get_viewport().set_input_as_handled()
			return
		elif current_page == Page.CIRCUITS:
			_switch_page(Page.RACE_SETUP, true)
			get_viewport().set_input_as_handled()
			return
		elif current_page != Page.HOME:
			_switch_page(Page.HOME, true)
			get_viewport().set_input_as_handled()
			return

	# Top-Tab Cycling: Gamepad LB/RB OR Keyboard PageUp/PageDown / [ / ]
	var tab_dir := 0
	if event is InputEventJoypadButton and event.pressed:
		var jb2 := (event as InputEventJoypadButton).button_index
		if jb2 == JOY_BUTTON_LEFT_SHOULDER:
			tab_dir = -1
		elif jb2 == JOY_BUTTON_RIGHT_SHOULDER:
			tab_dir = 1
	elif not editing_text and event is InputEventKey and event.pressed and not event.echo:
		var kc2 := (event as InputEventKey).keycode
		if kc2 == KEY_PAGEUP or kc2 == KEY_BRACKETLEFT:
			tab_dir = -1
		elif kc2 == KEY_PAGEDOWN or kc2 == KEY_BRACKETRIGHT:
			tab_dir = 1

	if tab_dir != 0:
		var tab_order: Array[Page] = [Page.HOME, Page.CAREER, Page.RACE_SETUP, Page.LAN, Page.GARAGE, Page.PROFILE, Page.SETTINGS]
		var cur_p := Page.RACE_SETUP if current_page == Page.CIRCUITS else (Page.HOME if current_page == Page.ONLINE else current_page)
		var idx := tab_order.find(cur_p)
		if idx != -1:
			var nxt := (idx + tab_dir + tab_order.size()) % tab_order.size()
			_switch_page(tab_order[nxt], true)
			get_viewport().set_input_as_handled()
			return

	# Blur-style Garage Quick Actions: X / P = Paint, Y / U = Atelier, Q / E = Prev/Next Car
	if current_page == Page.GARAGE and not editing_text:
		if (event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_X) or (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_P):
			_set_garage_submode("SPECS" if garage_submode == "PAINT" else "PAINT")
			get_viewport().set_input_as_handled()
			return
		elif (event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y) or (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_U):
			_set_garage_submode("SPECS" if garage_submode == "UPGRADES" else "UPGRADES")
			get_viewport().set_input_as_handled()
			return
		elif event is InputEventKey and event.pressed and not event.echo and ((event as InputEventKey).keycode == KEY_Q or (event as InputEventKey).keycode == KEY_E):
			_cycle_garage_car(1 if (event as InputEventKey).keycode == KEY_E else -1)
			get_viewport().set_input_as_handled()
			return

	# Ensure focus is never lost when navigating with Keyboard or Gamepad!
	if focus_owner == null and (event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_accept")):
		_focus_first_button_in(pages[current_page])
		get_viewport().set_input_as_handled()
		return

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
	showroom_sky_mat = PanoramaSkyMaterial.new()
	showroom_sky_mat.panorama = HARBOR_HDRI
	showroom_sky_mat.energy_multiplier = 0.62
	sky.sky_material = showroom_sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.94
	env.glow_enabled = true
	env.glow_intensity = 0.36
	env.glow_bloom = 0.08
	showroom_env = env
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, -125, 0)
	sun.light_color = Color(1.0, 0.92, 0.82)
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	showroom_sun = sun
	add_child(sun)
	GameState.apply_graphics_to_env(showroom_env, showroom_sun)

	var rim_l := OmniLight3D.new()
	rim_l.position = Vector3(-4.0, 2.8, -3.5)
	rim_l.light_color = Color(0.85, 0.94, 1.0)
	rim_l.light_energy = 4.5
	rim_l.omni_range = 16.0
	add_child(rim_l)

	var floor_m := MeshInstance3D.new()
	var fp := PlaneMesh.new()
	fp.size = Vector2(95, 95)
	floor_m.mesh = fp
	floor_m.position = Vector3(0, -0.18, 0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.04, 0.05, 0.07)
	fmat.metallic = 0.55
	fmat.roughness = 0.14
	floor_m.material_override = fmat
	add_child(floor_m)

	turntable = Node3D.new()
	add_child(turntable)

	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 3.45
	cyl.bottom_radius = 3.72
	cyl.height = 0.18
	cyl.radial_segments = 48
	disc.mesh = cyl
	disc.position = Vector3(0, -0.09, 0)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.07, 0.08, 0.11)
	dmat.metallic = 0.82
	dmat.roughness = 0.18
	disc.material_override = dmat
	turntable.add_child(disc)

	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 3.43
	tor.outer_radius = 3.49
	tor.rings = 48
	rim.mesh = tor
	rim.position = Vector3(0, 0.01, 0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.88, 0.94, 0.92)
	rim.material_override = rmat
	turntable.add_child(rim)

	cam_pivot = Node3D.new()
	add_child(cam_pivot)
	camera = Camera3D.new()
	camera.fov = 46.0
	camera.current = true
	cam_pivot.add_child(camera)


func _apply_showroom_sky_for_selected_track() -> void:
	if showroom_sky_mat == null:
		return
	var t_spec: Dictionary = TrackDatabase.get_track(GameState.selected_track_id)
	var hdri_path: String = str(t_spec.get("hdri", "res://assets/hdri/douala_harbor_2k.hdr"))
	if GameState.selected_time_of_day == "NIGHT" and ResourceLoader.exists("res://assets/hdri/tokyo_night_2k.hdr"):
		hdri_path = "res://assets/hdri/tokyo_night_2k.hdr"
	if ResourceLoader.exists(hdri_path):
		showroom_sky_mat.panorama = load(hdri_path)
	showroom_sky_mat.energy_multiplier = 0.30 if GameState.selected_time_of_day == "NIGHT" else 0.65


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


func _make_logo_rect(min_sz: Vector2) -> Control:
	if logo_tex != null:
		var tr := TextureRect.new()
		tr.texture = logo_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = min_sz
		return tr
	var fallback := Label.new()
	fallback.text = "LUZOR"
	fallback.add_theme_font_size_override("font_size", 28)
	return fallback


func _build_ui_shell() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	frosted_bg = LuzorTheme.make_frosted_backdrop()
	frosted_bg.visible = false
	ui_layer.add_child(frosted_bg)

	# TOP MINIMAL SMOKED-GLASS NAVIGATION BAR
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.0; top_bar.anchor_right = 1.0
	top_bar.offset_left = 32; top_bar.offset_right = -32
	top_bar.offset_top = 18; top_bar.offset_bottom = 80
	top_bar.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.42, 10, 14))
	ui_layer.add_child(top_bar)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 12)
	top_bar.add_child(th)

	th.add_child(_make_logo_rect(Vector2(126, 28)))

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	th.add_child(tab_row)

	var tab_defs := [
		[Page.HOME, "ACCUEIL"],
		[Page.CAREER, "ÉVOLUTION"],
		[Page.RACE_SETUP, "SUR UN PC"],
		[Page.LAN, "LAN"],
		[Page.GARAGE, "GARAGE"],
		[Page.PROFILE, "PROFIL"],
		[Page.SETTINGS, "PARAMÈTRES"],
	]
	for td in tab_defs:
		var tb := LuzorTheme.make_nav_tab(td[1])
		tb.custom_minimum_size = Vector2(78, 36)
		tb.add_theme_font_size_override("font_size", 12)
		tb.pressed.connect(_switch_page.bind(td[0], true))
		tab_row.add_child(tb)
		nav_tabs[td[0]] = tb

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(sp)

	header_level_lbl = Label.new()
	header_level_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_level_lbl.add_theme_font_size_override("font_size", 12)
	header_level_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	th.add_child(header_level_lbl)

	header_coins_lbl = Label.new()
	header_coins_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_coins_lbl.add_theme_font_size_override("font_size", 13)
	header_coins_lbl.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)
	th.add_child(header_coins_lbl)

	header_fans_lbl = Label.new()
	header_fans_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_fans_lbl.add_theme_font_size_override("font_size", 12)
	header_fans_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	th.add_child(header_fans_lbl)

	pages[Page.HOME] = _build_page_home()
	pages[Page.CAREER] = _build_page_career()
	pages[Page.CIRCUITS] = _build_page_circuits()
	pages[Page.RACE_SETUP] = _build_page_race_setup()
	pages[Page.LAN] = _build_page_lan()
	pages[Page.ONLINE] = _build_page_online()
	pages[Page.GARAGE] = _build_page_garage()
	pages[Page.PROFILE] = _build_page_profile()
	pages[Page.SETTINGS] = _build_page_settings()

	for p in pages.values():
		ui_layer.add_child(p)

	var foot_bar := HBoxContainer.new()
	foot_bar.anchor_left = 0.0; foot_bar.anchor_right = 1.0
	foot_bar.anchor_top = 1.0; foot_bar.anchor_bottom = 1.0
	foot_bar.offset_top = -26; foot_bar.offset_bottom = -6
	foot_bar.offset_left = 36; foot_bar.offset_right = -36
	ui_layer.add_child(foot_bar)

	footer_hints_lbl = Label.new()
	footer_hints_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_hints_lbl.text = "[Entrée / A] Valider   •   [Échap / B] Retour   •   [Flèches / Stick] Naviguer   •   [LB / RB  ou  [ / ]] Onglets"
	footer_hints_lbl.add_theme_font_size_override("font_size", 10)
	footer_hints_lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98, 0.88))
	footer_hints_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.92))
	footer_hints_lbl.add_theme_constant_override("outline_size", 3)
	foot_bar.add_child(footer_hints_lbl)

	var foot := Label.new()
	foot.text = "LUZOR   •   NELSIUS STUDIO"
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.add_theme_font_size_override("font_size", 10)
	foot.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92, 0.78))
	foot.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.92))
	foot.add_theme_constant_override("outline_size", 3)
	foot_bar.add_child(foot)


func _make_page_root() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_top = 98
	c.offset_bottom = -32
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.visible = false
	return c


# ==============================================================================
# PAGE 1 : ACCUEIL (Blur-Inspired AAA Mode Selector Hub — Zero Clutter)
# ==============================================================================
func _build_page_home() -> Control:
	var root := _make_page_root()

	var hero := PanelContainer.new()
	hero.anchor_top = 0.5; hero.anchor_bottom = 0.5
	hero.offset_left = 48; hero.offset_right = 468
	hero.offset_top = -238; hero.offset_bottom = 238
	hero.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.48, 14, 24))
	root.add_child(hero)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	hero.add_child(v)

	var studio_lbl := Label.new()
	studio_lbl.text = "NELSIUS STUDIO"
	studio_lbl.add_theme_font_size_override("font_size", 11)
	studio_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	v.add_child(studio_lbl)

	v.add_child(_make_logo_rect(Vector2(250, 54)))
	v.add_child(LuzorTheme.make_hairline())

	home_car_lbl = Label.new()
	home_car_lbl.add_theme_font_size_override("font_size", 12)
	home_car_lbl.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)
	v.add_child(home_car_lbl)

	home_track_lbl = Label.new()
	home_track_lbl.add_theme_font_size_override("font_size", 11)
	home_track_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	v.add_child(home_track_lbl)

	v.add_child(LuzorTheme.make_hairline())

	var b_evo := LuzorTheme.make_primary_cta("ÉVOLUTION (CARRIÈRE)", Vector2(360, 44), 13)
	b_evo.pressed.connect(_switch_page.bind(Page.CAREER, true))
	v.add_child(b_evo)

	var b_local := LuzorTheme.make_glass_button("COURSE SUR UN PC  (1–4 JOUEURS)", Vector2(360, 42), 12)
	b_local.pressed.connect(_switch_page.bind(Page.RACE_SETUP, true))
	v.add_child(b_local)

	var b_lan := LuzorTheme.make_glass_button("MULTIJOUEUR LAN  (PC À PC)", Vector2(360, 42), 12)
	b_lan.pressed.connect(_switch_page.bind(Page.LAN, true))
	v.add_child(b_lan)

	var b_online := LuzorTheme.make_glass_button("EN LIGNE  (ONLINE)", Vector2(360, 40), 12)
	b_online.pressed.connect(_switch_page.bind(Page.ONLINE, true))
	v.add_child(b_online)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)

	var b_gar := LuzorTheme.make_glass_button("GARAGE", Vector2(114, 36), 11)
	b_gar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_gar.pressed.connect(_switch_page.bind(Page.GARAGE, true))
	row.add_child(b_gar)

	var b_tut := LuzorTheme.make_glass_button("TUTORIEL", Vector2(114, 36), 11)
	b_tut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tut.pressed.connect(_on_tutorial_pressed)
	row.add_child(b_tut)

	var b_quit := LuzorTheme.make_glass_button("QUITTER", Vector2(114, 36), 11)
	b_quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_quit.pressed.connect(_on_quit_pressed)
	row.add_child(b_quit)

	return root


# ==============================================================================
# PAGE 1C : EN LIGNE (ONLINE v1 — Serveur VPS 2 Go WebSocket + Codes & Salons)
# ==============================================================================
func _build_page_online() -> Control:
	var root := _make_page_root()

	var main_v := VBoxContainer.new()
	main_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_v.offset_left = 56; main_v.offset_right = -56
	main_v.offset_top = 14; main_v.offset_bottom = -18
	main_v.add_theme_constant_override("separation", 14)
	root.add_child(main_v)

	var hdr := HBoxContainer.new()
	main_v.add_child(hdr)
	var tit := Label.new()
	tit.text = "MULTIJOUEUR EN LIGNE (ONLINE v1)"
	tit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tit.add_theme_font_size_override("font_size", 22)
	tit.add_theme_color_override("font_color", Color.WHITE)
	hdr.add_child(tit)

	online_status_lbl = Label.new()
	online_status_lbl.text = "Prêt à se connecter au serveur relais"
	online_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	online_status_lbl.add_theme_font_size_override("font_size", 12)
	online_status_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	hdr.add_child(online_status_lbl)

	# Row 1: VPS / Local Server URL + Connect
	var srv_card := PanelContainer.new()
	srv_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.46, 12, 14))
	main_v.add_child(srv_card)

	var srv_h := HBoxContainer.new()
	srv_h.add_theme_constant_override("separation", 10)
	srv_card.add_child(srv_h)

	var srv_lbl := Label.new()
	srv_lbl.text = "SERVEUR :"
	srv_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	srv_lbl.add_theme_font_size_override("font_size", 11)
	srv_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	srv_h.add_child(srv_lbl)

	online_url_edit = LineEdit.new()
	online_url_edit.text = GameState.online_server_url
	online_url_edit.placeholder_text = "wss://luzor.izyboost.site/ws  ou  ws://127.0.0.1:8765"
	online_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	online_url_edit.custom_minimum_size = Vector2(0, 36)
	online_url_edit.add_theme_font_size_override("font_size", 12)
	online_url_edit.add_theme_color_override("font_color", Color.WHITE)
	online_url_edit.add_theme_stylebox_override("normal", LuzorTheme.make_glass_panel(false, 0.35, 8, 8))
	online_url_edit.add_theme_stylebox_override("focus", LuzorTheme.make_glass_panel(true, 0.50, 8, 8))
	srv_h.add_child(online_url_edit)

	var conn_b := LuzorTheme.make_glass_button("CONNECTER / ACTUALISER", Vector2(205, 36), 11)
	conn_b.pressed.connect(_on_online_connect_pressed)
	srv_h.add_child(conn_b)

	# Row 2: Join by Room Code
	var code_h := HBoxContainer.new()
	code_h.add_theme_constant_override("separation", 10)
	srv_h.add_child(code_h)

	online_code_edit = LineEdit.new()
	online_code_edit.placeholder_text = "CODE SALON"
	online_code_edit.max_length = 8
	online_code_edit.custom_minimum_size = Vector2(130, 36)
	online_code_edit.add_theme_font_size_override("font_size", 12)
	online_code_edit.add_theme_color_override("font_color", Color.WHITE)
	online_code_edit.add_theme_stylebox_override("normal", LuzorTheme.make_glass_panel(false, 0.35, 8, 8))
	online_code_edit.add_theme_stylebox_override("focus", LuzorTheme.make_glass_panel(true, 0.50, 8, 8))
	code_h.add_child(online_code_edit)

	var join_code_b := LuzorTheme.make_glass_button("REJOINDRE CODE", Vector2(145, 36), 11)
	join_code_b.pressed.connect(_on_online_join_code_pressed)
	code_h.add_child(join_code_b)

	# Public Rooms Card
	var list_card := PanelContainer.new()
	list_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.50, 14, 22))
	main_v.add_child(list_card)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	list_card.add_child(lv)

	var sub := Label.new()
	sub.text = "SALONS PUBLICS EN LIGNE"
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	lv.add_child(sub)
	lv.add_child(LuzorTheme.make_hairline())

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(sc)

	online_rooms_list = VBoxContainer.new()
	online_rooms_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	online_rooms_list.add_theme_constant_override("separation", 8)
	sc.add_child(online_rooms_list)

	# Bottom Bar
	var b_bar := HBoxContainer.new()
	b_bar.add_theme_constant_override("separation", 12)
	main_v.add_child(b_bar)

	var back_b := LuzorTheme.make_glass_button("←  ACCUEIL", Vector2(150, 44), 12)
	back_b.pressed.connect(_switch_page.bind(Page.HOME, true))
	b_bar.add_child(back_b)

	var sp_o := Control.new(); sp_o.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b_bar.add_child(sp_o)

	var priv_b := LuzorTheme.make_glass_button("CRÉER SALON PRIVÉ (CODE)", Vector2(220, 44), 11)
	priv_b.pressed.connect(_on_online_create_room.bind(false))
	b_bar.add_child(priv_b)

	var pub_b := LuzorTheme.make_primary_cta("CRÉER UN SALON PUBLIC", Vector2(240, 46), 12)
	pub_b.pressed.connect(_on_online_create_room.bind(true))
	b_bar.add_child(pub_b)

	return root


# ==============================================================================
# PAGE 1B : CARRIÈRE (6 Structured Events + Regional Boss Duels)
# ==============================================================================
func _build_page_career() -> Control:
	var root := _make_page_root()

	var main_v := VBoxContainer.new()
	main_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_v.offset_left = 52; main_v.offset_right = -52
	main_v.offset_top = 14; main_v.offset_bottom = -16
	main_v.add_theme_constant_override("separation", 16)
	root.add_child(main_v)

	var top_r := HBoxContainer.new()
	main_v.add_child(top_r)

	var hdr := Label.new()
	hdr.text = "CARRIÈRE  •  WORLD CIRCUIT"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.add_theme_color_override("font_color", Color.WHITE)
	top_r.add_child(hdr)

	career_progress_lbl = Label.new()
	career_progress_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	career_progress_lbl.add_theme_font_size_override("font_size", 13)
	career_progress_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	top_r.add_child(career_progress_lbl)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	main_v.add_child(grid)

	for ev in CareerDatabase.EVENTS:
		var eid: String = ev["id"]
		var is_boss: bool = bool(ev.get("is_boss", false))
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(is_boss, 0.48, 12, 18))
		grid.add_child(card)
		career_cards[eid] = card

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		card.add_child(cv)

		var chap := Label.new()
		chap.text = str(ev["chapter"])
		chap.add_theme_font_size_override("font_size", 10)
		chap.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT if is_boss else LuzorTheme.COL_MUTED)
		cv.add_child(chap)

		var tit := Label.new()
		tit.text = str(ev["title"]).to_upper()
		tit.add_theme_font_size_override("font_size", 17)
		tit.add_theme_color_override("font_color", Color.WHITE)
		cv.add_child(tit)

		cv.add_child(LuzorTheme.make_hairline())

		var obj := Label.new()
		obj.text = "Objectif : %s" % str(ev["objective_text"])
		obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		obj.size_flags_vertical = Control.SIZE_EXPAND_FILL
		obj.add_theme_font_size_override("font_size", 12)
		obj.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)
		cv.add_child(obj)

		var rew := Label.new()
		rew.text = "+%d PIÈCES  •  +%d FANS" % [int(ev["reward_coins"]), int(ev["reward_fans"])]
		rew.add_theme_font_size_override("font_size", 11)
		rew.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		cv.add_child(rew)

		var st_lbl := Label.new()
		st_lbl.add_theme_font_size_override("font_size", 11)
		cv.add_child(st_lbl)
		career_status_lbls[eid] = st_lbl

		var launch_b := LuzorTheme.make_primary_cta("DÉMARRER", Vector2(0, 38), 12) if is_boss else LuzorTheme.make_glass_button("DÉMARRER", Vector2(0, 38), 12)
		launch_b.pressed.connect(_on_launch_career_event.bind(eid))
		cv.add_child(launch_b)

	return root


# ==============================================================================
# PAGE 2 : CIRCUITS (Split-View List + Live Track Blueprint Preview!)
# ==============================================================================
func _build_page_circuits() -> Control:
	var root := _make_page_root()

	var main_h := HBoxContainer.new()
	main_h.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_h.offset_left = 52; main_h.offset_right = -52
	main_h.offset_top = 14; main_h.offset_bottom = -16
	main_h.add_theme_constant_override("separation", 24)
	root.add_child(main_h)

	# LEFT COLUMN: Circuit List (34% width)
	var left_v := VBoxContainer.new()
	left_v.custom_minimum_size = Vector2(360, 0)
	left_v.add_theme_constant_override("separation", 12)
	main_h.add_child(left_v)

	var hdr := Label.new()
	hdr.text = "CIRCUITS"
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)
	left_v.add_child(hdr)

	for t in TrackDatabase.TRACKS:
		var tid: String = t["id"]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.44, 12, 16))
		left_v.add_child(card)
		circuit_cards[tid] = card

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var reg := Label.new()
		reg.text = str(t["region"]).to_upper()
		reg.add_theme_font_size_override("font_size", 10)
		reg.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		cv.add_child(reg)

		var nm := Label.new()
		nm.text = t["name"]
		nm.add_theme_font_size_override("font_size", 18)
		nm.add_theme_color_override("font_color", Color.WHITE)
		cv.add_child(nm)

		var sel_b := LuzorTheme.make_glass_button("APERÇU", Vector2(0, 36), 11)
		sel_b.pressed.connect(_on_select_track.bind(tid))
		cv.add_child(sel_b)
		circuit_btns[tid] = sel_b

	# RIGHT COLUMN: Live Blueprint Map + Details + Atmosphere + Launch (66% width)
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.48, 14, 24))
	main_h.add_child(right_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 14)
	right_panel.add_child(rv)

	var top_r := HBoxContainer.new()
	rv.add_child(top_r)

	var tit_v := VBoxContainer.new()
	tit_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_r.add_child(tit_v)

	preview_region_lbl = Label.new()
	preview_region_lbl.add_theme_font_size_override("font_size", 11)
	preview_region_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	tit_v.add_child(preview_region_lbl)

	preview_title_lbl = Label.new()
	preview_title_lbl.add_theme_font_size_override("font_size", 26)
	preview_title_lbl.add_theme_color_override("font_color", Color.WHITE)
	tit_v.add_child(preview_title_lbl)

	rv.add_child(LuzorTheme.make_hairline())

	# Real 3D Aerial Track Preview + Live Vector Blueprint in Corner (Blur Style!)
	var preview_stage := PanelContainer.new()
	preview_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_stage.custom_minimum_size = Vector2(0, 195)
	preview_stage.clip_contents = true
	preview_stage.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.35, 10, 0))
	rv.add_child(preview_stage)

	var stage_root := Control.new()
	stage_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_root.clip_contents = true
	preview_stage.add_child(stage_root)

	preview_aerial_rect = TextureRect.new()
	preview_aerial_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_aerial_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_aerial_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	stage_root.add_child(preview_aerial_rect)

	var aerial_tint := ColorRect.new()
	aerial_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	aerial_tint.color = Color(0.02, 0.04, 0.06, 0.24)
	stage_root.add_child(aerial_tint)

	var map_badge := PanelContainer.new()
	map_badge.anchor_left = 1.0; map_badge.anchor_right = 1.0
	map_badge.anchor_top = 1.0; map_badge.anchor_bottom = 1.0
	map_badge.offset_left = -168; map_badge.offset_right = -10
	map_badge.offset_top = -132; map_badge.offset_bottom = -10
	map_badge.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.72, 8, 4))
	stage_root.add_child(map_badge)

	preview_map = TrackPreviewMap.new()
	preview_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_badge.add_child(preview_map)

	preview_desc_lbl = Label.new()
	preview_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_desc_lbl.add_theme_font_size_override("font_size", 13)
	preview_desc_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	rv.add_child(preview_desc_lbl)

	preview_specs_lbl = Label.new()
	preview_specs_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_specs_lbl.add_theme_font_size_override("font_size", 11)
	preview_specs_lbl.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)
	rv.add_child(preview_specs_lbl)

	rv.add_child(LuzorTheme.make_hairline())

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	rv.add_child(bh)

	day_btn = LuzorTheme.make_glass_button("JOUR", Vector2(88, 42), 11)
	day_btn.pressed.connect(_on_set_time_of_day.bind("DAY"))
	bh.add_child(day_btn)

	night_btn = LuzorTheme.make_glass_button("NUIT", Vector2(88, 42), 11)
	night_btn.pressed.connect(_on_set_time_of_day.bind("NIGHT"))
	bh.add_child(night_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(sp)

	var next_b := LuzorTheme.make_primary_cta("VALIDER CE CIRCUIT  →", Vector2(260, 44), 12)
	next_b.pressed.connect(_switch_page.bind(Page.RACE_SETUP))
	bh.add_child(next_b)

	return root


# ==============================================================================
# PAGE 2B : CONFIGURATION DE COURSE (Étape 2/2 — 1-4 Joueurs, Manettes, IA & Règles)
# ==============================================================================
func _build_page_race_setup() -> Control:
	var root := _make_page_root()

	var main_v := VBoxContainer.new()
	main_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_v.offset_left = 56; main_v.offset_right = -56
	main_v.offset_top = 14; main_v.offset_bottom = -18
	main_v.add_theme_constant_override("separation", 16)
	root.add_child(main_v)

	var hdr_row := HBoxContainer.new()
	main_v.add_child(hdr_row)
	var tit := Label.new()
	tit.text = "COURSE SUR UN PC  (1 À 4 JOUEURS)"
	tit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tit.add_theme_font_size_override("font_size", 22)
	tit.add_theme_color_override("font_color", Color.WHITE)
	hdr_row.add_child(tit)

	setup_track_lbl = Label.new()
	setup_track_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	setup_track_lbl.add_theme_font_size_override("font_size", 12)
	setup_track_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	hdr_row.add_child(setup_track_lbl)

	# --- SUBVIEW A: AIRY MODE & PLAYERS OVERVIEW (Zero Clutter!) ---
	setup_overview_view = VBoxContainer.new()
	setup_overview_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(setup_overview_view as VBoxContainer).add_theme_constant_override("separation", 14)
	main_v.add_child(setup_overview_view)

	var mode_card := PanelContainer.new()
	mode_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.48, 14, 18))
	setup_overview_view.add_child(mode_card)

	var mode_h := HBoxContainer.new()
	mode_h.add_theme_constant_override("separation", 10)
	mode_card.add_child(mode_h)

	var mode_defs := [
		["1P", "1 JOUEUR"],
		["2P", "2 JOUEURS"],
		["3P", "3 JOUEURS"],
		["4P", "4 JOUEURS"],
		["TT", "FANTÔME"],
	]
	for md in mode_defs:
		var mb := LuzorTheme.make_glass_button(md[1], Vector2(110, 40), 11)
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.pressed.connect(_on_select_setup_mode.bind(md[0]))
		mode_h.add_child(mb)
		setup_mode_btns[md[0]] = mb

	setup_circuit_btn = LuzorTheme.make_glass_button("CIRCUIT : PORT DE DOUALA (JOUR)  •  CHANGER  →", Vector2(0, 40), 12)
	setup_circuit_btn.pressed.connect(_switch_page.bind(Page.CIRCUITS, true))
	setup_overview_view.add_child(setup_circuit_btn)

	var players_card := PanelContainer.new()
	players_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	players_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.50, 14, 22))
	setup_overview_view.add_child(players_card)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 7)
	players_card.add_child(lv)

	var lh2_row := HBoxContainer.new()
	lh2_row.add_theme_constant_override("separation", 10)
	lv.add_child(lh2_row)

	setup_pad_status_lbl = Label.new()
	setup_pad_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	setup_pad_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	setup_pad_status_lbl.add_theme_font_size_override("font_size", 12)
	setup_pad_status_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	lh2_row.add_child(setup_pad_status_lbl)

	var auto_dev_b := LuzorTheme.make_glass_button("AUTO-DÉTECTER", Vector2(138, 32), 10)
	auto_dev_b.pressed.connect(_on_auto_assign_devices)
	lh2_row.add_child(auto_dev_b)

	lv.add_child(LuzorTheme.make_hairline())

	player_dev_rows.clear()
	player_dev_btns.clear()
	player_car_btns.clear()
	player_status_lbls.clear()
	player_summary_lbls.clear()
	var p_names := ["JOUEUR 1  (ROUGE)", "JOUEUR 2  (VERT)", "JOUEUR 3  (BLEU)", "JOUEUR 4  (OR)"]
	for pi in range(4):
		var prow_card := PanelContainer.new()
		prow_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.36, 10, 8))
		lv.add_child(prow_card)

		var prow := HBoxContainer.new()
		prow.add_theme_constant_override("separation", 14)
		prow_card.add_child(prow)

		var pl := Label.new()
		pl.text = p_names[pi]
		pl.custom_minimum_size = Vector2(150, 0)
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pl.add_theme_font_size_override("font_size", 13)
		pl.add_theme_color_override("font_color", Color.WHITE)
		prow.add_child(pl)

		var sum_l := Label.new()
		sum_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sum_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sum_l.add_theme_font_size_override("font_size", 12)
		sum_l.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		prow.add_child(sum_l)

		var st_l := Label.new()
		st_l.custom_minimum_size = Vector2(115, 0)
		st_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		st_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		st_l.add_theme_font_size_override("font_size", 11)
		prow.add_child(st_l)

		var cfg_b := LuzorTheme.make_glass_button("CONFIGURER  →", Vector2(142, 34), 11)
		cfg_b.pressed.connect(_on_open_player_editor.bind(pi))
		prow.add_child(cfg_b)

		player_dev_rows.append(prow_card)
		player_summary_lbls.append(sum_l)
		player_status_lbls.append(st_l)

	setup_warn_lbl = Label.new()
	setup_warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	setup_warn_lbl.add_theme_font_size_override("font_size", 12)
	setup_warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.36, 0.30))
	lv.add_child(setup_warn_lbl)

	# BOTTOM BAR FOR OVERVIEW
	var nav_b := HBoxContainer.new()
	nav_b.add_theme_constant_override("separation", 12)
	setup_overview_view.add_child(nav_b)

	var back_b := LuzorTheme.make_glass_button("←  ACCUEIL", Vector2(150, 44), 12)
	back_b.pressed.connect(_switch_page.bind(Page.HOME))
	nav_b.add_child(back_b)

	setup_rules_summary_btn = LuzorTheme.make_glass_button("RÈGLES DE COURSE", Vector2(260, 44), 11)
	setup_rules_summary_btn.pressed.connect(_show_setup_subview.bind("RULES"))
	nav_b.add_child(setup_rules_summary_btn)

	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_b.add_child(sp2)

	setup_launch_btn = LuzorTheme.make_primary_cta("LANCER LA COURSE", Vector2(230, 46), 13)
	setup_launch_btn.pressed.connect(_on_play_pressed)
	nav_b.add_child(setup_launch_btn)

	# --- SUBVIEW B: 1-PLAYER-AT-A-TIME DEDICATED EDITOR (Ultra-Airy!) ---
	setup_player_editor_view = CenterContainer.new()
	setup_player_editor_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	setup_player_editor_view.visible = false
	main_v.add_child(setup_player_editor_view)

	var pe_card := PanelContainer.new()
	pe_card.custom_minimum_size = Vector2(680, 0)
	pe_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.56, 16, 32))
	setup_player_editor_view.add_child(pe_card)

	var pev := VBoxContainer.new()
	pev.add_theme_constant_override("separation", 14)
	pe_card.add_child(pev)

	var pe_hdr := HBoxContainer.new()
	pev.add_child(pe_hdr)
	pe_title_lbl = Label.new()
	pe_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pe_title_lbl.add_theme_font_size_override("font_size", 20)
	pe_title_lbl.add_theme_color_override("font_color", Color.WHITE)
	pe_hdr.add_child(pe_title_lbl)

	pe_status_lbl = Label.new()
	pe_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pe_status_lbl.add_theme_font_size_override("font_size", 12)
	pe_hdr.add_child(pe_status_lbl)

	pev.add_child(LuzorTheme.make_hairline())

	pe_car_btn = LuzorTheme.make_glass_button("", Vector2(0, 46), 13)
	pe_car_btn.pressed.connect(_on_pe_cycle_car)
	pev.add_child(pe_car_btn)

	pe_dev_btn = LuzorTheme.make_glass_button("", Vector2(0, 46), 13)
	pe_dev_btn.pressed.connect(_on_pe_cycle_device)
	pev.add_child(pe_dev_btn)

	pe_swap_btn = LuzorTheme.make_glass_button("", Vector2(0, 46), 13)
	pe_swap_btn.pressed.connect(_on_pe_swap_position)
	pev.add_child(pe_swap_btn)

	pe_keys_btn = LuzorTheme.make_glass_button("CONFIGURER LES TOUCHES DE CE JOUEUR", Vector2(0, 46), 12)
	pe_keys_btn.pressed.connect(_on_pe_open_keys)
	pev.add_child(pe_keys_btn)

	pev.add_child(LuzorTheme.make_hairline())

	var pe_done := LuzorTheme.make_primary_cta("VALIDER & RETOUR AUX JOUEURS", Vector2(0, 46), 13)
	pe_done.pressed.connect(_show_setup_subview.bind("OVERVIEW"))
	pev.add_child(pe_done)

	# --- SUBVIEW C: DEDICATED RACE RULES CARD (Zero Clutter!) ---
	setup_rules_view = CenterContainer.new()
	setup_rules_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	setup_rules_view.visible = false
	main_v.add_child(setup_rules_view)

	var c_right := PanelContainer.new()
	c_right.custom_minimum_size = Vector2(560, 0)
	c_right.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.56, 16, 32))
	setup_rules_view.add_child(c_right)

	var rv2 := VBoxContainer.new()
	rv2.add_theme_constant_override("separation", 14)
	c_right.add_child(rv2)
	custom_row = rv2

	var rh1 := Label.new()
	rh1.text = "RÈGLES DE LA COURSE"
	rh1.add_theme_font_size_override("font_size", 18)
	rh1.add_theme_color_override("font_color", Color.WHITE)
	rv2.add_child(rh1)
	rv2.add_child(LuzorTheme.make_hairline())

	custom_ai_btn = LuzorTheme.make_glass_button("", Vector2(0, 46), 12)
	custom_ai_btn.pressed.connect(_on_cycle_custom_ai_count)
	rv2.add_child(custom_ai_btn)

	custom_diff_btn = LuzorTheme.make_glass_button("", Vector2(0, 46), 12)
	custom_diff_btn.pressed.connect(_on_cycle_custom_ai_diff)
	rv2.add_child(custom_diff_btn)

	custom_pwr_btn = LuzorTheme.make_glass_button("", Vector2(0, 46), 12)
	custom_pwr_btn.pressed.connect(_on_toggle_custom_powerups)
	rv2.add_child(custom_pwr_btn)

	custom_laps_btn = LuzorTheme.make_glass_button("", Vector2(0, 46), 12)
	custom_laps_btn.pressed.connect(_on_cycle_custom_laps)
	rv2.add_child(custom_laps_btn)

	rv2.add_child(LuzorTheme.make_hairline())

	var rules_ok := LuzorTheme.make_primary_cta("VALIDER & RETOUR", Vector2(0, 46), 13)
	rules_ok.pressed.connect(_show_setup_subview.bind("OVERVIEW"))
	rv2.add_child(rules_ok)

	return root


# ==============================================================================
# PAGE 3 : GARAGE 3D (Blur-Inspired Clean Showroom + Aperçu / Couleur / Atelier)
# ==============================================================================
func _build_page_garage() -> Control:
	var root := _make_page_root()

	var spec_box := PanelContainer.new()
	spec_box.anchor_left = 1.0; spec_box.anchor_right = 1.0
	spec_box.anchor_top = 0.0; spec_box.anchor_bottom = 1.0
	spec_box.offset_left = -388; spec_box.offset_right = -36
	spec_box.offset_top = 12; spec_box.offset_bottom = -112
	spec_box.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.50, 14, 24))
	root.add_child(spec_box)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 12)
	spec_box.add_child(sv)

	car_brand_lbl = Label.new()
	car_brand_lbl.add_theme_font_size_override("font_size", 11)
	car_brand_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	sv.add_child(car_brand_lbl)

	car_name_lbl = Label.new()
	car_name_lbl.add_theme_font_size_override("font_size", 24)
	car_name_lbl.add_theme_color_override("font_color", Color.WHITE)
	sv.add_child(car_name_lbl)

	# Clean Blur-style submode switch (keeps 1 focus per view!)
	var g_tabs := HBoxContainer.new()
	g_tabs.add_theme_constant_override("separation", 6)
	sv.add_child(g_tabs)
	for td in [["SPECS", "APERÇU"], ["PAINT", "COULEUR [P/X]"], ["UPGRADES", "ATELIER [U/Y]"]]:
		var tb := LuzorTheme.make_glass_button(td[1], Vector2(104, 32), 10)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(_set_garage_submode.bind(td[0]))
		g_tabs.add_child(tb)
		garage_tab_btns[td[0]] = tb

	sv.add_child(LuzorTheme.make_hairline())

	# --- SUBMODE A: SPECS (Clean Stat Bars) ---
	garage_specs_box = VBoxContainer.new()
	(garage_specs_box as VBoxContainer).add_theme_constant_override("separation", 13)
	sv.add_child(garage_specs_box)

	var stat_defs := [
		["speed", "VITESSE"],
		["accel", "ACCÉLÉRATION"],
		["handling", "MANIABILITÉ"],
		["resistance", "RÉSISTANCE"],
		["nitro", "NITRO"],
	]
	for sd in stat_defs:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		garage_specs_box.add_child(row)
		var lbl := Label.new()
		lbl.text = sd[1]
		lbl.custom_minimum_size = Vector2(110, 0)
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		row.add_child(lbl)
		var bar := LuzorTheme.make_progress_bar(10.0)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bar)
		stat_bars[sd[0]] = bar

	# --- SUBMODE B: PAINT (Blur Re-Spray View with Keyboard/Gamepad Focus Rings!) ---
	garage_paint_box = VBoxContainer.new()
	(garage_paint_box as VBoxContainer).add_theme_constant_override("separation", 12)
	garage_paint_box.visible = false
	sv.add_child(garage_paint_box)

	garage_paint_name_lbl = Label.new()
	garage_paint_name_lbl.text = "CHOISISSEZ UNE PEINTURE"
	garage_paint_name_lbl.add_theme_font_size_override("font_size", 12)
	garage_paint_name_lbl.add_theme_color_override("font_color", Color.WHITE)
	garage_paint_box.add_child(garage_paint_name_lbl)

	var swatch_grid := GridContainer.new()
	swatch_grid.columns = 4
	swatch_grid.add_theme_constant_override("h_separation", 10)
	swatch_grid.add_theme_constant_override("v_separation", 10)
	garage_paint_box.add_child(swatch_grid)
	for sw in PAINT_SWATCHES:
		var sb := Button.new()
		sb.custom_minimum_size = Vector2(72, 42)
		sb.tooltip_text = sw["name"]
		var sst := StyleBoxFlat.new()
		sst.bg_color = sw["color"]
		sst.border_color = Color(1.0, 1.0, 1.0, 0.25)
		sst.set_border_width_all(1)
		sst.set_corner_radius_all(8)
		var sst_f := sst.duplicate() as StyleBoxFlat
		sst_f.border_color = Color.WHITE
		sst_f.set_border_width_all(3)
		sb.add_theme_stylebox_override("normal", sst)
		sb.add_theme_stylebox_override("hover", sst_f)
		sb.add_theme_stylebox_override("pressed", sst_f)
		sb.add_theme_stylebox_override("focus", sst_f)
		sb.focus_entered.connect(func():
			if garage_paint_name_lbl:
				garage_paint_name_lbl.text = "PEINTURE : %s" % str(sw["name"]).to_upper()
		)
		sb.pressed.connect(_on_paint_selected.bind(sw["color"], sw["name"]))
		swatch_grid.add_child(sb)

	# --- SUBMODE C: MECHANICAL UPGRADES (Atelier Niv 0-5) ---
	garage_upgrades_box = VBoxContainer.new()
	(garage_upgrades_box as VBoxContainer).add_theme_constant_override("separation", 8)
	garage_upgrades_box.visible = false
	sv.add_child(garage_upgrades_box)

	var up_defs := [
		["engine", "MOTEUR"],
		["transmission", "BOÎTE"],
		["tires", "PNEUS"],
		["chassis", "CHÂSSIS"],
		["nitro", "NITRO"],
	]
	for ud in up_defs:
		var ub := LuzorTheme.make_glass_button(ud[1], Vector2(0, 36), 11)
		ub.pressed.connect(_on_buy_upgrade.bind(ud[0]))
		garage_upgrades_box.add_child(ub)
		upgrade_btns[ud[0]] = ub

	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; sv.add_child(sp)

	action_btn = LuzorTheme.make_primary_cta("ÉQUIPER", Vector2(0, 46), 13)
	action_btn.pressed.connect(_on_garage_action_pressed)
	sv.add_child(action_btn)

	status_toast_lbl = Label.new()
	status_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_toast_lbl.add_theme_font_size_override("font_size", 11)
	status_toast_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	sv.add_child(status_toast_lbl)

	# Bottom 8-Car Selector Strip
	var strip_panel := PanelContainer.new()
	strip_panel.anchor_left = 0.0; strip_panel.anchor_right = 1.0
	strip_panel.anchor_top = 1.0; strip_panel.anchor_bottom = 1.0
	strip_panel.offset_left = 36; strip_panel.offset_right = -36
	strip_panel.offset_top = -90; strip_panel.offset_bottom = -8
	strip_panel.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.44, 12, 12))
	root.add_child(strip_panel)

	var strip_h := HBoxContainer.new()
	strip_h.alignment = BoxContainer.ALIGNMENT_CENTER
	strip_h.add_theme_constant_override("separation", 8)
	strip_panel.add_child(strip_h)

	for c in CarDatabase.CARS:
		var cid: String = c["id"]
		var cb := LuzorTheme.make_glass_button("%s\nCLASSE %s" % [c["name"], c["car_class"]], Vector2(118, 52), 10)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.pressed.connect(_on_car_selected.bind(cid))
		strip_h.add_child(cb)
		car_strip_btns[cid] = cb

	return root


# ==============================================================================
# PAGE 4 : PROFIL (Driver License & Circuit Records)
# ==============================================================================
func _build_page_profile() -> Control:
	var root := _make_page_root()

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 56; hbox.offset_right = -56
	hbox.offset_top = 24; hbox.offset_bottom = -32
	hbox.add_theme_constant_override("separation", 24)
	root.add_child(hbox)

	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.46, 14, 28))
	hbox.add_child(left)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 16)
	left.add_child(lv)

	var lt := Label.new()
	lt.text = "LICENCE PILOTE"
	lt.add_theme_font_size_override("font_size", 18)
	lt.add_theme_color_override("font_color", Color.WHITE)
	lv.add_child(lt)
	lv.add_child(LuzorTheme.make_hairline())

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	lv.add_child(name_row)

	prof_name_edit = LineEdit.new()
	prof_name_edit.text = GameState.player_name
	prof_name_edit.placeholder_text = "Votre pseudo de pilote..."
	prof_name_edit.max_length = 20
	prof_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prof_name_edit.custom_minimum_size = Vector2(0, 38)
	prof_name_edit.add_theme_font_size_override("font_size", 13)
	prof_name_edit.add_theme_color_override("font_color", Color.WHITE)
	var le_st := LuzorTheme.make_glass_panel(false, 0.35, 8, 10)
	prof_name_edit.add_theme_stylebox_override("normal", le_st)
	prof_name_edit.add_theme_stylebox_override("focus", LuzorTheme.make_glass_panel(true, 0.50, 8, 10))
	prof_name_edit.text_submitted.connect(func(_t): _on_save_player_name())
	name_row.add_child(prof_name_edit)

	prof_save_btn = LuzorTheme.make_primary_cta("ENREGISTRER", Vector2(130, 38), 11)
	prof_save_btn.pressed.connect(_on_save_player_name)
	name_row.add_child(prof_save_btn)

	prof_name_status_lbl = Label.new()
	prof_name_status_lbl.add_theme_font_size_override("font_size", 11)
	prof_name_status_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	lv.add_child(prof_name_status_lbl)

	prof_xp_bar = LuzorTheme.make_progress_bar(1000.0)
	lv.add_child(prof_xp_bar)

	prof_stats_lbl = Label.new()
	prof_stats_lbl.add_theme_font_size_override("font_size", 15)
	prof_stats_lbl.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)
	lv.add_child(prof_stats_lbl)

	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.46, 14, 28))
	hbox.add_child(right)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 16)
	right.add_child(rv)

	var rt := Label.new()
	rt.text = "RECORDS PAR CIRCUIT"
	rt.add_theme_font_size_override("font_size", 18)
	rt.add_theme_color_override("font_color", Color.WHITE)
	rv.add_child(rt)
	rv.add_child(LuzorTheme.make_hairline())

	prof_records_lbl = Label.new()
	prof_records_lbl.add_theme_font_size_override("font_size", 15)
	prof_records_lbl.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)
	rv.add_child(prof_records_lbl)

	return root


# ==============================================================================
# PAGE 5 : PARAMÈTRES (Airy 3-Column Monochrome Smoked-Glass Configuration)
# ==============================================================================
func _build_page_settings() -> Control:
	var root := _make_page_root()

	var main_v := VBoxContainer.new()
	main_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_v.offset_left = 56; main_v.offset_right = -56
	main_v.offset_top = 18; main_v.offset_bottom = -28
	main_v.add_theme_constant_override("separation", 22)
	root.add_child(main_v)

	var tit := Label.new()
	tit.text = "PARAMÈTRES"
	tit.add_theme_font_size_override("font_size", 24)
	tit.add_theme_color_override("font_color", Color.WHITE)
	main_v.add_child(tit)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 22)
	main_v.add_child(cols)
	settings_main_cols = cols

	# COLUMN 1: AUDIO
	var c1 := PanelContainer.new()
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c1.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.46, 14, 24))
	cols.add_child(c1)
	var v1 := VBoxContainer.new()
	v1.add_theme_constant_override("separation", 16)
	c1.add_child(v1)
	var h1 := Label.new(); h1.text = "AUDIO"; h1.add_theme_font_size_override("font_size", 13); h1.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT); v1.add_child(h1)
	v1.add_child(LuzorTheme.make_hairline())

	var mr := HBoxContainer.new(); v1.add_child(mr)
	var ml := Label.new(); ml.text = "Musique"; ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ml.add_theme_color_override("font_color", LuzorTheme.COL_MUTED); mr.add_child(ml)
	music_val_lbl = Label.new(); music_val_lbl.add_theme_color_override("font_color", Color.WHITE); mr.add_child(music_val_lbl)
	var m_sl := LuzorTheme.make_slider(GameState.music_volume)
	m_sl.value_changed.connect(_on_music_vol_changed)
	v1.add_child(m_sl)

	var fxr := HBoxContainer.new(); v1.add_child(fxr)
	var fxl := Label.new(); fxl.text = "Moteur et effets"; fxl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; fxl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED); fxr.add_child(fxl)
	sfx_val_lbl = Label.new(); sfx_val_lbl.add_theme_color_override("font_color", Color.WHITE); fxr.add_child(sfx_val_lbl)
	var fx_sl := LuzorTheme.make_slider(GameState.sfx_volume)
	fx_sl.value_changed.connect(_on_sfx_vol_changed)
	v1.add_child(fx_sl)

	# COLUMN 2: PILOTAGE
	var c2 := PanelContainer.new()
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c2.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.46, 14, 24))
	cols.add_child(c2)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 16)
	c2.add_child(v2)
	var h2 := Label.new(); h2.text = "PILOTAGE"; h2.add_theme_font_size_override("font_size", 13); h2.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT); v2.add_child(h2)
	v2.add_child(LuzorTheme.make_hairline())

	assist_btn = LuzorTheme.make_glass_button("", Vector2(0, 44), 12)
	assist_btn.pressed.connect(_on_toggle_assist)
	v2.add_child(assist_btn)

	sens_btn = LuzorTheme.make_glass_button("", Vector2(0, 44), 12)
	sens_btn.pressed.connect(_on_cycle_sensitivity)
	v2.add_child(sens_btn)

	fx_btn = LuzorTheme.make_glass_button("", Vector2(0, 44), 12)
	fx_btn.pressed.connect(_on_toggle_speed_fx)
	v2.add_child(fx_btn)

	# COLUMN 3: AFFICHAGE & COMMANDES
	var c3 := PanelContainer.new()
	c3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c3.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.46, 14, 24))
	cols.add_child(c3)
	var v3 := VBoxContainer.new()
	v3.add_theme_constant_override("separation", 16)
	c3.add_child(v3)
	var h3 := Label.new(); h3.text = "AFFICHAGE & STUDIO"; h3.add_theme_font_size_override("font_size", 13); h3.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT); v3.add_child(h3)
	v3.add_child(LuzorTheme.make_hairline())

	qual_btn = LuzorTheme.make_glass_button("", Vector2(0, 44), 12)
	qual_btn.pressed.connect(_on_cycle_quality)
	v3.add_child(qual_btn)

	fs_btn = LuzorTheme.make_glass_button("", Vector2(0, 44), 12)
	fs_btn.pressed.connect(_on_toggle_fullscreen)
	v3.add_child(fs_btn)

	var remap_open_b := LuzorTheme.make_primary_cta("CONFIGURER LES TOUCHES", Vector2(0, 44), 12)
	remap_open_b.pressed.connect(_on_open_controls_remap)
	v3.add_child(remap_open_b)

	var cred := Label.new()
	cred.text = "LUZOR  •  NELSIUS STUDIO\nManettes Xbox / PlayStation détectées automatiquement."
	cred.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cred.add_theme_font_size_override("font_size", 11)
	cred.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	v3.add_child(cred)

	# DEDICATED KEYBOARD & GAMEPAD REMAPPING VIEW (Inside Settings Page)
	controls_subpanel = PanelContainer.new()
	controls_subpanel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	controls_subpanel.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.50, 14, 24))
	controls_subpanel.visible = false
	main_v.add_child(controls_subpanel)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 12)
	controls_subpanel.add_child(cv)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	cv.add_child(top_bar)

	for m_def in [["P1", "JOUEUR 1 (CLAVIER)"], ["P2", "JOUEUR 2 (CLAVIER)"], ["JOY", "MANETTE (XBOX / PS)"]]:
		var mb := LuzorTheme.make_glass_button(m_def[1], Vector2(185, 36), 11)
		mb.pressed.connect(_on_select_remap_mode.bind(m_def[0]))
		top_bar.add_child(mb)
		remap_mode_btns[m_def[0]] = mb

	var sp_c := Control.new(); sp_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top_bar.add_child(sp_c)

	var rst_b := LuzorTheme.make_glass_button("PAR DÉFAUT", Vector2(130, 36), 11)
	rst_b.pressed.connect(_on_reset_controls)
	top_bar.add_child(rst_b)

	var back_c := LuzorTheme.make_primary_cta("ENREGISTRER & RETOUR", Vector2(185, 36), 11)
	back_c.pressed.connect(_on_close_controls_remap)
	top_bar.add_child(back_c)

	cv.add_child(LuzorTheme.make_hairline())

	remap_help_lbl = Label.new()
	remap_help_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	remap_help_lbl.add_theme_font_size_override("font_size", 12)
	remap_help_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	cv.add_child(remap_help_lbl)

	var r_grid := GridContainer.new()
	r_grid.columns = 2
	r_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r_grid.add_theme_constant_override("h_separation", 24)
	r_grid.add_theme_constant_override("v_separation", 8)
	cv.add_child(r_grid)

	var act_defs := [
		["gas", "Accélérer"],
		["brake", "Freiner / Reculer"],
		["left", "Tourner à gauche"],
		["right", "Tourner à droite"],
		["drift", "Drift / Frein à main"],
		["fire", "Utiliser pouvoir"],
		["rear_fire", "Tir arrière"],
		["boost", "Nitro"],
		["cycle", "Changer de slot"],
		["discard", "Jeter le pouvoir"],
	]
	for ad in act_defs:
		var r_row := HBoxContainer.new()
		r_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_grid.add_child(r_row)
		var al := Label.new()
		al.text = ad[1]
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		al.add_theme_font_size_override("font_size", 13)
		al.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)
		r_row.add_child(al)
		var kb := LuzorTheme.make_glass_button("", Vector2(170, 34), 11)
		kb.pressed.connect(_on_start_remap.bind(ad[0]))
		r_row.add_child(kb)
		remap_btns[ad[0]] = kb

	cv.add_child(LuzorTheme.make_hairline())
	remap_live_test_lbl = Label.new()
	remap_live_test_lbl.text = "TEST MANETTE EN DIRECT : Appuyez sur un bouton ou bougez un stick de votre manette pour vérifier qu'elle est reconnue."
	remap_live_test_lbl.add_theme_font_size_override("font_size", 11)
	remap_live_test_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	cv.add_child(remap_live_test_lbl)

	return root


func _play_studio_intro(start_at_policies: bool = false) -> void:
	# AAA 3-Stage Opening Sequence: 1. LUZOR Logo -> 2. NELSIUS STUDIO -> 3. Policies & Warnings (Any Key to Continue)
	if intro_overlay and is_instance_valid(intro_overlay):
		intro_overlay.queue_free()
	var splash := ColorRect.new()
	splash.set_anchors_preset(Control.PRESET_FULL_RECT)
	splash.color = Color(0.02, 0.025, 0.035, 1.0)
	ui_layer.add_child(splash)
	intro_overlay = splash

	# Stage 1: LUZOR Logo
	var s1 := CenterContainer.new()
	s1.set_anchors_preset(Control.PRESET_FULL_RECT)
	s1.modulate.a = 0.0
	splash.add_child(s1)
	s1.add_child(_make_logo_rect(Vector2(540, 120)))

	# Stage 2: NELSIUS STUDIO
	var s2 := CenterContainer.new()
	s2.set_anchors_preset(Control.PRESET_FULL_RECT)
	s2.modulate.a = 0.0
	splash.add_child(s2)
	var sv2 := VBoxContainer.new()
	sv2.alignment = BoxContainer.ALIGNMENT_CENTER
	sv2.add_theme_constant_override("separation", 10)
	s2.add_child(sv2)
	var st_title := Label.new()
	st_title.text = "N E L S I U S   S T U D I O"
	st_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st_title.add_theme_font_size_override("font_size", 32)
	st_title.add_theme_color_override("font_color", Color.WHITE)
	sv2.add_child(st_title)
	var st_sub := Label.new()
	st_sub.text = "ORIGINAL RACING EXPERIENCE"
	st_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st_sub.add_theme_font_size_override("font_size", 12)
	st_sub.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	sv2.add_child(st_sub)

	# Stage 3: Game Policies & Warnings (Press Any Key / Button / Click)
	var s3 := CenterContainer.new()
	s3.set_anchors_preset(Control.PRESET_FULL_RECT)
	s3.modulate.a = 1.0 if start_at_policies else 0.0
	splash.add_child(s3)

	var p_card := PanelContainer.new()
	p_card.custom_minimum_size = Vector2(760, 0)
	p_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.72, 16, 36))
	s3.add_child(p_card)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 16)
	p_card.add_child(pv)

	var p_logo := _make_logo_rect(Vector2(180, 40))
	pv.add_child(p_logo)

	var p_tit := Label.new()
	p_tit.text = "CONDITIONS D'UTILISATION & AVERTISSEMENTS"
	p_tit.add_theme_font_size_override("font_size", 18)
	p_tit.add_theme_color_override("font_color", Color.WHITE)
	pv.add_child(p_tit)

	pv.add_child(LuzorTheme.make_hairline())

	var p_body := Label.new()
	p_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p_body.add_theme_font_size_override("font_size", 13)
	p_body.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	p_body.text = "AVERTISSEMENT PHOTOSENSIBILITÉ — Ce jeu contient des effets lumineux rapides, des éclairs d'énergie et des séquences à haute vitesse. Faites des pauses régulières.\n\nCONFIDENTIALITÉ & SAUVEGARDE — Votre progression (profil, garage, records fantômes et touches personnalisées) est enregistrée localement sur votre appareil. Aucune donnée personnelle n'est collectée.\n\nPROPRIÉTÉ INTELLECTUELLE — LUZOR est une création originale de NELSIUS STUDIO. Tous droits réservés."
	pv.add_child(p_body)

	pv.add_child(LuzorTheme.make_hairline())

	var p_prompt := Label.new()
	p_prompt.text = "APPUYEZ SUR N'IMPORTE QUELLE TOUCHE POUR ACCEPTER ET CONTINUER"
	p_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_prompt.add_theme_font_size_override("font_size", 12)
	p_prompt.add_theme_color_override("font_color", Color.WHITE)
	pv.add_child(p_prompt)

	if start_at_policies:
		waiting_policy_accept = true
		return

	var tw := create_tween()
	tw.tween_property(s1, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(1.3)
	tw.tween_property(s1, "modulate:a", 0.0, 0.45)
	tw.tween_property(s2, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(1.2)
	tw.tween_property(s2, "modulate:a", 0.0, 0.45)
	tw.tween_property(s3, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC)
	tw.chain().tween_callback(func(): waiting_policy_accept = true)


func _switch_page(page: Page, play_sound: bool = true) -> void:
	if play_sound:
		_play_ui_sfx(SFX_CLICK)
	current_page = page
	for k in pages.keys():
		var ctrl := pages[k] as Control
		ctrl.visible = (k == page)
		if k == page and play_sound:
			ctrl.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_property(ctrl, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC)
		else:
			ctrl.modulate.a = 1.0
	for k in nav_tabs.keys():
		var is_active: bool = (k == page) or (k == Page.RACE_SETUP and page == Page.CIRCUITS) or (k == Page.HOME and page == Page.ONLINE)
		LuzorTheme.set_nav_tab_active(nav_tabs[k] as Button, is_active)

	frosted_bg.visible = (page == Page.CAREER or page == Page.CIRCUITS or page == Page.RACE_SETUP or page == Page.LAN or page == Page.ONLINE or page == Page.PROFILE or page == Page.SETTINGS)

	if page == Page.LAN:
		if not NetworkManager.is_multiplayer_active():
			NetworkManager.start_lan_discovery()
		_refresh_lan_page()
	elif not return_to_lan:
		NetworkManager.stop_lan_discovery()
	if page == Page.ONLINE:
		if NetworkManager.is_online_active:
			_switch_page(Page.LAN, false)
			return
		_on_online_rooms_updated([])
		if NetworkManager.is_online_connected:
			NetworkManager.request_online_rooms()

	if page == Page.GARAGE:
		preview_car_id = GameState.equipped_car_id
		garage_submode = "SPECS"
		_spawn_showroom_car(preview_car_id)
		_refresh_garage_info()
	else:
		_spawn_showroom_car(GameState.equipped_car_id)

	_refresh_header()
	_refresh_home_summary()
	_refresh_career_page()
	_refresh_circuits_page()
	_refresh_race_setup_page()
	_refresh_profile_page()
	_refresh_settings_page()
	_refresh_footer_hints()
	if page == Page.RACE_SETUP:
		_show_setup_subview("OVERVIEW")
	call_deferred("_focus_first_button_in", pages[page])


func _refresh_footer_hints() -> void:
	if footer_hints_lbl == null:
		return
	match current_page:
		Page.GARAGE:
			footer_hints_lbl.text = "[Entrée / A] Valider   •   [P / X] Peinture   •   [U / Y] Atelier   •   [Q / E] Changer voiture   •   [Échap / B] Retour"
		Page.PROFILE:
			footer_hints_lbl.text = "[Entrée / A] Éditer / Valider   •   [Échap / B] Quitter champ / Retour   •   [LB / RB] Onglets"
		_:
			footer_hints_lbl.text = "[Entrée / A] Valider   •   [Échap / B] Retour   •   [Flèches / Stick] Naviguer   •   [LB / RB  ou  [ / ]] Onglets"


func _focus_first_button_in(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is Control and not (node as Control).visible:
		return
	if node is Button and not (node as Button).disabled and (node as Button).focus_mode != Control.FOCUS_NONE:
		(node as Button).grab_focus()
		return
	for ch in node.get_children():
		if ch is Control and (ch as Control).visible:
			if ch is Button and not (ch as Button).disabled:
				(ch as Button).grab_focus()
				return
			_focus_first_button_in(ch)
			if get_viewport().gui_get_focus_owner() != null:
				return


func _play_ui_sfx(s: AudioStream) -> void:
	if ui_sfx and s:
		ui_sfx.stream = s
		ui_sfx.play()


func _refresh_header() -> void:
	header_level_lbl.text = "NIV. %d  •  %s" % [GameState.level, GameState.player_name.to_upper()]
	header_coins_lbl.text = "%d PIÈCES" % GameState.coins
	header_fans_lbl.text = "%d FANS" % GameState.fans


func _refresh_home_summary() -> void:
	var c_spec: Dictionary = GameState.get_equipped_car_spec()
	var t_spec: Dictionary = TrackDatabase.get_track(GameState.selected_track_id)
	var tod := "NUIT NÉON" if GameState.selected_time_of_day == "NIGHT" else "JOUR"
	home_car_lbl.text = "%s  —  CLASSE %s" % [str(c_spec["name"]).to_upper(), c_spec["car_class"]]
	home_track_lbl.text = "%s  •  %s  •  %s" % [str(t_spec["name"]).to_upper(), tod, GameState.get_active_controls_summary()]


func _refresh_career_page() -> void:
	if career_progress_lbl:
		career_progress_lbl.text = "%d / %d ÉPREUVES TERMINÉES" % [GameState.completed_career_events.size(), CareerDatabase.EVENTS.size()]
	for ev in CareerDatabase.EVENTS:
		var eid: String = ev["id"]
		var done: bool = eid in GameState.completed_career_events
		var lbl: Label = career_status_lbls.get(eid)
		if lbl:
			lbl.text = "TERMINÉE" if done else "DISPONIBLE"
			lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT if done else LuzorTheme.COL_SUBTLE)


func _on_launch_career_event(eid: String) -> void:
	if is_loading_race:
		return
	_play_ui_sfx(SFX_CONFIRM)
	var ev: Dictionary = CareerDatabase.get_event(eid)
	GameState.game_mode = "CAREER"
	GameState.active_career_event_id = eid
	GameState.selected_track_id = str(ev["track_id"])
	GameState.selected_time_of_day = str(ev["time_of_day"])
	GameState.save_profile()
	_launch_race_with_loader()


func _on_set_race_mode(mode_id: String) -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.game_mode = mode_id
	_refresh_circuits_page()
	_refresh_home_summary()


func _refresh_circuits_page() -> void:
	for tid in circuit_cards.keys():
		var is_sel: bool = (tid == GameState.selected_track_id)
		(circuit_cards[tid] as PanelContainer).add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(is_sel, 0.56 if is_sel else 0.40, 12, 16))
		var b: Button = circuit_btns[tid]
		b.text = "SÉLECTIONNÉ" if is_sel else "VOIR L'APERÇU"
		LuzorTheme.set_glass_button_active(b, is_sel)

	var spec: Dictionary = TrackDatabase.get_track(GameState.selected_track_id)
	if preview_aerial_rect:
		var prev_path := "res://assets/ui/previews/%s.png" % GameState.selected_track_id
		if ResourceLoader.exists(prev_path):
			preview_aerial_rect.texture = load(prev_path) as Texture2D
	if preview_map:
		preview_map.set_track(spec)
	if preview_region_lbl:
		preview_region_lbl.text = str(spec["region"]).to_upper()
	if preview_title_lbl:
		preview_title_lbl.text = str(spec["name"]).to_upper()
	if preview_desc_lbl:
		preview_desc_lbl.text = str(spec["subtitle"])
	if preview_specs_lbl:
		var theme_str := str(spec.get("theme", "HARBOR"))
		var surf := "TERRE ROUGE LATÉRITE" if theme_str == "SAVANNA" else ("ASPHALTE URBAIN 2K" if theme_str == "NEON_CITY" else "ASPHALTE PORTUAIRE")
		var fork := "BIFURCATION ACTIVE (ZONE VERTE)" if bool(spec.get("has_split_route", false)) else "TRACÉ CONTINU"
		var rec := "AUCUN RECORD"
		if GameState.best_times.has(GameState.selected_track_id):
			var s: float = float(GameState.best_times[GameState.selected_track_id])
			rec = "RECORD %02d:%05.2f" % [int(s / 60.0), fmod(s, 60.0)]
		var m_tit := str(spec.get("music_title", "Thème LUZOR")).to_upper()
		preview_specs_lbl.text = "%s  •  %s  •  BO : %s  •  %s" % [surf, fork, m_tit, rec]

	if custom_row:
		var show_custom := (GameState.game_mode != "TIME_TRIAL")
		custom_row.visible = show_custom
		if custom_ai_btn:
			var max_ai := 4 if GameState.game_mode == "SPLIT_SCREEN" else 5
			var eff_ai := mini(GameState.custom_ai_count, max_ai)
			custom_ai_btn.text = "IA : DÉSACTIVÉES" if eff_ai == 0 else "IA : %d RIVAUX" % eff_ai
			LuzorTheme.set_glass_button_active(custom_ai_btn, eff_ai > 0)
		if custom_diff_btn:
			var d_lbl := "DÉBUTANT" if GameState.custom_ai_difficulty == "EASY" else ("PRO" if GameState.custom_ai_difficulty == "PRO" else "NORMAL")
			custom_diff_btn.text = "PERF IA : %s" % d_lbl
			LuzorTheme.set_glass_button_active(custom_diff_btn, GameState.custom_ai_difficulty == "PRO")
		if custom_pwr_btn:
			custom_pwr_btn.text = "POUVOIRS : ACTIVÉS" if GameState.custom_powerups_enabled else "POUVOIRS : OFF"
			LuzorTheme.set_glass_button_active(custom_pwr_btn, GameState.custom_powerups_enabled)
		if custom_laps_btn:
			custom_laps_btn.text = "TOURS : %d" % GameState.custom_laps

	LuzorTheme.set_glass_button_active(day_btn, GameState.selected_time_of_day == "DAY")
	LuzorTheme.set_glass_button_active(night_btn, GameState.selected_time_of_day == "NIGHT")
	if mode_quick_btn and mode_tt_btn and mode_split_btn:
		LuzorTheme.set_glass_button_active(mode_quick_btn, GameState.game_mode == "QUICK_RACE")
		LuzorTheme.set_glass_button_active(mode_tt_btn, GameState.game_mode == "TIME_TRIAL")
		LuzorTheme.set_glass_button_active(mode_split_btn, GameState.game_mode == "SPLIT_SCREEN")


func _set_garage_submode(mode: String) -> void:
	_play_ui_sfx(SFX_CLICK)
	garage_submode = mode
	_refresh_garage_info()
	if mode == "PAINT" and garage_paint_box:
		call_deferred("_focus_first_button_in", garage_paint_box)
	elif mode == "UPGRADES" and garage_upgrades_box:
		call_deferred("_focus_first_button_in", garage_upgrades_box)
	elif action_btn:
		call_deferred("_focus_first_button_in", pages[Page.GARAGE])


func _cycle_garage_car(dir: int) -> void:
	var idx := 0
	for i in range(CarDatabase.CARS.size()):
		if str(CarDatabase.CARS[i]["id"]) == preview_car_id:
			idx = i
			break
	var nxt_id := str(CarDatabase.CARS[(idx + dir + CarDatabase.CARS.size()) % CarDatabase.CARS.size()]["id"])
	_on_car_selected(nxt_id)


func _refresh_garage_info() -> void:
	var spec: Dictionary = GameState.get_effective_car_spec(preview_car_id)
	var owned: bool = GameState.is_car_owned(preview_car_id)
	var ups: Dictionary = GameState.get_car_upgrades(preview_car_id)
	car_name_lbl.text = str(spec["name"]).to_upper()
	car_brand_lbl.text = "%s  •  CLASSE %s" % [str(spec["brand"]).to_upper(), spec["car_class"]]
	if garage_specs_box:
		garage_specs_box.visible = (garage_submode == "SPECS")
	if garage_paint_box:
		garage_paint_box.visible = (garage_submode == "PAINT")
	if garage_upgrades_box:
		garage_upgrades_box.visible = (garage_submode == "UPGRADES")
	for tk in garage_tab_btns.keys():
		LuzorTheme.set_glass_button_active(garage_tab_btns[tk] as Button, tk == garage_submode)
	for key in stat_bars.keys():
		(stat_bars[key] as ProgressBar).value = float(spec.get(key, 5))
	for cid in car_strip_btns.keys():
		LuzorTheme.set_glass_button_active(car_strip_btns[cid] as Button, cid == preview_car_id)

	var part_names := {"engine": "MOTEUR", "transmission": "BOÎTE", "tires": "PNEUS", "chassis": "CHÂSSIS", "nitro": "NITRO"}
	for pkey in upgrade_btns.keys():
		var ub: Button = upgrade_btns[pkey]
		var lvl: int = int(ups.get(pkey, 0))
		if not owned:
			ub.text = "%s  (VERROUILLÉ)" % part_names[pkey]
		elif lvl >= 5:
			ub.text = "%s  MAX (5/5)" % part_names[pkey]
		else:
			ub.text = "%s %d/5  •  %d" % [part_names[pkey], lvl, GameState.get_upgrade_cost(lvl)]
		LuzorTheme.set_glass_button_active(ub, owned and lvl > 0)

	status_toast_lbl.text = ""
	if preview_car_id == GameState.equipped_car_id:
		action_btn.text = "VOITURE ÉQUIPÉE"
	elif owned:
		action_btn.text = "ÉQUIPER"
	else:
		action_btn.text = "ACHETER  (%d PIÈCES)" % int(spec["price"])


func _refresh_profile_page() -> void:
	var next_xp := GameState.xp_for_next_level(GameState.level)
	prof_xp_bar.max_value = float(next_xp)
	prof_xp_bar.value = float(GameState.xp)
	var wr := int(round(100.0 * float(GameState.wins) / maxf(1.0, float(GameState.races_completed))))
	prof_stats_lbl.text = "Pilote : %s\nNiveau %d  (%d / %d XP)\n\nCourses : %d\nVictoires : %d (%d%%)\nGarage : %d / %d véhicules\nPièces : %d   •   Fans : %d" % [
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
			lines.append("%s   —   %02d:%05.2f" % [t["name"], int(sec / 60.0), fmod(sec, 60.0)])
		else:
			lines.append("%s   —   Aucun record" % t["name"])
	prof_records_lbl.text = "\n\n".join(lines)


func _refresh_settings_page() -> void:
	music_val_lbl.text = "%d%%" % int(round(GameState.music_volume * 100.0))
	sfx_val_lbl.text = "%d%%" % int(round(GameState.sfx_volume * 100.0))
	assist_btn.text = "AIDE DIRECTION : ACTIVÉE" if GameState.steer_assist else "AIDE DIRECTION : DÉSACTIVÉE"
	LuzorTheme.set_glass_button_active(assist_btn, GameState.steer_assist)
	var s_txt := "DOUCE" if GameState.steer_sensitivity < 0.9 else ("NERVEUSE" if GameState.steer_sensitivity > 1.1 else "NORMALE")
	sens_btn.text = "SENSIBILITÉ VOLANT : %s" % s_txt
	fx_btn.text = "EFFETS VITESSE HUD : ACTIVÉS" if GameState.speed_fx_enabled else "EFFETS VITESSE HUD : DÉSACTIVÉS"
	LuzorTheme.set_glass_button_active(fx_btn, GameState.speed_fx_enabled)
	var q_txt := "BAS (PERF)" if GameState.graphics_quality == "LOW" else ("ÉLEVÉ (AgX+SSAO)" if GameState.graphics_quality == "HIGH" else "MOYEN (AgX)")
	if qual_btn:
		qual_btn.text = "QUALITÉ : %s" % q_txt
		LuzorTheme.set_glass_button_active(qual_btn, GameState.graphics_quality == "HIGH")
	fs_btn.text = "AFFICHAGE : PLEIN ÉCRAN" if GameState.fullscreen else "AFFICHAGE : FENÊTRÉ"
	LuzorTheme.set_glass_button_active(fs_btn, GameState.fullscreen)
	_refresh_remap_ui()


func _on_select_track(tid: String) -> void:
	_play_ui_sfx(SFX_CONFIRM)
	GameState.selected_track_id = tid
	var t_spec: Dictionary = TrackDatabase.get_track(tid)
	GameState.selected_time_of_day = t_spec["default_time"]
	GameState.save_profile()
	_apply_showroom_sky_for_selected_track()
	_apply_menu_music_for_track(t_spec)
	_refresh_circuits_page()
	_refresh_home_summary()


func _apply_menu_music_for_track(t_spec: Dictionary) -> void:
	if music_player == null:
		return
	var m_path: String = str(t_spec.get("music", ""))
	if m_path != "" and ResourceLoader.exists(m_path):
		var new_s := load(m_path) as AudioStream
		if new_s and music_player.stream != new_s:
			if new_s is AudioStreamWAV:
				(new_s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			music_player.stream = new_s
			music_player.play()


func _on_set_time_of_day(tod: String) -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.selected_time_of_day = tod
	GameState.save_profile()
	_apply_showroom_sky_for_selected_track()
	_refresh_circuits_page()
	_refresh_home_summary()


func _on_car_selected(car_id: String) -> void:
	_play_ui_sfx(SFX_CLICK)
	preview_car_id = car_id
	_spawn_showroom_car(car_id)
	_refresh_garage_info()


func _on_paint_selected(col: Color, paint_name: String = "") -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.set_car_color(preview_car_id, col)
	_spawn_showroom_car(preview_car_id)
	if garage_paint_name_lbl and paint_name != "":
		garage_paint_name_lbl.text = "PEINTURE APPLIQUÉE : %s" % paint_name.to_upper()
	if status_toast_lbl and paint_name != "":
		status_toast_lbl.text = "Peinture %s appliquée" % paint_name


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
			status_toast_lbl.text = "Véhicule acheté et équipé"
		else:
			_play_ui_sfx(SFX_CLICK)
			status_toast_lbl.text = "Solde insuffisant"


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


func _on_buy_upgrade(part_key: String) -> void:
	if not GameState.is_car_owned(preview_car_id):
		_play_ui_sfx(SFX_CLICK)
		status_toast_lbl.text = "Achète d'abord ce véhicule"
		return
	if GameState.buy_car_upgrade(preview_car_id, part_key):
		_play_ui_sfx(SFX_CONFIRM)
		_refresh_header()
		_refresh_garage_info()
		status_toast_lbl.text = "Amélioration installée"
	else:
		_play_ui_sfx(SFX_CLICK)
		status_toast_lbl.text = "Niveau MAX ou solde insuffisant"


func _on_cycle_quality() -> void:
	_play_ui_sfx(SFX_CLICK)
	match GameState.graphics_quality:
		"LOW": GameState.graphics_quality = "MEDIUM"
		"MEDIUM": GameState.graphics_quality = "HIGH"
		_: GameState.graphics_quality = "LOW"
	GameState.apply_graphics_to_env(showroom_env, showroom_sun)
	GameState.save_profile()
	_refresh_settings_page()


func _on_open_controls_remap() -> void:
	_play_ui_sfx(SFX_CLICK)
	waiting_remap_action = ""
	if settings_main_cols:
		settings_main_cols.visible = false
	if controls_subpanel:
		controls_subpanel.visible = true
		call_deferred("_focus_first_button_in", controls_subpanel)
	_refresh_remap_ui()


func _on_close_controls_remap() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	GameState.save_profile()
	waiting_remap_action = ""
	if controls_subpanel:
		controls_subpanel.visible = false
	if settings_main_cols:
		settings_main_cols.visible = true
		call_deferred("_focus_first_button_in", settings_main_cols)
	_refresh_home_summary()
	if return_to_player_editor:
		return_to_player_editor = false
		_switch_page(Page.RACE_SETUP, false)
	elif return_to_lan:
		return_to_lan = false
		_switch_page(Page.LAN, false)
		_on_open_player_editor(editing_player_idx)


func _on_select_remap_mode(mode_id: String) -> void:
	_play_ui_sfx(SFX_CLICK)
	remap_target_mode = mode_id
	waiting_remap_action = ""
	_refresh_remap_ui()


func _on_start_remap(base_action: String) -> void:
	if remap_target_mode == "JOY" and base_action in ["gas", "brake", "left", "right"]:
		return
	_play_ui_sfx(SFX_CLICK)
	waiting_remap_action = base_action if remap_target_mode == "JOY" else (("p1_" if remap_target_mode == "P1" else "p2_") + base_action)
	_refresh_remap_ui()


func _on_reset_controls() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	GameState.reset_controls_to_default()
	waiting_remap_action = ""
	_refresh_remap_ui()


func _joy_btn_name(btn_idx: int) -> String:
	match btn_idx:
		JOY_BUTTON_A: return "A / Croix"
		JOY_BUTTON_B: return "B / Rond"
		JOY_BUTTON_X: return "X / Carré"
		JOY_BUTTON_Y: return "Y / Triangle"
		JOY_BUTTON_LEFT_SHOULDER: return "LB / L1"
		JOY_BUTTON_RIGHT_SHOULDER: return "RB / R1"
	return "Bouton %d" % btn_idx


func _on_cycle_custom_ai_count() -> void:
	_play_ui_sfx(SFX_CLICK)
	match GameState.custom_ai_count:
		5: GameState.custom_ai_count = 4
		4: GameState.custom_ai_count = 2
		2: GameState.custom_ai_count = 0
		_: GameState.custom_ai_count = 5
	GameState.save_profile()
	_refresh_race_setup_page()


func _on_cycle_custom_ai_diff() -> void:
	_play_ui_sfx(SFX_CLICK)
	match GameState.custom_ai_difficulty:
		"EASY": GameState.custom_ai_difficulty = "NORMAL"
		"NORMAL": GameState.custom_ai_difficulty = "PRO"
		_: GameState.custom_ai_difficulty = "EASY"
	GameState.save_profile()
	_refresh_race_setup_page()


func _on_toggle_custom_powerups() -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.custom_powerups_enabled = not GameState.custom_powerups_enabled
	GameState.save_profile()
	_refresh_race_setup_page()


func _on_cycle_custom_laps() -> void:
	_play_ui_sfx(SFX_CLICK)
	match GameState.custom_laps:
		1: GameState.custom_laps = 3
		3: GameState.custom_laps = 5
		_: GameState.custom_laps = 1
	GameState.save_profile()
	_refresh_race_setup_page()


func _refresh_remap_ui() -> void:
	for k in remap_mode_btns.keys():
		LuzorTheme.set_glass_button_active(remap_mode_btns[k] as Button, k == remap_target_mode)
	if remap_help_lbl:
		if remap_target_mode == "JOY":
			var pads := Input.get_connected_joypads()
			var pad_str := "Aucune branchée"
			if pads.size() > 0:
				var names: Array[String] = []
				for pid in pads:
					names.append("J%d: %s" % [pid + 1, Input.get_joy_name(pid)])
				pad_str = " | ".join(names)
			remap_help_lbl.text = "Manettes détectées (%d) : %s  •  Branchez 1 ou 2 manettes (USB/Bluetooth) : Manette 1 = J1, Manette 2 = J2. Gâchettes/Stick automatiques ; cliquez un bouton ci-dessous pour le modifier." % [pads.size(), pad_str]
		else:
			remap_help_lbl.text = "Cliquez sur une action puis appuyez sur la touche clavier souhaitée (Échap pour annuler)."
	for base_act in remap_btns.keys():
		var b: Button = remap_btns[base_act]
		if remap_target_mode == "JOY":
			if base_act == "gas": b.text = "Gâchette RT / R2"
			elif base_act == "brake": b.text = "Gâchette LT / L2"
			elif base_act == "left" or base_act == "right": b.text = "Stick Gauche"
			elif waiting_remap_action == base_act: b.text = "APPUYEZ BOUTON..."
			else: b.text = _joy_btn_name(GameState.get_joy_binding(base_act))
			LuzorTheme.set_glass_button_active(b, waiting_remap_action == base_act)
		else:
			var full_key: String = ("p1_" if remap_target_mode == "P1" else "p2_") + str(base_act)
			if waiting_remap_action == full_key:
				b.text = "APPUYEZ TOUCHE..."
			else:
				b.text = OS.get_keycode_string(GameState.get_key_binding(full_key))
			LuzorTheme.set_glass_button_active(b, waiting_remap_action == full_key)


func _on_save_player_name() -> void:
	if prof_name_edit == null:
		return
	var cleaned := prof_name_edit.text.strip_edges()
	if cleaned == "":
		return
	_play_ui_sfx(SFX_CONFIRM)
	GameState.player_name = cleaned
	GameState.save_profile()
	_refresh_header()
	_refresh_profile_page()
	if prof_name_status_lbl:
		prof_name_status_lbl.text = "PSEUDO ENREGISTRÉ : %s (visible en LAN et sur votre profil)" % cleaned.to_upper()


func _on_toggle_fullscreen() -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.fullscreen = not GameState.fullscreen
	GameState.apply_display_settings()
	GameState.save_profile()
	_refresh_settings_page()


func _on_select_setup_mode(m_code: String) -> void:
	_play_ui_sfx(SFX_CLICK)
	match m_code:
		"1P":
			GameState.game_mode = "QUICK_RACE"
			GameState.local_player_count = 1
		"2P":
			GameState.game_mode = "SPLIT_SCREEN"
			GameState.local_player_count = 2
		"3P":
			GameState.game_mode = "SPLIT_SCREEN"
			GameState.local_player_count = 3
		"4P":
			GameState.game_mode = "SPLIT_SCREEN"
			GameState.local_player_count = 4
		"TT":
			GameState.game_mode = "TIME_TRIAL"
			GameState.local_player_count = 1
	GameState.save_profile()
	_refresh_race_setup_page()
	_refresh_home_summary()


func _on_cycle_player_device(p_idx: int) -> void:
	_play_ui_sfx(SFX_CONFIRM)
	GameState.cycle_player_device(p_idx)
	_refresh_race_setup_page()
	_refresh_home_summary()
	if setup_pad_status_lbl:
		setup_pad_status_lbl.text = "ENREGISTRÉ ! Joueur %d utilise maintenant : %s  •  Cliquez sur LANCER LA COURSE pour jouer." % [p_idx + 1, GameState.device_display_name(GameState.player_devices[p_idx])]


func _on_cycle_player_car(p_idx: int) -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.cycle_player_car(p_idx)
	_refresh_race_setup_page()


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_race_setup_page()
	_refresh_remap_ui()
	_refresh_home_summary()
	_refresh_lan_controls_bar()


func _on_auto_assign_devices() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	GameState.auto_assign_devices()
	_refresh_race_setup_page()
	_refresh_home_summary()


func _show_setup_subview(which: String) -> void:
	if setup_overview_view:
		setup_overview_view.visible = (which == "OVERVIEW")
	if setup_player_editor_view:
		setup_player_editor_view.visible = (which == "PLAYER")
	if setup_rules_view:
		setup_rules_view.visible = (which == "RULES")
	_refresh_race_setup_page()
	var target: Control = setup_overview_view if which == "OVERVIEW" else (setup_player_editor_view if which == "PLAYER" else setup_rules_view)
	call_deferred("_focus_first_button_in", target)


func _on_open_player_editor(p_idx: int) -> void:
	_play_ui_sfx(SFX_CLICK)
	editing_player_idx = clampi(p_idx, 0, 3)
	_show_setup_subview("PLAYER")


func _on_pe_cycle_car() -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.cycle_player_car(editing_player_idx)
	_refresh_race_setup_page()


func _on_pe_cycle_device() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	GameState.cycle_player_device(editing_player_idx)
	_refresh_race_setup_page()
	_refresh_home_summary()


func _on_pe_swap_position() -> void:
	var p_cnt := clampi(GameState.local_player_count, 2, 4)
	if GameState.game_mode != "SPLIT_SCREEN" or p_cnt < 2:
		return
	_play_ui_sfx(SFX_CONFIRM)
	var next_slot := (editing_player_idx + 1) % p_cnt
	GameState.swap_player_slots(editing_player_idx, next_slot)
	editing_player_idx = next_slot
	_refresh_race_setup_page()
	_refresh_home_summary()


func _on_pe_open_keys() -> void:
	_play_ui_sfx(SFX_CLICK)
	return_to_player_editor = true
	var dev: String = "AUTO" if (GameState.game_mode != "SPLIT_SCREEN") else GameState.player_devices[editing_player_idx]
	_switch_page(Page.SETTINGS, false)
	_on_open_controls_remap()
	if dev.begins_with("JOY"):
		_on_select_remap_mode("JOY")
	elif dev == "KB2":
		_on_select_remap_mode("P2")
	else:
		_on_select_remap_mode("P1")


func _refresh_race_setup_page() -> void:
	var spec: Dictionary = TrackDatabase.get_track(GameState.selected_track_id)
	var tod := "NUIT" if GameState.selected_time_of_day == "NIGHT" else "JOUR"
	if setup_track_lbl:
		setup_track_lbl.text = "%s  •  %s" % [str(spec["name"]).to_upper(), tod]
	if setup_circuit_btn:
		setup_circuit_btn.text = "CIRCUIT : %s (%s)   •   CHANGER DE CIRCUIT  →" % [str(spec["name"]).to_upper(), tod]

	var active_code := "TT" if GameState.game_mode == "TIME_TRIAL" else ("%dP" % clampi(GameState.local_player_count, 1, 4) if GameState.game_mode == "SPLIT_SCREEN" else "1P")
	for k in setup_mode_btns.keys():
		LuzorTheme.set_glass_button_active(setup_mode_btns[k] as Button, k == active_code)

	var p_cnt := 1 if active_code == "1P" or active_code == "TT" else clampi(GameState.local_player_count, 2, 4)
	var pads := Input.get_connected_joypads()
	if setup_pad_status_lbl:
		var pad_names: Array[String] = []
		for pid in pads:
			pad_names.append("Manette %d (%s)" % [pid + 1, Input.get_joy_name(pid)])
		var pad_txt := "Aucune manette branchée" if pads.is_empty() else ", ".join(pad_names)
		setup_pad_status_lbl.text = "Manettes détectées (%d) : %s" % [pads.size(), pad_txt]

	var val: Dictionary = GameState.validate_active_players()
	var statuses: Array = val["statuses"]
	for pi in range(player_dev_rows.size()):
		player_dev_rows[pi].visible = (pi < p_cnt)
		if pi < p_cnt:
			var dev: String = "AUTO" if (p_cnt == 1) else GameState.player_devices[pi]
			var cid: String = GameState.equipped_car_id if (pi == 0 and p_cnt == 1) else GameState.player_car_ids[pi]
			var cspec: Dictionary = CarDatabase.get_car(cid)
			if pi < player_summary_lbls.size():
				player_summary_lbls[pi].text = "%s   •   %s" % [str(cspec["name"]).to_upper(), GameState.device_display_name(dev)]
			if pi < player_status_lbls.size() and pi < statuses.size():
				var st_txt := str(statuses[pi])
				player_status_lbls[pi].text = st_txt
				player_status_lbls[pi].add_theme_color_override("font_color", LuzorTheme.COL_ACCENT if st_txt == "PRÊT" else Color(1.0, 0.36, 0.30))

	if setup_warn_lbl:
		setup_warn_lbl.text = str(val["error"])
		setup_warn_lbl.visible = not bool(val["ok"])
	if setup_launch_btn:
		setup_launch_btn.disabled = not bool(val["ok"])
		setup_launch_btn.modulate.a = 1.0 if bool(val["ok"]) else 0.45

	if setup_rules_summary_btn:
		setup_rules_summary_btn.visible = (GameState.game_mode != "TIME_TRIAL")
		var max_ai := maxi(0, 6 - p_cnt) if p_cnt >= 2 else 5
		var eff_ai := mini(GameState.custom_ai_count, max_ai)
		setup_rules_summary_btn.text = "RÈGLES : %d IA • %d TOURS • %s" % [eff_ai, GameState.custom_laps, "POUVOIRS" if GameState.custom_powerups_enabled else "SANS ARMES"]

	# Refresh Dedicated 1-Player-at-a-Time Editor
	if pe_title_lbl:
		var p_labels := ["JOUEUR 1 (ROUGE)", "JOUEUR 2 (VERT)", "JOUEUR 3 (BLEU)", "JOUEUR 4 (OR)"]
		pe_title_lbl.text = "CONFIGURER  %s" % p_labels[editing_player_idx]
		var e_dev: String = "AUTO" if (p_cnt == 1) else GameState.player_devices[editing_player_idx]
		var e_cid: String = GameState.equipped_car_id if (editing_player_idx == 0 and p_cnt == 1) else GameState.player_car_ids[editing_player_idx]
		var e_spec: Dictionary = CarDatabase.get_car(e_cid)
		if pe_car_btn:
			pe_car_btn.text = "VOITURE : %s  (CLIQUEZ POUR CHANGER)" % str(e_spec["name"]).to_upper()
		if pe_dev_btn:
			pe_dev_btn.text = "PÉRIPHÉRIQUE : %s  (CLIQUEZ POUR CHANGER)" % GameState.device_display_name(e_dev)
			pe_dev_btn.disabled = (p_cnt == 1)
		if pe_swap_btn:
			var next_slot := (editing_player_idx + 1) % maxi(2, p_cnt)
			pe_swap_btn.visible = (p_cnt >= 2)
			pe_swap_btn.text = "POSITION : J%d  →  ÉCHANGER AVEC J%d" % [editing_player_idx + 1, next_slot + 1]
		if pe_status_lbl and editing_player_idx < statuses.size():
			var st2 := str(statuses[editing_player_idx])
			pe_status_lbl.text = st2
			pe_status_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT if st2 == "PRÊT" else Color(1.0, 0.36, 0.30))

	if custom_row:
		var show_rules := (GameState.game_mode != "TIME_TRIAL")
		custom_row.visible = show_rules
		if custom_ai_btn:
			var max_ai := maxi(0, 6 - p_cnt) if p_cnt >= 2 else 5
			var eff_ai := mini(GameState.custom_ai_count, max_ai)
			custom_ai_btn.text = "RIVAUX IA : DÉSACTIVÉS (0)" if eff_ai == 0 else "RIVAUX IA : %d VOITURES" % eff_ai
			LuzorTheme.set_glass_button_active(custom_ai_btn, eff_ai > 0)
		if custom_diff_btn:
			var d_lbl := "DÉBUTANT" if GameState.custom_ai_difficulty == "EASY" else ("PRO" if GameState.custom_ai_difficulty == "PRO" else "NORMAL")
			custom_diff_btn.text = "PERFORMANCE IA : %s" % d_lbl
			LuzorTheme.set_glass_button_active(custom_diff_btn, GameState.custom_ai_difficulty == "PRO")
		if custom_pwr_btn:
			custom_pwr_btn.text = "POUVOIRS : ACTIVÉS" if GameState.custom_powerups_enabled else "POUVOIRS : DÉSACTIVÉS"
			LuzorTheme.set_glass_button_active(custom_pwr_btn, GameState.custom_powerups_enabled)
		if custom_laps_btn:
			custom_laps_btn.text = "NOMBRE DE TOURS : %d" % GameState.custom_laps


func _on_tutorial_pressed() -> void:
	if is_loading_race:
		return
	_play_ui_sfx(SFX_CONFIRM)
	GameState.game_mode = "TUTORIAL"
	GameState.selected_track_id = "douala_port"
	GameState.selected_time_of_day = "DAY"
	_launch_race_with_loader()


func _on_play_pressed() -> void:
	if is_loading_race:
		return
	if GameState.game_mode == "CAREER":
		GameState.game_mode = "QUICK_RACE"
	var val: Dictionary = GameState.validate_active_players()
	if not bool(val["ok"]):
		_play_ui_sfx(SFX_CLICK)
		_switch_page(Page.RACE_SETUP, false)
		return
	_play_ui_sfx(SFX_CONFIRM)
	_launch_race_with_loader()


func _cycle_loading_tip() -> void:
	if LOADING_TIPS.is_empty() or loading_tip_lbl == null:
		return
	loading_tip_idx = (loading_tip_idx + 1) % LOADING_TIPS.size()
	loading_tip_lbl.text = LOADING_TIPS[loading_tip_idx]


func _launch_race_with_loader() -> void:
	is_loading_race = true
	var loader := Control.new()
	loader.set_anchors_preset(Control.PRESET_FULL_RECT)
	loader.modulate.a = 1.0 if capture_hold_loader else 0.0
	ui_layer.add_child(loader)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.025, 0.04, 1.0)
	loader.add_child(bg)

	var spec: Dictionary = TrackDatabase.get_track(GameState.selected_track_id)
	var prev_path := "res://assets/ui/previews/%s.png" % GameState.selected_track_id
	var prev_tex: Texture2D = load(prev_path) as Texture2D if ResourceLoader.exists(prev_path) else null
	if prev_tex != null:
		var tr := TextureRect.new()
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.texture = prev_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.modulate = Color(1.0, 1.0, 1.0, 0.22)
		loader.add_child(tr)

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.03, 0.05, 0.56)
	loader.add_child(scrim)

	# Blur-Inspired Top Mode Banner
	var mode_str := "COURSE RAPIDE"
	match GameState.game_mode:
		"CAREER": mode_str = "CARRIÈRE  •  WORLD CIRCUIT"
		"SPLIT_SCREEN": mode_str = "ÉCRAN SCINDÉ (%d JOUEURS)" % clampi(GameState.local_player_count, 2, 4)
		"LAN": mode_str = "MULTIJOUEUR LAN"
		"TIME_TRIAL": mode_str = "CONTRE-LA-MONTRE FANTÔME"
		"TUTORIAL": mode_str = "TUTORIEL INTERACTIF"

	var top_hdr := Label.new()
	top_hdr.anchor_left = 0.0; top_hdr.anchor_right = 1.0
	top_hdr.offset_left = 64; top_hdr.offset_right = -64
	top_hdr.offset_top = 34; top_hdr.offset_bottom = 66
	top_hdr.text = "PRÉPARATION DE LA COURSE   •   %s" % mode_str
	top_hdr.add_theme_font_size_override("font_size", 13)
	top_hdr.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	loader.add_child(top_hdr)

	# Blur-Style Dual-Card Row (Left: Circuit Visual + Info | Right: Race Objective & Grid Summary)
	var cards_row := HBoxContainer.new()
	cards_row.anchor_left = 0.0; cards_row.anchor_right = 1.0
	cards_row.anchor_top = 0.0; cards_row.anchor_bottom = 1.0
	cards_row.offset_left = 64; cards_row.offset_right = -64
	cards_row.offset_top = 82; cards_row.offset_bottom = -168
	cards_row.add_theme_constant_override("separation", 26)
	loader.add_child(cards_row)

	# LEFT CARD: Circuit Preview Card
	var left_card := PanelContainer.new()
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.58, 14, 22))
	cards_row.add_child(left_card)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 12)
	left_card.add_child(lv)

	if prev_tex != null:
		var shot_frame := PanelContainer.new()
		shot_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
		shot_frame.custom_minimum_size = Vector2(0, 190)
		shot_frame.clip_contents = true
		shot_frame.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.30, 10, 0))
		lv.add_child(shot_frame)
		var card_img := TextureRect.new()
		card_img.texture = prev_tex
		card_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		card_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		card_img.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_img.size_flags_vertical = Control.SIZE_EXPAND_FILL
		shot_frame.add_child(card_img)

	var reg_l := Label.new()
	reg_l.text = "%s  •  %s" % [str(spec["region"]).to_upper(), "NUIT NÉON" if GameState.selected_time_of_day == "NIGHT" else "JOUR"]
	reg_l.add_theme_font_size_override("font_size", 11)
	reg_l.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	lv.add_child(reg_l)

	var t_lbl := Label.new()
	t_lbl.text = str(spec["name"]).to_upper()
	t_lbl.add_theme_font_size_override("font_size", 26)
	t_lbl.add_theme_color_override("font_color", Color.WHITE)
	lv.add_child(t_lbl)

	var laps_n := 1 if GameState.game_mode == "TUTORIAL" else (GameState.custom_laps if GameState.game_mode != "CAREER" else 3)
	var desc_l := Label.new()
	desc_l.text = "%d TOUR%s  •  %s" % [laps_n, "S" if laps_n > 1 else "", str(spec["subtitle"])]
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.add_theme_font_size_override("font_size", 12)
	desc_l.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	lv.add_child(desc_l)

	# RIGHT CARD: Objective & Starting Grid Card (Blur-Inspired!)
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.58, 14, 24))
	cards_row.add_child(right_card)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 14)
	right_card.add_child(rv)

	var r_kicker := Label.new()
	r_kicker.text = "OBJECTIF & GRILLE DE DÉPART"
	r_kicker.add_theme_font_size_override("font_size", 12)
	r_kicker.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	rv.add_child(r_kicker)
	rv.add_child(LuzorTheme.make_hairline())

	var obj_title := Label.new()
	var obj_desc := Label.new()
	obj_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	obj_desc.add_theme_font_size_override("font_size", 14)
	obj_desc.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)

	if GameState.game_mode == "CAREER" and GameState.active_career_event_id != "":
		var cev: Dictionary = CareerDatabase.get_event(GameState.active_career_event_id)
		obj_title.text = str(cev.get("title", "ÉPREUVE CARRIÈRE")).to_upper()
		obj_desc.text = "Objectif : %s\nRécompense : +%d PIÈCES  •  +%d FANS" % [str(cev.get("objective_text", "Terminez sur le podium")), int(cev.get("reward_coins", 300)), int(cev.get("reward_fans", 100))]
	elif GameState.game_mode == "TIME_TRIAL":
		obj_title.text = "BATTRE LE FANTÔME RECORD"
		obj_desc.text = "Aucune arme, aucun rival physique : mesurez votre trajectoire pure face au meilleur chrono enregistré sur ce circuit."
	elif GameState.game_mode == "TUTORIAL":
		obj_title.text = "MAÎTRISER LES BASES EN 5 ÉTAPES"
		obj_desc.text = "Accélération, Drift/Nitro, collecte et tir de pouvoir, puis roue de réactions (+500 PIÈCES à la clé)."
	elif GameState.game_mode == "LAN":
		obj_title.text = "COURSE RÉSEAU EN TEMPS RÉEL"
		obj_desc.text = "Tous les pilotes sont alignés côte à côte sur la première ligne. Utilisez vos pouvoirs pour prendre l'avantage dès le départ."
	else:
		obj_title.text = "REMPORTER LA COURSE"
		obj_desc.text = "Partez en grille groupée, enchaînez les drifts pour charger la Nitro et utilisez vos 3 slots tactiques pour franchir la ligne en tête."

	obj_title.add_theme_font_size_override("font_size", 22)
	obj_title.add_theme_color_override("font_color", Color.WHITE)
	rv.add_child(obj_title)
	rv.add_child(obj_desc)

	var sp_r := Control.new(); sp_r.size_flags_vertical = Control.SIZE_EXPAND_FILL; rv.add_child(sp_r)
	rv.add_child(LuzorTheme.make_hairline())

	var eq_spec: Dictionary = GameState.get_equipped_car_spec()
	var pwr_txt := "ACTIVÉS" if (GameState.game_mode != "TIME_TRIAL" and GameState.custom_powerups_enabled) else "DÉSACTIVÉS"
	var grid_info := Label.new()
	grid_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	grid_info.add_theme_font_size_override("font_size", 12)
	grid_info.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	grid_info.text = "VÉHICULE : %s (CLASSE %s)\nPOUVOIRS : %s   •   COMMANDES : %s" % [str(eq_spec["name"]).to_upper(), str(eq_spec["car_class"]), pwr_txt, GameState.get_active_controls_summary()]
	rv.add_child(grid_info)

	# BOTTOM FULL-WIDTH TIP BAR + PROGRESS (Exact Blur Loading Footer!)
	var bot := PanelContainer.new()
	bot.anchor_left = 0.0; bot.anchor_right = 1.0
	bot.anchor_top = 1.0; bot.anchor_bottom = 1.0
	bot.offset_left = 64; bot.offset_right = -64
	bot.offset_top = -146; bot.offset_bottom = -34
	bot.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.66, 12, 18))
	loader.add_child(bot)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 10)
	bot.add_child(bv)

	var tip_row := HBoxContainer.new()
	bv.add_child(tip_row)

	loading_tip_idx = 0
	loading_tip_lbl = Label.new()
	loading_tip_lbl.text = LOADING_TIPS[0]
	loading_tip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loading_tip_lbl.add_theme_font_size_override("font_size", 12)
	loading_tip_lbl.add_theme_color_override("font_color", Color.WHITE)
	tip_row.add_child(loading_tip_lbl)

	var next_tip_hint := Label.new()
	next_tip_hint.text = "[T / X] Astuce suivante   •   CHARGEMENT DE LA GRILLE..."
	next_tip_hint.add_theme_font_size_override("font_size", 11)
	next_tip_hint.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	tip_row.add_child(next_tip_hint)

	var bar := LuzorTheme.make_progress_bar(100.0)
	bar.custom_minimum_size = Vector2(0, 7)
	bar.value = 72.0 if capture_hold_loader else 10.0
	bv.add_child(bar)

	if capture_hold_loader:
		return

	var tw := create_tween()
	tw.tween_property(loader, "modulate:a", 1.0, 0.25)
	tw.tween_property(bar, "value", 100.0, 0.85).set_trans(Tween.TRANS_CUBIC)
	tw.chain().tween_callback(func(): get_tree().change_scene_to_file("res://scenes/main.tscn"))


func _on_quit_pressed() -> void:
	NetworkManager.leave_session(false)
	get_tree().quit()


# ==============================================================================
# PAGE 2C : MULTIJOUEUR LAN (Auto-Découverte Zéro IP + Salon + Gestion Déconnexions)
# ==============================================================================
func _build_page_lan() -> Control:
	var root := _make_page_root()

	var main_v := VBoxContainer.new()
	main_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_v.offset_left = 56; main_v.offset_right = -56
	main_v.offset_top = 14; main_v.offset_bottom = -18
	main_v.add_theme_constant_override("separation", 14)
	root.add_child(main_v)

	var hdr := HBoxContainer.new()
	main_v.add_child(hdr)
	var tit := Label.new()
	tit.text = "MULTIJOUEUR PC À PC (LAN)"
	tit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tit.add_theme_font_size_override("font_size", 22)
	tit.add_theme_color_override("font_color", Color.WHITE)
	hdr.add_child(tit)
	lan_title_lbl = tit

	lan_status_lbl = Label.new()
	lan_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lan_status_lbl.add_theme_font_size_override("font_size", 12)
	lan_status_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	hdr.add_child(lan_status_lbl)

	# Persistent LAN Controller & Keybinding Bar (Available across Browser, Lobby & Vehicles!)
	var lan_ctrl_bar := PanelContainer.new()
	lan_ctrl_bar.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.42, 10, 10))
	main_v.add_child(lan_ctrl_bar)

	var lch := HBoxContainer.new()
	lch.add_theme_constant_override("separation", 10)
	lan_ctrl_bar.add_child(lch)

	lan_dev_btn = LuzorTheme.make_glass_button("", Vector2(320, 34), 11)
	lan_dev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lan_dev_btn.pressed.connect(_on_lan_cycle_device)
	lch.add_child(lan_dev_btn)

	lan_keys_btn = LuzorTheme.make_glass_button("CONFIGURER TOUCHES / MANETTE  →", Vector2(260, 34), 11)
	lan_keys_btn.pressed.connect(_on_lan_open_keys)
	lch.add_child(lan_keys_btn)

	# --- VIEW 1: AUTO-DISCOVERY BROWSER (ZERO IP TYPING!) ---
	lan_browser_view = VBoxContainer.new()
	lan_browser_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(lan_browser_view as VBoxContainer).add_theme_constant_override("separation", 16)
	main_v.add_child(lan_browser_view)

	var list_card := PanelContainer.new()
	list_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.50, 14, 24))
	lan_browser_view.add_child(list_card)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 12)
	list_card.add_child(lv)

	var sub := Label.new()
	sub.text = "PARTIES DÉTECTÉES AUTOMATIQUEMENT SUR LE RÉSEAU LOCAL (WI-FI / ETHERNET)"
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	lv.add_child(sub)
	lv.add_child(LuzorTheme.make_hairline())

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(sc)

	lan_hosts_list = VBoxContainer.new()
	lan_hosts_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lan_hosts_list.add_theme_constant_override("separation", 10)
	sc.add_child(lan_hosts_list)

	var b_bar := HBoxContainer.new()
	b_bar.add_theme_constant_override("separation", 12)
	lan_browser_view.add_child(b_bar)

	var ref_b := LuzorTheme.make_glass_button("ACTUALISER LA RECHERCHE", Vector2(220, 44), 12)
	ref_b.pressed.connect(_on_lan_refresh_pressed)
	b_bar.add_child(ref_b)

	var sp_b := Control.new()
	sp_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_bar.add_child(sp_b)

	var host_b := LuzorTheme.make_primary_cta("HÉBERGER UNE PARTIE LAN", Vector2(260, 46), 13)
	host_b.pressed.connect(_on_lan_host_pressed)
	b_bar.add_child(host_b)

	# --- VIEW 2: CONNECTED PLAYERS LOBBY (Clean — Just Who Is Connected!) ---
	lan_lobby_view = VBoxContainer.new()
	lan_lobby_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(lan_lobby_view as VBoxContainer).add_theme_constant_override("separation", 16)
	lan_lobby_view.visible = false
	main_v.add_child(lan_lobby_view)

	var p_card := PanelContainer.new()
	p_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.50, 14, 24))
	lan_lobby_view.add_child(p_card)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 12)
	p_card.add_child(pv)

	lan_lobby_title_lbl = Label.new()
	lan_lobby_title_lbl.text = "PILOTES CONNECTÉS AU SALON"
	lan_lobby_title_lbl.add_theme_font_size_override("font_size", 15)
	lan_lobby_title_lbl.add_theme_color_override("font_color", Color.WHITE)
	pv.add_child(lan_lobby_title_lbl)
	pv.add_child(LuzorTheme.make_hairline())

	lan_players_list = VBoxContainer.new()
	lan_players_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lan_players_list.add_theme_constant_override("separation", 8)
	pv.add_child(lan_players_list)

	var l_bar := HBoxContainer.new()
	l_bar.add_theme_constant_override("separation", 12)
	lan_lobby_view.add_child(l_bar)

	var leave_b := LuzorTheme.make_glass_button("QUITTER LE SALON", Vector2(200, 44), 12)
	leave_b.pressed.connect(_on_lan_leave_pressed)
	l_bar.add_child(leave_b)

	var sp_l := Control.new()
	sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_bar.add_child(sp_l)

	lan_lobby_wait_lbl = Label.new()
	lan_lobby_wait_lbl.text = "En attente que l'hôte passe au choix des véhicules..."
	lan_lobby_wait_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lan_lobby_wait_lbl.add_theme_font_size_override("font_size", 12)
	lan_lobby_wait_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	l_bar.add_child(lan_lobby_wait_lbl)

	lan_next_veh_btn = LuzorTheme.make_primary_cta("SUIVANT : CHOISIR VÉHICULES  →", Vector2(285, 46), 12)
	lan_next_veh_btn.pressed.connect(_on_lan_go_vehicles)
	l_bar.add_child(lan_next_veh_btn)

	# --- VIEW 3: REAL 3D VEHICLE SELECTION + PAINT + READY + RULES (After Everyone Connected!) ---
	lan_vehicles_view = VBoxContainer.new()
	lan_vehicles_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(lan_vehicles_view as VBoxContainer).add_theme_constant_override("separation", 12)
	lan_vehicles_view.visible = false
	main_v.add_child(lan_vehicles_view)

	var vcols := HBoxContainer.new()
	vcols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vcols.add_theme_constant_override("separation", 24)
	lan_vehicles_view.add_child(vcols)

	# Left: Pick MY real 3D vehicle, stats, paint color & Save/Ready! (3D car rotates in center!)
	var v_left := PanelContainer.new()
	v_left.custom_minimum_size = Vector2(360, 0)
	v_left.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.56, 14, 20))
	vcols.add_child(v_left)

	var vlv := VBoxContainer.new()
	vlv.add_theme_constant_override("separation", 9)
	v_left.add_child(vlv)

	var vh := Label.new()
	vh.text = "MON VÉHICULE & COULEUR"
	vh.add_theme_font_size_override("font_size", 13)
	vh.add_theme_color_override("font_color", Color.WHITE)
	vlv.add_child(vh)
	vlv.add_child(LuzorTheme.make_hairline())

	var car_pick_h := HBoxContainer.new()
	car_pick_h.add_theme_constant_override("separation", 8)
	vlv.add_child(car_pick_h)

	var prev_c := LuzorTheme.make_glass_button("←", Vector2(46, 38), 15)
	prev_c.pressed.connect(_on_lan_cycle_my_car.bind(-1))
	car_pick_h.add_child(prev_c)

	lan_my_car_lbl = Label.new()
	lan_my_car_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lan_my_car_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lan_my_car_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lan_my_car_lbl.add_theme_font_size_override("font_size", 14)
	lan_my_car_lbl.add_theme_color_override("font_color", Color.WHITE)
	car_pick_h.add_child(lan_my_car_lbl)

	var next_c := LuzorTheme.make_glass_button("→", Vector2(46, 38), 15)
	next_c.pressed.connect(_on_lan_cycle_my_car.bind(1))
	car_pick_h.add_child(next_c)

	for lsd in [["speed", "VITESSE"], ["accel", "ACCÉL."], ["handling", "MANIAB."], ["nitro", "NITRO"]]:
		var srow := HBoxContainer.new()
		vlv.add_child(srow)
		var slbl := Label.new()
		slbl.text = lsd[1]
		slbl.custom_minimum_size = Vector2(78, 0)
		slbl.add_theme_font_size_override("font_size", 10)
		slbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		srow.add_child(slbl)
		var sbar := LuzorTheme.make_progress_bar(10.0)
		sbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		srow.add_child(sbar)
		lan_stat_bars[lsd[0]] = sbar

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 6)
	vlv.add_child(p_row)
	for sw in PAINT_SWATCHES:
		var sb := Button.new()
		sb.custom_minimum_size = Vector2(38, 26)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.tooltip_text = sw["name"]
		var sst := StyleBoxFlat.new()
		sst.bg_color = sw["color"]
		sst.border_color = Color(1.0, 1.0, 1.0, 0.25)
		sst.set_border_width_all(1)
		sst.set_corner_radius_all(6)
		var sst_f := sst.duplicate() as StyleBoxFlat
		sst_f.border_color = Color.WHITE
		sst_f.set_border_width_all(3)
		sb.add_theme_stylebox_override("normal", sst)
		sb.add_theme_stylebox_override("hover", sst_f)
		sb.add_theme_stylebox_override("focus", sst_f)
		sb.pressed.connect(_on_lan_paint_selected.bind(sw["color"]))
		p_row.add_child(sb)

	var sp_l2 := Control.new(); sp_l2.size_flags_vertical = Control.SIZE_EXPAND_FILL; vlv.add_child(sp_l2)

	lan_ready_btn = LuzorTheme.make_primary_cta("ENREGISTRER & PRÊT", Vector2(0, 42), 12)
	lan_ready_btn.pressed.connect(_on_lan_toggle_ready)
	vlv.add_child(lan_ready_btn)

	# Center transparent spacer so 3D Car Turntable shines clearly between the 2 cards!
	var center_car_gap := Control.new()
	center_car_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_car_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vcols.add_child(center_car_gap)

	# Right: Connected Pilots Ready Status + Track, AI Rivals, Laps, Powerups (Host controls, Clients see live!)
	var c_card := PanelContainer.new()
	c_card.custom_minimum_size = Vector2(360, 0)
	c_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.56, 14, 14))
	vcols.add_child(c_card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 5)
	c_card.add_child(cv)

	var vp_hdr := Label.new()
	vp_hdr.text = "GRILLE DES PILOTES & RÈGLES"
	vp_hdr.add_theme_font_size_override("font_size", 12)
	vp_hdr.add_theme_color_override("font_color", Color.WHITE)
	cv.add_child(vp_hdr)
	cv.add_child(LuzorTheme.make_hairline())

	lan_veh_players_list = VBoxContainer.new()
	lan_veh_players_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lan_veh_players_list.add_theme_constant_override("separation", 5)
	cv.add_child(lan_veh_players_list)

	cv.add_child(LuzorTheme.make_hairline())

	var lan_prev_frame := PanelContainer.new()
	lan_prev_frame.custom_minimum_size = Vector2(0, 60)
	lan_prev_frame.clip_contents = true
	lan_prev_frame.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.30, 8, 0))
	cv.add_child(lan_prev_frame)

	lan_track_preview_rect = TextureRect.new()
	lan_track_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lan_track_preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	lan_track_preview_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lan_track_preview_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lan_prev_frame.add_child(lan_track_preview_rect)

	lan_cfg_track_btn = LuzorTheme.make_glass_button("", Vector2(0, 28), 10)
	lan_cfg_track_btn.pressed.connect(_on_lan_cycle_track)
	cv.add_child(lan_cfg_track_btn)

	lan_cfg_tod_btn = LuzorTheme.make_glass_button("", Vector2(0, 28), 10)
	lan_cfg_tod_btn.pressed.connect(_on_lan_toggle_tod)
	cv.add_child(lan_cfg_tod_btn)

	lan_cfg_ai_btn = LuzorTheme.make_glass_button("", Vector2(0, 28), 10)
	lan_cfg_ai_btn.pressed.connect(_on_lan_cycle_ai)
	cv.add_child(lan_cfg_ai_btn)

	lan_cfg_laps_btn = LuzorTheme.make_glass_button("", Vector2(0, 28), 10)
	lan_cfg_laps_btn.pressed.connect(_on_lan_cycle_laps)
	cv.add_child(lan_cfg_laps_btn)

	lan_cfg_pwr_btn = LuzorTheme.make_glass_button("", Vector2(0, 28), 10)
	lan_cfg_pwr_btn.pressed.connect(_on_lan_toggle_pwr)
	cv.add_child(lan_cfg_pwr_btn)

	var v_bar := HBoxContainer.new()
	v_bar.add_theme_constant_override("separation", 12)
	lan_vehicles_view.add_child(v_bar)

	lan_back_lobby_btn = LuzorTheme.make_glass_button("←  RETOUR AU SALON", Vector2(200, 44), 12)
	lan_back_lobby_btn.pressed.connect(_on_lan_back_to_lobby)
	v_bar.add_child(lan_back_lobby_btn)

	var sp_v := Control.new()
	sp_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_bar.add_child(sp_v)

	lan_wait_lbl = Label.new()
	lan_wait_lbl.text = "En attente du lancement par l'hôte..."
	lan_wait_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lan_wait_lbl.add_theme_font_size_override("font_size", 13)
	lan_wait_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	v_bar.add_child(lan_wait_lbl)

	lan_launch_btn = LuzorTheme.make_primary_cta("LANCER LA COURSE LAN", Vector2(250, 46), 13)
	lan_launch_btn.pressed.connect(_on_lan_launch_pressed)
	v_bar.add_child(lan_launch_btn)

	return root


func _connect_network_signals() -> void:
	if not NetworkManager.lan_hosts_updated.is_connected(_on_lan_hosts_updated):
		NetworkManager.lan_hosts_updated.connect(_on_lan_hosts_updated)
	if not NetworkManager.online_rooms_updated.is_connected(_on_online_rooms_updated):
		NetworkManager.online_rooms_updated.connect(_on_online_rooms_updated)
	if not NetworkManager.online_status_changed.is_connected(_on_online_status_changed):
		NetworkManager.online_status_changed.connect(_on_online_status_changed)
	if not NetworkManager.lobby_updated.is_connected(_on_lan_lobby_updated):
		NetworkManager.lobby_updated.connect(_on_lan_lobby_updated)
	if not NetworkManager.connected_to_lobby.is_connected(_on_lan_connected_to_lobby):
		NetworkManager.connected_to_lobby.connect(_on_lan_connected_to_lobby)
	if not NetworkManager.connection_error.is_connected(_on_lan_error):
		NetworkManager.connection_error.connect(_on_lan_error)
	if not NetworkManager.host_disconnected.is_connected(_on_lan_host_disconnected):
		NetworkManager.host_disconnected.connect(_on_lan_host_disconnected)
	if not NetworkManager.race_launch_requested.is_connected(_on_lan_race_launch):
		NetworkManager.race_launch_requested.connect(_on_lan_race_launch)


func _refresh_lan_page() -> void:
	if lan_browser_view == null or lan_lobby_view == null or lan_vehicles_view == null:
		return
	var in_lobby := NetworkManager.is_multiplayer_active()
	var step_str := str(NetworkManager.session_config.get("step", "LOBBY"))
	lan_browser_view.visible = not in_lobby
	lan_lobby_view.visible = in_lobby and (step_str != "VEHICLES")
	lan_vehicles_view.visible = in_lobby and (step_str == "VEHICLES")
	if lan_title_lbl:
		if NetworkManager.is_online_active:
			lan_title_lbl.text = "MULTIJOUEUR EN LIGNE  •  CODE : %s" % NetworkManager.online_room_code
		else:
			lan_title_lbl.text = "MULTIJOUEUR PC À PC (LAN)"
	if not in_lobby:
		_on_lan_hosts_updated(NetworkManager.get_discovered_hosts_list())
		call_deferred("_focus_first_button_in", lan_browser_view)
	else:
		_on_lan_lobby_updated(NetworkManager.players, NetworkManager.session_config)
		call_deferred("_focus_first_button_in", lan_vehicles_view if step_str == "VEHICLES" else lan_lobby_view)
	_refresh_lan_controls_bar()


func _refresh_lan_controls_bar() -> void:
	if lan_dev_btn:
		var pads := Input.get_connected_joypads().size()
		var d_name := "AUTO (%s)" % ("MANETTE + CLAVIER" if pads > 0 else "CLAVIER / MANETTE") if GameState.solo_lan_device == "AUTO" else GameState.device_display_name(GameState.solo_lan_device).to_upper()
		lan_dev_btn.text = "CONTRÔLES LAN : %s  (CLIQUER POUR CHANGER)" % d_name


func _on_lan_cycle_device() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	GameState.cycle_solo_lan_device()
	_refresh_lan_controls_bar()
	_refresh_home_summary()


func _on_lan_open_keys() -> void:
	_play_ui_sfx(SFX_CLICK)
	return_to_lan = true
	var use_joy := GameState.solo_lan_device.begins_with("JOY") or (GameState.solo_lan_device == "AUTO" and Input.get_connected_joypads().size() > 0)
	_switch_page(Page.SETTINGS, false)
	_on_open_controls_remap()
	_on_select_remap_mode("JOY" if use_joy else "P1")


func _on_lan_hosts_updated(hosts: Array) -> void:
	if lan_hosts_list == null:
		return
	for ch in lan_hosts_list.get_children():
		ch.queue_free()
	if hosts.is_empty():
		var emp := Label.new()
		emp.text = "Recherche automatique en cours sur le réseau local...\nAucune partie hébergée détectée pour le moment. Cliquez sur « HÉBERGER UNE PARTIE LAN » sur le premier PC."
		emp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		emp.add_theme_font_size_override("font_size", 13)
		emp.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		lan_hosts_list.add_child(emp)
		if lan_status_lbl and not NetworkManager.is_lan_active:
			lan_status_lbl.text = "Écoute LAN active (détection automatique)"
		return

	if lan_status_lbl:
		lan_status_lbl.text = "%d partie(s) détectée(s) sur le réseau" % hosts.size()
	for h in hosts:
		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.42, 10, 14))
		lan_hosts_list.add_child(row_card)
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 14)
		row_card.add_child(rh)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(info_v)

		var h_name := Label.new()
		h_name.text = "SALON DE %s" % str(h.get("host_name", "HÔTE")).to_upper()
		h_name.add_theme_font_size_override("font_size", 15)
		h_name.add_theme_color_override("font_color", Color.WHITE)
		info_v.add_child(h_name)

		var h_sub := Label.new()
		h_sub.text = "%s  •  %d / %d joueurs" % [str(h.get("track_name", "Circuit")), int(h.get("players", 1)), int(h.get("max_players", 6))]
		h_sub.add_theme_font_size_override("font_size", 12)
		h_sub.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		info_v.add_child(h_sub)

		var join_b := LuzorTheme.make_primary_cta("REJOINDRE", Vector2(145, 38), 12)
		join_b.pressed.connect(_on_lan_join_pressed.bind(str(h.get("ip", "")), int(h.get("port", NetworkManager.GAME_PORT))))
		rh.add_child(join_b)


func _on_lan_refresh_pressed() -> void:
	_play_ui_sfx(SFX_CLICK)
	NetworkManager.start_lan_discovery()
	if lan_status_lbl:
		lan_status_lbl.text = "Recherche relancée..."


func _on_lan_host_pressed() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	if NetworkManager.host_lan_game():
		if lan_status_lbl:
			lan_status_lbl.text = "Salon actif (%s) — Visible automatiquement par les autres PC • Contrôles : %s" % [NetworkManager.get_local_lan_ip(), GameState.get_active_controls_summary()]
		_refresh_lan_page()


func _on_lan_join_pressed(ip: String, port: int) -> void:
	_play_ui_sfx(SFX_CONFIRM)
	if lan_status_lbl:
		lan_status_lbl.text = "Connexion au salon en cours..."
	NetworkManager.join_lan_game(ip, port)


func _on_lan_connected_to_lobby() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	if NetworkManager.is_online_active:
		if current_page != Page.LAN:
			_switch_page(Page.LAN, false)
		if lan_status_lbl:
			lan_status_lbl.text = "Salon Online %s • Ping %d ms" % [NetworkManager.online_room_code, NetworkManager.online_ping_ms]
	else:
		if lan_status_lbl:
			lan_status_lbl.text = "Connecté au salon LAN"
	_refresh_lan_page()


func _on_lan_error(reason: String) -> void:
	if lan_status_lbl:
		lan_status_lbl.text = reason
	if online_status_lbl:
		online_status_lbl.text = reason
	NetworkManager.start_lan_discovery()
	_refresh_lan_page()


func _on_lan_host_disconnected(reason: String) -> void:
	if lan_status_lbl:
		lan_status_lbl.text = reason
	if online_status_lbl:
		online_status_lbl.text = reason
	NetworkManager.start_lan_discovery()
	_refresh_lan_page()


func _on_lan_leave_pressed() -> void:
	_play_ui_sfx(SFX_CLICK)
	NetworkManager.leave_session(false)
	NetworkManager.start_lan_discovery()
	if lan_status_lbl:
		lan_status_lbl.text = "Salon quitté"
	_refresh_lan_page()


func _on_lan_lobby_updated(p_dict: Dictionary, cfg: Dictionary) -> void:
	if lan_players_list == null:
		return
	var step_str := str(cfg.get("step", "LOBBY"))
	if lan_lobby_view and lan_vehicles_view and NetworkManager.is_multiplayer_active():
		lan_browser_view.visible = false
		lan_lobby_view.visible = (step_str != "VEHICLES")
		lan_vehicles_view.visible = (step_str == "VEHICLES")
	if current_page == Page.LAN and frosted_bg:
		frosted_bg.visible = not (NetworkManager.is_multiplayer_active() and step_str == "VEHICLES")

	if lan_lobby_title_lbl:
		lan_lobby_title_lbl.text = "PILOTES CONNECTÉS AU SALON (%d / %d)" % [p_dict.size(), NetworkManager.MAX_PLAYERS]
	for ch in lan_players_list.get_children():
		ch.queue_free()
	if lan_veh_players_list:
		for ch in lan_veh_players_list.get_children():
			ch.queue_free()

	var ready_cnt := 0
	var ids: Array = p_dict.keys()
	ids.sort()
	for pid in ids:
		var pinfo: Dictionary = p_dict[pid]
		var cspec: Dictionary = CarDatabase.get_car(str(pinfo.get("car_id", "kora_swift")))
		var is_r := bool(pinfo.get("ready", false))
		if is_r:
			ready_cnt += 1
		for target_list in [lan_players_list, lan_veh_players_list]:
			if target_list == null:
				continue
			var row := PanelContainer.new()
			row.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(int(pid) == 1, 0.38, 8, 8))
			target_list.add_child(row)
			var rh := HBoxContainer.new()
			row.add_child(rh)
			var nl := Label.new()
			nl.text = str(pinfo.get("name", "Pilote")).to_upper()
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nl.add_theme_font_size_override("font_size", 11)
			nl.add_theme_color_override("font_color", Color.WHITE)
			rh.add_child(nl)
			var cl := Label.new()
			if target_list == lan_veh_players_list:
				cl.text = "%s  •  %s" % [str(cspec["name"]).to_upper(), "PRÊT" if is_r else "EN CHOIX..."]
				cl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT if is_r else LuzorTheme.COL_MUTED)
			else:
				cl.text = "%s  •  %s" % [str(cspec["name"]).to_upper(), "HÔTE" if int(pid) == 1 else "CONNECTÉ"]
				cl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
			cl.add_theme_font_size_override("font_size", 10)
			rh.add_child(cl)

	var my_spec: Dictionary = GameState.get_effective_car_spec(GameState.equipped_car_id)
	if lan_my_car_lbl:
		lan_my_car_lbl.text = "%s (CL. %s)" % [str(my_spec["name"]).to_upper(), str(my_spec["car_class"])]
	for sk in lan_stat_bars.keys():
		(lan_stat_bars[sk] as ProgressBar).value = float(my_spec.get(sk, 5))

	var my_pid := NetworkManager.get_my_peer_id()
	var my_ready := bool(p_dict.get(my_pid, {}).get("ready", false))
	if lan_ready_btn:
		lan_ready_btn.text = "ENREGISTRÉ & PRÊT ✓" if my_ready else "ENREGISTRER & PRÊT"
		LuzorTheme.set_glass_button_active(lan_ready_btn, my_ready)

	var tspec: Dictionary = TrackDatabase.get_track(str(cfg.get("track_id", "douala_port")))
	if lan_track_preview_rect:
		var p_img := "res://assets/ui/previews/%s.png" % str(tspec["id"])
		if ResourceLoader.exists(p_img):
			lan_track_preview_rect.texture = load(p_img) as Texture2D
	var is_h := NetworkManager.is_host
	if lan_next_veh_btn:
		lan_next_veh_btn.visible = is_h
	if lan_lobby_wait_lbl:
		lan_lobby_wait_lbl.visible = not is_h
	if lan_back_lobby_btn:
		lan_back_lobby_btn.text = "←  RETOUR AU SALON" if is_h else "QUITTER LE SALON"
	if lan_cfg_track_btn:
		lan_cfg_track_btn.text = "CIRCUIT : %s" % str(tspec["name"]).to_upper()
		lan_cfg_track_btn.disabled = not is_h
	if lan_cfg_tod_btn:
		lan_cfg_tod_btn.text = "AMBIANCE : %s" % ("NUIT NÉON" if str(cfg.get("time_of_day", "DAY")) == "NIGHT" else "JOUR")
		lan_cfg_tod_btn.disabled = not is_h
	if lan_cfg_ai_btn:
		var ai_n := int(cfg.get("ai_count", 2))
		lan_cfg_ai_btn.text = "RIVAUX IA : SANS IA (0)" if ai_n == 0 else "RIVAUX IA : %d VOITURES" % ai_n
		lan_cfg_ai_btn.disabled = not is_h
	if lan_cfg_laps_btn:
		lan_cfg_laps_btn.text = "TOURS : %d" % int(cfg.get("laps", 3))
		lan_cfg_laps_btn.disabled = not is_h
	if lan_cfg_pwr_btn:
		lan_cfg_pwr_btn.text = "POUVOIRS : %s" % ("ACTIVÉS" if bool(cfg.get("powerups", true)) else "DÉSACTIVÉS")
		lan_cfg_pwr_btn.disabled = not is_h
	if lan_launch_btn:
		lan_launch_btn.visible = is_h
		var all_rdy := (p_dict.size() > 0 and ready_cnt == p_dict.size())
		lan_launch_btn.disabled = not all_rdy
		lan_launch_btn.text = "LANCER LA COURSE" if all_rdy else "EN ATTENTE PRÊTS (%d/%d)" % [ready_cnt, p_dict.size()]
	if lan_wait_lbl:
		lan_wait_lbl.visible = not is_h


func _on_lan_go_vehicles() -> void:
	if not NetworkManager.is_host:
		return
	_play_ui_sfx(SFX_CONFIRM)
	NetworkManager.host_set_lobby_step("VEHICLES")


func _on_lan_back_to_lobby() -> void:
	if NetworkManager.is_host:
		_play_ui_sfx(SFX_CLICK)
		NetworkManager.host_set_lobby_step("LOBBY")
	else:
		_on_lan_leave_pressed()


func _on_lan_cycle_my_car(dir: int) -> void:
	_play_ui_sfx(SFX_CLICK)
	var cur_idx := 0
	for i in range(CarDatabase.CARS.size()):
		if str(CarDatabase.CARS[i]["id"]) == GameState.equipped_car_id:
			cur_idx = i
			break
	var nxt_id := str(CarDatabase.CARS[(cur_idx + dir + CarDatabase.CARS.size()) % CarDatabase.CARS.size()]["id"])
	GameState.equipped_car_id = nxt_id
	GameState.save_profile()
	_spawn_showroom_car(nxt_id)
	NetworkManager.update_my_car(nxt_id)
	NetworkManager.set_my_ready(false)


func _on_lan_paint_selected(col: Color) -> void:
	_play_ui_sfx(SFX_CLICK)
	GameState.set_car_color(GameState.equipped_car_id, col)
	_spawn_showroom_car(GameState.equipped_car_id)
	NetworkManager.update_my_car(GameState.equipped_car_id)
	NetworkManager.set_my_ready(false)


func _on_lan_toggle_ready() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	var my_pid := NetworkManager.get_my_peer_id()
	var cur_ready := bool(NetworkManager.players.get(my_pid, {}).get("ready", false))
	NetworkManager.update_my_car(GameState.equipped_car_id)
	NetworkManager.set_my_ready(not cur_ready)


func _on_lan_cycle_ai() -> void:
	if not NetworkManager.is_host:
		return
	_play_ui_sfx(SFX_CLICK)
	var c := NetworkManager.session_config
	var cur := int(c.get("ai_count", 2))
	var nxt := 2 if cur == 0 else (4 if cur == 2 else 0)
	NetworkManager.update_host_config(str(c["track_id"]), str(c["time_of_day"]), int(c["laps"]), bool(c["powerups"]), nxt, str(c["ai_diff"]))


func _on_lan_cycle_track() -> void:
	if not NetworkManager.is_host:
		return
	_play_ui_sfx(SFX_CLICK)
	var cur := str(NetworkManager.session_config.get("track_id", "douala_port"))
	var idx := 0
	for i in range(TrackDatabase.TRACKS.size()):
		if str(TrackDatabase.TRACKS[i]["id"]) == cur:
			idx = i
			break
	var nxt: Dictionary = TrackDatabase.TRACKS[(idx + 1) % TrackDatabase.TRACKS.size()]
	var c := NetworkManager.session_config
	NetworkManager.update_host_config(str(nxt["id"]), str(nxt["default_time"]), int(c["laps"]), bool(c["powerups"]), int(c["ai_count"]), str(c["ai_diff"]))


func _on_lan_toggle_tod() -> void:
	if not NetworkManager.is_host:
		return
	_play_ui_sfx(SFX_CLICK)
	var c := NetworkManager.session_config
	var nt := "NIGHT" if str(c["time_of_day"]) == "DAY" else "DAY"
	NetworkManager.update_host_config(str(c["track_id"]), nt, int(c["laps"]), bool(c["powerups"]), int(c["ai_count"]), str(c["ai_diff"]))


func _on_lan_cycle_laps() -> void:
	if not NetworkManager.is_host:
		return
	_play_ui_sfx(SFX_CLICK)
	var c := NetworkManager.session_config
	var nl := 3 if int(c["laps"]) == 1 else (5 if int(c["laps"]) == 3 else 1)
	NetworkManager.update_host_config(str(c["track_id"]), str(c["time_of_day"]), nl, bool(c["powerups"]), int(c["ai_count"]), str(c["ai_diff"]))


func _on_lan_toggle_pwr() -> void:
	if not NetworkManager.is_host:
		return
	_play_ui_sfx(SFX_CLICK)
	var c := NetworkManager.session_config
	NetworkManager.update_host_config(str(c["track_id"]), str(c["time_of_day"]), int(c["laps"]), not bool(c["powerups"]), int(c["ai_count"]), str(c["ai_diff"]))


func _on_lan_launch_pressed() -> void:
	if not NetworkManager.is_host:
		return
	_play_ui_sfx(SFX_CONFIRM)
	NetworkManager.host_start_race()


func _on_lan_race_launch() -> void:
	if not is_loading_race:
		_launch_race_with_loader()


func _on_online_connect_pressed() -> void:
	_play_ui_sfx(SFX_CLICK)
	var u := online_url_edit.text.strip_edges() if online_url_edit else GameState.online_server_url
	if online_status_lbl:
		online_status_lbl.text = "Connexion à %s..." % u
	NetworkManager.connect_online_server(u)


func _on_online_join_code_pressed() -> void:
	_play_ui_sfx(SFX_CONFIRM)
	if online_url_edit:
		GameState.online_server_url = online_url_edit.text.strip_edges()
	var code := online_code_edit.text.strip_edges().to_upper() if online_code_edit else ""
	if online_status_lbl:
		online_status_lbl.text = "Connexion au salon %s..." % code
	NetworkManager.join_online_room(code)


func _on_online_create_room(is_public: bool) -> void:
	_play_ui_sfx(SFX_CONFIRM)
	if online_url_edit:
		GameState.online_server_url = online_url_edit.text.strip_edges()
	if online_status_lbl:
		online_status_lbl.text = "Création du salon en ligne..."
	NetworkManager.create_online_room(is_public)


func _on_online_status_changed(connected: bool, ping_ms: int, room_code: String) -> void:
	if online_status_lbl:
		if connected:
			var p_str := ("%d ms" % ping_ms) if ping_ms > 0 else "sync..."
			online_status_lbl.text = "Serveur Online connecté  •  Ping : %s" % p_str
			online_status_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
		else:
			online_status_lbl.text = "Déconnecté — Cliquez sur CONNECTER pour joindre le serveur"
			online_status_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	if NetworkManager.is_online_active and lan_status_lbl and room_code != "":
		lan_status_lbl.text = "Salon Online %s  •  Ping : %d ms" % [room_code, ping_ms]


func _on_online_rooms_updated(rooms: Array) -> void:
	if online_rooms_list == null:
		return
	for ch in online_rooms_list.get_children():
		ch.queue_free()
	if rooms.is_empty():
		var emp := Label.new()
		emp.text = "Aucun salon public en attente.\nCliquez sur « CONNECTER / ACTUALISER » (serveur local ou VPS) puis sur « CRÉER UN SALON PUBLIC » ou entrez un code."
		emp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		emp.add_theme_font_size_override("font_size", 13)
		emp.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		online_rooms_list.add_child(emp)
		return
	for r in rooms:
		var rc := PanelContainer.new()
		rc.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.42, 10, 12))
		online_rooms_list.add_child(rc)
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 12)
		rc.add_child(rh)
		var iv := VBoxContainer.new()
		iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(iv)
		var hn := Label.new()
		hn.text = "SALON DE %s  •  CODE %s" % [str(r.get("host_name", "Hôte")).to_upper(), str(r.get("code", ""))]
		hn.add_theme_font_size_override("font_size", 14)
		hn.add_theme_color_override("font_color", Color.WHITE)
		iv.add_child(hn)
		var tspec: Dictionary = TrackDatabase.get_track(str(r.get("track_id", "douala_port")))
		var hs := Label.new()
		hs.text = "%s  •  %d / %d joueurs" % [str(tspec["name"]), int(r.get("players", 1)), int(r.get("max_players", 6))]
		hs.add_theme_font_size_override("font_size", 11)
		hs.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
		iv.add_child(hs)
		var jb := LuzorTheme.make_primary_cta("REJOINDRE", Vector2(138, 36), 11)
		jb.pressed.connect(func(): NetworkManager.join_online_room(str(r.get("code", ""))))
		rh.add_child(jb)
