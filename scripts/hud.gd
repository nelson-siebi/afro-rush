extends CanvasLayer
class_name RaceHUD

var pos_big_label: Label
var pos_total_label: Label
var lap_val_label: Label
var speed_val_label: Label
var countdown_label: Label
var wrong_way_label: Label
var nitro_bar: ProgressBar
var health_segments: Array[ColorRect] = []
var mirror_viewport: SubViewport
var minimap_drawer: Control
var speed_fx_rect: ColorRect

var track_curve: Curve3D
var player_node: Node3D
var rival_nodes: Array[AICar] = []


class MinimapControl extends Control:
	var hud_ref: RaceHUD

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.46
		draw_circle(center, radius, Color(0.10, 0.15, 0.22, 0.65))
		draw_arc(center, radius, 0.0, TAU, 64, Color(0.24, 0.70, 1.0, 0.88), 2.2, true)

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
		draw_polyline(poly, Color(0.96, 0.56, 0.18, 0.92), 3.5, true)

		for ai in hud_ref.rival_nodes:
			if is_instance_valid(ai):
				var rp := center + (Vector2(ai.global_position.x, ai.global_position.z) - mid) * scale_f
				draw_circle(rp, 4.0, Color(0.96, 0.45, 0.15))

		if is_instance_valid(hud_ref.player_node):
			var pp := center + (Vector2(hud_ref.player_node.global_position.x, hud_ref.player_node.global_position.z) - mid) * scale_f
			draw_circle(pp, 5.5, Color.WHITE)
			draw_arc(pp, 5.5, 0, TAU, 16, Color(0.08, 0.08, 0.08), 1.5)


func _ready() -> void:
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
	float vig = smoothstep(0.55, 1.15, dist) * intensity * 0.40;
	COLOR = vec4(0.02, 0.04, 0.08, vig);
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	speed_fx_rect.material = smat
	add_child(speed_fx_rect)

	var glass_style := StyleBoxFlat.new()
	glass_style.bg_color = Color(0.14, 0.20, 0.28, 0.64)
	glass_style.border_color = Color(0.28, 0.72, 1.0, 0.68)
	glass_style.set_border_width_all(1)
	glass_style.set_corner_radius_all(10)
	glass_style.content_margin_left = 14
	glass_style.content_margin_right = 14
	glass_style.content_margin_top = 8
	glass_style.content_margin_bottom = 8

	# 1. TOP-LEFT BLUR PANEL: Position
	var left_box := PanelContainer.new()
	left_box.offset_left = 34
	left_box.offset_top = 26
	left_box.offset_right = 215
	left_box.offset_bottom = 132
	left_box.add_theme_stylebox_override("panel", glass_style)
	add_child(left_box)

	var lv := VBoxContainer.new()
	left_box.add_child(lv)

	var pos_title := Label.new()
	pos_title.text = "Position"
	pos_title.add_theme_font_size_override("font_size", 15)
	pos_title.add_theme_color_override("font_color", Color(0.32, 0.78, 1.0))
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

	# 2. TOP-CENTER LIVE REAR-VIEW MIRROR (Optimized 360x72 SubViewport!) + 5 GREEN HEALTH LEDS
	var mirror_frame := PanelContainer.new()
	mirror_frame.anchor_left = 0.5
	mirror_frame.anchor_right = 0.5
	mirror_frame.offset_left = -220
	mirror_frame.offset_top = 22
	mirror_frame.offset_right = 220
	mirror_frame.offset_bottom = 114
	var m_style := StyleBoxFlat.new()
	m_style.bg_color = Color(0.05, 0.06, 0.08, 0.95)
	m_style.border_color = Color(0.25, 0.68, 0.98, 0.85)
	m_style.set_border_width_all(3)
	m_style.set_corner_radius_all(12)
	m_style.content_margin_left = 4
	m_style.content_margin_right = 4
	m_style.content_margin_top = 4
	m_style.content_margin_bottom = 4
	mirror_frame.add_theme_stylebox_override("panel", m_style)
	add_child(mirror_frame)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(432, 84)
	mirror_frame.add_child(svc)

	mirror_viewport = SubViewport.new()
	mirror_viewport.size = Vector2i(280, 56)
	mirror_viewport.positional_shadow_atlas_size = 0 # Zero shadow overhead in rear-view mirror!
	mirror_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(mirror_viewport)

	var health_tab := PanelContainer.new()
	health_tab.anchor_left = 0.5
	health_tab.anchor_right = 0.5
	health_tab.offset_left = -46
	health_tab.offset_top = 112
	health_tab.offset_right = 46
	health_tab.offset_bottom = 134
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
		seg.custom_minimum_size = Vector2(11, 13)
		seg.color = Color(0.22, 1.0, 0.42)
		h_hbox.add_child(seg)
		health_segments.append(seg)

	# 3. TOP-RIGHT CIRCULAR MINIMAP + TOURS, KM/H & NITRO BAR
	var right_box := PanelContainer.new()
	right_box.anchor_left = 1.0
	right_box.anchor_right = 1.0
	right_box.offset_left = -255
	right_box.offset_top = 26
	right_box.offset_right = -30
	right_box.offset_bottom = 186
	right_box.add_theme_stylebox_override("panel", glass_style)
	add_child(right_box)

	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 10)
	right_box.add_child(rh)

	minimap_drawer = MinimapControl.new()
	(minimap_drawer as MinimapControl).hud_ref = self
	minimap_drawer.custom_minimum_size = Vector2(124, 124)
	rh.add_child(minimap_drawer)

	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rh.add_child(rv)

	var t_lbl := Label.new()
	t_lbl.text = "Tours"
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", Color(0.32, 0.78, 1.0))
	rv.add_child(t_lbl)

	lap_val_label = Label.new()
	lap_val_label.text = "1/3"
	lap_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lap_val_label.add_theme_font_size_override("font_size", 22)
	lap_val_label.add_theme_color_override("font_color", Color.WHITE)
	rv.add_child(lap_val_label)

	var s_lbl := Label.new()
	s_lbl.text = "km/h"
	s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s_lbl.add_theme_font_size_override("font_size", 13)
	s_lbl.add_theme_color_override("font_color", Color(0.32, 0.78, 1.0))
	rv.add_child(s_lbl)

	speed_val_label = Label.new()
	speed_val_label.text = "0"
	speed_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_val_label.add_theme_font_size_override("font_size", 28)
	speed_val_label.add_theme_color_override("font_color", Color.WHITE)
	rv.add_child(speed_val_label)

	nitro_bar = ProgressBar.new()
	nitro_bar.max_value = 100.0
	nitro_bar.value = 55.0
	nitro_bar.show_percentage = false
	nitro_bar.custom_minimum_size = Vector2(72, 8)
	rv.add_child(nitro_bar)

	# 4. CENTER COUNTDOWN BANNER (3 - 2 - 1 - GO!) & WRONG-WAY WARNING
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
	wrong_way_label.anchor_top = 0.24
	wrong_way_label.anchor_right = 0.5
	wrong_way_label.anchor_bottom = 0.24
	wrong_way_label.offset_left = -200
	wrong_way_label.offset_right = 200
	wrong_way_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrong_way_label.text = "⚠ SENS INVERSE"
	wrong_way_label.visible = false
	wrong_way_label.add_theme_font_size_override("font_size", 28)
	wrong_way_label.add_theme_color_override("font_color", Color(1.0, 0.22, 0.22))
	add_child(wrong_way_label)

	var ctrl := Label.new()
	ctrl.anchor_top = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 24
	ctrl.offset_top = -34
	ctrl.offset_right = 920
	ctrl.offset_bottom = -10
	ctrl.text = "ZQSD / Flèches : Conduire  •  Espace / Ctrl / Frein+Gaz : Drift  •  E / Clic G : Bonus  •  Shift : Nitro  •  Tab / C : Slot  •  R : Replacer"
	ctrl.add_theme_font_size_override("font_size", 13)
	ctrl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.82))
	add_child(ctrl)


