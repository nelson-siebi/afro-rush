extends CanvasLayer
class_name RaceHUD

const LuzorTheme = preload("res://scripts/ui/luzor_theme.gd")

const STICKERS: Array[String] = [
	"GG !",
	"BIEN JOUÉ",
	"OUPS !",
	"À BIENTÔT !",
	"CHOC !",
	"ESQUIVÉ !",
	"DERNIER TOUR",
	"REVANCHE ?",
]

signal resume_requested()
signal pause_requested()
signal restart_requested()
signal garage_requested()
signal menu_requested()
signal sticker_selected(sticker_text: String)

var pause_overlay: ColorRect
var results_overlay: ColorRect
var pause_first_btn: Button
var results_first_btn: Button
var sticker_first_btn: Button
var sticker_wheel_root: Control
var touch_controls_root: Control
var sticker_mute_btn: Button
var sticker_toast_panel: PanelContainer
var sticker_toast_lbl: Label
var tutorial_panel: PanelContainer
var tutorial_step_lbl: Label
var tutorial_title_lbl: Label
var tutorial_desc_lbl: Label
var tutorial_bar: ProgressBar
var res_rank_lbl: Label
var res_time_lbl: Label
var res_rewards_lbl: Label
var res_level_lbl: Label

var pos_big_label: Label
var pos_total_label: Label
var lap_val_label: Label
var speed_val_label: Label
var gear_val_label: Label
var rpm_segments: Array[ColorRect] = []
var countdown_label: Label
var wrong_way_label: Label
var damage_warn_label: Label
var missile_warn_label: Label
var nitro_bar: ProgressBar
var health_segments: Array[ColorRect] = []
var mirror_viewport: SubViewport
var minimap_drawer: Control
var speed_fx_rect: ColorRect

# Pro 3-Slot Powerup Deck + Active Buff Timers + Target Lock-On Reticle
var slot_panels: Array[PanelContainer] = []
var slot_styles: Array[StyleBoxFlat] = []
var slot_name_labels: Array[Label] = []
var slot_role_labels: Array[Label] = []
var slot_key_labels: Array[Label] = []
var shield_buff_box: HBoxContainer
var shield_buff_bar: ProgressBar
var nitro_buff_box: HBoxContainer
var nitro_buff_bar: ProgressBar
var lock_reticle: Control
var lock_label: Label

var track_curve: Curve3D
var player_node: Node3D
var rival_nodes: Array[AICar] = []
var remote_nodes: Array[Node3D] = []


class MinimapControl extends Control:
	var hud_ref: RaceHUD

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.46
		draw_circle(center, radius, Color(0.04, 0.05, 0.08, 0.72))
		draw_arc(center, radius, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.14), 1.5, true)

		if hud_ref == null or hud_ref.track_curve == null:
			return

		var pts_3d := hud_ref.track_curve.get_baked_points()
		if pts_3d.size() < 4:
			return

		var min_v := Vector2(pts_3d[0].x, pts_3d[0].z)
		var max_v := min_v
		for p in pts_3d:
			min_v.x = minf(min_v.x, p.x)
			min_v.y = minf(min_v.y, p.z)
			max_v.x = maxf(max_v.x, p.x)
			max_v.y = maxf(max_v.y, p.z)

		var span := (max_v - min_v).max_axis_index()
		var scale_f := (radius * 1.48) / maxf(1.0, (max_v - min_v)[span])
		var mid := (min_v + max_v) * 0.5

		var poly := PackedVector2Array()
		var step := maxi(1, int(pts_3d.size() / 80.0))
		for i in range(0, pts_3d.size(), step):
			var p2 := Vector2(pts_3d[i].x, pts_3d[i].z)
			poly.append(center + (p2 - mid) * scale_f)
		poly.append(poly[0])
		draw_polyline(poly, Color(0.92, 0.94, 0.98, 0.85), 3.0, true)

		for ai in hud_ref.rival_nodes:
			if is_instance_valid(ai):
				var rp := center + (Vector2(ai.global_position.x, ai.global_position.z) - mid) * scale_f
				draw_circle(rp, 3.6, Color(0.95, 0.56, 0.20, 0.90))

		for rc in hud_ref.remote_nodes:
			if is_instance_valid(rc):
				var lp := center + (Vector2(rc.global_position.x, rc.global_position.z) - mid) * scale_f
				draw_circle(lp, 4.8, Color(0.22, 0.72, 1.0))
				draw_arc(lp, 4.8, 0, TAU, 16, Color.WHITE, 1.2)

		if is_instance_valid(hud_ref.player_node):
			var pp := center + (Vector2(hud_ref.player_node.global_position.x, hud_ref.player_node.global_position.z) - mid) * scale_f
			draw_circle(pp, 5.2, Color(0.14, 0.90, 0.30))
			draw_arc(pp, 5.2, 0, TAU, 16, Color.WHITE, 1.4)


