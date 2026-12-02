extends Node
## GameState Autoload — 核心经济、双轨卡牌解锁、动态种族演化、生态大事件、武器军团与编年史

signal resources_changed
signal cards_changed
signal shop_changed
signal evolution_changed
signal weapons_changed
signal army_changed(count: int, weapon_id: String)
signal quest_updated(step: int)
signal supply_drop_requested(grant: Dictionary)
signal pop_changed(pop: int, cap: int, eff: float)
signal buildings_changed
signal time_of_day_changed(hour: float, is_night: bool)
signal market_updated
signal crisis_updated(seconds_left: float, next_crisis: String, active_crisis: String)
signal crisis_popup_requested(crisis_id: String)
signal log_added(msg: String, kind: String)
signal game_ended(victory: bool, summary: String)

const CHRONICLE_PATH := "user://evolution_frontier_chronicle.json"

# 开局配置（由 SetupScreen 写入）
var selected_leader: String = "pioneer_miner"
var map_seed: int = 0
var ai_difficulty: String = "normal"

# 实时经济资源（新增水资源 water！）
var resources: Dictionary = {
	"water": 110.0,
	"food": 120.0,
	"wood": 140.0,
	"coal": 30.0,
	"biomass": 25.0,
	"gold": 140.0
}
var morale: float = 85.0
var total_residents: int = 6
var busy_residents: int = 4
var population: int = 6
var pop_cap: int = 8
var morale_efficiency: float = 1.0
var _upkeep_accum: float = 0.0
var black_market_discount: bool = false
var prosperity_level: int = 1
var reroll_cost: int = 15

# 动态边陲大宗行情与限时商队订单
var market_prices: Dictionary = {"wood": 1.3, "coal": 2.1, "biomass": 2.1, "water": 1.4}
var market_trends: Dictionary = {"wood": 0, "coal": 1, "biomass": 0, "water": 0}
var _market_timer: float = 25.0
var _contract_tick_accum: float = 0.0
var trade_contracts: Array[Dictionary] = []

# 卡牌拥有状态 { card_id: { "copies": int, "star": int } }
var owned_cards: Dictionary = {}
var shop_offers: Array[String] = []

# 动态种族演化状态
var tech_points: float = 0.0
var swarm_points: float = 0.0
var tech_pct: float = 0.0
var swarm_pct: float = 0.0
var civ_stage: int = 0
var civ_type: String = "human" # human | pure_tech | pure_swarm | tech_swarm
var civ_title: String = "原始人类聚落（白板开荒）"
var tech_ceiling: String = "通用人类 T1～T2"
var riot_triggered: bool = false

# 武器与军团库存
var weapons: Dictionary = {
	"basic_spear": 2,
	"steam_rifle": 0,
	"acid_blade": 0,
	"exo_cannon": 0
}
var standing_army_count: int = 0
var active_army_weapon: String = "basic_spear"
var quest_step: int = 0 # 0=抽卡建1座建筑, 1=训练3只部队, 2=全选右键打守矿野怪, 3=演化定型/科技虫族并攻陷AI主城, 4=全部达成
var last_unlocked_building: String = ""
var built_counts: Dictionary = {}
var active_synergies: Dictionary = {"tech": 0, "swarm": 0}

# 冰汽式生态大事件节拍器
var crisis_timer: float = 55.0
var crisis_active_timer: float = 0.0
var next_crisis_id: String = "spores" # spores | blizzard
var active_crisis_id: String = ""
var crisis_paused: bool = false
var day_hour: float = 8.0
var is_night: bool = false
var _day_emit_accum: float = 0.0
var game_speed: float = 1.0 # 0.0=暂停, 1.0=正常, 2.0=2倍速
var game_finished: bool = false

# 局外编年史数据
var chronicle: Dictionary = {
	"unlocked_civs": [],
	"wins": 0,
	"history": []
}


func _ready() -> void:
	load_chronicle()
	roll_new_seed()


func roll_new_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	map_seed = rng.randi_range(100000, 9999999)
	return map_seed


func reset_run(keep_custom_seed: bool = false) -> void:
	start_new_run(keep_custom_seed)


