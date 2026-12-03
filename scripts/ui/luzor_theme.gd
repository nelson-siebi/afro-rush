extends RefCounted
class_name LuzorTheme

# Reusable AAA Glassmorphism UI Kit for LUZOR (Nelsius Studio)
const COL_BG_DARK := Color(0.04, 0.06, 0.11)
const COL_CYAN := Color(0.16, 0.86, 1.0)
const COL_ORANGE := Color(1.0, 0.46, 0.10)
const COL_EMERALD := Color(0.12, 0.90, 0.50)
const COL_GOLD := Color(1.0, 0.82, 0.18)
const COL_MUTED := Color(0.68, 0.78, 0.88)


static func make_frosted_backdrop() -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_strength : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 5.5 * blur_strength;
	vec4 col = textureLod(screen_tex, SCREEN_UV, 2.8 * blur_strength) * 0.40;
	col += textureLod(screen_tex, SCREEN_UV + vec2(px.x, 0.0), 2.2 * blur_strength) * 0.15;
	col += textureLod(screen_tex, SCREEN_UV - vec2(px.x, 0.0), 2.2 * blur_strength) * 0.15;
	col += textureLod(screen_tex, SCREEN_UV + vec2(0.0, px.y), 2.2 * blur_strength) * 0.15;
	col += textureLod(screen_tex, SCREEN_UV - vec2(0.0, px.y), 2.2 * blur_strength) * 0.15;
	float scan = 0.97 + 0.03 * sin(SCREEN_UV.y * 300.0);
	vec3 tint = mix(col.rgb * 0.46, vec3(0.03, 0.07, 0.14), 0.52) * scan;
	COLOR = vec4(tint, blur_strength);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	rect.material = mat
	return rect


static func make_glass_panel(border_col: Color = COL_CYAN, bg_alpha: float = 0.62, radius: int = 16, pad: int = 20) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.08, 0.15, bg_alpha)
	st.border_color = Color(border_col.r, border_col.g, border_col.b, 0.82)
	st.set_border_width_all(2)
	st.set_corner_radius_all(radius)
	st.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.20)
	st.shadow_size = 18
	st.content_margin_left = pad
	st.content_margin_right = pad
	st.content_margin_top = pad - 4
	st.content_margin_bottom = pad - 4
	return st


static func make_button(txt: String, accent: Color, min_sz: Vector2 = Vector2(240, 48), font_sz: int = 16) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = min_sz
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color.WHITE)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.82)
	n.border_color = Color(accent.r, accent.g, accent.b, 0.88)
	n.set_border_width_all(2)
	n.set_corner_radius_all(10)
	n.shadow_color = Color(accent.r, accent.g, accent.b, 0.18)
	n.shadow_size = 8
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(accent.r * 0.50, accent.g * 0.50, accent.b * 0.50, 0.94)
	h.border_color = accent.lightened(0.25)
	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = accent
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	return btn


static func make_nav_tab(txt: String) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(126, 40)
	btn.add_theme_font_size_override("font_size", 14)
	set_nav_tab_active(btn, false)
	return btn


static func set_nav_tab_active(btn: Button, active: bool) -> void:
	var st := StyleBoxFlat.new()
	st.set_corner_radius_all(8)
	if active:
		st.bg_color = Color(0.16, 0.86, 1.0, 0.24)
		st.border_color = COL_CYAN
		st.border_width_bottom = 3
		btn.add_theme_color_override("font_color", Color.WHITE)
	else:
		st.bg_color = Color(0.08, 0.12, 0.20, 0.35)
		st.border_color = Color(0.30, 0.45, 0.62, 0.30)
		st.border_width_bottom = 1
		btn.add_theme_color_override("font_color", COL_MUTED)
	var h := st.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.16, 0.86, 1.0, 0.16)
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", st)


static func make_slider(initial_val: float, accent: Color) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = initial_val
	sl.custom_minimum_size = Vector2(260, 26)
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color(0.10, 0.16, 0.26, 0.88)
	rail.set_corner_radius_all(5)
	rail.content_margin_top = 5
	rail.content_margin_bottom = 5
	var fill := StyleBoxFlat.new()
	fill.bg_color = accent
	fill.set_corner_radius_all(5)
	fill.shadow_color = Color(accent.r, accent.g, accent.b, 0.50)
	fill.shadow_size = 8
	sl.add_theme_stylebox_override("slider", rail)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
	return sl


static func make_accent_line(col: Color = COL_CYAN) -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 2)
	r.color = Color(col.r, col.g, col.b, 0.85)
	return r
