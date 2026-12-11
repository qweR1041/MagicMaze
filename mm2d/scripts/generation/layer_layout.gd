class_name LayerLayout
extends RefCounted
## 单层地牢布局：**房间图** + **每间房独立尺寸**。
##
## 生成流程（全部由种子决定）：
##   1. 从出生房向四邻生长出 N 个房间格（树状，天然连通）
##   2. 包围盒居中 → 出生房落在中心附近
##   3. 每间房独立抽尺寸（小/中/大，权重随层大小变化）
##   4. 沿生长树 BFS 摆放：相邻房间的间距 = 基础间距 + 两侧房间尺寸加成
##      → 房间越大，走廊越长
##   5. 分配类型：出生=容器；Boss=最远的若干间；额外容器房两两拉开距离；其余按权重
##   6. 每条边在**世界坐标对齐**的同一高度开门 → 贝塞尔走廊
##   7. 汇总世界格 → 全局墙体

const MIN_ROOMS_PER_LAYER := 20
const ROOM_COUNTS := {
	RoomShape.SizeClass.SMALL: 20,
	RoomShape.SizeClass.MEDIUM: 24,
	RoomShape.SizeClass.LARGE: 28,
}
## 每深入一层增加的房间数（第 1 层 20/24/28，第 2 层 24/28/32，第 3 层 28/32/36 ...）
const ROOM_COUNT_PER_LAYER := 4
const MIN_VESSEL_DISTANCE := 3
const GROW_RADIUS := 3
const GAP_BASE := 4
const GAP_STEP := 2

const TYPE_WEIGHTS := [
	[RoomDef.Type.NORMAL, 55],
	[RoomDef.Type.RUIN, 25],
	[RoomDef.Type.SPECIAL, 20],
]
## 层大小 → 各房间尺寸的权重
const SIZE_WEIGHTS := {
	RoomShape.SizeClass.SMALL: [[RoomShape.SizeClass.SMALL, 60], [RoomShape.SizeClass.MEDIUM, 30], [RoomShape.SizeClass.LARGE, 10]],
	RoomShape.SizeClass.MEDIUM: [[RoomShape.SizeClass.SMALL, 30], [RoomShape.SizeClass.MEDIUM, 50], [RoomShape.SizeClass.LARGE, 20]],
	RoomShape.SizeClass.LARGE: [[RoomShape.SizeClass.SMALL, 20], [RoomShape.SizeClass.MEDIUM, 45], [RoomShape.SizeClass.LARGE, 35]],
}

var seed_used: int = 0
var layer_index: int = 0
var size_class: int = RoomShape.SizeClass.MEDIUM

## [{instance, cell, offset, size_class}]
var rooms: Array = []
var corridors: Array = []
var edges: Array = []
var cells_by_pos: Dictionary = {}
var room_sizes: Dictionary = {}     # cell -> size_class
var offsets: Dictionary = {}        # cell -> Vector2i
var distances: Dictionary = {}

var spawn_cell: Vector2i = Vector2i.ZERO
var boss_cells: Array = []

var room_floor_world: Dictionary = {}
var corridor_floor_world: Dictionary = {}
var floor_world: Dictionary = {}
var walls_world: Dictionary = {}
## 每个世界格的归属：{"kind": "room"/"corridor", "index": int}（小地图迷雾用）
var cell_owner: Dictionary = {}

var _cells: Dictionary = {}


