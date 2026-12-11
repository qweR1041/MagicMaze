extends Node2D
## 地牢渲染层：把 DungeonRun / LayerLayout 画出来，并驱动层级切换、门切换、迷雾与小地图。
##
## 生成管线：
##   RoomCatalog → RoomGenerator → LayerLayout（房间图）→ DungeonRun（多层）→ 本文件
##
## 渲染策略（探索迷雾）：每个房间 / 走廊各是一个独立 Node2D 区域（自带 TileMapLayer、
## 墙体碰撞、内容物、灯光）。未探索区域被黑雾覆盖（隐藏且无碰撞），门显示为关闭状态；
## 探索过后该门切换为打开状态，且所有已去过的房间和走廊都保持可见。
##
## 按键：R 重新生成整局 ｜ [ ] 切换层 ｜ V 整层俯瞰 ｜ Tab 背包
## 启动参数：-- --layers=3 --size=1 --seed=12345 --layer=1

const TILE := 16.0
const VIEW_W := 480.0
const VIEW_H := 270.0

const TEX_TILEMAP := "res://assets/tiles/dungeon/tilemap_packed.png"
const TEX_MEDIEVAL_TILEMAP := "res://assets/tiles/dungeon/medieval_dungeon_tiles.png"
const MEDIEVAL_ATLAS_COLS := 11
const MEDIEVAL_ATLAS_ROWS := 6

const TYPE_NAMES := {
	RoomDef.Type.NORMAL: "普通",
	RoomDef.Type.SPECIAL: "特殊",
	RoomDef.Type.VESSEL: "容器",
	RoomDef.Type.RUIN: "遗迹",
}

const ITEM_ICONS := {
	&"potion_health": "res://assets/ui/icon_potion_red.png",
	&"potion_san": "res://assets/ui/icon_potion_blue.png",
	&"scroll_fireball": "res://assets/ui/icon_wand.png",
}
const ITEM_TINTS := {
	&"material_tier1": Color(0.66, 0.66, 0.55),
	&"material_tier2": Color(0.72, 0.66, 0.45),
	&"core_lamp": Color(1.0, 0.92, 0.55),
	&"core_flame": Color(1.0, 0.5, 0.15),
	&"core_guard": Color(0.55, 0.8, 1.0),
}
const RARITY_TINT := {
	1: Color(1, 1, 1),
	2: Color(0.85, 1.0, 0.85),
	3: Color(1.0, 0.95, 0.7),
	4: Color(1.0, 0.8, 1.0),
}

const CORRIDOR_WALL := 36
const CORRIDOR_WALL_ALT := 57

var _catalog: RoomCatalog
var _run: DungeonRun
var _layer: LayerLayout
var _layer_index: int = 0
var _run_seed: int = 0
var _total_layers: int = 3
var _layer_size: int = RoomShape.SizeClass.MEDIUM
var _forced_seed: int = -1
var _start_layer: int = 0
var _debug_corridor: bool = false
var _debug_walk: bool = false
var _debug_walk_target := Vector2.ZERO
var _debug_walk_done := false
var _debug_walk_tick: int = 0
var _debug_walk_vertical := false
var _debug_walk_last_pos := Vector2.ZERO
var _debug_walk_stuck := 0

var _player: Player2D
var _entities: Node2D
var _area_root: Node2D
var _hud: HUD2D
var _backpack: BackpackPanel
var _minimap: Minimap
var _camera: Camera2D

var _tile_set: TileSet
var _tile_source_id: int = -1
var _medieval_source_id: int = -1
## [{kind, index, node, tiles, walls, content}]
var _areas: Array = []
var _area_by_key: Dictionary = {}   # "room:0" -> area dict
## [{room_idx, corridor_idx, cells, is_open}]
var _door_links: Array = []

## true = 整层俯瞰（调试/布局查看）；false = 当前房间/走廊视角（实际游玩）
var _overview := false
## 玩家当前所在房间下标（-1 = 在走廊里，-100 = 未初始化）
var _current_room_index: int = -100
var _current_corridor_index: int = -1
var _visited_rooms: Dictionary = {}
var _visited_corridors: Dictionary = {}
var _fade: ColorRect

## 掉进虚空（所有区域之外）时的救援：记住最后一个合法位置
var _last_valid_position: Vector2 = Vector2.ZERO
var _lost_timer: float = 0.0
const LOST_RESCUE_DELAY := 0.3


func _ready() -> void:
	_run_seed = randi()
	_catalog = RoomCatalog.build()
	_apply_cli_overrides()

	_build_tile_set()
	_setup_darkness()

	_area_root = Node2D.new()
	_area_root.name = "WorldAreas"
	add_child(_area_root)

	_entities = Node2D.new()
	_entities.name = "Entities"
	_entities.y_sort_enabled = true
	add_child(_entities)

	_spawn_player()
	_setup_camera()
	_grant_starting_items()
	_setup_ui()

	_generate_run()
	print("[MM2D] 多层地牢就绪：R 重新生成 / [ ] 切层 / V 俯瞰 / WASD 移动 / Tab 背包")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"regenerate_room"):
		_generate_run()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"layer_prev"):
		_enter_layer(_layer_index - 1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"layer_next"):
		_enter_layer(_layer_index + 1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"camera_toggle"):
		_overview = not _overview
		_apply_visibility()
		_snap_camera()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _layer == null or _player == null or _camera == null:
		return
	if _overview:
		return
	_update_room_tracking(false)
	_update_lost_safety(delta)
	_update_camera(delta)
	if _debug_walk and not _debug_walk_done:
		_debug_walk_step()


