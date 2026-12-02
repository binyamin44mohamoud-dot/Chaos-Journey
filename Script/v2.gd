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
	checkpoint = Vector2(120,420)
	var tint := Color("#47785b") if level == 0 else Color("#71518f")
	block(Vector2(1000,550),Vector2(2000,40),tint)
	block(Vector2(1000,40),Vector2(2000,40),tint)
	block(Vector2(0,295),Vector2(40,550),tint)
	block(Vector2(2000,295),Vector2(40,550),tint)
	for i in range(4 + level):
		block(Vector2(350+i*250,320 if i%2==0 else 230),Vector2(150,30),tint)
	player = preload("res://player.tscn").instantiate()
	player.position = checkpoint
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	var camera := Camera2D.new()
	camera.zoom = Vector2(0.8,0.8)
	camera.limit_left = 0
	camera.limit_right = 2000
	camera.limit_top = 0
	camera.limit_bottom = 600
	player.add_child(camera)
	for i in range(2+level):
		var e := zone(Vector2(430+i*350,490),Vector2(55,55),Color("#d86b65"))
		enemies.append({"node":e,"origin":e.position.x,"phase":float(i)})
		e.body_entered.connect(func(body):
			if body == player: respawn())
	var grav := zone(Vector2(700,295),Vector2(65,400),Color(0.3,0.6,1,0.25))
	grav.body_entered.connect(func(body):
		if body == player: player.reverse_gravity())
	var save := zone(Vector2(1100,295),Vector2(40,450),Color(0.2,1,0.5,0.25))
	save.body_entered.connect(func(body):
		if body == player: checkpoint = Vector2(1150,420))
	boss = zone(Vector2(1700,295),Vector2(110,110),Color("#d5a044"))
	boss.body_entered.connect(func(body):
		if body == player and hp > 0: respawn())
	var exit := zone(Vector2(1930,295),Vector2(50,450),Color(0.4,0.9,0.4,0.5))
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
	deaths += 1
	player.set_deferred("position",checkpoint)
	player.velocity = Vector2.ZERO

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
		e.position.y = move_toward(e.position.y,490 if player.gravity_direction==1 else 100,240*delta)
	if hp > 0:
		boss.position.y = 295+sin(t*(2.0+level))*160
		boss.position.x = 1700+sin(t*1.4)*(40+level*80)
		if player.gravity_direction != last_gravity and player.position.x>1400:
			hp -= 1
			if hp == 0:
				boss.hide()
				boss.set_deferred("monitoring",false)
	last_gravity = player.gravity_direction
	hud.text = "%s | Deaths: %d | Gravity: %s | Boss HP: %d\nArrows: move | Space: jump | G: gravity | R: restart | Esc: pause\nSwitch gravity near the boss to defeat it." % ["Gravity Dungeon" if level==0 else "Chaos Castle",deaths,"DOWN" if last_gravity==1 else "UP",hp]
	if finished: hud.text = "YOU WIN! Deaths: %d" % deaths