class LockReticleControl extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := 24.0
		var col := Color(0.15, 0.95, 1.0, 0.95)
		draw_arc(c, r, 0.0, TAU, 32, col, 2.2, true)
		# 4 crisp corner brackets
		var b := 30.0
		var l := 10.0
		draw_line(c + Vector2(-b, -b), c + Vector2(-b + l, -b), col, 2.5)
		draw_line(c + Vector2(-b, -b), c + Vector2(-b, -b + l), col, 2.5)
		draw_line(c + Vector2(b, -b), c + Vector2(b - l, -b), col, 2.5)
		draw_line(c + Vector2(b, -b), c + Vector2(b, -b + l), col, 2.5)
		draw_line(c + Vector2(-b, b), c + Vector2(-b + l, b), col, 2.5)
		draw_line(c + Vector2(-b, b), c + Vector2(-b, b - l), col, 2.5)
		draw_line(c + Vector2(b, b), c + Vector2(b - l, b), col, 2.5)
		draw_line(c + Vector2(b, b), c + Vector2(b, b - l), col, 2.5)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	speed_fx_rect = ColorRect.new()
	speed_fx_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	speed_fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec2 uv = UV - vec2(0.5);
	float dist = length(uv) * 1.45;
	float angle = atan(uv.y, uv.x);
	float streak = pow(0.5 + 0.5 * sin(angle * 36.0 + TIME * 18.0) * cos(angle * 19.0 - TIME * 12.0), 4.0);
	float edge = smoothstep(0.52, 1.10, dist);
	float vig = edge * intensity * 0.30;
	float lines = edge * streak * intensity * 0.22;
	COLOR = vec4(mix(vec3(0.02, 0.04, 0.08), vec3(0.75, 0.88, 1.0), lines * 3.0), clamp(vig + lines, 0.0, 0.55));
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	speed_fx_rect.material = smat
	add_child(speed_fx_rect)

	var glass_style := LuzorTheme.make_glass_panel(false, 0.62, 12, 14)

	# 1. TOP-LEFT LUZOR PANEL: Position
	var left_box := PanelContainer.new()
	left_box.offset_left = 28
	left_box.offset_top = 22
	left_box.offset_right = 196
	left_box.offset_bottom = 122
	left_box.add_theme_stylebox_override("panel", glass_style)
	add_child(left_box)

	var lv := VBoxContainer.new()
	left_box.add_child(lv)

	var pos_title := Label.new()
	pos_title.text = "POSITION"
	pos_title.add_theme_font_size_override("font_size", 11)
	pos_title.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	lv.add_child(pos_title)

	var pos_row := HBoxContainer.new()
	lv.add_child(pos_row)

	pos_big_label = Label.new()
	pos_big_label.text = "6"
	pos_big_label.add_theme_font_size_override("font_size", 52)
	pos_big_label.add_theme_color_override("font_color", Color.WHITE)
	pos_row.add_child(pos_big_label)

	pos_total_label = Label.new()
	pos_total_label.text = " / 6"
	pos_total_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	pos_total_label.add_theme_font_size_override("font_size", 22)
	pos_total_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	pos_row.add_child(pos_total_label)

	# 2. TOP-CENTER LIVE REAR-VIEW MIRROR + 5 HEALTH LEDS
	var mirror_frame := PanelContainer.new()
	mirror_frame.anchor_left = 0.5
	mirror_frame.anchor_right = 0.5
	mirror_frame.offset_left = -220
	mirror_frame.offset_top = 20
	mirror_frame.offset_right = 220
	mirror_frame.offset_bottom = 112
	var m_style := LuzorTheme.make_glass_panel(false, 0.82, 10, 4)
	mirror_frame.add_theme_stylebox_override("panel", m_style)
	add_child(mirror_frame)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(432, 84)
	mirror_frame.add_child(svc)

	mirror_viewport = SubViewport.new()
	mirror_viewport.size = Vector2i(280, 56)
	mirror_viewport.positional_shadow_atlas_size = 0
	mirror_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(mirror_viewport)

	var health_tab := PanelContainer.new()
	health_tab.anchor_left = 0.5
	health_tab.anchor_right = 0.5
	health_tab.offset_left = -52
	health_tab.offset_top = 110
	health_tab.offset_right = 52
	health_tab.offset_bottom = 132
	var h_style := StyleBoxFlat.new()
	h_style.bg_color = Color(0.06, 0.08, 0.1, 0.95)
	h_style.set_corner_radius_all(6)
	h_style.content_margin_left = 8
	h_style.content_margin_right = 8
	h_style.content_margin_top = 4
	h_style.content_margin_bottom = 4
	health_tab.add_theme_stylebox_override("panel", h_style)
	add_child(health_tab)

	var h_hbox := HBoxContainer.new()
	h_hbox.add_theme_constant_override("separation", 4)
	health_tab.add_child(h_hbox)
	for i in range(5):
		var seg := ColorRect.new()
		seg.custom_minimum_size = Vector2(13, 13)
		seg.color = Color(0.22, 1.0, 0.42)
		h_hbox.add_child(seg)
		health_segments.append(seg)

	# 3. TOP-RIGHT CIRCULAR MINIMAP + TOURS, VITESSE, RAPPORT & COMPTE-TOURS RPM
	var right_box := PanelContainer.new()
	right_box.anchor_left = 1.0
	right_box.anchor_right = 1.0
	right_box.offset_left = -295
	right_box.offset_top = 24
	right_box.offset_right = -28
	right_box.offset_bottom = 205
	right_box.add_theme_stylebox_override("panel", glass_style)
	add_child(right_box)

	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 12)
	right_box.add_child(rh)

	minimap_drawer = MinimapControl.new()
	(minimap_drawer as MinimapControl).hud_ref = self
	minimap_drawer.custom_minimum_size = Vector2(124, 124)
	rh.add_child(minimap_drawer)

	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", 2)
	rh.add_child(rv)

	var lap_row := HBoxContainer.new()
	lap_row.alignment = BoxContainer.ALIGNMENT_END
	rv.add_child(lap_row)

	var t_lbl := Label.new()
	t_lbl.text = "TOUR "
	t_lbl.add_theme_font_size_override("font_size", 11)
	t_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	lap_row.add_child(t_lbl)

	lap_val_label = Label.new()
	lap_val_label.text = "1/3"
	lap_val_label.add_theme_font_size_override("font_size", 20)
	lap_val_label.add_theme_color_override("font_color", Color.WHITE)
	lap_row.add_child(lap_val_label)

	# Speed + Gear row
	var spd_gear_row := HBoxContainer.new()
	spd_gear_row.alignment = BoxContainer.ALIGNMENT_END
	spd_gear_row.add_theme_constant_override("separation", 8)
	rv.add_child(spd_gear_row)

	gear_val_label = Label.new()
	gear_val_label.text = "N"
	gear_val_label.add_theme_font_size_override("font_size", 24)
	gear_val_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.18))
	spd_gear_row.add_child(gear_val_label)

	speed_val_label = Label.new()
	speed_val_label.text = "0"
	speed_val_label.add_theme_font_size_override("font_size", 32)
	speed_val_label.add_theme_color_override("font_color", Color.WHITE)
	spd_gear_row.add_child(speed_val_label)

	var kmh_lbl := Label.new()
	kmh_lbl.text = "km/h"
	kmh_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	kmh_lbl.add_theme_font_size_override("font_size", 11)
	kmh_lbl.add_theme_color_override("font_color", Color(0.65, 0.80, 0.92))
	rv.add_child(kmh_lbl)

	# 10-segment RPM Tachometer Bar
	var rpm_row := HBoxContainer.new()
	rpm_row.alignment = BoxContainer.ALIGNMENT_END
	rpm_row.add_theme_constant_override("separation", 2)
	rv.add_child(rpm_row)
	for i in range(10):
		var rseg := ColorRect.new()
		rseg.custom_minimum_size = Vector2(9, 8)
		rseg.color = Color(0.16, 0.22, 0.28)
		rpm_row.add_child(rseg)
		rpm_segments.append(rseg)

	var nitro_lbl := Label.new()
	nitro_lbl.text = "NITRO"
	nitro_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	nitro_lbl.add_theme_font_size_override("font_size", 10)
	nitro_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	rv.add_child(nitro_lbl)

	nitro_bar = LuzorTheme.make_progress_bar(100.0)
	nitro_bar.value = 55.0
	nitro_bar.custom_minimum_size = Vector2(106, 6)
	rv.add_child(nitro_bar)

	# 4. BOTTOM-CENTER PRO 3-SLOT POWERUP DECK + ACTIVE BUFF TIMERS
	var deck_wrap := VBoxContainer.new()
	deck_wrap.anchor_left = 0.5
	deck_wrap.anchor_right = 0.5
	deck_wrap.anchor_top = 1.0
	deck_wrap.anchor_bottom = 1.0
	deck_wrap.offset_left = -225
	deck_wrap.offset_right = 225
	deck_wrap.offset_top = -112
	deck_wrap.offset_bottom = -30
	deck_wrap.alignment = BoxContainer.ALIGNMENT_END
	deck_wrap.add_theme_constant_override("separation", 6)
	add_child(deck_wrap)

	# Active Buff Bars (Shield & Nitro duration)
	var buffs_row := HBoxContainer.new()
	buffs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	buffs_row.add_theme_constant_override("separation", 14)
	deck_wrap.add_child(buffs_row)

	shield_buff_box = HBoxContainer.new()
	shield_buff_box.visible = false
	var s_lbl := Label.new()
	s_lbl.text = "BOUCLIER "
	s_lbl.add_theme_font_size_override("font_size", 12)
	s_lbl.add_theme_color_override("font_color", Color(0.15, 1.0, 0.52))
	shield_buff_box.add_child(s_lbl)
	shield_buff_bar = ProgressBar.new()
	shield_buff_bar.max_value = 100.0
	shield_buff_bar.show_percentage = false
	shield_buff_bar.custom_minimum_size = Vector2(120, 10)
	shield_buff_box.add_child(shield_buff_bar)
	buffs_row.add_child(shield_buff_box)

	nitro_buff_box = HBoxContainer.new()
	nitro_buff_box.visible = false
	var n_lbl := Label.new()
	n_lbl.text = "NITRO "
	n_lbl.add_theme_font_size_override("font_size", 12)
	n_lbl.add_theme_color_override("font_color", Color(1.0, 0.52, 0.12))
	nitro_buff_box.add_child(n_lbl)
	nitro_buff_bar = ProgressBar.new()
	nitro_buff_bar.max_value = 100.0
	nitro_buff_bar.show_percentage = false
	nitro_buff_bar.custom_minimum_size = Vector2(120, 10)
	nitro_buff_box.add_child(nitro_buff_bar)
	buffs_row.add_child(nitro_buff_box)

	var slots_row := HBoxContainer.new()
	slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_row.add_theme_constant_override("separation", 10)
	deck_wrap.add_child(slots_row)

	for i in range(3):
		var sp := PanelContainer.new()
		sp.custom_minimum_size = Vector2(138, 46)
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.08, 0.11, 0.17, 0.78)
		st.border_color = Color(0.32, 0.45, 0.60, 0.55)
		st.set_border_width_all(2)
		st.set_corner_radius_all(9)
		st.content_margin_left = 10
		st.content_margin_right = 10
		st.content_margin_top = 6
		st.content_margin_bottom = 6
		sp.add_theme_stylebox_override("panel", st)
		slots_row.add_child(sp)
		slot_panels.append(sp)
		slot_styles.append(st)

		var sv := VBoxContainer.new()
		sv.alignment = BoxContainer.ALIGNMENT_CENTER
		sp.add_child(sv)

		var top_r := HBoxContainer.new()
		sv.add_child(top_r)

		var kl := Label.new()
		kl.text = "[%d]" % (i + 1)
		kl.add_theme_font_size_override("font_size", 11)
		kl.add_theme_color_override("font_color", Color(0.65, 0.78, 0.90))
		top_r.add_child(kl)
		slot_key_labels.append(kl)

		var rl := Label.new()
		rl.text = ""
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rl.add_theme_font_size_override("font_size", 10)
		rl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
		top_r.add_child(rl)
		slot_role_labels.append(rl)

		var nl := Label.new()
		nl.text = "VIDE"
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.add_theme_font_size_override("font_size", 16)
		nl.add_theme_color_override("font_color", Color(0.45, 0.52, 0.62))
		sv.add_child(nl)
		slot_name_labels.append(nl)

	# 5. TARGET LOCK-ON RETICLE (Screen-space projected onto locked rival!)
	lock_reticle = LockReticleControl.new()
	lock_reticle.size = Vector2(72, 72)
	lock_reticle.visible = false
	lock_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lock_reticle)

	lock_label = Label.new()
	lock_label.position = Vector2(-54, 68)
	lock_label.size = Vector2(180, 22)
	lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_label.add_theme_font_size_override("font_size", 12)
	lock_label.add_theme_color_override("font_color", Color(0.25, 0.95, 1.0))
	lock_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.95))
	lock_label.add_theme_constant_override("outline_size", 4)
	lock_reticle.add_child(lock_label)

	# 6. CENTER COUNTDOWN BANNER & WARNINGS
	countdown_label = Label.new()
	countdown_label.anchor_left = 0.5
	countdown_label.anchor_top = 0.36
	countdown_label.anchor_right = 0.5
	countdown_label.anchor_bottom = 0.36
	countdown_label.offset_left = -240
	countdown_label.offset_right = 240
	countdown_label.offset_top = -50
	countdown_label.offset_bottom = 50
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown_label.add_theme_font_size_override("font_size", 74)
	countdown_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	countdown_label.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.12, 0.9))
	countdown_label.add_theme_constant_override("outline_size", 8)
	add_child(countdown_label)

	wrong_way_label = Label.new()
	wrong_way_label.anchor_left = 0.5
	wrong_way_label.anchor_top = 0.22
	wrong_way_label.anchor_right = 0.5
	wrong_way_label.anchor_bottom = 0.22
	wrong_way_label.offset_left = -200
	wrong_way_label.offset_right = 200
	wrong_way_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrong_way_label.text = "SENS INVERSE"
	wrong_way_label.visible = false
	wrong_way_label.add_theme_font_size_override("font_size", 28)
	wrong_way_label.add_theme_color_override("font_color", Color(1.0, 0.22, 0.22))
	add_child(wrong_way_label)

	damage_warn_label = Label.new()
	damage_warn_label.anchor_left = 0.5
	damage_warn_label.anchor_top = 0.16
	damage_warn_label.anchor_right = 0.5
	damage_warn_label.anchor_bottom = 0.16
	damage_warn_label.offset_left = -220
	damage_warn_label.offset_right = 220
	damage_warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	damage_warn_label.text = "CHÂSSIS ENDOMMAGÉ"
	damage_warn_label.visible = false
	damage_warn_label.add_theme_font_size_override("font_size", 18)
	damage_warn_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.15))
	add_child(damage_warn_label)

	missile_warn_label = Label.new()
	missile_warn_label.anchor_left = 0.5
	missile_warn_label.anchor_top = 0.28
	missile_warn_label.anchor_right = 0.5
	missile_warn_label.anchor_bottom = 0.28
	missile_warn_label.offset_left = -260
	missile_warn_label.offset_right = 260
	missile_warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	missile_warn_label.text = "ALERTE ORBE — ACTIVEZ BOUCLIER"
	missile_warn_label.visible = false
	missile_warn_label.add_theme_font_size_override("font_size", 20)
	missile_warn_label.add_theme_color_override("font_color", Color(1.0, 0.20, 0.30))
	add_child(missile_warn_label)

	var ctrl := Label.new()
	ctrl.anchor_top = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.anchor_left = 0.5
	ctrl.anchor_right = 0.5
	ctrl.offset_left = -480
	ctrl.offset_top = -28
	ctrl.offset_right = 480
	ctrl.offset_bottom = -6
	ctrl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctrl.text = "ZQSD/Flèches : Conduire • Espace : Drift • E : Pouvoir • V : Tir Arrière • Shift : Nitro • T : Réactions"
	ctrl.add_theme_font_size_override("font_size", 11)
	ctrl.add_theme_color_override("font_color", Color(0.90, 0.94, 0.98, 0.72))
	ctrl.visible = not (DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or ("--touch-ui" in (OS.get_cmdline_args() + OS.get_cmdline_user_args())))
	add_child(ctrl)

	_build_sticker_wheel_and_tutorial()
	_build_mobile_touch_controls()
	_build_pause_and_results_overlays()


