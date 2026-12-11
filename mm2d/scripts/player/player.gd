class_name Player2D
extends CharacterBody2D
## 2D 俯视玩家控制器（灰盒 / 手感探针 P1）。
##
## 设计依据（与 3D 原型共享同一套规则）：
##   §4.5 武器与装备 —— 刀 / 法杖，挥砍 + 施法 + 翻滚
##   §4.7 角色属性 —— 体力已砍，近战靠硬直定价
##
## 2D 化后的关键变化：
##   - 8 向自由移动 + 鼠标瞄准（twin-stick 手感，比以撒的 4 向更适合近战）
##   - 挥砍是「朝瞄准方向的扇形判定」，不再依赖 3D Area3D
##   - 光照用 PointLight2D（后面接 SAN / 黑暗房间）
##   - 主角贴图：16×24 提灯移魂者（AnimatedSprite2D 四向待机/跑步/翻滚/挥砍 + 胸前魂灯微光）

enum Phase { NONE, WINDUP, ACTIVE, RECOVERY }

const PLAYER_FRAMES := "res://assets/player/player_sprite_frames.tres"
const TEX_LANTERN_GLOW := "res://assets/player/soul_lantern_glow.png"
const TEX_PLAYER_FALLBACK := "res://assets/sprites/characters/player_wizard.png"

const COLOR_LANTERN_NORMAL := Color(0.50, 0.91, 0.92)     # #7fe7ea 魂火青
const COLOR_LANTERN_FLASH := Color(0.85, 0.99, 1.0)       # #d9fdff 施法/照明白青
const COLOR_LANTERN_LOW_SAN := Color(0.62, 0.48, 0.85)    # #9d7bd8 低 SAN 紫
const COLOR_LANTERN_LOW_HP := Color(0.78, 0.28, 0.32)     # 低 HP 暗红

@export_group("Movement")
@export var walk_speed: float = 140.0
@export var acceleration: float = 1600.0
@export var deceleration: float = 2000.0
@export var use_mouse_aim: bool = true

@export_group("Roll")
@export var roll_speed: float = 250.0
@export var roll_duration: float = 0.20
@export var roll_cooldown: float = 0.70
@export var iframe_from: float = 0.03
@export var iframe_to: float = 0.15

@export_group("Vitals")
@export var max_health: float = 100.0
@export_range(0.0, 0.9) var armor_mitigation: float = 0.25
@export var armor_name: String = "旅人护甲"
@export var max_mana: float = 100.0
@export var mana_regen: float = 6.0
@export var max_san: float = 100.0
@export var san_regen: float = 1.5

@export_group("Melee")
@export var melee_reach: float = 34.0
@export var melee_arc_deg: float = 150.0

@export_group("Weapons")
@export var knife_def: WeaponDef
@export var knife_heavy_def: WeaponDef
@export var staff_def: WeaponDef

var health: float = 100.0
var mana: float = 100.0
var san: float = 100.0
var spells: Array[SpellDef] = []
var spell_cooldowns: Array[float] = []

## 容器所在位置（灰盒写死；接容器系统后由容器提供）
@export var vessel_position: Vector2 = Vector2(0, -70)

var aim_dir: Vector2 = Vector2.RIGHT

var _weapons: Array[WeaponDef] = []
var _weapon_index: int = 0
var _current: WeaponDef
var _phase: Phase = Phase.NONE
var _phase_time: float = 0.0
var _attack: WeaponDef = null
var _heavy: bool = false
var _hit_targets: Array[Node] = []
var _roll_time_left: float = 0.0
var _roll_cd_left: float = 0.0
var _roll_dir: Vector2 = Vector2.ZERO
var _spawn_point: Vector2
var _light: PointLight2D
var _light_boost_time: float = 0.0
var _cast_flash_time: float = 0.0

var _anim: AnimatedSprite2D = null
var _fallback_sprite: Sprite2D = null
var _lantern_glow: Sprite2D = null
var _facing: String = "down"
var _anim_clock: float = 0.0


