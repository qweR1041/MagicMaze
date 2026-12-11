class_name RoomTiles
extends Resource
## 房间 / 走廊贴图主题槽位：每套主题包含多变种地板、点缀砖、方向墙体与门贴图。
##
## 默认指向自绘中世纪地牢图集（16×16，11×6 格，`use_custom_atlas = true`）；
## 若图集缺失或 `use_custom_atlas = false`，渲染层自动回退到 Tiny Dungeon 图集（12×11 格）。

@export var id: StringName = &""
@export var display_name: String = ""
## true = 使用自绘中世纪地牢图集（medieval_dungeon_tiles.png），false = 使用 Tiny Dungeon 图集
@export var use_custom_atlas: bool = false
## 对应图集的列数（自绘中世纪图集为 11，Tiny Dungeon 为 12）
@export var atlas_cols: int = 12

@export var wall_primary: int = 36
@export var wall_alt: int = 57
## 顶部（北墙）/ 底部（南墙）可单独配贴图
@export var wall_top: int = 36
@export var wall_bottom: int = 57
## 地板随机变种池（建议每种颜色 3~4 个变种）+ 少量点缀砖
@export var floor_pool: Array = [48, 49]
@export var accent: int = 52
## 门贴图（关闭 / 打开）
@export var door: int = 33
@export var door_open: int = 48