func _make_overlay_btn(txt: String, col: Color) -> Button:
	if col.g > 0.65:
		return LuzorTheme.make_primary_cta(txt, Vector2(280, 46), 14)
	return LuzorTheme.make_glass_button(txt, Vector2(280, 44), 13)


func _build_mobile_touch_controls() -> void:
	var cli := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	var show_touch := DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or ("--touch-ui" in cli)

	touch_controls_root = Control.new()
	touch_controls_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_controls_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_controls_root.visible = show_touch
	add_child(touch_controls_root)

	# Bottom-Left: Steering (Left / Right) + Drift above
	var left_wrap := VBoxContainer.new()
	left_wrap.anchor_left = 0.0; left_wrap.anchor_right = 0.0
	left_wrap.anchor_top = 1.0; left_wrap.anchor_bottom = 1.0
	left_wrap.offset_left = 26; left_wrap.offset_right = 230
	left_wrap.offset_top = -176; left_wrap.offset_bottom = -28
	left_wrap.add_theme_constant_override("separation", 10)
	touch_controls_root.add_child(left_wrap)

	var b_drift := _make_touch_btn("DRIFT", Vector2(198, 46), "drift")
	left_wrap.add_child(b_drift)

	var steer_row := HBoxContainer.new()
	steer_row.add_theme_constant_override("separation", 10)
	left_wrap.add_child(steer_row)
	steer_row.add_child(_make_touch_btn("◀", Vector2(94, 84), "left", 24))
	steer_row.add_child(_make_touch_btn("▶", Vector2(94, 84), "right", 24))

	# Bottom-Right: Powerups (Rear / Fire / Nitro) + Pedals (Brake / Gas)
	var right_wrap := VBoxContainer.new()
	right_wrap.anchor_left = 1.0; right_wrap.anchor_right = 1.0
	right_wrap.anchor_top = 1.0; right_wrap.anchor_bottom = 1.0
	right_wrap.offset_left = -318; right_wrap.offset_right = -26
	right_wrap.offset_top = -176; right_wrap.offset_bottom = -28
	right_wrap.add_theme_constant_override("separation", 10)
	touch_controls_root.add_child(right_wrap)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	right_wrap.add_child(act_row)
	act_row.add_child(_make_touch_btn("TIR AR.", Vector2(88, 46), "rear_fire", 11))
	act_row.add_child(_make_touch_btn("POUVOIR", Vector2(98, 46), "fire", 11))
	act_row.add_child(_make_touch_btn("NITRO", Vector2(86, 46), "boost", 11))

	var ped_row := HBoxContainer.new()
	ped_row.add_theme_constant_override("separation", 10)
	right_wrap.add_child(ped_row)
	ped_row.add_child(_make_touch_btn("FREIN", Vector2(92, 84), "brake", 13))
	var b_gas := _make_touch_btn("GAZ", Vector2(186, 84), "gas", 18)
	LuzorTheme.set_glass_button_active(b_gas, true)
	ped_row.add_child(b_gas)

	# Top-Left Quick Touch Buttons: Pause & Stickers
	var top_touch := HBoxContainer.new()
	top_touch.offset_left = 28; top_touch.offset_top = 132
	top_touch.add_theme_constant_override("separation", 8)
	touch_controls_root.add_child(top_touch)

	var b_pause := LuzorTheme.make_glass_button("PAUSE", Vector2(80, 34), 11)
	b_pause.focus_mode = Control.FOCUS_NONE
	b_pause.pressed.connect(emit_signal.bind("pause_requested"))
	top_touch.add_child(b_pause)

	var b_react := LuzorTheme.make_glass_button("RÉACT.", Vector2(80, 34), 11)
	b_react.focus_mode = Control.FOCUS_NONE
	b_react.pressed.connect(toggle_sticker_wheel)
	top_touch.add_child(b_react)


