class_name RoomCatalog
extends RefCounted
## 房间目录：把生态、事件、掉落表、房间模板、贴图主题都建在**代码里**。
## 等数值阶段再搬到 data/*.tres，届时这里只留加载逻辑。

var biomes: Dictionary = {}       # StringName -> BiomeDef
var events: Dictionary = {}       # StringName -> EventDef
var boss_events: Array = []       # Array[EventDef]（category = "boss"）
var rooms: Array = []             # Array[RoomDef]
var corridors: Array = []         # Array[CorridorDef]
var tiles: Dictionary = {}        # RoomDef.Type -> RoomTiles（按房间类型的默认主题）
var tile_themes: Dictionary = {}  # StringName -> RoomTiles（6 套中世纪地牢墙/地主题）

var ground_common: LootTable
var ground_rich: LootTable
var chest_common: LootTable
var chest_rich: LootTable


static func build() -> RoomCatalog:
	var catalog := RoomCatalog.new()
	catalog._build_biomes()
	catalog._build_events()
	catalog._build_loot()
	catalog._build_tiles()
	catalog._build_corridors()
	catalog._build_rooms()
	return catalog


# ---------------------------------------------------------------- 生态

func _build_biomes() -> void:
	biomes[&"forest"] = _biome(&"forest", "森林", [48, 49], 52, Color(0.72, 0.95, 0.65), 1.0, [
		_prop("", "tree", Color(0.28, 0.58, 0.32), 2, 4, true, 7.0),
		_prop("", "bush", Color(0.32, 0.62, 0.36), 3, 6, false, 5.0),
		_prop("", "rock", Color(0.42, 0.44, 0.48), 0, 2, false, 5.0),
	])
	biomes[&"stone_hall"] = _biome(&"stone_hall", "石殿", [49, 52], 48, Color(0.86, 0.90, 1.0), 1.2, [
		_prop("res://assets/props/candle_red.png", "", Color.WHITE, 1, 3, false, 4.0),
		_prop("res://assets/props/bench.png", "", Color.WHITE, 1, 2, false, 5.0),
		_prop("res://assets/props/bookshelf.png", "", Color.WHITE, 0, 2, true, 6.0),
	])
	biomes[&"crypt"] = _biome(&"crypt", "墓穴", [52, 48], 49, Color(0.62, 0.62, 0.92), 1.5, [
		_prop("res://assets/props/tombstone.png", "", Color.WHITE, 2, 5, true, 5.0),
		_prop("res://assets/props/grave_cross.png", "", Color.WHITE, 1, 3, false, 4.0),
		_prop("res://assets/props/candle_blue.png", "", Color.WHITE, 1, 3, false, 4.0),
	])
	biomes[&"workshop"] = _biome(&"workshop", "废弃工坊", [48, 49], 52, Color(1.0, 0.78, 0.52), 1.1, [
		_prop("res://assets/props/barrel.png", "", Color.WHITE, 2, 4, true, 5.0),
		_prop("res://assets/props/anvil.png", "", Color.WHITE, 1, 2, true, 6.0),
		_prop("res://assets/props/stool.png", "", Color.WHITE, 1, 3, false, 4.0),
	])


func _biome(id: StringName, name: String, floors: Array, accent: int,
		light: Color, san: float, props: Array) -> BiomeDef:
	var b := BiomeDef.new()
	b.id = id
	b.display_name = name
	b.floor_tiles = floors
	b.accent_tile = accent
	b.light_color = light
	b.san_drain_mult = san
	b.props = props
	return b


func _prop(sprite: String, shape: String, color: Color,
		cmin: int, cmax: int, collides: bool, radius: float) -> Dictionary:
	return {
		"sprite": sprite, "shape": shape, "color": color,
		"count_min": cmin, "count_max": cmax,
		"collides": collides, "radius": radius,
	}


# ---------------------------------------------------------------- 事件

