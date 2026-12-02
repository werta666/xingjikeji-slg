extends Control
## 成品级启动开始页（动态主视觉原画 + 漂浮孢子/雪花粒子 + 标题动效 + 编年史弹窗）

const UIThemeBuilder = preload("res://scripts/ui/ui_theme_builder.gd")

var _bg_rect: TextureRect
var _codex_overlay: Control
var _fade_overlay: ColorRect
var _time_acc: float = 0.0


func _ready() -> void:
	theme = UIThemeBuilder.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_play_fade_in()


func _process(delta: float) -> void:
	_time_acc += delta
	if _bg_rect:
		var s := 1.03 + sin(_time_acc * 0.22) * 0.025
		_bg_rect.scale = Vector2(s, s)


func _build_ui() -> void:
	# 全屏主视觉背景
	_bg_rect = TextureRect.new()
	_bg_rect.name = "BgKeyArt"
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.pivot_offset = Vector2(640, 360)
	if ResourceLoader.exists("res://assets/art/bg_title.png"):
		_bg_rect.texture = load("res://assets/art/bg_title.png")
	add_child(_bg_rect)

	# 左侧深色渐变遮罩（确保左侧标题与按钮超高对比度）
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.035, 0.050, 0.075, 0.52)
	add_child(scrim)

	# 漂浮余烬/孢子氛围粒子
	var particles := CPUParticles2D.new()
	particles.position = Vector2(640, 360)
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = Vector2(660, 380)
	particles.amount = 48
	particles.lifetime = 6.0
	particles.gravity = Vector2(-12, -18)
	particles.initial_velocity_min = 8.0
	particles.initial_velocity_max = 26.0
	particles.scale_amount_min = 2.0
	particles.scale_amount_max = 5.0
	particles.color = Color(0.96, 0.72, 0.28, 0.55)
	add_child(particles)

	# 左侧主菜单容器
	var left_margin := MarginContainer.new()
	left_margin.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left_margin.custom_minimum_size = Vector2(520, 0)
	left_margin.add_theme_constant_override("margin_left", 72)
	left_margin.add_theme_constant_override("margin_top", 84)
	left_margin.add_theme_constant_override("margin_bottom", 48)
	add_child(left_margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	left_margin.add_child(vbox)

	# 顶部小标签
	var badge := Label.new()
	badge.text = "FRONTIER OF EVOLUTION  ·  异星文明演化模拟经营"
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", Color(0.95, 0.73, 0.28, 0.95))
	vbox.add_child(badge)

	# 主标题
	var title := Label.new()
	title.name = "GameTitleLabel"
	title.text = "演化边陲"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.98, 0.97, 0.94, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 4)
	vbox.add_child(title)

	# 副标题简介
	var sub := Label.new()
	sub.text = "白板人类迫降荒地 · 贸易双轨抽卡升级 · 纯种 T5 与混血科技虫族\n清剿守矿野怪 · 跨族武器混装 · 直面冰汽式生态浩劫"
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(0.80, 0.86, 0.92, 0.92))
	vbox.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 26)
	vbox.add_child(spacer)

	# 按钮组
	var btn_box := VBoxContainer.new()
	btn_box.custom_minimum_size = Vector2(300, 0)
	btn_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn_box.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_box)

	var btn_start := _make_menu_btn("BtnStartNew", "开始新纪元  ▶", true)
	btn_start.pressed.connect(_on_start_pressed)
	btn_box.add_child(btn_start)

	var btn_codex := _make_menu_btn("BtnCodex", "演化编年史图鉴", false)
	btn_codex.pressed.connect(_on_codex_pressed)
	btn_box.add_child(btn_codex)

	var btn_quit := _make_menu_btn("BtnQuit", "退出游戏", false)
	btn_quit.pressed.connect(func(): get_tree().quit())
	btn_box.add_child(btn_quit)

	# 底部版本与编年史简报
	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(bottom_spacer)

	var wins: int = int(GameState.chronicle.get("wins", 0))
	var unlocked_cnt: int = (GameState.chronicle.get("unlocked_civs", []) as Array).size()
	var ver := Label.new()
	ver.text = "MVP v1.0 (Godot 4.7)  |  已通关纪元：%d  |  编年史文明徽章：%d / 3" % [wins, unlocked_cnt]
	ver.add_theme_font_size_override("font_size", 12)
	ver.add_theme_color_override("font_color", Color(0.65, 0.72, 0.80, 0.85))
	vbox.add_child(ver)

	# 编年史覆盖层
	_codex_overlay = _build_codex_overlay()
	_codex_overlay.visible = false
	add_child(_codex_overlay)


