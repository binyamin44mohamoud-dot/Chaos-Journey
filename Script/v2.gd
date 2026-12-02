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
var death_counter: Label
var death_overlay: ColorRect
var death_message: Label
var pause_panel: Control
var finished := false
var coins := 0
var intro_active := false
var coin_sign: Label
var exit_portal: Area2D
var victory_panel: Control
var dying := false
var world_width := 5200
var attack_wait := 0.0
var player_started := false
var spawn_position := Vector2.ZERO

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
	visual.name = "Polygon2D"
	parent.add_child(visual)

func block(pos: Vector2, size: Vector2, tint: Color):
	var body := StaticBody2D.new()
	body.position = pos
	rectangle(body,size,tint)
	add_child(body)
	var edge := Color("#83c653") if level == 0 else Color("#e4f5ff")
	decor_rect(pos-size/2,Vector2(size.x,5),edge,2)
	decor_rect(pos+Vector2(-size.x/2,size.y/2-5),Vector2(size.x,5),edge.darkened(0.25),2)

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
	coins = 0
	player_started = false
	attack_wait = 0.0
	finished = false
	hp = 5 if level == 0 else 8
	dying = false
	world_width = 5200 if level == 0 else 2400
	checkpoint = Vector2(120,420)
	var tint := Color("#65452e") if level == 0 else Color("#52677d")
	decorate_landscape()
	var gap_start := 1850 if level == 0 else 650
	var gap_end := gap_start + (680 if level == 0 else 800)
	block(Vector2(gap_start/2.0,850),Vector2(gap_start,60),tint)
	block(Vector2((gap_end+world_width)/2.0,850),Vector2(world_width-gap_end,60),tint)
	for i in range(2 if level == 0 else 3):
		var top := float(755-i%2*45)
		var width := 90.0 if level == 0 else 75.0
		var x := gap_start + float(gap_end-gap_start)*(i+1)/(3.0 if level == 0 else 4.0)
		block(Vector2(x,(top+900)/2),Vector2(width,900-top),tint)
		decor_rect(Vector2(x-width/2,top),Vector2(width,8),tint.lightened(0.2),2)
	# Visible ceiling hazard prevents bypassing the parkour using reversed gravity.
	var ceiling_hazard := zone(Vector2((gap_start+gap_end)/2.0,165),Vector2(gap_end-gap_start+100,210),Color(0,0,0,0))
	ceiling_hazard.body_entered.connect(func(body):
		if body == player: respawn())
	if level == 0:
		for x in range(gap_start-50,gap_end+50,40):
			landscape_poly(PackedVector2Array([Vector2(x,60),Vector2(x+40,60),Vector2(x+20,105)]),Color("#b84646"),3)
	else:
		for x in range(gap_start-50,gap_end+50,55):
			var length := float(145+posmod(x,55))
			landscape_poly(PackedVector2Array([Vector2(x,60),Vector2(x+45,60),Vector2(x+48,105),Vector2(x+24,60+length),Vector2(x+4,110)]),Color("#3888ba"),3)
			landscape_poly(PackedVector2Array([Vector2(x+10,65),Vector2(x+25,65),Vector2(x+24,60+length),Vector2(x+12,110)]),Color("#b9efff"),4)
		ceiling_hazard.get_node("Polygon2D").color = Color(0.25,0.7,1.0,0.09)
	var pit := zone(Vector2((gap_start+gap_end)/2.0,890),Vector2(gap_end-gap_start,40),Color("#476c38") if level == 0 else Color("#80c7ed"))
	pit.body_entered.connect(func(body):
		if body == player: respawn())
	var surprise := zone(Vector2(gap_end+280,795),Vector2(100,45),Color(0.8,0.55,0.2,0.35))
	surprise.body_entered.connect(func(body):
		if body == player and not surprise.has_meta("used"):
			surprise.set_meta("used",true)
			await get_tree().create_timer(0.8,false).timeout
			if is_instance_valid(surprise):
				for child in surprise.get_children():
					if child is Polygon2D: child.color = Color("#d94d55")
				if surprise.overlaps_body(player): respawn()
				await get_tree().create_timer(1.0,false).timeout
				if is_instance_valid(surprise): surprise.queue_free())
	block(Vector2(world_width/2.0,40),Vector2(world_width,40),tint)
	block(Vector2(0,450),Vector2(40,900),tint)
	block(Vector2(world_width,450),Vector2(40,900),tint)
	for i in range(8 if level == 0 else 3):
		var x := 420+i*490
		if x > gap_start-240 and x < gap_end+240: continue
		if abs(x-(gap_start-360)) < 350: continue
		if x > world_width-900: continue
		var height := float(70+i%3*30)
		block(Vector2(x,820-height/2),Vector2(210,height),tint)
		decor_rect(Vector2(x-105,820-height),Vector2(210,8),tint.lightened(0.22),2)
		var roof_height := float(90+i%2*65)
		block(Vector2(x+120,60+roof_height/2),Vector2(250,roof_height),tint)
		decor_rect(Vector2(x-5,60+roof_height-8),Vector2(250,8),tint.lightened(0.22),2)
		for j in range(3):
			decor_rect(Vector2(x-80+j*65,825-height),Vector2(32,9),Color("#b8e879") if level == 0 else Color("#b7e8ff"),1)
	# A floor-to-midair barrier exceeds normal jump height; the ceiling route is open.
	var barrier_x := float(gap_start-360)
	block(Vector2(barrier_x,570),Vector2(100,500),tint)
	decor_rect(Vector2(barrier_x-35,345),Vector2(70,12),Color("#83c653") if level == 0 else Color("#e4f5ff"),3)
	checkpoint = Vector2(120,720)
	player = preload("res://player.tscn").instantiate()
	player.position = checkpoint
	spawn_position = checkpoint
	player.gravity_locked = false
	player.scale = Vector2.ONE * 0.48
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	var camera := Camera2D.new()
	camera.zoom = Vector2(0.8,0.8)
	camera.limit_left = 0
	camera.limit_right = world_width
	camera.limit_top = 0
	camera.limit_bottom = 900
	player.add_child(camera)
	for i in range(9 if level == 0 else 5):
		var e := zone(Vector2(430+i*(430 if level == 0 else 310),770),Vector2(55,55),Color("#d86b65"))
		add_slime(e, i)
		enemies.append({"node":e,"origin":e.position.x,"phase":float(i),"hp":1 if level == 0 and i < 4 else 2})
		e.body_entered.connect(func(body):
			if body == player and player_started: respawn())
	if level == 0:
		for x in [1500, 3000]:
			var save := zone(Vector2(x,450),Vector2(40,740),Color(0.2,1,0.5,0.25))
			save.body_entered.connect(func(body):
				if body == player: checkpoint = Vector2(x+60,720))
	boss = zone(Vector2(world_width-380,700),Vector2(110,110),Color("#d5a044"))
	add_slime(boss, level, true)
	boss.body_entered.connect(func(body):
		if body == player and hp > 0 and player_started: respawn())
	var coin_positions: Array[Vector2] = [Vector2(350,770),Vector2(1120,110),Vector2(2077,705),Vector2(2850,770),Vector2(3750,110),Vector2(4650,770)] if level == 0 else [Vector2(150,770),Vector2(450,110),Vector2(850,705),Vector2(1250,705),Vector2(1750,770),Vector2(2200,770)]
	for pos in coin_positions:
		spawn_coin(pos)
	exit_portal = zone(Vector2(world_width-70,450),Vector2(50,780),Color(0.4,0.9,0.4,0.5))
	coin_sign = add_sign(Vector2(world_width-320,350),"coins : 0/6")
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(16,12)
	layer.add_child(hud)
	death_counter = Label.new()
	death_counter.position = Vector2(16,38)
	death_counter.add_theme_font_size_override("font_size",44)
	death_counter.add_theme_color_override("font_color",Color("#ff3838"))
	death_counter.add_theme_color_override("font_outline_color",Color.BLACK)
	death_counter.add_theme_constant_override("outline_size",12)
	death_counter.text = "Deaths: %d / 5" % deaths
	layer.add_child(death_counter)
	death_overlay = ColorRect.new()
	death_overlay.color = Color(0.12,0.04,0.04,0.8)
	layer.add_child(death_overlay)
	death_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_message = Label.new()
	death_message.text = "You died XD"
	death_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	death_message.add_theme_font_size_override("font_size",52)
	death_overlay.add_child(death_message)
	death_message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_overlay.hide()
	build_pause_menu(layer)
	build_victory_menu(layer)
	if level == 0 and deaths == 0: show_intro(layer)
	last_gravity = player.gravity_direction