func _build_events() -> void:
	_add_event(&"whisper_echo", "低语回响", "墙面泛起低语，理智缓缓流失。", 10, &"hostile")
	_add_event(&"ghost_merchant", "商人残影", "一个模糊的身影愿意与你交易。", 5, &"beneficial")
	_add_event(&"corpse_awaken", "尸群苏醒", "地砖下的尸体开始蠕动。", 6, &"hostile")
	_add_event(&"ember_relit", "灯焰重燃", "熄灭的灯重新亮起，房间变暖。", 7, &"beneficial")
	_add_event(&"ground_collapse", "地面塌陷", "脚下传出空响，地板开始碎裂。", 6, &"hostile")
	_add_event(&"fog_veil", "迷雾", "视野被压缩，远处的声音变得模糊。", 8, &"neutral")
	_add_event(&"seal_rune", "封印符文", "地板上浮现一圈古老符文。", 5, &"neutral")
	_add_event(&"starfall", "碎星坠落", "天花板落下发光的碎片。", 4, &"beneficial")

	# Boss 事件（Boss 由事件实现，房间本身仍是普通/特殊房）
	_add_boss_event(&"boss_warden", "守宝者", "遗迹深处的守卫苏醒了，堵住了去路。")
	_add_boss_event(&"boss_echo", "回响之躯", "整条走廊的低语汇聚成一个形体。")
	_add_boss_event(&"boss_choir", "无面唱诗班", "墙里传出合唱，地面开始塌陷。")
	_add_boss_event(&"boss_husk", "空壳君王", "前一位被困者的容器在这里站了起来。")


func _add_boss_event(id: StringName, name: String, desc: String) -> void:
	var e := EventDef.new()
	e.id = id
	e.display_name = name
	e.description = desc
	e.weight = 1
	e.category = &"boss"
	events[id] = e
	boss_events.append(e)


func _add_event(id: StringName, name: String, desc: String, weight: int, category: StringName) -> void:
	var e := EventDef.new()
	e.id = id
	e.display_name = name
	e.description = desc
	e.weight = weight
	e.category = category
	events[id] = e


# ---------------------------------------------------------------- 掉落表

func _build_loot() -> void:
	ground_common = _loot([
		_entry(&"material_tier1", 40, 1, 1, 1),
		_entry(&"potion_health", 20, 1, 1, 1),
		_entry(&"potion_san", 15, 1, 1, 1),
		_entry(&"scroll_fireball", 10, 1, 1, 2),
		_entry(&"material_tier2", 5, 1, 1, 2),
	])
	ground_rich = _loot([
		_entry(&"material_tier2", 30, 1, 1, 2),
		_entry(&"scroll_fireball", 20, 1, 1, 2),
		_entry(&"potion_health", 20, 1, 1, 1),
		_entry(&"core_lamp", 8, 1, 1, 3),
		_entry(&"core_flame", 7, 1, 1, 3),
		_entry(&"core_guard", 5, 1, 1, 3),
	])
	chest_common = _loot([
		_entry(&"material_tier1", 40, 2, 4, 1),
		_entry(&"potion_health", 25, 1, 2, 1),
		_entry(&"scroll_fireball", 20, 1, 1, 2),
		_entry(&"material_tier2", 10, 1, 1, 2),
	])
	chest_rich = _loot([
		_entry(&"material_tier2", 30, 2, 3, 2),
		_entry(&"core_lamp", 15, 1, 1, 3),
		_entry(&"core_flame", 15, 1, 1, 3),
		_entry(&"core_guard", 12, 1, 1, 3),
		_entry(&"scroll_fireball", 20, 1, 1, 2),
	])


func _loot(entries: Array) -> LootTable:
	var t := LootTable.new()
	t.entries = entries
	return t


func _entry(id: StringName, weight: int, lo: int, hi: int, rarity: int) -> Dictionary:
	return {"item_id": id, "weight": weight, "min": lo, "max": hi, "rarity": rarity}


# ---------------------------------------------------------------- 房间贴图主题（自绘中世纪地牢图集 11×6）

func _build_tiles() -> void:
	# 6 套中世纪地牢贴图主题（4 深/中暗 + 2 浅色），每套含 4 个地板变种 + 1 点缀 + 4 方向墙 + 1 关闭门 + 1 打开门
	var dark_slate := _medieval_theme(&"dark_slate", "深暗青石", 0)
	var obsidian_crypt := _medieval_theme(&"obsidian_crypt", "黑曜墓石", 1)
	_medieval_theme(&"mossy_cobble", "苔藓古砖", 2)
	_medieval_theme(&"weathered_limestone", "风化石灰", 3)
	var sandstone_ruin := _medieval_theme(&"sandstone_ruin", "浅砂岩砖", 4)
	var vessel_sanctum := _medieval_theme(&"vessel_sanctum", "冷青圣石", 5)

	# 四类房间的默认贴图主题（模板未指定 tile_theme_ids 或回退时使用）
	tiles[RoomDef.Type.NORMAL] = dark_slate
	tiles[RoomDef.Type.SPECIAL] = obsidian_crypt
	tiles[RoomDef.Type.VESSEL] = vessel_sanctum
	tiles[RoomDef.Type.RUIN] = sandstone_ruin


