class_name HUD2D
extends CanvasLayer
## 战斗 HUD：左上三条状态条 + 底部物品栏 + 物品栏上方的快捷法术栏。
##
## 布局基准 480×270：
##   状态条  左上 (6,6)  宽 92
##   物品栏  底部居中    6 格 × 22px
##   法术栏  物品栏上方  4 格 × 18px

const VIEW_W := 480.0
const BAR_W := 92.0
const BAR_H := 7.0
const HOTBAR_SLOTS := 6
const HOTBAR_SIZE := 22.0
const SPELL_SLOTS := 4
const SPELL_SIZE := 18.0

var _player: Player2D

var _bars: Dictionary = {}          # key -> {fill:ColorRect, label:Label}
var _item_slots: Array = []         # [{bg,icon,tint,count}]
var _spell_slots: Array = []        # [{bg,tint,key}]
var _weapon_label: Label
var _fps_label: Label
var _room_title: Label
var _room_sub: Label
var _room_now: Label


func bind_player(player: Player2D) -> void:
	_player = player


func _ready() -> void:
	layer = 10
	_build_bars()
	_build_hotbar()
	_build_spellbar()
	_build_meta()
	_build_room_info()


## 由 main 在每次生成房间后调用
func set_room_info(title: String, sub: String) -> void:
	if _room_title != null:
		_room_title.text = title
	if _room_sub != null:
		_room_sub.text = sub


## 走进/走出房间时更新"当前所在"（门切换反馈）
func set_current_room(text: String) -> void:
	if _room_now != null:
		_room_now.text = text


func get_current_room_text() -> String:
	return _room_now.text if _room_now != null else ""


# ---------------------------------------------------------------- 状态条

func _build_bars() -> void:
	var defs := [
		["hp", "HP", Color(0.86, 0.26, 0.26), 6.0],
		["san", "SAN", Color(0.62, 0.5, 0.92), 15.0],
		["mp", "MP", Color(0.32, 0.62, 0.95), 24.0],
	]
	for d in defs:
		var key: String = d[0]
		var bg := ColorRect.new()
		bg.position = Vector2(6, d[3])
		bg.size = Vector2(BAR_W, BAR_H)
		bg.color = Color(0.0, 0.0, 0.0, 0.68)
		add_child(bg)

		var fill := ColorRect.new()
		fill.name = "%sFill" % key.to_upper()
		fill.position = Vector2(7, d[3] + 1.0)
		fill.size = Vector2(BAR_W - 2.0, BAR_H - 2.0)
		fill.color = d[2]
		add_child(fill)

		var label := Label.new()
		label.name = "%sLabel" % key.to_upper()
		label.position = Vector2(6.0 + BAR_W + 4.0, d[3] - 2.0)
		label.add_theme_font_size_override("font_size", 8)
		label.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92))
		add_child(label)

		_bars[key] = {"fill": fill, "label": label, "name": d[1]}


func _build_meta() -> void:
	_weapon_label = Label.new()
	_weapon_label.position = Vector2(6, 34)
	_weapon_label.add_theme_font_size_override("font_size", 8)
	_weapon_label.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88))
	add_child(_weapon_label)

	_fps_label = Label.new()
	_fps_label.position = Vector2(VIEW_W - 46, 4)
	_fps_label.add_theme_font_size_override("font_size", 8)
	_fps_label.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72))
	add_child(_fps_label)


func _build_room_info() -> void:
	# 右上角：当前房间信息（由生成结果驱动）
	var bg := ColorRect.new()
	bg.position = Vector2(VIEW_W - 284, 13)
	bg.size = Vector2(280, 26)
	bg.color = Color(0.0, 0.0, 0.0, 0.45)
	add_child(bg)

	_room_title = Label.new()
	_room_title.name = "RoomInfoTitle"
	_room_title.position = Vector2(VIEW_W - 232, 16)
	_room_title.size = Vector2(226, 12)
	_room_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_room_title.add_theme_font_size_override("font_size", 8)
	_room_title.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	add_child(_room_title)

	_room_sub = Label.new()
	_room_sub.name = "RoomInfoSub"
	_room_sub.position = Vector2(VIEW_W - 272, 26)
	_room_sub.size = Vector2(266, 12)
	_room_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_room_sub.add_theme_font_size_override("font_size", 7)
	_room_sub.add_theme_color_override("font_color", Color(0.62, 0.70, 0.82))
	add_child(_room_sub)

	# 当前所在房间（门切换时更新）
	_room_now = Label.new()
	_room_now.name = "RoomNowLabel"
	_room_now.position = Vector2(VIEW_W - 284, 44)
	_room_now.size = Vector2(166, 12)
	_room_now.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_room_now.add_theme_font_size_override("font_size", 8)
	_room_now.add_theme_color_override("font_color", Color(0.55, 0.95, 0.95))
	add_child(_room_now)


# ---------------------------------------------------------------- 物品栏

func _build_hotbar() -> void:
	var total := HOTBAR_SLOTS * HOTBAR_SIZE + (HOTBAR_SLOTS - 1) * 2.0
	var x0 := (VIEW_W - total) * 0.5
	var y := 240.0
	for i in HOTBAR_SLOTS:
		var x := x0 + i * (HOTBAR_SIZE + 2.0)
		_item_slots.append(_make_slot(x, y, HOTBAR_SIZE))


