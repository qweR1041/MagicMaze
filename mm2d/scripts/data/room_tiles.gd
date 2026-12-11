class_name RoomTiles
extends Resource
## 房间贴图槽位（**预留接口**）：每种房间类型一套，用来在地块图集里区分房间种类。
##
## 现在只用了 Tiny Dungeon 的少量索引；以后换/加美术时，只改这里的数据，
## 渲染代码（main.gd 的 _render_shape）不需要动。

@export var wall_primary: int = 36
@export var wall_alt: int = 57
## 顶部/底部墙可以单独配（预留；Tiny Dungeon 里暂时与 primary 同族）
@export var wall_top: int = 36
@export var wall_bottom: int = 57
## 地板随机池 + 点缀
@export var floor_pool: Array = [48, 49]
@export var accent: int = 52
## 门贴图（预留：33/45/46 是门的一族）
@export var door: int = 33