func start_new_run(keep_custom_seed: bool = false) -> void:
	if not keep_custom_seed or map_seed <= 0:
		roll_new_seed()
	game_finished = false
	crisis_paused = false
	riot_triggered = false
	black_market_discount = false
	prosperity_level = 1

	resources = {
		"water": 120.0,
		"food": 130.0,
		"wood": 150.0,
		"coal": 35.0,
		"biomass": 30.0,
		"gold": 150.0
	}
	morale = 88.0
	total_residents = 6
	busy_residents = 4
	population = total_residents
	pop_cap = 8
	morale_efficiency = 1.15
	_upkeep_accum = 0.0
	tech_points = 0.0
	swarm_points = 0.0
	owned_cards.clear()
	weapons = {
		"basic_spear": 2,
		"steam_rifle": 0,
		"acid_blade": 0,
		"exo_cannon": 0
	}
	standing_army_count = 0
	active_army_weapon = "basic_spear"
	quest_step = 0
	last_unlocked_building = ""
	built_counts.clear()

	# 开拓领主特质加成
	match selected_leader:
		"pioneer_miner":
			resources["coal"] += 45.0
			resources["wood"] += 40.0
			grant_card("coal_mine", false)
		"bio_scholar":
			resources["biomass"] += 50.0
			resources["food"] += 40.0
			grant_card("bio_hatchery", false)
		"black_market_envoy":
			resources["gold"] += 90.0
			grant_card("trade_depot", false)

	crisis_timer = 50.0
	crisis_active_timer = 0.0
	next_crisis_id = "spores"
	active_crisis_id = ""
	day_hour = 8.0
	is_night = false
	_day_emit_accum = 0.0
	market_prices = {"wood": 1.3, "coal": 2.1, "biomass": 2.1, "water": 1.4}
	market_trends = {"wood": 0, "coal": 1, "biomass": 0, "water": 0}
	_market_timer = 25.0
	_contract_tick_accum = 0.0
	trade_contracts.clear()
	trade_contracts.append(_roll_contract(""))
	trade_contracts.append(_roll_contract(str(trade_contracts[0]["res"])))

	recompute_evolution()
	reroll_shop(true)
	resources_changed.emit()
	cards_changed.emit()
	weapons_changed.emit()
	army_changed.emit(standing_army_count, active_army_weapon)
	quest_updated.emit(quest_step)
	pop_changed.emit(population, pop_cap, morale_efficiency)
	buildings_changed.emit()
	time_of_day_changed.emit(day_hour, is_night)
	market_updated.emit()
	add_log("开拓船迫降成功！建立白板人类聚落，请抽卡建造首座建筑并清剿守矿野怪。", "info")


func add_log(msg: String, kind: String = "info") -> void:
	log_added.emit(msg, kind)


func can_afford(cost_dict: Dictionary, gold_cost: float = 0.0) -> bool:
	if resources["gold"] < gold_cost:
		return false
	for k in cost_dict.keys():
		if resources.get(k, 0.0) < float(cost_dict[k]):
			return false
	return true


func spend(cost_dict: Dictionary, gold_cost: float = 0.0) -> bool:
	if not can_afford(cost_dict, gold_cost):
		return false
	resources["gold"] -= gold_cost
	for k in cost_dict.keys():
		resources[k] = max(0.0, resources.get(k, 0.0) - float(cost_dict[k]))
	resources_changed.emit()
	return true


func add_resources(delta: Dictionary) -> void:
	for k in delta.keys():
		resources[k] = max(0.0, resources.get(k, 0.0) + float(delta[k]))
	resources_changed.emit()


func get_card_star(card_id: String) -> int:
	if not owned_cards.has(card_id):
		return 0
	return owned_cards[card_id]["star"]


func get_card_copies(card_id: String) -> int:
	if not owned_cards.has(card_id):
		return 0
	return owned_cards[card_id]["copies"]


func is_building_unlocked(building_type: String) -> bool:
	if building_type == "human_camp" or building_type == "well_tower" or building_type == "house" or building_type == "watchtower":
		return true
	for cid in owned_cards.keys():
		var c: Dictionary = CardDatabase.get_card(cid)
		if c.get("building_type", "") == building_type:
			return true
	return false


func get_building_card_id(building_type: String) -> String:
	for cid in CardDatabase.cards.keys():
		if CardDatabase.cards[cid].get("building_type", "") == building_type:
			return cid
	return ""


func buy_shop_card(slot_idx: int) -> bool:
	if slot_idx < 0 or slot_idx >= shop_offers.size():
		return false
	var cid := shop_offers[slot_idx]
	if cid == "":
		return false
	var c: Dictionary = CardDatabase.get_card(cid)
	var price: float = float(c.get("buy_gold", 35))
	if not spend({}, price):
		add_log("贸易金币不足，无法购买「%s」（需 %d 金币）。" % [c["name"], int(price)], "warn")
		return false

	shop_offers[slot_idx] = ""
	shop_changed.emit()
	AudioManager.play("coin")
	grant_card(cid, true)
	return true