func _medieval_theme(id: StringName, name: String, row: int) -> RoomTiles:
	var base := row * 11
	var t := RoomTiles.new()
	t.id = id
	t.display_name = name
	t.use_custom_atlas = true
	t.atlas_cols = 11
	t.floor_pool = [base + 0, base + 1, base + 2, base + 3]
	t.accent = base + 4
	t.wall_primary = base + 5
	t.wall_alt = base + 6
	t.wall_top = base + 7
	t.wall_bottom = base + 8
	t.door = base + 9
	t.door_open = base + 10
	tile_themes[id] = t
	return t


func tiles_for(type: int) -> RoomTiles:
	return tiles.get(type, tiles.get(RoomDef.Type.NORMAL))


func tile_theme_by_id(id: StringName) -> RoomTiles:
	return tile_themes.get(id, null)


# ---------------------------------------------------------------- 走廊模板

func _build_corridors() -> void:
	var stone := CorridorDef.new()
	stone.id = &"corridor_stone"
	stone.display_name = "石砌走廊"
	stone.width = 3
	stone.curve_amount = 0.20
	stone.biome_ids = [&"forest", &"stone_hall", &"workshop"]
	stone.tile_theme_ids = [&"dark_slate", &"mossy_cobble", &"weathered_limestone"]
	stone.ground_table = ground_common
	stone.ground_min = 0
	stone.ground_max = 2
	stone.chest_table = chest_common
	stone.chest_min = 0
	stone.chest_max = 1
	stone.chest_locked_chance = 0.20
	stone.max_structures = 1
	stone.structure_allowed = [&"lamp"]
	corridors.append(stone)

	var ruined := CorridorDef.new()
	ruined.id = &"corridor_ruined"
	ruined.display_name = "废弃回廊"
	ruined.width = 3
	ruined.curve_amount = 0.28
	ruined.biome_ids = [&"crypt", &"workshop"]
	ruined.tile_theme_ids = [&"obsidian_crypt", &"mossy_cobble", &"sandstone_ruin"]
	ruined.ground_table = ground_common
	ruined.ground_min = 1
	ruined.ground_max = 3
	ruined.chest_table = chest_rich
	ruined.chest_min = 0
	ruined.chest_max = 1
	ruined.chest_locked_chance = 0.35
	ruined.max_structures = 2
	ruined.structure_allowed = [&"lamp", &"flame"]
	corridors.append(ruined)


func random_corridor_def(rng: RandomNumberGenerator) -> CorridorDef:
	if corridors.is_empty():
		return null
	return corridors[rng.randi_range(0, corridors.size() - 1)]


# ---------------------------------------------------------------- 房间模板