func set_countdown_text(txt: String, col: Color = Color(1.0, 0.85, 0.25)) -> void:
	if countdown_label == null:
		return
	countdown_label.text = txt
	countdown_label.visible = txt != ""
	countdown_label.add_theme_color_override("font_color", col)


func bind_mirror_and_minimap(main_world: World3D, mirror_cam: Camera3D, curve: Curve3D, p_node: Node3D, ai_list: Array[AICar]) -> void:
	track_curve = curve
	player_node = p_node
	rival_nodes = ai_list
	mirror_viewport.world_3d = main_world
	if mirror_cam.get_parent():
		mirror_cam.reparent(mirror_viewport, false)
	else:
		mirror_viewport.add_child(mirror_cam)
	mirror_cam.current = true


func update_hud(speed_kmh: float, _slots: Array[String], _active_slot: int, _is_drifting: bool, lap: int, health: float, nitro_gauge: float, race_pos: int, total_racers: int, wrong_way: bool) -> void:
	pos_big_label.text = str(race_pos)
	pos_total_label.text = " / %d" % total_racers
	lap_val_label.text = "%d/3" % mini(lap, 3)
	speed_val_label.text = "%d" % int(round(speed_kmh))
	nitro_bar.value = nitro_gauge
	wrong_way_label.visible = wrong_way

	var lit_bars := int(ceil((health / 100.0) * 5.0))
	for i in range(5):
		health_segments[i].color = Color(0.22, 1.0, 0.42) if i < lit_bars else Color(0.18, 0.22, 0.24)

	if speed_fx_rect and speed_fx_rect.material is ShaderMaterial:
		(speed_fx_rect.material as ShaderMaterial).set_shader_parameter("intensity", clampf((speed_kmh - 80.0) / 140.0, 0.0, 1.0))

	if minimap_drawer:
		minimap_drawer.queue_redraw()
