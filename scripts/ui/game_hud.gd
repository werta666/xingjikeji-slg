extends Control
## 2.5D 像素版成品级 HUD：100% 可见的底部 5 张竖版插画卡牌槽 + 右下角 128x128 交互小地图 + 顶部含水资源浮条

const UIThemeBuilder = preload("res://scripts/ui/ui_theme_builder.gd")

var _world: Node2D
var _icon_cache: Dictionary = {}
var _fade_overlay: ColorRect
var _hud_anim_time: float = 0.0

# Top HUD
var _res_pills: Dictionary = {}
var _pop_lbl: Label
var _morale_lbl: Label
var _civ_title_lbl: Label
var _evo_bar_tech: ProgressBar
var _evo_bar_swarm: ProgressBar
var _time_icon: TextureRect
var _time_lbl: Label
var _crisis_lbl: Label
var _lens_btn: Button

# 4-Step Dynamic Objective Card
var _quest_card: PanelContainer
var _quest_badge: Label
var _quest_dots: Label
var _quest_title: Label
var _quest_hint: Label

# Bottom Shared Deck Stage (Shop Deck <-> Build Blueprint Deck with Poker Shuffle!)
var _deck_stage: Control
var _deck_mode: String = "shop" # "shop" | "build"
var _is_shuffling: bool = false
var _active_build_type: String = ""
var _shop_row: HBoxContainer
var _shop_card_refs: Array[Dictionary] = []
var _build_scroll: ScrollContainer
var _build_row: HBoxContainer
var _prosperity_lbl: Label
var _synergy_lbl: Label
var _btn_reroll: Button
var _btn_deck_toggle: Button
var _army_select_btn: Button
var _orbital_btn: Button
var _weapon_tray: PanelContainer
var _wp_toggle_btn: Button
var _weapon_quick_btns: Dictionary = {}
var _minimap_rect: TextureRect
var _minimap_vp_box: Control
var _cam_uv_rect: Rect2 = Rect2(0.4, 0.4, 0.2, 0.2)
var _speed_btns: Dictionary = {}

# Contextual Selection Float Card
var _ctx_card: PanelContainer
var _ctx_title: Label
var _ctx_sub: Label
var _ctx_btns: HBoxContainer
var _toast_box: VBoxContainer

# Modals
var _trade_modal: Control
var _market_row: HBoxContainer
var _contracts_row: HBoxContainer
var _armory_modal: Control
var _weapon_inv_lbl: Label
var _body_select: OptionButton
var _weapon_select: OptionButton
var _crisis_modal: Control
var _crisis_img: TextureRect
var _crisis_title: Label
var _crisis_desc: Label
var _crisis_choices: VBoxContainer
var _end_modal: Control
var _end_title_lbl: Label
var _end_label: Label
var _pause_modal: Control
var _pause_seed_lbl: Label


func _ready() -> void:
	theme = UIThemeBuilder.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud()
	_connect_signals()
	_refresh_all()
	_play_scene_fade_in()


func _process(delta: float) -> void:
	_hud_anim_time += delta
	if _btn_deck_toggle and is_instance_valid(_btn_deck_toggle):
		var strong: bool = (_deck_mode == "build" or GameState.last_unlocked_building != "")
		var amp: float = 0.13 if strong else 0.07
		var pulse: float = 1.0 + sin(_hud_anim_time * 2.8) * amp
		_btn_deck_toggle.modulate = Color(pulse, pulse * 0.99, pulse * 0.94, 1.0)


func bind_world(world_node: Node2D) -> void:
	_world = world_node
	_world.entity_selected.connect(_on_entity_selected)
	_world.minimap_updated.connect(_on_minimap_updated)
	_world.camera_view_changed.connect(_on_camera_view_changed)
	if _world.has_method("get_standing_army_count"):
		GameState.set_army_count(int(_world.get_standing_army_count()))
	_refresh_army_bar()
	_refresh_quest_card()
	_refresh_pop_morale()
	_refresh_buildings()
	_on_time_of_day_changed(GameState.day_hour, GameState.is_night)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kev: InputEventKey = event as InputEventKey
		if kev.keycode == KEY_SPACE:
			_set_speed(0.0 if GameState.game_speed > 0.0 else 1.0)
		elif kev.keycode == KEY_B:
			var focus_owner: Control = get_viewport().gui_get_focus_owner()
			if not (focus_owner is LineEdit or focus_owner is TextEdit):
				_toggle_deck_mode()


func _connect_signals() -> void:
	GameState.resources_changed.connect(_refresh_resources)
	GameState.shop_changed.connect(_refresh_shop)
	GameState.cards_changed.connect(_refresh_cards)
	GameState.evolution_changed.connect(_refresh_evolution)
	GameState.weapons_changed.connect(_refresh_weapons)
	GameState.army_changed.connect(_on_army_changed)
	GameState.quest_updated.connect(_on_quest_updated)
	GameState.pop_changed.connect(_on_pop_changed)
	GameState.buildings_changed.connect(_refresh_buildings)
	GameState.time_of_day_changed.connect(_on_time_of_day_changed)
	GameState.market_updated.connect(_refresh_trade_modal)
	GameState.crisis_updated.connect(_on_crisis_updated)
	GameState.crisis_popup_requested.connect(_show_crisis_modal)
	GameState.log_added.connect(_on_log_added)
	GameState.game_ended.connect(_on_game_ended)


func _refresh_all() -> void:
	_refresh_resources()
	_refresh_shop()
	_refresh_cards()
	_refresh_build_bar()
	_refresh_evolution()
	_refresh_weapons()
	_refresh_army_bar()
	_refresh_quest_card()
	_refresh_pop_morale()
	_refresh_buildings()
	_on_time_of_day_changed(GameState.day_hour, GameState.is_night)


func _get_icon_tex(icon_name: String) -> Texture2D:
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name]
	var path: String = "res://assets/ui/icons/ic_%s.png" % icon_name
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path)
		_icon_cache[icon_name] = tex
		return tex
	return null


func _make_icon_label(icon_name: String, initial_text: String, text_col: Color, icon_sz: int = 16) -> Dictionary:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(icon_sz, icon_sz)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture = _get_icon_tex(icon_name)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tr)
	var l := Label.new()
	l.text = initial_text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", text_col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)
	return {"box": hb, "label": l, "icon": tr}


func _apply_btn_icon(btn: Button, icon_name: String, icon_sz: int = 15) -> void:
	var tex: Texture2D = _get_icon_tex(icon_name)
	if tex:
		btn.icon = tex
		btn.add_theme_constant_override("icon_max_width", icon_sz)


func _attach_tactile_bounce(btn: Button) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(1.03, 1.03), 0.08).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.10).set_ease(Tween.EASE_OUT)
	)
	btn.button_down.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(0.96, 0.96), 0.05).set_ease(Tween.EASE_OUT)
	)
	btn.button_up.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(1.03, 1.03), 0.08).set_ease(Tween.EASE_OUT)
	)


func _open_modal_animated(modal: Control) -> void:
	if not modal:
		return
	modal.visible = true
	modal.modulate.a = 0.0
	var tw: Tween = modal.create_tween().set_parallel(true)
	tw.tween_property(modal, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if modal.has_meta("panel"):
		var panel: Control = modal.get_meta("panel")
		if is_instance_valid(panel):
			panel.pivot_offset = panel.custom_minimum_size * 0.5
			panel.scale = Vector2(0.94, 0.94)
			tw.tween_property(panel, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _play_scene_fade_in() -> void:
	_fade_overlay = ColorRect.new()
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.color = Color(0.02, 0.025, 0.035, 1.0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_overlay.z_index = 100
	add_child(_fade_overlay)
	var tw: Tween = _fade_overlay.create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 0.0, 0.24).set_ease(Tween.EASE_OUT)


func _transition_to_scene(path: String) -> void:
	if not _fade_overlay:
		get_tree().change_scene_to_file(path)
		return
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw: Tween = _fade_overlay.create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 1.0, 0.22).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): get_tree().change_scene_to_file(path))