## 调试：自动朝"出生房第一扇门外的走廊"走过去，用于实机验证门/走廊接缝与相机跟随
func _debug_walk_step() -> void:
	var to_target: Vector2 = _debug_walk_target - _player.global_position
	_debug_walk_tick += 1
	if _debug_walk_tick % 60 == 0:
		print("[debug-walk] t=%d pos=%s target=%s room=%d corridor=%d hud=%s" % [
			_debug_walk_tick, str(_player.global_position), str(_debug_walk_target),
			_current_room_index, _current_corridor_index,
			_hud.get_current_room_text() if _hud != null else "-"])
	if to_target.length() < 8.0:
		_release_move_actions()
		_debug_walk_done = true
		print("[debug-walk] arrived room=%d corridor=%d pos=%s camera=%s zoom=%s hud=%s" % [
			_current_room_index, _current_corridor_index,
			str(_player.global_position), str(_camera.position), str(_camera.zoom),
			_hud.get_current_room_text() if _hud != null else "-"])
		return
	_release_move_actions()
	if _debug_walk_vertical:
		if absf(to_target.y) > 8.0:
			Input.action_press(&"move_down" if to_target.y > 0.0 else &"move_up")
		elif absf(to_target.x) > 8.0:
			Input.action_press(&"move_right" if to_target.x > 0.0 else &"move_left")
	else:
		if absf(to_target.x) > 8.0:
			Input.action_press(&"move_right" if to_target.x > 0.0 else &"move_left")
		elif absf(to_target.y) > 8.0:
			Input.action_press(&"move_down" if to_target.y > 0.0 else &"move_up")

	# 卡住就换一个轴（碰到墙时）
	if (_player.global_position - _debug_walk_last_pos).length() < 0.5:
		_debug_walk_stuck += 1
	else:
		_debug_walk_stuck = 0
	_debug_walk_last_pos = _player.global_position
	if _debug_walk_stuck > 20:
		_debug_walk_stuck = 0
		_debug_walk_vertical = not _debug_walk_vertical


func _release_move_actions() -> void:
	for action in [&"move_left", &"move_right", &"move_up", &"move_down"]:
		if Input.is_action_pressed(action):
			Input.action_release(action)


## 万一玩家位置落在所有区域之外（几何接缝问题），短暂后拉回最后的合法位置
func _update_lost_safety(delta: float) -> void:
	var in_area := _current_room_index >= 0 or _current_corridor_index >= 0
	if in_area:
		_lost_timer = 0.0
		_last_valid_position = _player.global_position
		return
	_lost_timer += delta
	if _lost_timer >= LOST_RESCUE_DELAY:
		_lost_timer = 0.0
		if _last_valid_position != Vector2.ZERO:
			_player.global_position = _last_valid_position
			_update_room_tracking(true)
			_snap_camera()
			_flash_room_change()


func _apply_cli_overrides() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--layers="):
			_total_layers = clampi(int(arg.split("=")[1]), 1, 6)
		elif arg.begins_with("--size="):
			_layer_size = clampi(int(arg.split("=")[1]), 0, 2)
		elif arg.begins_with("--seed="):
			_forced_seed = int(arg.split("=")[1])
		elif arg.begins_with("--layer="):
			_start_layer = clampi(int(arg.split("=")[1]), 0, 5)
		elif arg == "--debug-corridor":
			_debug_corridor = true
		elif arg == "--debug-walk":
			_debug_walk = true


# ---------------------------------------------------------------- 生成 / 切层

func _generate_run() -> void:
	_run_seed = _forced_seed if _forced_seed >= 0 else randi()
	_run = DungeonRun.build(_run_seed, _total_layers, _layer_size, _catalog)
	_enter_layer(_start_layer)
	print("[地牢] %s" % _run.summary())


func _enter_layer(index: int) -> void:
	if _run == null:
		return
	_layer_index = clampi(index, 0, _run.layers.size() - 1)
	_layer = _run.get_layer(_layer_index)
	_render_layer()


func get_current_run() -> DungeonRun:
	return _run


func get_current_layer() -> LayerLayout:
	return _layer