func grant_card(cid: String, notify: bool = true) -> void:
	var c: Dictionary = CardDatabase.get_card(cid)
	if c.is_empty():
		return
	if c["category"] == "resource" or c["category"] == "instant":
		var grant: Dictionary = c.get("res_grant", {"wood": 55.0, "food": 55.0})
		add_resources(grant)
		if c.get("race", "") == "tech":
			add_evolution_weight(6.0, 0.0)
		elif c.get("race", "") == "swarm":
			add_evolution_weight(0.0, 6.0)
		supply_drop_requested.emit(grant)
		if notify:
			add_log("空投补给抵达：「%s」资源舱已降落入库！" % c["name"], "good")
		return

	if not owned_cards.has(cid):
		owned_cards[cid] = {"copies": 1, "star": 1}
		var btype: String = str(c.get("building_type", ""))
		if btype != "":
			last_unlocked_building = btype
		if c["id"] == "black_market_charter":
			black_market_discount = true
		if notify:
			add_log("解锁蓝图「%s」（★1星）！可直接点击下方金色快捷建造！" % c["name"], "good")
	else:
		owned_cards[cid]["copies"] += 1
		var copies: int = owned_cards[cid]["copies"]
		var old_star: int = owned_cards[cid]["star"]
		var new_star := 1
		if copies >= 9:
			new_star = 3
		elif copies >= 3:
			new_star = 2
		owned_cards[cid]["star"] = new_star
		if new_star > old_star and notify:
			add_log("★ 合成升星！「%s」晋升 %d 星蓝图，现可消耗贸易金币与实体资源升级建筑！" % [c["name"], new_star], "gold")
		elif notify:
			add_log("收集「%s」（%d/3 张升 2 星）。" % [c["name"], copies], "info")

	_update_synergies()
	cards_changed.emit()


func reforge_card(cid: String) -> bool:
	if not owned_cards.has(cid) or owned_cards[cid]["copies"] <= 1:
		add_log("仅多余副本（≥2张）可进行卡牌重铸。", "warn")
		return false
	owned_cards[cid]["copies"] -= 1
	var refund := int(CardDatabase.get_card(cid).get("buy_gold", 30) * 0.65)
	add_resources({"gold": float(refund)})
	cards_changed.emit()
	add_log("重铸冗余卡牌「%s」，回收 %d 贸易金币。" % [CardDatabase.get_card(cid)["name"], refund], "info")
	return true


func reroll_shop(free: bool = false) -> bool:
	if not free:
		if not spend({}, float(reroll_cost)):
			add_log("刷新卡池需要 %d 贸易金币。" % reroll_cost, "warn")
			return false
		AudioManager.play("click")
	shop_offers = CardDatabase.roll_shop(prosperity_level, tech_pct, swarm_pct, civ_type, 5)
	shop_changed.emit()
	return true


func set_built_counts(counts: Dictionary) -> void:
	built_counts = counts.duplicate()
	buildings_changed.emit()


func has_built(bldg_type: String) -> bool:
	return int(built_counts.get(bldg_type, 0)) > 0


func get_building_cost(bldg: String) -> Dictionary:
	match bldg:
		"house":
			return {"res": {"wood": 30.0}, "gold": 15.0, "workers": 0}
		"well_tower":
			return {"res": {"wood": 35.0}, "gold": 20.0, "workers": 1}
		"watchtower":
			return {"res": {"wood": 35.0, "coal": 20.0}, "gold": 30.0, "workers": 1}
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


func check_building_affordable(bldg: String) -> Dictionary:
	var cost: Dictionary = get_building_cost(bldg)
	var workers_need: int = int(cost.get("workers", 0))
	if get_idle_residents() < workers_need:
		return {"ok": false, "reason": "缺闲人"}
	var gold_need: float = float(cost.get("gold", 0.0))
	if float(resources.get("gold", 0.0)) < gold_need:
		return {"ok": false, "reason": "缺金"}
	var res_dict: Dictionary = cost.get("res", {})
	for k in res_dict.keys():
		var rk: String = str(k)
		if float(resources.get(rk, 0.0)) < float(res_dict[rk]):
			match rk:
				"wood": return {"ok": false, "reason": "缺木"}
				"coal": return {"ok": false, "reason": "缺煤"}
				"water": return {"ok": false, "reason": "缺水"}
				"biomass": return {"ok": false, "reason": "缺生物"}
				"food": return {"ok": false, "reason": "缺粮"}
				_: return {"ok": false, "reason": "缺料"}
	return {"ok": true, "reason": ""}


