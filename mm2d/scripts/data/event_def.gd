class_name EventDef
extends Resource
## 房间事件定义（框架层）：进入房间时可能触发的特殊事件。
## 本版只负责**抽取与展示**，效果执行留到事件系统实现。

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var weight: int = 10
## neutral / beneficial / hostile —— 用于 UI 着色与后续效果分类
@export var category: StringName = &"neutral"
