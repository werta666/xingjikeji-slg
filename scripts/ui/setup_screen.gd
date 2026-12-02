extends Control
## 成品级开局配置与文明演化预演页（纯科技 T5 / 纯虫族 T5 / 混血科技虫族双 T3 + 领主特质 + 地图种子）

const UIThemeBuilder = preload("res://scripts/ui/ui_theme_builder.gd")

var _preview_key: String = "tech_swarm"
var _portrait_rect: TextureRect
var _civ_name_lbl: Label
var _civ_ceiling_lbl: Label
var _civ_desc_lbl: Label
var _tech_bars_box: HBoxContainer
var _leader_buttons: Dictionary = {}
var _civ_tab_buttons: Dictionary = {}
var _seed_input: LineEdit
var _fade_overlay: ColorRect

const CIV_PREVIEWS := {
	"pure_tech": {
		"title": "纯种路线：科技族 · 钢铁纪元",
		"ceiling": "科技上限：科技族 T1 ～ T5 最终飞升（可建轨道星炮）",
		"desc": "依赖煤炭与铁矿，极寒大冰期占尽优势。通过清剿失控机甲矿脉与贸易升级，打造高护甲脉冲机甲军团与全自动物流。",
		"art": "res://assets/art/civ_tech.png",
		"accent": Color(0.28, 0.68, 0.96, 1.0),
		"tiers": ["科技 T1", "科技 T2", "科技 T3", "纯种 T4", "终极 T5"]
	},
	"pure_swarm": {
		"title": "纯种路线：虫族 · 吞噬蜂群",
		"ceiling": "科技上限：虫族 T1 ～ T5 最终飞升（可孵化利维坦巨兽）",
		"desc": "扎根生物沼泽，在孢子赤潮期间迎来爆发黄金期。建筑以菌毯自动输送养分，以强酸骨刃撕裂重甲并以低成本异虫海淹没敌城。",
		"art": "res://assets/art/civ_swarm.png",
		"accent": Color(0.72, 0.34, 0.94, 1.0),
		"tiers": ["虫族 T1", "虫族 T2", "虫族 T3", "纯种 T4", "终极 T5"]
	},
	"tech_swarm": {
		"title": "混血衍生：科技虫族（机械蜂群）",
		"ceiling": "科技上限：双族 T1 ～ T3（锁死 T4/T5，跨族武器混装！）",
		"desc": "局内通过「原地异化改造」平衡科技与虫族占比即可触发！用科技 T3 流水线外骨骼与肩载火炮批量武装高速虫群，同时抗住寒潮与孢子赤潮！",
		"art": "res://assets/art/civ_techzerg.png",
		"accent": Color(0.95, 0.68, 0.22, 1.0),
		"tiers": ["双族 T1", "双族 T2", "双族 T3", "T4 锁定", "T5 锁定"]
	}
}


func _ready() -> void:
	theme = UIThemeBuilder.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameState.roll_new_seed()
	_build_ui()
	_select_preview("tech_swarm")
	_select_leader("pioneer_miner")
	_play_fade_in()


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


