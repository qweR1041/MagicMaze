class_name CorridorDef
extends Resource
## 走廊模板（参数结构与房间一致，见设计：生态 / 贴图主题 / 结构 / 地面物品 / 宝箱）。

@export var id: StringName = &""
@export var display_name: String = ""
## 走廊宽度（格）：3 表示中心线加两侧各 1 格
@export var width: int = 3
## 弯曲幅度（相对长度的比例，0 = 直线）
@export_range(0.0, 0.4) var curve_amount: float = 0.22

@export_group("生态")
@export var biome_ids: Array = []

@export_group("贴图主题")
## 允许抽取的中世纪地牢地板/墙壁主题 ID 池（空则使用默认暗青石主题）
@export var tile_theme_ids: Array = []          # Array[StringName]

@export_group("地面随机物品")
@export var ground_table: LootTable
@export var ground_min: int = 0
@export var ground_max: int = 2

@export_group("宝箱")
@export var chest_table: LootTable
@export var chest_min: int = 0
@export var chest_max: int = 1
@export_range(0.0, 1.0) var chest_locked_chance: float = 0.2

@export_group("结构（塔位）")
@export var max_structures: int = 1
@export var structure_allowed: Array = [&"lamp"]
