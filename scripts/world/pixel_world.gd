extends Node2D
## 256x256 庄园领主风格 2.5D 连续无缝手绘地貌世界：随机种子大陆 + 可见实体劳工与商队 + 怪物猎杀居民与防御 + 常备军团 RTS 战斗

signal entity_selected(entity: Dictionary)
signal minimap_updated(tex: ImageTexture)
signal camera_view_changed(uv_rect: Rect2)

const MAP_W := 256
const MAP_H := 256
const TILE_PX := 32
const TILE_SIZE := 32

const T_DEEP_WATER := 0
const T_FRESH_WATER := 1
const T_SPRING := 2
const T_MEADOW := 3
const T_FERTILE := 4
const T_FOREST := 5
const T_COAL := 6
const T_SWAMP := 7
const T_MOUNTAIN := 8
const T_ROAD := 9

const MAX_STANDING_ARMY := 14
const ATTACK_RANGE := 160.0
const AGGRO_RANGE := 240.0
const MILITARY_BUILDINGS := [
	"bio_hatchery", "brood_hive",
	"tech_armory", "swarm_armory", "exo_foundry",
	"mech_foundry", "leviathan_spire"
]

var _terrain_rect: ColorRect
var _terrain_mat: ShaderMaterial
var _splat_img: Image
var _water_img: Image
var _overlay: Node2D
var _ysort: Node2D
var _pin_layer: Node2D
var _cam: Camera2D
var _weather_tint: CanvasModulate
var _weather_particles: CPUParticles2D
var _ghost_sprite: Sprite2D
var _ghost_preview_lbl: Label
var _light_tex: Texture2D
var _shadow_tex: Texture2D
var _building_lights: Array[Dictionary] = []
var _cloud_shadows: Array[Dictionary] = []
var _chimney_accum: float = 0.0
var _light_flicker_t: float = 0.0

var tile_grid: PackedByteArray = PackedByteArray()
var entities: Array[Dictionary] = []
var player_territories: Array[Dictionary] = []
var resource_pins: Array[Dictionary] = []
var show_resource_lens: bool = false
var selected_entity: Dictionary = {}
var placing_building: String = ""
var _home_px: Vector2 = Vector2(MAP_W * TILE_PX * 0.5, MAP_H * TILE_PX * 0.5)

# 实体劳工与贸易商队
var _workers: Array[Dictionary] = []
var _idle_townsfolk: Array[Dictionary] = []
var _pod_tex: ImageTexture
const WORKER_SCALE := Vector2(0.36, 0.36)
const CARAVAN_SCALE := Vector2(0.48, 0.48)
const WORKER_BASE_OFFSET_Y := -48.0
const CARAVAN_BASE_OFFSET_Y := -56.0

# 常备军团与实时弹道战斗
var _standing_units: Array[Dictionary] = []
var _army_selected: bool = false
var _march_marker_pos: Vector2 = Vector2.ZERO
var _march_marker_timer: float = 0.0
var _projectiles: Array[Dictionary] = []
var _supply_pods: Array[Dictionary] = []
var _army_ready_notified: bool = false
var _evolved_notified: bool = false
var _last_applied_weapon: String = ""
var _idle_army_warned: bool = false
var _house_water_accum: float = 0.0
var _orbital_cooldown: float = 0.0
var _orbital_beams: Array[Dictionary] = []
var _vfx_puffs: Array[Dictionary] = []
var _dying_corpses: Array[Dictionary] = []

# 兼容旧兵工厂远程出征 + AI袭扰 + 冲击波
var _active_legions: Array[Dictionary] = []
var _ai_raids: Array[Dictionary] = []
var _shockwaves: Array[Dictionary] = []
var _ai_raid_timer: float = 78.0
var _spores_riot_timer: float = 6.0
var _shake_strength: float = 0.0
var _tex_cache: Dictionary = {}
var _frames_cache: Dictionary = {}
var _dragging_cam: bool = false
var _right_press_pos: Vector2 = Vector2.ZERO
var _right_dragged: bool = false
var _zoom_target: float = 0.95
var _freeze_val: float = 0.0
var _minimap_img: Image
var _minimap_tex: ImageTexture


func _ready() -> void:
	if GameState.owned_cards.is_empty():
		GameState.start_new_run()
	_build_procedural_textures()
	_setup_layers()
	_generate_128_world()
	_setup_camera()
	_setup_hud()
	_connect_gamestate_signals()
	_sync_built_counts()
	_rebuild_minimap()
	if not entities.is_empty():
		_select_entity(entities[0])
	if GameState.has_method("set_army_count"):
		GameState.set_army_count(_standing_units.size())


func _connect_gamestate_signals() -> void:
	if GameState.has_signal("supply_drop_requested"):
		GameState.connect("supply_drop_requested", Callable(self, "_on_supply_drop_requested"))
	if GameState.has_signal("army_changed"):
		GameState.connect("army_changed", Callable(self, "_on_army_changed"))
	if GameState.has_signal("evolution_changed"):
		GameState.evolution_changed.connect(_on_evolution_changed)


func _on_army_changed(_count: int, weapon_id: String) -> void:
	if weapon_id != _last_applied_weapon:
		apply_army_weapon_visuals()


func _on_evolution_changed() -> void:
	_refresh_all_worker_sprites()
	var qs: Variant = GameState.get("quest_step")
	var is_step_3 := (typeof(qs) == TYPE_INT and int(qs) == 3)
	if not _evolved_notified and is_step_3 and (GameState.civ_stage >= 2 or GameState.civ_type != "human"):
		_evolved_notified = true
		_notify_quest("evolved")


func _notify_quest(event_id: String) -> void:
	if GameState.has_method("notify_quest_event"):
		GameState.notify_quest_event(event_id)


func _get_active_weapon() -> String:
	var w: Variant = GameState.get("active_army_weapon")
	if typeof(w) == TYPE_STRING and String(w) != "":
		return String(w)
	return "basic_spear"


func _get_morale_eff() -> float:
	var eff: Variant = GameState.get("morale_efficiency")
	if typeof(eff) == TYPE_FLOAT or typeof(eff) == TYPE_INT:
		return maxf(0.35, float(eff))
	return 1.0


func _get_day_hour() -> float:
	var h: Variant = GameState.get("day_hour")
	if typeof(h) == TYPE_FLOAT or typeof(h) == TYPE_INT:
		return float(h)
	return 8.0


func _is_night_time() -> bool:
	var n: Variant = GameState.get("is_night")
	if typeof(n) == TYPE_BOOL:
		return bool(n)
	return false


func _spawn_vfx_puff(pos: Vector2, vel: Vector2, r: float, col: Color, life: float) -> void:
	if _vfx_puffs.size() >= 96:
		_vfx_puffs.pop_front()
	_vfx_puffs.append({
		"pos": pos, "vel": vel, "r": r, "col": col, "life": life, "max_life": maxf(0.05, life)
	})


func _spawn_dying_corpse(sp: Node2D, pos: Vector2, puff_col: Color) -> void:
	if sp == null:
		return
	if sp is AnimatedSprite2D:
		_play_anim(sp as AnimatedSprite2D, "death")
	sp.rotation = 0.0
	for _k in range(5):
		_spawn_vfx_puff(
			pos + Vector2(randf_range(-10.0, 10.0), randf_range(-24.0, -4.0)),
			Vector2(randf_range(-26.0, 26.0), randf_range(-42.0, -14.0)),
			randf_range(4.0, 7.5), puff_col, randf_range(0.45, 0.80)
		)
	_dying_corpses.append({
		"node": sp,
		"pos": pos,
		"t": 0.0,
		"dur": 0.95,
	})


func _tick_vfx_and_corpses(delta: float) -> void:
	for i in range(_vfx_puffs.size() - 1, -1, -1):
		var pf: Dictionary = _vfx_puffs[i]
		pf["life"] = float(pf["life"]) - delta
		if float(pf["life"]) <= 0.0:
			_vfx_puffs.remove_at(i)
		else:
			pf["pos"] = (pf["pos"] as Vector2) + (pf["vel"] as Vector2) * delta
	for j in range(_dying_corpses.size() - 1, -1, -1):
		var cp: Dictionary = _dying_corpses[j]
		var sp: Node2D = cp["node"]
		cp["t"] = float(cp["t"]) + delta
		var ratio := clampf(float(cp["t"]) / maxf(0.1, float(cp["dur"])), 0.0, 1.0)
		if sp != null and is_instance_valid(sp):
			sp.rotation = 0.0
			sp.modulate = Color(0.86, 0.24, 0.22, 1.0 - ratio)
		if ratio >= 1.0:
			if sp != null and is_instance_valid(sp):
				sp.queue_free()
			_dying_corpses.remove_at(j)


func get_world_pixel_size() -> Vector2:
	return Vector2(float(MAP_W * TILE_PX), float(MAP_H * TILE_PX))


func _find_nearest_rest_pos(pos: Vector2) -> Vector2:
	var best := _home_px
	var best_d := 9999999.0
	for e in entities:
		if e["owner"] == "player" and String(e.get("task_type", "")) != "build":
			var b: String = String(e["building"])
			if b == "house" or b == "human_camp":
				var d := pos.distance_to(e["pos"] as Vector2)
				if d < best_d:
					best_d = d
					best = e["pos"] as Vector2
	return best + Vector2(randf_range(-26.0, 26.0), randf_range(12.0, 28.0))


func _find_nearest_safety_pos(pos: Vector2) -> Vector2:
	var best := _home_px
	var best_d := pos.distance_to(_home_px)
	for e in entities:
		if e["owner"] == "player" and String(e.get("task_type", "")) != "build":
			var b: String = String(e["building"])
			if b == "watchtower" or b == "human_camp":
				var d := pos.distance_to(e["pos"] as Vector2)
				if d < best_d:
					best_d = d
					best = e["pos"] as Vector2
	return best + Vector2(randf_range(-20.0, 20.0), randf_range(-16.0, 20.0))


func _find_nearest_living_resident(pos: Vector2, max_dist: float) -> Dictionary:
	var best_d := max_dist
	var best_res: Dictionary = {}
	for w in _workers:
		if bool(w.get("dead", false)) or float(w.get("hp", 45.0)) <= 0.0:
			continue
		if w.get("node", null) is Sprite2D:
			continue
		var d := pos.distance_to(w["pos"] as Vector2)
		if d < best_d:
			best_d = d
			best_res = w
	for tf in _idle_townsfolk:
		if bool(tf.get("dead", false)) or float(tf.get("hp", 45.0)) <= 0.0:
			continue
		var d2 := pos.distance_to(tf["pos"] as Vector2)
		if d2 < best_d:
			best_d = d2
			best_res = tf
	return best_res


func _damage_resident(res: Dictionary, dmg: float) -> void:
	if res.is_empty() or bool(res.get("dead", false)) or float(res.get("hp", 0.0)) <= 0.0:
		return
	var rpos: Vector2 = res["pos"]
	res["hp"] = float(res["hp"]) - dmg
	res["hurt_timer"] = 0.35
	res["flee_timer"] = 4.5
	res["flee_target"] = _find_nearest_safety_pos(rpos)
	for _s in range(3):
		_spawn_vfx_puff(rpos + Vector2(0, -16), Vector2(randf_range(-44, 44), randf_range(-40, 10)), 3.6, Color(1.0, 0.34, 0.28, 0.95), 0.25)
	_spawn_float_text(rpos + Vector2(0, -14), "-%d" % int(roundf(dmg)), Color(1.0, 0.32, 0.28))
	if float(res["hp"]) <= 0.0:
		res["hp"] = 0.0
		res["dead"] = true
		res["death_timer"] = 1.6
		var sp: Node2D = res.get("node", null)
		if sp is AnimatedSprite2D:
			_play_anim(sp as AnimatedSprite2D, "death")
		if GameState.has_method("on_resident_killed"):
			GameState.on_resident_killed(bool(res.get("busy", false)))
		else:
			if bool(res.get("busy", false)):
				_release_residents(1)
			if GameState.has_method("change_population"):
				GameState.change_population(-1)
			GameState.morale = maxf(0.0, GameState.morale - 4.0)
			GameState.add_log("⚠ 一名居民遭怪物袭击阵亡！民心 -4%", "warn")


func _get_idle_residents() -> int:
	if GameState.has_method("get_idle_residents"):
		return int(GameState.get_idle_residents())
	var pop_v: Variant = GameState.get("population")
	var cap_v: Variant = GameState.get("pop_cap")
	if typeof(pop_v) == TYPE_INT and typeof(cap_v) == TYPE_INT:
		return maxi(0, int(cap_v) - int(pop_v))
	return 2


func _assign_residents(n: int) -> bool:
	if n <= 0:
		return true
	if GameState.has_method("assign_residents"):
		return bool(GameState.assign_residents(n))
	return true


func _release_residents(n: int) -> void:
	if n <= 0:
		return
	if GameState.has_method("release_residents"):
		GameState.release_residents(n)


func _compute_built_counts() -> Dictionary:
	var counts: Dictionary = {}
	for e in entities:
		if e["owner"] != "player":
			continue
		if String(e.get("task_type", "")) == "build":
			continue
		var b: String = String(e["building"])
		if b != "":
			counts[b] = int(counts.get(b, 0)) + 1
	return counts


func _sync_built_counts() -> void:
	if GameState.has_method("set_built_counts"):
		GameState.set_built_counts(_compute_built_counts())


func _is_house_watered(pos: Vector2) -> bool:
	for e in entities:
		if e["owner"] != "player" or String(e.get("task_type", "")) == "build":
			continue
		var b: String = String(e["building"])
		if b == "well_tower" or b == "steam_pump":
			if pos.distance_to(e["pos"] as Vector2) <= 175.0:
				return true
	return false


func _has_nearby_steam_pump(pos: Vector2, rad_px: float = 200.0) -> bool:
	for e in entities:
		if e["owner"] == "player" and String(e["building"]) == "steam_pump" and String(e.get("task_type", "")) != "build":
			if pos.distance_to(e["pos"] as Vector2) <= rad_px:
				return true
	return false


