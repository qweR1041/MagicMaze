class_name SpellDef
extends Resource
## 习得性法术定义（框架层）。
## 设计依据：设计框架 §4.6 —— 法力支付"力"，SAN 支付"禁忌"。
## 本版只有 4 个占位法术，用来把「快捷法术栏 + 法力消耗 + 冷却」跑通。

enum Effect {
	BOLT,   ## 直线弹道
	RING,   ## 以自身为中心的环形
	HEAL,   ## 治疗
	LIGHT,  ## 照明（暂时只是提高自身光照）
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var effect: Effect = Effect.BOLT
@export var mana_cost: float = 15.0
@export var cooldown: float = 1.5
@export var damage: float = 20.0
@export var heal: float = 0.0
@export var radius: float = 64.0
## 快捷栏与图标占位用的颜色
@export var color: Color = Color(0.9, 0.5, 0.2)
## 图标；留空时 UI 用色块 + 首字
@export var icon: Texture2D
