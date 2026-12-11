class_name BiomeDef
extends Resource
## 生态定义：决定房间的**外观与环境物件**（地板/墙变体、光色、装饰物）。
## 设计依据：设计框架 §12.1（房间级视觉）+ 用户需求"生态决定生成什么种类的环境与物件"。
##
## props 条目格式：
##   { "sprite": String（可选，缺省则用 shape 画占位）,
##     "shape": "tree"|"bush"|"rock"|"rubble"|"",
##     "color": Color, "count_min": int, "count_max": int,
##     "collides": bool, "radius": float }

@export var id: StringName = &""
@export var display_name: String = ""
## 地板随机池（Tiny Dungeon 图集索引）
@export var floor_tiles: Array = [48, 49]
## 少量点缀地块（随机撒）
@export var accent_tile: int = 52
## 环境光颜色（2D PointLight2D 用不到全局，此处给渲染端做色调参考）
@export var light_color: Color = Color(1.0, 0.85, 0.62)
## SAN 流失倍率（设计：越阴森的生态越耗理智）
@export var san_drain_mult: float = 1.0
@export var props: Array = []
