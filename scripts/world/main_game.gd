extends Node3D
## 《庄园领主》式连续 3D 山谷主场景：自由落位建造、领地边境环、守矿野怪、双轨升级、原地异化改造、跨族军团对战与冰汽气候

signal entity_selected(entity: Dictionary)
signal build_mode_changed(building_type: String)

const ManorTerrainBuilder = preload("res://scripts/world/terrain_builder.gd")

var _terrain: ManorTerrainBuilder
var _cam_rig: Node3D
var _world_env: WorldEnvironment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _weather_particles: CPUParticles3D
var _entities_root: Node3D
var _borders_root: Node3D
var _selection_ring: MeshInstance3D
var _build_ghost: Node3D

var entities: Array[Dictionary] = []
var selected_entity: Dictionary = {}
var placing_building: String = ""
var _income_accum: float = 0.0
var _active_legions: Array[Dictionary] = []
var _model_cache: Dictionary = {}

# 玩家已掌控的领地圆心列表 [{ center: Vector2, radius: float }]
var player_territories: Array[Dictionary] = []


func _ready() -> void:
	if GameState.owned_cards.is_empty():
		GameState.start_new_run()
	_setup_sky_and_lighting()
	_setup_camera()
	_setup_world()
	_setup_hud()
	if not entities.is_empty():
		_select_entity(entities[0])


func _process(delta: float) -> void:
	GameState.tick_crisis_clock(delta)
	_update_weather_visuals(delta)
	_tick_economy(delta)
	_tick_legions(delta)
	if placing_building != "" and _build_ghost != null:
		_update_build_ghost()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and placing_building != "":
			cancel_build_mode()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if placing_building != "":
				_try_place_at_mouse(mb.position)
			else:
				_pick_entity_under_mouse(mb.position)


func _setup_sky_and_lighting() -> void:
	_world_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color(0.24, 0.42, 0.68, 1.0)
	_sky_mat.sky_horizon_color = Color(0.68, 0.78, 0.86, 1.0)
	_sky_mat.ground_bottom_color = Color(0.16, 0.22, 0.18, 1.0)
	_sky_mat.ground_horizon_color = Color(0.55, 0.64, 0.68, 1.0)
	sky.sky_material = _sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.76, 0.84, 1.0)
	env.fog_density = 0.0085
	_world_env.environment = env
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-44.0, -32.0, 0.0)
	_sun.light_color = Color(1.0, 0.94, 0.84, 1.0)
	_sun.light_energy = 1.65
	_sun.shadow_enabled = true
	add_child(_sun)

	_weather_particles = CPUParticles3D.new()
	_weather_particles.position = Vector3(0.0, 12.0, 0.0)
	_weather_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_weather_particles.emission_box_extents = Vector3(18.0, 1.0, 18.0)
	_weather_particles.amount = 90
	_weather_particles.lifetime = 3.8
	_weather_particles.gravity = Vector3(-0.6, -1.8, 0.5)
	var pm := SphereMesh.new()
	pm.radius = 0.045
	pm.height = 0.09
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.albedo_color = Color(0.95, 0.96, 1.0, 0.55)
	pm.material = pmat
	_weather_particles.mesh = pm
	add_child(_weather_particles)


func _setup_camera() -> void:
	_cam_rig = Node3D.new()
	_cam_rig.name = "StrategyCameraRig"
	_cam_rig.set_script(load("res://scripts/world/strategy_camera.gd"))
	add_child(_cam_rig)