func trade_export(res_key: String, amount: float = 30.0) -> bool:
	if resources.get(res_key, 0.0) < amount:
		add_log("仓库 %s 不足 %d，无法出口贸易。" % [_res_cn(res_key), int(amount)], "warn")
		return false
	var rate: float = float(market_prices.get(res_key, 1.4))
	if black_market_discount:
		rate *= 1.2
	var depot_bonus: float = minf(0.45, float(int(built_counts.get("trade_depot", 0))) * 0.15)
	rate *= (1.0 + depot_bonus)
	var earned := roundf(amount * rate)
	resources[res_key] -= amount
	resources["gold"] += earned
	resources_changed.emit()
	AudioManager.play("coin")
	add_log("商队出口 %d %s，换取 +%d 贸易金币！" % [int(amount), _res_cn(res_key), int(earned)], "gold")
	return true


func _roll_contract(avoid_res: String = "") -> Dictionary:
	var templates: Array[Dictionary] = [
		{"title": "北方矿业急单", "res": "coal", "amount": 40, "reward_gold": 115, "reward_card_race": "tech", "time_left": 80.0},
		{"title": "异星样本采集令", "res": "biomass", "amount": 40, "reward_gold": 115, "reward_card_race": "swarm", "time_left": 80.0},
		{"title": "开拓舰队木材契约", "res": "wood", "amount": 50, "reward_gold": 95, "reward_card_race": "tech", "time_left": 75.0},
		{"title": "荒漠商队净水急需", "res": "water", "amount": 45, "reward_gold": 105, "reward_card_race": "swarm", "time_left": 75.0}
	]
	var candidates: Array[Dictionary] = []
	for t in templates:
		if str(t["res"]) != avoid_res:
			candidates.append(t)
	if candidates.is_empty():
		candidates = templates
	var pick: Dictionary = candidates[randi() % candidates.size()].duplicate()
	pick["id"] = "ct_%d_%d" % [randi() % 99999, int(day_hour * 100.0)]
	return pick


func tick_market(delta: float) -> void:
	if crisis_paused or game_finished:
		return
	var dirty: bool = false
	while trade_contracts.size() < 2:
		var avoid: String = str(trade_contracts[0]["res"]) if not trade_contracts.is_empty() else ""
		trade_contracts.append(_roll_contract(avoid))
		dirty = true

	for i in range(trade_contracts.size()):
		var ct: Dictionary = trade_contracts[i]
		ct["time_left"] = float(ct.get("time_left", 60.0)) - delta
		if float(ct["time_left"]) <= 0.0:
			var other_res: String = str(trade_contracts[1 - i]["res"]) if trade_contracts.size() == 2 else ""
			trade_contracts[i] = _roll_contract(other_res)
			dirty = true

	_market_timer -= delta
	if _market_timer <= 0.0:
		_market_timer = 25.0
		var bases: Dictionary = {"wood": 1.3, "coal": 2.1, "biomass": 2.1, "water": 1.4}
		for k in bases.keys():
			var rk: String = str(k)
			var base_p: float = float(bases[rk])
			var mult: float = randf_range(0.78, 1.28)
			if active_crisis_id == "blizzard" and (rk == "coal" or rk == "water"):
				mult *= 1.55
			elif active_crisis_id == "spores" and rk == "biomass":
				mult *= 1.45
			var new_p: float = snappedf(base_p * mult, 0.05)
			market_prices[rk] = new_p
			if new_p >= base_p * 1.12:
				market_trends[rk] = 1
			elif new_p <= base_p * 0.88:
				market_trends[rk] = -1
			else:
				market_trends[rk] = 0
		dirty = true

	_contract_tick_accum += delta
	if dirty or _contract_tick_accum >= 1.0:
		_contract_tick_accum = 0.0
		market_updated.emit()