static func build(seed: int, layer_index: int, size_class: int, catalog: RoomCatalog) -> LayerLayout:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	var layout := LayerLayout.new()
	layout.seed_used = seed
	layout.layer_index = layer_index
	layout.size_class = size_class
	var room_count: int = target_room_count(layer_index, size_class)
	# 按目标房间数动态扩展生长半径，保证网格容量充足
	var grow_radius: int = maxi(GROW_RADIUS, ceili(sqrt(float(room_count) * 1.6) * 0.5))

	# 1) 房间格均衡生长（优先保持包围盒以出生房为中心对称，避免偏斜）
	var cells: Dictionary = {Vector2i.ZERO: true}
	var parents: Dictionary = {}
	var g_min_x := 0
	var g_max_x := 0
	var g_min_y := 0
	var g_max_y := 0
	while cells.size() < room_count:
		var frontier: Array = []
		var balanced: Array = []
		for cell in cells.keys():
			for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = cell + dir
				if cells.has(n):
					continue
				if absi(n.x) > grow_radius or absi(n.y) > grow_radius:
					continue
				frontier.append([n, cell])
				var nx_min := mini(g_min_x, n.x)
				var nx_max := maxi(g_max_x, n.x)
				var ny_min := mini(g_min_y, n.y)
				var ny_max := maxi(g_max_y, n.y)
				if absi(nx_min + nx_max) <= 2 and absi(ny_min + ny_max) <= 2:
					balanced.append([n, cell])
		if frontier.is_empty():
			grow_radius += 1
			continue
		var pool: Array = balanced if not balanced.is_empty() else frontier
		var pick: Array = pool[rng.randi_range(0, pool.size() - 1)]
		var chosen: Vector2i = pick[0]
		cells[chosen] = true
		parents[chosen] = pick[1]
		g_min_x = mini(g_min_x, chosen.x)
		g_max_x = maxi(g_max_x, chosen.x)
		g_min_y = mini(g_min_y, chosen.y)
		g_max_y = maxi(g_max_y, chosen.y)

	# 2) 居中
	var min_c := Vector2i(1 << 30, 1 << 30)
	var max_c := Vector2i(-(1 << 30), -(1 << 30))
	for cell in cells.keys():
		min_c = Vector2i(mini(min_c.x, cell.x), mini(min_c.y, cell.y))
		max_c = Vector2i(maxi(max_c.x, cell.x), maxi(max_c.y, cell.y))
	var shift := -Vector2i(
		int(round((min_c.x + max_c.x) * 0.5)),
		int(round((min_c.y + max_c.y) * 0.5))
	)
	var shifted: Dictionary = {}
	var shifted_parents: Dictionary = {}
	for cell in cells.keys():
		shifted[Vector2i(cell) + shift] = true
	for cell in parents.keys():
		shifted_parents[Vector2i(cell) + shift] = Vector2i(parents[cell]) + shift
	cells = shifted
	parents = shifted_parents
	layout.spawn_cell = shift
	layout._cells = cells

	for child in parents.keys():
		layout.edges.append([Vector2i(child), Vector2i(parents[child])])
	layout._compute_distances(cells)

	# 3) 每间房独立尺寸（出生房用本层基准尺寸）
	layout.room_sizes[layout.spawn_cell] = size_class
	for cell in cells.keys():
		if cell != layout.spawn_cell:
			layout.room_sizes[cell] = layout._pick_size(rng)

	# 4) 沿树 BFS 摆放（间距随房间大小变化）
	layout._place_offsets(parents)

	# 5) 类型分配
	var types := layout._assign_types(rng, cells)

	# 6) 生成房间实例
	var i := 0
	for cell in cells.keys():
		var room_type: int = types[cell]
		var def: RoomDef = catalog.random_def(rng, room_type)
		if def == null:
			continue
		var room_def: RoomDef = def.duplicate()
		room_def.size_class = int(layout.room_sizes[cell])
		# 门只由房间图的边决定
		room_def.door_min = 0
		room_def.door_max = 0

		var room_seed := hash("%d:%d:%d" % [seed, layer_index, i])
		var inst := RoomGenerator.generate(room_seed, room_def, catalog.biomes, catalog.events, catalog.tile_themes)
		layout.cells_by_pos[Vector2i(cell)] = layout.rooms.size()
		layout.rooms.append({
			"instance": inst,
			"cell": Vector2i(cell),
			"offset": layout.offsets[Vector2i(cell)],
			"size_class": int(layout.room_sizes[cell]),
		})
		i += 1

	# 7) 走廊网络（一个枢纽连接 2~4 间房）
	layout._build_corridor_networks(rng, catalog, parents)

	layout._aggregate()
	return layout


# ---------------------------------------------------------------- 尺寸 / 摆放

func _pick_size(rng: RandomNumberGenerator) -> int:
	var weights: Array = SIZE_WEIGHTS.get(size_class, SIZE_WEIGHTS[RoomShape.SizeClass.MEDIUM])
	var total := 0
	for entry in weights:
		total += int(entry[1])
	var pick := rng.randi_range(1, total)
	var acc := 0
	for entry in weights:
		acc += int(entry[1])
		if pick <= acc:
			return entry[0]
	return RoomShape.SizeClass.MEDIUM


func _size_dims(cell: Vector2i) -> Vector2i:
	return RoomShape.SIZE_DIMS[int(room_sizes.get(cell, size_class))]


func _size_index(cell: Vector2i) -> int:
	return int(room_sizes.get(cell, size_class))