func _build_hud() -> void:
	# ========== 0. 2026 电影级四角暗角滤镜（child index 0，不拦截鼠标） ==========
	var vig := ColorRect.new()
	vig.name = "ScreenVignette"
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/shaders/vignette.gdshader"):
		var vmat := ShaderMaterial.new()
		vmat.shader = load("res://assets/shaders/vignette.gdshader")
		vig.material = vmat
	else:
		vig.color = Color(0.0, 0.0, 0.0, 0.0)
	add_child(vig)

	# ========== 1. 顶部 3 组悬浮雕塑感 HUD 集群（8px 顶边距，集群间保留透气地图视野！） ==========
	# 1A. 左上资源账本集群
	var top_left_cluster := PanelContainer.new()
	top_left_cluster.name = "TopResourceLedger"
	top_left_cluster.anchor_left = 0.0
	top_left_cluster.anchor_top = 0.0
	top_left_cluster.offset_left = 10
	top_left_cluster.offset_top = 8
	top_left_cluster.custom_minimum_size = Vector2(0, 36)
	top_left_cluster.add_theme_stylebox_override("panel", UIThemeBuilder.make_floating_cluster_style())
	add_child(top_left_cluster)

	var res_hb := HBoxContainer.new()
	res_hb.add_theme_constant_override("separation", 9)
	top_left_cluster.add_child(res_hb)

	var pill_defs := [
		["gold", "金", Color(0.98, 0.80, 0.28)],
		["water", "水", Color(0.32, 0.86, 0.98)],
		["wood", "木", Color(0.80, 0.60, 0.38)],
		["food", "粮", Color(0.48, 0.88, 0.48)],
		["coal", "煤", Color(0.66, 0.80, 0.96)],
		["biomass", "生物", Color(0.82, 0.50, 0.98)],
	]
	for pd in pill_defs:
		var item: Dictionary = _make_icon_label(str(pd[0]), "0", pd[2] as Color, 16)
		res_hb.add_child(item["box"])
		_res_pills[pd[0]] = item["label"]

	var div1 := Label.new()
	div1.text = "|"
	div1.add_theme_color_override("font_color", Color(0.58, 0.48, 0.30, 0.55))
	res_hb.add_child(div1)

	var pop_item: Dictionary = _make_icon_label("pop", "闲2 (6/8)", Color(0.94, 0.90, 0.78), 16)
	var pop_box: HBoxContainer = pop_item["box"]
	pop_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_pop_lbl = pop_item["label"]
	res_hb.add_child(pop_box)

	var morale_item: Dictionary = _make_icon_label("morale", "88%", Color(0.46, 0.92, 0.58), 16)
	var morale_box: HBoxContainer = morale_item["box"]
	morale_box.tooltip_text = "聚落民心（≥80% 效率 115%，<40% 效率 55%，归零即崩盘）"
	_morale_lbl = morale_item["label"]
	res_hb.add_child(morale_box)

	# 1B. 顶部居中文明演化徽章集群
	var top_center_cluster := PanelContainer.new()
	top_center_cluster.name = "TopCivCrest"
	top_center_cluster.anchor_left = 0.5
	top_center_cluster.anchor_right = 0.5
	top_center_cluster.anchor_top = 0.0
	top_center_cluster.offset_left = -132
	top_center_cluster.offset_right = 132
	top_center_cluster.offset_top = 8
	top_center_cluster.custom_minimum_size = Vector2(264, 36)
	top_center_cluster.add_theme_stylebox_override("panel", UIThemeBuilder.make_floating_cluster_style(Color(0.76, 0.62, 0.34, 0.80), 8))
	add_child(top_center_cluster)

	var evo_box := VBoxContainer.new()
	evo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	evo_box.add_theme_constant_override("separation", 3)
	top_center_cluster.add_child(evo_box)
	_civ_title_lbl = Label.new()
	_civ_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_civ_title_lbl.clip_text = true
	_civ_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_civ_title_lbl.add_theme_font_size_override("font_size", 11)
	_civ_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42))
	evo_box.add_child(_civ_title_lbl)
	var bars := HBoxContainer.new()
	bars.alignment = BoxContainer.ALIGNMENT_CENTER
	bars.add_theme_constant_override("separation", 5)
	evo_box.add_child(bars)
	_evo_bar_tech = ProgressBar.new()
	_evo_bar_tech.custom_minimum_size = Vector2(78, 5)
	_evo_bar_tech.show_percentage = false
	bars.add_child(_evo_bar_tech)
	_evo_bar_swarm = ProgressBar.new()
	_evo_bar_swarm.custom_minimum_size = Vector2(78, 5)
	_evo_bar_swarm.show_percentage = false
	bars.add_child(_evo_bar_swarm)

	# 1C. 右上昼夜、危机与变速集群（100% 专属金属图标，零 OS Emoji！）
	var top_right_cluster := PanelContainer.new()
	top_right_cluster.name = "TopClockCrisisCluster"
	top_right_cluster.anchor_left = 1.0
	top_right_cluster.anchor_right = 1.0
	top_right_cluster.anchor_top = 0.0
	top_right_cluster.offset_right = -10
	top_right_cluster.offset_top = 8
	top_right_cluster.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_right_cluster.custom_minimum_size = Vector2(0, 36)
	top_right_cluster.add_theme_stylebox_override("panel", UIThemeBuilder.make_floating_cluster_style())
	add_child(top_right_cluster)

	var tr_hb := HBoxContainer.new()
	tr_hb.add_theme_constant_override("separation", 7)
	top_right_cluster.add_child(tr_hb)

	var time_item: Dictionary = _make_icon_label("sun", "08:00", Color(0.98, 0.84, 0.36), 15)
	var time_box: HBoxContainer = time_item["box"]
	time_box.tooltip_text = "边陲昼夜节律（夜间 20:30–05:30 人类/科技居民会回屋休眠恢复体力）"
	_time_icon = time_item["icon"]
	_time_lbl = time_item["label"]
	tr_hb.add_child(time_box)

	var crisis_item: Dictionary = _make_icon_label("crisis", "孢子潮 50s", Color(1.0, 0.62, 0.56), 15)
	_crisis_lbl = crisis_item["label"]
	tr_hb.add_child(crisis_item["box"])

	_lens_btn = Button.new()
	_lens_btn.text = "矿脉"
	_apply_btn_icon(_lens_btn, "lens", 14)
	_lens_btn.tooltip_text = "切换大地图资源脉与据点悬浮标记"
	_lens_btn.custom_minimum_size = Vector2(58, 26)
	_lens_btn.add_theme_font_size_override("font_size", 11)
	UIThemeBuilder.style_crafted_button(_lens_btn, "dark", 6, 2)
	_lens_btn.pressed.connect(func():
		if _world and _world.has_method("toggle_resource_lens"):
			var on: bool = bool(_world.toggle_resource_lens())
			UIThemeBuilder.style_crafted_button(_lens_btn, "gold" if on else "dark", 6, 2)
	)
	tr_hb.add_child(_lens_btn)

	var spd_box := HBoxContainer.new()
	spd_box.add_theme_constant_override("separation", 3)
	tr_hb.add_child(spd_box)
	for sp in [[0.0, "pause", "暂停 (空格)"], [1.0, "play", "1x 正常速度"], [2.0, "fast", "2x 加速"]]:
		var sb := Button.new()
		sb.text = ""
		_apply_btn_icon(sb, str(sp[1]), 14)
		sb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sb.tooltip_text = str(sp[2])
		sb.custom_minimum_size = Vector2(28, 26)
		UIThemeBuilder.style_crafted_button(sb, "dark", 3, 2)
		sb.pressed.connect(_set_speed.bind(float(sp[0])))
		spd_box.add_child(sb)
		_speed_btns[float(sp[0])] = sb
	_set_speed(1.0)

	var btn_menu := Button.new()
	btn_menu.text = ""
	_apply_btn_icon(btn_menu, "menu", 14)
	btn_menu.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn_menu.tooltip_text = "系统菜单 / 地图种子 #%d" % GameState.map_seed
	btn_menu.custom_minimum_size = Vector2(28, 26)
	UIThemeBuilder.style_crafted_button(btn_menu, "dark", 3, 2)
	btn_menu.pressed.connect(func():
		if _pause_seed_lbl:
			_pause_seed_lbl.text = "当前大陆随机种子：#%d（256×256 超大沙盘）" % GameState.map_seed
		_open_modal_animated(_pause_modal)
	)
	tr_hb.add_child(btn_menu)

	# ========== 2. 左上角自动换行目标追踪卡（320px 宽，绝不截断中文！） + 顶部居中淡出提示 ==========
	_quest_card = PanelContainer.new()
	_quest_card.name = "DynamicObjectiveCard"
	_quest_card.anchor_left = 0.0
	_quest_card.anchor_top = 0.0
	_quest_card.offset_left = 10
	_quest_card.offset_top = 52
	_quest_card.offset_right = 330
	_quest_card.offset_bottom = 52
	_quest_card.custom_minimum_size = Vector2(320, 0)
	_quest_card.add_theme_stylebox_override("panel", UIThemeBuilder.make_floating_cluster_style(Color(0.86, 0.68, 0.30, 0.78), 7))
	add_child(_quest_card)

	var qvb := VBoxContainer.new()
	qvb.add_theme_constant_override("separation", 3)
	_quest_card.add_child(qvb)

	var qhdr := HBoxContainer.new()
	qhdr.add_theme_constant_override("separation", 5)
	qvb.add_child(qhdr)

	var q_crown := TextureRect.new()
	q_crown.custom_minimum_size = Vector2(14, 14)
	q_crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	q_crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	q_crown.texture = _get_icon_tex("crown")
	qhdr.add_child(q_crown)

	_quest_badge = Label.new()
	_quest_badge.add_theme_font_size_override("font_size", 11)
	_quest_badge.add_theme_color_override("font_color", Color(0.98, 0.82, 0.34))
	qhdr.add_child(_quest_badge)

	_quest_dots = Label.new()
	_quest_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_quest_dots.add_theme_font_size_override("font_size", 10)
	_quest_dots.add_theme_color_override("font_color", Color(0.96, 0.82, 0.40))
	qhdr.add_child(_quest_dots)

	_quest_title = Label.new()
	_quest_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_title.add_theme_font_size_override("font_size", 12)
	_quest_title.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88))
	qvb.add_child(_quest_title)

	_quest_hint = Label.new()
	_quest_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_hint.add_theme_font_size_override("font_size", 11)
	_quest_hint.add_theme_color_override("font_color", Color(0.76, 0.82, 0.88))
	qvb.add_child(_quest_hint)

	_toast_box = VBoxContainer.new()
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_right = 0.5
	_toast_box.anchor_top = 0.0
	_toast_box.offset_left = -230
	_toast_box.offset_right = 230
	_toast_box.offset_top = 52
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_theme_constant_override("separation", 4)
	add_child(_toast_box)

	# ========== 3. 右上角上下文选中浮窗 ==========
	_ctx_card = PanelContainer.new()
	_ctx_card.anchor_left = 1.0
	_ctx_card.anchor_right = 1.0
	_ctx_card.anchor_top = 0.0
	_ctx_card.offset_left = -316
	_ctx_card.offset_right = -14
	_ctx_card.offset_top = 66
	_ctx_card.offset_bottom = 178
	_ctx_card.visible = false
	add_child(_ctx_card)

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 5)
	_ctx_card.add_child(cvb)
	_ctx_title = Label.new()
	_ctx_title.add_theme_font_size_override("font_size", 14)
	_ctx_title.add_theme_color_override("font_color", Color(0.96, 0.80, 0.34))
	cvb.add_child(_ctx_title)
	_ctx_sub = Label.new()
	_ctx_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ctx_sub.add_theme_font_size_override("font_size", 12)
	_ctx_sub.add_theme_color_override("font_color", Color(0.80, 0.86, 0.92))
	cvb.add_child(_ctx_sub)
	_ctx_btns = HBoxContainer.new()
	_ctx_btns.add_theme_constant_override("separation", 8)
	cvb.add_child(_ctx_btns)

	# ========== 4. 可折叠武器快切悬浮托盘（位于左下指令区上方，地图上方 100% 畅通无阻！） ==========
	_weapon_tray = PanelContainer.new()
	_weapon_tray.name = "WeaponMiniTray"
	_weapon_tray.anchor_left = 0.0
	_weapon_tray.anchor_top = 1.0
	_weapon_tray.anchor_bottom = 1.0
	_weapon_tray.offset_left = 10
	_weapon_tray.offset_right = 236
	_weapon_tray.offset_top = -216
	_weapon_tray.offset_bottom = -174
	_weapon_tray.add_theme_stylebox_override("panel", UIThemeBuilder.make_floating_cluster_style(Color(0.76, 0.62, 0.34, 0.85), 7))
	_weapon_tray.visible = false
	add_child(_weapon_tray)

	var wp_row := HBoxContainer.new()
	wp_row.add_theme_constant_override("separation", 4)
	_weapon_tray.add_child(wp_row)

	var quick_wp_defs: Array = [
		["basic_spear", "长矛"],
		["steam_rifle", "步枪"],
		["acid_blade", "酸刃"],
		["exo_cannon", "火炮"],
	]
	for wdef in quick_wp_defs:
		var wid: String = str(wdef[0])
		var wlabel: String = str(wdef[1])
		var wb := Button.new()
		wb.text = wlabel
		wb.custom_minimum_size = Vector2(48, 26)
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wb.add_theme_font_size_override("font_size", 10)
		wb.pressed.connect(_on_quick_weapon_pressed.bind(wid))
		wp_row.add_child(wb)
		_weapon_quick_btns[wid] = wb

	# ========== 5. 底部古铜曜石融合牌桌（支持卡池 ↔ 建筑蓝图 原地扑克洗牌切换！） ==========
	var bottom_bar := PanelContainer.new()
	bottom_bar.name = "BottomCardDock"
	bottom_bar.anchor_left = 0.0
	bottom_bar.anchor_right = 1.0
	bottom_bar.anchor_top = 1.0
	bottom_bar.anchor_bottom = 1.0
	bottom_bar.offset_left = 10
	bottom_bar.offset_right = -10
	bottom_bar.offset_top = -168
	bottom_bar.offset_bottom = -6
	bottom_bar.add_theme_stylebox_override("panel", UIThemeBuilder.make_bottom_dock_style())
	add_child(bottom_bar)

	var dock_hb := HBoxContainer.new()
	dock_hb.add_theme_constant_override("separation", 10)
	bottom_bar.add_child(dock_hb)

	# 左翼（204px）：舒展 3 层指令区（繁荣+武装开关 / 刷新15 + 建造↔卡池 / 军团+贸易+工坊）
	var left_tools := VBoxContainer.new()
	left_tools.alignment = BoxContainer.ALIGNMENT_CENTER
	left_tools.custom_minimum_size = Vector2(204, 0)
	left_tools.add_theme_constant_override("separation", 7)
	dock_hb.add_child(left_tools)

	var lv_row := HBoxContainer.new()
	lv_row.add_theme_constant_override("separation", 4)
	left_tools.add_child(lv_row)

	var crown_item: Dictionary = _make_icon_label("crown", "繁荣 Lv.1", Color(0.98, 0.84, 0.38), 14)
	_prosperity_lbl = crown_item["label"]
	_prosperity_lbl.add_theme_font_size_override("font_size", 11)
	lv_row.add_child(crown_item["box"])

	_synergy_lbl = Label.new()
	_synergy_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_synergy_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_synergy_lbl.add_theme_font_size_override("font_size", 10)
	_synergy_lbl.add_theme_color_override("font_color", Color(0.80, 0.86, 0.92))
	lv_row.add_child(_synergy_lbl)

	_wp_toggle_btn = Button.new()
	_wp_toggle_btn.text = "长矛 ▾"
	_wp_toggle_btn.tooltip_text = "展开/收起常备军团一键换装托盘"
	_wp_toggle_btn.custom_minimum_size = Vector2(60, 24)
	_wp_toggle_btn.add_theme_font_size_override("font_size", 10)
	UIThemeBuilder.style_crafted_button(_wp_toggle_btn, "dark", 6, 2)
	_attach_tactile_bounce(_wp_toggle_btn)
	_wp_toggle_btn.pressed.connect(func(): _weapon_tray.visible = not _weapon_tray.visible)
	lv_row.add_child(_wp_toggle_btn)

	# Row 2: 精锻双钮 — 左侧「刷新 15」(古铜金) + 右侧「建造(N) ⇄ / 回卡池 ⇄」(翡翠金流光切换牌!)
	var deck_row := HBoxContainer.new()
	deck_row.add_theme_constant_override("separation", 6)
	left_tools.add_child(deck_row)

	_btn_reroll = Button.new()
	_btn_reroll.text = "刷新 15"
	_apply_btn_icon(_btn_reroll, "reroll", 15)
	_btn_reroll.tooltip_text = "花费 15 金币重新发牌刷新卡池"
	_btn_reroll.custom_minimum_size = Vector2(92, 36)
	_btn_reroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_reroll.add_theme_font_size_override("font_size", 12)
	UIThemeBuilder.style_crafted_button(_btn_reroll, "gold", 6, 4)
	_attach_tactile_bounce(_btn_reroll)
	_btn_reroll.pressed.connect(_on_reroll_pressed)
	deck_row.add_child(_btn_reroll)

	_btn_deck_toggle = Button.new()
	_btn_deck_toggle.text = "建造(3) ⇄"
	_apply_btn_icon(_btn_deck_toggle, "build", 15)
	_btn_deck_toggle.tooltip_text = "点击或按 [B] 切换为建造蓝图牌组"
	_btn_deck_toggle.custom_minimum_size = Vector2(106, 36)
	_btn_deck_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_deck_toggle.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_btn_deck_toggle.add_theme_font_size_override("font_size", 12)
	UIThemeBuilder.style_crafted_button(_btn_deck_toggle, "switch", 6, 4)
	_attach_tactile_bounce(_btn_deck_toggle)
	_btn_deck_toggle.pressed.connect(_toggle_deck_mode)

	# 对角香槟金流光扫光层 (ui_shimmer.gdshader)
	if ResourceLoader.exists("res://assets/shaders/ui_shimmer.gdshader"):
		var shimmer := ColorRect.new()
		shimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shimmer.color = Color(1.0, 1.0, 1.0, 1.0)
		shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var smat := ShaderMaterial.new()
		smat.shader = load("res://assets/shaders/ui_shimmer.gdshader")
		shimmer.material = smat
		_btn_deck_toggle.add_child(shimmer)

	# 右上角微型 [B] 快捷键徽标
	var b_key_lbl := Label.new()
	b_key_lbl.text = "[B]"
	b_key_lbl.anchor_left = 1.0
	b_key_lbl.anchor_right = 1.0
	b_key_lbl.anchor_top = 0.0
	b_key_lbl.offset_left = -22
	b_key_lbl.offset_right = -3
	b_key_lbl.offset_top = 1
	b_key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b_key_lbl.add_theme_font_size_override("font_size", 9)
	b_key_lbl.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56, 0.90))
	b_key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_deck_toggle.add_child(b_key_lbl)
	deck_row.add_child(_btn_deck_toggle)

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 5)
	left_tools.add_child(util_row)

	_army_select_btn = Button.new()
	_army_select_btn.text = "军团(0)"
	_apply_btn_icon(_army_select_btn, "army", 14)
	_army_select_btn.tooltip_text = "全选全部常备军团，右键点击地图野怪或敌方主城出击！"
	_army_select_btn.custom_minimum_size = Vector2(74, 34)
	_army_select_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_army_select_btn.add_theme_font_size_override("font_size", 11)
	UIThemeBuilder.style_crafted_button(_army_select_btn, "crimson", 6, 4)
	_attach_tactile_bounce(_army_select_btn)
	_army_select_btn.pressed.connect(func():
		if _world and _world.has_method("select_all_units"):
			_world.select_all_units()
	)
	util_row.add_child(_army_select_btn)

	var btn_trade := Button.new()
	btn_trade.text = "贸易"
	_apply_btn_icon(btn_trade, "trade", 14)
	btn_trade.custom_minimum_size = Vector2(58, 34)
	btn_trade.add_theme_font_size_override("font_size", 11)
	UIThemeBuilder.style_crafted_button(btn_trade, "sapphire", 6, 4)
	_attach_tactile_bounce(btn_trade)
	btn_trade.pressed.connect(func():
		_open_modal_animated(_trade_modal)
		_refresh_trade_modal()
	)
	util_row.add_child(btn_trade)

	var btn_armory := Button.new()
	btn_armory.text = "工坊"
	_apply_btn_icon(btn_armory, "armory", 14)
	btn_armory.custom_minimum_size = Vector2(58, 34)
	btn_armory.add_theme_font_size_override("font_size", 11)
	UIThemeBuilder.style_crafted_button(btn_armory, "amber", 6, 4)
	_attach_tactile_bounce(btn_armory)
	btn_armory.pressed.connect(func(): _open_modal_animated(_armory_modal))
	util_row.add_child(btn_armory)

	# 纯科技 T5 轨道星炮主动技能（建成后自动浮现！）
	_orbital_btn = Button.new()
	_orbital_btn.text = "轨道轰炸 (180伤)"
	_apply_btn_icon(_orbital_btn, "crisis", 14)
	_orbital_btn.tooltip_text = "轨道星炮 (T5) 主动技：对选中目标或最近敌方主城发动轨道激光轰炸（45秒冷却）"
	_orbital_btn.custom_minimum_size = Vector2(202, 26)
	_orbital_btn.add_theme_font_size_override("font_size", 11)
	UIThemeBuilder.style_crafted_button(_orbital_btn, "gold", 6, 3)
	_attach_tactile_bounce(_orbital_btn)
	_orbital_btn.visible = false
	_orbital_btn.pressed.connect(func():
		if _world and _world.has_method("trigger_orbital_strike"):
			_world.trigger_orbital_strike()
	)
	left_tools.add_child(_orbital_btn)

	# 中央共享牌桌舞台（Shop Deck ↔ Build Deck 原地扑克洗牌切换，不裁切跳起动效！）
	_deck_stage = Control.new()
	_deck_stage.name = "SharedDeckStage"
	_deck_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deck_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_deck_stage.clip_contents = false
	dock_hb.add_child(_deck_stage)

	_shop_row = HBoxContainer.new()
	_shop_row.name = "ShopDeckRow"
	_shop_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shop_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_shop_row.add_theme_constant_override("separation", 8)
	_deck_stage.add_child(_shop_row)

	_build_scroll = ScrollContainer.new()
	_build_scroll.name = "BuildDeckScroll"
	_build_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_build_scroll.visible = false
	_deck_stage.add_child(_build_scroll)

	_build_row = HBoxContainer.new()
	_build_row.name = "BuildDeckRow"
	_build_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_build_row.add_theme_constant_override("separation", 8)
	_build_scroll.add_child(_build_row)

	# 右侧 128x128 实时交互战略小地图（古铜指南针相框）
	var mm_wrap := Control.new()
	mm_wrap.custom_minimum_size = Vector2(150, 150)
	dock_hb.add_child(mm_wrap)

	_minimap_rect = TextureRect.new()
	_minimap_rect.name = "MinimapRect"
	_minimap_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_minimap_rect.offset_left = 10
	_minimap_rect.offset_right = -10
	_minimap_rect.offset_top = 10
	_minimap_rect.offset_bottom = -10
	_minimap_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_minimap_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_minimap_rect.gui_input.connect(_on_minimap_input)
	_minimap_rect.tooltip_text = "256×256 战略小地图：点击任意位置跳转视角 · 种子 #%d" % GameState.map_seed
	mm_wrap.add_child(_minimap_rect)

	_minimap_vp_box = Control.new()
	_minimap_vp_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_minimap_vp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_vp_box.draw.connect(_draw_minimap_vp)
	_minimap_rect.add_child(_minimap_vp_box)

	if ResourceLoader.exists("res://assets/ui/ui_minimap_frame.png"):
		var mm_overlay := TextureRect.new()
		mm_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mm_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mm_overlay.stretch_mode = TextureRect.STRETCH_SCALE
		mm_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mm_overlay.texture = load("res://assets/ui/ui_minimap_frame.png")
		mm_wrap.add_child(mm_overlay)

	_build_trade_modal()
	_build_armory_modal()
	_build_crisis_modal()
	_build_pause_modal()
	_build_end_modal()