func complete_contract(idx: int) -> bool:
	if idx < 0 or idx >= trade_contracts.size():
		return false
	var ct: Dictionary = trade_contracts[idx]
	var res_key: String = str(ct.get("res", "wood"))
	var amount: float = float(ct.get("amount", 30))
	if float(resources.get(res_key, 0.0)) < amount:
		add_log("库存 %s 不足 %d，无法交付订单「%s」！" % [_res_cn(res_key), int(amount), str(ct.get("title", ""))], "warn")
		return false
	resources[res_key] = maxf(0.0, float(resources.get(res_key, 0.0)) - amount)
	var reward_gold: float = float(ct.get("reward_gold", 100))
	resources["gold"] = float(resources.get("gold", 0.0)) + reward_gold
	var race_hint: String = str(ct.get("reward_card_race", "tech"))
	var loot_cid: String = CardDatabase.roll_loot_card(race_hint)
	AudioManager.play("coin")
	grant_card(loot_cid, true)
	add_log("📜 商队订单「%s」交付成功！获得 +%d💰 + 蓝图卡！" % [str(ct.get("title", "")), int(reward_gold)], "gold")
	var other_res: String = str(trade_contracts[1 - idx]["res"]) if trade_contracts.size() == 2 else ""
	trade_contracts[idx] = _roll_contract(other_res)
	resources_changed.emit()
	market_updated.emit()
	return true


func black_market_import(res_key: String, amount: float = 30.0) -> bool:
	if not has_built("trade_depot"):
		add_log("需至少拥有 1 座建成的「边陲贸易驿站」才能启用黑市商队！", "warn")
		return false
	var mult := 1.5 if black_market_discount else 2.5
	var gold_cost := roundf(amount * mult)
	if not spend({}, gold_cost):
		add_log("黑市进口需要 %d 贸易金币。" % int(gold_cost), "warn")
		return false
	add_resources({res_key: amount})
	add_log("黑市商队紧急运抵 +%d %s（花费 %d 金币）。" % [int(amount), _res_cn(res_key), int(gold_cost)], "info")
	return true


func forge_weapon(weapon_id: String) -> bool:
	match weapon_id:
		"steam_rifle":
			if not has_built("tech_armory"):
				add_log("需先在地图上建成「蒸汽步枪工坊」才能锻造！", "warn")
				return false
			if not spend({"coal": 25.0, "wood": 20.0}, 35.0):
				add_log("锻造蒸汽步枪需：35金币 + 25煤 + 20木。", "warn")
				return false
		"acid_blade":
			if not has_built("swarm_armory"):
				add_log("需先在地图上建成「强酸骨刃巢穴」才能培育！", "warn")
				return false
			if not spend({"biomass": 35.0}, 30.0):
				add_log("培育强酸骨刃需：30金币 + 35生物质。", "warn")
				return false
		"exo_cannon":
			if not has_built("exo_foundry"):
				add_log("需先在地图上建成「外骨骼火炮厂 (T3)」才能锻造！", "warn")
				return false
			if not spend({"coal": 45.0, "wood": 30.0}, 75.0):
				add_log("锻造 T3 外骨骼火炮需：75金币 + 45煤 + 30木。", "warn")
				return false
		_:
			return false

	weapons[weapon_id] = weapons.get(weapon_id, 0) + 1
	weapons_changed.emit()
	add_log("兵工厂锻造完成：获得 1 套「%s」，可在左下角一键换装！" % weapon_cn(weapon_id), "good")
	return true


func set_army_count(n: int) -> void:
	var clamped: int = maxi(0, n)
	var changed: bool = (standing_army_count != clamped)
	standing_army_count = clamped
	if changed:
		army_changed.emit(standing_army_count, active_army_weapon)
	if quest_step == 1 and standing_army_count >= 3:
		notify_quest_event("army_ready")


func equip_army_weapon(weapon_id: String) -> void:
	if not weapons.has(weapon_id):
		return
	active_army_weapon = weapon_id
	army_changed.emit(standing_army_count, active_army_weapon)
	add_log("常备军团已换装「%s」！" % weapon_cn(weapon_id), "gold")


func consume_weapon_for_unit(weapon_id: String) -> bool:
	if weapon_id == "basic_spear":
		return true
	var stock: int = int(weapons.get(weapon_id, 0))
	if stock > 0:
		weapons[weapon_id] = stock - 1
		weapons_changed.emit()
		return true
	return false


func get_idle_residents() -> int:
	return maxi(0, total_residents - busy_residents)


func recruit_resident(count: int = 1) -> void:
	var prev: int = total_residents
	total_residents = mini(pop_cap, total_residents + maxi(0, count))
	population = total_residents
	if total_residents != prev:
		pop_changed.emit(population, pop_cap, morale_efficiency)