## 相邻房间间距：基础 + 两侧尺寸加成
func _gap_between(a: Vector2i, b: Vector2i) -> int:
	return GAP_BASE + (_size_index(a) + _size_index(b)) * GAP_STEP


static func target_room_count(layer_idx: int, sz_class: int) -> int:
	var base: int = int(ROOM_COUNTS.get(sz_class, ROOM_COUNTS[RoomShape.SizeClass.MEDIUM]))
	return maxi(MIN_ROOMS_PER_LAYER, base + maxi(0, layer_idx) * ROOM_COUNT_PER_LAYER)


## 按行列包络计算每间房的世界偏移：保证 20+ 房间混排尺寸时绝不重叠，同时保留大房更长走廊
@warning_ignore("integer_division")
func _place_offsets(_parents: Dictionary) -> void:
	offsets.clear()
	var min_gx := 1 << 30
	var max_gx := -(1 << 30)
	var min_gy := 1 << 30
	var max_gy := -(1 << 30)
	var col_left := {}
	var col_right := {}
	var row_top := {}
	var row_bottom := {}

	for cell in _cells.keys():
		var c := Vector2i(cell)
		min_gx = mini(min_gx, c.x)
		max_gx = maxi(max_gx, c.x)
		min_gy = mini(min_gy, c.y)
		max_gy = maxi(max_gy, c.y)
		var dim := _size_dims(c)
		var left_w := dim.x / 2
		var right_w := dim.x - left_w
		var top_h := dim.y / 2
		var bottom_h := dim.y - top_h
		col_left[c.x] = maxi(int(col_left.get(c.x, 0)), left_w)
		col_right[c.x] = maxi(int(col_right.get(c.x, 0)), right_w)
		row_top[c.y] = maxi(int(row_top.get(c.y, 0)), top_h)
		row_bottom[c.y] = maxi(int(row_bottom.get(c.y, 0)), bottom_h)

	# 每条相邻列/行缝隙取该缝隙上所有房间对的最大间距
	var col_gap := {}
	var row_gap := {}
	for edge in edges:
		var a := Vector2i(edge[0])
		var b := Vector2i(edge[1])
		var g := _gap_between(a, b)
		if a.x != b.x:
			var gx := mini(a.x, b.x)
			col_gap[gx] = maxi(int(col_gap.get(gx, GAP_BASE)), g)
		elif a.y != b.y:
			var gy := mini(a.y, b.y)
			row_gap[gy] = maxi(int(row_gap.get(gy, GAP_BASE)), g)

	var col_x := {}
	var cur_x := 0
	for gx in range(min_gx, max_gx + 1):
		col_x[gx] = cur_x
		if gx < max_gx:
			var g := int(col_gap.get(gx, GAP_BASE))
			cur_x += int(col_right.get(gx, 16)) + int(col_left.get(gx + 1, 16)) + g

	var row_y := {}
	var cur_y := 0
	for gy in range(min_gy, max_gy + 1):
		row_y[gy] = cur_y
		if gy < max_gy:
			var g := int(row_gap.get(gy, GAP_BASE))
			cur_y += int(row_bottom.get(gy, 10)) + int(row_top.get(gy + 1, 10)) + g

	var origin_x: int = int(col_x.get(spawn_cell.x, 0))
	var origin_y: int = int(row_y.get(spawn_cell.y, 0))
	for cell in _cells.keys():
		var c := Vector2i(cell)
		offsets[c] = Vector2i(int(col_x[c.x]) - origin_x, int(row_y[c.y]) - origin_y)


# ---------------------------------------------------------------- 距离

func _compute_distances(cells: Dictionary) -> void:
	distances.clear()
	distances[spawn_cell] = 0
	var queue: Array[Vector2i] = [spawn_cell]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = cell + dir
			if cells.has(n) and not distances.has(n):
				distances[n] = int(distances[cell]) + 1
				queue.append(n)


func _bfs_between(from_cell: Vector2i) -> Dictionary:
	var out: Dictionary = {from_cell: 0}
	var queue: Array[Vector2i] = [from_cell]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = cell + dir
			if _cells.has(n) and not out.has(n):
				out[n] = int(out[cell]) + 1
				queue.append(n)
	return out


# ---------------------------------------------------------------- 类型分配