func _on_minimap_updated(tex: ImageTexture) -> void:
	_minimap_rect.texture = tex


func _on_camera_view_changed(uv_rect: Rect2) -> void:
	_cam_uv_rect = uv_rect
	if _minimap_vp_box:
		_minimap_vp_box.queue_redraw()


func _draw_minimap_vp() -> void:
	var sz := _minimap_vp_box.size
	var r := Rect2(_cam_uv_rect.position * sz, _cam_uv_rect.size * sz)
	_minimap_vp_box.draw_rect(r, Color(1.0, 0.94, 0.72, 0.85), false, 1.5)


func _set_speed(val: float) -> void:
	GameState.game_speed = val
	for k in _speed_btns.keys():
		var b: Button = _speed_btns[k]
		if is_equal_approx(float(k), val):
			UIThemeBuilder.style_crafted_button(b, "gold", 3, 2)
		else:
			UIThemeBuilder.style_crafted_button(b, "dark", 3, 2)


func _on_minimap_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _world:
			var sz := _minimap_rect.size
			if sz.x > 0.0 and sz.y > 0.0:
				_world.jump_camera_to_normalized(mb.position / sz)


func _toggle_deck_mode() -> void:
	var target: String = "build" if _deck_mode == "shop" else "shop"
	_play_poker_shuffle_swap(target)