func _tick_house_water(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished or delta <= 0.0:
		return
	_house_water_accum += delta
	if _house_water_accum < 10.0:
		return
	_house_water_accum = 0.0
	var morale_delta := 0.0
	for e in entities:
		if e["owner"] == "player" and String(e["building"]) == "house" and String(e.get("task_type", "")) != "build":
			if _is_house_watered(e["pos"] as Vector2):
				morale_delta += 1.5
			else:
				morale_delta -= 1.0
	if absf(morale_delta) > 0.01:
		GameState.morale = clampf(GameState.morale + morale_delta, 0.0, 100.0)
		GameState.resources_changed.emit()


func _process(delta: float) -> void:
	var sim_dt := delta * GameState.game_speed
	GameState.tick_crisis_clock(sim_dt)
	if GameState.has_method("tick_day_cycle"):
		GameState.tick_day_cycle(sim_dt)
	if GameState.has_method("tick_market"):
		GameState.tick_market(sim_dt)
	if GameState.has_method("tick_survival_upkeep"):
		GameState.tick_survival_upkeep(sim_dt)
	if _orbital_cooldown > 0.0:
		_orbital_cooldown = maxf(0.0, _orbital_cooldown - sim_dt)
	_tick_house_water(sim_dt)
	_tick_camera(delta)
	_tick_weather(delta)
	_tick_atmosphere_vfx(sim_dt, delta)
	_tick_construction(sim_dt)
	_tick_workers(sim_dt)
	_tick_army_spawning(sim_dt)
	_tick_wild_guardians(sim_dt)
	_tick_ai_citadels(sim_dt)
	_tick_watchtowers(sim_dt)
	_tick_standing_army(sim_dt)
	_tick_projectiles(sim_dt)
	_tick_legions(sim_dt)
	_tick_ai_raids(sim_dt)
	_tick_supply_pods(delta)
	_tick_orbital_beams(delta)
	_tick_vfx_and_corpses(delta)
	_tick_shockwaves(delta)
	_tick_resource_pins()
	if _march_marker_timer > 0.0:
		_march_marker_timer = maxf(0.0, _march_marker_timer - delta)
	if placing_building != "" and _ghost_sprite != null:
		var mpos := get_global_mouse_position()
		_ghost_sprite.global_position = mpos
		_update_build_preview(mpos)
	_overlay.queue_redraw()
	_emit_camera_uv()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_target = clampf(_zoom_target * 1.14, 0.28, 1.65)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_target = clampf(_zoom_target / 1.14, 0.28, 1.65)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if placing_building != "":
					cancel_build_mode()
				else:
					_right_press_pos = mb.position
					_right_dragged = false
					_dragging_cam = true
			else:
				_dragging_cam = false
				if not _right_dragged and placing_building == "" and _army_selected and not _standing_units.is_empty():
					_command_army_march(get_global_mouse_position())
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_cam = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var wpos := get_global_mouse_position()
			if placing_building != "":
				_try_place_building(wpos)
			else:
				_pick_entity_at(wpos)
	elif event is InputEventMouseMotion and _dragging_cam:
		var mm := event as InputEventMouseMotion
		if mm.position.distance_to(_right_press_pos) > 8.0:
			_right_dragged = true
		_cam.position -= mm.relative / _cam.zoom.x
		_clamp_camera()


func _build_procedural_textures() -> void:
	# 轨道补给空投舱精灵（28x36 黄铜装甲 + 发光指示带）；劳工与商队使用 8 张手绘 2.5D 透明 PNG！
	var pimg := Image.create(28, 36, false, Image.FORMAT_RGBA8)
	pimg.fill(Color(0, 0, 0, 0))
	for y in range(4, 30):
		var half_w := 9 if (y >= 10 and y <= 25) else (5 if y < 10 else 7)
		for x in range(14 - half_w, 14 + half_w):
			var col := Color(0.36, 0.42, 0.48, 1.0)
			if y >= 15 and y <= 18:
				col = Color(0.96, 0.78, 0.26, 1.0)
			elif x < 14 - half_w + 2 or x > 14 + half_w - 3:
				col = Color(0.22, 0.26, 0.30, 1.0)
			pimg.set_pixel(x, y, col)
	for y in range(30, 35):
		for x in range(11, 17):
			pimg.set_pixel(x, y, Color(1.0, 0.62, 0.18, 0.9))
	_pod_tex = ImageTexture.create_from_image(pimg)


func _add_sheet_anim(sf: SpriteFrames, tex: Texture2D, anim_name: String, indices: Array[int], cell_w: int, cell_h: int, fps: float, loop: bool) -> void:
	if not sf.has_animation(anim_name):
		sf.add_animation(anim_name)
	sf.set_animation_speed(anim_name, fps)
	sf.set_animation_loop(anim_name, loop)
	for idx in indices:
		var col := idx % 4
		var row := idx / 4
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(float(col * cell_w), float(row * cell_h), float(cell_w), float(cell_h))
		sf.add_frame(anim_name, at)


func _get_sheet_frames(sheet_name: String, cell_w: int, cell_h: int, is_worker: bool) -> SpriteFrames:
	var key := "%s_%dx%d_%s" % [sheet_name, cell_w, cell_h, "w" if is_worker else "u"]
	if _frames_cache.has(key):
		return _frames_cache[key] as SpriteFrames
	var path := "res://assets/sheets/%s.png" % sheet_name
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	if tex != null:
		if is_worker:
			_add_sheet_anim(sf, tex, "idle", [0], cell_w, cell_h, 2.0, true)
			_add_sheet_anim(sf, tex, "walk", [0, 1], cell_w, cell_h, 6.0, true)
			_add_sheet_anim(sf, tex, "run", [2, 0, 2, 1], cell_w, cell_h, 9.0, true)
			_add_sheet_anim(sf, tex, "work", [3, 4], cell_w, cell_h, 5.5, true)
			_add_sheet_anim(sf, tex, "sleep", [5], cell_w, cell_h, 2.0, true)
			_add_sheet_anim(sf, tex, "hurt", [6], cell_w, cell_h, 4.0, false)
			_add_sheet_anim(sf, tex, "death", [7], cell_w, cell_h, 4.0, false)
		else:
			_add_sheet_anim(sf, tex, "idle", [0], cell_w, cell_h, 2.0, true)
			_add_sheet_anim(sf, tex, "walk", [1, 2], cell_w, cell_h, 6.0, true)
			_add_sheet_anim(sf, tex, "run", [3, 1, 3, 2], cell_w, cell_h, 9.0, true)
			_add_sheet_anim(sf, tex, "attack", [4, 5], cell_w, cell_h, 7.0, true)
			_add_sheet_anim(sf, tex, "hurt", [6], cell_w, cell_h, 4.0, false)
			_add_sheet_anim(sf, tex, "death", [7], cell_w, cell_h, 4.0, false)
	_frames_cache[key] = sf
	return sf


func _get_worker_frames(race_key: String) -> SpriteFrames:
	match race_key:
		"pure_tech", "tech", "tech_swarm":
			return _get_sheet_frames("sheet_worker_tech", 128, 128, true)
		"pure_swarm", "swarm":
			return _get_sheet_frames("sheet_worker_swarm", 128, 128, true)
		_:
			return _get_sheet_frames("sheet_worker_human", 128, 128, true)


func _worker_tint_for_race(race_key: String) -> Color:
	return Color(0.92, 0.80, 1.0, 1.0) if race_key == "tech_swarm" else Color.WHITE


func _get_unit_frames(body_race: String, weapon_id: String, source_bldg: String = "") -> SpriteFrames:
	if source_bldg == "leviathan_spire":
		return _get_sheet_frames("sheet_unit_swarm", 144, 144, false)
	match _unit_sprite_for(body_race, weapon_id):
		"spr_unit_techzerg":
			return _get_sheet_frames("sheet_unit_techzerg", 144, 144, false)
		"spr_unit_swarm":
			return _get_sheet_frames("sheet_unit_swarm", 144, 144, false)
		_:
			return _get_sheet_frames("sheet_unit_mech", 144, 144, false)


func _play_anim(asp: AnimatedSprite2D, anim_name: String) -> void:
	if asp == null or asp.sprite_frames == null:
		return
	if not asp.sprite_frames.has_animation(anim_name):
		return
	if asp.animation != anim_name or not asp.is_playing():
		asp.play(anim_name)


func _get_worker_tex(race_key: String) -> Texture2D:
	match race_key:
		"pure_tech", "tech":
			return _load_sprite_tex("spr_worker_tech")
		"pure_swarm", "swarm":
			return _load_sprite_tex("spr_worker_swarm")
		"tech_swarm":
			return _load_sprite_tex("spr_worker_techzerg")
		_:
			return _load_sprite_tex("spr_worker_human")


func _get_caravan_tex(race_key: String) -> Texture2D:
	match race_key:
		"pure_tech", "tech":
			return _load_sprite_tex("spr_caravan_tech")
		"pure_swarm", "swarm":
			return _load_sprite_tex("spr_caravan_swarm")
		"tech_swarm":
			return _load_sprite_tex("spr_caravan_techzerg")
		_:
			return _load_sprite_tex("spr_caravan_human")


func _resolve_worker_race_for_building(ent: Dictionary) -> String:
	if not ent.is_empty():
		if bool(ent.get("mutated", false)):
			return "tech_swarm"
		match String(ent.get("building", "")):
			"coal_mine", "steam_pump", "tech_armory", "exo_foundry", "mech_foundry", "orbital_cannon":
				return "tech_swarm" if GameState.civ_type == "tech_swarm" else "pure_tech"
			"bio_hatchery", "swarm_armory", "brood_hive", "leviathan_spire":
				return "tech_swarm" if GameState.civ_type == "tech_swarm" else "pure_swarm"
	return GameState.civ_type


func _refresh_all_worker_sprites() -> void:
	for w in _workers:
		var sp: Node2D = w["node"]
		if sp == null:
			continue
		var ent := _find_entity_by_id(String(w["building_id"]))
		var new_race := _resolve_worker_race_for_building(ent)
		var old_race: String = String(w.get("race_key", "human"))
		if sp is Sprite2D:
			(sp as Sprite2D).texture = _get_caravan_tex(new_race)
		elif sp is AnimatedSprite2D:
			var asp := sp as AnimatedSprite2D
			var cur_anim := asp.animation
			asp.sprite_frames = _get_worker_frames(new_race)
			_play_anim(asp, cur_anim if cur_anim != "" else "walk")
			asp.modulate = _worker_tint_for_race(new_race)
		if new_race != old_race:
			w["race_key"] = new_race
			_pop_sprite(sp)
	var civ_race := GameState.civ_type
	for tf in _idle_townsfolk:
		var tsp: AnimatedSprite2D = tf["node"]
		if tsp == null:
			continue
		var old_r: String = String(tf.get("race_key", "human"))
		var cur_a := tsp.animation
		tsp.sprite_frames = _get_worker_frames(civ_race)
		_play_anim(tsp, cur_a if cur_a != "" else "idle")
		tsp.modulate = _worker_tint_for_race(civ_race)
		if civ_race != old_r:
			tf["race_key"] = civ_race
			_pop_sprite(tsp)


func _setup_layers() -> void:
	if ResourceLoader.exists("res://assets/ui/light_radial.png"):
		_light_tex = load("res://assets/ui/light_radial.png")
	if ResourceLoader.exists("res://assets/ui/ground_shadow.png"):
		_shadow_tex = load("res://assets/ui/ground_shadow.png")

	# Modern 2025 ACES Tonemapper + Subtle HDR Bloom Atmosphere
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.22
	env.glow_hdr_threshold = 0.92
	var we := WorldEnvironment.new()
	we.name = "ModernAtmosphere"
	we.environment = env
	add_child(we)

	_weather_tint = CanvasModulate.new()
	_weather_tint.color = Color(1.0, 0.98, 0.94, 1.0)
	add_child(_weather_tint)

	# 连续无缝庄园领主手绘地貌层
	_terrain_rect = ColorRect.new()
	_terrain_rect.name = "ManorSmoothTerrain"
	_terrain_rect.position = Vector2.ZERO
	_terrain_rect.size = Vector2(MAP_W * TILE_PX, MAP_H * TILE_PX)
	_terrain_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = load("res://assets/shaders/manor_terrain.gdshader")
	_terrain_mat.set_shader_parameter("tex_meadow", load("res://assets/terrain/tex_meadow.png"))
	_terrain_mat.set_shader_parameter("tex_water", load("res://assets/terrain/tex_water.png"))
	_terrain_mat.set_shader_parameter("tex_coal", load("res://assets/terrain/tex_coal_rock.png"))
	_terrain_mat.set_shader_parameter("tex_swamp", load("res://assets/terrain/tex_swamp.png"))
	_terrain_mat.set_shader_parameter("tex_road", load("res://assets/terrain/tex_dirt_road.png"))
	_terrain_mat.set_shader_parameter("tile_repeat", 56.0)
	_terrain_rect.material = _terrain_mat
	add_child(_terrain_rect)

	_ysort = Node2D.new()
	_ysort.name = "YSortEntities"
	_ysort.y_sort_enabled = true
	add_child(_ysort)

	# Overlay 置于 YSort 之上，让血条、弹道、行军绿标和云影始终清晰可见
	_overlay = Node2D.new()
	_overlay.name = "TerritoryOverlay"
	_overlay.z_index = 25
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	# 世界空间矿脉/地标紧凑微章层（默认 24x24 圆章，悬停或开启 🔍矿脉 时展开中文标签）
	_pin_layer = Node2D.new()
	_pin_layer.name = "ResourcePinLayer"
	_pin_layer.z_index = 32
	_pin_layer.visible = true
	add_child(_pin_layer)

	# 5 朵超大柔光漂移云影，缓慢滑过 8192x8192 大陆
	var world_w := float(MAP_W * TILE_PX)
	var world_h := float(MAP_H * TILE_PX)
	_cloud_shadows = [
		{"pos": Vector2(world_w * 0.25, world_h * 0.35), "vel": Vector2(18.0, 7.0), "rx": 380.0, "ry": 190.0},
		{"pos": Vector2(world_w * 0.52, world_h * 0.52), "vel": Vector2(14.0, 5.5), "rx": 440.0, "ry": 220.0},
		{"pos": Vector2(world_w * 0.72, world_h * 0.28), "vel": Vector2(21.0, 8.0), "rx": 340.0, "ry": 165.0},
		{"pos": Vector2(world_w * 0.38, world_h * 0.72), "vel": Vector2(16.0, 6.0), "rx": 400.0, "ry": 200.0},
		{"pos": Vector2(world_w * 0.78, world_h * 0.70), "vel": Vector2(19.0, 7.5), "rx": 360.0, "ry": 175.0},
	]

	_weather_particles = CPUParticles2D.new()
	_weather_particles.amount = 95
	_weather_particles.lifetime = 3.8
	_weather_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_weather_particles.emission_rect_extents = Vector2(760, 440)
	_weather_particles.gravity = Vector2(-20, 52)
	_weather_particles.scale_amount_min = 2.0
	_weather_particles.scale_amount_max = 3.8
	_weather_particles.color = Color(0.95, 0.96, 1.0, 0.28)
	_weather_particles.z_index = 35
	add_child(_weather_particles)


func _setup_camera() -> void:
	_cam = Camera2D.new()
	_cam.name = "WorldCamera"
	_cam.position = _home_px
	_cam.zoom = Vector2(_zoom_target, _zoom_target)
	_cam.position_smoothing_enabled = true
	_cam.position_smoothing_speed = 9.0
	add_child(_cam)


func _setup_hud() -> void:
	var hud := Control.new()
	hud.name = "GameHUD"
	hud.set_script(load("res://scripts/ui/game_hud.gd"))
	var cl := CanvasLayer.new()
	cl.name = "HUDLayer"
	cl.add_child(hud)
	add_child(cl)
	hud.bind_world(self)


func _generate_128_world() -> void:
	tile_grid.resize(MAP_W * MAP_H)
	_splat_img = Image.create(MAP_W, MAP_H, false, Image.FORMAT_RGBA8)
	_water_img = Image.create(MAP_W, MAP_H, false, Image.FORMAT_RGBA8)

	var seed_val: int = int(GameState.map_seed)
	if seed_val <= 0:
		seed_val = int(Time.get_ticks_usec() % 8999999) + 100000
		GameState.map_seed = seed_val
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var n_elev := FastNoiseLite.new()
	n_elev.seed = seed_val
	n_elev.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_elev.frequency = rng.randf_range(0.014, 0.022)
	n_elev.fractal_octaves = 4

	var n_moist := FastNoiseLite.new()
	n_moist.seed = seed_val ^ 0x5F3759DF
	n_moist.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_moist.frequency = rng.randf_range(0.018, 0.028)
	n_moist.fractal_octaves = 3

	var n_river := FastNoiseLite.new()
	n_river.seed = seed_val ^ 0x27D4EB2D
	n_river.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_river.frequency = rng.randf_range(0.011, 0.018)

	var n_min := FastNoiseLite.new()
	n_min.seed = seed_val ^ 0x165667B1
	n_min.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_min.frequency = rng.randf_range(0.042, 0.062)

	var ox_e := rng.randf_range(-5000.0, 5000.0)
	var oy_e := rng.randf_range(-5000.0, 5000.0)
	var ox_m := rng.randf_range(-5000.0, 5000.0)
	var oy_m := rng.randf_range(-5000.0, 5000.0)
	var elev_bias := rng.randf_range(-0.07, 0.08)
	var moist_bias := rng.randf_range(-0.07, 0.09)
	var continent_shape := rng.randi_range(0, 2)

	var center := Vector2(MAP_W * 0.5 + float(rng.randi_range(-10, 10)), MAP_H * 0.5 + float(rng.randi_range(-10, 10)))
	_home_px = center * float(TILE_PX)

	for y in range(MAP_H):
		for x in range(MAP_W):
			var dist_c := Vector2(x, y).distance_to(center)
			var elev := n_elev.get_noise_2d(float(x) + ox_e, float(y) + oy_e) + elev_bias
			var moist := n_moist.get_noise_2d(float(x) + ox_m, float(y) + oy_m) + moist_bias
			var riv := absf(n_river.get_noise_2d(float(x) + ox_e * 0.5, float(y) + oy_m * 0.5))
			var mineral := n_min.get_noise_2d(float(x) + ox_m * 0.4, float(y) + oy_e * 0.4)
			var edge := minf(minf(float(x), float(MAP_W - 1 - x)), minf(float(y), float(MAP_H - 1 - y)))
			if continent_shape == 1:
				elev -= (dist_c / float(MAP_W)) * 0.34
			elif continent_shape == 2:
				elev += sin((float(x) - float(y)) * 0.025) * 0.10

			var tid := T_MEADOW
			if edge < 6.0:
				tid = T_DEEP_WATER
			elif dist_c < 9.5:
				tid = T_FERTILE if moist > 0.04 else T_MEADOW
			else:
				if elev < -0.40:
					tid = T_DEEP_WATER
				elif riv < 0.036 or elev < -0.24:
					tid = T_FRESH_WATER
				elif elev > 0.48:
					tid = T_MOUNTAIN
				elif mineral > 0.42 and elev > 0.02:
					tid = T_COAL
				elif moist > 0.34 and elev < 0.18:
					tid = T_SWAMP
				elif moist > 0.18 and elev < 0.25 and mineral > 0.28:
					tid = T_SPRING
				elif moist > 0.06:
					tid = T_FOREST
				elif moist > -0.10:
					tid = T_FERTILE
				else:
					tid = T_MEADOW

			_set_tile(x, y, tid)

	# 1. 随机 2~4 座天然湖泊（分布在大陆外环）
	var lake_count := rng.randi_range(2, 4)
	for _lk in range(lake_count):
		var la := rng.randf() * TAU
		var lr := rng.randf_range(34.0, 96.0)
		var lcx := clampi(int(center.x + cos(la) * lr), 18, MAP_W - 19)
		var lcy := clampi(int(center.y + sin(la) * lr), 18, MAP_H - 19)
		var lrad := rng.randf_range(6.0, 12.0)
		for dy in range(-13, 14):
			for dx in range(-13, 14):
				var dl := Vector2(dx, dy).length()
				if dl <= lrad * 0.55:
					_set_tile(lcx + dx, lcy + dy, T_DEEP_WATER)
				elif dl <= lrad:
					_set_tile(lcx + dx, lcy + dy, T_FRESH_WATER)

	# 2. 随机 1~3 条蜿蜒淡水河流（其中主河必经初始领地边缘，方向随机旋转！）
	var base_ang := rng.randf() * TAU
	var river_count := rng.randi_range(1, 3)
	for rv_i in range(river_count):
		var r_ang := base_ang + float(rv_i) * (TAU / float(river_count)) + rng.randf_range(-0.35, 0.35)
		var r_dir := Vector2(cos(r_ang), sin(r_ang))
		var r_perp := Vector2(-r_dir.y, r_dir.x)
		var r_off := rng.randf_range(7.2, 8.8) if rv_i == 0 else rng.randf_range(28.0, 72.0)
		var r_freq := rng.randf_range(0.08, 0.18)
		var r_amp := rng.randf_range(2.5, 6.2)
		var r_origin := center + r_perp * r_off
		for step_i in range(-110, 111):
			var p := r_origin + r_dir * float(step_i) + r_perp * (sin(float(step_i) * r_freq) * r_amp)
			var rx := int(roundf(p.x))
			var ry := int(roundf(p.y))
			for w_i in range(-1, 2):
				_set_tile(rx + w_i, ry, T_FRESH_WATER)
				_set_tile(rx, ry + w_i, T_FRESH_WATER)

	# 3. 初始领地内按随机种子旋转布置：泉眼、浅层煤矿脉、湿润沼泽、起始松林
	var spring_dir := Vector2(-sin(base_ang), cos(base_ang))
	var coal_dir := -spring_dir.rotated(rng.randf_range(-0.55, 0.55))
	var swamp_dir := spring_dir.rotated(rng.randf_range(0.95, 1.55))
	var forest_dir := coal_dir.rotated(rng.randf_range(0.95, 1.55))

	var spring_tile := Vector2i(int(roundf(center.x + spring_dir.x * 5.2)), int(roundf(center.y + spring_dir.y * 5.2)))
	var coal_tile := Vector2i(int(roundf(center.x + coal_dir.x * 7.0)), int(roundf(center.y + coal_dir.y * 7.0)))
	var swamp_tile := Vector2i(int(roundf(center.x + swamp_dir.x * 6.8)), int(roundf(center.y + swamp_dir.y * 6.8)))
	var forest_tile := Vector2i(int(roundf(center.x + forest_dir.x * 6.5)), int(roundf(center.y + forest_dir.y * 6.5)))

	_set_tile(spring_tile.x, spring_tile.y, T_SPRING)
	for dy in range(-2, 2):
		for dx in range(-2, 2):
			_set_tile(coal_tile.x + dx, coal_tile.y + dy, T_COAL)
			_set_tile(forest_tile.x + dx, forest_tile.y + dy, T_FOREST)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			_set_tile(swamp_tile.x + dx, swamp_tile.y + dy, T_SWAMP)

	# 4. 乡间土路（沿主河垂直与平行方向自然延伸）
	var road_dir := Vector2(cos(base_ang), sin(base_ang))
	var road_perp := Vector2(-road_dir.y, road_dir.x)
	for d in range(-26, 27):
		var rp1 := center + road_perp * float(d) + road_dir * (sin(float(d) * 0.20) * 2.0)
		var rx1 := int(roundf(rp1.x)); var ry1 := int(roundf(rp1.y))
		if get_tile_id(rx1, ry1) != T_FRESH_WATER and get_tile_id(rx1, ry1) != T_DEEP_WATER:
			_set_tile(rx1, ry1, T_ROAD)
		var rp2 := center + road_dir * float(d) + road_perp * (sin(float(d) * 0.18) * 2.2)
		var rx2 := int(roundf(rp2.x)); var ry2 := int(roundf(rp2.y))
		if get_tile_id(rx2, ry2) != T_FRESH_WATER and get_tile_id(rx2, ry2) != T_DEEP_WATER:
			_set_tile(rx2, ry2, T_ROAD)

	# 5. 860 棵松林群落（共享 8 份交错相位 ShaderMaterial 池，保证 256×256 秒加载 + 60FPS！）
	var tree_tex := _load_sprite_tex("spr_pine_cluster")
	var sway_shader: Shader = load("res://assets/shaders/foliage_sway.gdshader") if ResourceLoader.exists("res://assets/shaders/foliage_sway.gdshader") else null
	var sway_pool: Array[ShaderMaterial] = []
	if sway_shader != null:
		for sm_i in range(8):
			var sm := ShaderMaterial.new()
			sm.shader = sway_shader
			sm.set_shader_parameter("phase", float(sm_i) * (TAU / 8.0))
			sm.set_shader_parameter("strength", 3.4 + float(sm_i % 3) * 0.8)
			sway_pool.append(sm)
	if tree_tex != null:
		var spawned_trees := 0
		for _attempt in range(1800):
			if spawned_trees >= 880:
				break
			var tx := rng.randi_range(8, MAP_W - 9)
			var ty := rng.randi_range(8, MAP_H - 9)
			if Vector2(tx, ty).distance_to(center) < 5.5:
				continue
			if get_tile_id(tx, ty) == T_FOREST:
				var tr := Sprite2D.new()
				tr.texture = tree_tex
				tr.position = Vector2(tx * TILE_PX + rng.randf_range(-10, 10), ty * TILE_PX + rng.randf_range(-10, 10))
				tr.offset = Vector2(0, -34)
				var sc := rng.randf_range(0.36, 0.56)
				tr.scale = Vector2(sc, sc)
				if not sway_pool.is_empty():
					tr.material = sway_pool[spawned_trees % sway_pool.size()]
				_ysort.add_child(tr)
				spawned_trees += 1

	# 6. 玩家初始领地与开荒庄园建筑（半径 360px）
	player_territories.append({"center": _home_px, "radius": 360.0})
	var hub_ent := _spawn_building(_home_px, "human_camp", "player")
	var depot_ent := _spawn_building(_home_px + Vector2(-115, 72), "trade_depot", "player")
	var well_ent := _spawn_building(_home_px + Vector2(110, -68), "well_tower", "player")

	# 世界空间初始资源矿脉紧凑圆章地标
	_add_resource_pin("starter_coal", Vector2(coal_tile) * float(TILE_PX), "初级煤矿脉", Color(0.72, 0.84, 1.0), "ic_coal")
	_add_resource_pin("starter_spring", Vector2(spring_tile) * float(TILE_PX), "地下泉眼", Color(0.36, 0.92, 1.0), "ic_water")
	_add_resource_pin("starter_swamp", Vector2(swamp_tile) * float(TILE_PX), "生物沼泽", Color(0.78, 0.52, 0.98), "ic_biomass")

	# 4 名初始忙碌劳工 + 1 辆贸易商队马车 + 2 名闲逛空闲居民
	_spawn_starter_workers(_home_px, hub_ent["id"])
	_spawn_trade_caravan(depot_ent)
	_spawn_building_worker(well_ent)
	_spawn_idle_townsfolk(_home_px, 2)

	# 7. 12 处高产资源野生守矿区（内环 2 处首屏边缘立即可见 + 中环 5 处 + 外环 5 处富矿！）
	var wild_rings := [
		[9.8, "wild_mech", 65, T_COAL, 0.0],
		[10.8, "wild_hive", 65, T_SWAMP, PI],
		[24.0, "wild_mech", 95, T_COAL, 0.5],
		[28.0, "wild_hive", 95, T_SWAMP, 1.8],
		[34.0, "wild_mech", 110, T_COAL, 3.1],
		[38.0, "wild_hive", 110, T_SWAMP, 4.3],
		[44.0, "wild_mech", 120, T_COAL, 5.4],
		[56.0, "wild_hive", 135, T_SWAMP, 0.9],
		[64.0, "wild_mech", 145, T_COAL, 2.2],
		[72.0, "wild_hive", 150, T_SWAMP, 3.6],
		[80.0, "wild_mech", 165, T_COAL, 4.9],
		[88.0, "wild_hive", 170, T_SWAMP, 6.0],
	]
	for ws in wild_rings:
		var rad_t := float(ws[0])
		var ang_t := base_ang + float(ws[4]) + rng.randf_range(-0.32, 0.32)
		var tc := Vector2i(
			clampi(int(roundf(center.x + cos(ang_t) * rad_t)), 14, MAP_W - 15),
			clampi(int(roundf(center.y + sin(ang_t) * rad_t)), 14, MAP_H - 15)
		)
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				if Vector2(dx, dy).length() <= 3.6:
					_set_tile(tc.x + dx, tc.y + dy, int(ws[3]))
		var wpos := Vector2(tc) * float(TILE_PX)
		var w_kind := String(ws[1])
		var w_id := _spawn_wild_guardian(wpos, w_kind, int(ws[2]))
		var pin_lbl := "富煤矿区 [机甲把守]" if w_kind == "wild_mech" else "高产沼泽 [虫巢把守]"
		var pin_col := Color(1.0, 0.70, 0.34) if w_kind == "wild_mech" else Color(0.84, 0.50, 0.98)
		_add_resource_pin(w_id, wpos, pin_lbl, pin_col, "ic_coal" if w_kind == "wild_mech" else "ic_biomass")

	# 8. 3 座远端敌方 AI 演化文明主城（距方舟 2200px–3100px，方向随种子完全随机！）
	var ai_base_ang := rng.randf() * TAU
	var ai_hps := [420, 480, 560]
	for idx in range(3):
		var a_ang := ai_base_ang + float(idx) * (TAU / 3.0) + rng.randf_range(-0.35, 0.35)
		var a_dist_tiles := rng.randf_range(69.0, 96.0)
		var ac := Vector2i(
			clampi(int(roundf(center.x + cos(a_ang) * a_dist_tiles)), 16, MAP_W - 17),
			clampi(int(roundf(center.y + sin(a_ang) * a_dist_tiles)), 16, MAP_H - 17)
		)
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				if Vector2(dx, dy).length() <= 4.0:
					_set_tile(ac.x + dx, ac.y + dy, T_ROAD if abs(dx) <= 1 and abs(dy) <= 1 else T_COAL)
		var apos := Vector2(ac) * float(TILE_PX)
		var a_id := _spawn_ai_citadel(apos, int(ai_hps[idx]), idx + 1)
		_add_resource_pin(a_id, apos, "敌方主城 #%d" % (idx + 1), Color(1.0, 0.38, 0.36), "ic_crisis")

	_upload_terrain_splatmaps()


func _set_tile(x: int, y: int, tid: int) -> void:
	if x < 0 or x >= MAP_W or y < 0 or y >= MAP_H:
		return
	tile_grid[y * MAP_W + x] = tid
	var sc := Color(0, 0, 0, 1)
	var wc := Color(0, 0, 0, 1)
	match tid:
		T_DEEP_WATER: wc.r = 1.0
		T_FRESH_WATER: wc.r = 0.85
		T_SPRING: wc.r = 0.90; wc.b = 1.0
		T_COAL: sc.r = 1.0
		T_SWAMP: sc.g = 1.0
		T_ROAD: sc.b = 1.0
		T_MOUNTAIN: sc.r = 0.8; wc.g = 1.0
	_splat_img.set_pixel(x, y, sc)
	_water_img.set_pixel(x, y, wc)


func _upload_terrain_splatmaps() -> void:
	_terrain_mat.set_shader_parameter("splat_tex", ImageTexture.create_from_image(_splat_img))
	_terrain_mat.set_shader_parameter("water_mask_tex", ImageTexture.create_from_image(_water_img))


func get_tile_id(x: int, y: int) -> int:
	if x < 0 or x >= MAP_W or y < 0 or y >= MAP_H:
		return T_DEEP_WATER
	return tile_grid[y * MAP_W + x]


func _find_nearest_tile_pos(origin: Vector2, target_ids: Array[int], max_rad_tiles: int) -> Vector2:
	var oc := Vector2i(int(origin.x / TILE_PX), int(origin.y / TILE_PX))
	var best_pos := origin + Vector2(randf_range(-110.0, 110.0), randf_range(-90.0, 90.0))
	var best_d2 := 99999999.0
	for r in range(1, max_rad_tiles + 1):
		var found_ring := false
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dy) != r:
					continue
				var tx := oc.x + dx
				var ty := oc.y + dy
				if target_ids.has(get_tile_id(tx, ty)):
					var cand := Vector2(tx * TILE_PX + 16.0, ty * TILE_PX + 16.0)
					var d2 := origin.distance_squared_to(cand)
					if d2 < best_d2:
						best_d2 = d2
						best_pos = cand
						found_ring = true
		if found_ring:
			return best_pos
	return best_pos


