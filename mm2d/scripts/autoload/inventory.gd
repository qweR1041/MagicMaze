extends Node
## 背包：**扁平字典**（ID -> 数量），不做格子管理。
##
## 设计依据：设计框架 §4.4 / §7 / §4.10
##   - 材料（材料/灵核）与物品（消耗品/卷轴/装备）分两张表，UI 分开展示
##   - 全部跨层保留；迁移时灵核 100% 返还、基础材料折算
##
## 注意：具体物品与材料的数据还没定，这里只提供容器与 API。

signal changed
signal item_changed(item_id: StringName, amount: int)
signal material_changed(material_id: StringName, amount: int)

var _materials: Dictionary = {}
var _items: Dictionary = {}


# ---------------------------------------------------------------- 材料（塔材 / 灵核）

func add(material_id: StringName, amount: int = 1) -> void:
	if material_id == &"" or amount <= 0:
		return
	_materials[material_id] = int(_materials.get(material_id, 0)) + amount
	changed.emit()
	material_changed.emit(material_id, _materials[material_id])


func take(material_id: StringName, amount: int = 1) -> bool:
	var have := get_count(material_id)
	if have < amount:
		return false
	_materials[material_id] = have - amount
	if _materials[material_id] <= 0:
		_materials.erase(material_id)
	changed.emit()
	material_changed.emit(material_id, int(_materials.get(material_id, 0)))
	return true


func get_count(material_id: StringName) -> int:
	return int(_materials.get(material_id, 0))


func has_at_least(material_id: StringName, amount: int = 1) -> bool:
	return get_count(material_id) >= amount


func add_batch(loot: Dictionary) -> void:
	for id in loot.keys():
		add(StringName(id), int(loot[id]))


## UI 用：[[id, count], ...]
func material_entries() -> Array:
	var out := []
	for id in _materials.keys():
		out.append([id, int(_materials[id])])
	return out


# ---------------------------------------------------------------- 物品（背包）

func add_item(item_id: StringName, amount: int = 1) -> void:
	if item_id == &"" or amount <= 0:
		return
	_items[item_id] = int(_items.get(item_id, 0)) + amount
	changed.emit()
	item_changed.emit(item_id, _items[item_id])


func take_item(item_id: StringName, amount: int = 1) -> bool:
	var have := get_item_count(item_id)
	if have < amount:
		return false
	_items[item_id] = have - amount
	if _items[item_id] <= 0:
		_items.erase(item_id)
	changed.emit()
	item_changed.emit(item_id, int(_items.get(item_id, 0)))
	return true


func get_item_count(item_id: StringName) -> int:
	return int(_items.get(item_id, 0))


## UI 用：[[id, count], ...]，按加入顺序
func item_entries() -> Array:
	var out := []
	for id in _items.keys():
		out.append([id, int(_items[id])])
	return out


# ---------------------------------------------------------------- 通用

func snapshot() -> Dictionary:
	return _materials.duplicate()


func clear() -> void:
	_materials.clear()
	_items.clear()
	changed.emit()


func debug_line() -> String:
	if _materials.is_empty() and _items.is_empty():
		return "空"
	var parts: PackedStringArray = []
	for id in _items.keys():
		parts.append("%s×%d" % [id, _items[id]])
	for id in _materials.keys():
		parts.append("%s×%d" % [id, _materials[id]])
	return " ".join(parts)
