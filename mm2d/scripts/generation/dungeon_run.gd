class_name DungeonRun
extends RefCounted
## 一次"闯关"（多层地牢）的生成结果：种子 → 每层 LayerLayout。
##
## 总层数与每层尺寸都可调：
##   DungeonRun.build(seed, total_layers, size_class, catalog)
##
## 每层用派生种子（run_seed:layer:i），所以整局完全可复现。

var seed_used: int = 0
var total_layers: int = 3
var layer_size_class: int = RoomShape.SizeClass.MEDIUM
var layers: Array = []   # Array[LayerLayout]


static func build(seed: int, total_layers: int, size_class: int, catalog: RoomCatalog) -> DungeonRun:
	var run := DungeonRun.new()
	run.seed_used = seed
	run.total_layers = maxi(1, total_layers)
	run.layer_size_class = size_class

	for i in run.total_layers:
		var layer_seed := hash("%d:layer:%d" % [seed, i])
		var layer := LayerLayout.build(layer_seed, i, size_class, catalog)
		layer.attach_boss_events(catalog)
		run.layers.append(layer)

	return run


func get_layer(index: int) -> LayerLayout:
	if index < 0 or index >= layers.size():
		return null
	return layers[index]


func summary() -> String:
	var parts := PackedStringArray()
	for layer in layers:
		parts.append("第%d层 房间%d/Boss%d" % [
			layer.layer_index + 1, layer.rooms.size(), layer.boss_cells.size()
		])
	return "地牢 %d 层（尺寸%d）｜ %s ｜ 种子 %d" % [
		total_layers, layer_size_class, "，".join(parts), seed_used
	]


func to_dict() -> Dictionary:
	var layer_data: Array = []
	for layer in layers:
		layer_data.append(layer.to_dict())
	return {
		"seed": seed_used,
		"total_layers": total_layers,
		"layer_size": layer_size_class,
		"layers": layer_data,
	}