func _ready() -> void:
	health = max_health
	mana = max_mana
	san = max_san
	_build_spells()
	_spawn_point = global_position
	collision_layer = 2
	collision_mask = 1
	z_index = 1

	# 脚部小碰撞体（约 11×11，与 16×24 bottom-center 锚点对齐，不卡门洞）
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 5.5
	shape.shape = circle
	add_child(shape)

	_build_visuals()

	_light = PointLight2D.new()
	_light.position = Vector2(0, -9)
	_light.texture = _make_radial_light_texture()
	_light.texture_scale = 2.0
	_light.energy = 1.1
	_light.color = COLOR_LANTERN_NORMAL
	add_child(_light)

	if knife_def == null:
		knife_def = _make_weapon(&"knife", "刀", WeaponDef.Kind.MELEE, 0.12, 0.10, 0.22, 14.0, 0.35)
	if knife_heavy_def == null:
		knife_heavy_def = _make_weapon(&"knife_heavy", "刀（重击）", WeaponDef.Kind.MELEE, 0.34, 0.14, 0.42, 32.0, 0.10)
	if staff_def == null:
		staff_def = _make_weapon(&"staff", "法杖", WeaponDef.Kind.STAFF, 0.24, 0.08, 0.30, 20.0, 0.0)

	_weapons = [knife_def, staff_def]
	_equip(0)
	EventBus.player_health_changed.emit(health, max_health)


func _build_visuals() -> void:
	# 优先加载 16×24 四向动画 SpriteFrames；缺失时自动回退到单帧或纯色圆
	if ResourceLoader.exists(PLAYER_FRAMES):
		var frames := load(PLAYER_FRAMES) as SpriteFrames
		if frames != null:
			_anim = AnimatedSprite2D.new()
			_anim.name = "Body"
			_anim.sprite_frames = frames
			_anim.centered = true
			_anim.offset = Vector2(0, -12)  # bottom-center (8, 24) 对齐脚底原点
			_anim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			add_child(_anim)
			if frames.has_animation(&"idle_down"):
				_anim.play(&"idle_down")

	if _anim == null:
		_fallback_sprite = Sprite2D.new()
		_fallback_sprite.name = "Body"
		if ResourceLoader.exists(TEX_PLAYER_FALLBACK):
			_fallback_sprite.texture = load(TEX_PLAYER_FALLBACK) as Texture2D
		add_child(_fallback_sprite)

	# 胸前魂灯自发光叠加层（8×8，加法混合，随状态变色/随朝向显隐）
	if ResourceLoader.exists(TEX_LANTERN_GLOW):
		var glow_tex := load(TEX_LANTERN_GLOW) as Texture2D
		if glow_tex != null:
			_lantern_glow = Sprite2D.new()
			_lantern_glow.name = "LanternGlow"
			_lantern_glow.texture = glow_tex
			_lantern_glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_lantern_glow.position = Vector2(0, -9)
			_lantern_glow.z_index = 1
			var mat := CanvasItemMaterial.new()
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_lantern_glow.material = mat
			add_child(_lantern_glow)


func _make_radial_light_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


func _make_weapon(id: StringName, display: String, kind: int,
		windup: float, active: float, recovery: float, damage: float, move_ratio: float) -> WeaponDef:
	var w := WeaponDef.new()
	w.id = id
	w.display_name = display
	w.kind = kind as WeaponDef.Kind
	w.windup = windup
	w.active = active
	w.recovery = recovery
	w.damage = damage
	w.can_move_ratio = move_ratio
	w.projectile_speed = 380.0
	return w


# ---------------------------------------------------------------- 输入 / 主循环

func _physics_process(delta: float) -> void:
	_tick_vitals(delta)
	_tick_timers(delta)
	_read_actions()
	_tick_attack(delta)
	_apply_motion(delta)
	move_and_slide()

	if use_mouse_aim:
		var to_mouse := get_global_mouse_position() - global_position
		if to_mouse.length() > 1.0:
			aim_dir = to_mouse.normalized()


