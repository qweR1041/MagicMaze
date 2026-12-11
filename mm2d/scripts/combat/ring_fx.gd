class_name RingFx
extends Node2D
## 环形法术的临时视觉：一圈扩散并淡出的圆。0.3 秒后自毁。

var radius: float = 64.0
var color: Color = Color(0.6, 0.85, 1.0)
var duration: float = 0.3

var _age: float = 0.0


func _process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_age / duration, 0.0, 1.0)
	var r := radius * (0.25 + 0.75 * t)
	var a := (1.0 - t) * 0.9
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(color.r, color.g, color.b, a), 2.5)
	draw_arc(Vector2.ZERO, r * 0.7, 0.0, TAU, 32, Color(color.r, color.g, color.b, a * 0.5), 1.5)
