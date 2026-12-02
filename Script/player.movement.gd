extends CharacterBody2D


const SPEED = 450.0
const JUMP_VELOCITY = -900.0


var gravity_direction := 1
var cooldown := 0.0
var gravity_locked := false
var w_was_pressed := false

func reverse_gravity():
	if cooldown > 0 or gravity_locked: return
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