func _build_ui() -> void:
	# 底层暗色主视觉虚化背景
	var bg := TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/art/bg_title.png"):
		bg.texture = load("res://assets/art/bg_title.png")
	bg.modulate = Color(0.32, 0.36, 0.42, 1.0)
	add_child(bg)

	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.04, 0.055, 0.085, 0.72)
	add_child(veil)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 16)
	margin.add_child(root_vb)

	# 顶部栏
	var top := HBoxContainer.new()
	root_vb.add_child(top)
	var btn_back := Button.new()
	btn_back.name = "BtnBackTitle"
	btn_back.text = "← 返回主菜单"
	btn_back.pressed.connect(func(): _transition_to("res://scenes/ui/title_screen.tscn"))
	top.add_child(btn_back)

	var hdr := Label.new()
	hdr.text = "  开局配置与文明演化路线预演"
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", Color(0.96, 0.80, 0.38, 1.0))
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(hdr)

	var hint := Label.new()
	hint.text = "※ 局内统一从白板人类聚落起步，随建筑与科技占比动态演化"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.90))
	top.add_child(hint)

	# 主体双栏
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	root_vb.add_child(body)

	# 左栏：文明演化路线大预览卡片
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.35
	body.add_child(left_panel)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 12)
	left_panel.add_child(lvb)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	lvb.add_child(tab_row)

	for pair in [["pure_tech", "科技族 (纯种 T5)"], ["pure_swarm", "虫族 (纯种 T5)"], ["tech_swarm", "★ 科技虫族 (混血双 T3)"]]:
		var b := Button.new()
		b.name = "BtnPreview_" + pair[0]
		b.text = pair[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_select_preview.bind(pair[0]))
		tab_row.add_child(b)
		_civ_tab_buttons[pair[0]] = b

	_portrait_rect = TextureRect.new()
	_portrait_rect.custom_minimum_size = Vector2(0, 290)
	_portrait_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	lvb.add_child(_portrait_rect)

	_civ_name_lbl = Label.new()
	_civ_name_lbl.add_theme_font_size_override("font_size", 21)
	lvb.add_child(_civ_name_lbl)

	_civ_ceiling_lbl = Label.new()
	_civ_ceiling_lbl.add_theme_font_size_override("font_size", 14)
	_civ_ceiling_lbl.add_theme_color_override("font_color", Color(0.96, 0.76, 0.28))
	lvb.add_child(_civ_ceiling_lbl)

	_tech_bars_box = HBoxContainer.new()
	_tech_bars_box.add_theme_constant_override("separation", 8)
	lvb.add_child(_tech_bars_box)

	_civ_desc_lbl = Label.new()
	_civ_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_civ_desc_lbl.add_theme_font_size_override("font_size", 14)
	_civ_desc_lbl.add_theme_color_override("font_color", Color(0.82, 0.87, 0.92))
	lvb.add_child(_civ_desc_lbl)

	# 右栏：开拓领主特质 + 地图种子 + 启动降落
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 0.95
	body.add_child(right_panel)

	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 14)
	right_panel.add_child(rvb)

	var sec1 := Label.new()
	sec1.text = "1. 选择开拓领主特质（决定初始资源与首张蓝图）"
	sec1.add_theme_font_size_override("font_size", 16)
	sec1.add_theme_color_override("font_color", Color(0.95, 0.78, 0.34))
	rvb.add_child(sec1)

	var leaders := [
		["pioneer_miner", "矿业先驱 · 铁砧总管", "开局 +45 煤炭、+40 木材，自带「浅层采煤场」1星蓝图（适合科技/科技虫族）。"],
		["bio_scholar", "异星生物学者 · 菌丝博士", "开局 +50 生物质、+40 粮食，自带「初级孵化菌毯」1星蓝图（适合虫族/科技虫族）。"],
		["black_market_envoy", "边陲行商 · 黑市特使", "开局 +90 贸易金币，自带「边陲贸易站」1星蓝图（抽卡与黑市进口最灵活）。"]
	]
	for ld in leaders:
		var lb := Button.new()
		lb.name = "BtnLeader_" + ld[0]
		lb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		lb.text = "%s\n%s" % [ld[1], ld[2]]
		lb.custom_minimum_size = Vector2(0, 68)
		lb.pressed.connect(_select_leader.bind(ld[0]))
		rvb.add_child(lb)
		_leader_buttons[ld[0]] = lb

	var sec2 := Label.new()
	sec2.text = "2. 边陲星球生态参数"
	sec2.add_theme_font_size_override("font_size", 16)
	sec2.add_theme_color_override("font_color", Color(0.95, 0.78, 0.34))
	rvb.add_child(sec2)

	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 10)
	rvb.add_child(seed_row)
	var slbl := Label.new()
	slbl.text = "地图种子："
	seed_row.add_child(slbl)
	_seed_input = LineEdit.new()
	_seed_input.text = str(GameState.map_seed)
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_row.add_child(_seed_input)
	var btn_rand := Button.new()
	btn_rand.text = "随机"
	if ResourceLoader.exists("res://assets/ui/icons/ic_reroll.png"):
		btn_rand.icon = load("res://assets/ui/icons/ic_reroll.png")
		btn_rand.add_theme_constant_override("icon_max_width", 15)
	UIThemeBuilder.style_crafted_button(btn_rand, "gold", 8, 4)
	btn_rand.pressed.connect(func(): _seed_input.text = str(GameState.roll_new_seed()))
	seed_row.add_child(btn_rand)

	var info_lbl := Label.new()
	info_lbl.text = "本局包含：256×256 超大随机种子 2.5D 像素大陆 · 动态河流与地形生态 · 多层野生守矿与掠夺 · 2 座敌方 AI 主城 · 冰汽式生态大事件"
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.add_theme_font_size_override("font_size", 13)
	info_lbl.add_theme_color_override("font_color", Color(0.72, 0.78, 0.86))
	rvb.add_child(info_lbl)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rvb.add_child(sp)

	var btn_deploy := Button.new()
	btn_deploy.name = "BtnLaunchGame"
	btn_deploy.text = "启动迫降舱 · 进入边陲沙盘  ▶"
	btn_deploy.custom_minimum_size = Vector2(0, 56)
	btn_deploy.add_theme_font_size_override("font_size", 18)
	btn_deploy.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.95, 0.66, 0.18, 1.0)))
	btn_deploy.pressed.connect(_on_deploy_pressed)
	rvb.add_child(btn_deploy)


func _select_preview(key: String) -> void:
	_preview_key = key
	var info: Dictionary = CIV_PREVIEWS[key]
	if ResourceLoader.exists(info["art"]):
		_portrait_rect.texture = load(info["art"])
	_civ_name_lbl.text = info["title"]
	_civ_ceiling_lbl.text = info["ceiling"]
	_civ_desc_lbl.text = info["desc"]

	for k in _civ_tab_buttons.keys():
		var b: Button = _civ_tab_buttons[k]
		if k == key:
			b.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(info["accent"]))
		else:
			b.remove_theme_stylebox_override("normal")

	for ch in _tech_bars_box.get_children():
		ch.queue_free()
	var tiers: Array = info["tiers"]
	for i in range(tiers.size()):
		var lbl := Label.new()
		lbl.text = tiers[i]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_locked := String(tiers[i]).contains("锁定")
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", UIThemeBuilder.make_card_panel_style(
			Color(0.28, 0.30, 0.35, 0.6) if is_locked else info["accent"]
		))
		if is_locked:
			lbl.add_theme_color_override("font_color", Color(0.50, 0.54, 0.60))
		p.add_child(lbl)
		_tech_bars_box.add_child(p)


func _select_leader(key: String) -> void:
	GameState.selected_leader = key
	for k in _leader_buttons.keys():
		var b: Button = _leader_buttons[k]
		if k == key:
			b.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.95, 0.72, 0.24, 1.0)))
		else:
			b.remove_theme_stylebox_override("normal")


func _on_deploy_pressed() -> void:
	var s: String = _seed_input.text.strip_edges()
	if s == "":
		GameState.roll_new_seed()
	elif s.is_valid_int():
		var parsed: int = absi(int(s))
		GameState.map_seed = parsed if parsed > 0 else GameState.roll_new_seed()
	else:
		GameState.map_seed = absi(s.hash()) % 9899999 + 100000
	GameState.reset_run(true)
	_transition_to("res://scenes/world/main_game_25d.tscn")
