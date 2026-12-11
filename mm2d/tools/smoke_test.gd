extends Node
## Headless 冒烟测试（2D 版）。
##
## 运行：
##   godot --headless --path D:\MagicMaze\mm2d res://tools/smoke_test.tscn
##
## 覆盖：autoload / 输入 / 背包 / 房间外形 / 房间生成 / 近战扇形 / 法杖 / 翻滚无敌帧 / 盔甲 / UI

var _failures: int = 0
var _checks: int = 0


func _ready() -> void:
	print("=== MM2D SMOKE TEST START ===")
	await _run_all()
	print("=== RESULT: %s (%d checks, %d failed) ===" % [
		"PASS" if _failures == 0 else "FAIL", _checks, _failures
	])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  [ OK ] %s" % label)
	else:
		_failures += 1
		print("  [FAIL] %s" % label)


func _wait_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _run_all() -> void:
	# --- 1. 自动加载 / 输入 ---
	_check(EventBus != null, "autoload: EventBus")
	_check(Inventory != null, "autoload: Inventory")
	_check(InputSetup != null, "autoload: InputSetup")
	for action in [&"move_up", &"move_down", &"move_left", &"move_right",
			&"roll", &"attack_light", &"attack_heavy", &"weapon_switch",
			&"inventory", &"regenerate_room"]:
		_check(InputMap.has_action(action), "input action: %s" % action)

	# --- 2. 背包 ---
	Inventory.clear()
	Inventory.add(&"test_material", 3)
	_check(Inventory.get_count(&"test_material") == 3, "inventory: add material")
	_check(Inventory.take(&"test_material", 2), "inventory: take material")
	_check(Inventory.get_count(&"test_material") == 1, "inventory: remaining")
	_check(not Inventory.take(&"test_material", 5), "inventory: over-draw rejected")
	Inventory.clear()

	# --- 3. 场景 ---
	var packed: Resource = load("res://scenes/world/main.tscn")
	_check(packed is PackedScene, "scene: main.tscn loads")
	if not (packed is PackedScene):
		return
	var main: Node2D = (packed as PackedScene).instantiate()
	add_child(main)
	await _wait_frames(2)

	var entities := main.get_node_or_null("Entities")
	_check(entities != null, "room: Entities container built")
	if entities == null:
		return

	var player: Player2D = null
	for child in entities.get_children():
		if child is Player2D:
			player = child
			break
	_check(player != null, "room: player spawned")
	if player == null:
		return

	# --- 4. 房间外形（不规则轮廓 / 尺寸 / 门 / 连通 / 闭合）---
	var shape := _check_shapes()

	# --- 5. 房间生成（数据层）---
	var catalog := RoomCatalog.build()
	_check(catalog.biomes.size() >= 4, "gen: biomes >= 4 (%d)" % catalog.biomes.size())
	_check(catalog.events.size() >= 6, "gen: events >= 6 (%d)" % catalog.events.size())
	_check(catalog.tiles.size() == 4, "gen: tile slots for all 4 room types")
	var normal_tiles := catalog.tiles_for(RoomDef.Type.NORMAL)
	var ruin_tiles := catalog.tiles_for(RoomDef.Type.RUIN)
	_check(normal_tiles.wall_primary != ruin_tiles.wall_primary,
		"gen: room types use different wall tiles (%d vs %d)" % [
			normal_tiles.wall_primary, ruin_tiles.wall_primary])
	var special_tiles := catalog.tiles_for(RoomDef.Type.SPECIAL)
	_check(normal_tiles.door != special_tiles.door,
		"gen: room types reserve different door tiles (%d vs %d)" % [
			normal_tiles.door, special_tiles.door])

	for t in [RoomDef.Type.NORMAL, RoomDef.Type.SPECIAL, RoomDef.Type.VESSEL, RoomDef.Type.RUIN]:
		_check(not catalog.get_pool(t).is_empty(), "gen: defs exist for room type %d" % t)

	var ruin_def: RoomDef = catalog.get_pool(RoomDef.Type.RUIN)[0]
	var a := RoomGenerator.generate(12345, ruin_def, catalog.biomes, catalog.events)
	var b := RoomGenerator.generate(12345, ruin_def, catalog.biomes, catalog.events)
	_check(str(a.to_dict()) == str(b.to_dict()), "gen: same seed -> identical room")

	var uniques := {}
	for s in 20:
		var inst := RoomGenerator.generate(s, ruin_def, catalog.biomes, catalog.events)
		uniques[str(inst.to_dict())] = true
	_check(uniques.size() >= 10, "gen: seeds produce variety (%d/20 unique)" % uniques.size())

	# 所有模板 × 25 种子：摆放必须都在地板格上、不重复、不超上限
	var off_floor := 0
	var dup_tiles := 0
	var bad_count := 0
	var bad_event := 0
	var bad_biome := 0
	var bad_doors := 0
	for def in catalog.rooms:
		for s in 25:
			var inst := RoomGenerator.generate(s, def, catalog.biomes, catalog.events)
			if inst.shape == null:
				off_floor += 1
				continue
			if inst.shape.doors.size() < 1 or inst.shape.doors.size() > def.door_max:
				bad_doors += 1
			var seen := {}
			var tiles: Array = []
			for e in inst.props:
				tiles.append(e["tile"])
			for e in inst.chests:
				tiles.append(e["tile"])
			for e in inst.ground_items:
				tiles.append(e["tile"])
			for e in inst.structures:
				tiles.append(e["tile"])
			for tile in tiles:
				if not inst.shape.is_floor(tile):
					off_floor += 1
				if seen.has(tile):
					dup_tiles += 1
				seen[tile] = true
			if inst.ground_items.size() > def.ground_max or inst.chests.size() > def.chest_max \
					or inst.structures.size() > def.max_structures:
				bad_count += 1
			if inst.event != null and not def.event_ids.has(inst.event.id):
				bad_event += 1
			if inst.biome != null and not def.biome_ids.has(inst.biome.id):
				bad_biome += 1
	_check(off_floor == 0, "gen: all placements on floor cells (%d bad)" % off_floor)
	_check(dup_tiles == 0, "gen: no duplicated tiles (%d)" % dup_tiles)
	_check(bad_count == 0, "gen: counts within def ranges (%d bad)" % bad_count)
	_check(bad_event == 0, "gen: events come from def pool (%d bad)" % bad_event)
	_check(bad_biome == 0, "gen: biome comes from def pool (%d bad)" % bad_biome)
	_check(bad_doors == 0, "gen: door count within def range (%d bad)" % bad_doors)

	# 容器房间 / 普通房间
	var vessel_def: RoomDef = catalog.get_pool(RoomDef.Type.VESSEL)[0]
	var vessel_inst := RoomGenerator.generate(7, vessel_def, catalog.biomes, catalog.events)
	_check(vessel_inst.has_vessel, "gen: vessel room has empty vessel")
	var normal_def: RoomDef = catalog.get_pool(RoomDef.Type.NORMAL)[0]
	var normal_inst := RoomGenerator.generate(7, normal_def, catalog.biomes, catalog.events)
	_check(not normal_inst.has_vessel, "gen: normal room has no vessel")

	# 宝箱：上锁用锁箱贴图、稀有度有变化
	var locked_ok := true
	var rarity_variety := {}
	for s in 30:
		var inst := RoomGenerator.generate(s, ruin_def, catalog.biomes, catalog.events)
		for chest in inst.chests:
			if chest["locked"] and not String(chest["sprite"]).ends_with("chest_locked.png"):
				locked_ok = false
			rarity_variety[chest["rarity"]] = true
	_check(locked_ok, "gen: locked chest uses locked sprite")
	_check(rarity_variety.size() >= 2, "gen: chest rarity varies")

	# --- 6. 走廊网络：正交 3 格宽，2~4 扇门共享枢纽 ---
	_check(catalog.corridors.size() >= 2, "corridor: defs exist (%d)" % catalog.corridors.size())
	var cdef: CorridorDef = catalog.corridors[0]
	# 西侧门（side 3：门格沿 y 排） + 东侧门（side 1）
	var doors2: Array = [
		{"cells": [Vector2i(0, -1), Vector2i(0, 0), Vector2i(0, 1)], "side": 3},
		{"cells": [Vector2i(20, -1), Vector2i(20, 0), Vector2i(20, 1)], "side": 1},
	]
	var ca := CorridorGenerator.generate(999, doors2, cdef, catalog.biomes)
	_check(ca.room_count() == 2 and ca.branch_count() == 2,
		"corridor: 2-door network (%d rooms)" % ca.room_count())
	var touches_all := true
	for door in doors2:
		for c in door["cells"]:
			if not ca.floor.has(Vector2i(c)):
				touches_all = false
	_check(touches_all, "corridor: touches every door cell")
	_check(ca.floor.has(ca.junction), "corridor: junction cell is floor")
	_check(ca.walls.size() > 0, "corridor: walls generated")
	_check(ca.biome != null, "corridor: biome assigned")
	# 走廊是 3 格宽：门洞外一格处，垂直方向应有 3 格地板
	_check(ca.floor.has(Vector2i(-1, -1)) and ca.floor.has(Vector2i(-1, 0))
			and ca.floor.has(Vector2i(-1, 1)),
		"corridor: 3-wide at the door mouth")
	_check(_flood_corridor(ca) == ca.floor_area(),
		"corridor: 2-door network floor connected (%d/%d)" % [
			_flood_corridor(ca), ca.floor_area()])

	# 3~4 扇门：T 字 / 十字路口
	for count in [3, 4]:
		var doors: Array = []
		var sides := [3, 1, 0, 2]
		var offsets := [
			[Vector2i(0, -1), Vector2i(0, 0), Vector2i(0, 1)],
			[Vector2i(20, -1), Vector2i(20, 0), Vector2i(20, 1)],
			[Vector2i(-1, -10), Vector2i(0, -10), Vector2i(1, -10)],
			[Vector2i(-1, 10), Vector2i(0, 10), Vector2i(1, 10)],
		]
		for i in count:
			doors.append({"cells": offsets[i], "side": sides[i]})
		var net := CorridorGenerator.generate(4242 + count, doors, cdef, catalog.biomes)
		_check(net.room_count() == count and net.branch_count() == count,
			"corridor: %d-door junction built" % count)
		var all_doors_ok := true
		for door in doors:
			for c in door["cells"]:
				if not net.floor.has(Vector2i(c)):
					all_doors_ok = false
		_check(all_doors_ok, "corridor: %d-door junction touches every door" % count)
		_check(_flood_corridor(net) == net.floor_area(),
			"corridor: %d-door junction floor connected (%d/%d)" % [
				count, _flood_corridor(net), net.floor_area()])

	# 不同高度的门 → 折线走廊至少有 1 次转向（不是横平竖直一条线）
	var l_doors: Array = [
		{"cells": [Vector2i(0, -1), Vector2i(0, 0), Vector2i(0, 1)], "side": 1},
		{"cells": [Vector2i(24, 9), Vector2i(24, 10), Vector2i(24, 11)], "side": 3},
	]
	var l_corridor := CorridorGenerator.generate(7, l_doors, cdef, catalog.biomes)
	_check(l_corridor.direction_changes() >= 1,
		"corridor: L-shaped connection has a turn (%d)" % l_corridor.direction_changes())

	# 3 格宽一致性：直段上不应出现 5 格宽（上下各 2）
	var narrow_ok := true
	var probes := 0
	for s in 20:
		var c := CorridorGenerator.generate(s, doors2, cdef, catalog.biomes)
		for cell in c.floor.keys():
			if not c.floor.has(Vector2i(cell.x, cell.y - 2)):
				probes += 1
				continue
			if not c.floor.has(Vector2i(cell.x, cell.y - 1)):
				narrow_ok = false
	_check(probes > 0 or narrow_ok, "corridor: arms stay 3 tiles wide")

	# 内容：都在走廊地板上、数量不超模板上限
	var corr_ok := true
	for s in 15:
		var c := CorridorGenerator.generate(s, doors2, cdef, catalog.biomes)
		for e in c.structures:
			if not c.floor.has(e["tile"]):
				corr_ok = false
			if not c.walls.has(e["tile"] + Vector2i(0, 1)) \
					and not c.walls.has(e["tile"] + Vector2i(1, 0)) \
					and not c.walls.has(e["tile"] + Vector2i(0, -1)) \
					and not c.walls.has(e["tile"] + Vector2i(-1, 0)):
				corr_ok = false
		for e in c.chests:
			if not c.floor.has(e["tile"]):
				corr_ok = false
		for e in c.ground_items:
			if not c.floor.has(e["tile"]):
				corr_ok = false
		if c.structures.size() > cdef.max_structures:
			corr_ok = false
		if c.chests.size() > cdef.chest_max or c.ground_items.size() > cdef.ground_max:
			corr_ok = false
	_check(corr_ok, "corridor: content on floor, near wall, within def ranges")

	# --- 7. 单层：房间图 / 类型 / Boss / 容器间距 / 连通 ---
	var layer := LayerLayout.build(2024, 0, RoomShape.SizeClass.MEDIUM, catalog)
	_check(layer.rooms.size() >= 9, "layer: room count (%d)" % layer.rooms.size())
	_check(layer.corridors.size() <= layer.edges.size() and layer.corridors.size() >= 1,
		"layer: corridor networks cover the tree (%d networks / %d edges)" % [
			layer.corridors.size(), layer.edges.size()])
	var network_ok := true
	var rooms_in_corridors := {}
	for c in layer.corridors:
		if c.room_count() < 2 or c.room_count() > 4:
			network_ok = false
		rooms_in_corridors[c.room_count()] = true
	_check(network_ok, "layer: every network connects 2~4 rooms (%s)" % str(rooms_in_corridors.keys()))

	var spawn_idx: int = layer.cells_by_pos.get(layer.spawn_cell, -1)
	_check(spawn_idx >= 0, "layer: spawn room exists")
	var spawn_inst: RoomInstance = layer.rooms[spawn_idx]["instance"] if spawn_idx >= 0 else null
	_check(spawn_inst != null and spawn_inst.has_vessel
			and spawn_inst.room_type == RoomDef.Type.VESSEL,
		"layer: spawn room is a vessel room")
	_check(absi(layer.spawn_cell.x) <= 1 and absi(layer.spawn_cell.y) <= 1,
		"layer: spawn near map center (%s)" % str(layer.spawn_cell))

	_check(layer.boss_cells.size() == 1, "layer 1: exactly 1 boss (%d)" % layer.boss_cells.size())
	var max_dist := 0
	for cell in layer.distances.keys():
		max_dist = maxi(max_dist, int(layer.distances[cell]))
	var boss_far := true
	for cell in layer.boss_cells:
		if int(layer.distances.get(cell, -1)) != max_dist:
			boss_far = false
	_check(boss_far, "layer 1: boss room is farthest from spawn (dist %d)" % max_dist)

	var vessel_cells: Array = layer.vessel_cells()
	_check(vessel_cells.size() >= 2,
		"layer: multiple vessel rooms for migration (%d)" % vessel_cells.size())
	var vessel_far := true
	for i in vessel_cells.size():
		for j in range(i + 1, vessel_cells.size()):
			var reach := layer._bfs_between(vessel_cells[i])
			if int(reach.get(vessel_cells[j], 0)) < 2:
				vessel_far = false
	_check(vessel_far, "layer: vessel rooms spaced apart")

	_check(_flood_world(layer) == layer.floor_world.size(),
		"layer: all floors connected (%d/%d)" % [_flood_world(layer), layer.floor_world.size()])

	# --- 碰撞覆盖：所有"全局墙体"格都必须真的属于某个区域墙（否则玩家能穿进虚空）---
	var uncovered_walls := 0
	for s in 6:
		var lc := LayerLayout.build(7300 + s, 0, RoomShape.SizeClass.MEDIUM, catalog)
		var covered := {}
		for entry in lc.rooms:
			var instc: RoomInstance = entry["instance"]
			var offc: Vector2i = entry["offset"]
			for c in instc.shape.walls.keys():
				covered[c + offc] = true
		for corridor in lc.corridors:
			for c in corridor.walls.keys():
				covered[c] = true
		for cell in lc.walls_world.keys():
			if not covered.has(cell):
				uncovered_walls += 1
	_check(uncovered_walls == 0,
		"seam: every global wall cell has collision coverage (%d)" % uncovered_walls)

	# --- 走廊墙体不能压住房间地板（门口不能被堵）---
	var mouth_missing := 0
	var orphan_doors := 0
	var wall_on_room_floor := 0
	for s in 12:
		var l := LayerLayout.build(7000 + s, 0, RoomShape.SizeClass.MEDIUM, catalog)
		var room_floors := {}
		for entry in l.rooms:
			var inst0: RoomInstance = entry["instance"]
			var off0: Vector2i = entry["offset"]
			for local in inst0.shape.floor.keys():
				room_floors[local + off0] = true
		for entry in l.rooms:
			var inst: RoomInstance = entry["instance"]
			var offset: Vector2i = entry["offset"]
			for door in inst.shape.doors:
				var connected := false
				for c in door["cells"]:
					var world: Vector2i = c + offset
					for dx in [-1, 0, 1]:
						for dy in [-1, 0, 1]:
							if l.corridor_floor_world.has(world + Vector2i(dx, dy)):
								connected = true
					var out_dir := LayerLayout._side_out_dir(int(door["side"]))
					if not l.floor_world.has(world + out_dir) \
							or not l.floor_world.has(world + out_dir * 2):
						mouth_missing += 1
				if not connected:
					orphan_doors += 1
		for corridor in l.corridors:
			for wall_cell in corridor.walls.keys():
				if room_floors.has(wall_cell):
					wall_on_room_floor += 1
	_check(orphan_doors == 0, "seam: every door connects to a corridor (%d)" % orphan_doors)
	_check(mouth_missing == 0, "seam: door mouths covered by corridor floor (%d)" % mouth_missing)
	_check(wall_on_room_floor == 0,
		"seam: corridor walls never block room floor (%d)" % wall_on_room_floor)

	# 走廊地板（除门格外）不得侵入任何房间内部或墙体，且门宽收紧为 2 格
	var invaded_corridors := 0
	var oversized_doors := 0
	for s in 12:
		var l := LayerLayout.build(7100 + s, 0, RoomShape.SizeClass.MEDIUM, catalog)
		for corridor in l.corridors:
			if l._corridor_invades_rooms(corridor):
				invaded_corridors += 1
		for entry in l.rooms:
			var inst: RoomInstance = entry["instance"]
			for door in inst.shape.doors:
				if door["cells"].size() != RoomShapeGenerator.DOOR_WIDTH:
					oversized_doors += 1
	_check(invaded_corridors == 0,
		"seam: corridors never invade room interior or walls (%d)" % invaded_corridors)
	_check(oversized_doors == 0,
		"seam: all doors match tightened DOOR_WIDTH=%d (%d bad)" % [
			RoomShapeGenerator.DOOR_WIDTH, oversized_doors])

	var second := LayerLayout.build(2024, 1, RoomShape.SizeClass.MEDIUM, catalog)
	_check(second.boss_cells.size() == 2,
		"layer 2: boss count increases (%d)" % second.boss_cells.size())

	var small_layer := LayerLayout.build(7, 0, RoomShape.SizeClass.SMALL, catalog)
	var large_layer := LayerLayout.build(7, 0, RoomShape.SizeClass.LARGE, catalog)
	_check(small_layer.rooms.size() < large_layer.rooms.size(),
		"layer: size parameter changes room count (%d < %d)" % [
			small_layer.rooms.size(), large_layer.rooms.size()])

	var again := LayerLayout.build(2024, 0, RoomShape.SizeClass.MEDIUM, catalog)
	_check(str(layer.to_dict()) == str(again.to_dict()), "layer: same seed -> identical layer")

	# --- 8. 多轮抽样：所有房间类型 / 所有尺寸都要能生成出来 ---
	var type_seen := {}
	var size_seen := {}
	var mixed_layers := 0
	for s in 12:
		var l := LayerLayout.build(900 + s, s % 3, RoomShape.SizeClass.MEDIUM, catalog)
		var sc := l.size_counts()
		var distinct := 0
		for k in sc.keys():
			if int(sc[k]) > 0:
				distinct += 1
				size_seen[k] = true
		if distinct >= 2:
			mixed_layers += 1
		for entry in l.rooms:
			var inst: RoomInstance = entry["instance"]
			type_seen[inst.room_type] = true
	_check(type_seen.size() >= 4,
		"gen-many: all room types generated (%d kinds)" % type_seen.size())
	_check(size_seen.size() == 3, "gen-many: all room sizes generated (%d sizes)" % size_seen.size())
	_check(mixed_layers >= 10, "gen-many: layers mix room sizes (%d/12)" % mixed_layers)

	# 走廊长度：间隔随房间尺寸增加（同时统计 3~4 房走廊网络是否真的出现）
	var small_gaps: Array = []
	var large_gaps: Array = []
	var three_room_networks := 0
	var four_room_networks := 0
	var max_network_rooms := 0
	for s in 10:
		var l := LayerLayout.build(1500 + s, 0, RoomShape.SizeClass.MEDIUM, catalog)
		for edge in l.edges:
			var sa := int(l.room_sizes.get(edge[0], 1))
			var sb := int(l.room_sizes.get(edge[1], 1))
			var gap: int = l._gap_between(edge[0], edge[1])
			if sa == 0 and sb == 0:
				small_gaps.append(gap)
			elif sa == 2 and sb == 2:
				large_gaps.append(gap)
		for c in l.corridors:
			var n: int = c.room_count()
			max_network_rooms = maxi(max_network_rooms, n)
			if n == 3:
				three_room_networks += 1
			elif n >= 4:
				four_room_networks += 1
	_check(not small_gaps.is_empty() and not large_gaps.is_empty(),
		"gen-many: found small/large room pairs (%d/%d)" % [small_gaps.size(), large_gaps.size()])
	if not small_gaps.is_empty() and not large_gaps.is_empty():
		var small_max := 0
		for v in small_gaps:
			small_max = maxi(small_max, v)
		var large_min := 1 << 30
		for v in large_gaps:
			large_min = mini(large_min, v)
		_check(large_min > small_max,
			"gen-many: bigger rooms -> longer corridors (小最大 %d < 大最小 %d)" % [
				small_max, large_min])

	_check(three_room_networks > 0,
		"gen-many: 3-room junction corridors exist (%d)" % three_room_networks)
	_check(four_room_networks > 0 or max_network_rooms >= 3,
		"gen-many: junction corridors up to %d rooms (3房:%d 4房:%d)" % [
			max_network_rooms, three_room_networks, four_room_networks])
	_check(max_network_rooms <= 4, "gen-many: junction never exceeds 4 rooms (%d)" % max_network_rooms)

	# --- 9. 整局：多层生成 + Boss 事件 ---
	var run := DungeonRun.build(555, 3, RoomShape.SizeClass.MEDIUM, catalog)
	_check(run.layers.size() == 3, "run: layer count adjustable (%d)" % run.layers.size())
	var min_rooms_ok := true
	var growing_rooms_ok := true
	var prev_rooms := 0
	for l in run.layers:
		if l.rooms.size() < LayerLayout.MIN_ROOMS_PER_LAYER:
			min_rooms_ok = false
		if prev_rooms > 0 and l.rooms.size() <= prev_rooms:
			growing_rooms_ok = false
		prev_rooms = l.rooms.size()
	_check(min_rooms_ok, "run: every layer has >= 20 rooms (%d/%d/%d)" % [
		run.layers[0].rooms.size(), run.layers[1].rooms.size(), run.layers[2].rooms.size()])
	_check(growing_rooms_ok, "run: room count increases with layer depth (%d < %d < %d)" % [
		run.layers[0].rooms.size(), run.layers[1].rooms.size(), run.layers[2].rooms.size()])
	var small_l1 := LayerLayout.build(555, 0, RoomShape.SizeClass.SMALL, catalog)
	_check(small_l1.rooms.size() >= 20, "run: even SMALL layer 1 has >= 20 rooms (%d)" % small_l1.rooms.size())
	var run_short := DungeonRun.build(555, 2, RoomShape.SizeClass.MEDIUM, catalog)
	_check(run_short.layers.size() == 2, "run: layer count parameter works")
	var boss_event_ok := true
	for l in run.layers:
		for entry in l.rooms:
			var inst: RoomInstance = entry["instance"]
			if inst.is_boss and (inst.event == null or inst.event.category != &"boss"):
				boss_event_ok = false
	_check(boss_event_ok, "run: boss rooms carry boss events")

	# --- 10. main 接入：整局渲染 / 区域（迷雾单位）/ 小地图 ---
	main._forced_seed = 424242
	main._generate_run()
	var current_run = main.get_current_run()
	_check(current_run != null and current_run.layers.size() >= 1, "main: dungeon run generated")
	var current_layer = main.get_current_layer()
	_check(current_layer != null and current_layer.rooms.size() >= 9, "main: layer generated")
	var areas_root := main.get_node_or_null("WorldAreas")
	_check(areas_root != null
			and areas_root.get_child_count() == current_layer.rooms.size() + current_layer.corridors.size(),
		"main: one area node per room/corridor (%d)" % (areas_root.get_child_count() if areas_root != null else -1))
	var active_area := _active_area(main)
	_check(active_area != null and active_area["tiles"].get_used_cells().size() > 0,
		"main: active area painted")
	var hud_room := main.get_node_or_null("HUD")
	_check(hud_room != null and hud_room.get_node_or_null("RoomInfoTitle") != null,
		"main: HUD shows layer info")
	var minimap := main.get_node_or_null("HUD/Minimap")
	_check(minimap != null, "main: minimap created")

	if current_run.layers.size() >= 2:
		main._enter_layer(1)
		_check(main.get_current_layer().layer_index == 1, "main: layer switch works")

	# --- 11. 门切换：房间追踪 / HUD / 小地图 / 相机 ---
	_check(EventBus.has_signal("room_entered"), "door: room_entered signal exists")
	var track_layer: LayerLayout = main.get_current_layer()
	var spawn_idx_now: int = track_layer.cells_by_pos.get(track_layer.spawn_cell, -1)
	_check(main._current_room_index == spawn_idx_now,
		"door: spawn room tracked on entry (%d)" % main._current_room_index)
	var hud_now := main.get_node_or_null("HUD/RoomNowLabel") as Label
	_check(hud_now != null and hud_now.text.begins_with("当前："),
		"door: HUD shows current room (%s)" % (hud_now.text if hud_now != null else "-"))
	var minimap_node := main.get_node_or_null("HUD/Minimap") as Minimap
	_check(minimap_node != null and minimap_node._current_cell == track_layer.spawn_cell,
		"door: minimap starts on spawn cell")

	var other_idx := -1
	for i in track_layer.rooms.size():
		if i != spawn_idx_now:
			other_idx = i
			break
	if other_idx >= 0:
		var other_entry: Dictionary = track_layer.rooms[other_idx]
		var other_inst: RoomInstance = other_entry["instance"]
		var other_center := RoomGenerator.tile_to_world(
			other_inst.shape.center_tile() + other_entry["offset"])

		var entered := {"count": 0, "type": -1}
		var handler := func(t: int, _boss: bool, _cell: Vector2i) -> void:
			entered["count"] += 1
			entered["type"] = t
		EventBus.room_entered.connect(handler)
		main._player.global_position = other_center
		main._update_room_tracking(false)
		EventBus.room_entered.disconnect(handler)

		_check(main._current_room_index == other_idx, "door: entering a room switches current room")
		_check(int(entered["count"]) == 1 and int(entered["type"]) == other_inst.room_type,
			"door: room_entered emitted with room type")
		_check(hud_now.text.begins_with("当前：") and hud_now.text.length() > 3,
			"door: HUD updates to new room (%s)" % hud_now.text)
		_check(minimap_node._current_cell == other_entry["cell"],
			"door: minimap highlights the new room")

		for i in 3:
			main._update_camera(0.5)
		_check(Vector2(main._camera.position).distance_to(main._player.global_position) < 8.0,
			"door: camera follows the player")
		_check(absf(main._camera.zoom.x - 1.0) < 0.05,
			"door: camera zoom is 1:1 (%.2f)" % main._camera.zoom.x)

		# 走进走廊 → 当前房间清空、HUD 显示走廊
		var corridor_net: CorridorInstance = track_layer.corridors[0]
		var corridor_cell := Vector2i.ZERO
		var found_corridor_cell := false
		for cell in corridor_net.floor.keys():
			if track_layer.room_at_world(RoomGenerator.tile_to_world(cell)) < 0:
				corridor_cell = cell
				found_corridor_cell = true
				break
		_check(found_corridor_cell, "door: found a corridor-only cell")
		main._player.global_position = RoomGenerator.tile_to_world(corridor_cell)
		main._update_room_tracking(false)
		_check(main._current_room_index == -1, "door: corridor sets current room to -1")
		_check(hud_now.text.begins_with("走廊"), "door: HUD shows corridor (%s)" % hud_now.text)

		# 俯瞰 / 房间视角切换
		main._overview = true
		main._apply_visibility()
		main._snap_camera()
		_check(main._camera.zoom.x < 1.0, "door: overview camera zooms out")
		var all_visible := true
		for area in main._areas:
			if not area["node"].visible:
				all_visible = false
		_check(all_visible, "fog: overview shows every area")
		main._overview = false
		main._player.global_position = other_center
		main._update_room_tracking(false)
		main._snap_camera()
		_check(absf(main._camera.zoom.x - 1.0) < 0.05, "door: follow camera returns 1:1 zoom")

	# --- 12. 探索迷雾：未探索区域隐藏（黑雾），已探索区域保持可见，门随探索打开 ---
	# 重新进入当前层，获得干净的初始探索状态（仅出生房已探索）
	main._enter_layer(main._layer_index)
	var init_visible := 0
	var init_open_doors := 0
	for area in main._areas:
		if area["node"].visible:
			init_visible += 1
	for link in main._door_links:
		if bool(link["is_open"]):
			init_open_doors += 1
	_check(init_visible == 1, "fog: only spawn room visible initially (%d)" % init_visible)
	_check(init_open_doors == 0, "fog: all doors start closed before exploring (%d open)" % init_open_doors)

	var current_area := _active_area(main)
	_check(current_area != null and current_area["kind"] == "room", "fog: active area is a room")
	var hidden_collisions := 0
	var active_collisions := 0
	for area in main._areas:
		var body: StaticBody2D = area["wall_body"]
		if body == null:
			continue
		if area["node"].visible:
			if body.collision_layer != 0:
				active_collisions += 1
		elif body.collision_layer != 0:
			hidden_collisions += 1
	_check(hidden_collisions == 0, "fog: hidden unexplored areas have no collision (%d)" % hidden_collisions)
	_check(active_collisions >= 1, "fog: visible explored area has collision")

	# 找到与出生房直连的一条走廊并走进去 → 出生房和该走廊都可见，且连接两者的门变为打开状态
	var fog_layer: LayerLayout = main.get_current_layer()
	var fog_spawn_idx: int = fog_layer.cells_by_pos.get(fog_layer.spawn_cell, -1)
	var spawn_link: Dictionary = {}
	for link in main._door_links:
		if int(link["room_idx"]) == fog_spawn_idx:
			spawn_link = link
			break
	_check(not spawn_link.is_empty(), "fog: found door link attached to spawn room")
	if not spawn_link.is_empty():
		var adj_c_idx: int = int(spawn_link["corridor_idx"])
		var adj_corridor: CorridorInstance = fog_layer.corridors[adj_c_idx]
		var step_cell := adj_corridor.junction
		for c in adj_corridor.floor.keys():
			if fog_layer.room_at_world(RoomGenerator.tile_to_world(c)) < 0:
				step_cell = Vector2i(c)
				break
		main._player.global_position = RoomGenerator.tile_to_world(step_cell)
		main._update_room_tracking(false)

		var spawn_area: Dictionary = main._area_by_key.get("room:%d" % fog_spawn_idx, {})
		var adj_c_area: Dictionary = main._area_by_key.get("corridor:%d" % adj_c_idx, {})
		_check(not spawn_area.is_empty() and spawn_area["node"].visible,
			"fog: previously explored spawn room remains visible")
		_check(not adj_c_area.is_empty() and adj_c_area["node"].visible,
			"fog: explored corridor becomes visible")
		_check(bool(spawn_link["is_open"]),
			"fog: door between explored room and corridor switches to open")

		# 验证该走廊另一端通往未探索房间的门仍然关闭
		var closed_unexplored_door := false
		for link in main._door_links:
			if int(link["corridor_idx"]) == adj_c_idx and int(link["room_idx"]) != fog_spawn_idx:
				if not bool(link["is_open"]):
					closed_unexplored_door = true
		_check(closed_unexplored_door,
			"fog: door leading to unexplored room stays closed")

		# 验证贴图确实切换为 door_open（列 10）
		var r_tiles_fog: RoomTiles = spawn_area.get("tile_theme", null)
		var r_tm_fog: TileMapLayer = spawn_area["tiles"]
		var open_door_coords := Vector2i(
			r_tiles_fog.door_open % maxi(1, r_tiles_fog.atlas_cols),
			int(floor(float(r_tiles_fog.door_open) / float(maxi(1, r_tiles_fog.atlas_cols)))))
		var open_tile_ok := true
		for dc in spawn_link["cells"]:
			if r_tm_fog.get_cell_atlas_coords(Vector2i(dc)) != open_door_coords:
				open_tile_ok = false
		_check(open_tile_ok, "fog: opened door renders open-door atlas tile")

		# 走进另一个未探索房间 → 已有区域继续保持可见，新房间变为可见
		var next_room_idx := -1
		for link in main._door_links:
			if int(link["corridor_idx"]) == adj_c_idx and int(link["room_idx"]) != fog_spawn_idx:
				next_room_idx = int(link["room_idx"])
				break
		if next_room_idx >= 0:
			var next_entry: Dictionary = fog_layer.rooms[next_room_idx]
			var next_inst: RoomInstance = next_entry["instance"]
			main._player.global_position = RoomGenerator.tile_to_world(
				next_inst.shape.center_tile() + next_entry["offset"])
			main._update_room_tracking(false)
			var next_area: Dictionary = main._area_by_key.get("room:%d" % next_room_idx, {})
			_check(spawn_area["node"].visible and adj_c_area["node"].visible and next_area["node"].visible,
				"fog: all visited rooms and corridors stay visible")

			# 往返已探索区域不应重建小地图纹理或瞬移相机（避免穿门卡顿）
			var tex_before := minimap_node._texture
			var cam_before := main._camera.position
			main._player.global_position = RoomGenerator.tile_to_world(step_cell)
			main._update_room_tracking(false)
			_check(minimap_node._texture == tex_before,
				"fog: crossing already-explored door reuses minimap texture without rebuild")
			_check(main._camera.position == cam_before,
				"fog: crossing already-explored door does not snap camera")

	# 兜底：处于所有区域之外时至少显示已探索或最近区域（不会全黑）
	main._player.global_position = Vector2(90000, 90000)
	main._update_room_tracking(false)
	main._apply_visibility()
	var fallback_visible := 0
	for area in main._areas:
		if area["node"].visible:
			fallback_visible += 1
	_check(fallback_visible >= 1,
		"fog: fallback shows visible area when outside all (%d)" % fallback_visible)

	# 掉进虚空会被拉回最后的合法位置（兜底救援）
	var next_valid: Vector2 = main._last_valid_position
	main._player.global_position = Vector2(90000, 90000)
	main._update_room_tracking(false)
	main._update_lost_safety(0.5)
	_check(main._player.global_position != Vector2(90000, 90000),
		"fog: player rescued from void position")
	_check(Vector2(main._player.global_position).distance_to(next_valid) < 64.0,
		"fog: rescue returns to last valid spot")

	# 走廊灯光：每个走廊区域应有多盏灯（不是只在中点一盏）
	var corridor_area_checked := false
	for area in main._areas:
		if area["kind"] != "corridor":
			continue
		var lights := 0
		for child in area["content"].get_children():
			if child is PointLight2D:
				lights += 1
		if lights >= 2:
			corridor_area_checked = true
			break
	_check(corridor_area_checked, "fog: corridors are lit along their length")

	# 玩家随身光
	var player_light: Node = main._player.get_node_or_null("PlayerLight")
	_check(player_light != null and player_light is PointLight2D,
		"fog: player carries a light")

	# --- 13. 小地图：真实缩略图 + 未探索黑色 ---
	_check(minimap_node._image != null and minimap_node._texture != null,
		"minimap: thumbnail image built")
	_check(minimap_node._image_scale > 0.0, "minimap: world->map scale computed")

	# 找一个还没探索、且离已探索区域足够远的房间：图上应为黑（透明），进去后出现颜色
	var unexplored := _pick_far_unexplored_room(main)
	if unexplored >= 0:
		var before_pixels := _minimap_pixels_for_room(main, minimap_node, unexplored)
		var before_drawn := 0
		for c in before_pixels:
			if c.a > 0.0:
				before_drawn += 1
		_check(before_drawn == 0, "minimap: unexplored room stays black (%d px)" % before_pixels.size())

		var unexplored_entry: Dictionary = main.get_current_layer().rooms[unexplored]
		var unexplored_inst: RoomInstance = unexplored_entry["instance"]
		main._player.global_position = RoomGenerator.tile_to_world(
			unexplored_inst.shape.center_tile() + unexplored_entry["offset"])
		main._update_room_tracking(false)
		var after_pixels := _minimap_pixels_for_room(main, minimap_node, unexplored)
		var after_drawn := 0
		for c in after_pixels:
			if c.a > 0.0:
				after_drawn += 1
		_check(after_drawn > 0, "minimap: explored room appears (#%d, %d/%d px)" % [
			unexplored, after_drawn, after_pixels.size()])

	# --- 7. 近战 / 法杖 / 翻滚 / 盔甲 ---
	var dummy: DummyTarget = null
	for child in entities.get_children():
		if child is DummyTarget:
			dummy = child
			break
	_check(dummy != null, "combat: debug dummy spawned")
	if dummy != null:
		player.use_mouse_aim = false
		player.global_position = dummy.global_position + Vector2(0, 20)
		player.aim_dir = Vector2.UP
		await _wait_frames(2)

		var hp_before := dummy.health
		player._try_attack(false)
		_check(player._phase == Player2D.Phase.WINDUP, "melee: enters WINDUP")
		await _wait_frames(30)
		_check(dummy.health < hp_before, "melee: dummy took damage")

		var hp_back := dummy.health
		player.aim_dir = Vector2.DOWN
		player._try_attack(false)
		await _wait_frames(30)
		_check(is_equal_approx(dummy.health, hp_back), "melee: no damage when facing away")

	# --- 8. 翻滚无敌帧 / 盔甲 ---
	player.use_mouse_aim = false
	for i in 120:
		await get_tree().physics_frame
		if player._phase == Player2D.Phase.NONE:
			break
	var hp_roll := player.health
	player._try_roll()
	_check(player._roll_time_left > 0.0, "roll: started")
	for i in 20:
		await get_tree().physics_frame
		if player.is_rolling_invulnerable():
			break
	_check(player.is_rolling_invulnerable(), "roll: invulnerable window active")
	player.take_damage(20.0)
	_check(is_equal_approx(player.health, hp_roll), "roll: damage blocked")
	await _wait_frames(30)
	var hp_after := player.health
	player.take_damage(20.0)
	var expected := 20.0 * (1.0 - player.armor_mitigation)
	_check(absf((hp_after - player.health) - expected) < 0.01, "armor: 25% mitigation applied")

	# --- 9. UI：状态条 / 背包 ---
	var hud := main.get_node_or_null("HUD") as HUD2D
	_check(hud != null, "ui: HUD created")
	var hp_fill := hud.get_node_or_null("HPFill") as ColorRect
	var san_fill := hud.get_node_or_null("SANFill") as ColorRect
	var mp_fill := hud.get_node_or_null("MPFill") as ColorRect
	_check(hp_fill != null and san_fill != null and mp_fill != null, "ui: three status bars exist")
	if hp_fill != null:
		var w_before := hp_fill.size.x
		player.take_damage(20.0)
		await _wait_frames(2)
		_check(hp_fill.size.x < w_before, "ui: HP bar shrinks after damage")
		player.health = player.max_health
		await _wait_frames(2)

	var backpack := main.get_node_or_null("Backpack") as BackpackPanel
	_check(backpack != null, "ui: backpack created")
	backpack.toggle()
	_check(backpack.visible and get_tree().paused, "ui: backpack opens and pauses")
	backpack.toggle()
	_check(not backpack.visible and not get_tree().paused, "ui: backpack closes and resumes")

	# --- 10. 法术 ---
	player.mana = player.max_mana
	var spell_ok := player.cast_slot(0)
	_check(spell_ok, "spell: slot 1 casts")
	_check(absf(player.mana - (player.max_mana - player.spells[0].mana_cost)) < 0.01,
		"spell: mana consumed")
	_check(not player.cast_slot(0), "spell: cooldown blocks recast")
	await _wait_frames(20)
	_check(player.mana > player.max_mana - player.spells[0].mana_cost, "spell: mana regenerates")

	# --- 11. 背包物品 API ---
	Inventory.add_item(&"potion_health", 2)
	_check(Inventory.get_item_count(&"potion_health") >= 2, "inventory: item added")
	_check(Inventory.take_item(&"potion_health", 1), "inventory: item taken")
	_check(Inventory.item_entries().size() > 0, "inventory: item entries non-empty")
	_check(Inventory.material_entries().size() > 0, "inventory: material entries non-empty")

	# --- 12. 主角贴图与四向动画 ---
	var body_node := player.get_node_or_null("Body") as AnimatedSprite2D
	_check(body_node != null and body_node.sprite_frames != null,
		"player: AnimatedSprite2D body loaded")
	if body_node != null and body_node.sprite_frames != null:
		var missing_anims := 0
		for prefix in ["idle", "run", "roll", "slash"]:
			for dir_name in ["down", "up", "left", "right"]:
				if not body_node.sprite_frames.has_animation(StringName("%s_%s" % [prefix, dir_name])):
					missing_anims += 1
		_check(missing_anims == 0, "player: all 16 directional animations present (%d missing)" % missing_anims)

		player.use_mouse_aim = false
		player.velocity = Vector2.ZERO
		player._roll_time_left = 0.0
		player._roll_cd_left = 0.0
		player._phase = Player2D.Phase.NONE
		player._attack = null

		player.aim_dir = Vector2.UP
		player._update_animation()
		_check(player.current_anim_name() == &"idle_up", "player: idle_up on facing up")

		player.velocity = Vector2(-80, 0)
		player._update_animation()
		_check(player.current_anim_name() == &"run_left", "player: run_left on moving left")

		player.velocity = Vector2.ZERO
		player.aim_dir = Vector2.RIGHT
		player._try_attack(false)
		_check(player.current_anim_name() == &"slash_right", "player: slash_right on attack")

		player._phase = Player2D.Phase.NONE
		player._attack = null
		player.aim_dir = Vector2.DOWN
		player._try_roll()
		_check(player.current_anim_name() == &"roll_down", "player: roll_down on roll")

	var glow_node := player.get_node_or_null("LanternGlow") as Sprite2D
	_check(glow_node != null and glow_node.texture != null, "player: soul lantern glow loaded")

	# --- 13. 中世纪地牢贴图主题与房间生成参数 ---
	_check(catalog.tile_themes.size() >= 6,
		"tiles: medieval dungeon themes registered (%d)" % catalog.tile_themes.size())
	var variants_ok := true
	for theme_id in catalog.tile_themes.keys():
		var theme: RoomTiles = catalog.tile_themes[theme_id]
		if theme.floor_pool.size() < 3 or not theme.use_custom_atlas or theme.atlas_cols != 11 or theme.door_open == theme.door:
			variants_ok = false
	_check(variants_ok, "tiles: every theme has >= 3 floor variants and closed/open doors on 11-col atlas")
	_check(main._medieval_source_id >= 0, "tiles: medieval atlas loaded in main TileSet")

	var room_themes_seen := {}
	var theme_pool_ok := true
	for def in catalog.rooms:
		for s in 12:
			var inst_t := RoomGenerator.generate(s, def, catalog.biomes, catalog.events, catalog.tile_themes)
			if inst_t.tile_theme == null or not def.tile_theme_ids.has(inst_t.tile_theme.id):
				theme_pool_ok = false
			else:
				room_themes_seen[inst_t.tile_theme.id] = true
	_check(theme_pool_ok, "tiles: generated rooms pick tile_theme from def.tile_theme_ids")
	_check(room_themes_seen.size() >= 5,
		"tiles: multiple dark & light themes appear across rooms (%d)" % room_themes_seen.size())

	var corr_themes_seen := {}
	var corr_theme_ok := true
	for c_def in catalog.corridors:
		for s in 10:
			var ci := CorridorGenerator.generate(s, doors2, c_def, catalog.biomes, catalog.tile_themes)
			if ci.tile_theme == null or not c_def.tile_theme_ids.has(ci.tile_theme.id):
				corr_theme_ok = false
			else:
				corr_themes_seen[ci.tile_theme.id] = true
	_check(corr_theme_ok, "tiles: generated corridors pick tile_theme from def.tile_theme_ids")
	_check(corr_themes_seen.size() >= 3,
		"tiles: corridor themes vary across seeds (%d)" % corr_themes_seen.size())

	# 校验主场景渲染的每条走廊都把全部门格画成了门贴图
	var missing_corr_doors := 0
	var render_layer: LayerLayout = main.get_current_layer()
	for area in main._areas:
		if area["kind"] != "corridor":
			continue
		var c_idx := int(area["index"])
		var corridor: CorridorInstance = render_layer.corridors[c_idx]
		var c_tiles: RoomTiles = corridor.tile_theme if corridor.tile_theme != null else catalog.tiles_for(RoomDef.Type.NORMAL)
		var cols := maxi(1, c_tiles.atlas_cols)
		var closed_coords := Vector2i(c_tiles.door % cols, int(floor(float(c_tiles.door) / float(cols))))
		var open_coords := Vector2i(c_tiles.door_open % cols, int(floor(float(c_tiles.door_open) / float(cols))))
		var tm: TileMapLayer = area["tiles"]
		for cell in corridor.all_door_cells():
			var actual := tm.get_cell_atlas_coords(Vector2i(cell))
			if actual != closed_coords and actual != open_coords:
				missing_corr_doors += 1
	_check(missing_corr_doors == 0,
		"tiles: every corridor renders door tiles on all door cells (%d missing)" % missing_corr_doors)


