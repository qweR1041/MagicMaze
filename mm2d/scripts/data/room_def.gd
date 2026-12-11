class_name RoomDef
extends Resource
## 房间模板定义（框架层）。
##
## 四类房间：普通 / 特殊 / 容器 / 遗迹。
## 每个房间模板包含七组生成参数：
##   1. 地面随机物品  ground_table + ground_min/max
##   2. 宝箱          chest_table + chest_min/max + chest_locked_chance
##   3. 生态          biome_ids（从生态池里挑）
##   4. 贴图主题      tile_theme_ids（从中世纪地牢墙/地主题池里挑）
##   5. 结构（塔位）  structure_pool（格坐标）+ max_structures + structure_allowed
##   6. 事件          event_ids + event_chance
##   7. 种类参数      kind / kind_name（这一间具体是什么种类）

enum Type {
	NORMAL,   ## 普通房间
	SPECIAL,  ## 特殊房间
	VESSEL,   ## 容器房间（有空容器，可入驻）
	RUIN,     ## 遗迹房间（大/中/小）
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var type: Type = Type.NORMAL

@export_group("种类参数")
@export var kind: StringName = &""
@export var kind_name: String = ""
## 容器房间：是否生成空容器（可入驻的终点）
@export var has_vessel: bool = false

@export_group("外形与门")
## 房间尺寸等级：RoomShape.SizeClass 的 SMALL / MEDIUM / LARGE
@export var size_class: int = RoomShape.SizeClass.MEDIUM
@export var door_min: int = 1
@export var door_max: int = 3

@export_group("地面随机物品")
@export var ground_table: LootTable
@export var ground_min: int = 0
@export var ground_max: int = 3

@export_group("宝箱")
@export var chest_table: LootTable
@export var chest_min: int = 0
@export var chest_max: int = 1
@export_range(0.0, 1.0) var chest_locked_chance: float = 0.15

@export_group("生态")
@export var biome_ids: Array = []

@export_group("贴图主题")
## 允许抽取的中世纪地牢地板/墙壁主题 ID 池（空则按房间类型使用默认主题）
@export var tile_theme_ids: Array = []          # Array[StringName]

@export_group("结构（可放魔法塔的塔位）")
@export var structure_pool: Array = []          # Array[Vector2i] 格坐标
@export var max_structures: int = 1
@export var structure_allowed: Array = []       # 允许的塔种类（空 = 不限）

@export_group("事件")
@export var event_ids: Array = []               # Array[StringName]
@export_range(0.0, 1.0) var event_chance: float = 0.15