func _render_layer() -> void:
	_clear_areas()

	_build_areas()
	_build_area_walls()

	_player.global_position = RoomGenerator.tile_to_world(_layer.spawn_tile_world())
	_player.vessel_position = _spawn_vessel_world()

	_visited_rooms.clear()
	_visited_corridors.clear()
	_current_room_index = -100
	_current_corridor_index = -1
	_spawn_debug_dummies()

	_update_room_tracking(true)
	_apply_visibility()
	_snap_camera()
	_last_valid_position = _player.global_position
	_lost_timer = 0.0
	_debug_walk_done = false
	if _debug_walk:
		_debug_walk_target = _find_debug_walk_target()
		_debug_walk_last_pos = _player.global_position
		_debug_walk_stuck = 0
		_debug_walk_vertical = absf(_debug_walk_target.y - _player.global_position.y) \
			> absf(_debug_walk_target.x - _player.global_position.x)

	if _debug_corridor:
		_debug_move_to_corridor()

	if _hud != null:
		_hud.set_room_info(
			"第 %d/%d 层 ｜ 房间 %d ｜ Boss %d ｜ 容器 %d" % [
				_layer_index + 1, _run.total_layers, _layer.rooms.size(),
				_layer.boss_cells.size(), _layer.vessel_cells().size(),
			],
			"地板%d 格 ｜ 种子 %d ｜ R 重新生成 ｜ [ ] 切层 ｜ V 视角" % [
				_layer.floor_world.size(), _layer.seed_used,
			],
		)
	if _minimap != null:
		_minimap.setup(_layer, _layer_index, _run.total_layers, _player)
		_minimap.set_visited(_visited_rooms, _visited_corridors)
	print("[层] %s" % _layer.summary())


## 调试：沿走廊分支逐格走一遍，找出"没有任何区域可见"的位置
func _debug_move_to_corridor() -> void:
	var bad := 0
	var checked := 0
	for corridor in _layer.corridors:
		for line in corridor.centerlines:
			for cell in line:
				_player.global_position = RoomGenerator.tile_to_world(cell)
				_update_room_tracking(false)
				_apply_visibility()
				var visible := 0
				for area in _areas:
					if area["node"].visible:
						visible += 1
				checked += 1
				if visible == 0:
					bad += 1
					print("[debug-corridor] BLACK at %s room=%d corridor=%d" % [
						str(cell), _current_room_index, _current_corridor_index])
	print("[debug-corridor] checked=%d black_positions=%d" % [checked, bad])
	# 结束后停在一个"纯走廊"格上（不在任何房间里），方便截图/观察
	for corridor in _layer.corridors:
		for cell in corridor.floor.keys():
			if _layer.room_at_world(RoomGenerator.tile_to_world(cell)) >= 0:
				continue
			var far := true
			for p in corridor.endpoints:
				if Vector2(cell - p).length() < 6.0:
					far = false
					break
			if not far:
				continue
			_player.global_position = RoomGenerator.tile_to_world(cell)
			_update_room_tracking(false)
			_apply_visibility()
			_snap_camera()
			print("[debug-corridor] placed in corridor cell=%s room=%d corridor=%d" % [
				str(cell), _current_room_index, _current_corridor_index])
			return


func _find_debug_walk_target() -> Vector2:
	var idx: int = _layer.cells_by_pos.get(_layer.spawn_cell, -1)
	if idx < 0:
		return _player.global_position
	var entry: Dictionary = _layer.rooms[idx]
	var inst: RoomInstance = entry["instance"]
	var offset: Vector2i = entry["offset"]
	if inst.shape.doors.is_empty():
		return _player.global_position
	var door: Dictionary = inst.shape.doors[0]
	var out_dir := LayerLayout._side_out_dir(int(door["side"]))
	var cells: Array = door["cells"]
	var mid: Vector2i = cells[cells.size() / 2]
	return RoomGenerator.tile_to_world(mid + offset + out_dir * 4)


func _spawn_vessel_world() -> Vector2:
	var idx: int = _layer.cells_by_pos.get(_layer.spawn_cell, -1)
	if idx < 0:
		return Vector2(99999, 99999)
	var entry: Dictionary = _layer.rooms[idx]
	var inst: RoomInstance = entry["instance"]
	var offset: Vector2i = entry["offset"]
	return RoomGenerator.tile_to_world(inst.vessel_tile + offset)


# ---------------------------------------------------------------- 区域（迷雾单位）

func _clear_areas() -> void:
	for child in _area_root.get_children():
		child.free()
	_areas.clear()
	_area_by_key.clear()
	_door_links.clear()


func _build_areas() -> void:
	for i in _layer.rooms.size():
		var entry: Dictionary = _layer.rooms[i]
		var area := _create_area("room", i, entry["instance"].room_type)
		_paint_room_area(area, i)
	for j in _layer.corridors.size():
		var area := _create_area("corridor", j, -1)
		_paint_corridor_area(area, j)
	_build_door_links()


func _build_door_links() -> void:
	_door_links.clear()
	for c_idx in _layer.corridors.size():
		var corridor: CorridorInstance = _layer.corridors[c_idx]
		var count := mini(corridor.door_groups.size(), corridor.door_rooms.size())
		for k in count:
			var room_cell: Vector2i = corridor.door_rooms[k]
			var room_idx: int = int(_layer.cells_by_pos.get(room_cell, -1))
			if room_idx < 0:
				continue
			_door_links.append({
				"room_idx": room_idx,
				"corridor_idx": c_idx,
				"cells": corridor.door_groups[k],
				"is_open": false,
			})


func _create_area(kind: String, index: int, room_type: int) -> Dictionary:
	var node := Node2D.new()
	node.name = "%s_%d" % ["Room" if kind == "room" else "Corridor", index]
	_area_root.add_child(node)

	var tiles := TileMapLayer.new()
	tiles.name = "Tiles"
	tiles.tile_set = _tile_set
	tiles.z_index = -5 if kind == "room" else -6
	node.add_child(tiles)

	var content := Node2D.new()
	content.name = "Content"
	node.add_child(content)

	node.visible = false
	var area := {
		"kind": kind,
		"index": index,
		"room_type": room_type,
		"node": node,
		"tiles": tiles,
		"content": content,
		"wall_body": null,
	}
	_areas.append(area)
	_area_by_key["%s:%d" % [kind, index]] = area
	return area