func _build_rooms() -> void:
	# --- 普通房间（小）---
	_add_room(_room(&"normal_hall", "小厅", RoomDef.Type.NORMAL, &"hall", "小厅",
		RoomShape.SizeClass.SMALL, 1, 2,
		[&"forest", &"stone_hall", &"workshop"], ground_common, 1, 3,
		chest_common, 0, 1, 0.15, 1, [&"lamp", &"flame"], 0.15, false,
		[&"dark_slate", &"mossy_cobble", &"weathered_limestone"]))
	_add_room(_room(&"normal_storage", "储藏室", RoomDef.Type.NORMAL, &"storage", "储藏室",
		RoomShape.SizeClass.SMALL, 1, 2,
		[&"workshop", &"stone_hall"], ground_common, 3, 5,
		chest_common, 1, 2, 0.25, 1, [&"lamp"], 0.10, false,
		[&"dark_slate", &"weathered_limestone", &"sandstone_ruin"]))
	_add_room(_room(&"normal_corridor", "石廊", RoomDef.Type.NORMAL, &"corridor", "石廊",
		RoomShape.SizeClass.SMALL, 1, 2,
		[&"stone_hall", &"crypt"], ground_common, 0, 2,
		chest_common, 0, 0, 0.0, 2, [&"lamp", &"flame"], 0.20, false,
		[&"dark_slate", &"obsidian_crypt", &"mossy_cobble"]))

	# --- 特殊房间（中）---
	_add_room(_room(&"special_altar", "祭坛", RoomDef.Type.SPECIAL, &"altar", "祭坛",
		RoomShape.SizeClass.MEDIUM, 1, 2,
		[&"crypt", &"stone_hall"], ground_rich, 0, 1,
		chest_rich, 1, 1, 0.10, 0, [], 0.60, false,
		[&"obsidian_crypt", &"vessel_sanctum"]))
	_add_room(_room(&"special_cell", "囚室", RoomDef.Type.SPECIAL, &"cell", "囚室",
		RoomShape.SizeClass.MEDIUM, 1, 2,
		[&"crypt", &"workshop"], ground_common, 1, 2,
		chest_common, 1, 2, 0.75, 0, [], 0.25, false,
		[&"obsidian_crypt", &"dark_slate", &"mossy_cobble"]))
	_add_room(_room(&"special_puzzle", "谜题厅", RoomDef.Type.SPECIAL, &"puzzle", "谜题厅",
		RoomShape.SizeClass.MEDIUM, 2, 3,
		[&"stone_hall", &"forest"], ground_common, 0, 1,
		chest_rich, 1, 1, 0.50, 1, [&"lamp"], 0.30, false,
		[&"weathered_limestone", &"obsidian_crypt", &"vessel_sanctum"]))

	# --- 容器房间（中）---
	_add_room(_room(&"vessel_empty", "空壳厅", RoomDef.Type.VESSEL, &"empty_vessel", "空壳厅",
		RoomShape.SizeClass.MEDIUM, 2, 3,
		[&"stone_hall", &"crypt"], ground_common, 1, 2,
		chest_common, 0, 1, 0.10, 3, [&"lamp", &"flame"], 0.20, true,
		[&"vessel_sanctum", &"weathered_limestone"]))

	# --- 遗迹房间（小/中/大）---
	_add_room(_room(&"ruin_small", "小遗迹", RoomDef.Type.RUIN, &"ruin_small", "小遗迹",
		RoomShape.SizeClass.SMALL, 1, 3,
		[&"forest", &"stone_hall"], ground_common, 1, 3,
		chest_common, 1, 1, 0.30, 2, [&"lamp", &"flame"], 0.25, false,
		[&"mossy_cobble", &"sandstone_ruin", &"weathered_limestone"]))
	_add_room(_room(&"ruin_mid", "中遗迹", RoomDef.Type.RUIN, &"ruin_mid", "中遗迹",
		RoomShape.SizeClass.MEDIUM, 2, 3,
		[&"stone_hall", &"crypt"], ground_rich, 2, 4,
		chest_rich, 1, 2, 0.40, 3, [&"lamp", &"flame"], 0.35, false,
		[&"sandstone_ruin", &"weathered_limestone", &"mossy_cobble"]))
	_add_room(_room(&"ruin_large", "大遗迹", RoomDef.Type.RUIN, &"ruin_large", "大遗迹",
		RoomShape.SizeClass.LARGE, 2, 4,
		[&"crypt", &"stone_hall"], ground_rich, 3, 5,
		chest_rich, 2, 3, 0.50, 4, [&"lamp", &"flame", &"guard"], 0.45, false,
		[&"sandstone_ruin", &"obsidian_crypt", &"weathered_limestone"]))


func _room(id: StringName, name: String, type: int, kind: StringName, kind_name: String,
		size_class: int, door_min: int, door_max: int,
		biome_ids: Array, ground: LootTable, gmin: int, gmax: int,
		chest: LootTable, cmin: int, cmax: int, locked: float,
		max_struct: int, allowed: Array, event_chance: float,
		vessel: bool = false, tile_theme_ids: Array = []) -> RoomDef:
	var r := RoomDef.new()
	r.id = id
	r.display_name = name
	r.type = type as RoomDef.Type
	r.kind = kind
	r.kind_name = kind_name
	r.size_class = size_class
	r.door_min = door_min
	r.door_max = door_max
	r.biome_ids = biome_ids
	r.tile_theme_ids = tile_theme_ids
	r.ground_table = ground
	r.ground_min = gmin
	r.ground_max = gmax
	r.chest_table = chest
	r.chest_min = cmin
	r.chest_max = cmax
	r.chest_locked_chance = locked
	r.max_structures = max_struct
	r.structure_allowed = allowed
	r.event_ids = events.keys()
	r.event_chance = event_chance
	r.has_vessel = vessel
	return r


func _add_room(room: RoomDef) -> void:
	rooms.append(room)


# ---------------------------------------------------------------- 查询

func get_pool(type: int) -> Array:
	var out := []
	for room in rooms:
		if room.type == type:
			out.append(room)
	return out


func random_def(rng: RandomNumberGenerator, type: int) -> RoomDef:
	var pool := get_pool(type)
	if pool.is_empty():
		return null
	return pool[rng.randi_range(0, pool.size() - 1)]