func _assign_types(rng: RandomNumberGenerator, cells: Dictionary) -> Dictionary:
	var types: Dictionary = {}
	types[spawn_cell] = RoomDef.Type.VESSEL

	var others: Array = []
	for cell in cells.keys():
		if cell != spawn_cell:
			others.append(cell)
	others.sort_custom(func(a, b):
		return int(distances.get(a, 0)) > int(distances.get(b, 0)))

	# Boss 房：最远的若干间（数量 = 层序号，1 起递增，封顶 3）
	var boss_count: int = clampi(layer_index + 1, 1, 3)
	boss_cells.clear()
	for idx in mini(boss_count, others.size()):
		var cell: Vector2i = others[idx]
		boss_cells.append(cell)
		types[cell] = RoomDef.Type.SPECIAL

	# 额外容器房：远且彼此拉开
	var extra_vessel := 1 + (1 if size_class >= RoomShape.SizeClass.MEDIUM else 0)
	var vessel_cells: Array = [spawn_cell]
	var min_dist := MIN_VESSEL_DISTANCE
	for attempt in 3:
		for cell in others:
			if extra_vessel <= 0:
				break
			if types.has(cell):
				continue
			if int(distances.get(cell, 0)) < min_dist:
				continue
			var ok := true
			for existing in vessel_cells:
				var reach := _bfs_between(existing)
				if int(reach.get(cell, 0)) < min_dist:
					ok = false
					break
			if not ok:
				continue
			types[cell] = RoomDef.Type.VESSEL
			vessel_cells.append(cell)
			extra_vessel -= 1
		if extra_vessel <= 0:
			break
		min_dist = maxi(2, min_dist - 1)

	for cell in others:
		if types.has(cell):
			continue
		types[cell] = _weighted_type(rng)
	return types


func _weighted_type(rng: RandomNumberGenerator) -> int:
	var total := 0
	for entry in TYPE_WEIGHTS:
		total += int(entry[1])
	var pick := rng.randi_range(1, total)
	var acc := 0
	for entry in TYPE_WEIGHTS:
		acc += int(entry[1])
		if pick <= acc:
			return entry[0]
	return RoomDef.Type.NORMAL


# ---------------------------------------------------------------- 门 / 走廊网络

## 每个"父房间 + 它的孩子"构成一个走廊网络（2~4 间房共享一个枢纽）
func _build_corridor_networks(rng: RandomNumberGenerator, catalog: RoomCatalog,
		parents: Dictionary) -> void:
	var children := {}
	for child in parents.keys():
		var p: Vector2i = parents[child]
		if not children.has(p):
			children[p] = []
		children[p].append(Vector2i(child))

	for parent in children.keys():
		var kids: Array = children[parent]
		if kids.is_empty():
			continue

		# 单孩子直接走对齐直连走廊，干净无多余拐弯
		if kids.size() == 1:
			_connect_pair_fallback(rng, catalog, Vector2i(parent), Vector2i(kids[0]))
			continue

		# 多孩子尝试构成 3~4 房枢纽走廊；若路径会穿房则回滚并改走两两对齐直连
		var network_kids: Array = kids.slice(0, mini(3, kids.size()))
		var leftover_kids: Array = kids.slice(3)

		var built := false
		for attempt in 10:
			# 记录每间房当前门数，失败时回滚，避免留下"通向虚空的门"
			var snap: Dictionary = {}
			for cell in [parent] + network_kids:
				var idx: int = cells_by_pos.get(cell, -1)
				if idx >= 0:
					snap[Vector2i(cell)] = rooms[idx]["instance"].shape.doors.size()

			var doors: Array = []
			var parent_door := _carve_network_door(rng, Vector2i(parent), network_kids)
			if parent_door.is_empty():
				_revert_doors(snap)
				continue
			doors.append(parent_door)

			var ok := true
			for kid in network_kids:
				var child_door := _carve_network_door(rng, Vector2i(kid), [Vector2i(parent)])
				if child_door.is_empty():
					ok = false
					break
				doors.append(child_door)
			if not ok:
				_revert_doors(snap)
				continue

			var def: CorridorDef = catalog.random_corridor_def(rng)
			if def == null:
				return
			var door_rooms: Array = []
			for i in doors.size():
				door_rooms.append(Vector2i(parent) if i == 0 else Vector2i(network_kids[i - 1]))
			var corridor_seed := hash("%d:net:%d:%d:%d" % [seed_used, parent.x, parent.y, attempt])
			var corridor := CorridorGenerator.generate(
				corridor_seed, doors, def, catalog.biomes, catalog.tile_themes
			)
			if _corridor_invades_rooms(corridor):
				_revert_doors(snap)
				continue
			corridor.door_rooms = door_rooms
			corridors.append(corridor)
			built = true
			break

		if not built:
			for kid in network_kids:
				_connect_pair_fallback(rng, catalog, Vector2i(parent), Vector2i(kid))

		for kid in leftover_kids:
			_connect_pair_fallback(rng, catalog, Vector2i(parent), Vector2i(kid))

	# 保险：每条"房间图边"都必须真的有走廊，缺了就补
	_ensure_all_edges_connected(rng, catalog, parents)
	# 保险：没连上走廊的门直接封死（否则玩家会从门走出去掉进虚空）
	_seal_orphan_doors()
	# 走廊墙体要避开房间地板（门口不能被墙堵住）
	_finalize_corridor_walls()


