class_name DummyTarget
extends StaticBody2D
## 训练靶（2D 灰盒）：验证挥砍 / 施法 / 翻滚。
## 有 CC0 精灵就用精灵，没有就画方块。

@export var max_health: float = 120.0
@export var respawn_delay: float = 2.0
@export var size: float = 8.0

const TEX_SLIME := "res://assets/sprites/enemies/enemy_slime.png"

var health: float = 120.0

var _alive := true
var _sprite: Sprite2D


func _ready() -> void:
	health = max_health
	collision_layer = 4
	collision_mask = 0
	add_to_group(&"enemies")

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = size
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	_sprite.name = "Body"
	if ResourceLoader.exists(TEX_SLIME):
		_sprite.texture = load(TEX_SLIME)
	add_child(_sprite)


func take_damage(amount: float, _from: Node = null) -> void:
	if not _alive:
		return
	health -= amount
	_flash()
	if health <= 0.0:
		_die()


func _flash() -> void:
	if _sprite != null and _sprite.texture != null:
		_sprite.modulate = Color(2.2, 2.0, 1.4)
		await get_tree().create_timer(0.1).timeout
		_sprite.modulate = Color.WHITE
	else:
		queue_redraw()
		await get_tree().create_timer(0.1).timeout
		queue_redraw()


func _die() -> void:
	_alive = false
	EventBus.enemy_died.emit(self)
	visible = false
	set_collision_layer_value(3, false)
	await get_tree().create_timer(respawn_delay).timeout
	health = max_health
	_alive = true
	visible = true
	set_collision_layer_value(3, true)


func _draw() -> void:
	# 精灵缺失时的占位
	if _sprite != null and _sprite.texture != null:
		return
	draw_rect(Rect2(-size, -size, size * 2.0, size * 2.0), Color(0.85, 0.36, 0.32))
