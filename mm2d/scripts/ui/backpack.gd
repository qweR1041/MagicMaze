class_name BackpackPanel
extends CanvasLayer
## 背包（Tab 打开）：角色状态 / 所有物品 / 法术树 / 建造列表。
## 打开时暂停游戏（process_mode = ALWAYS 保证自己还能响应输入）。

const TABS := ["状态", "物品", "法术", "建造"]
const TEXT := Color(0.85, 0.88, 0.95)
const DIM := Color(0.58, 0.64, 0.74)
const ACCENT := Color(0.55, 0.85, 1.0)

var _player: Player2D

var _pages: Array[Control] = []
var _buttons: Array[Button] = []
var _current: int = 0

var _state_labels: Dictionary = {}
var _item_slots: Array = []
var _material_label: Label
var _spell_container: VBoxContainer
var _build_labels: Array = []


func bind_player(player: Player2D) -> void:
	_player = player


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func toggle() -> void:
	visible = not visible
	get_tree().paused = visible
	if visible:
		_refresh()


# ---------------------------------------------------------------- 输入

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"inventory"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	for i in 4:
		if event.is_action_pressed(StringName("hotbar_%d" % (i + 1))):
			_set_tab(i)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"move_left"):
		_set_tab((_current + TABS.size() - 1) % TABS.size())
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"move_right"):
		_set_tab((_current + 1) % TABS.size())
		get_viewport().set_input_as_handled()
		return


# ---------------------------------------------------------------- 搭建

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var panel := Panel.new()
	panel.position = Vector2(14, 12)
	panel.size = Vector2(452, 246)
	panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(panel)

	var title := Label.new()
	title.text = "背包"
	title.position = Vector2(10, 6)
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", ACCENT)
	panel.add_child(title)

	for i in TABS.size():
		var button := Button.new()
		button.text = TABS[i]
		button.position = Vector2(52 + i * 54, 5)
		button.size = Vector2(50, 16)
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 9)
		button.add_theme_color_override("font_color", Color(0.82, 0.86, 0.94))
		button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
		button.add_theme_color_override("font_pressed_color", ACCENT)
		button.add_theme_stylebox_override("normal", _tab_style(Color(0.10, 0.12, 0.16)))
		button.add_theme_stylebox_override("hover", _tab_style(Color(0.14, 0.17, 0.23)))
		button.add_theme_stylebox_override("pressed", _tab_style(Color(0.18, 0.24, 0.34)))
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.pressed.connect(_set_tab.bind(i))
		panel.add_child(button)
		_buttons.append(button)

	for i in TABS.size():
		var page := Control.new()
		page.position = Vector2(10, 26)
		page.size = Vector2(432, 206)
		page.visible = i == 0
		panel.add_child(page)
		_pages.append(page)

	_build_state_page(_pages[0])
	_build_item_page(_pages[1])
	_build_spell_page(_pages[2])
	_build_build_page(_pages[3])

	var footer := Label.new()
	footer.text = "Tab / Esc 关闭　　A/D 或 1-4 切换页签　　物品栏与法术栏在 HUD 上"
	footer.position = Vector2(10, 226)
	footer.add_theme_font_size_override("font_size", 8)
	footer.add_theme_color_override("font_color", DIM)
	panel.add_child(footer)

	_set_tab(0)


func _tab_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(0.32, 0.40, 0.54)
	style.set_border_width_all(1)
	style.content_margin_left = 4
	style.content_margin_right = 4
	return style


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.11, 0.98)
	style.border_color = Color(0.32, 0.40, 0.54)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	return style


# ---------------------------------------------------------------- 页 0：状态

func _build_state_page(page: Control) -> void:
	var y := 4.0
	for entry in [["hp", "生命"], ["san", "理智"], ["mp", "法力"]]:
		var label := _make_label(page, Vector2(0, y), "%s" % entry[1], 10, TEXT)
		_state_labels[entry[0]] = label
		y += 16.0

	y += 6.0
	_make_label(page, Vector2(0, y), "装备", 10, ACCENT)
	_state_labels["equip"] = _make_label(page, Vector2(14, y + 15.0), "-", 9, TEXT)

	y += 40.0
	_make_label(page, Vector2(0, y), "属性", 10, ACCENT)
	_state_labels["attr"] = _make_label(page, Vector2(14, y + 15.0), "-", 9, TEXT)

	_make_label(page, Vector2(0, y + 46.0),
		"（属性成长由石碑碎片与局外知识提供，尚未实现）", 8, DIM)