## 检查每条树边是否已有走廊接驳；缺的用兜底连接补齐
func _ensure_all_edges_connected(rng: RandomNumberGenerator, catalog: RoomCatalog,
		parents: Dictionary) -> void:
	for child in parents.keys():
		var a := Vector2i(child)
		var b := Vector2i(parents[child])
		if _edge_has_corridor(a, b):
			continue
		for attempt in 8:
			_connect_pair_fallback(rng, catalog, a, b)
			if _edge_has_corridor(a, b):
				break


func _edge_has_corridor(a: Vector2i, b: Vector2i) -> bool:
	for corridor in corridors:
		if corridor.door_rooms.has(a) and corridor.door_rooms.has(b):
			return true
	return false


## 回滚到指定门数（尝试失败时用）
func _revert_doors(snap: Dictionary) -> void:
	for cell in snap.keys():
		var idx: int = cells_by_pos.get(cell, -1)
		if idx < 0:
			continue
		_trim_doors(rooms[idx]["instance"].shape, int(snap[cell]))


func _trim_doors(shape: RoomShape, target: int) -> void:
	while shape.doors.size() > target:
		var door: Dictionary = shape.doors[shape.doors.size() - 1]
		shape.doors.pop_back()
		for c in door["cells"]:
			shape.door_cells.erase(c)
		var added: Array = door.get("added_floor", door["corridor"])
		for c in added:
			shape.floor.erase(c)
	RoomShapeGenerator._rebuild_walls(shape)


## 校验走廊地板（除明确对接的门格外）是否侵入任何房间的地板或墙体
func _corridor_invades_rooms(corridor: CorridorInstance) -> bool:
	var door_set := {}
	for cell in corridor.all_door_cells():
		door_set[cell] = true
	for entry in rooms:
		var inst: RoomInstance = entry["instance"]
		var offset: Vector2i = entry["offset"]
		var wb := Rect2i(inst.shape.bounds.position + offset, inst.shape.bounds.size)
		for cell in corridor.floor.keys():
			if door_set.has(cell):
				continue
			if not wb.has_point(cell):
				continue
			var local: Vector2i = Vector2i(cell) - offset
			if inst.shape.floor.has(local) or inst.shape.walls.has(local):
				return true
	return false


## 朝目标群方向给房间开一扇门；返回 {cells: 世界门格数组, side: 边}；失败返回 {}
func _carve_network_door(rng: RandomNumberGenerator, cell: Vector2i, targets: Array) -> Dictionary:
	var idx: int = cells_by_pos.get(cell, -1)
	if idx < 0:
		return {}
	var entry: Dictionary = rooms[idx]
	var inst: RoomInstance = entry["instance"]
	var offset: Vector2i = entry["offset"]

	var dir_sum := Vector2i.ZERO
	for t in targets:
		dir_sum += Vector2i(t) - cell

	var sides: Array = []
	var main_side := _side_of_dir(dir_sum)
	if main_side >= 0:
		sides.append(main_side)
	for s in [0, 1, 2, 3]:
		if not sides.has(s):
			sides.append(s)

	var dw := RoomShapeGenerator.DOOR_WIDTH
	for side in sides:
		var dim: int = inst.shape.bounds.size.x if (side == 0 or side == 2) \
			else inst.shape.bounds.size.y
		var k_hi := dim - 1 - dw
		if k_hi < 1:
			continue
		# 多孩子枢纽时优先靠近共享空角，避免走廊拐弯穿房
		var k_lo := 1
		var k_max := k_hi
		if targets.size() >= 2:
			var ortho := dir_sum.x if (side == 0 or side == 2) else dir_sum.y
			if ortho > 0:
				k_lo = maxi(1, int(k_hi * 0.55))
			elif ortho < 0:
				k_max = mini(k_hi, maxi(1, int(k_hi * 0.45)))
		for attempt in 8:
			var k := rng.randi_range(k_lo, k_max) if attempt < 5 else rng.randi_range(1, k_hi)
			if RoomShapeGenerator.carve_door_at(inst.shape, side, k):
				var local_cells: Array = inst.shape.doors[inst.shape.doors.size() - 1]["cells"]
				var world_cells: Array = []
				for c in local_cells:
					world_cells.append(c + offset)
				return {"cells": world_cells, "side": side}
	return {}


