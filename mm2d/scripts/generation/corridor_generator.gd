class_name CorridorGenerator
extends RefCounted
## 走廊网络生成器（纯函数）：一个枢纽连接 2~4 扇门。
##
## 生成方式：**正交 3 格宽走廊**（不再用贝塞尔曲线加粗，避免不规则边缘和碎墙）
##   1. 每扇门先沿外法线方向直走一段（门口通道）
##   2. 再 L 形拐向枢纽点（水平方向的门先走 x 再走 y；垂直方向的门先走 y 再走 x）
##   3. 所有路径按 3 格宽铺地板，枢纽处铺一个 5×5 的方形交汇区
##
## 这样门洞的 3 格与走廊的 3 格严格对齐，走廊边缘是整齐的直线/直角，
## 墙是一圈连续的墙；3~4 扇门时自然形成 T 字 / 十字路口。

const MAX_PLACE_TRIES := 220
const ARM_WIDTH := 3
const HUB_RADIUS := 1
const DOOR_ARM_LEN := 4

static func generate(seed: int, doors: Array, def: CorridorDef,
		biomes: Dictionary, tile_themes: Dictionary = {}) -> CorridorInstance:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	var inst := CorridorInstance.new()
	inst.id = def.id
	inst.corridor_name = def.display_name
	inst.seed_used = seed
	inst.biome = _pick_biome(rng, def, biomes)
	inst.tile_theme = _pick_tile_theme(seed * 53 + 29, def, tile_themes)

	# 门组：每个房间的门格（world）
	inst.door_groups = []
	for door in doors:
		var group: Array = []
		for c in door["cells"]:
			group.append(Vector2i(c))
		inst.door_groups.append(group)

	# 1) 枢纽点：各门"门口通道末端"的几何中心
	var exits: Array = []
	for door in doors:
		var cells: Array = door["cells"]
		var mid: Vector2i = cells[cells.size() / 2]
		var out_dir := _out_dir(int(door["side"]))
		exits.append(mid + out_dir * DOOR_ARM_LEN)
	var hub := Vector2i.ZERO
	for p in exits:
		hub += Vector2i(p)
	hub = Vector2i(roundi(float(hub.x) / exits.size()), roundi(float(hub.y) / exits.size()))
	inst.junction = hub

	# 2) 每扇门外侧第 1 格 → 枢纽 的正交折线（不向房间内部回侵）
	inst.centerlines = []
	var path_cells: Array = []
	for i in doors.size():
		var door: Dictionary = doors[i]
		var cells: Array = door["cells"]
		var mid: Vector2i = cells[cells.size() / 2]
		var out_dir := _out_dir(int(door["side"]))
		var mouth_start := mid + out_dir
		var line := _orthogonal_path(mouth_start, out_dir, hub, maxi(1, DOOR_ARM_LEN - 1))
		inst.centerlines.append(line)
		for cell in line:
			path_cells.append(cell)

	# 3) 地板：路径 3 格宽 + 枢纽区（2 房走廊用 3×3，3~4 房路口用 5×5）
	var floor_cells := {}
	for cell in path_cells:
		_put_cross(floor_cells, Vector2i(cell), ARM_WIDTH)
	var hub_r := HUB_RADIUS
	for dx in range(-hub_r, hub_r + 1):
		for dy in range(-hub_r, hub_r + 1):
			floor_cells[hub + Vector2i(dx, dy)] = true
	# 每扇门外沿 2 格对齐走廊口 + 门格本身算地板（且不回侵门内侧）
	for door in doors:
		var out_dir := _out_dir(int(door["side"]))
		for c in door["cells"]:
			var vc := Vector2i(c)
			floor_cells[vc] = true
			floor_cells[vc + out_dir] = true
			floor_cells[vc + out_dir * 2] = true
	inst.floor = floor_cells

	# 4) 墙（之后 LayerLayout 会剔除房间地板，避免堵门）
	inst.walls = _ring_walls(floor_cells)

	var occupied := {}
	# 5) 结构（塔位）：靠墙、离门/枢纽远一点
	for tile in _pick_structure_tiles(rng, inst, def.max_structures):
		occupied[tile] = true
		inst.structures.append({
			"tile": tile,
			"world": _to_world(tile),
			"allowed": def.structure_allowed.duplicate(),
			"supplies_energy": true,
		})

	# 6) 宝箱 / 地面物品
	var chest_count := rng.randi_range(def.chest_min, def.chest_max)
	for i in chest_count:
		var tile := _find_free_tile(rng, inst, occupied)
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
			"world": _to_world(tile),
			"locked": locked,
			"rarity": rarity,
			"sprite": _chest_sprite(locked, rarity),
			"loot": loot,
		})

	var item_count := rng.randi_range(def.ground_min, def.ground_max)
	for i in item_count:
		var tile := _find_free_tile(rng, inst, occupied)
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
			"world": _to_world(tile),
		})

	return inst


