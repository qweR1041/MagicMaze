class_name WeaponDef
extends Resource
## 武器定义（数据驱动，见设计框架 §4.5）。
##
## 关键规则：挥砍有 windup（前摇）与 active（判定帧），**这两个阶段玩家不能移动**
## —— "不能边走边砍" 是塔防层不被动作层吃掉的前提。

enum Kind {
	MELEE,   ## 近战（刀）
	STAFF,   ## 法杖（施法）
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var kind: Kind = Kind.MELEE

@export_group("Attack Timing")
## 前摇：此阶段不能移动
@export var windup: float = 0.15
## 判定帧：命中判定开启，仍然不能移动
@export var active: float = 0.14
## 后摇：可以按 can_move_ratio 移动
@export var recovery: float = 0.28
## 后摇期间的移动速度比例（0 = 完全不能动）
@export_range(0.0, 1.0) var can_move_ratio: float = 0.35

@export_group("Damage")
@export var damage: float = 14.0
@export var knockback: float = 0.0

@export_group("Staff")
## 施法弹道（法杖用）
@export var projectile_scene: PackedScene
@export var projectile_speed: float = 22.0