func _paint_room_area(area: Dictionary, room_idx: int) -> void:
	var entry: Dictionary = _layer.rooms[room_idx]
	var inst: RoomInstance = entry["instance"]
	var offset: Vector2i = entry["offset"]
	var shape := inst.shape
	var tiles: RoomTiles = inst.tile_theme if inst.tile_theme != null else _catalog.tiles_for(inst.room_type)
	area["tile_theme"] = tiles
	var layer: TileMapLayer = area["tiles"]
	var content: Node2D = area["content"]

	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:%d" % [_layer.seed_used, room_idx, 7])

	for cell in shape.floor.keys():
		var world: Vector2i = cell + offset
		var idx: int = tiles.floor_pool[rng.randi_range(0, tiles.floor_pool.size() - 1)]
		if rng.randf() < 0.07:
			idx = tiles.accent
		_set_theme_cell(layer, world, tiles, idx, 48)

	for cell in shape.walls.keys():
		var world: Vector2i = cell + offset
		var idx := tiles.wall_primary
		if shape.is_floor(cell + Vector2i(0, 1)):
			idx = tiles.wall_top if rng.randf() < 0.65 else tiles.wall_primary
		elif shape.is_floor(cell + Vector2i(0, -1)):
			idx = tiles.wall_bottom
		elif rng.randf() < 0.45:
			idx = tiles.wall_alt
		_set_theme_cell(layer, world, tiles, idx, 36)

	for cell in shape.door_cells.keys():
		var world: Vector2i = cell + offset
		_set_theme_cell(layer, world, tiles, tiles.door, 33)

	# 内容物
	var shift := Vector2(offset.x, offset.y) * TILE
	for e in inst.props:
		_spawn_prop(content, e["spec"], e["world"] + shift)
	for e in inst.structures:
		_spawn_structure(content, e["world"] + shift)
	for e in inst.chests:
		_spawn_chest(content, e, e["world"] + shift)
	for e in inst.ground_items:
		_spawn_item(content, e, e["world"] + shift)
	if inst.has_vessel:
		_spawn_vessel(content, RoomGenerator.tile_to_world(inst.vessel_tile) + shift)
	if inst.is_boss:
		_spawn_boss_marker(content, RoomGenerator.tile_to_world(shape.center_tile()) + shift)
	_place_room_light(content, inst, offset)


func _paint_corridor_area(area: Dictionary, corridor_idx: int) -> void:
	var corridor: CorridorInstance = _layer.corridors[corridor_idx]
	var layer: TileMapLayer = area["tiles"]
	var content: Node2D = area["content"]

	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d" % [corridor.seed_used, corridor_idx])
	var tiles: RoomTiles = corridor.tile_theme
	if tiles == null:
		tiles = _catalog.tiles_for(RoomDef.Type.NORMAL)
	area["tile_theme"] = tiles

	for cell in corridor.floor.keys():
		var idx: int = tiles.floor_pool[rng.randi_range(0, tiles.floor_pool.size() - 1)]
		if rng.randf() < 0.06:
			idx = tiles.accent
		_set_theme_cell(layer, cell, tiles, idx, 48)
	for cell in corridor.walls.keys():
		var wall_idx := tiles.wall_primary
		if corridor.floor.has(cell + Vector2i(0, 1)):
			wall_idx = tiles.wall_top if rng.randf() < 0.65 else tiles.wall_primary
		elif corridor.floor.has(cell + Vector2i(0, -1)):
			wall_idx = tiles.wall_bottom
		elif rng.randf() < 0.45:
			wall_idx = tiles.wall_alt
		_set_theme_cell(layer, cell, tiles, wall_idx, CORRIDOR_WALL)
	for cell in corridor.all_door_cells():
		_set_theme_cell(layer, Vector2i(cell), tiles, tiles.door, 33)

	for e in corridor.structures:
		_spawn_structure(content, e["world"])
	for e in corridor.chests:
		_spawn_chest(content, e, e["world"])
	for e in corridor.ground_items:
		_spawn_item(content, e, e["world"])

	var tint := Color(1.0, 0.74, 0.42)
	if corridor.biome != null:
		tint = corridor.biome.light_color
	# 沿每条分支每隔一段放一盏灯：走廊很长，只放中点会大片全黑
	for line in corridor.centerlines:
		var step := 10
		var i := 0
		while i < line.size():
			_add_light(content, RoomGenerator.tile_to_world(line[i]), tint, 1.15, 0.7)
			i += step
	if not corridor.centerlines.is_empty():
		_add_light(content, RoomGenerator.tile_to_world(corridor.junction), tint, 1.3, 0.85)


# ---------------------------------------------------------------- 区域墙体碰撞