static func _side_of_dir(dir: Vector2i) -> int:
	if dir.x == 0 and dir.y == 0:
		return -1
	if absi(dir.x) >= absi(dir.y):
		return 1 if dir.x > 0 else 3
	return 2 if dir.y > 0 else 0


static func _side_out_dir(side: int) -> Vector2i:
	match side:
		0:
			return Vector2i(0, -1)
		1:
			return Vector2i(1, 0)
		2:
			return Vector2i(0, 1)
		_:
			return Vector2i(-1, 0)


## 汇总时：走廊墙体 = 走廊地板环 - 房间地板 - 其它走廊地板
func _finalize_corridor_walls() -> void:
	var room_floors := _room_floor_all()
	var all_corridor_floor := {}
	for corridor in corridors:
		for cell in corridor.floor.keys():
			all_corridor_floor[cell] = true

	for corridor in corridors:
		var walls := {}
		for cell in corridor.floor.keys():
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					if dx == 0 and dy == 0:
						continue
					var n: Vector2i = cell + Vector2i(dx, dy)
					if corridor.floor.has(n) or room_floors.has(n) or all_corridor_floor.has(n):
						continue
					walls[n] = true
		corridor.walls = walls


func _room_floor_all() -> Dictionary:
	var out := {}
	for entry in rooms:
		var inst: RoomInstance = entry["instance"]
		var offset: Vector2i = entry["offset"]
		for local in inst.shape.floor.keys():
			out[local + offset] = true
	return out


## 封死"没有走廊接驳"的门
func _seal_orphan_doors() -> void:
	for entry in rooms:
		var inst: RoomInstance = entry["instance"]
		var offset: Vector2i = entry["offset"]
		var kept: Array = []
		var removed: Array = []
		for door in inst.shape.doors:
			var world_cells: Array = []
			for c in door["cells"]:
				world_cells.append(Vector2i(c) + offset)

			# 必须有一条走廊的"门组"正好覆盖整扇门，才算真的接上
			var connected := false
			for corridor in corridors:
				for group in corridor.door_groups:
					var all_covered := true
					for world in world_cells:
						if not group.has(world):
							all_covered = false
							break
					if all_covered:
						connected = true
						break
				if connected:
					break
			if connected:
				kept.append(door)
			else:
				removed.append(door)

		if not removed.is_empty():
			for door in removed:
				for c in door["cells"]:
					inst.shape.door_cells.erase(c)
				var added: Array = door.get("added_floor", door["corridor"])
				for c in added:
					inst.shape.floor.erase(c)
			inst.shape.doors = kept
		RoomShapeGenerator._rebuild_walls(inst.shape)