# ---------------------------------------------------------------- 页 1：物品

func _build_item_page(page: Control) -> void:
	_make_label(page, Vector2(0, 0), "物品", 10, ACCENT)
	_make_label(page, Vector2(196, 0), "材料 / 灵核", 10, ACCENT)

	var slot_size := 26.0
	var gap := 3.0
	for row in 3:
		for col in 6:
			var x := col * (slot_size + gap)
			var y := 16.0 + row * (slot_size + gap)
			_item_slots.append(_make_item_slot(page, Vector2(x, y), slot_size))

	_material_label = _make_label(page, Vector2(196, 16), "", 9, TEXT)
	_material_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_material_label.size = Vector2(220, 150)


func _make_item_slot(parent: Control, pos: Vector2, size: float) -> Dictionary:
	var bg := ColorRect.new()
	bg.position = pos
	bg.size = Vector2(size, size)
	bg.color = Color(0.0, 0.0, 0.0, 0.55)
	parent.add_child(bg)

	var icon := TextureRect.new()
	icon.position = pos + Vector2(3, 3)
	icon.size = Vector2(size - 6, size - 6)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.visible = false
	parent.add_child(icon)

	var tint := ColorRect.new()
	tint.position = pos + Vector2(4, 4)
	tint.size = Vector2(size - 8, size - 8)
	tint.visible = false
	parent.add_child(tint)

	var count := Label.new()
	count.position = pos + Vector2(size - 12, size - 12)
	count.add_theme_font_size_override("font_size", 8)
	count.add_theme_color_override("font_color", Color.WHITE)
	parent.add_child(count)

	return {"icon": icon, "tint": tint, "count": count}


# ---------------------------------------------------------------- 页 2：法术

func _build_spell_page(page: Control) -> void:
	_make_label(page, Vector2(0, 0), "法术树", 10, ACCENT)
	_make_label(page, Vector2(0, 14), "I 阶 → II 阶 → III 阶（占位）", 8, DIM)

	_spell_container = VBoxContainer.new()
	_spell_container.position = Vector2(0, 30)
	_spell_container.size = Vector2(420, 160)
	_spell_container.add_theme_constant_override("separation", 3)
	page.add_child(_spell_container)


# ---------------------------------------------------------------- 页 3：建造

func _build_build_page(page: Control) -> void:
	_make_label(page, Vector2(0, 0), "建造列表", 10, ACCENT)
	_make_label(page, Vector2(0, 14), "塔只能建在有供能的房间的固定塔位上（房间级供能）", 8, DIM)

	var towers := [
		["灯柱塔", "材料 I×5 ＋ 灵核·灯", "点亮一个房间：提高可见度、减缓 SAN 流失"],
		["火塔", "材料 I×8 ＋ 灵核·焰", "对门口直线范围持续灼烧"],
		["护符塔", "材料 II×6 ＋ 灵核·护", "给容器光环内的塔加攻速"],
	]
	var y := 34.0
	for tower in towers:
		_make_label(page, Vector2(0, y), tower[0], 10, TEXT)
		_make_label(page, Vector2(0, y + 14), "造价：%s" % tower[1], 8, DIM)
		_make_label(page, Vector2(0, y + 26), tower[2], 8, DIM)
		var status := _make_label(page, Vector2(340, y), "未解锁", 9, Color(0.9, 0.5, 0.4))
		_build_labels.append(status)
		y += 46.0


