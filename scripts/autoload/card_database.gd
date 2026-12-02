extends Node
## CardDatabase Autoload — 1~5 费文明卡池（含随机资源给付卡、水资源建筑、双种族建筑/武器与纯种 T4/T5 终极）

const COST_COLORS := {
	1: Color(0.68, 0.74, 0.82, 1.0),
	2: Color(0.24, 0.82, 0.56, 1.0),
	3: Color(0.28, 0.66, 0.98, 1.0),
	4: Color(0.74, 0.40, 0.98, 1.0),
	5: Color(0.98, 0.74, 0.22, 1.0),
}

var cards: Dictionary = {}


func _ready() -> void:
	_init_cards()


func _init_cards() -> void:
	var list: Array[Dictionary] = [
		# ---- 随机资源给付卡（直接补充实体资源） ----
		{
			"id": "res_water_convoy",
			"name": "净水罐车补给",
			"cost": 1, "buy_gold": 20, "category": "resource",
			"res_grant": {"water": 65.0, "food": 35.0},
			"building_type": "", "race": "neutral", "traits": ["资源卡", "净水"],
			"desc": "立即获得 +65 净水储量、+35 粮食，缓解缺水或极寒冰封危机。",
			"upgrade_gold": 0, "upgrade_res": {},
			"art": "res://assets/art/crisis_blizzard.png", "pure_only": ""
		},
		{
			"id": "res_coal_vein",
			"name": "煤炭勘探补给",
			"cost": 1, "buy_gold": 25, "category": "resource",
			"res_grant": {"coal": 55.0, "wood": 30.0},
			"building_type": "", "race": "tech", "traits": ["资源卡", "科技"],
			"desc": "立即获得 +55 煤炭、+30 木材，并提升少量科技族倾向。",
			"upgrade_gold": 0, "upgrade_res": {},
			"art": "res://assets/art/card_furnace.png", "pure_only": ""
		},
		{
			"id": "res_bio_pod",
			"name": "异星生物质舱",
			"cost": 1, "buy_gold": 25, "category": "resource",
			"res_grant": {"biomass": 60.0, "food": 30.0},
			"building_type": "", "race": "swarm", "traits": ["资源卡", "虫族"],
			"desc": "立即获得 +60 生物质、+30 粮食，并提升少量虫族倾向。",
			"upgrade_gold": 0, "upgrade_res": {},
			"art": "res://assets/art/card_hive.png", "pure_only": ""
		},
		# ---- 水资源与基础建筑蓝图 ----
		{
			"id": "steam_pump",
			"name": "蒸汽水泵站",
			"cost": 1, "buy_gold": 35, "category": "building",
			"building_type": "steam_pump", "race": "tech", "traits": ["水资源", "科技"],
			"desc": "沿河/泉眼抽取净水，为周边熔炉提供 +40% 蒸汽动力，寒潮可破冰！",
			"upgrade_gold": 100, "upgrade_res": {"coal": 30, "wood": 30},
			"art": "res://assets/art/card_furnace.png", "pure_only": ""
		},
		{
			"id": "coal_mine",
			"name": "蒸汽采煤熔炉",
			"cost": 1, "buy_gold": 35, "category": "building",
			"building_type": "coal_mine", "race": "tech", "traits": ["建筑", "科技"],
			"desc": "解锁建造「采煤熔炉」：产煤并提升科技族占比，近水源产出 +40%。",
			"upgrade_gold": 110, "upgrade_res": {"wood": 45, "water": 30},
			"art": "res://assets/art/card_furnace.png", "pure_only": ""
		},
		{
			"id": "bio_hatchery",
			"name": "异星孵化菌毯",
			"cost": 1, "buy_gold": 35, "category": "building",
			"building_type": "bio_hatchery", "race": "swarm", "traits": ["建筑", "虫族"],
			"desc": "解锁建造「孵化菌毯」：产生物质并腐化周边水源为酸水（产出+50%）。",
			"upgrade_gold": 100, "upgrade_res": {"biomass": 45},
			"art": "res://assets/art/card_hive.png", "pure_only": ""
		},
		{
			"id": "trade_depot",
			"name": "边陲贸易驿站",
			"cost": 1, "buy_gold": 30, "category": "building",
			"building_type": "trade_depot", "race": "neutral", "traits": ["建筑", "商贸"],
			"desc": "解锁建造「贸易驿站」：持续产出贸易金币，支撑抽卡与实体升级。",
			"upgrade_gold": 95, "upgrade_res": {"wood": 40},
			"art": "res://assets/art/bg_title.png", "pure_only": ""
		},
		# ---- 种族武器与法令 ----
		{
			"id": "steam_rifle_forge",
			"name": "蒸汽步枪工坊",
			"cost": 2, "buy_gold": 55, "category": "weapon",
			"weapon_id": "steam_rifle", "building_type": "tech_armory", "race": "tech", "traits": ["武器", "科技"],
			"desc": "解锁 T2「蒸汽步枪」锻造权，前期清剿守矿野怪主力武器。",
			"upgrade_gold": 160, "upgrade_res": {"coal": 40, "wood": 30},
			"art": "res://assets/art/card_exo_cannon.png", "pure_only": ""
		},
		{
			"id": "acid_gland_pit",
			"name": "强酸骨刃巢穴",
			"cost": 2, "buy_gold": 55, "category": "weapon",
			"weapon_id": "acid_blade", "building_type": "swarm_armory", "race": "swarm", "traits": ["武器", "虫族"],
			"desc": "解锁 T2「强酸骨刃」培育权，极度克制失控机甲与科技重甲！",
			"upgrade_gold": 150, "upgrade_res": {"biomass": 60},
			"art": "res://assets/art/card_acid_blade.png", "pure_only": ""
		},
		{
			"id": "black_market_charter",
			"name": "黑市商路特许",
			"cost": 2, "buy_gold": 50, "category": "edict",
			"building_type": "", "race": "neutral", "traits": ["法令", "商贸"],
			"desc": "黑市进口溢价降至 1.5x，出口售价 +20%，并立即获 +45 金币。",
			"upgrade_gold": 140, "upgrade_res": {"wood": 30},
			"art": "res://assets/art/civ_tech.png", "pure_only": ""
		},
		# ---- T3 跨族混血核心 ----
		{
			"id": "exo_cannon_works",
			"name": "外骨骼火炮 (T3)",
			"cost": 3, "buy_gold": 80, "category": "weapon",
			"weapon_id": "exo_cannon", "building_type": "exo_foundry", "race": "tech", "traits": ["科技T3", "可混装"],
			"desc": "解锁 T3「外骨骼火炮」！科技虫族可直接武装高速虫群！",
			"upgrade_gold": 280, "upgrade_res": {"coal": 75, "water": 40},
			"art": "res://assets/art/card_exo_cannon.png", "pure_only": ""
		},
		{
			"id": "fury_brood_hive",
			"name": "狂暴母巢 (T3)",
			"cost": 3, "buy_gold": 80, "category": "building",
			"building_type": "brood_hive", "race": "swarm", "traits": ["虫族T3", "可混装"],
			"desc": "解锁 T3「狂暴母巢」：极速产生物质与精锐异虫兵源。",
			"upgrade_gold": 260, "upgrade_res": {"biomass": 90},
			"art": "res://assets/art/card_hive.png", "pure_only": ""
		},
		# ---- 纯种 T4 / T5 终极 ----
		{
			"id": "pulse_mech_foundry",
			"name": "脉冲机甲厂 (T4)",
			"cost": 4, "buy_gold": 130, "category": "building",
			"building_type": "mech_foundry", "race": "tech", "traits": ["纯科技T4"],
			"desc": "【纯科技限定】解锁 T4 重装脉冲机甲，无视极寒冻伤。",
			"upgrade_gold": 420, "upgrade_res": {"coal": 120, "water": 60},
			"art": "res://assets/art/civ_tech.png", "pure_only": "pure_tech"
		},
		{
			"id": "orbital_star_cannon",
			"name": "轨道星炮 (T5)",
			"cost": 5, "buy_gold": 200, "category": "wonder",
			"building_type": "orbital_cannon", "race": "tech", "traits": ["纯科技T5", "终极"],
			"desc": "【纯科技终极】建成后解锁全图轨道轰炸，瓦解敌方防线！",
			"upgrade_gold": 650, "upgrade_res": {"coal": 180, "water": 100},
			"art": "res://assets/art/civ_tech.png", "pure_only": "pure_tech"
		},
		{
			"id": "leviathan_spire",
			"name": "利维坦母巢 (T5)",
			"cost": 5, "buy_gold": 200, "category": "wonder",
			"building_type": "leviathan_spire", "race": "swarm", "traits": ["纯虫族T5", "终极"],
			"desc": "【纯虫族终极】孵化利维坦巨兽，以生物洪流吞噬敌城！",
			"upgrade_gold": 620, "upgrade_res": {"biomass": 220},
			"art": "res://assets/art/civ_swarm.png", "pure_only": "pure_swarm"
		}
	]
	for item in list:
		cards[item["id"]] = item