func assign_residents(count: int) -> bool:
	if count <= 0:
		return true
	if get_idle_residents() < count:
		return false
	busy_residents += count
	pop_changed.emit(population, pop_cap, morale_efficiency)
	return true


func release_residents(count: int) -> void:
	busy_residents = maxi(0, busy_residents - maxi(0, count))
	pop_changed.emit(population, pop_cap, morale_efficiency)


func add_pop_cap(delta_cap: int) -> void:
	pop_cap = maxi(1, pop_cap + delta_cap)
	pop_changed.emit(population, pop_cap, morale_efficiency)


func change_population(delta_pop: int) -> void:
	total_residents = maxi(0, total_residents + delta_pop)
	if busy_residents > total_residents:
		busy_residents = total_residents
	population = total_residents
	pop_changed.emit(population, pop_cap, morale_efficiency)


func on_resident_killed(was_busy: bool) -> void:
	total_residents = maxi(0, total_residents - 1)
	if was_busy:
		busy_residents = maxi(0, busy_residents - 1)
	if busy_residents > total_residents:
		busy_residents = total_residents
	population = total_residents
	morale = clampf(morale - 4.0, 0.0, 100.0)
	morale_efficiency = 0.55 if morale < 40.0 else (1.15 if morale >= 80.0 else 1.0)
	resources_changed.emit()
	pop_changed.emit(population, pop_cap, morale_efficiency)
	add_log("一名居民遭怪物袭击阵亡！民心 -4%%（剩余居民 %d）" % total_residents, "warn")
	if (morale <= 0.0 or total_residents <= 0) and not game_finished:
		game_finished = true
		game_ended.emit(false, "聚落居民尽数覆灭或民心崩溃，边陲开拓计划彻底失败！")


func tick_survival_upkeep(delta: float) -> void:
	if crisis_paused or game_finished:
		return
	_upkeep_accum += delta
	if _upkeep_accum < 8.0:
		return
	_upkeep_accum = 0.0

	var food_need: float = float(total_residents) * 1.2
	var water_need: float = float(total_residents) * 1.0
	var coal_need: float = float(total_residents) * 0.9 if active_crisis_id == "blizzard" else 0.0

	var shortages: Array[String] = []
	if float(resources.get("food", 0.0)) < food_need:
		shortages.append("断粮")
	resources["food"] = maxf(0.0, float(resources.get("food", 0.0)) - food_need)

	if float(resources.get("water", 0.0)) < water_need:
		shortages.append("缺水")
	resources["water"] = maxf(0.0, float(resources.get("water", 0.0)) - water_need)

	if coal_need > 0.0:
		if float(resources.get("coal", 0.0)) < coal_need:
			shortages.append("失温")
		resources["coal"] = maxf(0.0, float(resources.get("coal", 0.0)) - coal_need)

	if not shortages.is_empty():
		morale = maxf(0.0, morale - 10.0)
	else:
		morale = minf(100.0, morale + 2.5)
		if total_residents < pop_cap and float(resources.get("food", 0.0)) >= 30.0 and float(resources.get("water", 0.0)) >= 30.0 and morale >= 60.0:
			recruit_resident(1)
			add_log("👶 聚落物资充沛，吸引 1 名新流民加入（空闲居民 +1）！", "good")

	morale_efficiency = 0.55 if morale < 40.0 else (1.15 if morale >= 80.0 else 1.0)
	if not shortages.is_empty():
		add_log("⚠ 缺水/断粮/失温（%s）！民心下降至 %d%%！" % ["/".join(shortages), int(morale)], "warn")

	resources_changed.emit()
	pop_changed.emit(population, pop_cap, morale_efficiency)

	if morale <= 0.0 and not game_finished:
		game_finished = true
		game_ended.emit(false, "民心彻底崩溃，边陲开拓聚落陷入瓦解！")