func respawn():
	if dying or finished: return
	dying = true
	player_started = false
	spawn_position = checkpoint
	deaths += 1
	death_counter.text = "Deaths: %d / 5" % deaths
	if deaths >= 4: death_counter.add_theme_color_override("font_color",Color("#ffcc00"))
	var lives_left := maxi(0,5-deaths)
	death_message.text = "You died XD\n%d %s remaining" % [lives_left, "life" if lives_left == 1 else "lives"]
	death_overlay.show()
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await get_tree().create_timer(1.0,false).timeout
	death_overlay.hide()
	if deaths >= 5:
		get_tree().call_deferred("change_scene_to_file","res://v2_death.tscn")
		return
	player.gravity_locked = false
	player.gravity_direction = 1
	player.up_direction = Vector2.UP
	player.get_node("AnimatedSprite2D").flip_v = false
	player.set_deferred("position",checkpoint)
	player.velocity = Vector2.ZERO
	await get_tree().physics_frame
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
	dying = false

func _input(event):
	if finished or intro_active: return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and not dying:
			set_paused(not get_tree().paused)
		elif event.keycode == KEY_R and not get_tree().paused:
			respawn()

func _process(delta):
	if get_tree().paused or dying or finished or intro_active or not is_instance_valid(player): return
	coin_sign.text = "coins : %d/6" % coins
	if coins == 6 and hp == 0 and exit_portal.overlaps_body(player):
		finished = true
		if level == 0:
			level = 1
			call_deferred("build_level")
		else:
			victory_panel.show()
			player.set_physics_process(false)
			player.set_process_unhandled_input(false)
		return
	if player.position.y > 940 or player.position.y < -120:
		respawn()
		return
	if not dying and (Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_E) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_physical_key_pressed(KEY_X) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		player_started = true
	var t := Time.get_ticks_msec()/1000.0
	for data in enemies:
		if not player_started or dying: break
		var e: Area2D = data.node
		var target: float = data.origin + sin(t*1.6+data.phase)*100
		if abs(player.position.x-e.position.x)<(220 if level == 0 else 320):
			target = player.position.x
		e.position.x = move_toward(e.position.x,target,(125.0 + 85.0 * level + 70.0 * data.origin / world_width)*delta)
		e.get_node("AnimatedSprite2D").flip_h = target < e.position.x
	player.gravity_locked = hp > 0 and player.position.x > world_width-850
	attack_wait = maxf(0.0,attack_wait-delta)
	if hp > 0 and player_started and not dying:
		boss.position.x = world_width-380+sin(t*(1.6+level*0.8))* (140+level*35)
		boss.get_node("AnimatedSprite2D").flip_h = cos(t*1.4)<0
	if (Input.is_physical_key_pressed(KEY_X) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) and attack_wait == 0:
		fire_magic()
	if player_started and not dying:
		for data in enemies:
			if is_instance_valid(data.node) and data.node.overlaps_body(player):
				respawn()
				break
		if hp > 0 and boss.overlaps_body(player): respawn()
	last_gravity = player.gravity_direction
	hud.text = "A / D: Move | Space: Jump | E / RMB: Gravity | X / LMB: Attack | R: Respawn | Esc: Pause"
	if finished: hud.text = "YOU WIN! Deaths: %d" % deaths