func _load_sprite_tex(fname: String) -> Texture2D:
	var path := "res://assets/sprites/%s.png" % fname
	if not ResourceLoader.exists(path):
		path = "res://assets/pixel/%s.png" % fname
	if not _tex_cache.has(path) and ResourceLoader.exists(path):
		_tex_cache[path] = load(path)
	return _tex_cache.get(path, null)


func _building_sprite_name(bldg: String, mutated: bool) -> String:
	if mutated:
		return "spr_hybrid_furnace"
	match bldg:
		"human_camp", "watchtower": return "spr_ark_hub"
		"house": return "spr_trade_depot"
		"well_tower", "steam_pump": return "spr_well_tower"
		"trade_depot": return "spr_trade_depot"
		"coal_mine", "tech_armory", "exo_foundry", "mech_foundry", "orbital_cannon":
			return "spr_coal_furnace"
		"bio_hatchery", "swarm_armory", "brood_hive", "leviathan_spire":
			return "spr_bio_hive"
		_: return "spr_trade_depot"


func _attach_contact_shadow(parent_sp: Sprite2D, footprint_scale: float = 1.0) -> void:
	if _shadow_tex == null or parent_sp == null:
		return
	var sh := Sprite2D.new()
	sh.texture = _shadow_tex
	sh.z_index = -1
	sh.position = Vector2(0, 12.0)
	var inv := 1.0 / maxf(0.25, parent_sp.scale.x)
	sh.scale = Vector2(footprint_scale * inv, footprint_scale * inv)
	sh.modulate = Color(1.0, 1.0, 1.0, 0.85)
	parent_sp.add_child(sh)


func _attach_building_light(ent: Dictionary) -> void:
	if _light_tex == null:
		return
	var sp: Node2D = ent.get("node", null)
	if sp == null:
		return
	var bldg: String = String(ent.get("building", ""))
	var is_mut := bool(ent.get("mutated", false))
	var col := Color(0, 0, 0, 0)
	var lscale := 1.7
	if is_mut:
		col = Color(0.95, 0.52, 0.92, 1.0)
		lscale = 1.9
	else:
		match bldg:
			"human_camp":
				col = Color(1.0, 0.78, 0.42, 1.0); lscale = 2.4
			"watchtower":
				col = Color(1.0, 0.80, 0.38, 1.0); lscale = 1.55
			"coal_mine", "exo_foundry", "mech_foundry", "tech_armory", "orbital_cannon":
				col = Color(1.0, 0.54, 0.18, 1.0); lscale = 1.75
			"bio_hatchery", "brood_hive", "swarm_armory", "leviathan_spire":
				col = Color(0.54, 0.96, 0.58, 1.0); lscale = 1.75
			"enemy_citadel":
				col = Color(1.0, 0.24, 0.22, 1.0); lscale = 2.5
			_:
				return
	var existing: Variant = ent.get("light_node", null)
	if existing != null and is_instance_valid(existing):
		var lt_ex := existing as PointLight2D
		lt_ex.color = col
		lt_ex.texture_scale = lscale
		return
	var lt := PointLight2D.new()
	lt.texture = _light_tex
	lt.blend_mode = Light2D.BLEND_MODE_ADD
	lt.color = col
	lt.energy = 0.45
	lt.texture_scale = lscale
	lt.position = Vector2(0, -32.0)
	sp.add_child(lt)
	ent["light_node"] = lt
	_building_lights.append({"light": lt, "phase": randf_range(0.0, TAU)})


func _add_resource_pin(pin_id: String, world_pos: Vector2, title: String, accent: Color, icon_name: String = "ic_lens") -> void:
	if _pin_layer == null:
		return
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	row.position = world_pos + Vector2(-12.0, 22.0)

	# 1. 24x24 紧凑半透明黑曜石圆形微章（不遮挡建筑屋顶！）
	var medal := PanelContainer.new()
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medal.custom_minimum_size = Vector2(24, 24)
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color(0.06, 0.08, 0.11, 0.80)
	msb.border_color = Color(0.76, 0.64, 0.40, 0.72)
	msb.set_border_width_all(1)
	msb.set_corner_radius_all(12)
	msb.content_margin_left = 3
	msb.content_margin_right = 3
	msb.content_margin_top = 3
	msb.content_margin_bottom = 3
	medal.add_theme_stylebox_override("panel", msb)

	var icon_rect := TextureRect.new()
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.custom_minimum_size = Vector2(16, 16)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var ipath := "res://assets/ui/icons/%s.png" % icon_name
	if ResourceLoader.exists(ipath):
		icon_rect.texture = load(ipath)
	medal.add_child(icon_rect)
	row.add_child(medal)

	# 2. 11px 紧凑中文地标标签（仅在悬停或开启「矿脉」透镜时展开！）
	var lbl_panel := PanelContainer.new()
	lbl_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_panel.visible = show_resource_lens
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color(0.068, 0.082, 0.108, 0.86)
	lsb.border_color = Color(accent.r, accent.g, accent.b, 0.82)
	lsb.set_border_width_all(1)
	lsb.set_corner_radius_all(5)
	lsb.content_margin_left = 6
	lsb.content_margin_right = 6
	lsb.content_margin_top = 2
	lsb.content_margin_bottom = 2
	lbl_panel.add_theme_stylebox_override("panel", lsb)

	var lbl := Label.new()
	lbl.text = title
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", accent)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl_panel.add_child(lbl)
	row.add_child(lbl_panel)

	_pin_layer.add_child(row)
	resource_pins.append({
		"id": pin_id, "pos": world_pos, "title": title, "color": accent,
		"row": row, "lbl_panel": lbl_panel, "label": lbl, "style": lsb
	})


func _tick_resource_pins() -> void:
	if resource_pins.is_empty():
		return
	var mpos := get_global_mouse_position()
	for p in resource_pins:
		var lp: Control = p.get("lbl_panel", null)
		if lp != null and is_instance_valid(lp):
			lp.visible = show_resource_lens or mpos.distance_to(p["pos"] as Vector2) <= 56.0


func _update_resource_pin(pin_id: String, new_title: String, new_col: Color) -> void:
	for p in resource_pins:
		if String(p["id"]) == pin_id:
			p["title"] = new_title
			p["color"] = new_col
			var lbl: Label = p["label"]
			var sb: StyleBoxFlat = p["style"]
			if lbl != null and is_instance_valid(lbl):
				lbl.text = new_title
				lbl.add_theme_color_override("font_color", new_col)
			if sb != null:
				sb.border_color = Color(new_col.r, new_col.g, new_col.b, 0.85)
			return


func toggle_resource_lens() -> bool:
	show_resource_lens = not show_resource_lens
	_tick_resource_pins()
	GameState.add_log("矿脉地标文字已展开" if show_resource_lens else "矿脉地标已切换为紧凑圆章模式（悬停显示详情）", "info")
	return show_resource_lens


func _spawn_building(pos: Vector2, bldg: String, owner: String, build_time: float = 0.0) -> Dictionary:
	var sp := Sprite2D.new()
	sp.texture = _load_sprite_tex(_building_sprite_name(bldg, false))
	sp.position = pos
	sp.offset = Vector2(0, -48)
	var sc := 0.72 if bldg == "human_camp" else (0.40 if bldg == "watchtower" else (0.44 if bldg == "house" else 0.56))
	sp.scale = Vector2(sc, sc)
	if build_time > 0.0:
		sp.modulate = Color(0.75, 0.72, 0.65, 0.55)
	elif bldg == "house":
		sp.modulate = Color(1.0, 0.94, 0.84, 1.0)
	elif bldg == "watchtower":
		sp.modulate = Color(0.86, 0.84, 0.90, 1.0)
	_attach_contact_shadow(sp, 1.15 if bldg == "human_camp" else (0.68 if bldg == "watchtower" else (0.72 if bldg == "house" else 0.92)))
	_ysort.add_child(sp)
	var ent := {
		"id": "%s_%d" % [bldg, entities.size()],
		"pos": pos, "owner": owner, "building": bldg,
		"level": 1, "mutated": false,
		"wild_enemy": "", "wild_power": 0, "wild_hp": 0.0, "wild_max_hp": 0.0,
		"enemy_hp": 0, "enemy_max_hp": 0,
		"node": sp,
		"task_type": "build" if build_time > 0.0 else "",
		"task_elapsed": 0.0,
		"task_duration": build_time,
		"builders_arrived": build_time <= 0.0,
		"base_scale": sc,
		"spawn_timer": 0.0,
	}
	entities.append(ent)
	if build_time <= 0.0:
		_attach_building_light(ent)
		if bldg == "bio_hatchery" or bldg == "brood_hive":
			_corrupt_nearby_water(pos, 3)
			_upload_terrain_splatmaps()
	return ent


# ==============================================================================
# 1. 实体劳工与商队物流系统（彻底告别空气凭空涨数字！）
# ==============================================================================

func _spawn_starter_workers(home_px: Vector2, hub_id: String) -> void:
	var roles := [
		["wood", 6.0, "food", 2.0, [T_FOREST], Color(0.74, 0.52, 0.30), Vector2(-34, -18)],
		["water", 6.0, "", 0.0, [T_FRESH_WATER, T_SPRING], Color(0.28, 0.84, 0.98), Vector2(38, -14)],
		["food", 7.0, "", 0.0, [T_FERTILE, T_MEADOW], Color(0.46, 0.88, 0.44), Vector2(28, 28)],
		["coal", 5.0, "biomass", 2.0, [T_COAL, T_SWAMP], Color(0.62, 0.76, 0.96), Vector2(-28, 30)],
	]
	for r in roles:
		var tiles: Array[int] = []
		for t in r[4]:
			tiles.append(int(t))
		var start_p := home_px + (r[6] as Vector2)
		var gpos := _find_nearest_tile_pos(home_px, tiles, 12)
		_create_worker_agent(start_p, home_px, gpos, String(r[0]), float(r[1]), String(r[2]), float(r[3]), r[5] as Color, hub_id, false)


func _spawn_trade_caravan(depot_ent: Dictionary) -> void:
	var dpos: Vector2 = depot_ent["pos"]
	var road_end := _find_nearest_tile_pos(dpos + Vector2(-290.0, 0.0), [T_ROAD, T_MEADOW], 8)
	_create_worker_agent(dpos + Vector2(-24, 16), dpos, road_end, "gold", 35.0, "", 0.0, Color(0.98, 0.80, 0.24), String(depot_ent["id"]), true)


func _spawn_idle_townsfolk(origin: Vector2, count: int) -> void:
	var rk := GameState.civ_type
	for _i in range(count):
		var start_p := origin + Vector2(randf_range(-56.0, 56.0), randf_range(-42.0, 48.0))
		var sp := AnimatedSprite2D.new()
		sp.sprite_frames = _get_worker_frames(rk)
		sp.position = start_p
		sp.offset = Vector2(0, WORKER_BASE_OFFSET_Y)
		sp.scale = WORKER_SCALE
		sp.modulate = _worker_tint_for_race(rk)
		_ysort.add_child(sp)
		_play_anim(sp, "idle")
		_idle_townsfolk.append({
			"node": sp,
			"pos": start_p,
			"home_pos": origin,
			"target_pos": start_p,
			"race_key": rk,
			"hp": 45.0,
			"max_hp": 45.0,
			"hurt_timer": 0.0,
			"flee_timer": 0.0,
			"flee_target": _home_px,
			"dead": false,
			"death_timer": 0.0,
			"busy": false,
			"stamina": randf_range(65.0, 100.0),
			"anim_state": "idle",
			"rest_timer": 0.0,
			"zzz_timer": randf_range(0.5, 2.0),
			"dust_timer": 0.0,
			"wait_timer": randf_range(0.5, 2.5),
			"bob": randf_range(0.0, TAU),
		})


func _consume_idle_townsfolk_sprite() -> Vector2:
	if not _idle_townsfolk.is_empty():
		var tf: Dictionary = _idle_townsfolk.pop_back()
		var p: Vector2 = tf["pos"]
		var sp: Node2D = tf["node"]
		if sp:
			sp.queue_free()
		return p
	return _home_px + Vector2(randf_range(-24.0, 24.0), randf_range(-16.0, 20.0))


func _spawn_builders_for_building(ent: Dictionary, count: int) -> void:
	var bldg: String = ent["building"]
	var bpos: Vector2 = ent["pos"]
	var n := maxi(1, count)
	var res_key := "wood"
	var amt := 5.0
	var carry_col := Color(0.84, 0.64, 0.40)
	var gather_pos := bpos
	var is_caravan := false
	var is_temp := (bldg == "house")
	match bldg:
		"well_tower", "steam_pump":
			res_key = "water"
			amt = 7.0 if bldg == "steam_pump" else 5.0
			carry_col = Color(0.28, 0.86, 1.0)
			gather_pos = _find_nearest_tile_pos(bpos, [T_FRESH_WATER, T_SPRING], 8)
		"coal_mine", "exo_foundry", "mech_foundry":
			res_key = "coal"
			amt = 6.0
			carry_col = Color(0.58, 0.76, 0.98)
			gather_pos = _find_nearest_tile_pos(bpos, [T_COAL], 10)
		"bio_hatchery", "brood_hive":
			res_key = "biomass"
			amt = 6.0
			carry_col = Color(0.76, 0.44, 0.98)
			gather_pos = _find_nearest_tile_pos(bpos, [T_SWAMP, T_FRESH_WATER], 10)
		"trade_depot":
			res_key = "gold"
			amt = 24.0
			carry_col = Color(0.98, 0.80, 0.24)
			gather_pos = _find_nearest_tile_pos(bpos + Vector2(-290.0, 0.0), [T_ROAD, T_MEADOW], 8)
			is_caravan = true
		"orbital_cannon", "leviathan_spire":
			res_key = "gold"
			amt = 28.0
			carry_col = Color(0.98, 0.82, 0.30)
			gather_pos = _find_nearest_tile_pos(bpos, [T_COAL, T_SWAMP, T_ROAD], 10)
			is_caravan = true
		"tech_armory", "swarm_armory", "watchtower":
			res_key = "forge"
			amt = 0.0
			carry_col = Color(0.96, 0.72, 0.28)
			gather_pos = bpos + Vector2(28.0, 18.0)

	var race_key := _resolve_worker_race_for_building(ent)
	for i in range(n):
		var start_p := _consume_idle_townsfolk_sprite()
		var sp := AnimatedSprite2D.new()
		sp.sprite_frames = _get_worker_frames(race_key)
		sp.position = start_p
		sp.offset = Vector2(0, WORKER_BASE_OFFSET_Y)
		sp.scale = WORKER_SCALE
		sp.modulate = _worker_tint_for_race(race_key)
		_ysort.add_child(sp)
		_play_anim(sp, "run")
		_workers.append({
			"node": sp,
			"pos": start_p,
			"home_pos": bpos,
			"gather_pos": gather_pos,
			"res_key": res_key,
			"amount": amt,
			"sec_key": "",
			"sec_amt": 0.0,
			"carry_color": carry_col,
			"building_id": String(ent["id"]),
			"race_key": race_key,
			"is_caravan": is_caravan and i == 0,
			"is_temp_builder": is_temp,
			"hp": 45.0,
			"max_hp": 45.0,
			"hurt_timer": 0.0,
			"flee_timer": 0.0,
			"flee_target": _home_px,
			"dead": false,
			"death_timer": 0.0,
			"busy": not is_temp,
			"state": "building_walk",
			"anim_state": "walk",
			"stamina": randf_range(75.0, 100.0),
			"rest_timer": 0.0,
			"rest_pos": bpos,
			"zzz_timer": 0.0,
			"dust_timer": 0.0,
			"gather_timer": 0.0,
			"speed": 74.0 if (is_caravan and i == 0) else randf_range(64.0, 78.0),
			"bob": randf_range(0.0, TAU),
			"orbit_angle": float(i) * PI,
		})


func _spawn_building_worker(ent: Dictionary) -> void:
	var bldg: String = ent["building"]
	var bpos: Vector2 = ent["pos"]
	match bldg:
		"house":
			var gpos := _find_nearest_tile_pos(bpos, [T_FERTILE, T_FOREST, T_MEADOW], 10)
			_create_worker_agent(bpos + Vector2(16, 14), bpos, gpos, "food", 6.0, "wood", 3.0, Color(0.52, 0.92, 0.48), String(ent["id"]), false)
		"well_tower", "steam_pump":
			var gpos := _find_nearest_tile_pos(bpos, [T_FRESH_WATER, T_SPRING], 8)
			_create_worker_agent(bpos + Vector2(18, 12), bpos, gpos, "water", 7.0 if bldg == "steam_pump" else 5.0, "", 0.0, Color(0.28, 0.86, 1.0), String(ent["id"]), false)
		"coal_mine", "exo_foundry", "mech_foundry":
			var gpos := _find_nearest_tile_pos(bpos, [T_COAL], 10)
			_create_worker_agent(bpos + Vector2(-18, 16), bpos, gpos, "coal", 6.0, "", 0.0, Color(0.58, 0.76, 0.98), String(ent["id"]), false)
		"bio_hatchery", "brood_hive":
			var gpos := _find_nearest_tile_pos(bpos, [T_SWAMP, T_FRESH_WATER], 10)
			_create_worker_agent(bpos + Vector2(20, 14), bpos, gpos, "biomass", 6.0, "", 0.0, Color(0.76, 0.44, 0.98), String(ent["id"]), false)
		"trade_depot":
			_spawn_trade_caravan(ent)
		"orbital_cannon", "leviathan_spire":
			var gpos := _find_nearest_tile_pos(bpos, [T_COAL, T_SWAMP, T_ROAD], 10)
			_create_worker_agent(bpos + Vector2(0, 22), bpos, gpos, "gold", 28.0, "", 0.0, Color(0.98, 0.82, 0.30), String(ent["id"]), true)


func _create_worker_agent(start_pos: Vector2, home_pos: Vector2, gather_pos: Vector2, res_key: String, amount: float, sec_key: String, sec_amt: float, carry_col: Color, bldg_id: String, is_caravan: bool) -> void:
	var ent := _find_entity_by_id(bldg_id)
	var race_key := _resolve_worker_race_for_building(ent)
	var node_sp: Node2D
	if is_caravan:
		var csp := Sprite2D.new()
		csp.texture = _get_caravan_tex(race_key)
		csp.position = start_pos
		csp.offset = Vector2(0, CARAVAN_BASE_OFFSET_Y)
		csp.scale = CARAVAN_SCALE
		_ysort.add_child(csp)
		node_sp = csp
	else:
		var wsp := AnimatedSprite2D.new()
		wsp.sprite_frames = _get_worker_frames(race_key)
		wsp.position = start_pos
		wsp.offset = Vector2(0, WORKER_BASE_OFFSET_Y)
		wsp.scale = WORKER_SCALE
		wsp.modulate = _worker_tint_for_race(race_key)
		_ysort.add_child(wsp)
		_play_anim(wsp, "walk")
		node_sp = wsp
	_workers.append({
		"node": node_sp,
		"pos": start_pos,
		"home_pos": home_pos,
		"gather_pos": gather_pos,
		"res_key": res_key,
		"amount": amount,
		"sec_key": sec_key,
		"sec_amt": sec_amt,
		"carry_color": carry_col,
		"building_id": bldg_id,
		"race_key": race_key,
		"is_caravan": is_caravan,
		"hp": 45.0,
		"max_hp": 45.0,
		"hurt_timer": 0.0,
		"flee_timer": 0.0,
		"flee_target": _home_px,
		"dead": false,
		"death_timer": 0.0,
		"busy": true,
		"state": "to_res",
		"anim_state": "walk",
		"stamina": randf_range(65.0, 100.0),
		"rest_timer": 0.0,
		"rest_pos": home_pos,
		"zzz_timer": 0.0,
		"dust_timer": 0.0,
		"gather_timer": 0.0,
		"speed": 74.0 if is_caravan else randf_range(64.0, 78.0),
		"bob": randf_range(0.0, TAU),
	})


func _find_entity_by_id(eid: String) -> Dictionary:
	for e in entities:
		if String(e["id"]) == eid:
			return e
	return {}


