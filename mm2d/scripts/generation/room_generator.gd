class_name RoomGenerator
extends RefCounted
## 房间生成器（纯函数，无节点、不碰全局 RNG）。
##
## 顺序固定（保证同种子同结果）：
##   外形（RoomShapeGenerator） → 生态 → 贴图主题（派生种子） → 塔位结构 → 生态物件 → 宝箱 → 地面物品 → 事件 → 空容器
##
## 所有摆放都发生在**房间外形的地板格**上（不再假设矩形）。

const MAX_PLACE_TRIES := 320


static func generate(seed: int, def: RoomDef, biomes: Dictionary, events: Dictionary,
		tile_themes: Dictionary = {}) -> RoomInstance:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	var inst := RoomInstance.new()
	inst.room_id = def.id
	inst.room_name = def.display_name
	inst.room_type = def.type
	inst.kind = def.kind
	inst.kind_name = def.kind_name
	inst.seed_used = seed
	inst.has_vessel = def.has_vessel

	# 1) 外形（用派生种子，改外形不影响后面的随机序列）
	inst.shape = RoomShapeGenerator.generate(
		seed * 31 + 17, def.size_class, def.door_min, def.door_max
	)
	var shape := inst.shape

	# 2) 生态
	inst.biome = _pick_biome(rng, def, biomes)

	# 2b) 贴图主题（用派生种子，保证确定性且不扰动后续随机序列）
	inst.tile_theme = _pick_tile_theme(seed * 53 + 29, def, tile_themes)

	# 禁止摆放：门洞通道、出生点附近、容器位置
	var blocked := shape.corridor_cells()
	var spawn := shape.spawn_tile()
	blocked[spawn] = true
	blocked[spawn + Vector2i(0, -1)] = true
	blocked[spawn + Vector2i(-1, 0)] = true
	blocked[spawn + Vector2i(1, 0)] = true

	var center := shape.center_tile()
	inst.vessel_tile = center
	if def.has_vessel:
		for dx in [-2, -1, 0, 1, 2]:
			for dy in [-2, -1, 0, 1, 2]:
				blocked[center + Vector2i(dx, dy)] = true

	var occupied: Dictionary = {}

	# 3) 塔位结构：靠墙、离中心远、彼此间隔开
	for tile in _pick_structure_tiles(rng, shape, def.max_structures, blocked):
		occupied[tile] = true
		inst.structures.append({
			"tile": tile,
			"world": tile_to_world(tile),
			"allowed": def.structure_allowed.duplicate(),
			"supplies_energy": true,
		})

	# 4) 生态物件
	if inst.biome != null:
		for spec in inst.biome.props:
			var count := rng.randi_range(int(spec.get("count_min", 1)), int(spec.get("count_max", 1)))
			for i in count:
				var tile := _find_free_tile(rng, shape, blocked, occupied)
				if tile == Vector2i(9999, 9999):
					break
				occupied[tile] = true
				inst.props.append({
					"tile": tile,
					"world": tile_to_world(tile),
					"spec": spec.duplicate(true),
				})

	# 5) 宝箱
	var chest_count := rng.randi_range(def.chest_min, def.chest_max)
	for i in chest_count:
		var tile := _find_free_tile(rng, shape, blocked, occupied)
		if tile == Vector2i(9999, 9999):
			break
		occupied[tile] = true
		var locked := rng.randf() < def.chest_locked_chance
		var loot := []
		var rarity := 1
		if def.chest_table != null:
			loot = def.chest_table.roll_many(rng, rng.randi_range(1, 2))
			rarity = def.chest_table.peak_rarity(loot)
		inst.chests.append({
			"tile": tile,
			"world": tile_to_world(tile),
			"locked": locked,
			"rarity": rarity,
			"sprite": _chest_sprite(locked, rarity),
			"loot": loot,
		})

	# 6) 地面物品
	var item_count := rng.randi_range(def.ground_min, def.ground_max)
	for i in item_count:
		var tile := _find_free_tile(rng, shape, blocked, occupied)
		if tile == Vector2i(9999, 9999):
			break
		occupied[tile] = true
		var entry := {}
		if def.ground_table != null:
			entry = def.ground_table.roll_one(rng)
		if entry.is_empty():
			continue
		inst.ground_items.append({
			"item_id": entry["item_id"],
			"count": entry["count"],
			"rarity": entry["rarity"],
			"tile": tile,
			"world": tile_to_world(tile),
		})

	# 7) 事件
	if not def.event_ids.is_empty() and rng.randf() < def.event_chance:
		var event_id: StringName = def.event_ids[rng.randi_range(0, def.event_ids.size() - 1)]
		if events.has(event_id):
			inst.event = events[event_id]

	return inst


# ---------------------------------------------------------------- 工具

static func tile_to_world(tile: Vector2i) -> Vector2:
	return Vector2(tile.x * 16 + 8, tile.y * 16 + 8)


static func _pick_biome(rng: RandomNumberGenerator, def: RoomDef, biomes: Dictionary) -> BiomeDef:
	var candidates := []
	for id in def.biome_ids:
		if biomes.has(id):
			candidates.append(biomes[id])
	if candidates.is_empty():
		return null
	return candidates[rng.randi_range(0, candidates.size() - 1)]


static func _pick_tile_theme(theme_seed: int, def: RoomDef, tile_themes: Dictionary) -> RoomTiles:
	if tile_themes.is_empty() or def.tile_theme_ids.is_empty():
		return null
	var candidates: Array = []
	for id in def.tile_theme_ids:
		if tile_themes.has(id):
			candidates.append(tile_themes[id])
	if candidates.is_empty():
		return null
	var theme_rng := RandomNumberGenerator.new()
	theme_rng.seed = theme_seed
	return candidates[theme_rng.randi_range(0, candidates.size() - 1)]


## 塔位：贴着墙、离房间中心有距离、相互之间至少隔 4 格
static func _pick_structure_tiles(rng: RandomNumberGenerator, shape: RoomShape,
		count: int, blocked: Dictionary) -> Array:
	var center := shape.center_tile()
	var candidates: Array = []
	for cell in shape.floor.keys():
		if blocked.has(cell):
			continue
		if (cell - center).length_squared() < 9:
			continue
		var near_wall := false
		for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if shape.is_wall(cell + dir):
				near_wall = true
				break
		if near_wall:
			candidates.append(cell)

	_shuffle(candidates, rng)

	var out: Array = []
	for cell in candidates:
		if out.size() >= count:
			break
		var ok := true
		for other in out:
			if Vector2(cell - other).length() < 4.0:
				ok = false
				break
		if ok:
			out.append(cell)
	return out


static func _find_free_tile(rng: RandomNumberGenerator, shape: RoomShape,
		blocked: Dictionary, occupied: Dictionary) -> Vector2i:
	var cells := shape.floor.keys()
	if cells.is_empty():
		return Vector2i(9999, 9999)
	for i in MAX_PLACE_TRIES:
		var tile: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
		if blocked.has(tile) or occupied.has(tile):
			continue
		return tile
	return Vector2i(9999, 9999)


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func _chest_sprite(locked: bool, rarity: int) -> String:
	if locked:
		return "res://assets/props/chest_locked.png"
	if rarity >= 3:
		return "res://assets/props/chest_open.png"
	return "res://assets/props/chest_closed.png"
