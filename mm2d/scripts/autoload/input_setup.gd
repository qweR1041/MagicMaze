extends Node
## 输入映射：用代码在启动时注册，而不是手写 project.godot 里的 [input] 段。
##
## 2D 版键位（Tab 改为背包，武器切换挪到 X）：
##   WASD 移动 · 鼠标瞄准 · Space 翻滚 · J/左键 轻击 · K/右键 重击 · X 换武器
##   1-4 快捷法术 · Tab 背包 · Esc 释放鼠标

func _ready() -> void:
	# 移动
	_add_keys(&"move_up", [KEY_W])
	_add_keys(&"move_down", [KEY_S])
	_add_keys(&"move_left", [KEY_A])
	_add_keys(&"move_right", [KEY_D])

	# 动作
	_add_keys(&"roll", [KEY_SPACE])
	_add_keys(&"attack_light", [KEY_J])
	_add_keys(&"attack_heavy", [KEY_K])
	_add_keys(&"weapon_switch", [KEY_X])
	_add_keys(&"inventory", [KEY_TAB])
	_add_keys(&"interact", [KEY_E])
	_add_keys(&"regenerate_room", [KEY_R])
	_add_keys(&"layer_prev", [KEY_BRACKETLEFT])
	_add_keys(&"layer_next", [KEY_BRACKETRIGHT])
	_add_keys(&"camera_toggle", [KEY_V])

	# 快捷法术 1-4
	for i in 4:
		_add_keys(StringName("hotbar_%d" % (i + 1)), [KEY_1 + i])

	# 鼠标
	_add_mouse(&"attack_light", MOUSE_BUTTON_LEFT)
	_add_mouse(&"attack_heavy", MOUSE_BUTTON_RIGHT)


func _add_keys(action: StringName, keys: Array) -> void:
	_ensure_action(action)
	for key in keys:
		# 同时注册 physical 与 keycode 两种事件：
		# physical 保证不同键盘布局下位置一致；keycode 让模拟按键 / 自动化测试也能命中。
		var ev_physical := InputEventKey.new()
		ev_physical.physical_keycode = key
		InputMap.action_add_event(action, ev_physical)

		var ev_keycode := InputEventKey.new()
		ev_keycode.keycode = key
		InputMap.action_add_event(action, ev_keycode)


func _add_mouse(action: StringName, button: MouseButton) -> void:
	_ensure_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _ensure_action(action: StringName) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