func _compute_delivery_multiplier(w: Dictionary) -> float:
	var mult := 1.0
	var is_blizz := GameState.active_crisis_id == "blizzard"
	var is_spores := GameState.active_crisis_id == "spores"
	var ent := _find_entity_by_id(String(w["building_id"]))
	if not ent.is_empty():
		var bldg: String = ent["building"]
		var pos: Vector2 = ent["pos"]
		if int(ent["level"]) >= 2:
			mult *= 1.65
		if bldg == "coal_mine" or bldg == "exo_foundry" or bldg == "mech_foundry":
			if _has_nearby_tile(pos, [T_COAL], 5):
				mult *= 1.6
			if _has_nearby_tile(pos, [T_FRESH_WATER, T_SPRING], 4) and not is_blizz:
				mult *= 1.25
			if _has_nearby_steam_pump(pos, 200.0):
				mult *= 1.40
		elif bldg == "well_tower":
			if _has_nearby_tile(pos, [T_FRESH_WATER, T_SPRING], 4):
				mult *= 1.6
			if is_blizz:
				mult *= 0.55
		elif bldg == "steam_pump":
			if _has_nearby_tile(pos, [T_FRESH_WATER, T_SPRING], 4):
				mult *= 1.8
		elif bldg == "bio_hatchery" or bldg == "brood_hive":
			if _has_nearby_tile(pos, [T_SWAMP, T_FRESH_WATER], 4):
				mult *= 1.6
			if is_spores:
				mult *= 1.45
	if is_blizz and String(w["res_key"]) == "food":
		mult *= 0.65
	return mult


func _res_popup_icon(k: String) -> String:
	match k:
		"wood": return "🪵"
		"coal": return "⛏"
		"water": return "💧"
		"biomass": return "🧬"
		"food": return "🌾"
		"gold": return "💰"
		_: return ""


func _res_popup_color(k: String) -> Color:
	match k:
		"wood": return Color(0.84, 0.64, 0.40)
		"coal": return Color(0.62, 0.78, 0.98)
		"water": return Color(0.32, 0.88, 1.0)
		"biomass": return Color(0.82, 0.46, 0.98)
		"food": return Color(0.52, 0.92, 0.48)
		"gold": return Color(1.0, 0.84, 0.28)
		_: return Color.WHITE


func _sleep_bubble_for_race(rk: String) -> Array:
	match rk:
		"pure_tech", "tech":
			return ["⚡充能", Color(1.0, 0.84, 0.36)]
		"pure_swarm", "swarm", "tech_swarm":
			return ["🧬休眠", Color(0.66, 0.96, 0.62)]
		_:
			return ["Zzz", Color(0.84, 0.90, 1.0)]


func _tick_workers(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished or delta <= 0.0:
		return
	var morale_eff := _get_morale_eff()
	var is_night := _is_night_time()

	# 1. 空闲居民：受伤逃跑 / 阵亡淡出 / 昼间漫步 / 夜间小憩自愈
	for ti in range(_idle_townsfolk.size() - 1, -1, -1):
		var tf: Dictionary = _idle_townsfolk[ti]
		var tsp: AnimatedSprite2D = tf["node"]
		if tsp == null:
			_idle_townsfolk.remove_at(ti)
			continue
		if bool(tf.get("dead", false)):
			tf["death_timer"] = float(tf.get("death_timer", 0.0)) - delta
			tsp.rotation = 0.0
			_play_anim(tsp, "death")
			tsp.modulate = Color(0.86, 0.24, 0.22, clampf(float(tf["death_timer"]) / 1.6, 0.0, 1.0))
			if float(tf["death_timer"]) <= 0.0:
				tsp.queue_free()
				_idle_townsfolk.remove_at(ti)
			continue

		var tpos: Vector2 = tf["pos"]
		var rk_tf: String = String(tf.get("race_key", "human"))
		var base_tint := _worker_tint_for_race(rk_tf)
		tf["hurt_timer"] = maxf(0.0, float(tf.get("hurt_timer", 0.0)) - delta)
		tf["flee_timer"] = maxf(0.0, float(tf.get("flee_timer", 0.0)) - delta)
		tsp.rotation = 0.0
		tsp.scale = WORKER_SCALE
		tsp.offset.y = WORKER_BASE_OFFSET_Y

		if float(tf["flee_timer"]) > 0.0:
			var ftgt: Vector2 = tf.get("flee_target", _home_px) as Vector2
			var fdiff := ftgt - tpos
			if fdiff.length() > 14.0:
				tpos += fdiff.normalized() * 112.0 * delta
				tf["pos"] = tpos
				tsp.flip_h = fdiff.x < 0.0
			tsp.position = tpos + (Vector2(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5)) if float(tf["hurt_timer"]) > 0.0 else Vector2.ZERO)
			if float(tf["hurt_timer"]) > 0.0:
				tsp.modulate = Color(1.0, 0.36, 0.34, 1.0)
				_play_anim(tsp, "hurt")
			else:
				tsp.modulate = base_tint
				_play_anim(tsp, "run")
			continue

		if is_night and rk_tf != "pure_swarm":
			tf["anim_state"] = "sleep"
			if float(tf.get("hp", 45.0)) < float(tf.get("max_hp", 45.0)):
				tf["hp"] = minf(float(tf["max_hp"]), float(tf["hp"]) + 3.0 * delta)
			tsp.position = tpos
			tsp.modulate = base_tint * Color(0.80, 0.82, 0.90, 0.94)
			_play_anim(tsp, "sleep")
			tf["zzz_timer"] = float(tf.get("zzz_timer", 0.0)) - delta
			if float(tf["zzz_timer"]) <= 0.0:
				tf["zzz_timer"] = randf_range(2.4, 3.6)
				var zb := _sleep_bubble_for_race(rk_tf)
				_spawn_float_text(tpos + Vector2(18, 22), String(zb[0]), zb[1] as Color)
			continue

		tsp.modulate = base_tint
		var tgt: Vector2 = tf["target_pos"]
		var tdiff := tgt - tpos
		if tdiff.length() <= 6.0:
			tf["anim_state"] = "idle"
			if float(tf.get("hp", 45.0)) < float(tf.get("max_hp", 45.0)):
				tf["hp"] = minf(float(tf["max_hp"]), float(tf["hp"]) + 3.0 * delta)
			tsp.position = tpos
			_play_anim(tsp, "idle")
			tf["wait_timer"] = float(tf["wait_timer"]) - delta
			if float(tf["wait_timer"]) <= 0.0:
				var hp: Vector2 = tf["home_pos"]
				tf["target_pos"] = hp + Vector2(randf_range(-85.0, 85.0), randf_range(-65.0, 65.0))
				tf["wait_timer"] = randf_range(1.4, 3.5)
		else:
			tf["anim_state"] = "walk"
			tpos += tdiff.normalized() * 38.0 * morale_eff * delta
			tf["pos"] = tpos
			tsp.flip_h = tdiff.x < 0.0
			tsp.position = tpos
			_play_anim(tsp, "walk")

	# 2. 忙碌劳工、施工队与贸易商队（含受击逃跑 / 阵亡淡出 / 真实多帧 AnimatedSprite2D）
	for i in range(_workers.size() - 1, -1, -1):
		var w: Dictionary = _workers[i]
		var sp: Node2D = w["node"]
		if sp == null:
			_workers.remove_at(i)
			continue
		if bool(w.get("dead", false)):
			w["death_timer"] = float(w.get("death_timer", 0.0)) - delta
			sp.rotation = 0.0
			if sp is AnimatedSprite2D:
				_play_anim(sp as AnimatedSprite2D, "death")
			sp.modulate = Color(0.86, 0.24, 0.22, clampf(float(w["death_timer"]) / 1.6, 0.0, 1.0))
			if float(w["death_timer"]) <= 0.0:
				sp.queue_free()
				_workers.remove_at(i)
			continue

		var pos: Vector2 = w["pos"]
		var state: String = w["state"]
		var spd: float = float(w["speed"]) * morale_eff
		var ent := _find_entity_by_id(String(w["building_id"]))
		if not ent.is_empty():
			if int(ent["level"]) >= 2:
				spd *= 1.25
			var eb: String = String(ent["building"])
			if (eb == "coal_mine" or eb == "exo_foundry" or eb == "mech_foundry") and _has_nearby_steam_pump(ent["pos"] as Vector2, 200.0):
				spd *= 1.40

		var rk_w: String = String(w.get("race_key", "human"))
		var is_cv := (sp is Sprite2D)
		var base_tint_w := _worker_tint_for_race(rk_w)
		w["hurt_timer"] = maxf(0.0, float(w.get("hurt_timer", 0.0)) - delta)
		w["flee_timer"] = maxf(0.0, float(w.get("flee_timer", 0.0)) - delta)

		if not is_cv and float(w["flee_timer"]) > 0.0:
			var wft: Vector2 = w.get("flee_target", _home_px) as Vector2
			var wfdiff := wft - pos
			if wfdiff.length() > 14.0:
				pos += wfdiff.normalized() * (spd * 1.5) * delta
				w["pos"] = pos
				if sp is AnimatedSprite2D:
					(sp as AnimatedSprite2D).flip_h = wfdiff.x < 0.0
			sp.position = pos + (Vector2(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5)) if float(w["hurt_timer"]) > 0.0 else Vector2.ZERO)
			sp.rotation = 0.0
			if sp is AnimatedSprite2D:
				var wasp := sp as AnimatedSprite2D
				wasp.scale = WORKER_SCALE
				wasp.offset.y = WORKER_BASE_OFFSET_Y
				if float(w["hurt_timer"]) > 0.0:
					wasp.modulate = Color(1.0, 0.36, 0.34, 1.0)
					_play_anim(wasp, "hurt")
				else:
					wasp.modulate = base_tint_w
					_play_anim(wasp, "run")
			continue

		if state == "building_walk":
			w["anim_state"] = "run"
			var site: Vector2 = w["home_pos"]
			var bdiff := site - pos
			if bdiff.length() <= 26.0:
				w["state"] = "building_work"
				w["anim_state"] = "work"
				if not ent.is_empty():
					ent["builders_arrived"] = true
			else:
				pos += bdiff.normalized() * (148.0 * morale_eff) * delta
				if sp is AnimatedSprite2D:
					(sp as AnimatedSprite2D).flip_h = bdiff.x < 0.0
		elif state == "building_work":
			w["anim_state"] = "work"
			if ent.is_empty() or String(ent.get("task_type", "")) != "build":
				if bool(w.get("is_temp_builder", false)):
					sp.queue_free()
					_workers.remove_at(i)
					_spawn_idle_townsfolk(_home_px, 1)
					continue
				if bool(w.get("is_caravan", false)):
					var crk := _resolve_worker_race_for_building(ent)
					w["race_key"] = crk
					sp.queue_free()
					var csp := Sprite2D.new()
					csp.texture = _get_caravan_tex(crk)
					csp.position = pos
					csp.offset = Vector2(0, CARAVAN_BASE_OFFSET_Y)
					csp.scale = CARAVAN_SCALE
					_ysort.add_child(csp)
					w["node"] = csp
					sp = csp
					is_cv = true
				if String(w["res_key"]) == "forge":
					w["state"] = "forging"
				else:
					w["state"] = "to_res"
			else:
				w["orbit_angle"] = float(w.get("orbit_angle", 0.0)) + delta * 1.8
				var oa: float = w["orbit_angle"]
				pos = (w["home_pos"] as Vector2) + Vector2(cos(oa) * 24.0, sin(oa) * 16.0)
				if sp is AnimatedSprite2D:
					(sp as AnimatedSprite2D).flip_h = sin(oa) > 0.0
		elif state == "forging":
			w["anim_state"] = "work"
			w["orbit_angle"] = float(w.get("orbit_angle", 0.0)) + delta * 0.8
			var fa: float = w["orbit_angle"]
			pos = (w["home_pos"] as Vector2) + Vector2(cos(fa) * 28.0, sin(fa) * 18.0)
			if sp is AnimatedSprite2D:
				(sp as AnimatedSprite2D).flip_h = sin(fa) > 0.0
		elif state == "to_rest":
			w["anim_state"] = "run"
			var rpos: Vector2 = w.get("rest_pos", w["home_pos"])
			var rdiff := rpos - pos
			if rdiff.length() <= 14.0:
				w["state"] = "sleep"
				w["anim_state"] = "sleep"
				w["rest_timer"] = 7.0
				w["zzz_timer"] = 0.6
			else:
				pos += rdiff.normalized() * (spd * 1.25) * delta
				if sp is AnimatedSprite2D:
					(sp as AnimatedSprite2D).flip_h = rdiff.x < 0.0
		elif state == "sleep":
			w["anim_state"] = "sleep"
			if float(w.get("hp", 45.0)) < float(w.get("max_hp", 45.0)):
				w["hp"] = minf(float(w["max_hp"]), float(w["hp"]) + 3.0 * delta)
			w["rest_timer"] = float(w.get("rest_timer", 0.0)) - delta
			w["zzz_timer"] = float(w.get("zzz_timer", 0.0)) - delta
			if float(w["zzz_timer"]) <= 0.0:
				w["zzz_timer"] = 2.2
				var zb2 := _sleep_bubble_for_race(rk_w)
				_spawn_float_text(pos + Vector2(18, 22), String(zb2[0]), zb2[1] as Color)
			if float(w["rest_timer"]) <= 0.0:
				w["stamina"] = 100.0
				w["state"] = "to_res"
				w["anim_state"] = "walk"
		elif state == "to_res":
			w["anim_state"] = "walk"
			var target: Vector2 = w["gather_pos"]
			var diff := target - pos
			if diff.length() <= 10.0:
				w["state"] = "gathering"
				w["anim_state"] = "work"
				w["gather_timer"] = 1.4 if not is_cv else 0.9
			else:
				pos += diff.normalized() * spd * delta
				if sp is AnimatedSprite2D:
					(sp as AnimatedSprite2D).flip_h = diff.x < 0.0
				elif sp is Sprite2D:
					(sp as Sprite2D).flip_h = diff.x < 0.0
		elif state == "gathering":
			w["anim_state"] = "work"
			w["gather_timer"] = float(w["gather_timer"]) - delta
			if float(w["gather_timer"]) <= 0.0:
				w["state"] = "returning"
				w["anim_state"] = "walk"
		elif state == "returning":
			w["anim_state"] = "walk"
			var home: Vector2 = w["home_pos"]
			var diff2 := home - pos
			if diff2.length() <= 16.0:
				if bool(w["is_caravan"]) and not ent.is_empty() and String(ent["building"]) == "trade_depot":
					var lvl_mult := 1.35 if int(ent["level"]) >= 2 else 1.0
					if float(GameState.resources.get("coal", 0.0)) >= 10.0:
						GameState.spend({"coal": 10.0}, 0.0)
						var earn_c := roundf(24.0 * lvl_mult)
						GameState.add_resources({"gold": earn_c})
						_spawn_float_text(home + Vector2(0, -10), "出口煤 +%d💰" % int(earn_c), _res_popup_color("gold"))
					elif float(GameState.resources.get("biomass", 0.0)) >= 10.0:
						GameState.spend({"biomass": 10.0}, 0.0)
						var earn_b := roundf(24.0 * lvl_mult)
						GameState.add_resources({"gold": earn_b})
						_spawn_float_text(home + Vector2(0, -10), "出口生物 +%d💰" % int(earn_b), _res_popup_color("gold"))
					elif float(GameState.resources.get("wood", 0.0)) >= 12.0:
						GameState.spend({"wood": 12.0}, 0.0)
						var earn_w := roundf(18.0 * lvl_mult)
						GameState.add_resources({"gold": earn_w})
						_spawn_float_text(home + Vector2(0, -10), "出口木 +%d💰" % int(earn_w), _res_popup_color("gold"))
					else:
						GameState.add_resources({"gold": 6.0})
						_spawn_float_text(home + Vector2(0, -10), "商税 +6💰", _res_popup_color("gold"))
				else:
					var mult := _compute_delivery_multiplier(w)
					var rk: String = w["res_key"]
					var amt := roundf(float(w["amount"]) * mult)
					var grant: Dictionary = {rk: amt}
					var sk: String = w["sec_key"]
					if sk != "" and float(w["sec_amt"]) > 0.0:
						grant[sk] = roundf(float(w["sec_amt"]) * mult)
					if not ent.is_empty() and bool(ent["mutated"]):
						grant["coal"] = float(grant.get("coal", 0.0)) + 4.0
						grant["biomass"] = float(grant.get("biomass", 0.0)) + 4.0
					GameState.add_resources(grant)
					_spawn_float_text(home + Vector2(randf_range(-18, 18), -8), "+%d%s" % [int(amt), _res_popup_icon(rk)], _res_popup_color(rk))

				var drain := 10.0 if rk_w == "pure_swarm" else 24.0
				w["stamina"] = maxf(0.0, float(w.get("stamina", 100.0)) - drain)
				var need_sleep := (not is_cv) and (float(w["stamina"]) <= 15.0 or (is_night and rk_w != "pure_swarm" and float(w["stamina"]) < 82.0))
				if need_sleep:
					w["rest_pos"] = _find_nearest_rest_pos(pos)
					w["state"] = "to_rest"
				else:
					w["state"] = "to_res"
			else:
				pos += diff2.normalized() * spd * delta
				if sp is AnimatedSprite2D:
					(sp as AnimatedSprite2D).flip_h = diff2.x < 0.0
				elif sp is Sprite2D:
					(sp as Sprite2D).flip_h = diff2.x < 0.0

		w["pos"] = pos
		sp.position = pos
		sp.rotation = 0.0
		var astate: String = String(w.get("anim_state", "walk"))
		w["dust_timer"] = float(w.get("dust_timer", 0.0)) - delta
		if sp is AnimatedSprite2D:
			var asp := sp as AnimatedSprite2D
			asp.scale = WORKER_SCALE
			asp.offset.y = WORKER_BASE_OFFSET_Y
			if astate == "sleep":
				asp.modulate = base_tint_w * Color(0.80, 0.82, 0.90, 0.94)
				_play_anim(asp, "sleep")
			elif astate == "work":
				asp.modulate = base_tint_w
				_play_anim(asp, "work")
				if float(w["dust_timer"]) <= 0.0:
					w["dust_timer"] = 0.36
					var spark_col: Color = w["carry_color"] as Color
					_spawn_vfx_puff(pos + Vector2(randf_range(-8, 8), -18), Vector2(randf_range(-24, 24), randf_range(-38, -14)), 3.2, spark_col, 0.38)
			elif astate == "run":
				asp.modulate = base_tint_w
				_play_anim(asp, "run")
				if float(w["dust_timer"]) <= 0.0:
					w["dust_timer"] = 0.32
					_spawn_vfx_puff(pos + Vector2(randf_range(-5, 5), 2), Vector2(randf_range(-10, 10), randf_range(-14, -4)), 3.5, Color(0.72, 0.66, 0.54, 0.52), 0.42)
			else:
				asp.modulate = base_tint_w
				_play_anim(asp, "walk")
				if float(w["dust_timer"]) <= 0.0:
					w["dust_timer"] = 0.48
					_spawn_vfx_puff(pos + Vector2(randf_range(-5, 5), 2), Vector2(randf_range(-10, 10), randf_range(-14, -4)), 3.0, Color(0.72, 0.66, 0.54, 0.48), 0.42)
		elif sp is Sprite2D:
			var csp2 := sp as Sprite2D
			w["bob"] = float(w["bob"]) + delta
			csp2.offset.y = CARAVAN_BASE_OFFSET_Y - absf(sin(float(w["bob"]) * 8.0)) * 1.4
			if float(w["dust_timer"]) <= 0.0:
				w["dust_timer"] = 0.46
				_spawn_vfx_puff(pos + Vector2(randf_range(-6, 6), 3), Vector2(randf_range(-10, 10), randf_range(-12, -4)), 4.4, Color(0.72, 0.66, 0.54, 0.48), 0.45)


# ==============================================================================
# 2. 常备实体军团孵化/训练 + 全选右键地图指挥 + 实时弹道战斗
# ==============================================================================

func _unit_sprite_for(body_race: String, weapon_id: String) -> String:
	var is_hybrid := (
		weapon_id == "exo_cannon"
		or (body_race == "swarm" and weapon_id == "steam_rifle")
		or (body_race == "tech" and weapon_id == "acid_blade")
	)
	if is_hybrid:
		return "spr_unit_techzerg"
	return "spr_unit_swarm" if body_race == "swarm" else "spr_unit_mech"


func _compute_unit_stats(body_race: String, weapon_id: String, source_bldg: String = "") -> Dictionary:
	var max_hp := 95.0 if body_race == "tech" else 82.0
	var atk := 16.0 if body_race == "tech" else 14.0
	var cd := 1.05 if body_race == "tech" else 0.88
	var sc := 0.42
	var regen := 0.0
	var blizz_immune := false
	var is_boss := false
	match source_bldg:
		"tech_armory":
			max_hp = 110.0; atk = 18.0; cd = 0.98; sc = 0.42
		"swarm_armory":
			max_hp = 95.0; atk = 20.0; cd = 0.85; sc = 0.42
		"bio_hatchery":
			max_hp = 75.0; atk = 12.0; cd = 0.90; sc = 0.38
		"exo_foundry":
			max_hp = 155.0; atk = 28.0; cd = 1.00; sc = 0.48
		"brood_hive":
			max_hp = 135.0; atk = 26.0; cd = 0.86; sc = 0.48; regen = 3.0
		"mech_foundry":
			max_hp = 240.0; atk = 44.0; cd = 1.05; sc = 0.62; blizz_immune = true
		"leviathan_spire":
			max_hp = 560.0; atk = 70.0; cd = 1.15; sc = 0.95; regen = 6.0; blizz_immune = true; is_boss = true
	match weapon_id:
		"steam_rifle":
			atk += 9.0
		"acid_blade":
			atk += 12.0
			cd *= 0.88
		"exo_cannon":
			atk += 22.0
			max_hp += 30.0
	var is_hybrid := (
		weapon_id == "exo_cannon"
		or (body_race == "swarm" and weapon_id == "steam_rifle")
		or (body_race == "tech" and weapon_id == "acid_blade")
	)
	if is_hybrid and GameState.civ_type == "tech_swarm":
		atk *= 1.25
	if GameState.civ_stage >= 3:
		atk *= 1.25
		max_hp *= 1.2
	return {
		"max_hp": max_hp, "atk": atk, "cd": cd, "hybrid": is_hybrid,
		"scale": sc, "regen": regen, "blizzard_immune": blizz_immune, "is_boss": is_boss
	}


func _has_alive_leviathan() -> bool:
	for u in _standing_units:
		if String(u.get("source_bldg", "")) == "leviathan_spire":
			return true
	return false


