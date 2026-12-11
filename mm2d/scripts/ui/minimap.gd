class_name Minimap
extends Control
## 小地图：当前层的**真实缩略图**（不是抽象方格）。
##   · 已探索的房间/走廊：按类型上色
##   · 未探索：黑色（不绘制）
##   · 玩家：黄点

const TITLE_H := 11.0
const PAD := 2.0

const TYPE_COLORS := {
	RoomDef.Type.NORMAL: Color(0.42, 0.44, 0.50),
	RoomDef.Type.SPECIAL: Color(0.62, 0.48, 0.85),
	RoomDef.Type.RUIN: Color(0.85, 0.58, 0.28),
	RoomDef.Type.VESSEL: Color(0.35, 0.85, 0.95),
}
const CORRIDOR_COLOR := Color(0.38, 0.40, 0.46)
const BOSS_COLOR := Color(0.85, 0.22, 0.22)

var _layout: LayerLayout
var _layer_index: int = 0
var _total_layers: int = 1
var _player: Player2D

var _visited_rooms: Dictionary = {}
var _visited_corridors: Dictionary = {}
var _current_cell: Vector2i = Vector2i(1 << 30, 1 << 30)

var _texture: ImageTexture
var _image: Image
var _world_rect: Rect2i = Rect2i()
var _image_origin := Vector2.ZERO
var _image_scale := 1.0


func setup(layout: LayerLayout, layer_index: int, total_layers: int, player: Player2D) -> void:
	_layout = layout
	_layer_index = layer_index
	_total_layers = total_layers
	_player = player
	_visited_rooms = {}
	_visited_corridors = {}
	_current_cell = layout.spawn_cell if layout != null else _current_cell
	_rebuild_image()
	queue_redraw()


func set_visited(rooms: Dictionary, corridors: Dictionary) -> void:
	_visited_rooms = rooms
	_visited_corridors = corridors
	_rebuild_image()
	queue_redraw()


## 增量揭示单个已探索房间（仅绘制该房间格子并原位更新纹理，避免整图重建导致穿门卡顿）
func reveal_room(room_idx: int) -> void:
	if _layout == null or room_idx < 0 or room_idx >= _layout.rooms.size():
		return
	_visited_rooms[room_idx] = true
	if _image == null or _texture == null:
		_rebuild_image()
		queue_redraw()
		return
	var entry: Dictionary = _layout.rooms[room_idx]
	var inst: RoomInstance = entry["instance"]
	var offset: Vector2i = entry["offset"]
	var color: Color = BOSS_COLOR if inst.is_boss else TYPE_COLORS.get(inst.room_type, Color.WHITE)
	for local in inst.shape.floor.keys():
		_paint_world_cell(Vector2i(local) + offset, color)
	_texture.update(_image)
	queue_redraw()


## 增量揭示单条已探索走廊
func reveal_corridor(corridor_idx: int) -> void:
	if _layout == null or corridor_idx < 0 or corridor_idx >= _layout.corridors.size():
		return
	_visited_corridors[corridor_idx] = true
	if _image == null or _texture == null:
		_rebuild_image()
		queue_redraw()
		return
	var corridor: CorridorInstance = _layout.corridors[corridor_idx]
	for cell in corridor.floor.keys():
		_paint_world_cell(Vector2i(cell), CORRIDOR_COLOR)
	_texture.update(_image)
	queue_redraw()


func set_current_cell(cell: Vector2i) -> void:
	_current_cell = cell
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.62))

	draw_string(ThemeDB.fallback_font, Vector2(4, 9),
		"第 %d/%d 层" % [_layer_index + 1, _total_layers],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.8, 0.86, 0.95))

	if _layout == null:
		return
	if _image == null:
		_rebuild_image()
	if _texture != null:
		draw_texture(_texture, _image_origin)

	# 玩家位置
	if _player != null and is_instance_valid(_player) and _image_scale > 0.0:
		var p := _world_to_map(_player.global_position)
		draw_circle(p, 1.8, Color(1.0, 0.95, 0.4))


func _world_to_map(world: Vector2) -> Vector2:
	var tile := Vector2(world.x / 16.0, world.y / 16.0)
	return _image_origin + (tile - Vector2(_world_rect.position)) * _image_scale


# ---------------------------------------------------------------- 图像

func _rebuild_image() -> void:
	_image = null
	_texture = null
	if _layout == null or _layout.floor_world.is_empty():
		return

	var img_w := int(size.x)
	var img_h := int(size.y - TITLE_H)
	if img_w <= 2 or img_h <= 2:
		return

	_world_rect = _layout.world_bounds()
	_image_scale = minf(
		float(img_w - int(PAD) * 2) / float(maxi(1, _world_rect.size.x)),
		float(img_h - int(PAD) * 2) / float(maxi(1, _world_rect.size.y))
	)
	_image_origin = Vector2(PAD, TITLE_H + PAD)

	_image = Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
	_image.fill(Color(0, 0, 0, 0))

	for cell in _layout.cell_owner.keys():
		var owner: Dictionary = _layout.cell_owner[cell]
		var color := Color(0, 0, 0, 0)
		if owner["kind"] == "room":
			if not _visited_rooms.has(owner["index"]):
				continue
			var entry: Dictionary = _layout.rooms[owner["index"]]
			var inst: RoomInstance = entry["instance"]
			color = BOSS_COLOR if inst.is_boss else TYPE_COLORS.get(inst.room_type, Color.WHITE)
		else:
			if not _visited_corridors.has(owner["index"]):
				continue
			color = CORRIDOR_COLOR

		_paint_world_cell(Vector2i(cell), color)

	_texture = ImageTexture.create_from_image(_image)


func _paint_world_cell(cell: Vector2i, color: Color) -> void:
	var start := (Vector2(cell) - Vector2(_world_rect.position)) * _image_scale
	var end := (Vector2(cell) + Vector2.ONE - Vector2(_world_rect.position)) * _image_scale
	var px := int(round(start.x))
	var py := int(round(start.y))
	var px2 := maxi(px + 1, int(round(end.x)))
	var py2 := maxi(py + 1, int(round(end.y)))
	_fill_rect(px, py, px2, py2, color)


func _fill_rect(x0: int, y0: int, x1: int, y1: int, color: Color) -> void:
	var w := _image.get_width()
	var h := _image.get_height()
	for x in range(maxi(0, x0), mini(w, x1)):
		for y in range(maxi(0, y0), mini(h, y1)):
			_image.set_pixel(x, y, color)