func notify_quest_event(event_id: String) -> void:
	var prev_step: int = quest_step
	var msg: String = ""
	match event_id:
		"built":
			if quest_step < 1:
				quest_step = 1
				msg = "🎯 阶段目标 1 达成：已建成首座设施！奖励 +40💰，等待营地孵化/训练出 3 只部队。"
		"army_ready":
			if quest_step < 2:
				quest_step = 2
				msg = "🎯 阶段目标 2 达成：常备军团已满 3 只！奖励 +40💰，全选部队右键攻打守矿野怪！"
		"wild_cleared":
			if quest_step < 3:
				quest_step = 3
				msg = "🎯 阶段目标 3 达成：守矿野怪已清剿！奖励 +40💰，演化定型或异化为科技虫族并攻陷 AI 主城！"
		"evolved":
			if quest_step == 3:
				quest_step = 4
				msg = "🎯 阶段目标 4 达成：文明演化定型！奖励 +40💰，率领军团制霸边陲！"
		"victory":
			if quest_step < 4:
				quest_step = 4
				msg = "🎯 终极目标达成：攻陷敌方主城！奖励 +40💰，文明制霸边陲！"
		_:
			return

	if quest_step > prev_step:
		add_resources({"gold": 40.0})
		quest_updated.emit(quest_step)
		if msg != "":
			add_log(msg, "gold")
		if quest_step == 1 and standing_army_count >= 3:
			notify_quest_event("army_ready")
		elif quest_step == 3 and civ_type != "human":
			notify_quest_event("evolved")


func add_evolution_weight(tech_delta: float, swarm_delta: float) -> void:
	tech_points = max(0.0, tech_points + tech_delta)
	swarm_points = max(0.0, swarm_points + swarm_delta)
	recompute_evolution()


func recompute_evolution() -> void:
	var total := tech_points + swarm_points
	if total < 10.0:
		tech_pct = 0.0 if total <= 0.0 else roundf(tech_points / total * 100.0)
		swarm_pct = 0.0 if total <= 0.0 else roundf(swarm_points / total * 100.0)
		civ_stage = 0
		civ_type = "human"
		civ_title = "原始人类聚落（白板开荒）"
		tech_ceiling = "通用人类 T1～T2"
	else:
		tech_pct = roundf(tech_points / total * 100.0)
		swarm_pct = 100.0 - tech_pct
		if total >= 65.0:
			prosperity_level = 3
		elif total >= 28.0:
			prosperity_level = max(prosperity_level, 2)

		if tech_pct >= 62.0:
			civ_type = "pure_tech"
			civ_stage = 3 if (total >= 80.0 and get_card_star("orbital_star_cannon") > 0) else 2
			civ_title = "纯种：科技族 · 钢铁纪元"
			tech_ceiling = "解锁科技族 T1～T5 最终科技"
		elif swarm_pct >= 62.0:
			civ_type = "pure_swarm"
			civ_stage = 3 if (total >= 80.0 and get_card_star("leviathan_spire") > 0) else 2
			civ_title = "纯种：虫族 · 吞噬蜂群"
			tech_ceiling = "解锁虫族 T1～T5 最终科技"
		elif total >= 28.0 and tech_pct >= 30.0 and swarm_pct >= 30.0:
			civ_type = "tech_swarm"
			civ_stage = 2
			civ_title = "混血衍生：科技虫族（机械蜂群）"
			tech_ceiling = "双族 T1～T3（锁 T4/T5，支持跨族火炮虫群混装！）"
		else:
			civ_stage = 1
			civ_type = "human"
			civ_title = "边陲人类城邦（倾向萌芽）"
			tech_ceiling = "通用人类 T1～T2"

	if not riot_triggered and total >= 50.0 and not game_finished:
		riot_triggered = true
		crisis_paused = true
		crisis_popup_requested.emit("riot")

	if civ_type != "human" and quest_step == 3:
		notify_quest_event("evolved")

	evolution_changed.emit()


func tick_day_cycle(delta: float) -> void:
	if crisis_paused or game_finished:
		return
	day_hour = fmod(day_hour + delta * 0.24, 24.0)
	var night_now: bool = (day_hour >= 20.5 or day_hour < 5.5)
	var phase_changed: bool = (night_now != is_night)
	is_night = night_now
	_day_emit_accum += delta
	if phase_changed or _day_emit_accum >= 0.5:
		_day_emit_accum = 0.0
		time_of_day_changed.emit(day_hour, is_night)


func tick_crisis_clock(delta: float) -> void:
	if crisis_paused or game_finished:
		return
	if active_crisis_id != "":
		crisis_active_timer -= delta
		if crisis_active_timer <= 0.0:
			add_log("生态大事件「%s」已平息，边陲重归短暂宁静。" % crisis_cn(active_crisis_id), "good")
			active_crisis_id = ""
			crisis_timer = 65.0
			next_crisis_id = "blizzard" if next_crisis_id == "spores" else "spores"
	else:
		crisis_timer -= delta
		if crisis_timer <= 0.0:
			active_crisis_id = next_crisis_id
			crisis_active_timer = 30.0
			crisis_paused = true
			AudioManager.play("crisis", 0.02)
			crisis_popup_requested.emit(active_crisis_id)

	crisis_updated.emit(crisis_active_timer if active_crisis_id != "" else crisis_timer, next_crisis_id, active_crisis_id)


