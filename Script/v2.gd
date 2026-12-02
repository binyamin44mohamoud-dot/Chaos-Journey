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
var pause_panel: Control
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
	attack_wait = 0.0
	finished = false
	hp = 5 if level == 0 else 8
	dying = false
	world_width = 5200 if level == 0 else 2400
	checkpoint = Vector2(120,420)
	var tint := Color("#65452e") if level == 0 else Color("#52677d")
	decorate_landscape()
	var gap_start := 1850 if level == 0 else 650
	var gap_end := gap_start + (520 if level == 0 else 680)
	block(Vector2(gap_start/2.0,850),Vector2(gap_start,60),tint)
	block(Vector2((gap_end+world_width)/2.0,850),Vector2(world_width-gap_end,60),tint)
	for i in range(3 if level == 0 else 4):
		var top := float(755-i%2*65)
		var width := 115.0 if level == 0 else 85.0
		var x := gap_start+95+i*165
		block(Vector2(x,(top+900)/2),Vector2(width,900-top),tint)
		block(Vector2(x,top),Vector2(width+12,16),tint.lightened(0.2))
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
		if x > world_width-900: continue
		var height := float(70+i%3*40)
		block(Vector2(x,820-height/2),Vector2(210,height),tint)
		block(Vector2(x,820-height),Vector2(230,18),tint.lightened(0.22))
		var roof_height := float(90+i%2*65)
		block(Vector2(x+120,60+roof_height/2),Vector2(250,roof_height),tint)
		block(Vector2(x+120,60+roof_height),Vector2(270,16),tint.lightened(0.22))
		for j in range(3):
			decor_rect(Vector2(x-80+j*65,825-height),Vector2(32,9),Color("#b8e879") if level == 0 else Color("#b7e8ff"),1)
	checkpoint = Vector2(120,720)
	player = preload("res://player.tscn").instantiate()
	player.position = checkpoint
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
	build_pause_menu(layer)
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
			set_paused(not get_tree().paused)
		elif event.keycode == KEY_R and not get_tree().paused:
			respawn()

func _process(delta):
	if get_tree().paused or not is_instance_valid(player): return
	if player.position.y > 940 or player.position.y < -120:
		respawn()
		return
	var t := Time.get_ticks_msec()/1000.0
	for data in enemies:
		var e: Area2D = data.node
		var target: float = data.origin + sin(t*1.6+data.phase)*100
		if abs(player.position.x-e.position.x)<(220 if level == 0 else 320):
			target = player.position.x
		e.position.x = move_toward(e.position.x,target,(125.0 + 85.0 * level + 70.0 * data.origin / world_width)*delta)
		e.get_node("AnimatedSprite2D").flip_h = target < e.position.x
	player.gravity_locked = hp > 0 and player.position.x > world_width-850
	attack_wait = maxf(0.0,attack_wait-delta)
	if hp > 0:
		boss.position.x = world_width-380+sin(t*(1.6+level*0.8))* (140+level*35)
		boss.get_node("AnimatedSprite2D").flip_h = cos(t*1.4)<0
	if (Input.is_physical_key_pressed(KEY_X) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) and attack_wait == 0:
		fire_magic()
	last_gravity = player.gravity_direction
	hud.text = "A / D: Move | Space: Jump | E: Gravity | X / LMB: Attack | R: Respawn | Esc: Pause"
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
	decor_rect(Vector2.ZERO,Vector2(world_width,900),Color("#8dbb83") if forest else Color("#9ebbd5"),-20)
	for i in range(12):
		decor_rect(Vector2(0,i*75),Vector2(world_width,75),Color("#b7d6a0").lerp(Color("#416c55"),i/12.0) if forest else Color("#dcecf8").lerp(Color("#718fae"),i/12.0),-19)
	for x in range(-500,world_width+700,440):
		var peak := float(160+posmod(x,310))
		landscape_poly(PackedVector2Array([Vector2(x,820),Vector2(x+300,peak),Vector2(x+680,820)]),Color("#648b68") if forest else Color("#718da9"),-17)
		if not forest:
			landscape_poly(PackedVector2Array([Vector2(x+300,peak),Vector2(x+180,peak+(820-peak)*0.4),Vector2(x+280,peak+(820-peak)*0.28),Vector2(x+350,peak+(820-peak)*0.38),Vector2(x+452,peak+(820-peak)*0.4)]),Color("#e4f1fa"),-16)
	for x in range(70,world_width,175):
		var h := float(240+posmod(x*7,220))
		var base := Vector2(x,820)
		decor_rect(base-Vector2(12,h),Vector2(24,h),Color("#594936") if forest else Color("#506477"),-12)
		if forest:
			for j in range(3):
				var center := base-Vector2(0,h-j*55)
				landscape_poly(PackedVector2Array([center+Vector2(-90,30),center+Vector2(-55,-55),center+Vector2(25,-75),center+Vector2(90,-20),center+Vector2(65,55),center+Vector2(-50,65)]),Color("#326748").lightened(j*0.06),-11)
		else:
			for j in range(3):
				var y := 820-h+j*85
				var w := 55+j*24
				landscape_poly(PackedVector2Array([Vector2(x,y-60),Vector2(x-w,y+75),Vector2(x+w,y+75)]),Color("#35596b"),-11)
				landscape_poly(PackedVector2Array([Vector2(x,y-60),Vector2(x-w*0.55,y+14),Vector2(x,y),Vector2(x+w*0.55,y+14)]),Color("#dcecf6"),-10)
	for x in range(30,world_width,95):
		var y := float(100+posmod(x*13,640))
		decor_rect(Vector2(x,y),Vector2(4,4) if forest else Vector2(6,6),Color(0.9,1,0.65,0.65) if forest else Color(1,1,1,0.65),-7)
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
	options.pressed.connect(func(): set_paused(true))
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
	heading.text = "CHAOS JOURNEY 2\nPAUSED"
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
