class_name UIThemeBuilder
extends RefCounted
## 成品级《庄园领主》古铜羊皮 9-Slice 贴图 UI 主题（StyleBoxTexture 真实雕花金属边框 + 暗胡桃木底纹）

static func build_theme() -> Theme:
	var theme := Theme.new()

	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Microsoft YaHei UI",
		"Microsoft YaHei",
		"PingFang SC",
		"Noto Sans CJK SC",
		"SimHei"
	])
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	theme.default_font = font
	theme.default_font_size = 13

	# PanelContainer — 2025 现代暗黑曜石半透明毛玻璃底板 + 1px 香槟金细边
	theme.set_stylebox("panel", "PanelContainer", make_sleek_panel())

	# Button — 2026 精锻 9-Slice 金属/珐琅底板按钮（暗钢底 + 古铜双斜边 + 铆钉，绝不平淡！）
	theme.set_stylebox("normal", "Button", make_textured_button_style("res://assets/ui/btn_plate_dark.png", Color(1.0, 1.0, 1.0, 1.0), 12.0, 8, 4))
	theme.set_stylebox("hover", "Button", make_textured_button_style("res://assets/ui/btn_plate_dark.png", Color(1.18, 1.15, 1.08, 1.0), 12.0, 8, 4))
	theme.set_stylebox("pressed", "Button", make_textured_button_style("res://assets/ui/btn_plate_dark.png", Color(0.80, 0.78, 0.75, 1.0), 12.0, 8, 4))
	theme.set_stylebox("focus", "Button", make_textured_button_style("res://assets/ui/btn_plate_dark.png", Color(1.10, 1.08, 1.02, 1.0), 12.0, 8, 4))
	theme.set_stylebox("disabled", "Button", make_textured_button_style("res://assets/ui/btn_plate_dark.png", Color(0.55, 0.55, 0.58, 0.72), 12.0, 8, 4))

	theme.set_color("font_color", "Button", Color(0.95, 0.96, 0.98, 1.0))
	theme.set_color("font_hover_color", "Button", Color(1.0, 0.96, 0.82, 1.0))
	theme.set_color("font_pressed_color", "Button", Color(0.98, 0.82, 0.40, 1.0))
	theme.set_color("font_disabled_color", "Button", Color(0.54, 0.58, 0.64, 0.72))
	theme.set_color("font_color", "Label", Color(0.94, 0.95, 0.97, 1.0))

	var pb_bg := _make_flat(Color(0.045, 0.055, 0.075, 0.92), Color(0.42, 0.48, 0.58, 0.55), 1, 3, 1)
	var pb_fill := _make_flat(Color(0.86, 0.66, 0.26, 0.96), Color(0.98, 0.84, 0.46, 0.92), 1, 3, 1)
	theme.set_stylebox("background", "ProgressBar", pb_bg)
	theme.set_stylebox("fill", "ProgressBar", pb_fill)

	return theme


static func make_ornate_panel(modulate_col: Color = Color.WHITE) -> StyleBox:
	if ResourceLoader.exists("res://assets/ui/ui_panel_frame.png"):
		var st := StyleBoxTexture.new()
		st.texture = load("res://assets/ui/ui_panel_frame.png")
		st.texture_margin_left = 26
		st.texture_margin_right = 26
		st.texture_margin_top = 26
		st.texture_margin_bottom = 26
		st.content_margin_left = 12
		st.content_margin_right = 12
		st.content_margin_top = 8
		st.content_margin_bottom = 8
		st.modulate_color = modulate_col
		return st
	return _make_flat(Color(0.095, 0.082, 0.068, 0.92), Color(0.64, 0.52, 0.30, 0.80), 1, 4, 9)


static func make_ornate_button(border_col: Color = Color(0.76, 0.64, 0.40, 0.62)) -> StyleBox:
	return _make_flat_pad(Color(0.095, 0.114, 0.150, 0.92), border_col, 1, 6, 8, 4)


