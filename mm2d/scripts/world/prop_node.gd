class_name PropNode
extends Node2D
## 生态物件节点：有贴图用贴图，没有就按 shape 画占位（森林的树/草丛就是这条路）。
## 支持可选碰撞（树、书柜、石碑这类挡路物件）。

var _shape: String = ""
var _color: Color = Color.WHITE
var _has_sprite: bool = false


func setup(spec: Dictionary) -> void:
	_shape = String(spec.get("shape", ""))
	_color = spec.get("color", Color.WHITE)

	var sprite_path := String(spec.get("sprite", ""))
	if not sprite_path.is_empty() and ResourceLoader.exists(sprite_path):
		var sprite := Sprite2D.new()
		sprite.texture = load(sprite_path)
		add_child(sprite)
		_has_sprite = true
	elif not _shape.is_empty():
		queue_redraw()

	if bool(spec.get("collides", false)):
		var body := StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = float(spec.get("radius", 6.0))
		shape.shape = circle
		body.add_child(shape)
		add_child(body)

	z_index = int(spec.get("z", 1))
	if spec.has("modulate"):
		modulate = spec["modulate"]


func _draw() -> void:
	if _has_sprite:
		return
	match _shape:
		"tree":
			draw_rect(Rect2(-2, 0, 4, 9), Color(0.34, 0.24, 0.16))
			draw_circle(Vector2(0, -6), 10.0, _color)
			draw_circle(Vector2(-7, -2), 6.5, _color.darkened(0.12))
			draw_circle(Vector2(7, -2), 6.5, _color.darkened(0.12))
		"bush":
			draw_circle(Vector2(0, 0), 6.0, _color)
			draw_circle(Vector2(-5, 2), 4.5, _color.darkened(0.18))
			draw_circle(Vector2(5, 2), 4.5, _color.darkened(0.18))
		"rock":
			draw_circle(Vector2(0, 1), 6.0, _color)
			draw_circle(Vector2(-3, -2), 3.5, _color.lightened(0.12))
		"pad":
			draw_circle(Vector2.ZERO, 11.0, Color(0.18, 0.30, 0.42, 0.55))
			draw_arc(Vector2.ZERO, 11.0, 0.0, TAU, 28, Color(0.55, 0.85, 1.0, 0.95), 2.0)
			draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 20, Color(0.55, 0.85, 1.0, 0.45), 1.0)
		"vessel":
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -18), Vector2(12, 0), Vector2(0, 18), Vector2(-12, 0),
			]), _color)
			draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 32, Color(_color.r, _color.g, _color.b, 0.5), 1.5)
		_:
			pass
