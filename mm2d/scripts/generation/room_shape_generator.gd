class_name RoomShapeGenerator
extends RefCounted
## 房间外形生成算法（纯函数，数据驱动，不碰节点/全局 RNG）。
##
## 流程：
##   1. 按尺寸等级取一组"核心矩形"内部格（四边各留 2 格给墙与起伏）
##   2. 四边各做 2~4 段随机凸起 / 凹陷（每段 3~7 格宽、1~2 格深）→ 不规则轮廓
##   3. 用四边轮廓的**交集**求地板格（不是纯矩形）
##   4. 取最大连通块，面积不足就重试
##   5. 在边界上凿 2 格宽的门洞通道（数量由房间参数决定）
##   6. 地板周围 8 邻域填墙体（保证 4 向移动不漏）

const MARGIN := 2
const MIN_HEIGHT := 4
const MIN_WIDTH := 6
const MAX_ATTEMPTS := 8
const DOOR_WIDTH := 2


static func generate(seed: int, size_class: int, door_min: int, door_max: int) -> RoomShape:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	var want_doors := door_max > 0
	for attempt in MAX_ATTEMPTS:
		var shape := _make_floor(rng, size_class)
		if want_doors:
			_carve_doors(rng, shape, door_min, door_max)
		_rebuild_walls(shape)
		if want_doors and shape.doors.is_empty():
			continue
		if shape.floor_area() >= int(RoomShape.MIN_FLOOR[size_class]):
			return shape

	# 兜底：矩形房间（保证一定有可用房间）
	var fallback := RoomShape.new()
	fallback.size_class = size_class
	var dims: Vector2i = RoomShape.SIZE_DIMS[size_class]
	fallback.bounds = Rect2i(Vector2i(-dims.x / 2, -dims.y / 2), dims)
	_fill_rectangle(fallback)
	if want_doors:
		_carve_doors(rng, fallback, door_min, door_max)
	_rebuild_walls(fallback)
	return fallback


# ---------------------------------------------------------------- 轮廓

static func _make_floor(rng: RandomNumberGenerator, size_class: int) -> RoomShape:
	var shape := RoomShape.new()
	shape.size_class = size_class
	var dims: Vector2i = RoomShape.SIZE_DIMS[size_class]
	shape.bounds = Rect2i(Vector2i(-dims.x / 2, -dims.y / 2), dims)
	var b := shape.bounds

	# 核心矩形（四边各留 MARGIN 格）
	var l := b.position.x + MARGIN
	var r := b.position.x + b.size.x - 1 - MARGIN
	var t := b.position.y + MARGIN
	var btm := b.position.y + b.size.y - 1 - MARGIN

	# 允许起伏到的范围（再往外留 1 格墙）
	var x_lo := b.position.x + 1
	var x_hi := b.position.x + b.size.x - 2
	var y_lo := b.position.y + 1
	var y_hi := b.position.y + b.size.y - 2

	var top := {}
	var bottom := {}
	var left := {}
	var right := {}
	for x in range(x_lo, x_hi + 1):
		top[x] = t
		bottom[x] = btm
	for y in range(y_lo, y_hi + 1):
		left[y] = l
		right[y] = r

	# 四边随机起伏（out_sign 表示"向外"的坐标方向；房间越大起伏越宽）
	var span_max := 5 + size_class * 2
	_perturb(rng, top, l, r, t, -1, y_lo, span_max)
	_perturb(rng, bottom, l, r, btm, 1, y_hi, span_max)
	_perturb(rng, left, t, btm, l, -1, x_lo, span_max)
	_perturb(rng, right, t, btm, r, 1, x_hi, span_max)

	# 保证每条轴上的最小宽度/高度
	for x in top.keys():
		top[x] = mini(int(top[x]), int(bottom[x]) - MIN_HEIGHT)
	for y in left.keys():
		left[y] = mini(int(left[y]), int(right[y]) - MIN_WIDTH)

	# 地板 = 四边轮廓的交集
	var cells := {}
	for x in range(x_lo, x_hi + 1):
		var y_from := maxi(int(top[x]), y_lo)
		var y_to := mini(int(bottom[x]), y_hi)
		for y in range(y_from, y_to + 1):
			if x < int(left[y]) or x > int(right[y]):
				continue
			cells[Vector2i(x, y)] = true

	shape.floor = _largest_component(cells)
	return shape