func _tick_vitals(delta: float) -> void:
	mana = minf(mana + mana_regen * delta, max_mana)
	# SAN：靠近容器回得快，远离则缓慢流失（接黑暗房间后改为按房间跳数/光照计价）
	if global_position.distance_to(vessel_position) < 140.0:
		san = minf(san + san_regen * 2.0 * delta, max_san)
	else:
		san = maxf(san - 0.5 * delta, 0.0)

	for i in spell_cooldowns.size():
		spell_cooldowns[i] = maxf(spell_cooldowns[i] - delta, 0.0)

	if _light_boost_time > 0.0:
		_light_boost_time = maxf(_light_boost_time - delta, 0.0)
	if _cast_flash_time > 0.0:
		_cast_flash_time = maxf(_cast_flash_time - delta, 0.0)

	_update_lantern_light()


func _update_lantern_light() -> void:
	var boosted := _light_boost_time > 0.0
	var flashing := _cast_flash_time > 0.0
	var hp_ratio := health / maxf(max_health, 1.0)
	var san_ratio := san / maxf(max_san, 1.0)

	var tint := COLOR_LANTERN_NORMAL
	var scale_val := 2.0
	var energy_val := 1.1

	if boosted or flashing:
		tint = COLOR_LANTERN_FLASH
		scale_val = 3.4 if boosted else 2.5
		energy_val = 2.0 if boosted else 1.5
	elif hp_ratio < 0.35:
		tint = COLOR_LANTERN_LOW_HP
		scale_val = 1.4
		energy_val = 0.75
	elif san_ratio < 0.35:
		tint = COLOR_LANTERN_LOW_SAN
		scale_val = 1.8
		energy_val = 0.95

	if _light != null:
		_light.texture_scale = scale_val
		_light.energy = energy_val
		_light.color = tint

	if _lantern_glow != null:
		var bob := sin(_anim_clock * 4.5) * 0.6
		match _facing:
			"up":
				# 背对镜头时灯被身体遮住，仅留微弱透光
				_lantern_glow.visible = true
				_lantern_glow.position = Vector2(0, -6.0 + bob)
				_lantern_glow.modulate = Color(tint.r, tint.g, tint.b, 0.25)
			"left":
				_lantern_glow.visible = true
				_lantern_glow.position = Vector2(-3.0, -9.0 + bob)
				_lantern_glow.modulate = Color(tint.r, tint.g, tint.b, 0.85)
			"right":
				_lantern_glow.visible = true
				_lantern_glow.position = Vector2(3.0, -9.0 + bob)
				_lantern_glow.modulate = Color(tint.r, tint.g, tint.b, 0.85)
			_:
				_lantern_glow.visible = true
				_lantern_glow.position = Vector2(0.0, -9.0 + bob)
				_lantern_glow.modulate = Color(tint.r, tint.g, tint.b, 0.9)


func _read_actions() -> void:
	if Input.is_action_just_pressed(&"roll"):
		_try_roll()
	if Input.is_action_just_pressed(&"attack_light"):
		_try_attack(false)
	if Input.is_action_just_pressed(&"attack_heavy"):
		_try_attack(true)
	if Input.is_action_just_pressed(&"weapon_switch"):
		_equip((_weapon_index + 1) % _weapons.size())
	for i in 4:
		if Input.is_action_just_pressed(_slot_action(i)):
			cast_slot(i)


func _slot_action(index: int) -> StringName:
	return StringName("hotbar_%d" % (index + 1))


# ---------------------------------------------------------------- 法术

func _build_spells() -> void:
	spells.clear()
	spells.append(_make_spell(&"fireball", "火球", SpellDef.Effect.BOLT, 15.0, 1.2, 22.0, Color(1.0, 0.55, 0.2)))
	spells.append(_make_spell(&"frost", "冰封", SpellDef.Effect.RING, 20.0, 6.0, 18.0, Color(0.55, 0.85, 1.0)))
	spells.append(_make_spell(&"mend", "治愈", SpellDef.Effect.HEAL, 25.0, 8.0, 0.0, Color(0.5, 0.95, 0.6)))
	spells.append(_make_spell(&"lantern", "照明", SpellDef.Effect.LIGHT, 10.0, 5.0, 0.0, Color(1.0, 0.95, 0.5)))
	spell_cooldowns.clear()
	for i in spells.size():
		spell_cooldowns.append(0.0)