func _make_touch_btn(txt: String, sz: Vector2, input_key: String, font_sz: int = 13) -> Button:
	var b := LuzorTheme.make_glass_button(txt, sz, font_sz)
	var st := LuzorTheme.make_glass_panel(false, 0.62, 10, 4)
	var st_p := LuzorTheme.make_glass_panel(true, 0.78, 10, 4)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st)
	b.add_theme_stylebox_override("pressed", st_p)
	b.focus_mode = Control.FOCUS_NONE
	b.button_down.connect(_set_touch_input.bind(input_key, true))
	b.button_up.connect(_set_touch_input.bind(input_key, false))
	return b


func _set_touch_input(key: String, pressed: bool) -> void:
	if is_instance_valid(player_node) and "touch_input" in player_node:
		player_node.touch_input[key] = pressed


func _build_pause_and_results_overlays() -> void:
	var card_st := LuzorTheme.make_glass_panel(false, 0.88, 16, 32)

	# 1. PAUSE OVERLAY
	pause_overlay = ColorRect.new()
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.color = Color(0.02, 0.03, 0.06, 0.68)
	pause_overlay.visible = false
	add_child(pause_overlay)

	var p_center := CenterContainer.new()
	p_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.add_child(p_center)

	var p_card := PanelContainer.new()
	p_card.add_theme_stylebox_override("panel", card_st)
	p_center.add_child(p_card)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 14)
	p_card.add_child(pv)

	var pt := Label.new()
	pt.text = "PAUSE"
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pt.add_theme_font_size_override("font_size", 34)
	pt.add_theme_color_override("font_color", Color(1.0, 0.58, 0.14))
	pv.add_child(pt)

	var b_res := _make_overlay_btn("▶  REPRENDRE", Color(0.14, 0.88, 0.48))
	b_res.pressed.connect(emit_signal.bind("resume_requested"))
	pv.add_child(b_res)
	pause_first_btn = b_res

	var b_rst := _make_overlay_btn("↻  RECOMMENCER", Color(1.0, 0.52, 0.12))
	b_rst.pressed.connect(emit_signal.bind("restart_requested"))
	pv.add_child(b_rst)

	var b_gar := _make_overlay_btn("GARAGE", Color(0.24, 0.72, 1.0))
	b_gar.pressed.connect(emit_signal.bind("garage_requested"))
	pv.add_child(b_gar)

	var b_men := _make_overlay_btn("←  MENU D'OUVERTURE", Color(0.24, 0.72, 1.0))
	b_men.pressed.connect(emit_signal.bind("menu_requested"))
	pv.add_child(b_men)

	# 2. END-OF-RACE RESULTS OVERLAY
	results_overlay = ColorRect.new()
	results_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	results_overlay.color = Color(0.02, 0.03, 0.06, 0.78)
	results_overlay.visible = false
	add_child(results_overlay)

	var r_center := CenterContainer.new()
	r_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	results_overlay.add_child(r_center)

	var r_card := PanelContainer.new()
	r_card.add_theme_stylebox_override("panel", card_st)
	r_center.add_child(r_card)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 12)
	r_card.add_child(rv)

	var r_title := Label.new()
	r_title.text = "COURSE TERMINÉE — PORT DE DOUALA"
	r_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r_title.add_theme_font_size_override("font_size", 15)
	r_title.add_theme_color_override("font_color", Color(0.32, 0.82, 1.0))
	rv.add_child(r_title)

	res_rank_lbl = Label.new()
	res_rank_lbl.text = "1er / 6"
	res_rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res_rank_lbl.add_theme_font_size_override("font_size", 52)
	res_rank_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.18))
	rv.add_child(res_rank_lbl)

	res_time_lbl = Label.new()
	res_time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res_time_lbl.add_theme_font_size_override("font_size", 18)
	res_time_lbl.add_theme_color_override("font_color", Color.WHITE)
	rv.add_child(res_time_lbl)

	res_rewards_lbl = Label.new()
	res_rewards_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res_rewards_lbl.add_theme_font_size_override("font_size", 17)
	res_rewards_lbl.add_theme_color_override("font_color", Color(0.18, 0.96, 0.52))
	rv.add_child(res_rewards_lbl)

	res_level_lbl = Label.new()
	res_level_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res_level_lbl.add_theme_font_size_override("font_size", 16)
	res_level_lbl.add_theme_color_override("font_color", Color(1.0, 0.55, 0.12))
	rv.add_child(res_level_lbl)

	var rb_row := HBoxContainer.new()
	rb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rb_row.add_theme_constant_override("separation", 14)
	rv.add_child(rb_row)

	var b_rematch := _make_overlay_btn("↻  REVANCHE", Color(1.0, 0.48, 0.10))
	b_rematch.custom_minimum_size = Vector2(200, 50)
	b_rematch.pressed.connect(emit_signal.bind("restart_requested"))
	rb_row.add_child(b_rematch)
	results_first_btn = b_rematch

	var b_garage := _make_overlay_btn("GARAGE", Color(0.14, 0.84, 0.48))
	b_garage.custom_minimum_size = Vector2(180, 50)
	b_garage.pressed.connect(emit_signal.bind("garage_requested"))
	rb_row.add_child(b_garage)

	var b_menu := _make_overlay_btn("MENU D'OUVERTURE", Color(0.24, 0.72, 1.0))
	b_menu.custom_minimum_size = Vector2(210, 50)
	b_menu.pressed.connect(emit_signal.bind("menu_requested"))
	rb_row.add_child(b_menu)


