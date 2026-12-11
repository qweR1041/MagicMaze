class_name MaterialDef
extends Resource
## 材料定义（**仅框架**）。
##
## 设计依据：设计框架 §4.4 ——
##   灵核（is_core = true）：每座塔独有，决定"是什么塔"，永不折算、跨层永久保留。
##   基础材料（is_core = false）：分 tier（与迷宫深度对应），决定"塔多强"，迁移时按比例折算。
##
## 注意：具体材料种类、等级门槛、掉落权重**都还没定**，这里只留字段。

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""

## 材料等级：1 = I 级。只对基础材料有意义。
@export_range(1, 9) var tier: int = 1

## true = 灵核（塔种/图纸）。false = 基础材料。
@export var is_core: bool = false

@export var icon: Texture2D