func _spawn_standing_unit(source_ent: Dictionary) -> bool:
	if _standing_units.size() >= MAX_STANDING_ARMY:
		return false
	var bldg: String = source_ent["building"]
	if bldg == "leviathan_spire" and _has_alive_leviathan():
		return false
	if _get_idle_residents() < 1:
		if not _idle_army_warned:
			_idle_army_warned = true
			GameState.add_log("⚠ 空闲居民不足，兵营暂停征兵！请建造「🏠开拓民居」增加空闲居民！", "warn")
		return false
	if not GameState.spend({"food": 15.0}, 10.0):
		return false
	if not _assign_residents(1):
		return false
	_idle_army_warned = false
	_consume_idle_townsfolk_sprite()

	var body_race := "swarm" if (bldg == "bio_hatchery" or bldg == "brood_hive" or bldg == "swarm_armory" or bldg == "leviathan_spire") else "tech"
	var target_w := _get_active_weapon()
	var unit_weapon := "basic_spear"
	if bldg != "leviathan_spire" and target_w != "basic_spear" and GameState.has_method("consume_weapon_for_unit") and GameState.consume_weapon_for_unit(target_w):
		unit_weapon = target_w
	var stats := _compute_unit_stats(body_race, unit_weapon, bldg)
	var angle := randf_range(0.0, TAU)
	var spawn_pos: Vector2 = (source_ent["pos"] as Vector2) + Vector2(cos(angle), sin(angle)) * randf_range(46.0, 74.0)

	var sp := AnimatedSprite2D.new()
	sp.sprite_frames = _get_unit_frames(body_race, unit_weapon, bldg)
	sp.position = spawn_pos
	sp.offset = Vector2(0, -60 if bool(stats["is_boss"]) else -58)
	var sc: float = float(stats["scale"])
	sp.scale = Vector2(sc, sc)
	if bool(stats["is_boss"]):
		sp.modulate = Color(1.0, 0.52, 0.86, 1.0)
	_ysort.add_child(sp)
	_play_anim(sp, "idle")
	_pop_sprite(sp)

	_standing_units.append({
		"node": sp,
		"pos": spawn_pos,
		"rally_pos": spawn_pos,
		"has_order": false,
		"body_race": body_race,
		"source_bldg": bldg,
		"weapon": unit_weapon,
		"source_id": String(source_ent["id"]),
		"hp": float(stats["max_hp"]),
		"max_hp": float(stats["max_hp"]),
		"atk": float(stats["atk"]),
		"atk_cd": float(stats["cd"]),
		"atk_timer": randf_range(0.1, 0.4),
		"regen": float(stats["regen"]),
		"blizzard_immune": bool(stats["blizzard_immune"]),
		"is_boss": bool(stats["is_boss"]),
		"is_hybrid": bool(stats["hybrid"]),
		"base_modulate": Color(1.0, 0.52, 0.86, 1.0) if bool(stats["is_boss"]) else Color.WHITE,
		"attack_timer": 0.0,
		"attack_dir": Vector2.RIGHT,
		"hurt_timer": 0.0,
		"speed": 96.0 if bool(stats["is_boss"]) else 118.0,
		"bob": randf_range(0.0, TAU),
	})
	var pop_txt := "👑 T5 利维坦巨兽降临!" if bldg == "leviathan_spire" else ("🤖 T4 脉冲机甲出厂!" if bldg == "mech_foundry" else ("⚔ 精锐部队就绪!" if body_race == "tech" else "🧬 异虫孵化!"))
	_spawn_float_text(spawn_pos, pop_txt, Color(0.96, 0.50, 0.96) if bool(stats["is_boss"]) else Color(0.58, 0.96, 0.62))
	_sync_army_count()
	return true


func _sync_army_count() -> void:
	if GameState.has_method("set_army_count"):
		GameState.set_army_count(_standing_units.size())
	if not _army_ready_notified and _standing_units.size() >= 3:
		_army_ready_notified = true
		_notify_quest("army_ready")


func _count_units_from_building(bldg_id: String) -> int:
	var c := 0
	for u in _standing_units:
		if String(u["source_id"]) == bldg_id:
			c += 1
	return c


func _tick_army_spawning(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished or delta <= 0.0:
		return
	if _standing_units.size() >= MAX_STANDING_ARMY:
		return
	for e in entities:
		if e["owner"] != "player" or String(e.get("task_type", "")) != "":
			continue
		var bldg: String = e["building"]
		if not MILITARY_BUILDINGS.has(bldg):
			continue
		var cap := 1 if bldg == "leviathan_spire" else ((3 if int(e["level"]) >= 2 else 2) if bldg == "mech_foundry" else (5 if int(e["level"]) >= 2 else 3))
		if _count_units_from_building(String(e["id"])) >= cap:
			continue
		e["spawn_timer"] = float(e.get("spawn_timer", 0.0)) - delta
		if float(e["spawn_timer"]) <= 0.0:
			var spawned := _spawn_standing_unit(e)
			e["spawn_timer"] = 6.0 if spawned else 2.5
			if _standing_units.size() >= MAX_STANDING_ARMY:
				break


func select_all_units() -> void:
	if _standing_units.is_empty():
		GameState.add_log("尚无常备军团！请先建造「蒸汽步枪工坊 / 异星孵化菌毯」训练部队。", "warn")
		return
	_army_selected = true
	AudioManager.play("horn", 0.08)
	for u in _standing_units:
		_pop_sprite(u["node"] as Node2D)
	GameState.add_log("⚔ 已全选 %d 只常备军团！右键点击地图任意位置或守矿野怪下达进攻指令！" % _standing_units.size(), "good")


func get_standing_army_count() -> int:
	return _standing_units.size()


func apply_army_weapon_visuals() -> void:
	var target_w := _get_active_weapon()
	_last_applied_weapon = target_w
	var armed_count := 0
	for u in _standing_units:
		var br: String = u["body_race"]
		var sb: String = String(u.get("source_bldg", ""))
		var cur_w: String = String(u.get("weapon", "basic_spear"))
		var upgraded := false
		if sb != "leviathan_spire" and cur_w != target_w and target_w != "basic_spear":
			if GameState.has_method("consume_weapon_for_unit") and GameState.consume_weapon_for_unit(target_w):
				cur_w = target_w
				u["weapon"] = cur_w
				upgraded = true
				armed_count += 1
		var stats := _compute_unit_stats(br, cur_w, sb)
		var old_max := maxf(1.0, float(u["max_hp"]))
		var hp_ratio := clampf(float(u["hp"]) / old_max, 0.1, 1.0)
		u["max_hp"] = float(stats["max_hp"])
		u["hp"] = float(stats["max_hp"]) * hp_ratio
		u["atk"] = float(stats["atk"])
		u["atk_cd"] = float(stats["cd"])
		u["is_hybrid"] = bool(stats["hybrid"])
		var sp: AnimatedSprite2D = u["node"]
		if sp:
			var cur_a := sp.animation
			sp.sprite_frames = _get_unit_frames(br, cur_w, sb)
			_play_anim(sp, cur_a if cur_a != "" else "idle")
			if upgraded:
				_pop_sprite(sp)
	if armed_count > 0:
		GameState.add_log("⚔ 已为 %d 支部队实装「%s」！" % [armed_count, GameState.weapon_cn(target_w)], "good")


func _command_army_march(target_pos: Vector2) -> void:
	_march_marker_pos = target_pos
	_march_marker_timer = 3.5
	var n := _standing_units.size()
	var cols := maxi(1, int(ceil(sqrt(float(n)))))
	for i in range(n):
		var u: Dictionary = _standing_units[i]
		var row := i / cols
		var col := i % cols
		var offset := Vector2((float(col) - float(cols - 1) * 0.5) * 38.0, (float(row) - 0.5) * 34.0)
		u["rally_pos"] = target_pos + offset
		u["has_order"] = true
	AudioManager.play("click")
	_spawn_float_text(target_pos, "⚔ 全军突击!", Color(0.42, 0.96, 0.52))


func _find_nearest_enemy_for_unit(pos: Vector2, max_dist: float) -> Dictionary:
	var best_score := max_dist
	var best_res: Dictionary = {}
	for e in entities:
		if e["owner"] == "wild" and String(e["wild_enemy"]) != "":
			var d := pos.distance_to(e["pos"] as Vector2)
			if d < max_dist:
				var sc := d - (60.0 if bool(e.get("hunting_resident", false)) else 0.0)
				if sc < best_score:
					best_score = sc
					best_res = {"kind": "wild", "ref": e, "pos": e["pos"]}
		elif e["owner"] == "ai" and int(e["enemy_hp"]) > 0:
			var d2 := pos.distance_to(e["pos"] as Vector2)
			if d2 < max_dist and d2 < best_score:
				best_score = d2
				best_res = {"kind": "ai", "ref": e, "pos": e["pos"]}
	for rd in _ai_raids:
		if float(rd.get("hp", 0.0)) > 0.0:
			var rpos: Vector2 = rd["pos"]
			var d3 := pos.distance_to(rpos)
			if d3 < max_dist:
				var sc3 := d3 - (60.0 if bool(rd.get("hunting_resident", false)) else 0.0)
				if sc3 < best_score:
					best_score = sc3
					best_res = {"kind": "raider", "ref": rd, "pos": rpos}
	return best_res


func _tick_standing_army(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished or delta <= 0.0:
		return
	var morale_eff := _get_morale_eff()
	for i in range(_standing_units.size() - 1, -1, -1):
		var u: Dictionary = _standing_units[i]
		if float(u["hp"]) <= 0.0:
			var dead_sp: Node2D = u["node"]
			_spawn_dying_corpse(dead_sp, u["pos"] as Vector2, Color(0.86, 0.22, 0.22, 0.78))
			_shockwaves.append({"pos": u["pos"], "r": 6.0, "max_r": 36.0, "color": Color(0.95, 0.35, 0.30, 0.8)})
			_standing_units.remove_at(i)
			_release_residents(1)
			if GameState.has_method("change_population"):
				GameState.change_population(-1)
			_sync_army_count()
			continue

		var pos: Vector2 = u["pos"]
		var sp: AnimatedSprite2D = u["node"]
		var u_wid: String = String(u.get("weapon", "basic_spear"))
		u["atk_timer"] = maxf(0.0, float(u["atk_timer"]) - delta)
		u["attack_timer"] = maxf(0.0, float(u.get("attack_timer", 0.0)) - delta)
		u["hurt_timer"] = maxf(0.0, float(u.get("hurt_timer", 0.0)) - delta)
		var regen_rate: float = float(u.get("regen", 0.0))
		if regen_rate > 0.0 and float(u["hp"]) < float(u["max_hp"]):
			u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + regen_rate * delta)

		var enemy := _find_nearest_enemy_for_unit(pos, ATTACK_RANGE)
		var moved_this_frame := false
		var is_fighting := false
		if not enemy.is_empty():
			is_fighting = true
			var epos: Vector2 = enemy["pos"]
			if sp:
				sp.flip_h = epos.x < pos.x
			if float(u["atk_timer"]) <= 0.0:
				u["atk_timer"] = float(u["atk_cd"])
				var adir := (epos - pos).normalized()
				u["attack_timer"] = 0.28
				u["attack_dir"] = adir
				_spawn_vfx_puff(pos + adir * 16.0 + Vector2(0, -18), adir * 22.0, 7.2, Color(1.0, 0.96, 0.72, 0.95), 0.14)
				var dmg := float(u["atk"]) * morale_eff
				if String(enemy["kind"]) == "wild":
					var ref_e: Dictionary = enemy["ref"]
					if ref_e["wild_enemy"] == "wild_mech" and u_wid == "acid_blade":
						dmg *= 1.35
					elif ref_e["wild_enemy"] == "wild_hive" and (u_wid == "exo_cannon" or u_wid == "steam_rifle"):
						dmg *= 1.35
				var proj_col := Color(0.30, 0.96, 0.45) if (String(u["body_race"]) == "swarm" and u_wid != "exo_cannon" and u_wid != "steam_rifle") else Color(1.0, 0.74, 0.22)
				if u_wid == "exo_cannon":
					proj_col = Color(1.0, 0.56, 0.16)
				_spawn_projectile(pos + Vector2(0, -18), epos + Vector2(0, -22), dmg, proj_col, true, String(enemy["kind"]), enemy["ref"], bool(u["is_hybrid"]))
		else:
			var move_target: Vector2 = pos
			var should_move := false
			if bool(u["has_order"]):
				move_target = u["rally_pos"]
				if pos.distance_to(move_target) <= 14.0:
					u["has_order"] = false
				else:
					should_move = true
			else:
				var near_e := _find_nearest_enemy_for_unit(pos, AGGRO_RANGE)
				if not near_e.is_empty():
					move_target = near_e["pos"]
					should_move = true
			if should_move:
				var diff := move_target - pos
				var move_spd := float(u["speed"])
				if GameState.active_crisis_id == "blizzard" and not bool(u.get("blizzard_immune", false)):
					move_spd *= 0.72
				pos += diff.normalized() * move_spd * delta
				u["pos"] = pos
				moved_this_frame = true
				if sp:
					sp.flip_h = diff.x < 0.0

		if sp:
			var render_pos := pos
			var ht_t: float = float(u.get("hurt_timer", 0.0))
			var at_t: float = float(u.get("attack_timer", 0.0))
			if ht_t > 0.0:
				render_pos += Vector2(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0))
				sp.modulate = Color(1.0, 0.36, 0.34, 1.0)
				_play_anim(sp, "hurt")
			else:
				sp.modulate = u.get("base_modulate", Color.WHITE) as Color
				if at_t > 0.0 or is_fighting:
					_play_anim(sp, "attack")
				elif moved_this_frame:
					_play_anim(sp, "run")
				else:
					_play_anim(sp, "idle")
			sp.position = render_pos
			sp.rotation = 0.0


func _tick_wild_guardians(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished or delta <= 0.0:
		return
	for e in entities:
		if e["owner"] != "wild" or String(e["wild_enemy"]) == "":
			continue
		var home_p: Vector2 = e.get("home_pos", e["pos"])
		var cur_pos: Vector2 = e["pos"]
		e["roam_phase"] = float(e.get("roam_phase", 0.0)) + delta * 1.15
		e["attack_timer"] = maxf(0.0, float(e.get("attack_timer", 0.0)) - delta)
		e["hurt_timer"] = maxf(0.0, float(e.get("hurt_timer", 0.0)) - delta)
		e["atk_timer"] = maxf(0.0, float(e.get("atk_timer", 0.0)) - delta)
		e["hunting_resident"] = false
		var ph: float = e["roam_phase"]
		var sp: AnimatedSprite2D = e["node"]

		# 1. 优先迎战射程内的玩家军事单位
		var is_fighting := false
		var is_chasing := false
		var face_left := sin(ph) > 0.0
		if not _standing_units.is_empty():
			var best_u: Dictionary = {}
			var best_d := ATTACK_RANGE
			for u in _standing_units:
				var d := cur_pos.distance_to(u["pos"] as Vector2)
				if d < best_d:
					best_d = d
					best_u = u
			if not best_u.is_empty():
				is_fighting = true
				face_left = (best_u["pos"] as Vector2).x < cur_pos.x
				if float(e["atk_timer"]) <= 0.0:
					e["atk_timer"] = 1.45
					var adir := ((best_u["pos"] as Vector2) - cur_pos).normalized()
					e["attack_timer"] = 0.28
					e["attack_dir"] = adir
					var pcol := Color(0.98, 0.44, 0.22) if e["wild_enemy"] == "wild_mech" else Color(0.76, 0.34, 0.96)
					_spawn_vfx_puff(cur_pos + adir * 16.0 + Vector2(0, -22), adir * 22.0, 7.5, pcol, 0.14)
					_spawn_projectile(cur_pos + Vector2(0, -22), (best_u["pos"] as Vector2) + Vector2(0, -16), 9.0 + float(e["wild_power"]) * 0.06, pcol, false, "unit", best_u, false)

		# 2. 若无军事单位阻挡，主动猎杀巢穴 260px 内的居民 NPC！
		if not is_fighting:
			var res_t := _find_nearest_living_resident(home_p, 260.0)
			if not res_t.is_empty():
				var rpos_t: Vector2 = res_t["pos"]
				var diff_r := rpos_t - cur_pos
				face_left = diff_r.x < 0.0
				e["hunting_resident"] = true
				if diff_r.length() <= 34.0:
					is_fighting = true
					if float(e["atk_timer"]) <= 0.0:
						e["atk_timer"] = 1.35
						e["attack_timer"] = 0.28
						_damage_resident(res_t, 14.0)
				else:
					is_chasing = true
					var next_p := cur_pos + diff_r.normalized() * 92.0 * delta
					if next_p.distance_to(home_p) <= 280.0:
						cur_pos = next_p
			else:
				var roam_tgt := home_p + Vector2(cos(ph) * 26.0, sin(ph * 1.3) * 18.0)
				var rdiff := roam_tgt - cur_pos
				if rdiff.length() > 4.0:
					cur_pos += rdiff.normalized() * minf(rdiff.length(), 78.0 * delta)
					face_left = rdiff.x < 0.0

		e["pos"] = cur_pos
		if sp:
			sp.flip_h = face_left
			var rpos := cur_pos
			var ht_t: float = float(e.get("hurt_timer", 0.0))
			var at_t: float = float(e.get("attack_timer", 0.0))
			if ht_t > 0.0:
				rpos += Vector2(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0))
				sp.modulate = Color(1.0, 0.36, 0.34, 1.0)
				_play_anim(sp, "hurt")
			else:
				sp.modulate = Color.WHITE
				if at_t > 0.0 or is_fighting:
					_play_anim(sp, "attack")
				elif is_chasing:
					_play_anim(sp, "run")
				else:
					_play_anim(sp, "walk")
			sp.position = rpos
			sp.rotation = 0.0


func _spawn_projectile(start_p: Vector2, end_p: Vector2, damage: float, col: Color, from_player: bool, target_kind: String, target_ref: Dictionary, is_hybrid: bool) -> void:
	_projectiles.append({
		"pos": start_p,
		"prev_pos": start_p,
		"end_pos": end_p,
		"speed": 460.0,
		"damage": damage,
		"color": col,
		"from_player": from_player,
		"target_kind": target_kind,
		"target_ref": target_ref,
		"is_hybrid": is_hybrid,
	})


func _tick_projectiles(delta: float) -> void:
	if delta <= 0.0:
		return
	for i in range(_projectiles.size() - 1, -1, -1):
		var pr: Dictionary = _projectiles[i]
		var pos: Vector2 = pr["pos"]
		var end_p: Vector2 = pr["end_pos"]
		var tkind: String = pr["target_kind"]
		var tref: Dictionary = pr["target_ref"]
		if tkind == "unit" and tref.has("pos"):
			end_p = (tref["pos"] as Vector2) + Vector2(0, -16)
		elif (tkind == "wild" or tkind == "ai") and tref.has("pos"):
			end_p = (tref["pos"] as Vector2) + Vector2(0, -22)
		elif tkind == "raider" and tref.has("pos"):
			end_p = (tref["pos"] as Vector2) + Vector2(0, -18)
		pr["end_pos"] = end_p
		pr["prev_pos"] = pos
		var diff := end_p - pos
		var step := float(pr["speed"]) * delta
		if diff.length() <= step + 8.0:
			_apply_projectile_hit(pr)
			_projectiles.remove_at(i)
		else:
			pr["pos"] = pos + diff.normalized() * step


func _apply_projectile_hit(pr: Dictionary) -> void:
	var dmg: float = float(pr["damage"])
	var tkind: String = pr["target_kind"]
	var tref: Dictionary = pr["target_ref"]
	var hit_pos: Vector2 = pr["pos"]
	for _s in range(2):
		_spawn_vfx_puff(hit_pos, Vector2(randf_range(-42, 42), randf_range(-42, 12)), 3.5, Color(1.0, 0.84, 0.42, 0.95), 0.22)
	if tkind == "unit":
		if tref.has("hp"):
			tref["hp"] = float(tref["hp"]) - dmg
			tref["hurt_timer"] = 0.22
	elif tkind == "wild":
		if tref.get("owner", "") != "wild" or String(tref.get("wild_enemy", "")) == "":
			return
		tref["wild_hp"] = float(tref["wild_hp"]) - dmg
		tref["hurt_timer"] = 0.22
		if float(tref["wild_hp"]) <= 0.0:
			_on_wild_camp_cleared(tref)
	elif tkind == "ai":
		if tref.get("owner", "") != "ai" or int(tref.get("enemy_hp", 0)) <= 0:
			return
		tref["enemy_hp"] = maxi(0, int(tref["enemy_hp"]) - int(roundf(dmg)))
		if int(tref["enemy_hp"]) <= 0:
			_on_ai_citadel_conquered(tref, bool(pr["is_hybrid"]))
	elif tkind == "raider":
		if float(tref.get("hp", 0.0)) <= 0.0:
			return
		tref["hp"] = float(tref["hp"]) - dmg
		tref["hurt_timer"] = 0.22
		if float(tref["hp"]) <= 0.0:
			var rpos: Vector2 = tref.get("pos", _home_px) as Vector2
			GameState.add_resources({"gold": 30.0})
			_spawn_float_text(rpos, "🛡 击溃袭扰 +30💰", Color(0.55, 0.94, 0.62))
			GameState.add_log("🛡 常备军团成功截杀敌方袭扰部队，缴获 +30 金币！", "good")


func _on_wild_camp_cleared(ent: Dictionary) -> void:
	var kind: String = ent["wild_enemy"]
	var pos: Vector2 = ent["pos"]
	var was_selected := (ent == selected_entity)
	ent["owner"] = "player"
	ent["wild_enemy"] = ""
	ent["wild_power"] = 0
	ent["wild_hp"] = 0.0
	if ent["node"]:
		_spawn_dying_corpse(ent["node"] as Node2D, pos, Color(0.76, 0.34, 0.90, 0.82))
		ent["node"] = null
	entities.erase(ent)
	AudioManager.play("hit")
	_shake_strength = 9.0
	_shockwaves.append({"pos": pos, "r": 12.0, "max_r": 105.0, "color": Color(1.0, 0.72, 0.25, 0.95)})
	player_territories.append({"center": pos, "radius": 220.0})
	var loot_race := "tech" if kind == "wild_mech" else "swarm"
	GameState.grant_card(CardDatabase.roll_loot_card(loot_race), true)
	GameState.add_resources({"gold": 80.0, "coal": 45.0 if loot_race == "tech" else 0.0, "biomass": 55.0 if loot_race == "swarm" else 0.0})
	_spawn_float_text(pos, "🏆 +80💰 + 蓝图卡!", Color(1.0, 0.86, 0.30))
	GameState.add_log("⚔ 军团清剿野怪占领高产矿脉！领地扩张 + 缴获蓝图与 80 金币！", "gold")
	_notify_quest("wild_cleared")
	_update_resource_pin(String(ent["id"]), "⛏ 富煤矿区 [已占领]" if kind == "wild_mech" else "🧬 高产沼泽 [已占领]", Color(0.42, 0.96, 0.56))
	_rebuild_minimap()
	if was_selected:
		selected_entity = entities[0] if not entities.is_empty() else {}
		if not selected_entity.is_empty():
			entity_selected.emit(selected_entity)