func _build_area_walls() -> void:
	for area in _areas:
		var cells := _area_wall_cells(area)
		if cells.is_empty():
			continue
		var body := StaticBody2D.new()
		body.name = "Walls"
		body.collision_layer = 0
		body.collision_mask = 0
		var area_node: Node2D = area["node"]
		area_node.add_child(body)
		area["wall_body"] = body

		var by_row := {}
		for cell in cells.keys():
			if not by_row.has(cell.y):
				by_row[cell.y] = []
			by_row[cell.y].append(cell.x)

		for y in by_row.keys():
			var xs: Array = by_row[y]
			xs.sort()
			var run_start: int = xs[0]
			var prev: int = xs[0]
			for i in range(1, xs.size()):
				var x: int = xs[i]
				if x == prev + 1:
					prev = x
					continue
				_add_wall_run(body, run_start, prev, y)
				run_start = x
				prev = x
			_add_wall_run(body, run_start, prev, y)


func _area_wall_cells(area: Dictionary) -> Dictionary:
	var cells := {}
	if area["kind"] == "room":
		var entry: Dictionary = _layer.rooms[area["index"]]
		var inst: RoomInstance = entry["instance"]
		var offset: Vector2i = entry["offset"]
		for local in inst.shape.walls.keys():
			cells[local + offset] = true
	else:
		var corridor: CorridorInstance = _layer.corridors[area["index"]]
		for cell in corridor.walls.keys():
			cells[cell] = true
	return cells


func _add_wall_run(body: StaticBody2D, x0: int, x1: int, y: int) -> void:
	var cs := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2((x1 - x0 + 1) * TILE, TILE)
	cs.shape = box
	cs.position = Vector2((x0 + x1 + 1) * TILE * 0.5, (y + 0.5) * TILE)
	body.add_child(cs)


# ---------------------------------------------------------------- 可见性（迷雾）

func _apply_visibility() -> void:
	var active_room := _current_room_index
	var active_corridor := _current_corridor_index
	if active_room < 0 and active_corridor < 0:
		active_corridor = _layer.corridor_index_at_world(_player.global_position)

	# 兜底：玩家若处于任何区域之外（卡墙/出生点异常），显示最近的区域，避免全黑
	if not _overview and active_room < 0 and active_corridor < 0:
		var fallback := _nearest_area()
		if not fallback.is_empty():
			if fallback["kind"] == "room":
				active_room = int(fallback["index"])
			else:
				active_corridor = int(fallback["index"])

	for area in _areas:
		var visible := _overview
		if not visible:
			var idx := int(area["index"])
			if area["kind"] == "room":
				visible = _visited_rooms.has(idx) or idx == active_room
			else:
				visible = _visited_corridors.has(idx) or idx == active_corridor
		var node: Node2D = area["node"]
		if node.visible != visible:
			node.visible = visible
		var body: StaticBody2D = area["wall_body"]
		if body != null:
			var target_layer := 1 if visible else 0
			if body.collision_layer != target_layer:
				body.collision_layer = target_layer

	_update_door_visuals()


## 根据门两侧（房间与走廊）是否均已探索，切换门贴图为打开或关闭
func _update_door_visuals() -> void:
	for link in _door_links:
		var room_idx: int = link["room_idx"]
		var corridor_idx: int = link["corridor_idx"]
		var should_open: bool = _visited_rooms.has(room_idx) and _visited_corridors.has(corridor_idx)
		if bool(link["is_open"]) == should_open:
			continue
		link["is_open"] = should_open
		_paint_door_link(link, should_open)


func _paint_door_link(link: Dictionary, is_open: bool) -> void:
	var fallback_idx := 48 if is_open else 33
	var room_area: Dictionary = _area_by_key.get("room:%d" % int(link["room_idx"]), {})
	if not room_area.is_empty():
		var r_tiles: RoomTiles = room_area.get("tile_theme", null)
		var r_layer: TileMapLayer = room_area["tiles"]
		var r_idx: int = (r_tiles.door_open if is_open else r_tiles.door) if r_tiles != null else fallback_idx
		for cell in link["cells"]:
			_set_theme_cell(r_layer, Vector2i(cell), r_tiles, r_idx, fallback_idx)
	var cor_area: Dictionary = _area_by_key.get("corridor:%d" % int(link["corridor_idx"]), {})
	if not cor_area.is_empty():
		var c_tiles: RoomTiles = cor_area.get("tile_theme", null)
		var c_layer: TileMapLayer = cor_area["tiles"]
		var c_idx: int = (c_tiles.door_open if is_open else c_tiles.door) if c_tiles != null else fallback_idx
		for cell in link["cells"]:
			_set_theme_cell(c_layer, Vector2i(cell), c_tiles, c_idx, fallback_idx)


func _nearest_area() -> Dictionary:
	var best: Dictionary = {}
	var best_dist := INF
	for area in _areas:
		var center := Vector2.ZERO
		if area["kind"] == "room":
			var entry: Dictionary = _layer.rooms[area["index"]]
			var inst: RoomInstance = entry["instance"]
			center = RoomGenerator.tile_to_world(inst.shape.center_tile() + entry["offset"])
		else:
			var corridor: CorridorInstance = _layer.corridors[area["index"]]
			center = RoomGenerator.tile_to_world(corridor.junction)
		var d := _player.global_position.distance_to(center)
		if d < best_dist:
			best_dist = d
			best = area
	return best