func set_pause_visible(vis: bool) -> void:
	if pause_overlay:
		pause_overlay.visible = vis
		if vis and pause_first_btn:
			pause_first_btn.call_deferred("grab_focus")


func _unhandled_input(event: InputEvent) -> void:
	if pause_overlay and pause_overlay.visible:
		if (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE) or (event is InputEventJoypadButton and event.pressed and ((event as InputEventJoypadButton).button_index == JOY_BUTTON_START or (event as InputEventJoypadButton).button_index == JOY_BUTTON_B)):
			emit_signal("resume_requested")
			get_viewport().set_input_as_handled()
	elif sticker_wheel_root and sticker_wheel_root.visible:
		if event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B:
			toggle_sticker_wheel(0)
			get_viewport().set_input_as_handled()


func show_results(rank: int, total: int, time_sec: float, rewards: Dictionary, career_res: Dictionary = {}) -> void:
	if results_overlay == null:
		return
	if total <= 1:
		res_rank_lbl.text = "CONTRE-LA-MONTRE"
	else:
		var suffix := "er" if rank == 1 else "e"
		res_rank_lbl.text = "%d%s / %d" % [rank, suffix, total]
	var mins := int(time_sec / 60.0)
	var secs := fmod(time_sec, 60.0)
	var rec_str := "  •  NOUVEAU RECORD" if bool(rewards.get("is_new_record", false)) else ""
	res_time_lbl.text = "Temps : %02d:%05.2f%s" % [mins, secs, rec_str]
	res_rewards_lbl.text = "+%d XP   •   +%d PIÈCES   •   +%d FANS" % [
		int(rewards.get("xp_earned", 0)),
		int(rewards.get("coins_earned", 0)),
		int(rewards.get("fans_earned", 0)),
	]
	var extra_lines: Array[String] = []
	if str(rewards.get("split_summary", "")) != "":
		extra_lines.append(str(rewards["split_summary"]))
	if not career_res.is_empty():
		if bool(career_res.get("passed", false)):
			var bonus_txt := " (+%d PIÈCES)" % int(career_res.get("bonus_coins", 0)) if bool(career_res.get("first_clear", false)) else ""
			extra_lines.append("OBJECTIF CARRIÈRE RÉUSSI%s" % bonus_txt)
		else:
			extra_lines.append("OBJECTIF NON ATTEINT : %s" % str(career_res.get("objective_text", "")))
	if bool(rewards.get("ghost_saved", false)):
		extra_lines.append("FANTÔME RECORD SAUVEGARDÉ")
	if bool(rewards.get("leveled_up", false)):
		extra_lines.append("PASSAGE AU NIVEAU %d (+500 PIÈCES)" % int(rewards.get("new_level", 1)))
	res_level_lbl.text = "\n".join(extra_lines)
	results_overlay.visible = true
	if results_first_btn:
		results_first_btn.call_deferred("grab_focus")