func _on_reroll_pressed() -> void:
	if _is_shuffling:
		return
	if not GameState.reroll_shop(false):
		return
	if _deck_mode != "shop":
		_play_poker_shuffle_swap("shop")
	else:
		_is_shuffling = true
		await get_tree().process_frame
		await _play_poker_deal_in(_shop_row)
		_is_shuffling = false


func _on_build_btn_pressed(btype: String) -> void:
	_active_build_type = btype
	if GameState.last_unlocked_building == btype:
		GameState.last_unlocked_building = ""
	if _world and _world.has_method("start_build_mode"):
		_world.start_build_mode(btype)
	_refresh_build_bar()


func _refresh_deck_toggle_btn() -> void:
	if not _btn_deck_toggle:
		return
	var unlocked_cnt: int = _count_unlocked_buildings()
	if _deck_mode == "shop":
		_btn_deck_toggle.text = "建造(%d) ⇄" % unlocked_cnt
		_apply_btn_icon(_btn_deck_toggle, "build", 15)
		_btn_deck_toggle.tooltip_text = "点击或按 [B] 切换为建造蓝图牌组"
		UIThemeBuilder.style_crafted_button(_btn_deck_toggle, "switch", 6, 4)
	else:
		_btn_deck_toggle.text = "回卡池 ⇄"
		_apply_btn_icon(_btn_deck_toggle, "cards", 15)
		_btn_deck_toggle.tooltip_text = "点击或按 [B] 切回商店卡池"
		UIThemeBuilder.style_crafted_button(_btn_deck_toggle, "gold", 6, 4)


func _count_unlocked_buildings() -> int:
	var all_types: Array[String] = [
		"house", "well_tower", "watchtower", "trade_depot", "steam_pump",
		"coal_mine", "bio_hatchery", "tech_armory", "swarm_armory",
		"exo_foundry", "brood_hive", "mech_foundry", "orbital_cannon", "leviathan_spire"
	]
	var cnt: int = 0
	for bt in all_types:
		if GameState.is_building_unlocked(bt):
			cnt += 1
	return cnt


func _get_deck_slot_pairs(container: HBoxContainer) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not container:
		return out
	for ch in container.get_children():
		if ch is Control and ch.has_meta("card_visual"):
			var vis: Control = ch.get_meta("card_visual")
			if is_instance_valid(vis):
				out.append({"slot": ch as Control, "card": vis})
	return out


func _play_poker_shuffle_swap(target_mode: String) -> void:
	if _is_shuffling or target_mode == _deck_mode:
		return
	_is_shuffling = true

	var outgoing_row: HBoxContainer = _shop_row if _deck_mode == "shop" else _build_row
	var outgoing_pairs: Array[Dictionary] = _get_deck_slot_pairs(outgoing_row)
	var center_x: float = _deck_stage.size.x * 0.5

	# Phase 1: Gather & Riffle Collapse (0.14s)
	AudioManager.play("click", 0.12)
	if not outgoing_pairs.is_empty():
		var tw_out: Tween = create_tween().set_parallel(true)
		for i in range(outgoing_pairs.size()):
			var slot: Control = outgoing_pairs[i]["slot"]
			var card: Control = outgoing_pairs[i]["card"]
			card.pivot_offset = card.size * 0.5
			var dx: float = center_x - (slot.position.x + slot.size.x * 0.5)
			var tilt: float = deg_to_rad(-9.0 if i % 2 == 0 else 9.0)
			tw_out.tween_property(card, "position", Vector2(dx * 0.65, -8.0), 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw_out.tween_property(card, "rotation", tilt, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw_out.tween_property(card, "scale", Vector2(0.06, 0.92), 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw_out.tween_property(card, "modulate:a", 0.30, 0.14)
		await get_tree().create_timer(0.145).timeout

	# Phase 2: Midpoint Deck Swap
	_deck_mode = target_mode
	_shop_row.visible = (_deck_mode == "shop")
	_build_scroll.visible = (_deck_mode == "build")
	if _deck_mode == "shop":
		_refresh_shop()
	else:
		_refresh_build_bar()
	_refresh_deck_toggle_btn()

	# Wait 1 frame so HBoxContainer finalizes incoming slot positions
	await get_tree().process_frame

	# Phase 3: Staggered Poker Fan-Deal & Flip Open
	var incoming_row: HBoxContainer = _shop_row if _deck_mode == "shop" else _build_row
	await _play_poker_deal_in(incoming_row)
	_is_shuffling = false


func _play_poker_deal_in(row: HBoxContainer) -> void:
	var pairs: Array[Dictionary] = _get_deck_slot_pairs(row)
	if pairs.is_empty():
		return
	var center_x: float = _deck_stage.size.x * 0.5
	var max_wait: float = 0.24
	for i in range(pairs.size()):
		var slot: Control = pairs[i]["slot"]
		var card: Control = pairs[i]["card"]
		card.pivot_offset = card.size * 0.5
		var dx: float = center_x - (slot.position.x + slot.size.x * 0.5)
		var start_tilt: float = deg_to_rad(-11.0 + float(i) * 3.8)
		card.position = Vector2(dx * 0.65, -14.0)
		card.scale = Vector2(0.06, 0.90)
		card.rotation = start_tilt
		card.modulate.a = 0.0

		var delay: float = float(i) * 0.035
		max_wait = delay + 0.24
		var tw: Tween = card.create_tween().set_parallel(true)
		if i < 3:
			tw.tween_callback(func(): AudioManager.play("click", 0.16)).set_delay(delay)
		tw.tween_property(card, "position", Vector2.ZERO, 0.22).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "scale", Vector2.ONE, 0.22).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "rotation", 0.0, 0.22).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "modulate:a", 1.0, 0.16).set_delay(delay).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(max_wait).timeout


func _refresh_shop() -> void:
	for ch in _shop_row.get_children():
		ch.queue_free()
	_shop_card_refs.clear()
	var scrim_tex: Texture2D = load("res://assets/ui/card_scrim.png") if ResourceLoader.exists("res://assets/ui/card_scrim.png") else null

	for i in range(GameState.shop_offers.size()):
		var cid: String = GameState.shop_offers[i]
		var slot_wrap := Control.new()
		slot_wrap.custom_minimum_size = Vector2(146, 142)
		slot_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var card_panel := PanelContainer.new()
		card_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slot_wrap.add_child(card_panel)
		slot_wrap.set_meta("card_visual", card_panel)

		if cid == "":
			card_panel.add_theme_stylebox_override("panel", UIThemeBuilder.make_fullbleed_card_style(Color(0.32, 0.36, 0.42, 0.45)))
			card_panel.modulate = Color(0.85, 0.85, 0.90, 0.38)
			var el := Label.new()
			el.text = "已招募"
			el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			el.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			el.add_theme_font_size_override("font_size", 12)
			el.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78))
			card_panel.add_child(el)
			_shop_row.add_child(slot_wrap)
			continue

		var c: Dictionary = CardDatabase.get_card(cid)
		var col: Color = CardDatabase.get_cost_color(int(c["cost"]))
		var price: float = float(c["buy_gold"])
		var star: int = GameState.get_card_star(cid)
		var copies: int = GameState.get_card_copies(cid)
		var can_star_up: bool = (str(c["category"]) != "resource" and (copies == 2 or copies == 8))
		card_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		card_panel.add_theme_stylebox_override("panel", UIThemeBuilder.make_fullbleed_card_style(Color(1.0, 0.84, 0.24) if can_star_up else col))

		var root := Control.new()
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_panel.add_child(root)

		# 1. 全画幅艺术原画
		var img := TextureRect.new()
		img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if ResourceLoader.exists(str(c["art"])):
			img.texture = load(str(c["art"]))
		root.add_child(img)

		# 2. 底部柔和暗化渐变遮罩 (card_scrim.png)
		if scrim_tex:
			var scrim := TextureRect.new()
			scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			scrim.stretch_mode = TextureRect.STRETCH_SCALE
			scrim.texture = scrim_tex
			scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(scrim)

		# 3. 左上角稀有度费用徽章
		var cost_pill := PanelContainer.new()
		cost_pill.anchor_left = 0.0
		cost_pill.anchor_top = 0.0
		cost_pill.offset_left = 6
		cost_pill.offset_top = 6
		cost_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.06, 0.08, 0.11, 0.88), col))
		var cost_l := Label.new()
		cost_l.text = "%d费" % int(c["cost"])
		cost_l.add_theme_font_size_override("font_size", 10)
		cost_l.add_theme_color_override("font_color", col)
		cost_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_pill.add_child(cost_l)
		root.add_child(cost_pill)

		# 4. 右上角星级 / 蓝图状态徽章
		var badge_pill := PanelContainer.new()
		badge_pill.anchor_left = 1.0
		badge_pill.anchor_right = 1.0
		badge_pill.anchor_top = 0.0
		badge_pill.offset_right = -6
		badge_pill.offset_top = 6
		badge_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_l := Label.new()
		badge_l.add_theme_font_size_override("font_size", 10)
		badge_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if str(c["category"]) == "resource":
			badge_l.text = "补给"
			badge_l.add_theme_color_override("font_color", Color(0.42, 0.94, 0.64))
			badge_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.06, 0.12, 0.10, 0.88), Color(0.36, 0.84, 0.58, 0.85)))
		elif can_star_up:
			badge_l.text = "⬆升%d星!" % (star + 1)
			badge_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.28))
			badge_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.18, 0.14, 0.04, 0.92), Color(1.0, 0.84, 0.24, 0.95)))
			var pulse_tw: Tween = badge_pill.create_tween().set_loops()
			pulse_tw.tween_property(badge_pill, "modulate:a", 0.55, 0.55)
			pulse_tw.tween_property(badge_pill, "modulate:a", 1.0, 0.55)
		elif star >= 3:
			badge_l.text = "✦ 已满星"
			badge_l.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
			badge_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.14, 0.11, 0.05, 0.88), Color(0.96, 0.78, 0.30, 0.85)))
		elif star > 0:
			badge_l.text = "★ %d/3" % copies
			badge_l.add_theme_color_override("font_color", Color(0.98, 0.82, 0.34))
			badge_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.08, 0.09, 0.12, 0.88), Color(0.86, 0.70, 0.32, 0.75)))
		else:
			badge_l.text = "新蓝图"
			badge_l.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
			badge_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.06, 0.08, 0.12, 0.86), Color(0.56, 0.64, 0.76, 0.65)))
		badge_pill.add_child(badge_l)
		root.add_child(badge_pill)

		# 5. 左下角标题与羁绊副标题
		var title_vb := VBoxContainer.new()
		title_vb.anchor_left = 0.0
		title_vb.anchor_right = 1.0
		title_vb.anchor_top = 1.0
		title_vb.anchor_bottom = 1.0
		title_vb.offset_left = 8
		title_vb.offset_right = -56
		title_vb.offset_top = -42
		title_vb.offset_bottom = -6
		title_vb.add_theme_constant_override("separation", 1)
		title_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(title_vb)

		var nm := Label.new()
		nm.text = str(c["name"])
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.add_theme_font_size_override("font_size", 13)
		nm.add_theme_color_override("font_color", Color(0.99, 0.97, 0.92))
		nm.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
		nm.add_theme_constant_override("shadow_offset_x", 1)
		nm.add_theme_constant_override("shadow_offset_y", 1)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_vb.add_child(nm)

		var sub := Label.new()
		sub.text = " · ".join(c["traits"])
		sub.clip_text = true
		sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sub.add_theme_font_size_override("font_size", 10)
		sub.add_theme_color_override("font_color", Color(0.84, 0.76, 0.58))
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_vb.add_child(sub)

		# 6. 右下角悬浮金币价格胶囊
		var price_pill := PanelContainer.new()
		price_pill.anchor_left = 1.0
		price_pill.anchor_right = 1.0
		price_pill.anchor_top = 1.0
		price_pill.anchor_bottom = 1.0
		price_pill.offset_right = -6
		price_pill.offset_bottom = -6
		price_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		price_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
		price_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var price_item: Dictionary = _make_icon_label("gold", "%d" % int(price), Color(1.0, 0.88, 0.36), 13)
		var price_lbl: Label = price_item["label"]
		price_lbl.add_theme_font_size_override("font_size", 12)
		price_pill.add_child(price_item["box"])
		root.add_child(price_pill)

		# 7. 整卡透明可点击热区（点击任意位置即招募！）
		var hit := Button.new()
		hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hit.flat = true
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.tooltip_text = "%s\n%s\n点击整张卡牌花费 %d 金币招募" % [str(c["name"]), str(c["desc"]), int(price)]
		hit.pressed.connect(GameState.buy_shop_card.bind(i))
		hit.mouse_entered.connect(func():
			if _is_shuffling:
				return
			var tw: Tween = card_panel.create_tween()
			tw.tween_property(card_panel, "position:y", -8.0, 0.10).set_ease(Tween.EASE_OUT)
		)
		hit.mouse_exited.connect(func():
			if _is_shuffling:
				return
			var tw: Tween = card_panel.create_tween()
			tw.tween_property(card_panel, "position:y", 0.0, 0.10).set_ease(Tween.EASE_OUT)
		)
		root.add_child(hit)

		_shop_card_refs.append({
			"panel": card_panel,
			"price_pill": price_pill,
			"price_lbl": price_lbl,
			"price": price
		})

		_shop_row.add_child(slot_wrap)

	_refresh_shop_affordability()


