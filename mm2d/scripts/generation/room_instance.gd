class_name RoomInstance
extends RefCounted
## 生成结果（纯数据，不含节点）。渲染层只读它，不参与生成。
##
## 坐标约定：tile = 房间内部格坐标（-13..12, -6..5）；world = 格中心像素坐标。

var room_id: StringName = &""
var room_name: String = ""
var room_type: int = 0
var kind: StringName = &""
var kind_name: String = ""
var seed_used: int = 0
var biome: BiomeDef = null
## 选中的地板/墙壁贴图主题（中世纪地牢主题）
var tile_theme: RoomTiles = null
## 房间外形（不规则轮廓 + 墙体环 + 门）
var shape: RoomShape = null
## 是否是 Boss 房（Boss 由事件实现，见 EventDef.category = "boss"）
var is_boss: bool = false

## 地面随机物品：[{item_id, count, tile:Vector2i, world:Vector2, rarity}]
var ground_items: Array = []
## 宝箱：[{tile, world, locked, rarity, sprite, loot:[{item_id,count,rarity}]}]
var chests: Array = []
## 生态物件：[{tile, world, spec:Dictionary}]
var props: Array = []
## 塔位结构：[{tile, world, allowed:Array, supplies_energy:bool}]
var structures: Array = []
## 事件（可能为 null）
var event: EventDef = null
## 空容器（容器房间）
var vessel_tile: Vector2i = Vector2i(0, 0)
var has_vessel: bool = false


func summary() -> String:
	var parts := PackedStringArray()
	parts.append("%s（%s）" % [room_name, _type_name(room_type)])
	parts.append("种类:%s" % kind_name)
	if shape != null:
		parts.append("尺寸:%s 门%d" % [shape.size_name(), shape.doors.size()])
	parts.append("生态:%s" % (biome.display_name if biome != null else "-"))
	if tile_theme != null and not tile_theme.display_name.is_empty():
		parts.append("贴图:%s" % tile_theme.display_name)
	parts.append("物品%d 宝箱%d 塔位%d" % [ground_items.size(), chests.size(), structures.size()])
	parts.append("事件:%s" % (event.display_name if event != null else "无"))
	parts.append("种子%d" % seed_used)
	return " ｜ ".join(parts)


## 调试 / 测试用：完整转 dict
func to_dict() -> Dictionary:
	return {
		"room_id": String(room_id),
		"room_name": room_name,
		"type": room_type,
		"kind": String(kind),
		"biome": String(biome.id) if biome != null else "",
		"tile_theme": String(tile_theme.id) if tile_theme != null else "",
		"seed": seed_used,
		"shape": shape.to_dict() if shape != null else {},
		"ground_items": ground_items.duplicate(true),
		"chests": chests.duplicate(true),
		"props_count": props.size(),
		"structures": structures.duplicate(true),
		"event": String(event.id) if event != null else "",
		"has_vessel": has_vessel,
		"is_boss": is_boss,
	}


func _type_name(type: int) -> String:
	match type:
		RoomDef.Type.NORMAL:
			return "普通"
		RoomDef.Type.SPECIAL:
			return "特殊"
		RoomDef.Type.VESSEL:
			return "容器"
		RoomDef.Type.RUIN:
			return "遗迹"
		_:
			return "?"