func _make_spell(id: StringName, display: String, effect: int, cost: float,
		cooldown: float, damage: float, color: Color) -> SpellDef:
	var spell := SpellDef.new()
	spell.id = id
	spell.display_name = display
	spell.effect = effect as SpellDef.Effect
	spell.mana_cost = cost
	spell.cooldown = cooldown
	spell.damage = damage
	spell.color = color
	spell.radius = 70.0
	spell.heal = 30.0
	return spell


## 施放第 index 个快捷法术。返回是否成功（法力不足 / 冷却中会失败）。
func cast_slot(index: int) -> bool:
	if index < 0 or index >= spells.size():
		return false
	if _roll_time_left > 0.0 or _phase != Phase.NONE:
		return false
	var spell := spells[index]
	if spell_cooldowns[index] > 0.0 or mana < spell.mana_cost:
		return false

	mana -= spell.mana_cost
	spell_cooldowns[index] = spell.cooldown
	_cast_flash_time = 0.25
	_apply_spell(spell)
	EventBus.attack_started.emit(spell.id, false)
	return true


func _apply_spell(spell: SpellDef) -> void:
	match spell.effect:
		SpellDef.Effect.BOLT:
			var bolt := SpellBolt.new()
			bolt.damage = spell.damage
			bolt.speed = 420.0
			bolt.direction = aim_dir
			get_tree().current_scene.add_child(bolt)
			bolt.global_position = global_position + aim_dir * 10.0
		SpellDef.Effect.RING:
			_damage_around(spell.radius, spell.damage)
			var ring := RingFx.new()
			ring.radius = spell.radius
			ring.color = spell.color
			get_tree().current_scene.add_child(ring)
			ring.global_position = global_position
		SpellDef.Effect.HEAL:
			health = minf(health + spell.heal, max_health)
			EventBus.player_health_changed.emit(health, max_health)
		SpellDef.Effect.LIGHT:
			_light_boost_time = 3.0


func _damage_around(radius: float, damage: float) -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var target := node as Node2D
		if target == null:
			continue
		if target.global_position.distance_to(global_position) > radius:
			continue
		if target.has_method(&"take_damage"):
			target.take_damage(damage, self)
			EventBus.attack_hit.emit(target, damage)


func _tick_timers(delta: float) -> void:
	if _roll_cd_left > 0.0:
		_roll_cd_left = maxf(_roll_cd_left - delta, 0.0)
	if _roll_time_left > 0.0:
		_roll_time_left = maxf(_roll_time_left - delta, 0.0)


# ---------------------------------------------------------------- 移动

func _apply_motion(delta: float) -> void:
	if _roll_time_left > 0.0:
		velocity = _roll_dir * roll_speed
		return

	var locked := _phase == Phase.WINDUP or _phase == Phase.ACTIVE
	if locked:
		velocity = velocity.move_toward(Vector2.ZERO, deceleration * 1.5 * delta)
		return

	var input := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var speed_scale := 1.0
	if _phase == Phase.RECOVERY and _attack != null:
		speed_scale = _attack.can_move_ratio

	var target := input * walk_speed * speed_scale
	var accel := acceleration if input.length_squared() > 0.001 else deceleration
	velocity = velocity.move_toward(target, accel * delta)


# ---------------------------------------------------------------- 翻滚

func _try_roll() -> void:
	if _roll_cd_left > 0.0 or _roll_time_left > 0.0 or _phase != Phase.NONE:
		return
	var input := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	_roll_dir = input.normalized() if input.length_squared() > 0.001 else aim_dir
	_roll_time_left = roll_duration
	_roll_cd_left = roll_cooldown
	_play_oneshot("roll", _roll_dir, roll_duration)
	EventBus.roll_started.emit()


