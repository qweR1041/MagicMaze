class_name RoomShape
extends RefCounted
## 房间外形（纯数据）：不规则轮廓的格子集合 + 墙体环 + 门。
##
## 约定：
##   floor  可走地板格（含门洞通道）
##   walls  墙体格（地板周围 8 邻域、且在 bounds 内的非地板格）
##   door_cells 边界上的门格（渲染时用"门"贴图）
##   bounds 房间占用的格坐标范围（渲染时画贴图、碰撞都以此为准）
##
## 坐标：tile 格坐标，world = tile * 16 + 8（格中心）

enum SizeClass { SMALL, MEDIUM, LARGE }

const SIZE_DIMS := {
	SizeClass.SMALL: Vector2i(26, 16),
	SizeClass.MEDIUM: Vector2i(32, 20),
	SizeClass.LARGE: Vector2i(40, 25),
}
## 各个尺寸要求的最小地板格数
const MIN_FLOOR := {
	SizeClass.SMALL: 200,
	SizeClass.MEDIUM: 330,
	SizeClass.LARGE: 520,
}

const SIZE_NAMES := {
	SizeClass.SMALL: "小",
	SizeClass.MEDIUM: "中",
	SizeClass.LARGE: "大",
}

var size_class: int = SizeClass.MEDIUM
var bounds: Rect2i = Rect2i(-11, -6, 23, 13)

var floor: Dictionary = {}       # Vector2i -> true
var walls: Dictionary = {}       # Vector2i -> true
var door_cells: Dictionary = {}  # Vector2i -> true
## [{side:int, cells:Array[Vector2i], corridor:Array[Vector2i]}]
## side: 0 上 / 1 右 / 2 下 / 3 左
var doors: Array = []


func is_floor(t: Vector2i) -> bool:
	return floor.has(t)


func is_wall(t: Vector2i) -> bool:
	return walls.has(t)


func is_door(t: Vector2i) -> bool:
	return door_cells.has(t)


func floor_cells() -> Array:
	return floor.keys()


func wall_cells() -> Array:
	return walls.keys()


func floor_area() -> int:
	return floor.size()


func size_name() -> String:
	return SIZE_NAMES.get(size_class, "?")


func center_tile() -> Vector2i:
	var best := Vector2i.ZERO
	var best_dist := 1.0e12
	for tile in floor.keys():
		var d := Vector2(tile).length_squared()
		if d < best_dist:
			best_dist = d
			best = tile
	return best


## 玩家出生格里侧：优先南门通道，其次最靠南的中间地板
func spawn_tile() -> Vector2i:
	for door in doors:
		if int(door["side"]) == 2:
			var corridor: Array = door["corridor"]
			if not corridor.is_empty():
				var inside: Vector2i = corridor[corridor.size() - 1]
				var above := inside + Vector2i(0, -1)
				return above if is_floor(above) else inside

	var best := center_tile()
	var best_score := -1.0e12
	for tile in floor.keys():
		var score := float(tile.y) * 2.0 - absf(float(tile.x)) * 0.5
		if score > best_score:
			best_score = score
			best = tile
	return best


## 所有门洞通道格（放置物件时要避开）
func corridor_cells() -> Dictionary:
	var out := {}
	for door in doors:
		for tile in door["corridor"]:
			out[tile] = true
	return out


func to_dict() -> Dictionary:
	return {
		"size_class": size_class,
		"bounds": [bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y],
		"floor_area": floor.size(),
		"wall_count": walls.size(),
		"door_count": doors.size(),
		"doors": doors.size(),
	}