func _build_spellbar() -> void:
	var total := SPELL_SLOTS * SPELL_SIZE + (SPELL_SLOTS - 1) * 2.0
	var x0 := (VIEW_W - total) * 0.5
	var y := 218.0
	for i in SPELL_SLOTS:
		var x := x0 + i * (SPELL_SIZE + 2.0)
		var slot := _make_slot(x, y, SPELL_SIZE)
		var key := Label.new()
		key.text = str(i + 1)
		key.position = Vector2(x + 1, y - 1)
		key.add_theme_font_size_override("font_size", 7)
		key.add_theme_color_override("font_color", Color(0.9, 0.9, 0.7))
		add_child(key)
		slot["key"] = key
		_spell_slots.append(slot)


func _make_slot(x: float, y: float, size: float) -> Dictionary:
	var bg := ColorRect.new()
	bg.position = Vector2(x, y)
	bg.size = Vector2(size, size)
	bg.color = Color(0.0, 0.0, 0.0, 0.66)
	add_child(bg)

	var border := ColorRect.new()
	border.position = Vector2(x, y)
	border.size = Vector2(size, 1)
	border.color = Color(0.4, 0.46, 0.58, 0.7)
	add_child(border)

	var tint := ColorRect.new()
	tint.position = Vector2(x + 3, y + 3)
	tint.size = Vector2(size - 6, size - 6)
	tint.color = Color(0.5, 0.5, 0.5)
	tint.visible = false
	add_child(tint)

	var icon := TextureRect.new()
	icon.position = Vector2(x + 2, y + 2)
	icon.size = Vector2(size - 4, size - 4)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.visible = false
	add_child(icon)

	var count := Label.new()
	count.position = Vector2(x + size - 10, y + size - 10)
	count.add_theme_font_size_override("font_size", 7)
	count.add_theme_color_override("font_color", Color(1, 1, 1))
	add_child(count)

	return {"bg": bg, "tint": tint, "icon": icon, "count": count}


# ---------------------------------------------------------------- 每帧刷新

func _process(_delta: float) -> void:
	_update_bars()
	_update_hotbar()
	_update_spellbar()
	if _player != null and is_instance_valid(_player):
		_weapon_label.text = "%s · %s" % [
			_player._current.display_name if _player._current != null else "-",
			_player.armor_name,
		]


func _update_bars() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var values := {
		"hp": [_player.health, _player.max_health],
		"san": [_player.san, _player.max_san],
		"mp": [_player.mana, _player.max_mana],
	}
	for key in values.keys():
		var v: Array = values[key]
		var ratio := 0.0 if v[1] <= 0.0 else clampf(v[0] / v[1], 0.0, 1.0)
		var fill: ColorRect = _bars[key]["fill"]
		fill.size.x = maxf((BAR_W - 2.0) * ratio, 0.0)
		_bars[key]["label"].text = "%s %d/%d" % [_bars[key]["name"], int(v[0]), int(v[1])]
	_fps_label.text = "%d fps" % Engine.get_frames_per_second()


func _update_hotbar() -> void:
	var entries := Inventory.item_entries()
	for i in _item_slots.size():
		_set_slot(_item_slots[i], entries, i)


func _update_spellbar() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	for i in _spell_slots.size():
		var slot: Dictionary = _spell_slots[i]
		if i >= _player.spells.size():
			slot["tint"].visible = false
			continue
		var spell := _player.spells[i]
		var cd: float = _player.spell_cooldowns[i]
		var ready := cd <= 0.0 and _player.mana >= spell.mana_cost
		slot["tint"].visible = true
		slot["tint"].color = Color(spell.color.r, spell.color.g, spell.color.b, 1.0 if ready else 0.3)
		slot["count"].text = "%d" % int(spell.mana_cost)


func _set_slot(slot: Dictionary, entries: Array, index: int) -> void:
	if index >= entries.size():
		slot["icon"].visible = false
		slot["tint"].visible = false
		slot["count"].text = ""
		return
	var id: StringName = entries[index][0]
	var count: int = entries[index][1]
	var tex := _icon_for(id)
	slot["count"].text = "%d" % count if count > 1 else ""
	if tex != null:
		slot["icon"].texture = tex
		slot["icon"].visible = true
		slot["tint"].visible = false
	else:
		slot["icon"].visible = false
		slot["tint"].visible = true
		slot["tint"].color = _tint_for(id)


func _icon_for(id: StringName) -> Texture2D:
	var table := {
		&"potion_health": "res://assets/ui/icon_potion_red.png",
		&"potion_san": "res://assets/ui/icon_potion_blue.png",
		&"scroll_fireball": "res://assets/ui/icon_wand.png",
		&"sword": "res://assets/ui/icon_sword.png",
	}
	if table.has(id) and ResourceLoader.exists(table[id]):
		return load(table[id])
	return null


func _tint_for(id: StringName) -> Color:
	var table := {
		&"potion_health": Color(0.9, 0.3, 0.3),
		&"potion_san": Color(0.55, 0.45, 0.95),
		&"scroll_fireball": Color(1.0, 0.6, 0.25),
		&"core_flame": Color(1.0, 0.5, 0.15),
		&"material_tier1": Color(0.65, 0.65, 0.55),
	}
	return table.get(id, Color(0.5, 0.5, 0.55))
