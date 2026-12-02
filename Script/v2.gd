extends Node2D

var player
var level := 0
var deaths := 0
var checkpoint := Vector2(120, 420)
var enemies: Array[Dictionary] = []
var boss: Area2D
var hp := 3
var last_gravity := 1
var hud: Label
var pause_label: Label
var finished := false
var dying := false
var world_width := 5200
var attack_wait := 0.0

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	build_level()

func rectangle(parent: Node2D, size: Vector2, tint: Color):
	var shape := RectangleShape2D.new()
	shape.size = size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	parent.add_child(collision)
	var visual := Polygon2D.new()
	var h := size / 2
	visual.polygon = PackedVector2Array([-h, Vector2(h.x,-h.y),h,Vector2(-h.x,h.y)])
	visual.color = tint
	parent.add_child(visual)

func block(pos: Vector2, size: Vector2, tint: Color):
	var body := StaticBody2D.new()
	body.position = pos
	rectangle(body,size,tint)
	add_child(body)

func zone(pos: Vector2, size: Vector2, tint: Color) -> Area2D:
	var area := Area2D.new()
	area.position = pos
	rectangle(area,size,tint)
	add_child(area)
	return area

func build_level():
	for child in get_children():
		remove_child(child)
		child.queue_free()
	enemies.clear()
	hp = 3 + level
	dying = false
	world_width = 5200 if level == 0 else 2400
	checkpoint = Vector2(120,420)
	var tint := Color("#47785b") if level == 0 else Color("#71518f")
	block(Vector2(world_width/2.0,850),Vector2(world_width,60),tint)
	block(Vector2(world_width/2.0,40),Vector2(world_width,40),tint)
	block(Vector2(0,450),Vector2(40,900),tint)
	block(Vector2(world_width,450),Vector2(40,900),tint)
	for i in range(12 if level == 0 else 5):
		var x := 350+i*340
		block(Vector2(x,570 if i%2==0 else 420),Vector2(220,36),tint)
		block(Vector2(x+100,230 if i%2==0 else 300),Vector2(160,32),tint)
	checkpoint = Vector2(120,720)
	player = preload("res://player.tscn").instantiate()
	player.position = checkpoint
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	var camera := Camera2D.new()
	camera.zoom = Vector2(0.8,0.8)
	camera.limit_left = 0
	camera.limit_right = world_width
	camera.limit_top = 0
	camera.limit_bottom = 900
	player.add_child(camera)
	for i in range(7 if level == 0 else 3):
		var e := zone(Vector2(430+i*430,770),Vector2(55,55),Color("#d86b65"))
		add_slime(e, i)
		enemies.append({"node":e,"origin":e.position.x,"phase":float(i)})
		e.body_entered.connect(func(body):
			if body == player: respawn())
	var grav := zone(Vector2(700,295),Vector2(65,400),Color(0.3,0.6,1,0.25))
	grav.body_entered.connect(func(body):
		if body == player: player.reverse_gravity())
	if level == 0:
		for x in [1500, 3000]:
			var save := zone(Vector2(x,450),Vector2(40,740),Color(0.2,1,0.5,0.25))
			save.body_entered.connect(func(body):
				if body == player: checkpoint = Vector2(x+60,720))
	boss = zone(Vector2(world_width-380,700),Vector2(110,110),Color("#d5a044"))
	add_slime(boss, level, true)
	boss.body_entered.connect(func(body):
		if body == player and hp > 0: respawn())
	var exit := zone(Vector2(world_width-70,450),Vector2(50,780),Color(0.4,0.9,0.4,0.5))
	exit.body_entered.connect(func(body):
		if body == player and hp == 0:
			if level == 0:
				level = 1
				call_deferred("build_level")
			else: finished = true)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(16,12)
	layer.add_child(hud)
	pause_label = Label.new()
	pause_label.position = Vector2(200,180)
	pause_label.text = "PAUSED — Esc to resume"
	pause_label.hide()
	layer.add_child(pause_label)
	last_gravity = player.gravity_direction

func respawn():
	if dying or finished: return
	dying = true
	deaths += 1
	if deaths >= 5:
		get_tree().call_deferred("change_scene_to_file","res://v2_death.tscn")
		return
	player.gravity_locked = false
	player.gravity_direction = 1
	player.up_direction = Vector2.UP
	player.get_node("AnimatedSprite2D").flip_v = false
	player.set_deferred("position",checkpoint)
	player.velocity = Vector2.ZERO
	await get_tree().create_timer(0.5).timeout
	dying = false

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_tree().paused = not get_tree().paused
			pause_label.visible = get_tree().paused
		elif event.keycode == KEY_R and not get_tree().paused:
			respawn()

func _process(delta):
	if get_tree().paused or not is_instance_valid(player): return
	var t := Time.get_ticks_msec()/1000.0
	for data in enemies:
		var e: Area2D = data.node
		var target: float = data.origin + sin(t*1.6+data.phase)*100
		if abs(player.position.x-e.position.x)<180:
			target = player.position.x
		e.position.x = move_toward(e.position.x,target,120*delta)
		e.get_node("AnimatedSprite2D").flip_h = target < e.position.x
	player.gravity_locked = hp > 0 and player.position.x > world_width-850
	attack_wait = maxf(0.0,attack_wait-delta)
	if hp > 0:
		boss.position.x = world_width-380+sin(t*1.4)*120
		boss.get_node("AnimatedSprite2D").flip_h = cos(t*1.4)<0
		if Input.is_physical_key_pressed(KEY_X) and attack_wait == 0 and player.position.distance_to(boss.position)<220:
			attack_wait = 0.6
			hp -= 1
			if hp == 0:
				boss.hide()
				boss.set_deferred("monitoring",false)
	last_gravity = player.gravity_direction
	hud.text = "%s | Deaths: %d/5 | Gravity: %s | Boss HP: %d\nArrows: move | Space: jump | G: gravity | R: restart | Esc: pause\nX: attack near boss | Gravity locked in boss arena." % ["Gravity Dungeon" if level==0 else "Chaos Castle",deaths,"DOWN" if last_gravity==1 else "UP",hp]
	if finished: hud.text = "YOU WIN! Deaths: %d" % deaths

func add_slime(area: Area2D, variant: int, large: bool = false):
	var path := "res://chaos-journey-/Asset/brackeys_platformer_assets/sprites/slime_green.png" if variant%2 == 0 else "res://chaos-journey-/Asset/brackeys_platformer_assets/sprites/slime_purple.png"
	var texture: Texture2D = load(path)
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default",8)
	for i in range(4):
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(i*24,0,24,24)
		frames.add_frame("default",atlas)
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * (7 if large else 3)
	area.add_child(sprite)
	area.get_node("Polygon2D").hide()
	sprite.play("default")