func _tick_watchtowers(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished or delta <= 0.0:
		return
	for e in entities:
		if e["owner"] != "player" or String(e["building"]) != "watchtower" or String(e.get("task_type", "")) == "build":
			continue
		e["tower_timer"] = maxf(0.0, float(e.get("tower_timer", 0.0)) - delta)
		if float(e["tower_timer"]) > 0.0:
			continue
		var tpos: Vector2 = e["pos"]
		var best_kind := ""
		var best_ref: Dictionary = {}
		var best_pos := Vector2.ZERO
		var best_d := 240.0
		for rd in _ai_raids:
			if float(rd.get("hp", 0.0)) <= 0.0:
				continue
			var d := tpos.distance_to(rd["pos"] as Vector2)
			if d < best_d:
				best_d = d; best_kind = "raider"; best_ref = rd; best_pos = rd["pos"] as Vector2
		for we in entities:
			if we["owner"] == "wild" and String(we.get("wild_enemy", "")) != "":
				var d2 := tpos.distance_to(we["pos"] as Vector2)
				if d2 < best_d:
					best_d = d2; best_kind = "wild"; best_ref = we; best_pos = we["pos"] as Vector2
		if best_kind != "":
			e["tower_timer"] = 1.35
			var adir := (best_pos - tpos).normalized()
			_spawn_vfx_puff(tpos + Vector2(0, -44) + adir * 12.0, adir * 26.0, 6.5, Color(1.0, 0.92, 0.56, 0.95), 0.14)
			_spawn_projectile(tpos + Vector2(0, -44), best_pos + Vector2(0, -18), 24.0, Color(1.0, 0.82, 0.28), true, best_kind, best_ref, false)


func _tick_ai_citadels(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished or delta <= 0.0:
		return
	for e in entities:
		if e["owner"] != "ai" or int(e.get("enemy_hp", 0)) <= 0:
			continue
		var cpos: Vector2 = e["pos"]
		# 1. 血量首次跌破 70% 时派出 2 支精锐守军迎战！
		var emax := maxf(1.0, float(e.get("enemy_max_hp", 420.0)))
		if not bool(e.get("garrison_spawned", false)) and float(e["enemy_hp"]) < emax * 0.70:
			e["garrison_spawned"] = true
			for g_idx in range(2):
				var off := Vector2(-46.0 + float(g_idx) * 92.0, 48.0)
				var gpos := cpos + off
				var gsp := AnimatedSprite2D.new()
				gsp.sprite_frames = _get_sheet_frames("sheet_unit_mech", 144, 144, false)
				gsp.modulate = Color(1.0, 0.36, 0.36, 1.0)
				gsp.position = gpos
				gsp.offset = Vector2(0, -56)
				gsp.scale = Vector2(0.50, 0.50)
				_ysort.add_child(gsp)
				_play_anim(gsp, "run")
				_ai_raids.append({
					"node": gsp, "pos": gpos, "end": cpos,
					"guard_pos": gpos, "is_garrison": true,
					"hp": 120.0, "max_hp": 120.0, "atk_timer": 0.4
				})
			AudioManager.play("horn", 0.10)
			_spawn_float_text(cpos, "⚠ 敌城守军出击!", Color(1.0, 0.36, 0.30))
			GameState.add_log("⚠ 敌方核心主城血量低于 70%，派出 2 支精锐守军迎战！", "warn")

		# 2. 主城防卫炮台：每 1.8 秒向 220px 内玩家部队发射红色炮弹（22 伤害）
		e["turret_timer"] = maxf(0.0, float(e.get("turret_timer", 0.0)) - delta)
		if float(e["turret_timer"]) <= 0.0 and not _standing_units.is_empty():
			var best_u: Dictionary = {}
			var best_d := 220.0
			for u in _standing_units:
				var d := cpos.distance_to(u["pos"] as Vector2)
				if d < best_d:
					best_d = d
					best_u = u
			if not best_u.is_empty():
				e["turret_timer"] = 1.8
				_spawn_projectile(cpos + Vector2(0, -42), (best_u["pos"] as Vector2) + Vector2(0, -16), 22.0, Color(1.0, 0.22, 0.22), false, "unit", best_u, false)


func _on_ai_citadel_conquered(ent: Dictionary, is_hybrid: bool) -> void:
	var pos: Vector2 = ent["pos"]
	var was_selected := (ent == selected_entity)
	ent["owner"] = "player"
	ent["enemy_hp"] = 0
	if ent["node"]:
		(ent["node"] as Node2D).queue_free()
		ent["node"] = null
	entities.erase(ent)
	AudioManager.play("hit")
	_shake_strength = 12.0
	_shockwaves.append({"pos": pos, "r": 16.0, "max_r": 140.0, "color": Color(1.0, 0.80, 0.25, 1.0)})
	player_territories.append({"center": pos, "radius": 260.0})
	_update_resource_pin(String(ent["id"]), "🏆 已攻陷主城", Color(0.98, 0.84, 0.32))
	_rebuild_minimap()
	if was_selected:
		selected_entity = entities[0] if not entities.is_empty() else {}
		if not selected_entity.is_empty():
			entity_selected.emit(selected_entity)

	var remaining := 0
	for e in entities:
		if e["owner"] == "ai" and int(e.get("enemy_hp", 0)) > 0:
			remaining += 1
	if remaining > 0:
		GameState.add_resources({"gold": 150.0})
		GameState.grant_card(CardDatabase.roll_loot_card("tech"), true)
		_spawn_float_text(pos, "🏆 攻陷主城 +150💰 + 蓝图!", Color(1.0, 0.86, 0.28))
		GameState.add_log("⚔ 攻陷一座敌方主城！尚余 %d 座敌方核心主城待征服！（缴获 +150💰 与蓝图）" % remaining, "gold")
	else:
		GameState.trigger_victory("你的「%s」率领实体常备军团攻陷全部敌对文明核心主城！%s" % [
			GameState.civ_title, "跨族外骨骼火炮虫群立下首功！" if is_hybrid else "纯种终极军团征服边陲！"
		])


func get_orbital_cooldown() -> float:
	return _orbital_cooldown


func trigger_orbital_strike() -> bool:
	var has_cannon := false
	if GameState.has_method("has_built"):
		has_cannon = bool(GameState.has_built("orbital_cannon"))
	else:
		has_cannon = int(_compute_built_counts().get("orbital_cannon", 0)) > 0
	if not has_cannon:
		GameState.add_log("需先建成「轨道星炮奇迹 (T5)」才能发动轨道轰炸！", "warn")
		return false
	if _orbital_cooldown > 0.0:
		GameState.add_log("☄ 轨道星炮充能中，剩余 %d 秒！" % int(ceil(_orbital_cooldown)), "warn")
		return false

	var target: Dictionary = {}
	if not selected_entity.is_empty():
		if (selected_entity["owner"] == "wild" and String(selected_entity.get("wild_enemy", "")) != "") or (selected_entity["owner"] == "ai" and int(selected_entity.get("enemy_hp", 0)) > 0):
			target = selected_entity
	if target.is_empty():
		var best_d := 9999999.0
		for e in entities:
			if e["owner"] == "ai" and int(e.get("enemy_hp", 0)) > 0:
				var d := _home_px.distance_to(e["pos"] as Vector2)
				if d < best_d:
					best_d = d
					target = e
	if target.is_empty():
		for e in entities:
			if e["owner"] == "wild" and String(e.get("wild_enemy", "")) != "":
				target = e
				break
	if target.is_empty():
		GameState.add_log("当前战场已无敌对目标可轰炸！", "info")
		return false

	_orbital_cooldown = 45.0
	var tpos: Vector2 = target["pos"]
	_orbital_beams.append({"pos": tpos, "timer": 1.35, "max_timer": 1.35})
	_shockwaves.append({"pos": tpos, "r": 14.0, "max_r": 165.0, "color": Color(1.0, 0.86, 0.28, 0.96)})
	_shake_strength = 14.0
	AudioManager.play("hit")
	_spawn_float_text(tpos, "☄ 轨道星炮 -180!", Color(1.0, 0.88, 0.25))
	GameState.add_log("☄ 轨道星炮轰击命中目标，造成 180 点毁灭伤害！（冷却 45s）", "gold")

	if target["owner"] == "wild" and String(target.get("wild_enemy", "")) != "":
		target["wild_hp"] = float(target["wild_hp"]) - 180.0
		if float(target["wild_hp"]) <= 0.0:
			_on_wild_camp_cleared(target)
	elif target["owner"] == "ai" and int(target.get("enemy_hp", 0)) > 0:
		target["enemy_hp"] = maxi(0, int(target["enemy_hp"]) - 180)
		if int(target["enemy_hp"]) <= 0:
			_on_ai_citadel_conquered(target, false)
	if target == selected_entity and entities.has(target):
		entity_selected.emit(target)
	return true


func _tick_orbital_beams(delta: float) -> void:
	for i in range(_orbital_beams.size() - 1, -1, -1):
		var bm: Dictionary = _orbital_beams[i]
		bm["timer"] = float(bm["timer"]) - delta
		if float(bm["timer"]) <= 0.0:
			_orbital_beams.remove_at(i)


# ==============================================================================
# 3. 轨道补给空投舱动画（响应 GameState.supply_drop_requested）
# ==============================================================================

func _on_supply_drop_requested(grant: Dictionary) -> void:
	var land_pos := _home_px + Vector2(randf_range(-85.0, 85.0), randf_range(35.0, 95.0))
	var start_pos := land_pos + Vector2(randf_range(-28.0, 28.0), -420.0)
	var sp := Sprite2D.new()
	sp.texture = _pod_tex
	sp.position = start_pos
	sp.z_index = 40
	sp.scale = Vector2(1.25, 1.25)
	add_child(sp)
	_supply_pods.append({
		"node": sp,
		"pos": start_pos,
		"land_pos": land_pos,
		"grant": grant,
		"landed": false,
		"linger": 1.6,
	})


func _tick_supply_pods(delta: float) -> void:
	for i in range(_supply_pods.size() - 1, -1, -1):
		var pod: Dictionary = _supply_pods[i]
		var sp: Sprite2D = pod["node"]
		if not bool(pod["landed"]):
			var pos: Vector2 = pod["pos"]
			var land_p: Vector2 = pod["land_pos"]
			var diff := land_p - pos
			var step := 620.0 * delta
			if diff.length() <= step:
				pod["pos"] = land_p
				pod["landed"] = true
				if sp:
					sp.position = land_p
				_shake_strength = 6.5
				AudioManager.play("build")
				_shockwaves.append({"pos": land_p, "r": 8.0, "max_r": 76.0, "color": Color(1.0, 0.80, 0.30, 0.9)})
				var grant: Dictionary = pod["grant"]
				var idx := 0
				for k in grant.keys():
					var val := int(roundf(float(grant[k])))
					if val > 0:
						_spawn_float_text(land_p + Vector2(float(idx) * 28.0 - 20.0, -14.0 - float(idx) * 18.0), "📦 +%d%s" % [val, _res_popup_icon(String(k))], _res_popup_color(String(k)))
						idx += 1
			else:
				pos += diff.normalized() * step
				pod["pos"] = pos
				if sp:
					sp.position = pos
		else:
			pod["linger"] = float(pod["linger"]) - delta
			if sp:
				sp.modulate.a = clampf(float(pod["linger"]) / 1.6, 0.0, 1.0)
			if float(pod["linger"]) <= 0.0:
				if sp:
					sp.queue_free()
				_supply_pods.remove_at(i)


# ==============================================================================
# 4. 建造、升级、异化改造与守矿实体
# ==============================================================================

func _get_build_duration(bldg: String) -> float:
	match bldg:
		"house", "well_tower", "trade_depot": return 5.0
		"watchtower", "coal_mine", "bio_hatchery", "steam_pump": return 6.0
		"tech_armory", "swarm_armory": return 8.0
		"exo_foundry", "brood_hive": return 10.0
		"mech_foundry": return 13.0
		"orbital_cannon", "leviathan_spire": return 18.0
		_: return 6.0


func _tick_construction(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished:
		return
	for e in entities:
		var tt: String = e.get("task_type", "")
		if tt == "":
			continue
		if tt == "build" and not bool(e.get("builders_arrived", true)):
			continue
		e["task_elapsed"] = float(e["task_elapsed"]) + delta
		var dur: float = maxf(0.1, float(e["task_duration"]))
		var ratio := clampf(float(e["task_elapsed"]) / dur, 0.0, 1.0)
		var sp: Sprite2D = e["node"]
		if sp:
			if tt == "build":
				sp.modulate = Color(0.75 + ratio * 0.25, 0.72 + ratio * 0.28, 0.65 + ratio * 0.35, 0.50 + ratio * 0.50)
			elif tt == "mutate":
				sp.modulate = Color(1.0, 0.75 + 0.25 * sin(ratio * 12.0), 1.0, 1.0)
		if ratio >= 1.0:
			e["task_type"] = ""
			if sp:
				sp.modulate = Color(1.0, 0.94, 0.84, 1.0) if e["building"] == "house" else (Color(0.86, 0.84, 0.90, 1.0) if e["building"] == "watchtower" else Color.WHITE)
			if tt == "build":
				var bldg: String = e["building"]
				var cid := GameState.get_building_card_id(bldg)
				var race := String(CardDatabase.get_card(cid).get("race", "neutral"))
				if race == "tech": GameState.add_evolution_weight(16.0, 0.0)
				elif race == "swarm": GameState.add_evolution_weight(0.0, 16.0)
				if bldg == "bio_hatchery" or bldg == "brood_hive":
					_corrupt_nearby_water(e["pos"], 3)
					_upload_terrain_splatmaps()
				if bldg == "house":
					if GameState.has_method("add_pop_cap"):
						GameState.add_pop_cap(5)
					if GameState.has_method("recruit_resident"):
						GameState.recruit_resident(2)
					_spawn_idle_townsfolk(e["pos"] as Vector2, 2)
					_idle_army_warned = false
					_spawn_float_text(e["pos"], "🏠 +5 人口上限 · +2 居民!", Color(0.55, 0.94, 0.62))
				else:
					_spawn_float_text(e["pos"], "✔ 施工完工！", Color(0.55, 0.94, 0.62))
				if MILITARY_BUILDINGS.has(bldg):
					var spawned_now := _spawn_standing_unit(e)
					e["spawn_timer"] = 6.0 if spawned_now else 2.5
				_attach_building_light(e)
				_sync_built_counts()
				GameState.add_log("✔ 施工完工！「%s」已正式投入运转！" % bldg_cn(bldg), "good")
				AudioManager.play("build")
				_pop_sprite(sp)
				_notify_quest("built")
			elif tt == "upgrade":
				e["level"] = int(e["level"]) + 1
				if sp:
					sp.scale = sp.scale * 1.15
				var cid2 := GameState.get_building_card_id(e["building"])
				var race2 := String(CardDatabase.get_card(cid2).get("race", "neutral"))
				if race2 == "tech": GameState.add_evolution_weight(18.0, 0.0)
				elif race2 == "swarm": GameState.add_evolution_weight(0.0, 18.0)
				GameState.add_log("★ 双轨实体升级完工！「%s」晋升 Lv.%d！" % [bldg_cn(e["building"]), e["level"]], "gold")
				AudioManager.play("build")
				_spawn_float_text(e["pos"], "★ 晋升 Lv.%d!" % e["level"], Color(0.98, 0.82, 0.32))
				_pop_sprite(sp)
			elif tt == "mutate":
				e["mutated"] = true
				if sp:
					sp.texture = _load_sprite_tex("spr_hybrid_furnace")
				GameState.add_evolution_weight(14.0, 18.0)
				_attach_building_light(e)
				_refresh_all_worker_sprites()
				GameState.add_log("⚡ 原地异化改造完工！融合为「生物热能熔炉」！", "gold")
				AudioManager.play("build")
				_spawn_float_text(e["pos"], "⚡ 科技虫族融合!", Color(0.84, 0.44, 0.98))
				_pop_sprite(sp)
				_notify_quest("evolved")
			if e == selected_entity:
				entity_selected.emit(e)


func _spawn_wild_guardian(pos: Vector2, kind: String, power: int) -> String:
	var sp := AnimatedSprite2D.new()
	sp.sprite_frames = _get_sheet_frames("sheet_unit_mech" if kind == "wild_mech" else "sheet_unit_swarm", 144, 144, false)
	sp.position = pos
	sp.offset = Vector2(0, -60)
	sp.scale = Vector2(0.56, 0.56)
	_ysort.add_child(sp)
	_play_anim(sp, "walk")
	var hp := float(power) * 2.2
	var eid := "%s_%d" % [kind, entities.size()]
	entities.append({
		"id": eid,
		"pos": pos, "home_pos": pos, "roam_phase": randf_range(0.0, TAU), "atk_timer": 0.6,
		"owner": "wild", "building": "",
		"level": 1, "mutated": false,
		"wild_enemy": kind, "wild_power": power, "wild_hp": hp, "wild_max_hp": hp,
		"enemy_hp": 0, "enemy_max_hp": 0,
		"node": sp
	})
	return eid


func _spawn_ai_citadel(pos: Vector2, hp: int, idx: int) -> String:
	var sp := Sprite2D.new()
	sp.texture = _load_sprite_tex("spr_enemy_citadel")
	sp.position = pos
	sp.offset = Vector2(0, -54)
	sp.scale = Vector2(0.82, 0.82)
	_attach_contact_shadow(sp, 1.35)
	_ysort.add_child(sp)
	var eid := "enemy_citadel_%d" % idx
	var ent := {
		"id": eid,
		"pos": pos, "owner": "ai", "building": "enemy_citadel",
		"level": 1, "mutated": false,
		"wild_enemy": "", "wild_power": 0, "wild_hp": 0.0, "wild_max_hp": 0.0,
		"enemy_hp": hp, "enemy_max_hp": hp,
		"turret_timer": 0.8, "garrison_spawned": false,
		"node": sp
	}
	entities.append(ent)
	_attach_building_light(ent)
	return eid


func _corrupt_nearby_water(world_pos: Vector2, rad: int) -> void:
	var tc := Vector2i(int(world_pos.x / TILE_PX), int(world_pos.y / TILE_PX))
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			if get_tile_id(tc.x + dx, tc.y + dy) == T_FRESH_WATER:
				_set_tile(tc.x + dx, tc.y + dy, T_SWAMP)


func _has_nearby_tile(world_pos: Vector2, target_ids: Array[int], rad: int) -> bool:
	var tc := Vector2i(int(world_pos.x / TILE_PX), int(world_pos.y / TILE_PX))
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			if target_ids.has(get_tile_id(tc.x + dx, tc.y + dy)):
				return true
	return false


func _get_build_cost(bldg: String) -> Dictionary:
	if GameState.has_method("get_building_cost"):
		return GameState.get_building_cost(bldg)
	match bldg:
		"house":
			return {"res": {"wood": 30.0}, "gold": 15.0, "workers": 0}
		"watchtower":
			return {"res": {"wood": 35.0, "coal": 20.0}, "gold": 30.0, "workers": 1}
		"well_tower":
			return {"res": {"wood": 35.0}, "gold": 20.0, "workers": 1}
		"trade_depot":
			return {"res": {"wood": 40.0}, "gold": 30.0, "workers": 1}
		"steam_pump":
			return {"res": {"wood": 30.0, "coal": 20.0}, "gold": 35.0, "workers": 1}
		"coal_mine":
			return {"res": {"wood": 40.0}, "gold": 30.0, "workers": 2}
		"bio_hatchery":
			return {"res": {"biomass": 30.0, "water": 20.0}, "gold": 30.0, "workers": 2}
		"tech_armory":
			return {"res": {"wood": 45.0, "coal": 40.0}, "gold": 55.0, "workers": 2}
		"swarm_armory":
			return {"res": {"biomass": 45.0, "water": 25.0}, "gold": 55.0, "workers": 2}
		"exo_foundry":
			return {"res": {"wood": 60.0, "coal": 75.0, "water": 40.0}, "gold": 95.0, "workers": 2}
		"brood_hive":
			return {"res": {"biomass": 80.0, "water": 50.0}, "gold": 95.0, "workers": 2}
		"mech_foundry":
			return {"res": {"wood": 80.0, "coal": 110.0, "water": 60.0}, "gold": 140.0, "workers": 2}
		"orbital_cannon":
			return {"res": {"coal": 160.0, "water": 80.0}, "gold": 220.0, "workers": 3}
		"leviathan_spire":
			return {"res": {"biomass": 160.0, "water": 80.0}, "gold": 220.0, "workers": 3}
		_:
			return {"res": {"wood": 35.0}, "gold": 25.0, "workers": 1}


func _format_build_cost(bldg: String) -> String:
	var c := _get_build_cost(bldg)
	var parts: Array[String] = ["%d💰" % int(float(c["gold"]))]
	var res_d: Dictionary = c["res"]
	for k in res_d.keys():
		parts.append("%d%s" % [int(float(res_d[k])), _res_popup_icon(String(k))])
	var w_need: int = int(c["workers"])
	var w_str := "需%d名居民" % w_need if w_need > 0 else "+5人口上限/+2居民"
	return "%s · %s" % [" ".join(parts), w_str]


func _can_place_at(pos: Vector2, bldg: String) -> Dictionary:
	if not _is_in_player_territory(pos):
		return {"ok": false, "reason": "⛔ 超出金色领地"}
	var tc := Vector2i(int(pos.x / TILE_PX), int(pos.y / TILE_PX))
	var tid := get_tile_id(tc.x, tc.y)
	if tid == T_DEEP_WATER or tid == T_MOUNTAIN:
		return {"ok": false, "reason": "⛔ 深水或高山无法建造"}
	if bldg == "coal_mine" and not _has_nearby_tile(pos, [T_COAL], 2):
		return {"ok": false, "reason": "⛔ 必须建在黑色煤矿脉上！"}
	if bldg == "steam_pump" and not _has_nearby_tile(pos, [T_FRESH_WATER, T_SPRING], 2):
		return {"ok": false, "reason": "⛔ 必须建在河流或泉眼旁！"}
	if (bldg == "bio_hatchery" or bldg == "brood_hive") and not _has_nearby_tile(pos, [T_SWAMP, T_FRESH_WATER, T_SPRING], 3):
		return {"ok": false, "reason": "⛔ 需建在沼泽或水源附近！"}
	for e in entities:
		if (e["pos"] as Vector2).distance_to(pos) < 62.0:
			return {"ok": false, "reason": "⛔ 距现有建筑过近"}
	var cost_info := _get_build_cost(bldg)
	var needed_w: int = int(cost_info["workers"])
	if needed_w > 0 and _get_idle_residents() < needed_w:
		return {"ok": false, "reason": "⚠ 空闲居民不足（需 %d 名）！请先建造「🏠开拓民居」！" % needed_w}
	return {"ok": true, "reason": ""}


func start_build_mode(bldg_type: String) -> void:
	if not GameState.is_building_unlocked(bldg_type):
		GameState.add_log("需先在底部抽取对应蓝图卡，才会解锁建造权！", "warn")
		return
	cancel_build_mode()
	placing_building = bldg_type
	_ghost_sprite = Sprite2D.new()
	_ghost_sprite.texture = _load_sprite_tex(_building_sprite_name(bldg_type, false))
	_ghost_sprite.modulate = Color(0.65, 1.0, 0.72, 0.78)
	_ghost_sprite.offset = Vector2(0, -48)
	var sc := 0.40 if bldg_type == "watchtower" else (0.44 if bldg_type == "house" else 0.56)
	_ghost_sprite.scale = Vector2(sc, sc)
	_ghost_sprite.z_index = 50
	add_child(_ghost_sprite)

	_ghost_preview_lbl = Label.new()
	_ghost_preview_lbl.position = Vector2(-170, -168)
	_ghost_preview_lbl.custom_minimum_size = Vector2(340, 42)
	_ghost_preview_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ghost_preview_lbl.z_index = 60
	_ghost_preview_lbl.scale = Vector2(1.0 / sc, 1.0 / sc)
	_ghost_preview_lbl.add_theme_font_size_override("font_size", 13)
	_ghost_preview_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.94))
	_ghost_preview_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_ghost_preview_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_ghost_sprite.add_child(_ghost_preview_lbl)

	GameState.add_log("建造模式：「%s」（%s），在金色领地内左键落位（右键取消）。" % [bldg_cn(bldg_type), _format_build_cost(bldg_type)], "info")


func cancel_build_mode() -> void:
	placing_building = ""
	_ghost_preview_lbl = null
	if _ghost_sprite != null:
		_ghost_sprite.queue_free()
		_ghost_sprite = null


func _update_build_preview(pos: Vector2) -> void:
	if _ghost_sprite == null or _ghost_preview_lbl == null:
		return
	var check := _can_place_at(pos, placing_building)
	var cost_line := _format_build_cost(placing_building)
	if not bool(check["ok"]):
		_ghost_sprite.modulate = Color(1.0, 0.42, 0.38, 0.78)
		_ghost_preview_lbl.text = "%s\n%s" % [String(check["reason"]), cost_line]
		_ghost_preview_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.40))
		return

	_ghost_sprite.modulate = Color(0.68, 1.0, 0.74, 0.82)
	var tags: Array[String] = []
	match placing_building:
		"house":
			if _is_house_watered(pos):
				tags.append("🏠 +5人口/+2居民 | 💧 已通净水 (+民心)")
			else:
				tags.append("🏠 +5人口/+2居民 | ⚠ 未接水源 (建议靠近水井/水泵)")
		"watchtower":
			tags.append("🛡 自动防御哨戒塔 · 240px内自动射击敌袭 (24伤)")
		"coal_mine", "exo_foundry", "mech_foundry":
			if _has_nearby_tile(pos, [T_COAL], 5):
				tags.append("⛏ 煤脉 +60%")
			if _has_nearby_steam_pump(pos, 200.0):
				tags.append("💨 蒸汽水泵联动 +40%")
			elif _has_nearby_tile(pos, [T_FRESH_WATER, T_SPRING], 4):
				tags.append("💧 临河蒸汽 +25%")
			if tags.is_empty():
				tags.append("⚙ 工业产能")
		"well_tower":
			if _has_nearby_tile(pos, [T_FRESH_WATER, T_SPRING], 4):
				tags.append("💧 临河/泉眼 +60%")
			else:
				tags.append("💧 标准汲水 (靠河/泉+60%)")
		"steam_pump":
			tags.append("💧 临河蒸汽泵 +80%")
		"bio_hatchery", "brood_hive":
			if _has_nearby_tile(pos, [T_SWAMP, T_FRESH_WATER], 4):
				tags.append("🧬 沼泽酸水 +60%")
			else:
				tags.append("🧬 标准孵化")
		"trade_depot":
			if _has_nearby_tile(pos, [T_ROAD], 3):
				tags.append("💰 商道驿站 · 出口煤/木换金")
			else:
				tags.append("💰 贸易驿站 · 出口换金")
		"tech_armory", "swarm_armory":
			tags.append("⚔ 兵工厂 · 训练常备军团")
		"orbital_cannon", "leviathan_spire":
			tags.append("★ T5 终极文明奇迹")
		_:
			tags.append("✔ 可建造")

	var top_line := " | ".join(tags)
	_ghost_preview_lbl.text = "%s\n%s" % [top_line, cost_line]
	var is_bonus := top_line.contains("+")
	_ghost_preview_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.34) if is_bonus else Color(0.74, 0.96, 0.78))