func set_countdown_text(txt: String, col: Color = Color(1.0, 0.85, 0.25)) -> void:
	if countdown_label == null:
		return
	countdown_label.text = txt
	countdown_label.visible = txt != ""
	countdown_label.add_theme_color_override("font_color", col)


func bind_mirror_and_minimap(main_world: World3D, mirror_cam: Camera3D, curve: Curve3D, p_node: Node3D, ai_list: Array[AICar], p_remotes: Array[Node3D] = []) -> void:
	track_curve = curve
	player_node = p_node
	rival_nodes = ai_list
	remote_nodes = p_remotes
	mirror_viewport.world_3d = main_world
	if mirror_cam.get_parent():
		mirror_cam.reparent(mirror_viewport, false)
	else:
		mirror_viewport.add_child(mirror_cam)
	mirror_cam.current = true


func _powerup_role(t: String) -> String:
	match t:
		"NITRO": return "VITESSE"
		"SHIELD": return "DÉFENSE"
		"SHOCKWAVE": return "ZONE 360°"
		"LIGHTNING": return "GUIDÉ"
		"MINE": return "PIÈGE AR."
	return ""


func update_hud(
	speed_kmh: float,
	slots: Array[String],
	active_slot: int,
	_is_drifting: bool,
	lap: int,
	health: float,
	nitro_gauge: float,
	race_pos: int,
	total_racers: int,
	wrong_way: bool,
	gear_label: String = "1",
	rpm_norm: float = 0.25,
	shield_ratio: float = 0.0,
	nitro_ratio: float = 0.0,
	locked_target: Node3D = null,
	incoming_threat: bool = false
) -> void:
	pos_big_label.text = str(race_pos)
	pos_total_label.text = " / %d" % total_racers
	var max_l := int(player_node.get("total_laps")) if is_instance_valid(player_node) else 3
	lap_val_label.text = "%d/%d" % [mini(lap, max_l), max_l]
	speed_val_label.text = "%d" % int(round(speed_kmh))
	gear_val_label.text = gear_label
	nitro_bar.value = nitro_gauge
	wrong_way_label.visible = wrong_way
	damage_warn_label.visible = health < 35.0
	missile_warn_label.visible = incoming_threat

	# 10-segment RPM Tachometer (cyan -> amber -> redline)
	var lit_rpm := int(round(clampf(rpm_norm, 0.0, 1.0) * 10.0))
	for i in range(rpm_segments.size()):
		if i < lit_rpm:
			if i >= 8:
				rpm_segments[i].color = Color(1.0, 0.20, 0.18)
			elif i >= 6:
				rpm_segments[i].color = Color(1.0, 0.72, 0.12)
			else:
				rpm_segments[i].color = Color(0.20, 0.88, 1.0)
		else:
			rpm_segments[i].color = Color(0.14, 0.19, 0.26)

	# 5-segment Health LEDs
	var lit_bars := int(ceil((health / 100.0) * 5.0))
	for i in range(5):
		var col := Color(0.22, 1.0, 0.42) if health >= 40.0 else Color(1.0, 0.35, 0.15)
		health_segments[i].color = col if i < lit_bars else Color(0.18, 0.22, 0.24)

	# Active Buff Bars
	shield_buff_box.visible = shield_ratio > 0.01
	shield_buff_bar.value = shield_ratio * 100.0
	nitro_buff_box.visible = nitro_ratio > 0.01
	nitro_buff_bar.value = nitro_ratio * 100.0

	# 3-Slot Powerup Deck (Monochrome smoked-glass cards, crisp white active slot!)
	for i in range(3):
		var item := slots[i] if i < slots.size() else ""
		var is_sel := (i == active_slot)
		var st := slot_styles[i]
		if item == "":
			slot_name_labels[i].text = "VIDE"
			slot_name_labels[i].add_theme_color_override("font_color", Color(0.42, 0.48, 0.56))
			slot_role_labels[i].text = ""
			st.bg_color = Color(0.06, 0.08, 0.11, 0.72 if is_sel else 0.50)
			st.border_color = Color(1.0, 1.0, 1.0, 0.22 if is_sel else 0.08)
			st.set_border_width_all(1)
		else:
			var pcol := PowerupPickup.type_color(item)
			slot_name_labels[i].text = PowerupPickup.display_name(item)
			slot_name_labels[i].add_theme_color_override("font_color", Color(0.05, 0.06, 0.09) if is_sel else pcol.lightened(0.25))
			slot_role_labels[i].text = _powerup_role(item)
			slot_role_labels[i].add_theme_color_override("font_color", Color(0.20, 0.24, 0.30) if is_sel else LuzorTheme.COL_MUTED)
			slot_key_labels[i].add_theme_color_override("font_color", Color(0.20, 0.24, 0.30) if is_sel else LuzorTheme.COL_SUBTLE)
			st.bg_color = Color(0.94, 0.96, 0.98, 0.95) if is_sel else Color(0.05, 0.07, 0.10, 0.68)
			st.border_color = Color(1.0, 1.0, 1.0, 0.0) if is_sel else Color(1.0, 1.0, 1.0, 0.10)
			st.set_border_width_all(1)

	# Target Lock-On Reticle
	if locked_target != null and is_instance_valid(locked_target) and is_instance_valid(player_node):
		var cam := player_node.get("camera") as Camera3D
		if cam != null:
			var tgt_pos := locked_target.global_position + Vector3(0.0, 0.85, 0.0)
			if not cam.is_position_behind(tgt_pos):
				var sp := cam.unproject_position(tgt_pos)
				lock_reticle.visible = true
				lock_reticle.position = sp - lock_reticle.size * 0.5
				var dist_m := int(round(player_node.global_position.distance_to(locked_target.global_position)))
				lock_label.text = "VERROUILLÉ • %dm" % dist_m
			else:
				lock_reticle.visible = false
	else:
		lock_reticle.visible = false

	if speed_fx_rect and speed_fx_rect.material is ShaderMaterial:
		var fx_val := clampf((speed_kmh - 80.0) / 140.0, 0.0, 1.0) if GameState.speed_fx_enabled else 0.0
		(speed_fx_rect.material as ShaderMaterial).set_shader_parameter("intensity", fx_val)

	if minimap_drawer:
		minimap_drawer.queue_redraw()


