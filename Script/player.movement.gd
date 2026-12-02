extends CharacterBody2D


const SPEED = 450.0
const JUMP_VELOCITY = -900.0


var gravity_direction := 1
var cooldown := 0.0
var gravity_locked := false
var w_was_pressed := false
@onready var animation_base_scale: Vector2 = $AnimatedSprite2D.scale

func reverse_gravity():
	if cooldown > 0 or gravity_locked or not (is_on_floor() or is_on_ceiling() or is_on_wall()): return
	gravity_direction *= -1
	up_direction = Vector2.UP * gravity_direction
	velocity.y = 0
	$AnimatedSprite2D.flip_v = gravity_direction == -1
	cooldown = 0.35

func _unhandled_key_input(event):
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_G or event.physical_keycode == KEY_S):
		reverse_gravity()

func _physics_process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta * gravity_direction

	# Handle jump.
	var w_pressed := Input.is_physical_key_pressed(KEY_W)
	var w_jump := w_pressed and not w_was_pressed
	w_was_pressed = w_pressed
	if (Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("ui_up") or w_jump) and is_on_floor():
		velocity.y = JUMP_VELOCITY * gravity_direction

	# Get the input direction and handle the movement/deceleration.
	# As good practice, you should replace UI actions with custom gameplay actions.
	var direction := Input.get_axis("ui_left", "ui_right")
	if Input.is_physical_key_pressed(KEY_A): direction = -1.0
	if Input.is_physical_key_pressed(KEY_D): direction = 1.0
	if direction:
		velocity.x = direction * SPEED
		$AnimatedSprite2D.flip_h = direction < 0
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)

	move_and_slide()
	animate_player(delta)

func animate_player(delta: float):
	var sprite: AnimatedSprite2D = $AnimatedSprite2D
	var desired := "Idle"
	if not is_on_floor(): desired = "Jump"
	elif absf(velocity.x) > 10: desired = "Run"
	if Input.is_physical_key_pressed(KEY_X): desired = "Attack"
	for anim in sprite.sprite_frames.get_animation_names():
		if String(anim).to_lower() == desired.to_lower():
			if sprite.animation != anim or not sprite.is_playing(): sprite.play(anim)
			return
	var t := Time.get_ticks_msec() / 1000.0
	var target := Vector2.ONE
	if desired == "Run": target = Vector2(1.0+sin(t*18)*0.06,1.0-sin(t*18)*0.08)
	elif desired == "Jump": target = Vector2(0.94,1.08)
	elif desired == "Attack": target = Vector2(1.15,0.92)
	sprite.scale = sprite.scale.lerp(target * animation_base_scale, minf(delta*14,1.0))
