class_name SpellBolt
extends Area2D
## 法杖弹道（2D 灰盒）。命中敌人造成伤害，超时自毁。

@export var speed: float = 380.0
@export var damage: float = 20.0
@export var lifetime: float = 2.0

var direction: Vector2 = Vector2.RIGHT

var _age: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	monitoring = true
	body_entered.connect(_on_body_entered)

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 5.0
	shape.shape = circle
	add_child(shape)

	var light := PointLight2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.75, 0.4, 0.9))
	g.set_color(1, Color(1, 0.75, 0.4, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	light.texture = tex
	light.texture_scale = 0.7
	light.energy = 1.4
	add_child(light)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	global_position += direction.normalized() * speed * delta
	queue_redraw()


func _draw() -> void:
	draw_circle(Vector2.ZERO, 4.0, Color(1.0, 0.72, 0.25))
	draw_circle(Vector2.ZERO, 2.0, Color(1.0, 0.95, 0.7))


func _on_body_entered(body: Node2D) -> void:
	if body.has_method(&"take_damage"):
		body.take_damage(damage, self)
		EventBus.attack_hit.emit(body, damage)
	queue_free()