func _refresh_shop_affordability() -> void:
	var gold: float = float(GameState.resources.get("gold", 0.0))
	if _btn_reroll:
		if gold >= float(GameState.reroll_cost):
			_btn_reroll.modulate = Color.WHITE
		else:
			_btn_reroll.modulate = Color(0.50, 0.50, 0.54, 0.82)
	for entry in _shop_card_refs:
		var card_panel: PanelContainer = entry["panel"]
		var price_pill: PanelContainer = entry["price_pill"]
		var price_lbl: Label = entry["price_lbl"]
		var price: float = float(entry["price"])
		if not is_instance_valid(card_panel) or not is_instance_valid(price_lbl):
			continue
		if gold >= price:
			card_panel.modulate = Color.WHITE
			price_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.14, 0.11, 0.04, 0.92), Color(0.96, 0.78, 0.28, 0.92)))
			price_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.40))
		else:
			card_panel.modulate = Color(0.52, 0.52, 0.58, 0.86)
			price_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.14, 0.06, 0.06, 0.92), Color(0.86, 0.34, 0.34, 0.82)))
			price_lbl.add_theme_color_override("font_color", Color(1.0, 0.46, 0.44))


func _refresh_build_bar() -> void:
	_refresh_deck_toggle_btn()
	if not _build_row:
		return
	for ch in _build_row.get_children():
		ch.queue_free()

	var scrim_tex: Texture2D = load("res://assets/ui/card_scrim.png") if ResourceLoader.exists("res://assets/ui/card_scrim.png") else null
	var list: Array = [
		["house", "民居", "木30 金15", "res://assets/sprites/spr_trade_depot.png", Color(1.0, 0.94, 0.84), "开拓民居 (木30 金15 · 0人)\n+5人口上限 · +2新居民 · 临井水+民心"],
		["well_tower", "深水井", "木35 金20", "res://assets/sprites/spr_well_tower.png", Color.WHITE, "深水井 (木35 金20 · 需1人)\n采净水 · 为周边民居通水(+民心)"],
		["watchtower", "哨戒塔", "木35 煤20", "res://assets/sprites/spr_ark_hub.png", Color(0.86, 0.84, 0.90), "边陲哨戒塔 (木35 煤20 金30 · 需1人)\n自动发射金光箭矢(24伤/1.35s)，防御掠夺者与虫潮暴动"],
		["trade_depot", "贸易站", "木40 金30", "res://assets/sprites/spr_trade_depot.png", Color.WHITE, "边陲贸易驿站 (木40 金30 · 需1人)\n商队出口换金 · 解锁黑市 & 出口+15%"],
		["steam_pump", "水泵站", "木30 煤20", "res://assets/sprites/spr_well_tower.png", Color(0.75, 0.92, 1.0), "蒸汽水泵站 (木30 煤20 金35 · 需1人)\n需临河/泉 · 寒潮破冰 · 工业+40%产出"],
		["coal_mine", "采煤炉", "木40 金30", "res://assets/sprites/spr_coal_furnace.png", Color.WHITE, "蒸汽采煤熔炉 (木40 金30 · 需2人)\n需煤矿脉 · 矿工采煤 · 科技倾向"],
		["bio_hatchery", "孵化菌毯", "生30 水20", "res://assets/sprites/spr_bio_hive.png", Color.WHITE, "异星孵化菌毯 (生30 水20 金30 · 需2人)\n需沼泽/水 · 产生物质 · 孵化基础异虫"],
		["tech_armory", "步枪工坊", "木45 煤40", "res://assets/sprites/spr_coal_furnace.png", Color(0.84, 0.92, 1.0), "蒸汽步枪工坊 (木45 煤40 金55 · 需2人)\n解锁锻造蒸汽步枪 · 训练科技步枪兵"],
		["swarm_armory", "骨刃巢穴", "生45 水25", "res://assets/sprites/spr_bio_hive.png", Color(0.78, 1.0, 0.72), "强酸骨刃巢穴 (生45 水25 金55 · 需2人)\n解锁培育强酸骨刃 · 孵化强酸异虫"],
		["exo_foundry", "T3火炮厂", "煤75 水40", "res://assets/sprites/spr_hybrid_furnace.png", Color.WHITE, "外骨骼火炮厂 (木60 煤75 水40 金95 · 需2人)\n解锁T3外骨骼火炮 · 训重装外骨骼兵"],
		["brood_hive", "T3母巢", "生80 水50", "res://assets/sprites/spr_bio_hive.png", Color(1.0, 0.76, 0.94), "狂暴基因母巢 (生80 水50 金95 · 需2人)\n需沼泽/水 · 高速产生物质+自愈狂暴虫"],
		["mech_foundry", "T4机甲厂", "煤110 水60", "res://assets/sprites/spr_hybrid_furnace.png", Color(0.76, 0.88, 1.0), "脉冲机甲厂 (木80 煤110 水60 金140 · 需2人)\n纯科技T4 · 训240血脉冲机甲(无视寒潮)"],
		["orbital_cannon", "T5星炮", "煤160 金220", "res://assets/sprites/spr_ark_hub.png", Color(1.0, 0.90, 0.56), "轨道星炮 (煤160 水80 金220 · 需3人)\n纯科技T5 · 解锁「轨道轰炸」180伤"],
		["leviathan_spire", "T5巨兽巢", "生160 金220", "res://assets/sprites/spr_bio_hive.png", Color(1.0, 0.62, 0.78), "利维坦母巢 (生160 水80 金220 · 需3人)\n纯虫族T5 · 孵化560血利维坦巨兽Boss"]
	]
	for item in list:
		var btype: String = str(item[0])
		if not GameState.is_building_unlocked(btype):
			continue
		var short_nm: String = str(item[1])
		var cost_short: String = str(item[2])
		var spr_path: String = str(item[3])
		var spr_tint: Color = item[4] as Color
		var tip_txt: String = str(item[5])

		var aff: Dictionary = GameState.check_building_affordable(btype)
		var is_ok: bool = bool(aff.get("ok", false))
		var reason: String = str(aff.get("reason", ""))
		var is_new: bool = (btype == GameState.last_unlocked_building and btype != "")
		var is_active: bool = (btype == _active_build_type and _active_build_type != "")
		var bcost: Dictionary = GameState.get_building_cost(btype)
		var w_need: int = int(bcost.get("workers", 0))

		var cid: String = GameState.get_building_card_id(btype)
		var star: int = GameState.get_card_star(cid) if cid != "" else 0
		var is_basic: bool = (btype == "house" or btype == "well_tower" or btype == "watchtower")

		var slot_wrap := Control.new()
		slot_wrap.custom_minimum_size = Vector2(124, 142)
		slot_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var border_col: Color = Color(0.32, 0.92, 0.96, 0.98) if is_active else (Color(0.98, 0.82, 0.28, 0.96) if is_ok else Color(0.36, 0.38, 0.44, 0.68))
		var card_panel := PanelContainer.new()
		card_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		card_panel.add_theme_stylebox_override("panel", UIThemeBuilder.make_fullbleed_card_style(border_col))
		card_panel.modulate = Color.WHITE if (is_ok or is_active) else Color(0.50, 0.50, 0.56, 0.86)
		slot_wrap.add_child(card_panel)
		slot_wrap.set_meta("card_visual", card_panel)

		var root := Control.new()
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_panel.add_child(root)

		# 暗曜石底板 + 居中实景建筑精灵
		var bg_tint := ColorRect.new()
		bg_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_tint.color = Color(0.08, 0.11, 0.15, 1.0) if is_ok else Color(0.06, 0.07, 0.09, 1.0)
		bg_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg_tint)

		var thumb := TextureRect.new()
		thumb.anchor_left = 0.0
		thumb.anchor_right = 1.0
		thumb.anchor_top = 0.0
		thumb.anchor_bottom = 1.0
		thumb.offset_left = 10
		thumb.offset_right = -10
		thumb.offset_top = 18
		thumb.offset_bottom = -38
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.modulate = spr_tint
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if ResourceLoader.exists(spr_path):
			thumb.texture = load(spr_path)
		root.add_child(thumb)

		if scrim_tex:
			var scrim := TextureRect.new()
			scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			scrim.stretch_mode = TextureRect.STRETCH_SCALE
			scrim.texture = scrim_tex
			scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(scrim)

		# 左上角星级 / 基础徽章
		var star_pill := PanelContainer.new()
		star_pill.anchor_left = 0.0
		star_pill.anchor_top = 0.0
		star_pill.offset_left = 5
		star_pill.offset_top = 5
		star_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.06, 0.08, 0.12, 0.88), Color(0.86, 0.72, 0.34, 0.80) if not is_basic else Color(0.54, 0.64, 0.76, 0.70)))
		var star_row := HBoxContainer.new()
		star_row.add_theme_constant_override("separation", 2)
		star_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star_pill.add_child(star_row)
		if is_basic:
			var bl := Label.new()
			bl.text = "基础"
			bl.add_theme_font_size_override("font_size", 9)
			bl.add_theme_color_override("font_color", Color(0.80, 0.88, 0.96))
			bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			star_row.add_child(bl)
		else:
			var st_ic := TextureRect.new()
			st_ic.custom_minimum_size = Vector2(10, 10)
			st_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			st_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			st_ic.texture = _get_icon_tex("star")
			st_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			star_row.add_child(st_ic)
			var sl := Label.new()
			sl.text = "%d★" % maxi(1, star)
			sl.add_theme_font_size_override("font_size", 9)
			sl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.32))
			sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			star_row.add_child(sl)
		root.add_child(star_pill)

		# 右上角所需空闲居民徽章
		var w_pill := PanelContainer.new()
		w_pill.anchor_left = 1.0
		w_pill.anchor_right = 1.0
		w_pill.anchor_top = 0.0
		w_pill.offset_right = -5
		w_pill.offset_top = 5
		w_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		w_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var enough_w: bool = (GameState.get_idle_residents() >= w_need)
		w_pill.add_theme_stylebox_override("panel", UIThemeBuilder.make_badge_pill_style(Color(0.06, 0.08, 0.12, 0.86), Color(0.62, 0.72, 0.84, 0.65) if enough_w else Color(0.92, 0.36, 0.36, 0.85)))
		var wl := Label.new()
		wl.text = "%d人" % w_need
		wl.add_theme_font_size_override("font_size", 9)
		wl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94) if enough_w else Color(1.0, 0.48, 0.46))
		wl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w_pill.add_child(wl)
		root.add_child(w_pill)

		# 底部：建筑名称 + 材料消耗 / 短缺提示
		var foot_vb := VBoxContainer.new()
		foot_vb.anchor_left = 0.0
		foot_vb.anchor_right = 1.0
		foot_vb.anchor_top = 1.0
		foot_vb.anchor_bottom = 1.0
		foot_vb.offset_left = 6
		foot_vb.offset_right = -6
		foot_vb.offset_top = -38
		foot_vb.offset_bottom = -5
		foot_vb.add_theme_constant_override("separation", 1)
		foot_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(foot_vb)

		var nm := Label.new()
		nm.text = ("★" if is_new else "") + short_nm
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 12)
		nm.add_theme_color_override("font_color", Color(0.46, 0.96, 1.0) if is_active else Color(1.0, 0.96, 0.88))
		nm.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
		nm.add_theme_constant_override("shadow_offset_x", 1)
		nm.add_theme_constant_override("shadow_offset_y", 1)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		foot_vb.add_child(nm)

		var cost_lbl := Label.new()
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_lbl.add_theme_font_size_override("font_size", 10)
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if is_ok:
			cost_lbl.text = cost_short
			cost_lbl.add_theme_color_override("font_color", Color(0.96, 0.84, 0.44))
		else:
			cost_lbl.text = "%s · %s" % [cost_short, reason]
			cost_lbl.add_theme_color_override("font_color", Color(1.0, 0.44, 0.42))
		foot_vb.add_child(cost_lbl)

		# 整卡透明点击热区 + 悬停抬升
		var hit_btn := Button.new()
		hit_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hit_btn.flat = true
		hit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit_btn.tooltip_text = tip_txt + ("" if is_ok else ("\n当前不可建：%s" % reason))
		hit_btn.pressed.connect(_on_build_btn_pressed.bind(btype))
		hit_btn.mouse_entered.connect(func():
			if _is_shuffling:
				return
			var tw: Tween = card_panel.create_tween()
			tw.tween_property(card_panel, "position:y", -8.0, 0.10).set_ease(Tween.EASE_OUT)
		)
		hit_btn.mouse_exited.connect(func():
			if _is_shuffling:
				return
			var tw: Tween = card_panel.create_tween()
			tw.tween_property(card_panel, "position:y", 0.0, 0.10).set_ease(Tween.EASE_OUT)
		)
		root.add_child(hit_btn)

		_build_row.add_child(slot_wrap)