## 兜底：单独连一对房间（门按同一世界高度对齐）
func _connect_pair_fallback(rng: RandomNumberGenerator, catalog: RoomCatalog,
		a: Vector2i, b: Vector2i) -> void:
	var idx_a: int = cells_by_pos.get(a, -1)
	var idx_b: int = cells_by_pos.get(b, -1)
	if idx_a < 0 or idx_b < 0:
		return
	var room_a: Dictionary = rooms[idx_a]
	var room_b: Dictionary = rooms[idx_b]
	var inst_a: RoomInstance = room_a["instance"]
	var inst_b: RoomInstance = room_b["instance"]
	var off_a: Vector2i = room_a["offset"]
	var off_b: Vector2i = room_b["offset"]
	var dim_a: Vector2i = inst_a.shape.bounds.size
	var dim_b: Vector2i = inst_b.shape.bounds.size
	var by_a: Vector2i = inst_a.shape.bounds.position
	var by_b: Vector2i = inst_b.shape.bounds.position

	var delta: Vector2i = b - a
	var side_a: int
	var side_b: int
	if delta.x != 0:
		side_a = 1 if delta.x > 0 else 3
		side_b = 3 if delta.x > 0 else 1
	else:
		side_a = 2 if delta.y > 0 else 0
		side_b = 0 if delta.y > 0 else 2

	# 世界坐标上对齐的可用区间（按 DOOR_WIDTH 计算切线下标 1..dim-1-dw）
	var dw := RoomShapeGenerator.DOOR_WIDTH
	var lo: int
	var hi: int
	if delta.x != 0:
		var a_lo: int = off_a.y + by_a.y + 1
		var a_hi: int = off_a.y + by_a.y + dim_a.y - 1 - dw
		var b_lo: int = off_b.y + by_b.y + 1
		var b_hi: int = off_b.y + by_b.y + dim_b.y - 1 - dw
		lo = maxi(a_lo, b_lo)
		hi = mini(a_hi, b_hi)
	else:
		var a_lo: int = off_a.x + by_a.x + 1
		var a_hi: int = off_a.x + by_a.x + dim_a.x - 1 - dw
		var b_lo: int = off_b.x + by_b.x + 1
		var b_hi: int = off_b.x + by_b.x + dim_b.x - 1 - dw
		lo = maxi(a_lo, b_lo)
		hi = mini(a_hi, b_hi)
	if hi < lo:
		return

	for attempt in 24:
		var snap_a: int = inst_a.shape.doors.size()
		var snap_b: int = inst_b.shape.doors.size()
		var world_pos := rng.randi_range(lo, hi)
		var k_a: int
		var k_b: int
		if delta.x != 0:
			k_a = world_pos - (off_a.y + by_a.y)
			k_b = world_pos - (off_b.y + by_b.y)
		else:
			k_a = world_pos - (off_a.x + by_a.x)
			k_b = world_pos - (off_b.x + by_b.x)

		var ok_a := RoomShapeGenerator.carve_door_at(inst_a.shape, side_a, k_a)
		var ok_b := false
		if ok_a:
			ok_b = RoomShapeGenerator.carve_door_at(inst_b.shape, side_b, k_b)
		if not (ok_a and ok_b):
			# 失败要回滚，否则会留下"没有走廊的门"
			_trim_doors(inst_a.shape, snap_a)
			_trim_doors(inst_b.shape, snap_b)
			continue

		var door_a_cells: Array = inst_a.shape.doors[inst_a.shape.doors.size() - 1]["cells"]
		var door_b_cells: Array = inst_b.shape.doors[inst_b.shape.doors.size() - 1]["cells"]
		var doors: Array = [
			{"cells": _offset_cells(door_a_cells, off_a), "side": side_a},
			{"cells": _offset_cells(door_b_cells, off_b), "side": side_b},
		]
		var corridor_def: CorridorDef = catalog.random_corridor_def(rng)
		if corridor_def == null:
			return
		var corridor_seed := hash("%d:%d:%d:%d" % [seed_used, a.x, a.y, b.x * 31 + b.y])
		var corridor := CorridorGenerator.generate(
			corridor_seed, doors, corridor_def, catalog.biomes, catalog.tile_themes
		)
		if attempt < 18 and _corridor_invades_rooms(corridor):
			_trim_doors(inst_a.shape, snap_a)
			_trim_doors(inst_b.shape, snap_b)
			continue
		corridor.door_rooms = [a, b]
		corridors.append(corridor)
		return


func _offset_cells(cells: Array, offset: Vector2i) -> Array:
	var out: Array = []
	for c in cells:
		out.append(Vector2i(c) + offset)
	return out


# ---------------------------------------------------------------- 汇总

func _aggregate() -> void:
	room_floor_world.clear()
	corridor_floor_world.clear()
	floor_world.clear()
	cell_owner.clear()

	for i in rooms.size():
		var entry: Dictionary = rooms[i]
		var inst: RoomInstance = entry["instance"]
		var offset: Vector2i = entry["offset"]
		for local in inst.shape.floor.keys():
			var world: Vector2i = local + offset
			room_floor_world[world] = true
			floor_world[world] = true
			if not cell_owner.has(world):
				cell_owner[world] = {"kind": "room", "index": i}

	for j in corridors.size():
		var corridor: CorridorInstance = corridors[j]
		for cell in corridor.floor.keys():
			corridor_floor_world[cell] = true
			floor_world[cell] = true
			if not cell_owner.has(cell):
				cell_owner[cell] = {"kind": "corridor", "index": j}

	walls_world.clear()
	for cell in floor_world.keys():
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var n: Vector2i = cell + Vector2i(dx, dy)
				if not floor_world.has(n):
					walls_world[n] = true


