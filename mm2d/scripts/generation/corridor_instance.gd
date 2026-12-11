class_name CorridorInstance
extends RefCounted
## 一段走廊网络：**一个枢纽 + 2~4 扇门**（可连接多个房间，最多 4 间）。
##
## 世界坐标约定：整层共用一个全局格网格。

var id: StringName = &""
var corridor_name: String = ""
var seed_used: int = 0
var biome: BiomeDef = null
## 选中的地板/墙壁贴图主题
var tile_theme: RoomTiles = null

## 每个参与房间的门（每组 = 该房间在走廊这一侧的门格；world 坐标）
var door_groups: Array = []      # Array[Array[Vector2i]]
## 每个门组所属的逻辑房间格（布局层填，用于校验"房间图边是否有走廊"）
var door_rooms: Array = []       # Array[Vector2i]
## 每组的代表门格（分支起点）
var endpoints: Array = []        # Array[Vector2i]
## 每条分支的中心线（门 → 枢纽）
var centerlines: Array = []      # Array[Array[Vector2i]]
## 枢纽点
var junction: Vector2i = Vector2i.ZERO

var floor: Dictionary = {}
var walls: Dictionary = {}

var ground_items: Array = []
var chests: Array = []
var structures: Array = []


func room_count() -> int:
	return door_groups.size()


func branch_count() -> int:
	return centerlines.size()


func floor_area() -> int:
	return floor.size()


func total_length() -> int:
	var total := 0
	for line in centerlines:
		total += line.size()
	return total


## 所有分支的方向变化次数之和（衡量"弯不弯"）
func direction_changes() -> int:
	var changes := 0
	for line in centerlines:
		if line.size() < 3:
			continue
		var prev := Vector2i.ZERO
		for i in range(1, line.size()):
			var step: Vector2i = Vector2i(line[i]) - Vector2i(line[i - 1])
			if step == Vector2i.ZERO:
				continue
			step = Vector2i(signi(step.x), signi(step.y))
			if prev != Vector2i.ZERO and step != prev:
				changes += 1
			prev = step
	return changes


func all_door_cells() -> Array:
	var out: Array = []
	for group in door_groups:
		for cell in group:
			out.append(cell)
	return out


func summary() -> String:
	return "%s（连接%d房 生态:%s 贴图:%s 分支%d 弯曲%d 塔位%d 物品%d 宝箱%d 种子%d）" % [
		corridor_name, room_count(),
		biome.display_name if biome != null else "-",
		tile_theme.display_name if tile_theme != null and not tile_theme.display_name.is_empty() else "-",
		branch_count(), direction_changes(),
		structures.size(), ground_items.size(), chests.size(),
		seed_used,
	]


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"seed": seed_used,
		"biome": String(biome.id) if biome != null else "",
		"tile_theme": String(tile_theme.id) if tile_theme != null else "",
		"rooms": room_count(),
		"junction": [junction.x, junction.y],
		"endpoints": endpoints.map(func(c): return [c.x, c.y]),
		"branches": centerlines.size(),
		"floor_area": floor.size(),
		"direction_changes": direction_changes(),
		"ground_items": ground_items.duplicate(true),
		"chests": chests.duplicate(true),
		"structures": structures.duplicate(true),
	}