func _setup_world() -> void:
	_terrain = ManorTerrainBuilder.new(GameState.map_seed)
	add_child(_terrain.build_terrain_mesh_instance())
	add_child(_terrain.build_water_plane())
	add_child(_terrain.build_forest_multimesh(GameState.map_seed))

	_borders_root = Node3D.new()
	_borders_root.name = "TerritoryBorders"
	add_child(_borders_root)

	_entities_root = Node3D.new()
	_entities_root.name = "WorldEntities"
	add_child(_entities_root)

	# 选中高亮光环
	_selection_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.05
	torus.outer_radius = 1.22
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(0.98, 0.78, 0.24, 1.0)
	torus.material = smat
	_selection_ring.mesh = torus
	add_child(_selection_ring)

	# 玩家初始领地（庄园主谷地）
	_add_player_territory(Vector2(0.0, 0.0), 9.5)

	# 玩家主城方舟 + 初期贸易驿站
	_spawn_building(Vector2(0.0, 0.0), "human_camp", "player")
	_spawn_building(Vector2(-3.2, 2.2), "trade_depot", "player")

	# 2 处野生随机敌对守矿点（西侧富煤矿 + 东侧生物沼泽）
	_spawn_wild_outpost(Vector2(-13.0, 4.0), "wild_mech", 65)
	_spawn_wild_outpost(Vector2(14.0, -5.0), "wild_hive", 65)

	# 北方高地敌方 AI 主城
	var ai_pos := Vector2(0.0, -19.0)
	var ai_y := _terrain.get_height(ai_pos.x, ai_pos.y)
	var cit := _load_glb_instance("bldg_enemy_citadel")
	cit.position = Vector3(ai_pos.x, ai_y, ai_pos.y)
	cit.scale = Vector3(1.55, 1.55, 1.55)
	_entities_root.add_child(cit)
	_borders_root.add_child(_terrain.build_territory_ring(ai_pos, 6.5, Color(0.92, 0.25, 0.25, 0.55)))
	entities.append({
		"id": "enemy_citadel",
		"pos": Vector3(ai_pos.x, ai_y, ai_pos.y),
		"owner": "ai",
		"building": "enemy_citadel",
		"level": 1,
		"mutated": false,
		"wild_enemy": "",
		"wild_power": 0,
		"enemy_hp": 180,
		"node": cit
	})


func _add_player_territory(center: Vector2, radius: float) -> void:
	player_territories.append({"center": center, "radius": radius})
	_borders_root.add_child(_terrain.build_territory_ring(center, radius, Color(0.96, 0.78, 0.28, 0.52)))


func _spawn_wild_outpost(pos2: Vector2, kind: String, power: int) -> void:
	var y := _terrain.get_height(pos2.x, pos2.y)
	var model := "unit_mech" if kind == "wild_mech" else "unit_swarm"
	var u := _load_glb_instance(model)
	u.position = Vector3(pos2.x, y, pos2.y)
	u.scale = Vector3(1.45, 1.45, 1.45)
	_entities_root.add_child(u)
	var ring_col := Color(0.95, 0.52, 0.18, 0.52) if kind == "wild_mech" else Color(0.72, 0.28, 0.92, 0.55)
	var ring := _terrain.build_territory_ring(pos2, 4.8, ring_col)
	_borders_root.add_child(ring)
	entities.append({
		"id": kind,
		"pos": Vector3(pos2.x, y, pos2.y),
		"owner": "wild",
		"building": "",
		"level": 1,
		"mutated": false,
		"wild_enemy": kind,
		"wild_power": power,
		"enemy_hp": 0,
		"node": u,
		"ring": ring
	})


func _spawn_building(pos2: Vector2, bldg: String, owner: String) -> Dictionary:
	var y := _terrain.get_height(pos2.x, pos2.y)
	var node := _load_glb_instance(_building_model_name(bldg, false))
	node.position = Vector3(pos2.x, y, pos2.y)
	node.scale = Vector3(1.35, 1.35, 1.35) if bldg == "human_camp" else Vector3(1.20, 1.20, 1.20)
	_entities_root.add_child(node)
	var ent := {
		"id": "%s_%d" % [bldg, entities.size()],
		"pos": Vector3(pos2.x, y, pos2.y),
		"owner": owner,
		"building": bldg,
		"level": 1,
		"mutated": false,
		"wild_enemy": "",
		"wild_power": 0,
		"enemy_hp": 0,
		"node": node
	}
	entities.append(ent)
	return ent


func _setup_hud() -> void:
	var hud := Control.new()
	hud.name = "GameHUD"
	hud.set_script(load("res://scripts/ui/game_hud.gd"))
	var canvas := CanvasLayer.new()
	canvas.name = "HUDLayer"
	canvas.add_child(hud)
	add_child(canvas)
	hud.bind_world(self)