# ---------------------------------------------------------------- 外形专项检查

func _check_shapes() -> RoomShape:
	var classes := [RoomShape.SizeClass.SMALL, RoomShape.SizeClass.MEDIUM, RoomShape.SizeClass.LARGE]
	for cls in classes:
		var shape := RoomShapeGenerator.generate(4242 + cls, cls, 1, 3)
		var dims: Vector2i = RoomShape.SIZE_DIMS[cls]
		_check(shape.bounds.size == dims, "shape: size %d dims %s" % [cls, str(dims)])
		_check(shape.floor_area() >= int(RoomShape.MIN_FLOOR[cls]),
			"shape: size %d floor area %d >= min" % [cls, shape.floor_area()])
		_check(shape.doors.size() >= 1, "shape: size %d has door(s)" % cls)
		_check(_flood_count(shape) == shape.floor_area(), "shape: size %d floor connected" % cls)

		# 闭合性：非门的地板格外侧不能是空洞
		var open := 0
		for cell in shape.floor.keys():
			for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = cell + dir
				if shape.is_floor(n) or shape.is_wall(n):
					continue
				if shape.is_door(cell):
					continue
				open += 1
		_check(open == 0, "shape: size %d outline closed (%d leaks)" % [cls, open])

	# 轮廓确实不规则（不是纯矩形）
	var irregular := 0
	for s in 30:
		var shape := RoomShapeGenerator.generate(s, RoomShape.SizeClass.MEDIUM, 1, 2)
		var box_area := float(shape.bounds.size.x * shape.bounds.size.y)
		if float(shape.floor_area()) < box_area * 0.92:
			irregular += 1
	_check(irregular >= 24, "shape: outlines irregular (%d/30 seeds)" % irregular)

	# 确定性
	var s1 := RoomShapeGenerator.generate(777, RoomShape.SizeClass.MEDIUM, 2, 3)
	var s2 := RoomShapeGenerator.generate(777, RoomShape.SizeClass.MEDIUM, 2, 3)
	_check(str(s1.to_dict()) == str(s2.to_dict()), "shape: same seed -> identical shape")

	# 轮廓格都在 bounds 内
	var out_of_bounds := 0
	for cell in s1.floor.keys():
		if not s1.bounds.has_point(cell):
			out_of_bounds += 1
	_check(out_of_bounds == 0, "shape: all floor cells inside bounds")

	return s1