func resolve_crisis_choice(crisis_id: String, choice_idx: int) -> void:
	crisis_paused = false
	match crisis_id:
		"spores":
			if choice_idx == 0:
				# 顺势原地异化转科技虫族
				spend({}, min(resources["gold"], 60.0))
				add_evolution_weight(12.0, 26.0)
				grant_card("fury_brood_hive", true)
				add_log("你吸收了酸雨孢子基因！虫族占比飙升，向「科技虫族」迈进！", "gold")
			else:
				spend({}, min(resources["gold"], 120.0))
				morale = max(20.0, morale - 8.0)
				add_evolution_weight(16.0, 0.0)
				add_log("启动全城净化封锁：保住纯科技路线，消耗维修经费。", "info")
		"blizzard":
			if choice_idx == 0:
				spend({}, min(resources["gold"], 70.0))
				add_resources({"coal": 40.0})
				add_evolution_weight(22.0, 0.0)
				morale = min(100.0, morale + 10.0)
				add_log("紧急架设燃煤供暖核心：领民安全度过 -60°C 寒潮，科技倾向提升！", "good")
			else:
				morale = max(15.0, morale - 18.0)
				add_resources({"food": -25.0})
				add_evolution_weight(0.0, 14.0)
				add_log("颁布《绝境配给法典》硬扛严寒：保住虫族纯度，但民心受挫。", "warn")
		"riot":
			if choice_idx == 0:
				morale = max(15.0, morale - 15.0)
				if tech_points >= swarm_points:
					add_evolution_weight(25.0, 0.0)
				else:
					add_evolution_weight(0.0, 25.0)
				add_log("铁腕同化令：强制推进纯种演化进度！", "warn")
			else:
				morale = min(100.0, morale + 20.0)
				add_resources({"gold": 80.0})
				add_evolution_weight(14.0, 14.0)
				add_log("签署《双元共生宪章》：民心大振 +80 贸易金币，开启稳定混血之路！", "good")
	morale_efficiency = 0.55 if morale < 40.0 else (1.15 if morale >= 80.0 else 1.0)
	resources_changed.emit()
	pop_changed.emit(population, pop_cap, morale_efficiency)


func trigger_victory(reason: String) -> void:
	if game_finished:
		return
	game_finished = true
	notify_quest_event("victory")
	chronicle["wins"] = int(chronicle.get("wins", 0)) + 1
	var unlocked: Array = chronicle.get("unlocked_civs", [])
	if not unlocked.has(civ_type):
		unlocked.append(civ_type)
		chronicle["unlocked_civs"] = unlocked
	var hist: Array = chronicle.get("history", [])
	hist.append({
		"civ_title": civ_title,
		"civ_type": civ_type,
		"reason": reason
	})
	chronicle["history"] = hist
	save_chronicle()
	game_ended.emit(true, reason)


func load_chronicle() -> void:
	if not FileAccess.file_exists(CHRONICLE_PATH):
		return
	var f := FileAccess.open(CHRONICLE_PATH, FileAccess.READ)
	if f:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			chronicle = parsed


func save_chronicle() -> void:
	var f := FileAccess.open(CHRONICLE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(chronicle, "\t"))


func _update_synergies() -> void:
	var t := 0
	var s := 0
	for cid in owned_cards.keys():
		var c: Dictionary = CardDatabase.get_card(cid)
		if c.get("race", "") == "tech":
			t += 1
		elif c.get("race", "") == "swarm":
			s += 1
	active_synergies = {"tech": t, "swarm": s}


func _res_cn(k: String) -> String:
	match k:
		"water": return "净水"
		"food": return "粮食"
		"wood": return "木材"
		"coal": return "煤炭"
		"biomass": return "生物质"
		"gold": return "贸易金币"
		_: return k


func weapon_cn(w: String) -> String:
	match w:
		"basic_spear": return "开拓长矛"
		"steam_rifle": return "蒸汽步枪 (T2)"
		"acid_blade": return "强酸骨刃 (T2)"
		"exo_cannon": return "外骨骼火炮 (T3)"
		_: return w


func crisis_cn(c: String) -> String:
	match c:
		"spores": return "孢子赤潮与野巢暴动"
		"blizzard": return "极寒大冰期 (-60°C)"
		"riot": return "异化50%民心危机"
		_: return c