func add_slime(area: Area2D, variant: int, large: bool = false):
	var path := "res://chaos-journey-/Asset/brackeys_platformer_assets/sprites/slime_green.png" if variant%2 == 0 else "res://chaos-journey-/Asset/brackeys_platformer_assets/sprites/slime_purple.png"
	var texture: Texture2D = null
	if ResourceLoader.exists(path): texture = load(path)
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
	sprite.name = "AnimatedSprite2D"
	area.add_child(sprite)
	if texture != null:
		for child in area.get_children():
			if child is Polygon2D: child.hide()
	sprite.play("default")

func add_sign(pos: Vector2, message: String) -> Label:
	var sign := Label.new()
	sign.position = pos
	sign.text = message
	sign.add_theme_font_size_override("font_size",22)
	sign.add_theme_color_override("font_color",Color.WHITE)
	sign.add_theme_color_override("font_outline_color",Color("#17202c"))
	sign.add_theme_constant_override("outline_size",6)
	sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign.z_index = 5
	add_child(sign)
	return sign

func decor_rect(pos: Vector2, size: Vector2, tint: Color, depth: int = -5):
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = tint
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.z_index = depth
	add_child(r)

func landscape_poly(points: PackedVector2Array, tint: Color, depth: int):
	var poly := Polygon2D.new()
	poly.polygon = points
	poly.color = tint
	poly.z_index = depth
	add_child(poly)