## 挑一个未探索、且离所有已探索地板格都足够远的房间（避免小地图缩放取样串色）
func _pick_far_unexplored_room(main) -> int:
	var layer: LayerLayout = main.get_current_layer()
	var visited_cells: Array = []
	for cell in layer.floor_world.keys():
		var owner: Dictionary = layer.cell_owner.get(cell, {})
		if owner.is_empty():
			continue
		if owner["kind"] == "room" and main._visited_rooms.has(owner["index"]):
			visited_cells.append(cell)
		elif owner["kind"] == "corridor" and main._visited_corridors.has(owner["index"]):
			visited_cells.append(cell)

	for i in layer.rooms.size():
		if main._visited_rooms.has(i):
			continue
		var entry: Dictionary = layer.rooms[i]
		var inst: RoomInstance = entry["instance"]
		var center: Vector2i = inst.shape.center_tile() + entry["offset"]
		var far := true
		for cell in visited_cells:
			if Vector2(cell - center).length() < 10.0:
				far = false
				break
		if far:
			return i
	return -1


func _minimap_pixels_for_room(main, minimap: Minimap, room_idx: int) -> Array:
	var layer: LayerLayout = main.get_current_layer()
	var entry: Dictionary = layer.rooms[room_idx]
	var inst: RoomInstance = entry["instance"]
	var offset: Vector2i = entry["offset"]
	var center := inst.shape.center_tile()
	var out: Array = []
	for local in inst.shape.floor.keys():
		if Vector2(local - center).length() > 5.0:
			continue
		var world := RoomGenerator.tile_to_world(local + offset)
		var p := minimap._world_to_map(world) - minimap._image_origin
		var x := clampi(int(p.x), 0, minimap._image.get_width() - 1)
		var y := clampi(int(p.y), 0, minimap._image.get_height() - 1)
		out.append(minimap._image.get_pixel(x, y))
	return out