# ---------------------------------------------------------------- 几何

## 4 连通的正交折线：门口直出 → L 形到枢纽
static func _orthogonal_path(start: Vector2i, out_dir: Vector2i, hub: Vector2i,
		arm_len: int) -> Array:
	var cells: Array = [start]
	var cur := start
	var straight_end := start + out_dir * arm_len

	# 先直走
	while cur != straight_end:
		cur += Vector2i(signi(straight_end.x - cur.x), signi(straight_end.y - cur.y))
		cells.append(cur)

	# 再 L 形到枢纽：按门的方向决定先 x 还是先 y
	var horizontal_first := out_dir.x != 0
	if horizontal_first:
		while cur.x != hub.x:
			cur += Vector2i(signi(hub.x - cur.x), 0)
			cells.append(cur)
		while cur.y != hub.y:
			cur += Vector2i(0, signi(hub.y - cur.y))
			cells.append(cur)
	else:
		while cur.y != hub.y:
			cur += Vector2i(0, signi(hub.y - cur.y))
			cells.append(cur)
		while cur.x != hub.x:
			cur += Vector2i(signi(hub.x - cur.x), 0)
			cells.append(cur)
	return cells


static func _out_dir(side: int) -> Vector2i:
	match side:
		0:
			return Vector2i(0, -1)
		1:
			return Vector2i(1, 0)
		2:
			return Vector2i(0, 1)
		_:
			return Vector2i(-1, 0)


## 3 格宽：一个格子加四邻
static func _put_cross(cells: Dictionary, cell: Vector2i, width: int) -> void:
	cells[cell] = true
	if width < 3:
		return
	for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		cells[cell + dir] = true


static func _ring_walls(floor_cells: Dictionary) -> Dictionary:
	var walls := {}
	for cell in floor_cells.keys():
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var n: Vector2i = cell + Vector2i(dx, dy)
				if not floor_cells.has(n):
					walls[n] = true
	return walls


# ---------------------------------------------------------------- 内容

static func _pick_structure_tiles(rng: RandomNumberGenerator, inst: CorridorInstance,
		count: int) -> Array:
	var door_set := {}
	for group in inst.door_groups:
		for cell in group:
			door_set[cell] = true

	var candidates: Array = []
	for cell in inst.floor.keys():
		if door_set.has(cell):
			continue
		if Vector2(cell - inst.junction).length() < 2.5:
			continue
		var near_wall := false
		for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if inst.walls.has(cell + dir):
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
			if Vector2(cell - other).length() < 3.0:
				ok = false
				break
		if ok:
			out.append(cell)
	return out


static func _find_free_tile(rng: RandomNumberGenerator, inst: CorridorInstance,
		occupied: Dictionary) -> Vector2i:
	var cells := inst.floor.keys()
	if cells.is_empty():
		return Vector2i(9999, 9999)
	var door_set := {}
	for group in inst.door_groups:
		for cell in group:
			door_set[cell] = true
	for i in MAX_PLACE_TRIES:
		var tile: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
		if occupied.has(tile) or door_set.has(tile):
			continue
		if Vector2(tile - inst.junction).length() < 1.5:
			continue
		return tile
	return Vector2i(9999, 9999)


# ---------------------------------------------------------------- 工具

static func _pick_biome(rng: RandomNumberGenerator, def: CorridorDef, biomes: Dictionary) -> BiomeDef:
	var candidates := []
	for id in def.biome_ids:
		if biomes.has(id):
			candidates.append(biomes[id])
	if candidates.is_empty():
		return null
	return candidates[rng.randi_range(0, candidates.size() - 1)]


static func _pick_tile_theme(theme_seed: int, def: CorridorDef, tile_themes: Dictionary) -> RoomTiles:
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


static func _to_world(tile: Vector2i) -> Vector2:
	return Vector2(tile.x * 16 + 8, tile.y * 16 + 8)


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