# ---------------------------------------------------------------- 门切换 / 当前房间

## 每帧检测玩家所在房间/走廊是否变化 → 更新 HUD、小地图、迷雾、播过场
func _update_room_tracking(initial: bool) -> void:
	var idx := _layer.room_at_world(_player.global_position)
	var corridor_idx := -1
	if idx < 0:
		corridor_idx = _layer.corridor_index_at_world(_player.global_position)

	# 门洞切换迟滞：收紧门的触发范围，避免在门口边缘擦边即频繁切换
	if not initial:
		if _current_room_index >= 0 and idx < 0 and corridor_idx >= 0:
			if _is_near_room_door_edge(_current_room_index, _player.global_position, 5.0):
				return
		elif _current_room_index < 0 and _current_corridor_index >= 0 and idx >= 0:
			if _is_on_outer_door_lip(idx, _player.global_position, 5.0):
				return

	var room_changed := idx != _current_room_index
	var corridor_changed := corridor_idx != _current_corridor_index
	if not room_changed and not corridor_changed:
		return
	_current_room_index = idx
	_current_corridor_index = corridor_idx

	var newly_explored := false
	if idx >= 0:
		var entry: Dictionary = _layer.rooms[idx]
		var inst: RoomInstance = entry["instance"]
		var was_visited := _visited_rooms.has(idx)
		if not was_visited:
			_visited_rooms[idx] = true
			newly_explored = true
		if _hud != null:
			_hud.set_current_room(_room_text(inst))
		if _minimap != null:
			_minimap.set_current_cell(entry["cell"])
			if newly_explored:
				_minimap.reveal_room(idx)
		if not initial:
			EventBus.room_entered.emit(inst.room_type, inst.is_boss, entry["cell"])
	else:
		if corridor_idx >= 0:
			var was_visited := _visited_corridors.has(corridor_idx)
			if not was_visited:
				_visited_corridors[corridor_idx] = true
				newly_explored = true
			var corridor: CorridorInstance = _layer.corridors[corridor_idx]
			var corridor_text := "走廊 · 通道"
			if corridor.biome != null:
				corridor_text = "走廊 · %s" % corridor.biome.display_name
			if _hud != null:
				_hud.set_current_room(corridor_text)
			if _minimap != null and newly_explored:
				_minimap.reveal_corridor(corridor_idx)
			if not initial:
				EventBus.corridor_entered.emit()
		else:
			if _hud != null:
				_hud.set_current_room("未知区域")

	# 仅在初始化、首次探索新区域或掉出区域兜底时刷新可见性与门状态；
	# 已探索区域之间穿门不再触发"切门"（不重绘整张小地图、不闪黑、不强制拉扯相机）
	if initial or newly_explored or (idx < 0 and corridor_idx < 0):
		_apply_visibility()


## 玩家是否仍紧贴当前房间门洞外沿（未真正迈出门口）
func _is_near_room_door_edge(room_idx: int, world_pos: Vector2, margin: float) -> bool:
	if room_idx < 0 or room_idx >= _layer.rooms.size():
		return false
	var entry: Dictionary = _layer.rooms[room_idx]
	var inst: RoomInstance = entry["instance"]
	var offset: Vector2i = entry["offset"]
	for local in inst.shape.door_cells.keys():
		var wc: Vector2i = Vector2i(local) + offset
		var rect := Rect2(Vector2(wc.x * TILE, wc.y * TILE), Vector2(TILE, TILE)).grow(margin)
		if rect.has_point(world_pos):
			return true
	return false


## 从走廊走向房间时，玩家若只踩在门格最外侧 margin 像素内则暂不切换
func _is_on_outer_door_lip(room_idx: int, world_pos: Vector2, margin: float) -> bool:
	if room_idx < 0 or room_idx >= _layer.rooms.size():
		return false
	var entry: Dictionary = _layer.rooms[room_idx]
	var inst: RoomInstance = entry["instance"]
	var offset: Vector2i = entry["offset"]
	var cell := Vector2i(floori(world_pos.x / TILE), floori(world_pos.y / TILE))
	var local := cell - offset
	if not inst.shape.is_door(local):
		return false
	for door in inst.shape.doors:
		var cells: Array = door["cells"]
		if not cells.has(local):
			continue
		var side := int(door["side"])
		var local_px := Vector2(world_pos.x - cell.x * TILE, world_pos.y - cell.y * TILE)
		match side:
			0:
				return local_px.y < margin
			1:
				return local_px.x > TILE - margin
			2:
				return local_px.y > TILE - margin
			_:
				return local_px.x < margin
	return false


func _room_text(inst: RoomInstance) -> String:
	var type_name: String = TYPE_NAMES.get(inst.room_type, "房间")
	var parts := PackedStringArray()
	parts.append("当前：%s房" % type_name)
	if inst.has_vessel:
		parts.append("容器")
	if inst.is_boss:
		parts.append("BOSS")
	if inst.biome != null:
		parts.append(inst.biome.display_name)
	if inst.tile_theme != null and not inst.tile_theme.display_name.is_empty():
		parts.append(inst.tile_theme.display_name)
	if inst.event != null:
		parts.append("事件：%s" % inst.event.display_name)
	return " ｜ ".join(parts)