func attach_boss_events(catalog: RoomCatalog) -> void:
	if catalog.boss_events.is_empty():
		return
	var n := 0
	for entry in rooms:
		var inst: RoomInstance = entry["instance"]
		var cell: Vector2i = entry["cell"]
		if boss_cells.has(cell):
			inst.is_boss = true
			inst.event = catalog.boss_events[(layer_index + n) % catalog.boss_events.size()]
			n += 1


# ---------------------------------------------------------------- 查询

func world_bounds() -> Rect2i:
	if floor_world.is_empty():
		return Rect2i(0, 0, 1, 1)
	var min_x := 1 << 30
	var min_y := 1 << 30
	var max_x := -(1 << 30)
	var max_y := -(1 << 30)
	for cell in floor_world.keys():
		min_x = mini(min_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_x = maxi(max_x, cell.x)
		max_y = maxi(max_y, cell.y)
	return Rect2i(Vector2i(min_x, min_y), Vector2i(max_x - min_x + 1, max_y - min_y + 1))


func spawn_tile_world() -> Vector2i:
	var idx: int = cells_by_pos.get(spawn_cell, -1)
	if idx < 0:
		return Vector2i.ZERO
	var entry: Dictionary = rooms[idx]
	return entry["instance"].shape.spawn_tile() + entry["offset"]


func vessel_cells() -> Array:
	var out: Array = []
	for entry in rooms:
		var inst: RoomInstance = entry["instance"]
		if inst.has_vessel:
			out.append(entry["cell"])
	return out


func room_at_world(world: Vector2) -> int:
	var cell := Vector2i(floori(world.x / 16.0), floori(world.y / 16.0))
	for i in rooms.size():
		var entry: Dictionary = rooms[i]
		var inst: RoomInstance = entry["instance"]
		var offset: Vector2i = entry["offset"]
		var local: Vector2i = cell - offset
		if inst.shape.is_floor(local):
			return i
	return -1


func room_cell_at_world(world: Vector2) -> Vector2i:
	var idx := room_at_world(world)
	if idx < 0:
		return spawn_cell
	return rooms[idx]["cell"]


## 世界坐标落在哪条走廊网络里（不在走廊里返回 null）
func corridor_at_world(world: Vector2) -> CorridorInstance:
	var cell := Vector2i(floori(world.x / 16.0), floori(world.y / 16.0))
	for corridor in corridors:
		if corridor.floor.has(cell):
			return corridor
	return null


## 世界坐标落在哪条走廊网络里（返回下标，-1 表示不在走廊）
func corridor_index_at_world(world: Vector2) -> int:
	var corridor := corridor_at_world(world)
	if corridor == null:
		return -1
	return corridors.find(corridor)


func size_counts() -> Dictionary:
	var out := {
		RoomShape.SizeClass.SMALL: 0,
		RoomShape.SizeClass.MEDIUM: 0,
		RoomShape.SizeClass.LARGE: 0,
	}
	for entry in rooms:
		out[int(entry["size_class"])] += 1
	return out


func summary() -> String:
	var sc := size_counts()
	return "第%d层：房间%d（小%d/中%d/大%d）走廊%d ｜ Boss %d ｜ 容器 %d ｜ 地板%d ｜ 种子%d" % [
		layer_index + 1, rooms.size(),
		sc[RoomShape.SizeClass.SMALL], sc[RoomShape.SizeClass.MEDIUM], sc[RoomShape.SizeClass.LARGE],
		corridors.size(), boss_cells.size(), vessel_cells().size(),
		floor_world.size(), seed_used,
	]


func to_dict() -> Dictionary:
	var room_info: Array = []
	for entry in rooms:
		var inst: RoomInstance = entry["instance"]
		room_info.append({
			"cell": [entry["cell"].x, entry["cell"].y],
			"offset": [entry["offset"].x, entry["offset"].y],
			"size": entry["size_class"],
			"type": inst.room_type,
			"is_boss": inst.is_boss,
			"event": String(inst.event.id) if inst.event != null else "",
			"vessel": inst.has_vessel,
		})
	var corridor_info: Array = []
	for c in corridors:
		corridor_info.append({
			"rooms": c.room_count(),
			"branches": c.branch_count(),
			"length": c.total_length(),
			"bend": c.direction_changes(),
		})
	return {
		"seed": seed_used,
		"layer": layer_index,
		"size_class": size_class,
		"spawn_cell": [spawn_cell.x, spawn_cell.y],
		"boss_cells": boss_cells.map(func(c): return [c.x, c.y]),
		"rooms": room_info,
		"corridors": corridor_info,
		"floor_count": floor_world.size(),
	}