func _is_in_player_territory(p: Vector2) -> bool:
	for t in player_territories:
		if p.distance_to(t["center"] as Vector2) <= float(t["radius"]):
			return true
	return false


func _try_place_building(pos: Vector2) -> void:
	var check := _can_place_at(pos, placing_building)
	if not bool(check["ok"]):
		GameState.add_log(String(check["reason"]), "warn")
		return

	var cost_info := _get_build_cost(placing_building)
	var cost_res: Dictionary = cost_info["res"]
	var cost_gold: float = float(cost_info["gold"])
	var needed_w: int = int(cost_info["workers"])
	if not GameState.spend(cost_res, cost_gold):
		GameState.add_log("建造资源不足！需要：%s" % _format_build_cost(placing_building), "warn")
		return
	if needed_w > 0 and not _assign_residents(needed_w):
		GameState.add_log("⚠ 空闲居民不足（需 %d 名）！请先建造「🏠开拓民居」！" % needed_w, "warn")
		return

	var dur := _get_build_duration(placing_building)
	var new_e := _spawn_building(pos, placing_building, "player", dur)
	_spawn_builders_for_building(new_e, needed_w)
	GameState.add_log("🔨 施工队已出发建造「%s」（预计 %d 秒，占用 %d 名居民）..." % [bldg_cn(placing_building), int(dur), needed_w], "info")
	cancel_build_mode()
	_select_entity(new_e)
	_rebuild_minimap()


func _pick_entity_at(pos: Vector2) -> void:
	var best: Dictionary = {}
	var best_d := 58.0
	for e in entities:
		var d := (e["pos"] as Vector2).distance_to(pos)
		if d < best_d:
			best_d = d
			best = e
	if not best.is_empty():
		_select_entity(best)


func _select_entity(ent: Dictionary) -> void:
	selected_entity = ent
	entity_selected.emit(ent)


func upgrade_selected_building() -> bool:
	if selected_entity.is_empty() or selected_entity["owner"] != "player":
		return false
	if selected_entity.get("task_type", "") != "":
		GameState.add_log("该建筑正在施工中，请等待完工后再操作。", "warn")
		return false
	var bldg: String = selected_entity["building"]
	if bldg == "" or bldg == "human_camp" or bldg == "well_tower" or bldg == "house" or bldg == "watchtower":
		return false
	var cid := GameState.get_building_card_id(bldg)
	var card: Dictionary = CardDatabase.get_card(cid)
	var target_lvl: int = int(selected_entity["level"]) + 1
	if GameState.get_card_star(cid) < target_lvl:
		GameState.add_log("双轨门槛未达标：需在底部卡池凑齐 3 张「%s」合至 %d 星！" % [card["name"], target_lvl], "warn")
		return false
	if not GameState.spend(card.get("upgrade_res", {}), float(card.get("upgrade_gold", 110))):
		GameState.add_log("实体升级资源不足！需贸易金币、净水与矿产（可走黑市应急）。", "warn")
		return false

	selected_entity["task_type"] = "upgrade"
	selected_entity["task_elapsed"] = 0.0
	selected_entity["task_duration"] = 9.0
	GameState.add_log("🔨 开始双轨升级「%s → Lv.%d」（施工需 9 秒）..." % [bldg_cn(bldg), target_lvl], "info")
	entity_selected.emit(selected_entity)
	return true


func mutate_selected_building() -> bool:
	if selected_entity.is_empty() or selected_entity["owner"] != "player" or bool(selected_entity["mutated"]):
		return false
	if selected_entity.get("task_type", "") != "":
		GameState.add_log("该建筑正在施工中，请等待完工。", "warn")
		return false
	if selected_entity["building"] == "human_camp":
		return false
	if not GameState.spend({"biomass": 25.0, "coal": 20.0}, 55.0):
		GameState.add_log("原地异化改造需：55 金币 + 25 生物质 + 20 煤炭。", "warn")
		return false

	selected_entity["task_type"] = "mutate"
	selected_entity["task_elapsed"] = 0.0
	selected_entity["task_duration"] = 8.0
	GameState.add_log("⚡ 开始原地异化改造（融合需 8 秒）...", "info")
	entity_selected.emit(selected_entity)
	return true


func dispatch_legion_to_selected(body_race: String, weapon_id: String) -> bool:
	if selected_entity.is_empty():
		return false
	var is_wild: bool = (selected_entity["owner"] == "wild" and String(selected_entity["wild_enemy"]) != "")
	var is_ai: bool = (selected_entity["owner"] == "ai" and selected_entity["building"] == "enemy_citadel")
	if not is_wild and not is_ai:
		GameState.add_log("请先在地图选中「守矿野怪」或「敌方 AI 主城」，或直接点击全选军团右键进攻！", "warn")
		return false

	if weapon_id != "basic_spear" and int(GameState.weapons.get(weapon_id, 0)) <= 0:
		GameState.add_log("武器库存不足，请先在武器工坊锻造「%s」。" % GameState.weapon_cn(weapon_id), "warn")
		return false

	if not GameState.spend({"food": 25.0, "water": 15.0}, 30.0):
		GameState.add_log("出征补给不足（需 30 金币 + 25 粮 + 15 净水）。", "warn")
		return false

	if weapon_id != "basic_spear":
		GameState.weapons[weapon_id] = int(GameState.weapons[weapon_id]) - 1
		GameState.weapons_changed.emit()

	var power := 54.0 + (20.0 if body_race == "tech" else 16.0)
	match weapon_id:
		"steam_rifle": power += 28.0
		"acid_blade": power += 34.0
		"exo_cannon": power += 58.0

	var is_hybrid := (body_race == "swarm" and (weapon_id == "exo_cannon" or weapon_id == "steam_rifle")) or (body_race == "tech" and weapon_id == "acid_blade")
	if is_hybrid and GameState.civ_type == "tech_swarm":
		power *= 1.30
	if GameState.civ_stage >= 3:
		power *= 1.35

	var sp := AnimatedSprite2D.new()
	sp.sprite_frames = _get_unit_frames(body_race, weapon_id)
	var start_p := _home_px
	sp.position = start_p
	sp.offset = Vector2(0, -58)
	sp.scale = Vector2(0.50, 0.50)
	_ysort.add_child(sp)
	_play_anim(sp, "run")
	AudioManager.play("horn")

	_active_legions.append({
		"node": sp, "start": start_p, "end": selected_entity["pos"],
		"t": 0.0, "target": selected_entity, "power": power, "hybrid": is_hybrid
	})
	GameState.add_log("⚔ %s 携「%s」远征出击（战力 %d）！" % ["混装机械虫群" if is_hybrid else "精锐军团", GameState.weapon_cn(weapon_id), int(power)], "info")
	return true


func _tick_legions(delta: float) -> void:
	for i in range(_active_legions.size() - 1, -1, -1):
		var lg: Dictionary = _active_legions[i]
		var dist := (lg["start"] as Vector2).distance_to(lg["end"] as Vector2)
		var speed := 320.0 / maxf(120.0, dist)
		lg["t"] = float(lg["t"]) + delta * speed
		var t: float = minf(1.0, float(lg["t"]))
		(lg["node"] as Node2D).position = (lg["start"] as Vector2).lerp(lg["end"] as Vector2, t)
		if t >= 1.0:
			_resolve_battle(lg["target"], float(lg["power"]), bool(lg["hybrid"]))
			(lg["node"] as Node2D).queue_free()
			_active_legions.remove_at(i)


func _resolve_battle(ent: Dictionary, power: float, is_hybrid: bool) -> void:
	AudioManager.play("hit")
	_shake_strength = 9.0
	_shockwaves.append({"pos": ent["pos"], "r": 12.0, "max_r": 95.0, "color": Color(1.0, 0.68, 0.25, 0.9)})
	_spawn_float_text(ent["pos"], "⚔ -%d" % int(power), Color(1.0, 0.45, 0.35))
	if ent["owner"] == "wild" and String(ent["wild_enemy"]) != "":
		ent["wild_hp"] = float(ent["wild_hp"]) - power * 1.6
		if float(ent["wild_hp"]) <= 0.0:
			_on_wild_camp_cleared(ent)
		else:
			GameState.add_log("守矿野怪残余生命 %d，可派常备军团继续清剿！" % int(ent["wild_hp"]), "warn")
	elif ent["owner"] == "ai" and int(ent["enemy_hp"]) > 0:
		ent["enemy_hp"] = maxi(0, int(ent["enemy_hp"]) - int(power))
		if int(ent["enemy_hp"]) <= 0:
			_on_ai_citadel_conquered(ent, is_hybrid)
		else:
			GameState.add_resources({"gold": 50.0})
			GameState.add_log("⚔ 敌方主城耐久降至 %d（缴获 +50 金币）！" % int(ent["enemy_hp"]), "good")
	if ent == selected_entity:
		entity_selected.emit(ent)


func _tick_weather(delta: float) -> void:
	var h := _get_day_hour()
	var day_col := Color(1.0, 0.98, 0.94, 1.0)
	var dusk_col := Color(1.0, 0.80, 0.62, 1.0)
	var night_col := Color(0.56, 0.62, 0.78, 1.0)
	var tod_col := day_col
	if h >= 20.5 or h < 5.0:
		tod_col = night_col
	elif h >= 5.0 and h < 7.5:
		var t_dawn := (h - 5.0) / 2.5
		tod_col = night_col.lerp(dusk_col, minf(1.0, t_dawn * 1.6)).lerp(day_col, maxf(0.0, (t_dawn - 0.35) / 0.65))
	elif h >= 18.0 and h < 20.5:
		var t_dusk := (h - 18.0) / 2.5
		tod_col = day_col.lerp(dusk_col, minf(1.0, t_dusk * 1.6)).lerp(night_col, maxf(0.0, (t_dusk - 0.35) / 0.65))

	var target := tod_col
	var target_freeze := 0.0
	if GameState.active_crisis_id == "spores":
		target = tod_col.lerp(Color(1.0, 0.72, 0.78, 1.0), 0.55)
		_weather_particles.color = Color(0.95, 0.30, 0.52, 0.72)
	elif GameState.active_crisis_id == "blizzard":
		target = tod_col.lerp(Color(0.76, 0.88, 1.0, 1.0), 0.55)
		target_freeze = 1.0
		_weather_particles.color = Color(0.96, 0.98, 1.0, 0.90)
	else:
		_weather_particles.color = Color(0.88, 0.92, 1.0, 0.16 if _is_night_time() else 0.22)
	_weather_tint.color = _weather_tint.color.lerp(target, delta * 2.5)
	_freeze_val = lerpf(_freeze_val, target_freeze, delta * 1.8)
	_terrain_mat.set_shader_parameter("freeze_amount", _freeze_val)
	_weather_particles.position = _cam.position + Vector2(0, -260)

	# 动态建筑 PointLight2D 强度随昼夜平滑起伏（昼 0.35 → 暮 0.75 → 夜 1.15）
	_light_flicker_t += delta
	var target_e := 0.35
	if h >= 20.5 or h < 5.0:
		target_e = 1.15
	elif h >= 5.0 and h < 7.5:
		target_e = lerpf(1.15, 0.35, (h - 5.0) / 2.5)
	elif h >= 18.0 and h < 20.5:
		target_e = lerpf(0.35, 1.15, (h - 18.0) / 2.5)
	for i in range(_building_lights.size() - 1, -1, -1):
		var bl: Dictionary = _building_lights[i]
		var lt: PointLight2D = bl["light"]
		if lt == null or not is_instance_valid(lt):
			_building_lights.remove_at(i)
			continue
		var ph: float = float(bl["phase"])
		lt.energy = target_e + sin(_light_flicker_t * 4.2 + ph) * 0.04


func _tick_atmosphere_vfx(sim_dt: float, delta: float) -> void:
	# 1. 漂移柔光云影
	var max_w := float(MAP_W * TILE_PX)
	var max_h := float(MAP_H * TILE_PX)
	for cs in _cloud_shadows:
		var cp: Vector2 = (cs["pos"] as Vector2) + (cs["vel"] as Vector2) * delta
		if cp.x > max_w + 420.0:
			cp.x = -420.0
		if cp.y > max_h + 240.0:
			cp.y = -240.0
		cs["pos"] = cp

	# 2. 熔炉烟囱炊烟 / 异虫母巢荧光孢子微粒
	if GameState.crisis_paused or GameState.game_finished or sim_dt <= 0.0:
		return
	_chimney_accum += sim_dt
	if _chimney_accum < 0.48:
		return
	_chimney_accum = 0.0
	for e in entities:
		if e["owner"] != "player" or String(e.get("task_type", "")) == "build":
			continue
		var b: String = String(e["building"])
		var ep: Vector2 = e["pos"]
		if bool(e.get("mutated", false)):
			_spawn_vfx_puff(ep + Vector2(randf_range(-10, 10), -58), Vector2(randf_range(-8, 8), -26.0), randf_range(4.0, 6.5), Color(0.86, 0.46, 0.98, 0.46), 1.3)
		elif b == "coal_mine" or b == "exo_foundry" or b == "mech_foundry" or b == "steam_pump" or b == "human_camp":
			_spawn_vfx_puff(ep + Vector2(randf_range(-8, 12), -64), Vector2(randf_range(-10, 6), -28.0), randf_range(4.5, 7.5), Color(0.76, 0.74, 0.70, 0.36), 1.45)
		elif b == "bio_hatchery" or b == "brood_hive" or b == "leviathan_spire":
			_spawn_vfx_puff(ep + Vector2(randf_range(-14, 14), -50), Vector2(randf_range(-10, 10), -22.0), randf_range(3.5, 5.5), Color(0.46, 0.98, 0.56, 0.50), 1.35)