func decorate_landscape():
	var forest := level == 0
	decor_rect(Vector2.ZERO,Vector2(world_width,900),Color("#92b68a") if forest else Color("#b5d2e8"),-20)
	for x in range(-200,world_width+400,650):
		if not forest:
			landscape_poly(PackedVector2Array([Vector2(x,820),Vector2(x+320,180),Vector2(x+650,820)]),Color("#829bb4"),-17)
			landscape_poly(PackedVector2Array([Vector2(x+320,180),Vector2(x+210,400),Vector2(x+430,400)]),Color("#f0f5fa"),-16)
	for x in range(180,world_width,390):
		var h := float(260+posmod(x,120))
		decor_rect(Vector2(x-15,820-h),Vector2(30,h),Color("#72543b") if forest else Color("#64758a"),-12)
		if forest:
			decor_rect(Vector2(x-85,820-h-65),Vector2(170,130),Color("#487b43"),-11)
			decor_rect(Vector2(x-55,820-h-95),Vector2(110,50),Color("#487b43"),-11)
		else:
			landscape_poly(PackedVector2Array([Vector2(x,820-h-100),Vector2(x-90,820-h+100),Vector2(x+90,820-h+100)]),Color("#486c68"),-11)
			landscape_poly(PackedVector2Array([Vector2(x,820-h-100),Vector2(x-40,820-h-12),Vector2(x+40,820-h-12)]),Color("#f0f5fa"),-10)
	if forest:
		for x in [900,2700,3900]:
			block(Vector2(x,180),Vector2(36,260),Color("#634a36"))
			block(Vector2(x,640),Vector2(36,220),Color("#634a36"))
	else:
		decor_rect(Vector2(0,860),Vector2(world_width,40),Color("#7bb6d5"),-1)

func fire_magic():
	var target: Area2D = null
	var distance := 650.0
	for data in enemies:
		var e: Area2D = data.node
		if not is_instance_valid(e) or e.is_queued_for_deletion(): continue
		var d: float = player.position.distance_to(e.position)
		if d < distance:
			distance = d
			target = e
	if hp > 0 and player.position.distance_to(boss.position) < distance:
		target = boss
	if target == null: return
	attack_wait = 0.65
	var orb := Polygon2D.new()
	orb.polygon = PackedVector2Array([Vector2(-9,0),Vector2(0,-9),Vector2(9,0),Vector2(0,9)])
	orb.color = Color("#b8ff77")
	orb.position = player.position
	add_child(orb)
	var tween := create_tween()
	tween.tween_property(orb,"position",target.position,0.22)
	await tween.finished
	if is_instance_valid(orb): orb.queue_free()
	if not is_instance_valid(target) or target.is_queued_for_deletion(): return
	if target == boss:
		hp = maxi(0,hp-1)
		if hp == 0:
			boss.hide()
			boss.set_deferred("monitoring",false)
	else:
		for i in range(enemies.size()-1,-1,-1):
			if enemies[i].node == target:
				enemies[i].hp -= 1
				if enemies[i].hp <= 0:
					enemies.remove_at(i)
					target.queue_free()
				break