func is_rolling_invulnerable() -> bool:
	if _roll_time_left <= 0.0:
		return false
	var elapsed := roll_duration - _roll_time_left
	return elapsed >= iframe_from and elapsed <= iframe_to


# ---------------------------------------------------------------- 攻击

func _try_attack(heavy: bool) -> void:
	if _roll_time_left > 0.0 or _phase != Phase.NONE or _current == null:
		return

	_heavy = heavy
	if _current.kind == WeaponDef.Kind.STAFF:
		_attack = _current
	elif heavy:
		_attack = knife_heavy_def
	else:
		_attack = _current

	_phase = Phase.WINDUP
	_phase_time = 0.0
	_hit_targets.clear()
	var total_dur := _attack.windup + _attack.active + _attack.recovery
	_play_oneshot("slash", aim_dir, total_dur)
	EventBus.attack_started.emit(_attack.id, heavy)


func _tick_attack(delta: float) -> void:
	if _phase == Phase.NONE or _attack == null:
		return
	_phase_time += delta

	match _phase:
		Phase.WINDUP:
			if _phase_time >= _attack.windup:
				_phase = Phase.ACTIVE
				_phase_time = 0.0
				if _attack.kind == WeaponDef.Kind.STAFF:
					_cast_bolt()
		Phase.ACTIVE:
			if _attack.kind == WeaponDef.Kind.MELEE:
				_do_melee_hit()
			if _phase_time >= _attack.active:
				_phase = Phase.RECOVERY
				_phase_time = 0.0
		Phase.RECOVERY:
			if _phase_time >= _attack.recovery:
				_phase = Phase.NONE
				_phase_time = 0.0
				_attack = null


func _do_melee_hit() -> void:
	var half_arc := deg_to_rad(melee_arc_deg * 0.5)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var target := node as Node2D
		if target == null or _hit_targets.has(target):
			continue
		var to_target := target.global_position - global_position
		if to_target.length() > melee_reach + 10.0:
			continue
		if absf(angle_difference(aim_dir.angle(), to_target.angle())) > half_arc:
			continue
		if target.has_method(&"take_damage"):
			_hit_targets.append(target)
			target.take_damage(_attack.damage, self)
			EventBus.attack_hit.emit(target, _attack.damage)


func _cast_bolt() -> void:
	_cast_flash_time = 0.20
	var bolt := SpellBolt.new()
	bolt.damage = _attack.damage
	bolt.speed = _attack.projectile_speed
	bolt.direction = aim_dir
	get_tree().current_scene.add_child(bolt)
	bolt.global_position = global_position + aim_dir * 10.0


# ---------------------------------------------------------------- 武器 / 受伤

func _equip(index: int) -> void:
	_weapon_index = index
	_current = _weapons[index]
	EventBus.weapon_changed.emit(_current.id)


func take_damage(amount: float, _from: Node = null) -> void:
	if is_rolling_invulnerable():
		EventBus.player_dodged.emit()
		return
	var reduced := amount * (1.0 - armor_mitigation)
	health = maxf(health - reduced, 0.0)
	EventBus.player_health_changed.emit(health, max_health)
	if health <= 0.0:
		_respawn()


func _respawn() -> void:
	# 灰盒占位：真正的复活在容器处（设计框架 §4.1）
	EventBus.player_died.emit()
	global_position = _spawn_point
	health = max_health
	velocity = Vector2.ZERO
	EventBus.player_health_changed.emit(health, max_health)


# ---------------------------------------------------------------- 动画 / 表现 / 调试

func _process(delta: float) -> void:
	_anim_clock += delta
	_update_animation()
	if _anim != null:
		_anim.modulate.a = 0.65 if _roll_time_left > 0.0 else 1.0
	elif _fallback_sprite != null:
		_fallback_sprite.modulate.a = 0.55 if _roll_time_left > 0.0 else 1.0
	queue_redraw()