## 进出门时的短暂暗场，让"切换房间"有反馈
func _flash_room_change() -> void:
	if _fade == null:
		return
	_fade.color.a = 0.45
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 0.0, 0.22)


## 相机：始终跟随玩家（平滑跟随）
func _update_camera(delta: float) -> void:
	if _camera == null or _player == null:
		return
	var t := clampf(delta * 8.0, 0.0, 1.0)
	_camera.position = _camera.position.lerp(_player.global_position, t)
	_camera.zoom = _camera.zoom.lerp(Vector2.ONE, t)


func _snap_camera() -> void:
	if _overview:
		_fit_camera()
		return
	if _camera != null and _player != null:
		_camera.position = _player.global_position
		_camera.zoom = Vector2.ONE


func _fit_camera() -> void:
	if _camera == null or _layer == null:
		return
	var b := _layer.world_bounds()
	var world_w := float(b.size.x) * TILE
	var world_h := float(b.size.y) * TILE
	var zoom := minf(VIEW_W / world_w, VIEW_H / world_h) * 0.94
	zoom = clampf(zoom, 0.06, 1.0)
	_camera.zoom = Vector2(zoom, zoom)
	_camera.position = Vector2(
		(b.position.x + b.size.x * 0.5) * TILE,
		(b.position.y + b.size.y * 0.5) * TILE
	)


# ---------------------------------------------------------------- 地块工具

func _build_tile_set() -> void:
	_tile_set = TileSet.new()
	_tile_set.tile_size = Vector2i(int(TILE), int(TILE))
	if ResourceLoader.exists(TEX_TILEMAP):
		var legacy_tex: Texture2D = load(TEX_TILEMAP)
		if legacy_tex != null:
			var atlas := TileSetAtlasSource.new()
			atlas.texture = legacy_tex
			atlas.texture_region_size = Vector2i(int(TILE), int(TILE))
			for row in 11:
				for col in 12:
					atlas.create_tile(Vector2i(col, row))
			_tile_source_id = _tile_set.add_source(atlas)
	if ResourceLoader.exists(TEX_MEDIEVAL_TILEMAP):
		var medieval_tex: Texture2D = load(TEX_MEDIEVAL_TILEMAP)
		if medieval_tex != null:
			var med_atlas := TileSetAtlasSource.new()
			med_atlas.texture = medieval_tex
			med_atlas.texture_region_size = Vector2i(int(TILE), int(TILE))
			for row in MEDIEVAL_ATLAS_ROWS:
				for col in MEDIEVAL_ATLAS_COLS:
					med_atlas.create_tile(Vector2i(col, row))
			_medieval_source_id = _tile_set.add_source(med_atlas)


@warning_ignore("integer_division")
func _tile_coords(index: int) -> Vector2i:
	return Vector2i(index % 12, index / 12)


@warning_ignore("integer_division")
func _set_theme_cell(layer: TileMapLayer, cell: Vector2i, tiles: RoomTiles,
		tile_idx: int, fallback_idx: int) -> void:
	if tiles != null and tiles.use_custom_atlas and _medieval_source_id >= 0:
		var cols := maxi(1, tiles.atlas_cols)
		layer.set_cell(cell, _medieval_source_id, Vector2i(tile_idx % cols, tile_idx / cols))
	elif _tile_source_id >= 0:
		var idx := fallback_idx if (tiles != null and tiles.use_custom_atlas) else tile_idx
		layer.set_cell(cell, _tile_source_id, _tile_coords(idx))


# ---------------------------------------------------------------- 内容物

func _spawn_boss_marker(parent: Node2D, pos: Vector2) -> void:
	var label := Label.new()
	label.text = "BOSS 房（事件）"
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	label.position = pos + Vector2(-34, -34)
	parent.add_child(label)


func _spawn_prop(parent: Node2D, spec: Dictionary, pos: Vector2) -> void:
	var node := PropNode.new()
	node.setup(spec)
	node.position = pos
	parent.add_child(node)


func _spawn_structure(parent: Node2D, pos: Vector2) -> void:
	var pad := PropNode.new()
	pad.setup({"shape": "pad", "color": Color(0.55, 0.85, 1.0), "collides": false, "z": 0})
	pad.position = pos
	parent.add_child(pad)

	var label := Label.new()
	label.text = "塔位"
	label.add_theme_font_size_override("font_size", 7)
	label.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))
	label.position = pos + Vector2(-10, -20)
	parent.add_child(label)


func _spawn_chest(parent: Node2D, entry: Dictionary, pos: Vector2) -> void:
	var path: String = entry["sprite"]
	if not ResourceLoader.exists(path):
		return
	var sprite := Sprite2D.new()
	sprite.texture = load(path)
	sprite.position = pos
	sprite.z_index = 2
	sprite.modulate = RARITY_TINT.get(int(entry["rarity"]), Color.WHITE)
	parent.add_child(sprite)