func _build_sticker_wheel_and_tutorial() -> void:
	# 1. F10 — 8-Sticker Radial Wheel (Monochrome Smoked-Glass Hub)
	sticker_wheel_root = Control.new()
	sticker_wheel_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	sticker_wheel_root.visible = false
	add_child(sticker_wheel_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.05, 0.42)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sticker_wheel_root.add_child(dim)

	var hub := Control.new()
	hub.anchor_left = 0.5; hub.anchor_right = 0.5
	hub.anchor_top = 0.5; hub.anchor_bottom = 0.5
	hub.offset_left = -220; hub.offset_right = 220
	hub.offset_top = -195; hub.offset_bottom = 195
	sticker_wheel_root.add_child(hub)

	var center_card := PanelContainer.new()
	center_card.position = Vector2(142, 162)
	center_card.custom_minimum_size = Vector2(156, 66)
	center_card.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.84, 32, 10))
	hub.add_child(center_card)

	var c_lbl := Label.new()
	c_lbl.text = "RÉACTIONS\n[1 – 8]"
	c_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	c_lbl.add_theme_font_size_override("font_size", 11)
	c_lbl.add_theme_color_override("font_color", LuzorTheme.COL_TEXT)
	center_card.add_child(c_lbl)

	var center_pt := Vector2(220, 195)
	var radius_x := 162.0
	var radius_y := 134.0
	for i in range(STICKERS.size()):
		var ang := -PI * 0.5 + float(i) * (TAU / float(STICKERS.size()))
		var btn_w := 124.0
		var btn_h := 38.0
		var b := LuzorTheme.make_glass_button("[%d] %s" % [i + 1, STICKERS[i]], Vector2(btn_w, btn_h), 11)
		b.position = center_pt + Vector2(cos(ang) * radius_x - btn_w * 0.5, sin(ang) * radius_y - btn_h * 0.5)
		b.pressed.connect(trigger_sticker_by_index.bind(i))
		hub.add_child(b)
		if i == 0:
			sticker_first_btn = b

	sticker_mute_btn = LuzorTheme.make_glass_button("", Vector2(190, 32), 10)
	sticker_mute_btn.position = Vector2(125, 360)
	sticker_mute_btn.pressed.connect(_on_toggle_stickers_mute)
	hub.add_child(sticker_mute_btn)
	_refresh_sticker_mute_btn()

	# Sticker Feed Toast (Top-Left below Position)
	sticker_toast_panel = PanelContainer.new()
	sticker_toast_panel.offset_left = 28; sticker_toast_panel.offset_top = 136
	sticker_toast_panel.visible = false
	sticker_toast_panel.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(true, 0.72, 10, 12))
	add_child(sticker_toast_panel)

	sticker_toast_lbl = Label.new()
	sticker_toast_lbl.add_theme_font_size_override("font_size", 13)
	sticker_toast_lbl.add_theme_color_override("font_color", Color.WHITE)
	sticker_toast_panel.add_child(sticker_toast_lbl)

	# 2. F12 — Interactive Guided Tutorial Card (Top-Center below Mirror)
	tutorial_panel = PanelContainer.new()
	tutorial_panel.anchor_left = 0.5; tutorial_panel.anchor_right = 0.5
	tutorial_panel.offset_left = -280; tutorial_panel.offset_right = 280
	tutorial_panel.offset_top = 142; tutorial_panel.offset_bottom = 248
	tutorial_panel.visible = false
	tutorial_panel.add_theme_stylebox_override("panel", LuzorTheme.make_glass_panel(false, 0.80, 12, 16))
	add_child(tutorial_panel)

	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	tutorial_panel.add_child(tv)

	var th_r := HBoxContainer.new()
	tv.add_child(th_r)

	tutorial_step_lbl = Label.new()
	tutorial_step_lbl.add_theme_font_size_override("font_size", 11)
	tutorial_step_lbl.add_theme_color_override("font_color", LuzorTheme.COL_ACCENT)
	th_r.add_child(tutorial_step_lbl)

	var sp_t := Control.new(); sp_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; th_r.add_child(sp_t)

	tutorial_title_lbl = Label.new()
	tutorial_title_lbl.add_theme_font_size_override("font_size", 13)
	tutorial_title_lbl.add_theme_color_override("font_color", Color.WHITE)
	th_r.add_child(tutorial_title_lbl)

	tutorial_desc_lbl = Label.new()
	tutorial_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_desc_lbl.add_theme_font_size_override("font_size", 12)
	tutorial_desc_lbl.add_theme_color_override("font_color", LuzorTheme.COL_MUTED)
	tv.add_child(tutorial_desc_lbl)

	tutorial_bar = LuzorTheme.make_progress_bar(100.0)
	tutorial_bar.custom_minimum_size = Vector2(0, 6)
	tv.add_child(tutorial_bar)