func _dir_to_cardinal(dir: Vector2) -> String:
	if dir.length_squared() < 0.0001:
		return _facing
	if absf(dir.x) >= absf(dir.y):
		return "right" if dir.x >= 0.0 else "left"
	return "down" if dir.y >= 0.0 else "up"


func _play_oneshot(prefix: String, dir: Vector2, target_duration: float) -> void:
	_facing = _dir_to_cardinal(dir)
	if _anim == null or _anim.sprite_frames == null:
		return
	var anim_name := StringName("%s_%s" % [prefix, _facing])
	if not _anim.sprite_frames.has_animation(anim_name):
		return
	var frame_count := _anim.sprite_frames.get_frame_count(anim_name)
	var base_fps := _anim.sprite_frames.get_animation_speed(anim_name)
	if frame_count > 0 and base_fps > 0.0 and target_duration > 0.02:
		_anim.speed_scale = (float(frame_count) / base_fps) / target_duration
	else:
		_anim.speed_scale = 1.0
	_anim.animation = anim_name
	_anim.frame = 0
	_anim.play(anim_name)


func _update_animation() -> void:
	if _roll_time_left > 0.0:
		_facing = _dir_to_cardinal(_roll_dir)
		return
	if _phase != Phase.NONE and _attack != null:
		_facing = _dir_to_cardinal(aim_dir)
		return

	var moving := velocity.length_squared() > 16.0
	_facing = _dir_to_cardinal(velocity if moving else aim_dir)
	var anim_name := StringName("%s_%s" % ["run" if moving else "idle", _facing])
	if _anim == null or _anim.sprite_frames == null:
		return
	if not _anim.sprite_frames.has_animation(anim_name):
		return
	_anim.speed_scale = 1.0
	if _anim.animation != anim_name or not _anim.is_playing():
		_anim.play(anim_name)


func current_anim_name() -> StringName:
	if _anim != null:
		return _anim.animation
	return &""


func _draw() -> void:
	# 脚底影子（16×24 bottom-center 对齐到原点）
	draw_circle(Vector2(0, 0), 5.0, Color(0, 0, 0, 0.32))

	# 精灵缺失时的占位
	if _anim == null and (_fallback_sprite == null or _fallback_sprite.texture == null):
		draw_circle(Vector2(0, -8), 7.0, Color(0.62, 0.78, 1.0))
		draw_circle(Vector2(0, -8), 3.0, Color(0.15, 0.18, 0.25))

	# 朝向指示（以躯干高度为圆心，避免压住脚部）
	var torso := Vector2(0, -8)
	var weapon_color := Color(0.95, 0.95, 1.0)
	if _current != null and _current.kind == WeaponDef.Kind.STAFF:
		weapon_color = Color(1.0, 0.75, 0.35)
	draw_line(torso + aim_dir * 9.0, torso + aim_dir * 18.0, weapon_color, 1.5)

	# 挥砍弧线
	if _phase == Phase.ACTIVE and _attack != null and _attack.kind == WeaponDef.Kind.MELEE:
		var half := deg_to_rad(melee_arc_deg * 0.5)
		draw_arc(torso, melee_reach, aim_dir.angle() - half, aim_dir.angle() + half,
			18, Color(1.0, 0.92, 0.55, 0.9), 2.5)


func phase_name() -> String:
	match _phase:
		Phase.WINDUP:
			return "前摇(锁定移动)"
		Phase.ACTIVE:
			return "判定帧"
		Phase.RECOVERY:
			return "后摇"
		_:
			return "空闲"


func get_debug_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append("HP   %5.1f / %.0f" % [health, max_health])
	lines.append("SAN  %5.1f / %.0f" % [san, max_san])
	lines.append("MP   %5.1f / %.0f" % [mana, max_mana])
	lines.append("武器 %s" % (_current.display_name if _current != null else "-"))
	lines.append("动作 %s (%s)" % [phase_name(), String(current_anim_name())])
	lines.append("翻滚CD %4.2fs%s" % [_roll_cd_left, "  [无敌帧]" if is_rolling_invulnerable() else ""])
	return lines