func _load_glb_instance(model_name: String) -> Node3D:
	var path := "res://assets/models/%s.glb" % model_name
	if not _model_cache.has(path) and ResourceLoader.exists(path):
		_model_cache[path] = load(path)
	var packed: PackedScene = _model_cache.get(path, null)
	return packed.instantiate() as Node3D if packed else Node3D.new()


func _building_model_name(bldg: String, mutated: bool) -> String:
	if mutated:
		return "bldg_hybrid_furnace"
	match bldg:
		"human_camp": return "bldg_ark_hub"
		"trade_depot": return "bldg_trade_depot"
		"coal_mine", "tech_armory", "exo_foundry", "mech_foundry", "orbital_cannon":
			return "bldg_coal_furnace"
		"bio_hatchery", "swarm_armory", "brood_hive", "leviathan_spire":
			return "bldg_bio_hive"
		_: return "bldg_trade_depot"


# ==================== 自由选址建造（庄园领主手感） ====================
func start_build_mode(bldg_type: String) -> void:
	if not GameState.is_building_unlocked(bldg_type):
		GameState.add_log("需先在底部抽到对应建筑蓝图卡，才会解锁建造权！", "warn")
		return
	cancel_build_mode()
	placing_building = bldg_type
	_build_ghost = _load_glb_instance(_building_model_name(bldg_type, false))
	_build_ghost.scale = Vector3(1.22, 1.22, 1.22)
	add_child(_build_ghost)
	build_mode_changed.emit(bldg_type)
	GameState.add_log("建造模式：在金色领地圈内左键点击平地落位「%s」（右键取消）。" % bldg_cn(bldg_type), "info")


func cancel_build_mode() -> void:
	placing_building = ""
	if _build_ghost != null:
		_build_ghost.queue_free()
		_build_ghost = null
	build_mode_changed.emit("")


func _raycast_ground(screen_pos: Vector2) -> Vector3:
	var cam: Camera3D = _cam_rig.get_camera()
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.001:
		return Vector3.ZERO
	var t := -origin.y / dir.y
	if t <= 0.0:
		return Vector3.ZERO
	var hit := origin + dir * t
	hit.y = _terrain.get_height(hit.x, hit.z)
	return hit


func _update_build_ghost() -> void:
	var hit := _raycast_ground(get_viewport().get_mouse_position())
	_build_ghost.position = hit + Vector3(0.0, 0.08, 0.0)


func _is_in_player_territory(p2: Vector2) -> bool:
	for t in player_territories:
		if p2.distance_to(t["center"]) <= float(t["radius"]):
			return true
	return false


func _try_place_at_mouse(screen_pos: Vector2) -> void:
	var hit := _raycast_ground(screen_pos)
	var p2 := Vector2(hit.x, hit.z)
	if not _is_in_player_territory(p2):
		GameState.add_log("超出领地范围！请建在金色领地圈内，或先清剿野怪扩张领地。", "warn")
		return
	if hit.y < ManorTerrainBuilder.WATER_LEVEL + 0.15:
		GameState.add_log("无法直接建在河水中，请选择岸边平地。", "warn")
		return
	for e in entities:
		if Vector2(e["pos"].x, e["pos"].z).distance_to(p2) < 2.2:
			GameState.add_log("离现有建筑太近，请留出道路空间。", "warn")
			return

	var build_cost := {"wood": 35.0}
	if placing_building == "bio_hatchery" or placing_building == "brood_hive":
		build_cost = {"biomass": 20.0, "wood": 20.0}
	if not GameState.spend(build_cost, 25.0):
		GameState.add_log("建造资源不足（需 25 贸易金币 + 对应基础资源）。", "warn")
		return

	var new_ent := _spawn_building(p2, placing_building, "player")
	var cid := GameState.get_building_card_id(placing_building)
	var race := String(CardDatabase.get_card(cid).get("race", "neutral"))
	if race == "tech":
		GameState.add_evolution_weight(16.0, 0.0)
	elif race == "swarm":
		GameState.add_evolution_weight(0.0, 16.0)

	GameState.add_log("施工落成！已建造「%s」。" % bldg_cn(placing_building), "good")
	cancel_build_mode()
	_select_entity(new_ent)