func _on_entity_selected(ent: Dictionary) -> void:
	_ctx_card.visible = true
	var owner_cn := "己方领地" if ent["owner"] == "player" else ("野外守矿敌对" if ent["owner"] == "wild" else "敌方 AI 主城")
	var bldg: String = ent["building"]
	_ctx_title.text = "%s · %s" % [_world.bldg_cn(bldg) if bldg != "" else ("失控采矿机甲" if ent["wild_enemy"] == "wild_mech" else "野生异虫母巢"), owner_cn]

	if ent["owner"] == "wild":
		_ctx_sub.text = "守矿野怪战力：%d\n清剿后扩张领地 + 掉落定向蓝图卡包！" % ent["wild_power"]
	elif ent["owner"] == "ai":
		_ctx_sub.text = "敌方主城耐久：%d\n攻陷即可达成文明占领胜利！" % ent["enemy_hp"]
	else:
		var task_str := ""
		if ent.get("task_type", "") != "":
			var rem := maxf(0.0, float(ent.get("task_duration", 0.0)) - float(ent.get("task_elapsed", 0.0)))
			task_str = "\n🔨 正在施工/升级中（剩余 %d 秒）..." % int(ceil(rem))
		var status_extra := ""
		if _world and _world.has_method("get_entity_status_text"):
			var extra_txt: String = str(_world.get_entity_status_text(ent))
			if extra_txt != "":
				status_extra = "\n" + extra_txt
		_ctx_sub.text = "等级：Lv.%d%s%s%s" % [ent["level"], " · 已异化融合" if ent["mutated"] else "", task_str, status_extra]

	for ch in _ctx_btns.get_children():
		ch.queue_free()
	if ent["owner"] == "player" and bldg != "" and bldg != "human_camp" and bldg != "well_tower" and bldg != "house" and bldg != "watchtower":
		var up := Button.new()
		up.text = "★ 双轨升级"
		up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		up.pressed.connect(func(): _world.upgrade_selected_building())
		_ctx_btns.add_child(up)
		if not ent["mutated"]:
			var mut := Button.new()
			mut.text = "⚡ 原地异化"
			mut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mut.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.70, 0.30, 0.92)))
			mut.pressed.connect(func(): _world.mutate_selected_building())
			_ctx_btns.add_child(mut)
	elif ent["owner"] == "wild" or ent["owner"] == "ai":
		var atk := Button.new()
		atk.text = "⚔ 全选军团出击"
		atk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		atk.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.88, 0.26, 0.26)))
		atk.pressed.connect(func():
			if _world and _world.has_method("select_all_units"):
				_world.select_all_units()
		)
		_ctx_btns.add_child(atk)
		var arm := Button.new()
		arm.text = "工坊配装"
		_apply_btn_icon(arm, "armory", 14)
		arm.pressed.connect(func(): _open_modal_animated(_armory_modal))
		_ctx_btns.add_child(arm)


func _build_trade_modal() -> void:
	_trade_modal = _make_modal_shell("边陲商会交易所 · 实时行情 & 限时订单", Vector2(680, 440), func(): _trade_modal.visible = false)
	var vb: VBoxContainer = _trade_modal.get_meta("body")

	var l1 := Label.new()
	l1.text = "📈 实时大宗行情（随生态危机与市场波动 · 贸易驿站越多出口溢价越高）"
	l1.add_theme_font_size_override("font_size", 13)
	l1.add_theme_color_override("font_color", Color(0.96, 0.82, 0.42))
	vb.add_child(l1)

	_market_row = HBoxContainer.new()
	_market_row.add_theme_constant_override("separation", 8)
	vb.add_child(_market_row)

	vb.add_child(HSeparator.new())

	var l2 := Label.new()
	l2.text = "📜 限时商队订单（交付物资赢取高额金币 + 🎁定向种族蓝图卡！）"
	l2.add_theme_font_size_override("font_size", 13)
	l2.add_theme_color_override("font_color", Color(0.56, 0.88, 0.98))
	vb.add_child(l2)

	_contracts_row = HBoxContainer.new()
	_contracts_row.add_theme_constant_override("separation", 10)
	vb.add_child(_contracts_row)

	_refresh_trade_modal()


func _refresh_trade_modal() -> void:
	if not _trade_modal or not _trade_modal.visible or not _market_row or not _contracts_row:
		return
	for ch in _market_row.get_children():
		ch.queue_free()
	for ch in _contracts_row.get_children():
		ch.queue_free()

	var res_defs: Array = [
		["wood", "木材", Color(0.76, 0.56, 0.36)],
		["coal", "煤炭", Color(0.62, 0.78, 0.96)],
		["biomass", "生物质", Color(0.80, 0.46, 0.98)],
		["water", "净水", Color(0.28, 0.84, 0.98)]
	]
	var depot_bonus: float = minf(0.45, float(int(GameState.built_counts.get("trade_depot", 0))) * 0.15)
	var bm_mult: float = 1.5 if GameState.black_market_discount else 2.5

	for rd in res_defs:
		var rk: String = str(rd[0])
		var rname: String = str(rd[1])
		var rcol: Color = rd[2] as Color
		var price: float = float(GameState.market_prices.get(rk, 1.4))
		var trend: int = int(GameState.market_trends.get(rk, 0))
		var sell_val: int = int(roundf(30.0 * price * (1.2 if GameState.black_market_discount else 1.0) * (1.0 + depot_bonus)))
		var buy_cost: int = int(roundf(30.0 * bm_mult))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UIThemeBuilder.make_sleek_panel(rcol))
		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 5)
		card.add_child(cvb)

		var nm_item: Dictionary = _make_icon_label(rk, rname, rcol, 16)
		var nm_box: HBoxContainer = nm_item["box"]
		nm_box.alignment = BoxContainer.ALIGNMENT_CENTER
		cvb.add_child(nm_box)

		var tr_lbl := Label.new()
		tr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tr_lbl.add_theme_font_size_override("font_size", 11)
		if trend > 0:
			tr_lbl.text = "▲ 紧缺高价"
			tr_lbl.add_theme_color_override("font_color", Color(0.42, 0.94, 0.56))
		elif trend < 0:
			tr_lbl.text = "▼ 滞销"
			tr_lbl.add_theme_color_override("font_color", Color(0.98, 0.44, 0.42))
		else:
			tr_lbl.text = "— 平稳"
			tr_lbl.add_theme_color_override("font_color", Color(0.72, 0.78, 0.86))
		cvb.add_child(tr_lbl)

		var pr_item: Dictionary = _make_icon_label("gold", "30单位 → +%d" % sell_val, Color(0.98, 0.84, 0.36), 13)
		var pr_box: HBoxContainer = pr_item["box"]
		pr_box.alignment = BoxContainer.ALIGNMENT_CENTER
		cvb.add_child(pr_box)

		var sell_btn := Button.new()
		sell_btn.text = "卖出 30"
		sell_btn.add_theme_font_size_override("font_size", 11)
		sell_btn.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.28, 0.72, 0.48)))
		sell_btn.pressed.connect(func(): GameState.trade_export(rk, 30.0))
		cvb.add_child(sell_btn)

		var buy_btn := Button.new()
		buy_btn.text = "黑市买30 (%d金)" % buy_cost
		buy_btn.add_theme_font_size_override("font_size", 10)
		buy_btn.pressed.connect(func(): GameState.black_market_import(rk, 30.0))
		cvb.add_child(buy_btn)

		_market_row.add_child(card)

	for idx in range(GameState.trade_contracts.size()):
		var ct: Dictionary = GameState.trade_contracts[idx]
		var rk: String = str(ct.get("res", "wood"))
		var amt: int = int(ct.get("amount", 30))
		var have: int = int(GameState.resources.get(rk, 0.0))
		var can_fill: bool = (have >= amt)
		var r_gold: int = int(ct.get("reward_gold", 100))
		var r_race: String = "科技蓝图" if str(ct.get("reward_card_race", "tech")) == "tech" else "虫族蓝图"
		var secs_left: int = maxi(0, int(ceil(float(ct.get("time_left", 60.0)))))

		var ccard := PanelContainer.new()
		ccard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ccard.add_theme_stylebox_override("panel", UIThemeBuilder.make_sleek_panel(Color(0.96, 0.78, 0.28) if can_fill else Color(0.46, 0.54, 0.66, 0.65)))
		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 5)
		ccard.add_child(cvb)

		var hdr := HBoxContainer.new()
		cvb.add_child(hdr)
		var tl := Label.new()
		tl.text = str(ct.get("title", "商队订单"))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_size_override("font_size", 13)
		tl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.44))
		hdr.add_child(tl)
		var tm := Label.new()
		tm.text = "⏱ %ds" % secs_left
		tm.add_theme_font_size_override("font_size", 11)
		tm.add_theme_color_override("font_color", Color(0.98, 0.54, 0.48) if secs_left <= 15 else Color(0.76, 0.82, 0.90))
		hdr.add_child(tm)

		var req := Label.new()
		req.text = "需求：%d %s（当前库存 %d）" % [amt, GameState._res_cn(rk), have]
		req.add_theme_font_size_override("font_size", 11)
		req.add_theme_color_override("font_color", Color(0.52, 0.94, 0.62) if can_fill else Color(0.84, 0.86, 0.90))
		cvb.add_child(req)

		var rew := Label.new()
		rew.text = "奖励：+%d💰  +  🎁%s" % [r_gold, r_race]
		rew.add_theme_font_size_override("font_size", 11)
		rew.add_theme_color_override("font_color", Color(0.98, 0.82, 0.34))
		cvb.add_child(rew)

		var fill_btn := Button.new()
		fill_btn.text = "✔ 交付订单" if can_fill else "库存不足 (%d/%d)" % [have, amt]
		fill_btn.add_theme_font_size_override("font_size", 12)
		if can_fill:
			fill_btn.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.96, 0.74, 0.20)))
			fill_btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.78))
		else:
			fill_btn.modulate = Color(0.58, 0.60, 0.66, 0.82)
		fill_btn.pressed.connect(GameState.complete_contract.bind(idx))
		cvb.add_child(fill_btn)

		_contracts_row.add_child(ccard)