## 在一条边的轮廓上叠 2~4 段凸起/凹陷
static func _perturb(rng: RandomNumberGenerator, profile: Dictionary,
		key_lo: int, key_hi: int, base: int, out_sign: int, bulge_limit: int,
		span_max: int = 7) -> void:
	var ops := rng.randi_range(2, 4)
	for i in ops:
		var span := rng.randi_range(3, maxi(3, span_max))
		var max_start := maxi(key_lo, key_hi - span + 1)
		var start := rng.randi_range(key_lo, max_start)
		var depth := rng.randi_range(-2, 2)
		if depth == 0:
			continue
		var value := base + out_sign * depth
		# depth>0 向外（到 bulge_limit），depth<0 向内（最多 2 格）
		var inward := base - out_sign * 2
		var lo := mini(bulge_limit, inward)
		var hi := maxi(bulge_limit, inward)
		value = clampi(value, lo, hi)
		for k in range(start, start + span):
			if profile.has(k):
				profile[k] = value


# ---------------------------------------------------------------- 门

static func _carve_doors(rng: RandomNumberGenerator, shape: RoomShape, door_min: int, door_max: int) -> void:
	var sides := [0, 1, 2, 3]
	_shuffle(sides, rng)
	var wanted := clampi(rng.randi_range(maxi(door_min, 1), maxi(door_max, 1)), 1, 4)

	var made := 0
	for side in sides:
		if made >= wanted:
			break
		if _try_door(rng, shape, side):
			made += 1

	if made == 0:
		# 兜底：至少给一个南门（0 上 / 1 右 / 2 下 / 3 左）
		for side in [2, 0, 1, 3]:
			if _try_door(rng, shape, side):
				break


## 某条边的几何设定（外法线方向 + 可切线位置区间）
## 注意：start_lo/start_hi 是**沿边的切线下标**（0 = 该边起点格），不是世界坐标。
static func _side_setup(b: Rect2i, side: int) -> Dictionary:
	var out_dir: Vector2i
	var start_lo: int = 1
	var start_hi: int
	match side:
		0:
			out_dir = Vector2i(0, -1)
			start_hi = b.size.x - 1 - DOOR_WIDTH
		1:
			out_dir = Vector2i(1, 0)
			start_hi = b.size.y - 1 - DOOR_WIDTH
		2:
			out_dir = Vector2i(0, 1)
			start_hi = b.size.x - 1 - DOOR_WIDTH
		_:
			out_dir = Vector2i(-1, 0)
			start_hi = b.size.y - 1 - DOOR_WIDTH
	return {"out_dir": out_dir, "start_lo": start_lo, "start_hi": start_hi}