func set_paused(value: bool):
	get_tree().paused = value
	pause_panel.visible = value

func build_pause_menu(layer: CanvasLayer):
	var options := Button.new()
	options.text = "OPTIONS"
	options.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	options.offset_left = -130
	options.offset_right = -16
	options.offset_top = 42
	options.offset_bottom = 80
	layer.add_child(options)
	options.pressed.connect(func():
		if not finished and not intro_active: set_paused(true))
	var overlay := ColorRect.new()
	overlay.color = Color(0.035,0.06,0.055,0.94)
	layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_panel = overlay
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size = Vector2(300,0)
	stack.add_theme_constant_override("separation",14)
	center.add_child(stack)
	var heading := Label.new()
	heading.text = "CHAOS JOURNEY\nPAUSED"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size",30)
	heading.add_theme_color_override("font_color",Color("#b9e28b"))
	stack.add_child(heading)
	for title in ["Resume","Restart Level","Main Menu"]:
		var b := Button.new()
		b.text = title
		b.custom_minimum_size = Vector2(300,52)
		b.add_theme_font_size_override("font_size",22)
		stack.add_child(b)
		match title:
			"Resume": b.pressed.connect(func(): set_paused(false))
			"Restart Level": b.pressed.connect(func():
				set_paused(false)
				deaths = 0
				call_deferred("build_level"))
			"Main Menu": b.pressed.connect(func():
				set_paused(false)
				get_tree().call_deferred("change_scene_to_file","res://v2_menu.tscn"))
	overlay.hide()

func spawn_coin(pos: Vector2):
	var coin := zone(pos,Vector2(46,52),Color(0,0,0,0))
	var disc := Polygon2D.new()
	var points := PackedVector2Array()
	for i in range(16):
		points.append(Vector2(cos(TAU*i/16.0)*20,sin(TAU*i/16.0)*24))
	disc.polygon = points
	disc.color = Color("#e9aa21")
	disc.z_index = 4
	coin.add_child(disc)
	var inner := Polygon2D.new()
	inner.polygon = points
	inner.scale = Vector2(0.65,0.75)
	inner.color = Color("#ffe578")
	inner.z_index = 5
	coin.add_child(inner)
	coin.body_entered.connect(func(body):
		if body != player or dying or finished or coin.has_meta("collected"): return
		coin.set_meta("collected",true)
		coins += 1
		coin.queue_free())

func build_victory_menu(layer: CanvasLayer):
	var overlay := ColorRect.new()
	overlay.color = Color("#172a38")
	layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	victory_panel = overlay
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",24)
	center.add_child(stack)
	var message := Label.new()
	message.text = "You have managed to beat this game.\n\nbe honest how many times did you die XD\n\nBuuuuuuuuuuuuuuut...\n\nStay tuned for further update\nand please vote our game ;-;"
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size",30)
	stack.add_child(message)
	var close := Button.new()
	close.text = "Closed"
	close.custom_minimum_size = Vector2(240,54)
	close.pressed.connect(func():
		get_tree().paused = false
		get_tree().call_deferred("change_scene_to_file","res://v2_menu.tscn"))
	stack.add_child(close)
	overlay.hide()

func show_intro(layer: CanvasLayer):
	intro_active = true
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	var screen := ColorRect.new()
	screen.color = Color.BLACK
	layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "Find the 6 coins and you shall gain access to a new world"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",32)
	screen.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().create_timer(2.0).timeout
	var fade := create_tween()
	fade.tween_property(screen,"modulate:a",0.0,0.6)
	await fade.finished
	screen.queue_free()
	intro_active = false
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