func _build_armory_modal() -> void:
	_armory_modal = _make_modal_shell("种族武器工坊 & 跨族混装出征", Vector2(560, 360), func(): _armory_modal.visible = false)
	var vb: VBoxContainer = _armory_modal.get_meta("body")
	_weapon_inv_lbl = Label.new(); _weapon_inv_lbl.add_theme_color_override("font_color", Color(0.96, 0.78, 0.30)); vb.add_child(_weapon_inv_lbl)
	var fr := HBoxContainer.new(); fr.add_theme_constant_override("separation", 8); vb.add_child(fr)
	for wp in [["steam_rifle", "造蒸汽步枪(T2)"], ["acid_blade", "育强酸骨刃(T2)"], ["exo_cannon", "造外骨骼火炮(T3)"]]:
		var b := Button.new(); b.text = wp[1]; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): GameState.forge_weapon(wp[0])); fr.add_child(b)
	vb.add_child(HSeparator.new())
	_body_select = OptionButton.new()
	_body_select.add_item("兵源：科技重装步兵", 0)
	_body_select.add_item("兵源：虫族异虫群（可混装科技火炮！）", 1)
	vb.add_child(_body_select)
	_weapon_select = OptionButton.new()
	_weapon_select.add_item("配装：开拓长矛（基础）", 0)
	_weapon_select.add_item("配装：蒸汽步枪 (T2)", 1)
	_weapon_select.add_item("配装：强酸骨刃 (T2 · 破重甲)", 2)
	_weapon_select.add_item("配装：外骨骼火炮 (T3 · 跨族混装神器)", 3)
	vb.add_child(_weapon_select)
	var go := Button.new()
	go.text = "⚔ 向选中野怪 / 敌方主城出征！"
	go.custom_minimum_size = Vector2(0, 44)
	go.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.88, 0.26, 0.26)))
	go.pressed.connect(func():
		var body: String = "tech" if _body_select.selected == 0 else "swarm"
		var w_keys: Array[String] = ["basic_spear", "steam_rifle", "acid_blade", "exo_cannon"]
		var chosen_wp: String = w_keys[clampi(_weapon_select.selected, 0, 3)]
		if _world and _world.has_method("dispatch_legion_to_selected"):
			if _world.dispatch_legion_to_selected(body, chosen_wp):
				_armory_modal.visible = false
		elif _world:
			GameState.equip_army_weapon(chosen_wp)
			if _world.has_method("apply_army_weapon_visuals"):
				_world.apply_army_weapon_visuals()
			if _world.has_method("select_all_units"):
				_world.select_all_units()
			_armory_modal.visible = false
	)
	vb.add_child(go)


func _make_modal_shell(title_text: String, sz: Vector2, on_close: Callable) -> Control:
	var root := ColorRect.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.color = Color(0.02, 0.03, 0.05, 0.72)
	root.visible = false
	add_child(root)
	var cc := CenterContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root.add_child(cc)
	var p := PanelContainer.new(); p.custom_minimum_size = sz
	p.add_theme_stylebox_override("panel", UIThemeBuilder.make_card_panel_style(Color(0.94, 0.72, 0.24))); cc.add_child(p)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12); p.add_child(vb)
	var hb := HBoxContainer.new(); vb.add_child(hb)
	var tl := Label.new(); tl.text = title_text; tl.add_theme_font_size_override("font_size", 18)
	tl.add_theme_color_override("font_color", Color(0.96, 0.80, 0.34)); tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(tl)
	var cb := Button.new(); cb.text = "✕"; cb.pressed.connect(on_close); hb.add_child(cb)
	root.set_meta("body", vb)
	root.set_meta("title", tl)
	root.set_meta("panel", p)
	return root


func _build_crisis_modal() -> void:
	_crisis_modal = _make_modal_shell("⚠ 生态大事件抉择", Vector2(680, 480), func(): pass)
	var vb: VBoxContainer = _crisis_modal.get_meta("body")
	_crisis_img = TextureRect.new(); _crisis_img.custom_minimum_size = Vector2(0, 200)
	_crisis_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _crisis_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; vb.add_child(_crisis_img)
	_crisis_title = Label.new(); _crisis_title.add_theme_font_size_override("font_size", 20)
	_crisis_title.add_theme_color_override("font_color", Color(0.98, 0.45, 0.36)); vb.add_child(_crisis_title)
	_crisis_desc = Label.new(); _crisis_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; vb.add_child(_crisis_desc)
	_crisis_choices = VBoxContainer.new(); _crisis_choices.add_theme_constant_override("separation", 8); vb.add_child(_crisis_choices)


func _build_pause_modal() -> void:
	_pause_modal = _make_modal_shell("系统菜单 · 边陲纪元", Vector2(440, 260), func(): _pause_modal.visible = false)
	var vb: VBoxContainer = _pause_modal.get_meta("body")
	_pause_seed_lbl = Label.new()
	_pause_seed_lbl.text = "当前大陆随机种子：#%d（256×256 超大沙盘）" % GameState.map_seed
	_pause_seed_lbl.add_theme_font_size_override("font_size", 13)
	_pause_seed_lbl.add_theme_color_override("font_color", Color(0.96, 0.82, 0.42))
	vb.add_child(_pause_seed_lbl)

	var btn_resume := Button.new()
	btn_resume.text = "继续开荒"
	btn_resume.custom_minimum_size = Vector2(0, 38)
	UIThemeBuilder.style_crafted_button(btn_resume, "switch", 8, 4)
	btn_resume.pressed.connect(func(): _pause_modal.visible = false)
	vb.add_child(btn_resume)

	var btn_restart := Button.new()
	btn_restart.text = "重新开荒（生成全新随机大陆）"
	_apply_btn_icon(btn_restart, "reroll", 15)
	btn_restart.custom_minimum_size = Vector2(0, 38)
	UIThemeBuilder.style_crafted_button(btn_restart, "gold", 8, 4)
	btn_restart.pressed.connect(func():
		_pause_modal.visible = false
		GameState.reset_run(false)
		_transition_to_scene("res://scenes/world/main_game_25d.tscn")
	)
	vb.add_child(btn_restart)

	var btn_title := Button.new()
	btn_title.text = "返回主菜单"
	btn_title.custom_minimum_size = Vector2(0, 36)
	UIThemeBuilder.style_crafted_button(btn_title, "dark", 8, 4)
	btn_title.pressed.connect(func():
		_pause_modal.visible = false
		_transition_to_scene("res://scenes/ui/title_screen.tscn")
	)
	vb.add_child(btn_title)


func _build_end_modal() -> void:
	_end_modal = _make_modal_shell("★ 文明占领胜利", Vector2(500, 260), func(): _transition_to_scene("res://scenes/ui/title_screen.tscn"))
	_end_title_lbl = _end_modal.get_meta("title")
	var vb: VBoxContainer = _end_modal.get_meta("body")
	_end_label = Label.new(); _end_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; vb.add_child(_end_label)
	var btn_again := Button.new()
	btn_again.text = "再来一局（全新随机大陆）"
	_apply_btn_icon(btn_again, "reroll", 15)
	btn_again.custom_minimum_size = Vector2(0, 38)
	UIThemeBuilder.style_crafted_button(btn_again, "gold", 8, 4)
	btn_again.pressed.connect(func():
		GameState.reset_run(false)
		_transition_to_scene("res://scenes/world/main_game_25d.tscn")
	)
	vb.add_child(btn_again)
	var b := Button.new(); b.text = "返回主菜单查看编年史徽章"
	b.custom_minimum_size = Vector2(0, 36)
	UIThemeBuilder.style_crafted_button(b, "dark", 8, 4)
	b.pressed.connect(func(): _transition_to_scene("res://scenes/ui/title_screen.tscn")); vb.add_child(b)


func _refresh_resources() -> void:
	var r := GameState.resources
	_res_pills["gold"].text = "%d" % int(r["gold"])
	_res_pills["water"].text = "%d" % int(r["water"])
	_res_pills["wood"].text = "%d" % int(r["wood"])
	_res_pills["food"].text = "%d" % int(r["food"])
	_res_pills["coal"].text = "%d" % int(r["coal"])
	_res_pills["biomass"].text = "%d" % int(r["biomass"])
	_refresh_shop_affordability()
	if not _is_shuffling:
		if _deck_mode == "build":
			_refresh_build_bar()
		else:
			_refresh_deck_toggle_btn()
	if _trade_modal and _trade_modal.visible:
		_refresh_trade_modal()