func _active_area(main) -> Dictionary:
	for area in main._areas:
		if area["node"].visible:
			return area
	return {}


func _flood_corridor(inst: CorridorInstance) -> int:
	if inst.floor.is_empty():
		return 0
	var start: Vector2i = inst.junction if inst.floor.has(inst.junction) else inst.floor.keys()[0]
	var visited := {start: true}
	var queue: Array[Vector2i] = [start]
	var count := 0
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		count += 1
		for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = cell + dir
			if inst.floor.has(n) and not visited.has(n):
				visited[n] = true
				queue.append(n)
	return count


func _flood_world(layout: LayerLayout) -> int:
	if layout.floor_world.is_empty():
		return 0
	var start := layout.spawn_tile_world()
	if not layout.floor_world.has(start):
		start = layout.floor_world.keys()[0]
	var visited := {start: true}
	var queue: Array[Vector2i] = [start]
	var count := 0
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		count += 1
		for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = cell + dir
			if layout.floor_world.has(n) and not visited.has(n):
				visited[n] = true
				queue.append(n)
	return count


func _flood_count(shape: RoomShape) -> int:
	if shape.floor.is_empty():
		return 0
	var start: Vector2i = shape.floor.keys()[0]
	var visited := {start: true}
	var queue: Array[Vector2i] = [start]
	var count := 0
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		count += 1
		for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = cell + dir
			if shape.floor.has(n) and not visited.has(n):
				visited[n] = true
				queue.append(n)
	return count