## 在指定边的指定切线位置开门（布局器用它把两个房间的门对齐到走廊两端）
static func carve_door_at(shape: RoomShape, side: int, start: int) -> bool:
	var b := shape.bounds
	var setup := _side_setup(b, side)
	var out_dir: Vector2i = setup["out_dir"]
	var start_lo: int = setup["start_lo"]
	var start_hi: int = setup["start_hi"]
	if start_hi < start_lo or start < start_lo or start > start_hi:
		return false

	# 避免两扇门在同一条边上贴在一起拼成超大门口
	for pad in range(-1, DOOR_WIDTH + 1):
		var check_cell := _edge_cell(b, side, start + pad)
		if shape.door_cells.has(check_cell):
			return false

	var lane_origins: Array[Vector2i] = []
	var steps: Array[int] = []
	for w in DOOR_WIDTH:
		var origin := _edge_cell(b, side, start + w)
		var step := 0
		var found := -1
		while step < 8:
			var cell: Vector2i = origin - out_dir * step
			if not _in_bounds(b, cell):
				break
			if shape.is_floor(cell):
				found = step
				break
			step += 1
		if found < 0:
			return false
		lane_origins.append(origin)
		steps.append(found)

	var max_step := 0
	for s in steps:
		max_step = maxi(max_step, s)

	var corridor: Array[Vector2i] = []
	var added_floor: Array[Vector2i] = []
	var door_cells: Array[Vector2i] = []
	for w in DOOR_WIDTH:
		var origin: Vector2i = lane_origins[w]
		for step in range(0, max_step + 1):
			var cell: Vector2i = origin - out_dir * step
			if not _in_bounds(b, cell):
				continue
			if not shape.floor.has(cell):
				added_floor.append(cell)
			shape.floor[cell] = true
			corridor.append(cell)
			if step == 0:
				door_cells.append(cell)

	if door_cells.is_empty():
		return false

	for cell in door_cells:
		shape.door_cells[cell] = true
	shape.doors.append({
		"side": side,
		"cells": door_cells,
		"corridor": corridor,
		"added_floor": added_floor,
	})
	_rebuild_walls(shape)
	return true


static func _try_door(rng: RandomNumberGenerator, shape: RoomShape, side: int) -> bool:
	var setup := _side_setup(shape.bounds, side)
	var start_lo: int = setup["start_lo"]
	var start_hi: int = setup["start_hi"]
	if start_hi < start_lo:
		return false
	for attempt in 12:
		var start := rng.randi_range(start_lo, start_hi)
		if carve_door_at(shape, side, start):
			return true
	return false


## 某条边上的第 k 个外沿格（k 沿边方向从角落起算）
static func _edge_cell(b: Rect2i, side: int, k: int) -> Vector2i:
	match side:
		0:
			return Vector2i(b.position.x + k, b.position.y)
		1:
			return Vector2i(b.position.x + b.size.x - 1, b.position.y + k)
		2:
			return Vector2i(b.position.x + k, b.position.y + b.size.y - 1)
		_:
			return Vector2i(b.position.x, b.position.y + k)


# ---------------------------------------------------------------- 墙体 / 工具

static func _rebuild_walls(shape: RoomShape) -> void:
	shape.walls.clear()
	for cell in shape.floor.keys():
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var n: Vector2i = cell + Vector2i(dx, dy)
				if shape.floor.has(n):
					continue
				if not _in_bounds(shape.bounds, n):
					continue
				if shape.door_cells.has(n):
					continue
				shape.walls[n] = true


static func _fill_rectangle(shape: RoomShape) -> void:
	var b := shape.bounds
	for x in range(b.position.x + MARGIN, b.position.x + b.size.x - MARGIN):
		for y in range(b.position.y + MARGIN, b.position.y + b.size.y - MARGIN):
			shape.floor[Vector2i(x, y)] = true


static func _largest_component(cells: Dictionary) -> Dictionary:
	if cells.is_empty():
		return {}
	var best: Dictionary = {}
	var visited: Dictionary = {}

	for start in cells.keys():
		if visited.has(start):
			continue
		var comp: Dictionary = {}
		var queue: Array[Vector2i] = [start]
		visited[start] = true
		while not queue.is_empty():
			var cell: Vector2i = queue.pop_back()
			comp[cell] = true
			for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = cell + dir
				if cells.has(n) and not visited.has(n):
					visited[n] = true
					queue.append(n)
		if comp.size() > best.size():
			best = comp
	return best


static func _in_bounds(b: Rect2i, cell: Vector2i) -> bool:
	return cell.x >= b.position.x and cell.x < b.position.x + b.size.x \
		and cell.y >= b.position.y and cell.y < b.position.y + b.size.y


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
