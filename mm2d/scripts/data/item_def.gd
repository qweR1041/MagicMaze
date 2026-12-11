class_name ItemDef
extends Resource
## 物品定义（框架层）。背包 / 物品栏共用。
## 设计依据：设计框架 §4.4 材料体系 + §4.10 跨层继承（背包物品保留）。

enum Kind {
	CONSUMABLE,  ## 消耗品（回血道具、卷轴）
	MATERIAL,    ## 基础材料（I/II/III）
	CORE,        ## 灵核（塔种 / 图纸，永不折算）
	ARMOR,       ## 盔甲
	QUEST,       ## 剧情线索 / 钥匙
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var kind: Kind = Kind.CONSUMABLE
@export var tier: int = 1
## 图标；留空时 UI 用占位方块 + 首字
@export var icon: Texture2D