func _tick_camera(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x += 1.0
	if dir.length_squared() > 0.01:
		_cam.position += dir.normalized() * (560.0 / _cam.zoom.x) * delta
		_clamp_camera()
	var z := lerpf(_cam.zoom.x, _zoom_target, clampf(delta * 10.0, 0.0, 1.0))
	_cam.zoom = Vector2(z, z)
	if _shake_strength > 0.1:
		_cam.offset = Vector2(randf_range(-_shake_strength, _shake_strength), randf_range(-_shake_strength, _shake_strength))
		_shake_strength = lerpf(_shake_strength, 0.0, clampf(delta * 9.0, 0.0, 1.0))
	else:
		_cam.offset = Vector2.ZERO


func _emit_camera_uv() -> void:
	var vp := get_viewport_rect().size / _cam.zoom.x
	var world_sz := Vector2(MAP_W * TILE_PX, MAP_H * TILE_PX)
	var tl := (_cam.position - vp * 0.5) / world_sz
	var sz := vp / world_sz
	camera_view_changed.emit(Rect2(tl, sz))


func _spawn_float_text(world_pos: Vector2, text_val: String, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.position = world_pos + Vector2(-46, -68)
	lbl.z_index = 90
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	add_child(lbl)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 44.0, 1.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.35).set_delay(0.45)
	tw.chain().tween_callback(lbl.queue_free)


func _pop_sprite(sp: Node2D) -> void:
	if sp == null:
		return
	var orig := sp.scale
	var tw := create_tween()
	tw.tween_property(sp, "scale", orig * 1.16, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(sp, "scale", orig, 0.18).set_ease(Tween.EASE_IN_OUT)


func _tick_shockwaves(delta: float) -> void:
	for i in range(_shockwaves.size() - 1, -1, -1):
		var sw: Dictionary = _shockwaves[i]
		sw["r"] = float(sw["r"]) + delta * 180.0
		var c: Color = sw["color"]
		c.a = maxf(0.0, 1.0 - float(sw["r"]) / float(sw["max_r"]))
		sw["color"] = c
		if float(sw["r"]) >= float(sw["max_r"]):
			_shockwaves.remove_at(i)


func _tick_ai_raids(delta: float) -> void:
	if GameState.crisis_paused or GameState.game_finished or delta <= 0.0:
		return
	_ai_raid_timer -= delta
	if _ai_raid_timer <= 0.0:
		_ai_raid_timer = 82.0
		var ai_citadels := entities.filter(func(e): return e["owner"] == "ai" and e["building"] == "enemy_citadel")
		if not ai_citadels.is_empty():
			var src: Dictionary = ai_citadels[randi() % ai_citadels.size()]
			var sp := AnimatedSprite2D.new()
			sp.sprite_frames = _get_sheet_frames("sheet_unit_mech", 144, 144, false)
			sp.modulate = Color(1.0, 0.45, 0.45, 1.0)
			sp.position = src["pos"]
			sp.offset = Vector2(0, -56)
			sp.scale = Vector2(0.50, 0.50)
			_ysort.add_child(sp)
			_play_anim(sp, "walk")
			_ai_raids.append({
				"node": sp, "pos": src["pos"],
				"end": _home_px,
				"hp": 110.0, "max_hp": 110.0, "atk": 14.0, "atk_timer": 0.5
			})
			AudioManager.play("horn", 0.12)
			GameState.add_log("⚠ 敌方 AI 文明派出袭扰军团，正逼近庄园！可调动常备军团截击！", "warn")

	# 孢子赤潮期间：未清理的野生虫穴每 12 秒暴动派出一波异虫袭扰！
	if GameState.active_crisis_id == "spores":
		_spores_riot_timer -= delta
		if _spores_riot_timer <= 0.0:
			_spores_riot_timer = 12.0
			var hives := entities.filter(func(e): return e["owner"] == "wild" and String(e.get("wild_enemy", "")) == "wild_hive")
			if not hives.is_empty():
				var hsrc: Dictionary = hives[randi() % hives.size()]
				var rsp := AnimatedSprite2D.new()
				rsp.sprite_frames = _get_sheet_frames("sheet_unit_swarm", 144, 144, false)
				rsp.modulate = Color(1.0, 0.55, 0.88, 1.0)
				rsp.position = hsrc["pos"]
				rsp.offset = Vector2(0, -56)
				rsp.scale = Vector2(0.50, 0.50)
				_ysort.add_child(rsp)
				_play_anim(rsp, "run")
				_ai_raids.append({
					"node": rsp, "pos": hsrc["pos"],
					"end": _home_px,
					"hp": 85.0, "max_hp": 85.0, "atk": 13.0, "atk_timer": 0.4,
					"is_riot_swarm": true
				})
				AudioManager.play("horn", 0.10)
				GameState.add_log("⚠ 孢子赤潮引发野生虫穴暴动，异虫群正扑向你的领地！", "warn")
	else:
		_spores_riot_timer = 6.0

	for i in range(_ai_raids.size() - 1, -1, -1):
		var rd: Dictionary = _ai_raids[i]
		var sp: AnimatedSprite2D = rd["node"]
		if float(rd["hp"]) <= 0.0:
			_spawn_dying_corpse(sp, rd["pos"] as Vector2, Color(0.96, 0.30, 0.24, 0.80))
			_ai_raids.remove_at(i)
			continue
		var rpos: Vector2 = rd["pos"]
		rd["atk_timer"] = maxf(0.0, float(rd["atk_timer"]) - delta)
		rd["attack_timer"] = maxf(0.0, float(rd.get("attack_timer", 0.0)) - delta)
		rd["hurt_timer"] = maxf(0.0, float(rd.get("hurt_timer", 0.0)) - delta)
		rd["hunting_resident"] = false
		var engaged := false
		var moved_r := false
		for u in _standing_units:
			if rpos.distance_to(u["pos"] as Vector2) <= ATTACK_RANGE:
				engaged = true
				if float(rd["atk_timer"]) <= 0.0:
					rd["atk_timer"] = 1.3
					var adir := ((u["pos"] as Vector2) - rpos).normalized()
					rd["attack_timer"] = 0.28
					rd["attack_dir"] = adir
					_spawn_vfx_puff(rpos + adir * 16.0 + Vector2(0, -18), adir * 22.0, 7.0, Color(1.0, 0.42, 0.32, 0.95), 0.14)
					_spawn_projectile(rpos + Vector2(0, -18), (u["pos"] as Vector2) + Vector2(0, -16), float(rd.get("atk", 11.0)), Color(0.86, 0.38, 0.96) if bool(rd.get("is_riot_swarm", false)) else Color(1.0, 0.34, 0.30), false, "unit", u, false)
				break
		if not engaged:
			# 若无军事单位拦截，主动追击并袭击 260px 内的居民 NPC！
			var res_target := _find_nearest_living_resident(rpos, 260.0)
			if not res_target.is_empty():
				rd["hunting_resident"] = true
				var rt_pos: Vector2 = res_target["pos"]
				var rtdiff := rt_pos - rpos
				if sp:
					sp.flip_h = rtdiff.x < 0.0
				if rtdiff.length() <= 34.0:
					engaged = true
					if float(rd["atk_timer"]) <= 0.0:
						rd["atk_timer"] = 1.25
						rd["attack_timer"] = 0.28
						_damage_resident(res_target, float(rd.get("atk", 13.0)))
				else:
					rpos += rtdiff.normalized() * 96.0 * delta
					rd["pos"] = rpos
					moved_r = true
			elif bool(rd.get("is_garrison", false)):
				var guard_p: Vector2 = rd.get("guard_pos", rpos)
				var chase_target := guard_p
				var best_ud := 280.0
				for u in _standing_units:
					var d_u := rpos.distance_to(u["pos"] as Vector2)
					if d_u < best_ud:
						best_ud = d_u
						chase_target = u["pos"] as Vector2
				var gdiff := chase_target - rpos
				if gdiff.length() > 14.0:
					rpos += gdiff.normalized() * 82.0 * delta
					rd["pos"] = rpos
					moved_r = true
					if sp:
						sp.flip_h = gdiff.x < 0.0
			else:
				var diff := (rd["end"] as Vector2) - rpos
				if diff.length() <= 24.0:
					if sp:
						sp.queue_free()
					_ai_raids.remove_at(i)
					AudioManager.play("hit")
					_shake_strength = 8.0
					if GameState.civ_stage >= 2 or _standing_units.size() >= 3:
						GameState.add_resources({"gold": 30.0})
						_spawn_float_text(_home_px, "🛡 击退袭扰 +30💰", Color(0.55, 0.92, 0.62))
						GameState.add_log("🛡 守军成功击退敌方袭扰部队，缴获 +30 贸易金币！", "good")
					else:
						GameState.spend({}, minf(GameState.resources["gold"], 35.0))
						GameState.morale = maxf(20.0, GameState.morale - 8.0)
						_spawn_float_text(_home_px, "⚠ 遭劫掠 -35💰", Color(0.98, 0.42, 0.36))
						GameState.add_log("⚠ 庄园遭敌军袭扰损失 35 金币！请尽快训练常备军团防御！", "warn")
					continue
				else:
					rpos += diff.normalized() * 68.0 * delta
					rd["pos"] = rpos
					moved_r = true
					if sp:
						sp.flip_h = diff.x < 0.0
		if sp and is_instance_valid(sp):
			var render_p := rpos
			var ht_t: float = float(rd.get("hurt_timer", 0.0))
			var at_t: float = float(rd.get("attack_timer", 0.0))
			if ht_t > 0.0:
				render_p += Vector2(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0))
				sp.modulate = Color(1.0, 0.85, 0.85, 1.0)
				_play_anim(sp, "hurt")
			else:
				sp.modulate = Color(1.0, 0.55, 0.88, 1.0) if bool(rd.get("is_riot_swarm", false)) else (Color(1.0, 0.36, 0.36, 1.0) if bool(rd.get("is_garrison", false)) else Color(1.0, 0.45, 0.45, 1.0))
				if at_t > 0.0 or engaged:
					_play_anim(sp, "attack")
				elif moved_r:
					_play_anim(sp, "run" if bool(rd.get("is_garrison", false)) else "walk")
				else:
					_play_anim(sp, "idle")
			sp.position = render_p
			sp.rotation = 0.0


func _clamp_camera() -> void:
	var max_w := float(MAP_W * TILE_PX)
	var max_h := float(MAP_H * TILE_PX)
	_cam.position.x = clampf(_cam.position.x, 120.0, max_w - 120.0)
	_cam.position.y = clampf(_cam.position.y, 120.0, max_h - 120.0)


func jump_camera_to_normalized(uv: Vector2) -> void:
	_cam.position = Vector2(clampf(uv.x, 0.02, 0.98) * MAP_W * TILE_PX, clampf(uv.y, 0.02, 0.98) * MAP_H * TILE_PX)
	_clamp_camera()


func _draw_hp_bar(pos: Vector2, width: float, ratio: float, fill_col: Color) -> void:
	var r := clampf(ratio, 0.0, 1.0)
	var bp := pos + Vector2(-width * 0.5, 0.0)
	_overlay.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(width + 2, 7.0)), Color(0.06, 0.05, 0.04, 0.90))
	_overlay.draw_rect(Rect2(bp, Vector2(width * r, 5.0)), fill_col)


func _draw_soft_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var steps := 20
	pts.resize(steps)
	for i in range(steps):
		var ang := float(i) * TAU / float(steps)
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	_overlay.draw_colored_polygon(pts, col)


func _draw_overlay() -> void:
	# 漂移柔光云影（极低透明度，给山谷赋予 2025 立体光影层次）
	for cs in _cloud_shadows:
		_draw_soft_ellipse(cs["pos"] as Vector2, float(cs["rx"]), float(cs["ry"]), Color(0.04, 0.06, 0.10, 0.07))

	for t in player_territories:
		_overlay.draw_arc(t["center"] as Vector2, float(t["radius"]), 0.0, TAU, 64, Color(0.92, 0.76, 0.38, 0.42), 2.2)

	for e in entities:
		var epos: Vector2 = e["pos"]
		if e["owner"] == "player" and (e["building"] == "well_tower" or e["building"] == "steam_pump"):
			_overlay.draw_arc(epos, 155.0, 0.0, TAU, 44, Color(0.36, 0.78, 0.92, 0.30), 1.6)
		elif e["owner"] == "player" and e["building"] == "watchtower" and String(e.get("task_type", "")) != "build":
			_overlay.draw_arc(epos, 240.0, 0.0, TAU, 48, Color(0.96, 0.78, 0.34, 0.22), 1.5)
		elif e["owner"] == "wild" and String(e["wild_enemy"]) != "":
			var c := Color(0.92, 0.54, 0.22, 0.62) if e["wild_enemy"] == "wild_mech" else Color(0.72, 0.36, 0.88, 0.62)
			_overlay.draw_arc(epos, 92.0, 0.0, TAU, 36, c, 2.0)
			var wmax := maxf(1.0, float(e.get("wild_max_hp", 100.0)))
			_draw_hp_bar(epos + Vector2(0, -68), 52.0, float(e.get("wild_hp", wmax)) / wmax, Color(0.96, 0.42, 0.24))
		elif e["owner"] == "ai" and int(e.get("enemy_hp", 0)) > 0:
			_overlay.draw_arc(epos, 145.0, 0.0, TAU, 40, Color(0.88, 0.26, 0.24, 0.72), 3.0)
			var emax := maxf(1.0, float(e.get("enemy_max_hp", 220.0)))
			_draw_hp_bar(epos + Vector2(0, -96), 76.0, float(e["enemy_hp"]) / emax, Color(0.94, 0.24, 0.24))

	if not selected_entity.is_empty():
		_overlay.draw_arc(selected_entity["pos"] as Vector2, 44.0, 0.0, TAU, 36, Color(0.98, 0.84, 0.42, 0.90), 2.5)

	# 建筑施工 / 升级 / 异化进度条
	for e in entities:
		var tt: String = e.get("task_type", "")
		if tt != "":
			var ratio := clampf(float(e["task_elapsed"]) / maxf(0.1, float(e["task_duration"])), 0.0, 1.0)
			var bar_w := 56.0
			var bp: Vector2 = (e["pos"] as Vector2) + Vector2(-bar_w * 0.5, -72.0)
			_overlay.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(bar_w + 2, 9.0)), Color(0.08, 0.06, 0.04, 0.92))
			var fill_col := Color(0.95, 0.74, 0.24) if tt != "mutate" else Color(0.76, 0.36, 0.96)
			_overlay.draw_rect(Rect2(bp, Vector2(bar_w * ratio, 7.0)), fill_col)

	# 劳工搬运物资视觉指示 + 受伤居民微缩血条
	for w in _workers:
		if bool(w.get("dead", false)):
			continue
		var wp: Vector2 = w["pos"]
		if String(w["state"]) == "returning":
			var badge_y := -56.0 if bool(w.get("is_caravan", false)) else -44.0
			_overlay.draw_circle(wp + Vector2(0, badge_y), 4.2, w["carry_color"] as Color)
			_overlay.draw_arc(wp + Vector2(0, badge_y), 4.5, 0.0, TAU, 12, Color(0.12, 0.10, 0.08, 0.85), 1.2)
		var whp := float(w.get("hp", 45.0))
		var wmax_r := maxf(1.0, float(w.get("max_hp", 45.0)))
		if whp < wmax_r and not (w.get("node", null) is Sprite2D):
			_draw_hp_bar(wp + Vector2(0, -48), 24.0, whp / wmax_r, Color(0.98, 0.42, 0.34))
	for tf in _idle_townsfolk:
		if bool(tf.get("dead", false)):
			continue
		var thp := float(tf.get("hp", 45.0))
		var tmax_r := maxf(1.0, float(tf.get("max_hp", 45.0)))
		if thp < tmax_r:
			_draw_hp_bar((tf["pos"] as Vector2) + Vector2(0, -48), 24.0, thp / tmax_r, Color(0.98, 0.42, 0.34))

	# 常备军团选中绿圈 + 实时血条
	for u in _standing_units:
		var up: Vector2 = u["pos"]
		if _army_selected:
			_overlay.draw_arc(up + Vector2(0, 4), 20.0, 0.0, TAU, 24, Color(0.32, 0.96, 0.46, 0.88), 2.2)
		var umax := maxf(1.0, float(u["max_hp"]))
		var hp_col := Color(0.34, 0.94, 0.48) if not bool(u["is_hybrid"]) else Color(0.96, 0.68, 0.24)
		_draw_hp_bar(up + Vector2(0, -54), 34.0, float(u["hp"]) / umax, hp_col)

	# AI 袭扰部队血条
	for rd in _ai_raids:
		var rp: Vector2 = rd["pos"]
		var rmax := maxf(1.0, float(rd["max_hp"]))
		_draw_hp_bar(rp + Vector2(0, -56), 40.0, float(rd["hp"]) / rmax, Color(0.98, 0.30, 0.28))

	# 右键行军绿色目标标（脉冲圆环 + 十字准星）
	if _march_marker_timer > 0.0:
		var a := clampf(_march_marker_timer / 3.5, 0.0, 1.0)
		var pulse := 14.0 + (1.0 - fmod(_march_marker_timer * 1.6, 1.0)) * 26.0
		var mc := Color(0.32, 0.98, 0.48, a)
		_overlay.draw_arc(_march_marker_pos, pulse, 0.0, TAU, 28, mc, 2.4)
		_overlay.draw_arc(_march_marker_pos, 10.0, 0.0, TAU, 20, mc, 2.0)
		_overlay.draw_line(_march_marker_pos + Vector2(-12, 0), _march_marker_pos + Vector2(12, 0), mc, 2.0)
		_overlay.draw_line(_march_marker_pos + Vector2(0, -12), _march_marker_pos + Vector2(0, 12), mc, 2.0)

	# 实时弹道轨迹（琥珀炮弹 / 翡翠强酸弹）
	for pr in _projectiles:
		var p1: Vector2 = pr["prev_pos"]
		var p2: Vector2 = pr["pos"]
		var pc: Color = pr["color"]
		_overlay.draw_line(p1, p2, pc, 3.2)
		_overlay.draw_circle(p2, 4.0, Color.WHITE)
		_overlay.draw_circle(p2, 3.0, pc)

	# 轨道补给空投舱着陆标与尾焰
	for pod in _supply_pods:
		if not bool(pod["landed"]):
			var lp: Vector2 = pod["land_pos"]
			var pp: Vector2 = pod["pos"]
			_overlay.draw_arc(lp, 26.0, 0.0, TAU, 24, Color(1.0, 0.82, 0.28, 0.78), 2.2)
			_overlay.draw_line(pp + Vector2(0, -16), pp + Vector2(0, -68), Color(1.0, 0.62, 0.20, 0.75), 4.0)

	# 轨道星炮金色轨道激光柱
	for bm in _orbital_beams:
		var bp: Vector2 = bm["pos"]
		var a := clampf(float(bm["timer"]) / maxf(0.1, float(bm["max_timer"])), 0.0, 1.0)
		var w := 28.0 * a + 6.0
		_overlay.draw_line(bp + Vector2(0, -820), bp, Color(1.0, 0.78, 0.20, a * 0.55), w * 1.6)
		_overlay.draw_line(bp + Vector2(0, -820), bp, Color(1.0, 0.96, 0.75, a * 0.95), w * 0.55)
		_overlay.draw_circle(bp, 34.0 * a + 10.0, Color(1.0, 0.86, 0.34, a * 0.65))

	# 脚步烟尘、劳作火星、枪口焰与受击火花微粒
	for pf in _vfx_puffs:
		var life_r := clampf(float(pf["life"]) / maxf(0.05, float(pf["max_life"])), 0.0, 1.0)
		var pc: Color = pf["col"] as Color
		pc.a *= life_r
		_overlay.draw_circle(pf["pos"] as Vector2, float(pf["r"]) * (0.55 + 0.45 * life_r), pc)

	for sw in _shockwaves:
		_overlay.draw_arc(sw["pos"] as Vector2, float(sw["r"]), 0.0, TAU, 36, sw["color"] as Color, 3.0)


func _rebuild_minimap() -> void:
	_minimap_img = Image.create(MAP_W, MAP_H, false, Image.FORMAT_RGBA8)
	var pal := [
		Color(0.10, 0.24, 0.36), Color(0.18, 0.42, 0.56), Color(0.26, 0.66, 0.76),
		Color(0.32, 0.46, 0.24), Color(0.26, 0.38, 0.19), Color(0.19, 0.32, 0.17),
		Color(0.30, 0.31, 0.35), Color(0.22, 0.38, 0.28), Color(0.72, 0.76, 0.82),
		Color(0.52, 0.42, 0.30)
	]
	for y in range(MAP_H):
		for x in range(MAP_W):
			_minimap_img.set_pixel(x, y, pal[tile_grid[y * MAP_W + x]])
	for e in entities:
		var ep: Vector2 = e["pos"]
		var tx := clampi(int(ep.x / TILE_PX), 3, MAP_W - 4)
		var ty := clampi(int(ep.y / TILE_PX), 3, MAP_H - 4)
		var col := Color(0.96, 0.80, 0.32)
		if e["owner"] == "wild" and String(e["wild_enemy"]) != "":
			col = Color(0.98, 0.52, 0.18) if e["wild_enemy"] == "wild_mech" else Color(0.80, 0.34, 0.96)
		elif e["owner"] == "ai":
			col = Color(0.96, 0.22, 0.22)
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				_minimap_img.set_pixel(tx + dx, ty + dy, col)
	_minimap_tex = ImageTexture.create_from_image(_minimap_img)
	minimap_updated.emit(_minimap_tex)


func get_entity_status_text(ent: Dictionary) -> String:
	if ent.is_empty():
		return ""
	var bldg: String = String(ent.get("building", ""))
	if ent.get("owner", "") == "wild":
		return "野生守矿强敌（HP %d） · 清剿扩张领地并获蓝图与+80💰" % int(float(ent.get("wild_hp", 0.0)))
	if ent.get("owner", "") == "ai":
		return "敌方核心主城（耐久 %d） · 配备防卫炮台与守军" % int(ent.get("enemy_hp", 0))
	match bldg:
		"human_camp":
			return "边陲方舟主城 · 4名初始劳工与领地核心"
		"house":
			var watered := _is_house_watered(ent["pos"] as Vector2)
			return "🏠 +5人口/+2居民 · " + ("💧 已通净水 (+民心)" if watered else "⚠ 未接入水源（请建深水井/蒸汽水泵）")
		"watchtower":
			return "🛡 自动防御哨戒塔 · 240px内自动射击敌袭与暴动虫群 (24伤/1.35s)"
		"well_tower":
			return "💧 覆盖 175px 民居净水并汲水"
		"steam_pump":
			return "💨 抗极寒供水 · 200px内工业建筑 +40% 效率"
		"trade_depot":
			return "💰 出口煤/生物质/木材换金 · 解锁黑市并提升贸易溢价"
		"coal_mine":
			return "⛏ 煤矿开采与搬运" + (" · 💨 已接蒸汽泵+40%" if _has_nearby_steam_pump(ent["pos"] as Vector2) else "")
		"bio_hatchery":
			return "🧬 采集生物质 · 孵化基础异虫 (75HP/12ATK)"
		"tech_armory":
			return "⚒ 解锁锻造蒸汽步枪 · 训练步枪兵 (110HP/18ATK)"
		"swarm_armory":
			return "⚒ 解锁培育强酸骨刃 · 孵化酸刃虫 (95HP/20ATK)"
		"exo_foundry":
			return "⚒ 解锁锻造T3外骨骼火炮 · 训练重装兵 (155HP/28ATK)"
		"brood_hive":
			return "🧬 高速采集生物质 · 孵化自愈狂暴虫 (135HP/26ATK)"
		"mech_foundry":
			return "🤖 训练T4脉冲机甲 (240HP/44ATK · 免疫极寒)"
		"leviathan_spire":
			return "👑 孵化T5利维坦巨兽 (560HP/70ATK · 全场限1只)"
		"orbital_cannon":
			var cd_txt := "就绪!" if _orbital_cooldown <= 0.0 else "充能 %ds" % int(ceil(_orbital_cooldown))
			return "☄ 轨道星炮主动轰炸 (180伤/45s冷却 · %s)" % cd_txt
		_:
			return "边陲设施"


func bldg_cn(b: String) -> String:
	match b:
		"human_camp": return "开拓方舟主城"
		"house": return "开拓民居"
		"watchtower": return "边陲哨戒塔"
		"well_tower": return "深水井 / 蓄水塔"
		"steam_pump": return "蒸汽水泵站"
		"trade_depot": return "边陲贸易驿站"
		"coal_mine": return "蒸汽采煤熔炉"
		"bio_hatchery": return "异星孵化菌毯"
		"tech_armory": return "科技兵工厂"
		"swarm_armory": return "生物武器巢"
		"exo_foundry": return "外骨骼火炮厂 (T3)"
		"brood_hive": return "狂暴基因母巢 (T3)"
		"mech_foundry": return "脉冲机甲厂 (T4)"
		"orbital_cannon": return "轨道星炮奇迹 (T5)"
		"leviathan_spire": return "利维坦母巢 (T5)"
		"enemy_citadel": return "敌方 AI 核心主城"
		_: return "空地"