func get_card(card_id: String) -> Dictionary:
	return cards.get(card_id, {})


func get_cost_color(cost: int) -> Color:
	return COST_COLORS.get(cost, Color.WHITE)


func roll_shop(prosperity_level: int, tech_pct: float, swarm_pct: float, civ_type: String, count: int = 5) -> Array[String]:
	var pool: Array[String] = []
	var weights: Array[float] = []
	for cid in cards.keys():
		var c: Dictionary = cards[cid]
		var cost: int = c["cost"]
		if cost == 4 and prosperity_level < 2:
			continue
		if cost == 5 and prosperity_level < 3:
			continue
		var pure_only: String = c.get("pure_only", "")
		if pure_only != "" and civ_type == "tech_swarm":
			continue
		if pure_only == "pure_tech" and civ_type == "pure_swarm":
			continue
		if pure_only == "pure_swarm" and civ_type == "pure_tech":
			continue

		var w := 12.0
		if c["category"] == "resource":
			w = 17.0
		elif cost == 1:
			w = 18.0
		elif cost == 2:
			w = 15.0
		elif cost == 3:
			w = 12.0 if prosperity_level >= 2 else 6.0
		elif cost == 4:
			w = 8.0
		elif cost == 5:
			w = 5.0

		if c["race"] == "tech" and tech_pct >= 30.0:
			w *= 1.3
		elif c["race"] == "swarm" and swarm_pct >= 30.0:
			w *= 1.3

		pool.append(cid)
		weights.append(w)

	var result: Array[String] = []
	if pool.is_empty():
		return result
	var total_w := 0.0
	for w in weights:
		total_w += w
	for i in range(count):
		var pick := randf() * total_w
		var acc := 0.0
		var chosen := pool[0]
		for j in range(pool.size()):
			acc += weights[j]
			if pick <= acc:
				chosen = pool[j]
				break
		result.append(chosen)
	return result


func roll_loot_card(race_hint: String) -> String:
	var candidates: Array[String] = []
	for cid in cards.keys():
		var c: Dictionary = cards[cid]
		if c["race"] == race_hint and c["cost"] <= 3 and c["category"] != "resource":
			candidates.append(cid)
	if candidates.is_empty():
		return "coal_mine"
	return candidates[randi() % candidates.size()]