func _pick_entity_under_mouse(screen_pos: Vector2) -> void:
	var hit := _raycast_ground(screen_pos)
	var p2 := Vector2(hit.x, hit.z)
	var best: Dictionary = {}
	var best_d := 2.8
	for e in entities:
		var d := Vector2(e["pos"].x, e["pos"].z).distance_to(p2)
		if d < best_d:
			best_d = d
			best = e
	if not best.is_empty():
		_select_entity(best)


func _select_entity(ent: Dictionary) -> void:
	selected_entity = ent
	_selection_ring.position = ent["pos"] + Vector3(0.0, 0.14, 0.0)
	entity_selected.emit(ent)


func upgrade_selected_building() -> bool:
	if selected_entity.is_empty() or selected_entity["owner"] != "player":
		return false
	var bldg: String = selected_entity["building"]
	if bldg == "" or bldg == "human_camp":
		return false
	var cid := GameState.get_building_card_id(bldg)
	var card: Dictionary = CardDatabase.get_card(cid)
	var target_lvl: int = selected_entity["level"] + 1
	if GameState.get_card_star(cid) < target_lvl:
		GameState.add_log("双轨门槛未达标：需在底部卡池凑齐 3 张「%s」合至 %d 星！" % [card["name"], target_lvl], "warn")
		return false
	if not GameState.spend(card.get("upgrade_res", {}), float(card.get("upgrade_gold", 110))):
		GameState.add_log("实体升级资源不足！需贸易金币与对应矿产（可走黑市进口）。", "warn")
		return false

	selected_entity["level"] = target_lvl
	var vn: Node3D = selected_entity["node"]
	if vn:
		vn.scale = vn.scale * 1.20
	var race := String(card.get("race", "neutral"))
	if race == "tech":
		GameState.add_evolution_weight(18.0, 0.0)
	elif race == "swarm":
		GameState.add_evolution_weight(0.0, 18.0)

	GameState.add_log("★ 双轨实体升级成功！「%s」晋升 Lv.%d！" % [bldg_cn(bldg), target_lvl], "gold")
	entity_selected.emit(selected_entity)
	return true


func mutate_selected_building() -> bool:
	if selected_entity.is_empty() or selected_entity["owner"] != "player" or selected_entity["mutated"]:
		return false
	if selected_entity["building"] == "human_camp":
		return false
	if not GameState.spend({"biomass": 25.0, "coal": 20.0}, 55.0):
		GameState.add_log("原地异化改造需：55 贸易金币 + 25 生物质 + 20 煤炭。", "warn")
		return false

	selected_entity["mutated"] = true
	var old_n: Node3D = selected_entity["node"]
	var old_sc := old_n.scale if old_n else Vector3(1.2, 1.2, 1.2)
	if old_n:
		old_n.queue_free()
	var hyb := _load_glb_instance("bldg_hybrid_furnace")
	hyb.position = selected_entity["pos"]
	hyb.scale = old_sc * 1.08
	_entities_root.add_child(hyb)
	selected_entity["node"] = hyb

	GameState.add_evolution_weight(14.0, 18.0)
	GameState.add_log("⚡ 原地异化改造完成！融合为「生物热能熔炉」，迈向科技虫族！", "gold")
	entity_selected.emit(selected_entity)
	return true