func _spawn_item(parent: Node2D, entry: Dictionary, pos: Vector2) -> void:
	var item_id: StringName = entry["item_id"]
	if ITEM_ICONS.has(item_id) and ResourceLoader.exists(ITEM_ICONS[item_id]):
		var sprite := Sprite2D.new()
		sprite.texture = load(ITEM_ICONS[item_id])
		sprite.position = pos
		sprite.z_index = 2
		sprite.modulate = RARITY_TINT.get(int(entry["rarity"]), Color.WHITE)
		parent.add_child(sprite)
	else:
		var node := PropNode.new()
		node.setup({
			"shape": "vessel",
			"color": ITEM_TINTS.get(item_id, Color(0.7, 0.7, 0.7)),
			"z": 2,
		})
		node.scale = Vector2(0.32, 0.32)
		node.position = pos
		parent.add_child(node)

	if int(entry["count"]) > 1:
		var label := Label.new()
		label.text = "×%d" % int(entry["count"])
		label.add_theme_font_size_override("font_size", 7)
		label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.85))
		label.position = pos + Vector2(2, 4)
		parent.add_child(label)


func _spawn_vessel(parent: Node2D, pos: Vector2) -> void:
	var node := PropNode.new()
	node.setup({"shape": "vessel", "color": Color(0.45, 0.9, 0.95), "z": 1})
	node.position = pos
	parent.add_child(node)

	var light := PointLight2D.new()
	light.texture = _make_radial_texture(Color(0.5, 0.95, 1.0, 1.0))
	light.texture_scale = 1.2
	light.energy = 1.1
	light.position = pos
	parent.add_child(light)


func _place_room_light(parent: Node2D, inst: RoomInstance, offset: Vector2i) -> void:
	var tint := Color(1.0, 0.74, 0.42)
	if inst.biome != null:
		tint = inst.biome.light_color
	var center := RoomGenerator.tile_to_world(inst.shape.center_tile() + offset)
	_add_light(parent, center, tint, 1.25, 0.8)


func _add_light(parent: Node2D, pos: Vector2, tint: Color, scale: float, energy: float) -> void:
	var light := PointLight2D.new()
	light.texture = _make_radial_texture(tint)
	light.texture_scale = scale
	light.energy = energy
	light.color = tint
	light.position = pos
	parent.add_child(light)


func _make_radial_texture(tint: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, tint)
	g.set_color(1, Color(tint.r, tint.g, tint.b, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


func _spawn_debug_dummies() -> void:
	for child in _entities.get_children():
		if child is DummyTarget:
			child.free()

	var idx: int = _layer.cells_by_pos.get(_layer.spawn_cell, -1)
	if idx < 0:
		return
	var entry: Dictionary = _layer.rooms[idx]
	var inst: RoomInstance = entry["instance"]
	var offset: Vector2i = entry["offset"]
	var center := inst.shape.center_tile()
	var candidates: Array = []
	for cell in inst.shape.floor.keys():
		var d: float = Vector2(cell - center).length()
		if d >= 3.0 and d <= 7.0:
			candidates.append(cell)
	candidates.sort_custom(func(a, b): return a.x < b.x)

	var step := maxi(1, candidates.size() / 3)
	var i := 0
	var taken := 0
	while i < candidates.size() and taken < 3:
		var dummy := DummyTarget.new()
		dummy.position = RoomGenerator.tile_to_world(candidates[i] + offset)
		_entities.add_child(dummy)
		taken += 1
		i += step


# ---------------------------------------------------------------- 固定件

func _setup_darkness() -> void:
	var darkness := CanvasModulate.new()
	darkness.name = "Darkness"
	darkness.color = Color(0.38, 0.38, 0.48)
	add_child(darkness)


func _spawn_player() -> void:
	_player = Player2D.new()
	_player.name = "Player"
	_player.position = Vector2.ZERO
	_entities.add_child(_player)

	# 玩家随身微光：走廊里远离灯时也不至于全黑
	var light := PointLight2D.new()
	light.name = "PlayerLight"
	light.texture = _make_radial_texture(Color(1.0, 0.9, 0.72))
	light.texture_scale = 0.9
	light.energy = 0.8
	_player.add_child(light)


func _setup_camera() -> void:
	_camera = Camera2D.new()
	_camera.name = "DungeonCamera"
	_camera.enabled = true
	add_child(_camera)


func _grant_starting_items() -> void:
	Inventory.clear()
	Inventory.add(&"material_tier1", 5)
	Inventory.add(&"core_lamp", 1)
	Inventory.add_item(&"potion_health", 3)
	Inventory.add_item(&"potion_san", 1)
	Inventory.add_item(&"scroll_fireball", 2)


func _setup_ui() -> void:
	_hud = HUD2D.new()
	_hud.name = "HUD"
	add_child(_hud)
	_hud.bind_player(_player)

	_minimap = Minimap.new()
	_minimap.name = "Minimap"
	_minimap.position = Vector2(370, 44)
	_minimap.size = Vector2(106, 102)
	_hud.add_child(_minimap)

	_backpack = BackpackPanel.new()
	_backpack.name = "Backpack"
	add_child(_backpack)
	_backpack.bind_player(_player)

	# 门切换时的暗场过场（独立 CanvasLayer，盖在 UI 之上）
	var overlay := CanvasLayer.new()
	overlay.name = "TransitionLayer"
	overlay.layer = 20
	add_child(overlay)
	_fade = ColorRect.new()
	_fade.name = "RoomFade"
	_fade.position = Vector2.ZERO
	_fade.size = Vector2(VIEW_W, VIEW_H)
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(_fade)