static func make_textured_button_style(plate_path: String, tint: Color = Color.WHITE, margin: float = 12.0, pad_h: int = 8, pad_v: int = 5) -> StyleBox:
	if ResourceLoader.exists(plate_path):
		var st := StyleBoxTexture.new()
		st.texture = load(plate_path)
		st.texture_margin_left = margin
		st.texture_margin_right = margin
		st.texture_margin_top = margin
		st.texture_margin_bottom = margin
		st.content_margin_left = pad_h
		st.content_margin_right = pad_h
		st.content_margin_top = pad_v
		st.content_margin_bottom = pad_v
		st.modulate_color = tint
		st.draw_center = true
		return st
	return _make_flat_pad(Color(0.095, 0.114, 0.150, 0.92) * tint, Color(0.76, 0.64, 0.40, 0.72), 1, 6, pad_h, pad_v)


static func style_crafted_button(btn: Button, variant: String = "dark", pad_h: int = 8, pad_v: int = 4) -> void:
	var plate_path: String = "res://assets/ui/btn_plate_%s.png" % variant
	btn.add_theme_stylebox_override("normal", make_textured_button_style(plate_path, Color(1.0, 1.0, 1.0, 1.0), 12.0, pad_h, pad_v))
	btn.add_theme_stylebox_override("hover", make_textured_button_style(plate_path, Color(1.18, 1.15, 1.08, 1.0), 12.0, pad_h, pad_v))
	btn.add_theme_stylebox_override("pressed", make_textured_button_style(plate_path, Color(0.80, 0.78, 0.75, 1.0), 12.0, pad_h, pad_v))
	btn.add_theme_stylebox_override("focus", make_textured_button_style(plate_path, Color(1.10, 1.08, 1.02, 1.0), 12.0, pad_h, pad_v))
	btn.add_theme_stylebox_override("disabled", make_textured_button_style(plate_path, Color(0.55, 0.55, 0.58, 0.72), 12.0, pad_h, pad_v))
	btn.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.84, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.98, 0.82, 0.42, 1.0))


static func make_accent_button_style(accent: Color) -> StyleBox:
	var bg := Color(
		lerpf(0.078, accent.r * 0.42, 0.42),
		lerpf(0.094, accent.g * 0.42, 0.42),
		lerpf(0.124, accent.b * 0.42, 0.42),
		0.94
	)
	var border := Color(accent.r, accent.g, accent.b, 0.88)
	return _make_flat_pad(bg, border, 1, 6, 8, 4)


static func make_sleek_panel(border_color: Color = Color(0.76, 0.64, 0.40, 0.62)) -> StyleBox:
	return _make_flat_pad(Color(0.068, 0.082, 0.108, 0.88), border_color, 1, 6, 10, 6)


static func make_floating_cluster_style(border_color: Color = Color(0.58, 0.48, 0.30, 0.72), radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.068, 0.078, 0.098, 0.92)
	sb.border_color = border_color
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 2
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func make_bottom_dock_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.075, 0.085, 0.105, 0.94)
	sb.border_color = Color(0.60, 0.48, 0.28, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func make_fullbleed_card_style(border_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.98)
	sb.border_color = Color(border_color.r, border_color.g, border_color.b, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(7)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	return sb


static func make_badge_pill_style(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


static func make_pill_style(border_color: Color = Color(0.76, 0.64, 0.40, 0.58)) -> StyleBox:
	return _make_flat_pad(Color(0.068, 0.082, 0.108, 0.88), border_color, 1, 5, 6, 3)


static func make_top_ribbon_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.062, 0.076, 0.102, 0.90)
	sb.border_color = Color(0.76, 0.64, 0.40, 0.65)
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_top = 0
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


static func make_card_panel_style(border_color: Color) -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.075, 0.090, 0.120, 0.94)
	sb.border_color = Color(border_color.r, border_color.g, border_color.b, 0.90)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func make_parchment_pill() -> StyleBox:
	return make_sleek_panel(Color(0.76, 0.64, 0.40, 0.62))


static func _make_flat_pad(bg: Color, border: Color, border_w: int, radius: int, pad_h: int, pad_v: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func _make_flat(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
	return _make_flat_pad(bg, border, border_w, radius, pad, int(pad * 0.65))