func _make_label(parent: Control, pos: Vector2, text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = pos
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


# ---------------------------------------------------------------- 切换与刷新

func _set_tab(index: int) -> void:
	_current = index
	for i in _pages.size():
		_pages[i].visible = i == index
	for i in _buttons.size():
		_buttons[i].modulate = Color(1, 1, 1) if i == index else Color(0.7, 0.72, 0.78)
	if visible:
		_refresh()


func _refresh() -> void:
	_refresh_state()
	_refresh_items()
	_refresh_spells()
	_refresh_build()


func _refresh_state() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_state_labels["hp"].text = "生命　%d / %d" % [int(_player.health), int(_player.max_health)]
	_state_labels["san"].text = "理智　%d / %d" % [int(_player.san), int(_player.max_san)]
	_state_labels["mp"].text = "法力　%d / %d" % [int(_player.mana), int(_player.max_mana)]
	var weapon := _player._current.display_name if _player._current != null else "-"
	_state_labels["equip"].text = "%s　·　%s" % [weapon, _player.armor_name]
	_state_labels["attr"].text = "减伤 %d%%　·　轻击 %d　·　重击 %d" % [
		int(_player.armor_mitigation * 100.0),
		int(_player.knife_def.damage),
		int(_player.knife_heavy_def.damage),
	]


func _refresh_items() -> void:
	var entries: Array = Inventory.item_entries()
	for entry in Inventory.material_entries():
		entries.append(entry)

	for i in _item_slots.size():
		var slot: Dictionary = _item_slots[i]
		if i >= entries.size():
			slot["icon"].visible = false
			slot["tint"].visible = false
			slot["count"].text = ""
			continue
		var id: StringName = entries[i][0]
		var count: int = entries[i][1]
		var tex := _icon_for(id)
		if tex != null:
			slot["icon"].texture = tex
			slot["icon"].visible = true
			slot["tint"].visible = false
		else:
			slot["icon"].visible = false
			slot["tint"].visible = true
			slot["tint"].color = _tint_for(id)
		slot["count"].text = "%d" % count if count > 1 else ""

	var lines := PackedStringArray()
	for entry in Inventory.material_entries():
		lines.append("%s　×%d" % [_display_name(entry[0]), entry[1]])
	if lines.is_empty():
		lines.append("（空）")
	_material_label.text = "\n".join(lines)


func _refresh_spells() -> void:
	if _spell_container == null:
		return
	for child in _spell_container.get_children():
		child.queue_free()
	if _player == null or not is_instance_valid(_player):
		return

	var tier := 1
	for i in _player.spells.size():
		var spell := _player.spells[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)

		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(10, 10)
		swatch.color = spell.color
		row.add_child(swatch)

		var label := Label.new()
		label.text = "%d　%s　法力 %d　CD %.1fs" % [
			i + 1, spell.display_name, int(spell.mana_cost), spell.cooldown
		]
		label.add_theme_font_size_override("font_size", 9)
		label.add_theme_color_override("font_color", TEXT)
		row.add_child(label)

		var state := Label.new()
		state.text = "已习得"
		state.add_theme_font_size_override("font_size", 8)
		state.add_theme_color_override("font_color", Color(0.55, 0.9, 0.6))
		row.add_child(state)

		_spell_container.add_child(row)
		tier += 1

	var locked := ["连锁闪电", "时间停滞"]
	for name in locked:
		var row := HBoxContainer.new()
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(10, 10)
		swatch.color = Color(0.3, 0.32, 0.36)
		row.add_child(swatch)
		var label := Label.new()
		label.text = "%s" % name
		label.add_theme_font_size_override("font_size", 9)
		label.add_theme_color_override("font_color", DIM)
		row.add_child(label)
		var state := Label.new()
		state.text = "未习得（需知识）"
		state.add_theme_font_size_override("font_size", 8)
		state.add_theme_color_override("font_color", Color(0.55, 0.55, 0.62))
		row.add_child(state)
		_spell_container.add_child(row)


func _refresh_build() -> void:
	for i in _build_labels.size():
		var label: Label = _build_labels[i]
		if i == 0 and Inventory.get_count(&"material_tier1") >= 5 and Inventory.get_count(&"core_lamp") >= 1:
			label.text = "可建"
			label.add_theme_color_override("font_color", Color(0.55, 0.9, 0.6))
		elif i == 0:
			label.text = "材料不足"
			label.add_theme_color_override("font_color", Color(0.9, 0.7, 0.4))
		else:
			label.text = "未解锁"
			label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.62))


# ---------------------------------------------------------------- 图标 / 名称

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
		&"core_lamp": Color(1.0, 0.92, 0.55),
		&"material_tier1": Color(0.65, 0.65, 0.55),
	}
	return table.get(id, Color(0.5, 0.5, 0.55))


func _display_name(id: StringName) -> String:
	var table := {
		&"material_tier1": "基础材料 I",
		&"material_tier2": "基础材料 II",
		&"core_flame": "灵核·焰",
		&"core_lamp": "灵核·灯",
		&"potion_health": "回血药",
		&"potion_san": "净心药",
		&"scroll_fireball": "火球卷轴",
	}
	return table.get(id, String(id))
