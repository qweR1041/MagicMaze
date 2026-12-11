extends Node
## 全局信号总线。
## 设计依据：设计框架 §7 —— 系统之间不互相 get_node，只通过信号通信。
## 新增系统时先在这里声明信号，再在系统里 emit/connect。

# --- 玩家 ---
signal player_health_changed(current: float, maximum: float)
signal player_died()
signal player_dodged()
signal roll_started()
signal weapon_changed(weapon_id: StringName)
signal attack_started(weapon_id: StringName, heavy: bool)

# --- 战斗 ---
signal attack_hit(target: Node, damage: float)
signal enemy_died(node: Node)

# --- 背包 / 材料（框架层，具体材料设计待定）---
signal material_changed(material_id: StringName, amount: int)
signal inventory_changed()

# --- 探索 / 门切换 ---
## 玩家进入一个新房间（含出生房）
signal room_entered(room_type: int, is_boss: bool, cell: Vector2i)
## 玩家走进走廊（不在任何房间里）
signal corridor_entered()

# --- 调试 ---
signal debug_message(text: String)