func _refresh_evolution() -> void:
	_civ_title_lbl.text = "%s [科技%d%%·虫族%d%%]" % [GameState.civ_title, int(GameState.tech_pct), int(GameState.swarm_pct)]
	_evo_bar_tech.value = GameState.tech_pct
	_evo_bar_swarm.value = GameState.swarm_pct
	if _prosperity_lbl:
		_prosperity_lbl.text = "繁荣 Lv.%d" % GameState.prosperity_level


func _refresh_cards() -> void:
	_synergy_lbl.text = "科%d·虫%d" % [GameState.active_synergies["tech"], GameState.active_synergies["swarm"]]
	if not _is_shuffling:
		if _deck_mode == "build":
			_refresh_build_bar()
		else:
			_refresh_deck_toggle_btn()
			_refresh_shop()


func _refresh_weapons() -> void:
	var w: Dictionary = GameState.weapons
	_weapon_inv_lbl.text = "武器库存：蒸汽步枪 ×%d  |  强酸骨刃 ×%d  |  T3外骨骼火炮 ×%d" % [
		int(w.get("steam_rifle", 0)), int(w.get("acid_blade", 0)), int(w.get("exo_cannon", 0))
	]
	_refresh_army_bar()


func _on_army_changed(_count: int, _weapon_id: String) -> void:
	_refresh_army_bar()
	if GameState.quest_step == 1:
		_refresh_quest_card()


func _refresh_army_bar() -> void:
	if _army_select_btn:
		_army_select_btn.text = "军团(%d)" % GameState.standing_army_count
	var short_names: Dictionary = {
		"basic_spear": "长矛",
		"steam_rifle": "步枪",
		"acid_blade": "酸刃",
		"exo_cannon": "火炮"
	}
	if _wp_toggle_btn:
		_wp_toggle_btn.text = "%s ▾" % str(short_names.get(GameState.active_army_weapon, "长矛"))
	for wid_key in _weapon_quick_btns.keys():
		var wid: String = str(wid_key)
		var wb: Button = _weapon_quick_btns[wid]
		var stock: int = int(GameState.weapons.get(wid, 0))
		var is_active: bool = (GameState.active_army_weapon == wid)
		var base_name: String = str(short_names.get(wid, wid))
		if wid == "basic_spear":
			wb.text = ("✓" if is_active else "") + base_name
		else:
			wb.text = ("✓" if is_active else "") + "%s×%d" % [base_name, stock]
		if is_active:
			wb.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.96, 0.76, 0.24)))
			wb.add_theme_color_override("font_color", Color(1.0, 0.96, 0.78))
		elif wid == "basic_spear" or stock > 0:
			wb.add_theme_stylebox_override("normal", UIThemeBuilder.make_accent_button_style(Color(0.36, 0.50, 0.62)))
			wb.remove_theme_color_override("font_color")
		else:
			wb.remove_theme_stylebox_override("normal")
			wb.add_theme_color_override("font_color", Color(0.68, 0.64, 0.58))


func _refresh_buildings() -> void:
	if _orbital_btn:
		_orbital_btn.visible = GameState.has_built("orbital_cannon")


func _on_pop_changed(_pop: int, _cap: int, _eff: float) -> void:
	_refresh_pop_morale()
	if not _is_shuffling and _deck_mode == "build":
		_refresh_build_bar()


func _refresh_pop_morale() -> void:
	if _pop_lbl:
		var idle: int = GameState.get_idle_residents()
		_pop_lbl.text = "闲%d (%d/%d)" % [idle, GameState.total_residents, GameState.pop_cap]
		var p_box: Node = _pop_lbl.get_parent()
		if p_box is Control:
			(p_box as Control).tooltip_text = "空闲居民 %d 名 / 总人口 %d / 民居上限 %d\n建造设施或征兵需分配空闲居民，建「民居」扩充人口！" % [idle, GameState.total_residents, GameState.pop_cap]
		if idle <= 0 or GameState.total_residents >= GameState.pop_cap:
			_pop_lbl.add_theme_color_override("font_color", Color(0.98, 0.34, 0.34))
		else:
			_pop_lbl.add_theme_color_override("font_color", Color(0.94, 0.88, 0.74))
	if _morale_lbl:
		var m_int: int = int(roundf(GameState.morale))
		_morale_lbl.text = "%d%%" % m_int
		if GameState.morale < 40.0:
			_morale_lbl.add_theme_color_override("font_color", Color(0.98, 0.34, 0.34))
		elif GameState.morale >= 80.0:
			_morale_lbl.add_theme_color_override("font_color", Color(0.46, 0.92, 0.58))
		else:
			_morale_lbl.add_theme_color_override("font_color", Color(0.98, 0.78, 0.38))


func _on_quick_weapon_pressed(wid: String) -> void:
	var stock: int = int(GameState.weapons.get(wid, 0))
	if wid != "basic_spear" and stock <= 0:
		GameState.add_log("尚未锻造「%s」，已打开兵工厂供锻造！" % GameState.weapon_cn(wid), "warn")
		_open_modal_animated(_armory_modal)
		return
	GameState.equip_army_weapon(wid)
	if _world and _world.has_method("apply_army_weapon_visuals"):
		_world.apply_army_weapon_visuals()


func _on_quest_updated(_step: int) -> void:
	_refresh_quest_card()


func _refresh_quest_card() -> void:
	if not _quest_card:
		return
	var step: int = clampi(GameState.quest_step, 0, 4)
	var dots: String = ""
	for i in range(4):
		if i < step:
			dots += "✓ "
		elif i == step:
			dots += "● "
		else:
			dots += "○ "
	_quest_dots.text = dots.strip_edges()

	match step:
		0:
			_quest_badge.text = "目标 1/4"
			_quest_title.text = "抽卡并建造 1 座建筑"
			_quest_hint.text = "点左下角「建造」(B) 切出建筑牌组，点击高亮蓝图卡左键放置（奖励 +40 金币）"
		1:
			_quest_badge.text = "目标 2/4"
			_quest_title.text = "营地孵化/训练出 3 只实体部队 (%d/3)" % GameState.standing_army_count
			_quest_hint.text = "建造孵化菌毯 / 步枪工坊 / 骨刃巢穴后自动产兵（奖励 +40 金币）"
		2:
			_quest_badge.text = "目标 3/4"
			_quest_title.text = "全选部队右键攻打视野边缘守矿野怪"
			_quest_hint.text = "点左下角「军团」后右键地图野怪出击（奖励 +40 金币）"
		3:
			_quest_badge.text = "目标 4/4"
			_quest_title.text = "演化定型或异化为科技虫族，攻陷 AI 主城"
			_quest_hint.text = "选中建筑可「原地异化」混装 T3 外骨骼火炮（奖励 +40 金币）"
		_:
			_quest_badge.text = "全部达成"
			_quest_title.text = "所有开拓目标已完成！剑指边陲霸权！"
			_quest_hint.text = "继续锻造终极军备或冲刺纯种 T5 奇观赢取胜利"


func _on_time_of_day_changed(hour: float, night: bool) -> void:
	if not _time_lbl:
		return
	var hh: int = int(floor(hour)) % 24
	var mm: int = int(floor((hour - floor(hour)) * 60.0)) % 60
	_time_lbl.text = "%02d:%02d" % [hh, mm]
	if night:
		if _time_icon:
			_time_icon.texture = _get_icon_tex("moon")
		_time_lbl.add_theme_color_override("font_color", Color(0.68, 0.82, 0.98))
	else:
		if _time_icon:
			_time_icon.texture = _get_icon_tex("sun")
		_time_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.36))


func _on_crisis_updated(secs: float, next_c: String, active_c: String) -> void:
	var short_c: String = "孢子潮" if (active_c if active_c != "" else next_c) == "spores" else "大冰期"
	_crisis_lbl.text = ("%s %ds" % [short_c, int(secs)])


func _show_crisis_modal(crisis_id: String) -> void:
	_open_modal_animated(_crisis_modal)
	for ch in _crisis_choices.get_children(): ch.queue_free()
	var img_path := "res://assets/art/crisis_spores.png"
	var choices := []
	if crisis_id == "spores":
		_crisis_title.text = "孢子赤潮与野巢暴动！"
		_crisis_desc.text = "猩红孢子酸雨覆盖大陆，科研官提取到高活性共生基因——是否顺势开启科技虫族？"
		choices = ["选项 A：吸收孢子基因（花60金，获T3母巢卡，转向科技虫族！）", "选项 B：全城净化封锁（花120金，死守纯科技 T5 路线）"]
	elif crisis_id == "blizzard":
		img_path = "res://assets/art/crisis_blizzard.png"
		_crisis_title.text = "极寒大冰期 (-60°C)！表层河水结冰！"
		_crisis_desc.text = "暴风雪冰封河流与农田，唯有蓄水塔与蒸汽水泵能破冰取水！"
		choices = ["选项 A：架设燃煤破冰供暖核心（花70金，+40煤，民心+10%）", "选项 B：绝境配给法典（硬扛寒潮保虫族纯度）"]
	else:
		_crisis_title.text = "文明异化抉择 · 异化占比突破 50%！"
		_crisis_desc.text = "保守派人类抗议异化改造，请决定文明未来走向。"
		choices = ["选项 A：铁腕同化（加速纯种 T5 飞升）", "选项 B：双元共生宪章（+80金币，稳定混血双 T3）"]
	if ResourceLoader.exists(img_path):
		_crisis_img.texture = load(img_path)
	for idx in range(choices.size()):
		var b := Button.new(); b.text = choices[idx]; b.custom_minimum_size = Vector2(0, 42)
		b.pressed.connect(func(): _crisis_modal.visible = false; GameState.resolve_crisis_choice(crisis_id, idx))
		_crisis_choices.add_child(b)


func _on_log_added(msg: String, kind: String) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UIThemeBuilder.make_pill_style(Color(0.68, 0.54, 0.30, 0.55)))
	var l := Label.new()
	l.text = msg
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 12)
	if kind == "gold":
		l.add_theme_color_override("font_color", Color(0.98, 0.82, 0.38))
	elif kind == "warn":
		l.add_theme_color_override("font_color", Color(0.96, 0.48, 0.40))
	elif kind == "good":
		l.add_theme_color_override("font_color", Color(0.54, 0.88, 0.58))
	p.add_child(l)
	_toast_box.add_child(p)
	var excess: int = _toast_box.get_child_count() - 2
	for _i in range(maxi(0, excess)):
		var old: Node = _toast_box.get_child(0)
		_toast_box.remove_child(old)
		old.queue_free()
	var tw: Tween = p.create_tween()
	tw.tween_interval(2.8)
	tw.tween_property(p, "modulate:a", 0.0, 0.7)
	tw.tween_callback(p.queue_free)


func _on_game_ended(victory: bool, summary: String) -> void:
	if _end_title_lbl:
		if victory:
			_end_title_lbl.text = "★ 文明占领胜利"
			_end_title_lbl.add_theme_color_override("font_color", Color(0.96, 0.80, 0.34))
		else:
			_end_title_lbl.text = "✖ 殖民地陷落"
			_end_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.36, 0.34))
	_end_label.text = "%s\n（本局地图种子：#%d）" % [summary, GameState.map_seed]
	_open_modal_animated(_end_modal)