func dispatch_legion_to_selected(body_race: String, weapon_id: String) -> bool:
	if selected_entity.is_empty():
		return false
	var is_wild: bool = (selected_entity["owner"] == "wild" and selected_entity["wild_enemy"] != "")
	var is_ai: bool = (selected_entity["owner"] == "ai" and selected_entity["building"] == "enemy_citadel")
	if not is_wild and not is_ai:
		GameState.add_log("请先在地图上点击选中「西侧机甲煤矿」「东侧虫穴沼泽」或「北方敌方主城」再出征！", "warn")
		return false

	if weapon_id != "basic_spear":
		if GameState.weapons.get(weapon_id, 0) <= 0:
			GameState.add_log("武器库存不足，请先在武器工坊锻造「%s」。" % GameState.weapon_cn(weapon_id), "warn")
			return false
		GameState.weapons[weapon_id] -= 1
		GameState.weapons_changed.emit()

	if not GameState.spend({"food": 25.0}, 30.0):
		GameState.add_log("出征补给不足（需 30 金币 + 25 粮食）。", "warn")
		return false

	var power := 52.0 + (20.0 if body_race == "tech" else 16.0)
	match weapon_id:
		"steam_rifle": power += 28.0
		"acid_blade": power += 34.0
		"exo_cannon": power += 58.0

	var is_hybrid := (body_race == "swarm" and (weapon_id == "exo_cannon" or weapon_id == "steam_rifle")) or (body_race == "tech" and weapon_id == "acid_blade")
	if is_hybrid and GameState.civ_type == "tech_swarm":
		power *= 1.28
	if GameState.civ_stage >= 3:
		power *= 1.35
	if is_wild and selected_entity["wild_enemy"] == "wild_mech" and weapon_id == "acid_blade":
		power *= 1.35
	elif is_wild and selected_entity["wild_enemy"] == "wild_hive" and (weapon_id == "exo_cannon" or weapon_id == "steam_rifle"):
		power *= 1.35

	var model_key := "unit_techzerg" if is_hybrid else ("unit_swarm" if body_race == "swarm" else "unit_mech")
	var unit := _load_glb_instance(model_key)
	var start_pos := Vector3(0.0, _terrain.get_height(0.0, 0.0) + 0.1, 0.0)
	var end_pos: Vector3 = selected_entity["pos"]
	unit.position = start_pos
	unit.scale = Vector3(1.25, 1.25, 1.25)
	unit.look_at(end_pos, Vector3.UP)
	_entities_root.add_child(unit)

	_active_legions.append({
		"node": unit, "start": start_pos, "end": end_pos,
		"t": 0.0, "target": selected_entity, "power": power, "hybrid": is_hybrid
	})
	GameState.add_log("⚔ %s 携「%s」出征（战力 %d）！" % ["混装机械虫群" if is_hybrid else "精锐军团", GameState.weapon_cn(weapon_id), int(power)], "info")
	return true


func _tick_legions(delta: float) -> void:
	for i in range(_active_legions.size() - 1, -1, -1):
		var lg: Dictionary = _active_legions[i]
		lg["t"] += delta * 0.42
		var t: float = minf(1.0, lg["t"])
		var p: Vector3 = (lg["start"] as Vector3).lerp(lg["end"] as Vector3, t)
		p.y = _terrain.get_height(p.x, p.z) + 0.12
		(lg["node"] as Node3D).position = p
		if t >= 1.0:
			_resolve_battle(lg["target"], lg["power"], lg["hybrid"])
			(lg["node"] as Node3D).queue_free()
			_active_legions.remove_at(i)


func _resolve_battle(ent: Dictionary, power: float, is_hybrid: bool) -> void:
	if ent["owner"] == "wild":
		if power >= float(ent["wild_power"]):
			var kind: String = ent["wild_enemy"]
			ent["owner"] = "player"
			ent["wild_enemy"] = ""
			ent["wild_power"] = 0
			if ent["node"]: (ent["node"] as Node3D).queue_free(); ent["node"] = null
			if ent.has("ring") and ent["ring"]: (ent["ring"] as Node3D).queue_free()
			var p2 := Vector2(ent["pos"].x, ent["pos"].z)
			_add_player_territory(p2, 5.5)
			var loot_race := "tech" if kind == "wild_mech" else "swarm"
			GameState.grant_card(CardDatabase.roll_loot_card(loot_race), true)
			GameState.add_resources({"gold": 75.0, "coal": 45.0 if loot_race == "tech" else 0.0, "biomass": 50.0 if loot_race == "swarm" else 0.0})
			GameState.add_log("⚔ 占领高产矿区！领地已扩张，并缴获种族蓝图与 +75 金币！", "gold")
		else:
			ent["wild_power"] = max(15, int(ent["wild_power"] - power * 0.55))
			GameState.add_log("守矿野怪残余战力 %d，请配强力武器再战！" % ent["wild_power"], "warn")
	elif ent["owner"] == "ai":
		ent["enemy_hp"] = max(0, int(ent["enemy_hp"] - power))
		if ent["enemy_hp"] <= 0:
			ent["owner"] = "player"
			if ent["node"]: (ent["node"] as Node3D).queue_free()
			GameState.trigger_victory("你的「%s」成功攻占敌对文明核心主城！%s" % [
				GameState.civ_title, "跨族火炮虫群立下首功！" if is_hybrid else "纯种终极军团横扫边陲！"
			])
		else:
			GameState.add_resources({"gold": 45.0})
			GameState.add_log("⚔ 敌方主城耐久降至 %d（缴获 +45 金币）！" % ent["enemy_hp"], "good")

	if ent == selected_entity:
		entity_selected.emit(ent)