func _refresh_sticker_mute_btn() -> void:
	if sticker_mute_btn:
		sticker_mute_btn.text = "RÉACTIONS : COUPÉES" if GameState.stickers_muted else "RÉACTIONS : ACTIVES"
		LuzorTheme.set_glass_button_active(sticker_mute_btn, GameState.stickers_muted)


func _on_toggle_stickers_mute() -> void:
	GameState.stickers_muted = not GameState.stickers_muted
	GameState.save_profile()
	_refresh_sticker_mute_btn()


func is_sticker_wheel_open() -> bool:
	return sticker_wheel_root != null and sticker_wheel_root.visible


func toggle_sticker_wheel(force_state: int = -1) -> void:
	if sticker_wheel_root == null:
		return
	if force_state == 0:
		sticker_wheel_root.visible = false
	elif force_state == 1:
		sticker_wheel_root.visible = true
	else:
		sticker_wheel_root.visible = not sticker_wheel_root.visible
	if sticker_wheel_root.visible and sticker_first_btn:
		sticker_first_btn.call_deferred("grab_focus")


func trigger_sticker_by_index(idx: int) -> void:
	if idx < 0 or idx >= STICKERS.size():
		return
	toggle_sticker_wheel(0)
	emit_signal("sticker_selected", STICKERS[idx])


func show_sticker_toast(sender_name: String, txt: String) -> void:
	if GameState.stickers_muted or sticker_toast_panel == null or sticker_toast_lbl == null:
		return
	sticker_toast_lbl.text = "%s  •  %s" % [sender_name.to_upper(), txt.to_upper()]
	sticker_toast_panel.visible = true
	sticker_toast_panel.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(sticker_toast_panel, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(func(): sticker_toast_panel.visible = false)


func set_tutorial_step(step_num: int, total_steps: int, title: String, desc: String, progress: float) -> void:
	if tutorial_panel == null:
		return
	tutorial_panel.visible = true
	tutorial_step_lbl.text = "TUTORIEL  •  ÉTAPE %d / %d" % [step_num, total_steps]
	tutorial_title_lbl.text = title.to_upper()
	tutorial_desc_lbl.text = desc
	tutorial_bar.value = clampf(progress * 100.0, 0.0, 100.0)


func hide_tutorial() -> void:
	if tutorial_panel:
		tutorial_panel.visible = false


func set_split_screen_minimal(minimal: bool) -> void:
	for child in get_children():
		if child is Control:
			if child == countdown_label or child == pause_overlay or child == results_overlay or child == sticker_wheel_root or child == sticker_toast_panel:
				continue
			(child as Control).visible = not minimal