func _make_menu_btn(node_name: String, label: String, primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = label
	b.custom_minimum_size = Vector2(290, 48)
	b.add_theme_font_size_override("font_size", 17 if primary else 15)
	if primary:
		b.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.95, 0.68, 0.20, 1.0)))
	return b


func _play_fade_in() -> void:
	_fade_overlay = ColorRect.new()
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.color = Color(0.02, 0.025, 0.035, 1.0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_overlay.z_index = 100
	add_child(_fade_overlay)
	var tw: Tween = _fade_overlay.create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 0.0, 0.24).set_ease(Tween.EASE_OUT)


func _transition_to(path: String) -> void:
	if not _fade_overlay:
		get_tree().change_scene_to_file(path)
		return
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw: Tween = _fade_overlay.create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 1.0, 0.22).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): get_tree().change_scene_to_file(path))


func _on_start_pressed() -> void:
	_transition_to("res://scenes/ui/setup_screen.tscn")


func _on_codex_pressed() -> void:
	_codex_overlay.visible = true
	_codex_overlay.modulate.a = 0.0
	var tw: Tween = _codex_overlay.create_tween()
	tw.tween_property(_codex_overlay, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)


func _build_codex_overlay() -> Control:
	var root := ColorRect.new()
	root.name = "CodexOverlay"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.color = Color(0.02, 0.03, 0.05, 0.82)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 500)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var t := Label.new()
	t.text = "文明演化编年史图鉴"
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", Color(0.96, 0.76, 0.30, 1.0))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t)

	var close_btn := Button.new()
	close_btn.name = "BtnCloseCodex"
	close_btn.text = "关闭 ✕"
	close_btn.pressed.connect(func(): root.visible = false)
	hdr.add_child(close_btn)

	var unlocked: Array = GameState.chronicle.get("unlocked_civs", [])
	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 14)
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(cards_row)

	var specs := [
		["pure_tech", "纯种：科技族 · 钢铁纪元", "直通 T5 轨道星炮与脉冲机甲", "res://assets/art/civ_tech.png"],
		["pure_swarm", "纯种：虫族 · 吞噬蜂群", "直通 T5 利维坦母巢与无尽异虫潮", "res://assets/art/civ_swarm.png"],
		["tech_swarm", "混血衍生：科技虫族", "双族 T1～T3 融合 · 外骨骼火炮武装虫群", "res://assets/art/civ_techzerg.png"]
	]
	for sp in specs:
		var cp := PanelContainer.new()
		cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_u := unlocked.has(sp[0])
		cp.add_theme_stylebox_override("panel", UIThemeBuilder.make_card_panel_style(
			Color(0.95, 0.72, 0.24, 1.0) if is_u else Color(0.24, 0.30, 0.38, 0.8)
		))
		cards_row.add_child(cp)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		cp.add_child(cv)

		var tex := TextureRect.new()
		tex.custom_minimum_size = Vector2(0, 180)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		if ResourceLoader.exists(sp[3]):
			tex.texture = load(sp[3])
		if not is_u:
			tex.modulate = Color(0.55, 0.58, 0.65, 0.85)
		cv.add_child(tex)

		var st := Label.new()
		st.text = "★ 已点亮徽章" if is_u else "🔒 尚未以此形态通关"
		st.add_theme_font_size_override("font_size", 12)
		st.add_theme_color_override("font_color", Color(0.96, 0.76, 0.25) if is_u else Color(0.60, 0.66, 0.74))
		cv.add_child(st)

		var nm := Label.new()
		nm.text = sp[1]
		nm.add_theme_font_size_override("font_size", 16)
		cv.add_child(nm)

		var ds := Label.new()
		ds.text = sp[2]
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.add_theme_font_size_override("font_size", 13)
		ds.add_theme_color_override("font_color", Color(0.75, 0.80, 0.86))
		cv.add_child(ds)

	return root