func _tick_economy(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished:
		return
	_income_accum += delta
	if _income_accum < 2.0:
		return
	_income_accum = 0.0
	var df := 4.0; var dw := 4.0; var dc := 1.0; var db := 1.0; var dg := 6.0
	for e in entities:
		if e["owner"] != "player":
			continue
		var mult := 1.8 if e["level"] >= 2 else 1.0
		match e["building"]:
			"coal_mine", "exo_foundry", "mech_foundry": dc += 5.5 * mult
			"bio_hatchery", "brood_hive": db += 5.5 * mult
			"trade_depot": dg += 11.0 * mult
			"orbital_cannon", "leviathan_spire": dg += 15.0
		if e["mutated"]:
			dc += 3.5; db += 3.5
	if GameState.active_crisis_id == "blizzard":
		df = maxf(0.0, df - 3.0)
	elif GameState.active_crisis_id == "spores" and (GameState.civ_type == "pure_swarm" or GameState.civ_type == "tech_swarm"):
		db += 6.0
	GameState.add_resources({"food": df, "wood": dw, "coal": dc, "biomass": db, "gold": dg})


func _update_weather_visuals(delta: float) -> void:
	var env := _world_env.environment
	var t_top := Color(0.24, 0.42, 0.68, 1.0)
	var t_hor := Color(0.68, 0.78, 0.86, 1.0)
	var t_sun := Color(1.0, 0.94, 0.84, 1.0)
	if GameState.active_crisis_id == "spores":
		t_top = Color(0.32, 0.08, 0.18, 1.0)
		t_hor = Color(0.58, 0.18, 0.28, 1.0)
		t_sun = Color(0.95, 0.44, 0.56, 1.0)
	elif GameState.active_crisis_id == "blizzard":
		t_top = Color(0.18, 0.28, 0.40, 1.0)
		t_hor = Color(0.55, 0.68, 0.80, 1.0)
		t_sun = Color(0.72, 0.86, 1.0, 1.0)
	_sky_mat.sky_top_color = _sky_mat.sky_top_color.lerp(t_top, delta * 2.0)
	_sky_mat.sky_horizon_color = _sky_mat.sky_horizon_color.lerp(t_hor, delta * 2.0)
	env.fog_light_color = env.fog_light_color.lerp(t_hor, delta * 2.0)
	_sun.light_color = _sun.light_color.lerp(t_sun, delta * 2.0)


func bldg_cn(b: String) -> String:
	match b:
		"human_camp": return "开拓方舟主城"
		"trade_depot": return "边陲贸易驿站"
		"coal_mine": return "蒸汽采煤熔炉"
		"bio_hatchery": return "异星孵化菌毯"
		"tech_armory": return "科技兵工厂"
		"swarm_armory": return "生物武器巢"
		"exo_foundry": return "外骨骼火炮工坊 (T3)"
		"brood_hive": return "狂暴基因母巢 (T3)"
		"mech_foundry": return "脉冲机甲厂 (T4)"
		"orbital_cannon": return "轨道星炮奇迹 (T5)"
		"leviathan_spire": return "利维坦母巢 (T5)"
		"enemy_citadel": return "敌方 AI 核心主城"
		_: return "空地"
