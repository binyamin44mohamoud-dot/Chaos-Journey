extends Node2D

var player
var timer_label: Label
var timer_fraction := 0.0
var level := 0
var campaign := 1
var boss_clock := 0.0
var boss_warning: Polygon2D
var shots: Array[Dictionary] = []
var deaths := 0
var checkpoint := Vector2(120, 420)
var checkpoint_gravity := 1
var pending_checkpoint: Area2D
var checkpoint_progress := 0.0
var respawn_grace := 0.0
var checkpoint_zones: Array[Area2D] = []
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
var flies := 0
var coins := 0
var reward_coin_sign: Label
const FLY_GOAL := 12
var door_block: StaticBody2D
var door_handle: ColorRect
var intro_active := false
var secret_layout: Node2D
var in_secret := false
var coin_sign: Label
var exit_portal: Area2D
var victory_panel: Control
var dying := false
var world_width := 6240
const MAP_STRETCH := Vector2(1.2,0.85)
var solid_bounds: Array[Rect2] = []
var attack_wait := 0.0
var player_started := false
var spawn_position := Vector2.ZERO

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	campaign = int(get_tree().get_meta("campaign",1))
	level = clampi(int(get_tree().get_meta("selected_map",0)),0,1)
	get_tree().set_meta("selected_map",0)
	coins = int(get_tree().get_meta("retained_coins",0))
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
	solid_bounds.append(Rect2(pos-size/2,size))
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
	checkpoint_zones.clear()
	pending_checkpoint = null
	checkpoint_progress = 0.0
	respawn_grace = 0.0
	checkpoint_gravity = 1
	shots.clear()
	boss_clock = 0.0
	boss_warning = null
	flies = 0
	in_secret = false
	player_started = false
	attack_wait = 0.0
	finished = false
	hp = 5 if level == 0 else 8
	dying = false
	world_width = 6240 if level == 0 else 2880
	checkpoint = Vector2(120,420)
	play_background_music(["forest","frozen","grass","desert"][(campaign-1)*2+level])
	var paths := ["res://forest_world_editable.tscn","res://ice_world_editable.tscn"] if campaign == 1 else ["res://grass_world_editable.tscn","res://desert_world_editable.tscn"]
	var layout: Node2D = load(paths[level]).instantiate()
	var dark := layout.get_node_or_null("Hazards/DarkSpikeBackground") as CanvasItem
	if dark != null: dark.hide()
	resize_map(layout)
	add_child(layout)
	secret_layout = layout
	if campaign == 2 and level == 0:
		var passage := layout.get_node_or_null("HiddenPassage") as Node2D
		if passage != null:
			# A false solid block: only its bottom has collision.
			passage.position = Vector2(312,125)
			var shell := Polygon2D.new()
			shell.name = "SecretPassageCover"
			shell.position = passage.position
			shell.polygon = PackedVector2Array([Vector2(-145,-76),Vector2(145,-76),Vector2(145,65),Vector2(-145,65)])
			shell.color = Color("#65452e")
			shell.z_index = 8
			layout.add_child(shell)
			var edge := Polygon2D.new()
			edge.polygon = PackedVector2Array([Vector2(-145,59),Vector2(145,59),Vector2(145,65),Vector2(-145,65)])
			edge.color = Color("#83c653")
			shell.add_child(edge)
			var bottom := StaticBody2D.new()
			bottom.position = passage.position + Vector2(0,65)
			rectangle(bottom,Vector2(290,12),Color("#65452e"))
			layout.add_child(bottom)
			var hint := Label.new()
			hint.text = "Some secrets lie beneath...\n\"F\" to pay respects."
			hint.position = passage.position + Vector2(-120,-24)
			hint.hide()
			hint.set_meta("secret_hint",true)
			hint.size = Vector2(240,48)
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var cursive := SystemFont.new()
			cursive.font_names = PackedStringArray(["Segoe Script","Lucida Handwriting","Brush Script MT","Comic Sans MS"])
			cursive.font_italic = true
			hint.add_theme_font_override("font",cursive)
			hint.add_theme_font_size_override("font_size",18)
			hint.add_theme_color_override("font_color",Color("#fff1b5"))
			hint.add_theme_color_override("font_outline_color",Color("#241b12"))
			hint.add_theme_constant_override("outline_size",4)
			hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hint.z_index = 10
			layout.add_child(hint)
	extend_world(layout)
	var ceiling_hazard: Area2D = layout.get_node("Hazards/CeilingHazard")
	ceiling_hazard.body_entered.connect(func(body):
		if body == player: respawn())
	var pit: Area2D = layout.get_node("Hazards/Pit")
	pit.body_entered.connect(func(body):
		if body == player: respawn())
	var surprise: Area2D = layout.get_node("Hazards/Surprise")
	style_trap(surprise)
	surprise.body_entered.connect(func(body):
		if body == player and not surprise.has_meta("used"):
			surprise.set_meta("used",true)
			await get_tree().create_timer(0.08,false).timeout
			if is_instance_valid(surprise):
				set_trap_active(surprise,true)
				if surprise.overlaps_body(player): respawn()
				await get_tree().create_timer(1.0,false).timeout
				if is_instance_valid(surprise): surprise.queue_free())
	checkpoint = layout.get_node("PlayerSpawn").position
	player = preload("res://player.tscn").instantiate()
	player.position = checkpoint
	spawn_position = checkpoint
	player.gravity_locked = false
	player.scale = Vector2.ONE * 0.48
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	var camera := Camera2D.new()
	camera.zoom = Vector2(0.92,0.92)
	camera.limit_left = 0
	camera.limit_right = world_width
	camera.limit_top = 0
	camera.limit_bottom = 765
	player.add_child(camera)
	for node in layout.get_node("Checkpoints").get_children():
		if node is Area2D:
			checkpoint_zones.append(node)
			add_checkpoint_flag(node)
	var i := -1
	for enemy in layout.get_node("Enemies").get_children():
		if enemy.name == "Boss": continue
		i += 1
		var e: Area2D = enemy
		if not ground_enemy(e,27.5):
			e.queue_free()
			continue
		var near_checkpoint := false
		for save in checkpoint_zones:
			if absf(e.position.x-save.position.x) < 300: near_checkpoint = true
		if near_checkpoint:
			e.queue_free()
			continue
		add_slime(e, i)
		enemies.append({"node":e,"origin":e.position.x,"phase":float(i),"hp":1 if level == 0 and i < 4 else 2})
		e.body_entered.connect(func(body):
			if body == player and player_started: respawn())
	boss = layout.get_node("Enemies/Boss")
	ground_enemy(boss,55.0)
	boss.set_meta("origin",boss.position.x)
	add_slime(boss, level, true)
	install_boss_frames()
	boss.body_entered.connect(func(body):
		if body == player and hp > 0 and player_started: respawn())
	for coin in layout.get_node("Collectibles").get_children():
		style_fly(coin)
		coin.body_entered.connect(func(body):
			if body != player or dying or finished or coin.has_meta("collected"): return
			coin.set_meta("collected",true)
			flies += 1
			coin.queue_free())
	exit_portal = layout.get_node("Teleport/Portal")
	layout.get_node("Teleport/CoinCounter").hide()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(16,12)
	hud.add_theme_color_override("font_color",Color("#fff36a"))
	hud.add_theme_color_override("font_outline_color",Color.BLACK)
	hud.add_theme_constant_override("outline_size",4)
	layer.add_child(hud)
	timer_label = Label.new()
	timer_label.position = Vector2(16,42)
	timer_label.add_theme_font_size_override("font_size",24)
	timer_label.add_theme_color_override("font_outline_color",Color.BLACK)
	timer_label.add_theme_constant_override("outline_size",5)
	layer.add_child(timer_label)
	death_counter = Label.new()
	death_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	death_counter.add_theme_font_size_override("font_size",24)
	death_counter.add_theme_color_override("font_color",Color("#ff3838"))
	death_counter.add_theme_color_override("font_outline_color",Color.BLACK)
	death_counter.add_theme_constant_override("outline_size",5)
	death_counter.text = "Deaths: %d / 5" % deaths
	layer.add_child(death_counter)
	death_counter.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	death_counter.offset_left = -230
	death_counter.offset_right = -16
	death_counter.offset_top = 38
	death_counter.offset_bottom = 70
	coin_sign = Label.new()
	coin_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	coin_sign.add_theme_font_size_override("font_size",22)
	coin_sign.add_theme_color_override("font_color",Color("#9fffee"))
	coin_sign.add_theme_color_override("font_outline_color",Color.BLACK)
	coin_sign.add_theme_constant_override("outline_size",5)

	coin_sign.text = "Flies caught: 0 / 12"
	layer.add_child(coin_sign)
	coin_sign.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	coin_sign.offset_left = 16
	coin_sign.offset_right = 260
	coin_sign.offset_top = -42
	coin_sign.offset_bottom = -12
	reward_coin_sign = Label.new()
	reward_coin_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reward_coin_sign.add_theme_font_size_override("font_size",28)
	reward_coin_sign.add_theme_color_override("font_color",Color("#ffe34f"))
	reward_coin_sign.add_theme_color_override("font_outline_color",Color.BLACK)
	reward_coin_sign.add_theme_constant_override("outline_size",7)
	reward_coin_sign.text = "Coins: %d" % coins
	layer.add_child(reward_coin_sign)
	reward_coin_sign.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	reward_coin_sign.offset_left = -220
	reward_coin_sign.offset_right = -16
	reward_coin_sign.offset_top = -42
	reward_coin_sign.offset_bottom = -12
	death_overlay = ColorRect.new()
	death_overlay.color = Color(0.12,0.04,0.04,1.0)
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

func respawn(cost: int = 1, reason: String = "You died XD", force: bool = false):
	if dying or finished or respawn_grace > 0.0: return
	pending_checkpoint = null
	boss_clock = 0.0
	if is_instance_valid(boss_warning): boss_warning.queue_free()
	boss_warning = null
	player.set_meta("reverse_until",0)
	if in_secret: leave_secret()
	dying = true
	player_started = false
	spawn_position = checkpoint
	deaths = mini(5,deaths+cost)
	death_counter.text = "Deaths: %d / 5" % deaths
	if deaths >= 4: death_counter.add_theme_color_override("font_color",Color("#ffcc00"))
	var lives_left := maxi(0,5-deaths)
	death_message.text = "%s\n%d %s remaining" % [reason,lives_left, "life" if lives_left == 1 else "lives"]
	death_overlay.modulate.a = 0.0
	death_overlay.show()
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	var death_fade := create_tween()
	death_fade.tween_property(death_overlay,"modulate:a",1.0,3.0)
	await death_fade.finished
	await get_tree().create_timer(0.5,false).timeout
	death_overlay.hide()
	if deaths >= 5:
		get_tree().set_meta("campaign",campaign)
		get_tree().set_meta("selected_map",level)
		get_tree().call_deferred("change_scene_to_file","res://v2_death.tscn")
		return
	player.gravity_locked = false
	player.gravity_direction = checkpoint_gravity
	player.up_direction = Vector2.UP * checkpoint_gravity
	player.get_node("AnimatedSprite2D").flip_v = checkpoint_gravity == -1
	player.set_deferred("position",checkpoint)
	player.velocity = Vector2.ZERO
	player.cooldown = 0.0
	player.sync_gravity_visuals()
	respawn_grace = 1.0
	await get_tree().physics_frame
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
	dying = false

func _input(event):
	if finished or intro_active: return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F and not dying and not get_tree().paused and level == 0 and campaign == 2:
			if in_secret:
				if player.position.distance_to(secret_layout.get_node("SecretRoom/Return").global_position) < 100: leave_secret()
			elif player.position.distance_to(secret_layout.get_node("HiddenPassage").position) < 85:
				enter_secret()
		elif event.keycode == KEY_ESCAPE and not dying:
			set_paused(not get_tree().paused)
		elif event.keycode == KEY_R and not get_tree().paused:
			respawn(1,"You died XD",true)

func update_gravity_patches():
	if get_tree().paused or dying or finished or intro_active or in_secret or not is_instance_valid(player): return
	for child in get_children():
		if not child is Area2D or not child.has_meta("gravity_patch_direction"): continue
		var patch := child as Area2D
		var direction := int(patch.get_meta("gravity_patch_direction"))
		# Ceiling patches retain their original one-shot trap behaviour.
		if direction == 1 and patch.position.y <= 100.0: continue
		if player.gravity_locked or player.gravity_direction == direction: continue
		if patch.overlaps_body(player):
			player.gravity_direction = direction
			player.up_direction = Vector2.UP * direction
			player.velocity.y = 100.0 * direction
			player.cooldown = 0.35
			player.floor_snap_length = 0.0
			player.sync_gravity_visuals()

func _process(delta):
	if not finished and not intro_active and is_instance_valid(player):
		timer_fraction += delta*1000.0
		var elapsed := int(timer_fraction)
		timer_fraction -= elapsed
		Rankings.map_ms += elapsed
		if Rankings.full_run: Rankings.total_ms += elapsed
		if is_instance_valid(timer_label): timer_label.text = "Time: "+Rankings.format_time(Rankings.map_ms)
	if get_tree().paused or dying or finished or intro_active or not is_instance_valid(player): return
	if campaign == 2 and level == 0:
		var passage := secret_layout.get_node_or_null("HiddenPassage") as Node2D
		if passage != null:
			for child in secret_layout.get_children():
				if child.has_meta("secret_hint"): child.visible = absf(player.position.x-passage.position.x) < 130 and player.position.y > passage.position.y-76 and player.position.y < passage.position.y+65
			var cover := secret_layout.get_node_or_null("SecretPassageCover") as Polygon2D
			if cover != null:
				var inside := absf(player.position.x-passage.position.x) < 145 and absf(player.position.y-passage.position.y) < 65
				cover.modulate.a = 0.22 if inside or in_secret else 1.0
	if in_secret:
		if player.position.y > 1300 or player.position.y < 850: leave_secret()
		return
	coin_sign.text = "Flies caught: %d / %d" % [flies,FLY_GOAL]
	reward_coin_sign.text = "Coins: %d" % coins
	if flies >= FLY_GOAL and hp == 0 and is_instance_valid(door_block) and not door_block.has_meta("unlocked"):
		door_block.set_meta("unlocked",true)
		var lock_shape := door_block.get_child(0) as CollisionShape2D
		if lock_shape != null: lock_shape.set_deferred("disabled",true)
		var panel := door_block.get_node("Polygon2D") as Polygon2D
		panel.color = Color("#36784d")
		if is_instance_valid(door_handle): door_handle.color = Color("#aaff99")
	if flies >= FLY_GOAL and hp == 0 and exit_portal.overlaps_body(player):
		finished = true
		call_deferred("celebrate_world")
		return
	if player.position.y > 805 or player.position.y < -120:
		respawn(1,"You died XD",true)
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
		for save in checkpoint_zones:
			if absf(target-save.position.x) < 220:
				target = save.position.x + (220.0 if data.origin > save.position.x else -220.0)
		var next_x := move_toward(e.position.x,target,(125.0 + 85.0 * level + 70.0 * data.origin / world_width)*delta)
		e.position.x = safe_enemy_x(e,next_x,27.5)
		e.get_node("AnimatedSprite2D").flip_h = target < e.position.x
	player.gravity_locked = hp > 0 and player.position.x > world_width-1050 and not (campaign == 2 and level == 0)
	attack_wait = maxf(0.0,attack_wait-delta)
	if hp > 0 and player_started and not dying:
		update_boss_attack(delta)
		var previous_boss_x := boss.position.x
		boss.position.x = safe_enemy_x(boss,float(boss.get_meta("origin",world_width-520))+sin(t*(1.6+level*0.8))* (140+level*35),55.0)
		if absf(boss.position.x-previous_boss_x) > 0.1:
			boss.get_node("AnimatedSprite2D").flip_h = boss.position.x < previous_boss_x
		if not boss.has_meta("strike_until") or Time.get_ticks_msec() >= int(boss.get_meta("strike_until")):
			boss_animation("charge" if is_instance_valid(boss_warning) else "move")
	if (Input.is_physical_key_pressed(KEY_X) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) and attack_wait == 0:
		fire_magic()
	if player_started and not dying:
		for data in enemies:
			if is_instance_valid(data.node) and data.node.overlaps_body(player):
				respawn()
				break
		if hp > 0 and boss.overlaps_body(player): respawn()
	last_gravity = player.gravity_direction
	hud.text = "A / D: Move | Space: Jump | E / RMB: Gravity | X / LMB: Aim & shoot | R: Respawn | Esc: Pause"
	if finished: hud.text = "YOU WIN! Deaths: %d" % deaths

func add_slime(area: Area2D, variant: int, large: bool = false):
	var colours: Array[String] = ["green","purple","red","blue"]
	var stage := (campaign-1)*2+level
	var colour_index := posmod(variant+stage,4)
	var path: String = "res://chaos-journey-/Asset/brackeys_platformer_assets/sprites/slime_"+colours[colour_index]+".png"
	var texture: Texture2D = null
	if ResourceLoader.exists(path): texture = load(path) as Texture2D
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default",8)
	for i in range(4):
		if texture != null and texture.get_width() == 96 and texture.get_height() == 24:
			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2(i*24,0,24,24)
			frames.add_frame("default",atlas)
		else:
			frames.add_frame("default",fallback_slime_frame(colour_index,i))
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * (7.0 if large else 3.0)
	if not large:
		sprite.offset = Vector2(0,27.5/3.0-10.0)
		sprite.z_index = 5
	sprite.name = "AnimatedSprite2D"
	area.add_child(sprite)
	for child in area.get_children():
		if child is Polygon2D: child.hide()
	sprite.play("default")

func fallback_slime_frame(colour_index: int, frame: int) -> ImageTexture:
	var palette := [Color("#70b83e"),Color("#a16ad5"),Color("#ef5275"),Color("#4399ef")]
	var base: Color = palette[colour_index]
	var image := Image.create(24,24,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var heights := [13,10,15,13]
	var h: int = heights[frame]
	for y in range(22-h,22):
		for x in range(2,22):
			var dx := float(x)-11.5
			var dy := float(21-y)/float(h)
			if dx*dx/100.0+dy*dy > 1.0: continue
			var tint := base
			if dx*dx/81.0+dy*dy > 0.85 or y == 21: tint = base.darkened(0.65)
			elif y >= 19: tint = base.darkened(0.25)
			image.set_pixel(x,y,tint)
	for x in [8,15]:
		for y in range(17,19):
			image.set_pixel(x,y,Color("#20252a"))
	image.set_pixel(8,23-h,base.lightened(0.55))
	return ImageTexture.create_from_image(image)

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
	var origin: Vector2 = player.position
	var direction: Vector2 = (get_global_mouse_position()-origin).normalized()
	if direction == Vector2.ZERO: return
	attack_wait = 0.45
	var orb := Polygon2D.new()
	orb.polygon = PackedVector2Array([Vector2(-14,0),Vector2(0,-14),Vector2(14,0),Vector2(0,14)])
	orb.color = Color("#ffea38")
	orb.z_index = 12
	orb.position = origin
	add_child(orb)
	shots.append({"orb":orb,"direction":direction,"remaining":300.0})

func _physics_process(delta: float):
	update_gravity_patches()
	if get_tree().paused or dying or finished or intro_active or in_secret: return
	respawn_grace = maxf(0.0,respawn_grace-delta)
	for save in checkpoint_zones:
		if save.position.x > checkpoint_progress and save.overlaps_body(player):
			pending_checkpoint = save
	# Refine the already saved position when the player reaches safe ground.
	if is_instance_valid(pending_checkpoint):
		if absf(player.position.x-pending_checkpoint.position.x) > 280:
			pending_checkpoint = null
		elif player.is_on_floor():
			for rock in solid_bounds:
				if player.position.x > rock.position.x+20 and player.position.x < rock.end.x-20:
					var surface := rock.position.y if player.gravity_direction == 1 else rock.end.y
					if absf(player.position.y-surface) < 90:
						checkpoint = player.position
						checkpoint_gravity = player.gravity_direction
						checkpoint_progress = pending_checkpoint.position.x
						var visual := pending_checkpoint.get_node_or_null("Polygon2D") as Polygon2D
						if visual != null: visual.color = Color(0.25,1.0,0.45,0.65)
						var flag := pending_checkpoint.get_node_or_null("CheckpointFlag/Banner") as Polygon2D
						if flag != null: flag.color = Color("#48e477")
						pending_checkpoint = null
						break
	update_shots(delta)

func update_shots(delta: float):
	for i in range(shots.size()-1,-1,-1):
		var shot: Dictionary = shots[i]
		var orb: Polygon2D = shot.orb
		var step: float = minf(shot.remaining,1000.0*delta)
		var end: Vector2 = orb.position + shot.direction*step
		var query := PhysicsRayQueryParameters2D.create(orb.position,end)
		query.collide_with_areas = true
		var excluded: Array[RID] = [player.get_rid()]
		for group in ["Collectibles","Hazards","Checkpoints","Teleport"]:
			for node in secret_layout.get_node(group).get_children():
				if node is Area2D: excluded.append(node.get_rid())
		query.exclude = excluded
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		# Extra parallel rays give the projectile a wider hitbox.
		var sideways: Vector2 = shot.direction.orthogonal()
		for offset in [-12.0,-6.0,6.0,12.0]:
			var shift: Vector2 = sideways * offset
			query.from = orb.position + shift
			query.to = end + shift
			var side_hit := get_world_2d().direct_space_state.intersect_ray(query)
			if not side_hit.is_empty():
				if hit.is_empty() or orb.position.distance_squared_to(side_hit.position) < orb.position.distance_squared_to(hit.position):
					hit = side_hit
		if not hit.is_empty():
			var target = hit.collider
			if target == boss and hp > 0:
				hp -= 1
				boss_animation("hurt")
				if hp == 0:
					if is_instance_valid(boss_warning): boss_warning.queue_free()
					if boss.get_node("AnimatedSprite2D").sprite_frames.has_animation("death"):
						boss_animation("death")
						var defeated := boss
						get_tree().create_timer(0.6).timeout.connect(func():
							if is_instance_valid(defeated): defeated.hide())
					else: boss.hide()
					boss.set_deferred("monitoring",false)
					boss.set_deferred("monitorable",false)
			else:
				for j in range(enemies.size()-1,-1,-1):
					if enemies[j].node == target:
						enemies[j].hp -= 1
						if enemies[j].hp <= 0:
							coins += 1
							get_tree().set_meta("retained_coins",coins)
							show_enemy_coin(target.position)
							enemies.remove_at(j)
							target.hide()
							target.set_deferred("monitoring",false)
							target.set_deferred("monitorable",false)
							target.set_deferred("collision_layer",0)
							target.set_deferred("collision_mask",0)
							target.queue_free()
						break
			orb.queue_free()
			shots.remove_at(i)
		else:
			orb.position = end
			shot.remaining -= step
			if shot.remaining <= 0:
				orb.queue_free()
				shots.remove_at(i)

func update_boss_attack(delta: float):
	var stage: int = clampi((campaign-1)*2+level,0,3)
	var arena_start := float(world_width-1050)
	if player.position.x < arena_start:
		boss_clock = 0.0
		if is_instance_valid(boss_warning): boss_warning.queue_free()
		boss_warning = null
		return
	var windup: float = [2.2,2.4,2.0,2.2][stage]
	var warning_time: float = [0.95,1.2,1.0,1.25][stage]
	var active_time: float = [0.25,0.22,1.5,1.1][stage]
	var tint: Color = [Color("#75b53b"),Color("#83e5ff"),Color("#b5ef38"),Color("#f2a84b")][stage]
	boss_clock += delta
	if boss_clock >= windup and not is_instance_valid(boss_warning):
		boss_warning = Polygon2D.new()
		var bounds := Rect2(player.position.x-95,0,190,697)
		match stage:
			1:
				var high_beam := randf() < 0.5
				boss_warning.set_meta("high_beam",high_beam)
				bounds = Rect2(arena_start,565 if high_beam else 662,1050,35)
			2: bounds = Rect2(arena_start,647,1050,50)
			3: bounds = Rect2(arena_start,672,1050,25)
		boss_warning.set_meta("bounds",bounds)
		boss_warning.set_meta("fired",false)
		boss_warning.set_meta("hit",false)
		boss_warning.color = Color(tint,0.55)
		boss_warning.z_index = 18
		var edge := Line2D.new()
		edge.name = "AttackOutline"
		edge.width = 7.0
		edge.default_color = Color("#26302a")
		edge.closed = true
		boss_warning.add_child(edge)
		add_child(boss_warning)
		set_boss_attack_rect(boss_warning,bounds)
		var warning_text := Label.new()
		warning_text.text = ["THORN DROP!","ICE BEAM!","FLOOR IS TOXIC!","SAND WAVE - JUMP!"][stage]
		if stage == 1:
			warning_text.text = "HIGH BEAM - STAY DOWN!" if bool(boss_warning.get_meta("high_beam",false)) else "LOW BEAM - JUMP!"
		warning_text.position = Vector2(clampf(player.position.x-100,arena_start,world_width-220),350)
		var warning_font := SystemFont.new()
		warning_font.font_weight = 700
		warning_text.add_theme_font_override("font",warning_font)
		warning_text.add_theme_font_size_override("font_size",30)
		warning_text.add_theme_color_override("font_outline_color",Color.BLACK)
		warning_text.add_theme_constant_override("outline_size",9)
		boss_warning.add_child(warning_text)
	if not is_instance_valid(boss_warning): return
	if stage == 1 and bool(boss_warning.get_meta("high_beam",false)):
		warning_time = 0.35
		active_time = 0.15
	var elapsed := boss_clock-windup-warning_time
	if elapsed < 0: return
	if not boss_warning.get_meta("fired"):
		boss_warning.set_meta("fired",true)
		boss.set_meta("strike_until",Time.get_ticks_msec()+670)
		boss_animation("attack")
		boss_warning.color = Color(tint,1.0)
		for child in boss_warning.get_children():
			if child is Label: child.queue_free()
	var bounds: Rect2 = boss_warning.get_meta("bounds")
	if stage == 3:
		var progress := clampf(elapsed/active_time,0.0,1.0)
		bounds = Rect2(lerpf(world_width,arena_start-80.0,progress),672,80,25)
	set_boss_attack_rect(boss_warning,bounds)
	if not boss_warning.get_meta("hit") and bounds.intersects(Rect2(player.position-Vector2(16,20),Vector2(32,40))):
		boss_warning.set_meta("hit",true)
		respawn(2)
		if not is_instance_valid(boss_warning): return
	if elapsed >= active_time:
		boss_warning.queue_free()
		boss_warning = null
		boss_clock = 0.0

func set_boss_attack_rect(visual: Polygon2D, bounds: Rect2):
	visual.polygon = PackedVector2Array([bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)])
	var edge := visual.get_node_or_null("AttackOutline") as Line2D
	if edge != null: edge.points = visual.polygon

func style_fly(coin: Node2D):
	for child in coin.get_children():
		if child is Polygon2D: child.hide()
	for i in range(3):
		var part := Polygon2D.new()
		var center := Vector2.ZERO if i == 0 else Vector2(-12 if i == 1 else 12,-10)
		var size := Vector2(8,13) if i == 0 else Vector2(12,7)
		var pts := PackedVector2Array()
		for j in range(12):
			pts.append(center+Vector2(cos(TAU*j/12.0)*size.x,sin(TAU*j/12.0)*size.y))
		part.polygon = pts
		part.color = Color("#242b35") if i == 0 else Color("#e4faff")
		part.z_index = 6 if i == 0 else 5
		coin.add_child(part)

func transition_world():
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var cover := ColorRect.new()
	cover.color = Color.BLACK
	layer.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.modulate.a = 0.0
	var label := Label.new()
	label.text = "Entering the Frozen Mountains..." if campaign == 1 else "Entering the Desert..."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",32)
	cover.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := create_tween()
	fade.tween_property(cover,"modulate:a",1.0,0.6)
	fade.tween_interval(1.4)
	await fade.finished
	level = 1
	build_level()

func set_paused(value: bool):
	get_tree().paused = value
	pause_panel.visible = value

func build_pause_menu(layer: CanvasLayer):
	var options := Button.new()
	options.text = "OPTIONS"
	options.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	options.offset_left = -130
	options.offset_right = -16
	options.offset_top = 88
	options.offset_bottom = 126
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
		flies += 1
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
	var secret_hint := Label.new()
	secret_hint.text = "bet u didnt find the secret , ill give u a hint, its on the 3rd level"
	secret_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	secret_hint.add_theme_font_size_override("font_size",20)
	secret_hint.add_theme_color_override("font_color",Color("#f5d56b"))
	overlay.add_child(secret_hint)
	secret_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	secret_hint.offset_top = -65
	secret_hint.offset_bottom = -20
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
	label.text = "Find the 12 flies and you shall gain access to a new world"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",32)
	screen.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().create_timer(3.5).timeout
	var fade := create_tween()
	fade.tween_property(screen,"modulate:a",0.0,0.6)
	await fade.finished
	screen.queue_free()
	intro_active = false
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)

func enter_secret():
	in_secret = true
	var cover := secret_layout.get_node_or_null("SecretPassageCover") as Polygon2D
	if cover != null: cover.modulate.a = 0.22
	player.gravity_direction = 1
	player.up_direction = Vector2.UP
	player.gravity_locked = true
	player.velocity = Vector2.ZERO
	player.position = secret_layout.get_node("SecretRoom/Entrance").global_position
	var camera: Camera2D = get_viewport().get_camera_2d()
	if not is_instance_valid(camera): return
	camera.limit_top = 870
	camera.limit_bottom = 1270
	camera.limit_left = 2760
	camera.limit_right = 3640
	camera.reset_smoothing()

func leave_secret():
	in_secret = false
	var cover := secret_layout.get_node_or_null("SecretPassageCover") as Polygon2D
	if cover != null: cover.modulate.a = 1.0
	player.gravity_locked = false
	player.velocity = Vector2.ZERO
	player.gravity_direction = 1
	player.up_direction = Vector2.UP
	player.sync_gravity_visuals()
	player.position = secret_layout.get_node("HiddenPassage").position + Vector2(180,0)
	var camera: Camera2D = get_viewport().get_camera_2d()
	if not is_instance_valid(camera): return
	camera.limit_top = 0
	camera.limit_bottom = 765
	camera.limit_left = 0
	camera.limit_right = world_width
	camera.reset_smoothing()

func install_boss_frames():
	var stage := (campaign-1)*2+level
	var frames := SpriteFrames.new()
	for anim in ["idle","move","charge","attack","hurt","death"]:
		frames.add_animation(anim)
		frames.set_animation_speed(anim,12)
		frames.set_animation_loop(anim,anim in ["idle","move","charge"])
		for i in range(8):
			frames.add_frame(anim,make_boss_frame(stage,anim,i))
	var sprite := boss.get_node("AnimatedSprite2D") as AnimatedSprite2D
	sprite.sprite_frames = frames
	sprite.material = null
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * 3.0
	sprite.offset = Vector2(0,55.0/3.0-16.0)
	for child in boss.get_children():
		if child is Polygon2D: child.hide()
	sprite.play("idle")

func make_boss_frame(stage: int, anim: String, frame: int) -> ImageTexture:
	var img := Image.create(48,48,false,Image.FORMAT_RGBA8)
	var base: Color = [Color("#51994b"),Color("#459ed5"),Color("#91b83e"),Color("#c98a40")][stage]
	var outline := Color("#26352c")
	var phase := sin(float(frame)*TAU/8.0)
	var height := 23 + roundi(phase*2.0)
	var width := 18 - roundi(phase)
	if anim == "charge":
		height = 19 - roundi(phase*2.0)
		width = 20
	elif anim == "attack":
		height = 29 - frame
		width = 16 + floori(frame/2.0)
	elif anim == "hurt":
		height = 19
		base = base.lightened(0.45)
	elif anim == "death":
		height = maxi(2,23-frame*3)
		width = 18 + floori(frame/2.0)
	if stage == 1: height += 2
	elif stage == 2: width += 2
	elif stage == 3: height -= 1
	var top := 39-height
	for y in range(top,40):
		var v := float(y-top)/float(height)
		var half := roundi(float(width)*sqrt(maxf(0.0,1.0-pow(1.0-v,2.0))))
		for x in range(24-half,25+half):
			if x < 0 or x >= 48: continue
			var edge := x <= 25-half or x >= 23+half or y >= 38 or y == top
			var shade := base.lightened(0.17) if v < 0.35 else (base.darkened(0.22) if v > 0.78 else base)
			img.set_pixel(x,y,outline if edge else shade)
	if anim != "death":
		img.fill_rect(Rect2i(15,top-7,18,7),outline)
		img.fill_rect(Rect2i(16,top-6,16,5),Color("#e6ac35"))
		for x in [16,23,30]:
			img.fill_rect(Rect2i(x,top-10,3,5),Color("#f7d65b"))
		img.fill_rect(Rect2i(23,top-5,3,3),Color("#a963d3"))
		var eye_y := top+floori(height/2.0)
		img.fill_rect(Rect2i(15,eye_y,4,4),outline)
		img.fill_rect(Rect2i(28,eye_y,4,4),outline)
		img.fill_rect(Rect2i(21,eye_y+6,6,3 if anim != "attack" else 6),outline)
		img.fill_rect(Rect2i(11,top+7,5,2),base.lightened(0.55))
		var accent: Color = [Color("#b3d77a"),Color("#c1efff"),Color("#e3dc75"),Color("#f1c477")][stage]
		for j in range(3):
			var x := 34+j*2
			var y := top+8+j*4
			if stage == 0:
				img.fill_rect(Rect2i(x,y,5,2),accent)
			elif stage == 1:
				img.fill_rect(Rect2i(x,y-3,3,7),accent)
			elif stage == 2:
				img.fill_rect(Rect2i(x,y,4,4),accent)
			else:
				img.fill_rect(Rect2i(x,y,5,2),accent)
				img.fill_rect(Rect2i(x,y+2,2,2),outline)
	return ImageTexture.create_from_image(img)

func boss_animation(anim: String):
	var sprite := boss.get_node("AnimatedSprite2D") as AnimatedSprite2D
	if not sprite.sprite_frames.has_animation(anim): return
	if sprite.animation == "hurt" and sprite.is_playing() and anim != "death" and anim != "hurt" and anim != "attack": return
	if sprite.animation != anim or not sprite.is_playing(): sprite.play(anim)

func resize_map(layout: Node2D):
	solid_bounds.clear()
	for group_name in ["Background","Platforms","Hazards","Collectibles","Enemies","Checkpoints","Teleport"]:
		for node in layout.get_node(group_name).get_children():
			if node is Label:
				node.position *= MAP_STRETCH
				continue
			if not node is Node2D: continue
			node.position *= MAP_STRETCH
			if group_name == "Enemies" or group_name == "Collectibles": continue
			if node is Polygon2D:
				var points: PackedVector2Array = node.polygon
				for i in range(points.size()): points[i] *= MAP_STRETCH
				node.polygon = points
			for child in node.get_children():
				if child is CollisionShape2D and child.shape is RectangleShape2D:
					child.shape = child.shape.duplicate()
					child.shape.size *= MAP_STRETCH
					if node is StaticBody2D:
						var size: Vector2 = child.shape.size
						solid_bounds.append(Rect2(node.position-size/2,size))
				elif child is Polygon2D:
					var points: PackedVector2Array = child.polygon
					for i in range(points.size()): points[i] *= MAP_STRETCH
					child.polygon = points
	layout.get_node("PlayerSpawn").position *= MAP_STRETCH
	var passage := layout.get_node_or_null("HiddenPassage") as Node2D
	if passage != null: passage.position *= MAP_STRETCH
	var hint := layout.get_node_or_null("PassageHint") as Polygon2D
	if hint != null:
		var points := hint.polygon
		for i in range(points.size()): points[i] *= MAP_STRETCH
		hint.polygon = points
	for enemy in layout.get_node("Enemies").get_children():
		var radius := 55.0 if enemy.name == "Boss" else 27.5
		for attempt in range(24):
			var blocked := false
			for rock in solid_bounds:
				if rock.intersects(Rect2(enemy.position-Vector2.ONE*radius,Vector2.ONE*radius*2)):
					blocked = true
					break
			if not blocked: break
			enemy.position.x += 35

func safe_enemy_x(enemy: Area2D, target: float, radius: float) -> float:
	var current := enemy.position.x
	for rock in solid_bounds:
		if enemy.position.y+radius <= rock.position.y or enemy.position.y-radius >= rock.end.y: continue
		if target > current and current <= rock.position.x-radius and target > rock.position.x-radius:
			target = minf(target,rock.position.x-radius-1)
		elif target < current and current >= rock.end.x+radius and target < rock.end.x+radius:
			target = maxf(target,rock.end.x+radius+1)
	if not has_enemy_ground(enemy,target,radius): return current
	return target

func extend_world(layout: Node2D):
	var old_width := world_width
	var stage := (campaign-1)*2+level
	var section_width := 780 if level == 0 else 1340
	world_width = old_width + section_width*6 + 2150
	var tint: Color = [Color("#65452e"),Color("#52677d"),Color("#6d5035"),Color("#b88648")][stage]
	var sky: Color = [Color("#92b68a"),Color("#b5d2e8"),Color("#b4d6a1"),Color("#f1d59b")][stage]
	var platforms := layout.get_node("Platforms")
	var wall := platforms.get_node("RightWall") as StaticBody2D
	wall.position.x = world_width
	solid_bounds.clear()
	decor_rect(Vector2(old_width,0),Vector2(world_width-old_width,765),sky,-20)
	# Retain roof over gravity puzzles and the boss, but leave selected escape gaps.
	var roof_cursor := float(old_width)
	for k in range(6):
		var roof_start := float(old_width+180+k*section_width)
		var hole := roof_start+section_width-215.0
		if (k+stage)%2 == 0 or (stage in [1,3] and k in [0,4]) or (stage == 2 and k == 3):
			block(Vector2((roof_cursor+hole)/2,34),Vector2(hole-roof_cursor,34),tint)
			var spike_x := roof_cursor+150.0
			while spike_x < hole-100.0:
				add_quick_trap(Vector2(spike_x,67),true)
				spike_x += 340.0
			roof_cursor = hole+180.0
	block(Vector2((roof_cursor+world_width)/2,34),Vector2(world_width-roof_cursor,34),tint)
	# Keep the final approach and boss arena clear.
	var last_spike_x := roof_cursor+150.0
	while last_spike_x < world_width-2200.0:
		add_quick_trap(Vector2(last_spike_x,67),true)
		last_spike_x += 340.0
	var cursor := float(old_width)
	var patterns := [[0,1,4,2,3,1],[3,4,1,2,4,3],[4,3,2,4,1,0],[1,2,4,3,0,1]]
	for n in range(6):
		var start := float(old_width+180+n*section_width)
		var pattern: int = patterns[stage][n]
		var gap := 80.0 if pattern == 4 else 105.0+stage*10.0
		var pit_x := start+section_width-100.0
		block(Vector2((cursor+pit_x)/2,722.5),Vector2(pit_x-cursor,51),tint)
		cursor = pit_x+gap
		var fly_pos := Vector2(start+110,600)
		match pattern:
			0:
				block(Vector2(start+60,675),Vector2(90,44),tint)
				block(Vector2(start+170,647),Vector2(90,100),tint)
				fly_pos = Vector2(start+170,554)
			1:
				block(Vector2(start+90,100),Vector2(115,98),tint)
				block(Vector2(start+220,130),Vector2(105,158),tint)
				fly_pos = Vector2(start+220,250)
				add_gravity_patch(Vector2(start+35,665),-1)
				if stage == 0:
					add_quick_trap(Vector2(start+260,681))
				add_gravity_patch(Vector2(start+300,80),1)
			2:
				var spacing := 45.0
				block(Vector2(start+85-spacing,660),Vector2(100,74),tint)
				block(Vector2(start+215+spacing,655),Vector2(85,84),tint)
				add_quick_trap(Vector2(start+153.75,681))
				fly_pos = Vector2(start+215+spacing,570)
			3:
				block(Vector2(start+65,615),Vector2(95,30),tint)
				block(Vector2(start+180,550),Vector2(105,30),tint)
				block(Vector2(start+290,615),Vector2(85,30),tint)
				fly_pos = Vector2(start+180,493)
		if pattern != 4:
			# Separate the initial challenge from the moving bridge and final trap.
			var bridge_x := start+430.0
			var extra_x := start+section_width-260.0
			if pattern == 0:
				add_trick_platform(Vector2(start+290,610),tint,0,true)
			elif pattern == 2 or pattern == 3:
				block(Vector2(bridge_x-115,610),Vector2(80,20),tint)
				add_trick_platform(Vector2(bridge_x,570),tint,1)
				block(Vector2(bridge_x+115,530),Vector2(80,20),tint)
			match (n+stage)%4:
				0:
					add_bounce_pad(Vector2(extra_x+75,684))
				1:
					add_quick_trap(Vector2(extra_x+85,681))
					add_trick_platform(Vector2(extra_x+85,590),tint,0)
				2:
					add_gravity_patch(Vector2(extra_x+75,665),-1)
				3:
					if pattern != 2 and pattern != 3:
						block(Vector2(start+305,620),Vector2(80,20),tint)
						add_trick_platform(Vector2(start+420,580),tint,1)
						block(Vector2(start+535,540),Vector2(80,20),tint)
			match (n+stage)%5:
				0: add_extra_surprise(Vector2(start+430,665),0)
				1: add_extra_surprise(Vector2(start+430,665),1)
				2: add_extra_surprise(Vector2(start+590,460),2)
				3: pass
				4: add_trick_platform(Vector2(start+430,100),tint,0)
		if (n+stage)%5 == 3:
			add_extra_surprise(Vector2(start+430,637),3)
		if n == 2 or n == 4:
			var mid_save := Area2D.new()
			mid_save.name = "ParkourCheckpoint%d" % n
			mid_save.position = Vector2(start+section_width-140,370)
			rectangle(mid_save,Vector2(44,650),Color(0.2,1,0.5,0.25))
			layout.get_node("Checkpoints").add_child(mid_save)
		if pattern != 4:
			# Alternate upper challenges instead of stacking every obstacle in one spot.
			if (n+stage)%3 == 1:
				block(Vector2(start+365,365),Vector2(36,170),tint)
				block(Vector2(start+245,440),Vector2(85,20),tint)
				block(Vector2(start+485,280),Vector2(85,20),tint)
			else:
				block(Vector2(start+260,150),Vector2(105,24),tint)
				block(Vector2(start+490,205),Vector2(95,24),tint)
				if (n+stage)%2 == 0:
					add_quick_trap(Vector2(start+260,178),true)
				else:
					add_trick_platform(Vector2(start+375,175),tint,2)
		else:
			block(Vector2(start+110,655),Vector2(140,24),tint)
			fly_pos = Vector2(start+110,600)
		if level == 1:
			# Spread the additional distance into a second, separate challenge.
			if stage in [1,3]:
				block(Vector2(start+710,205),Vector2(110,24),tint)
				block(Vector2(start+1050,300),Vector2(120,24),tint)
				if pattern != 4:
					add_trick_platform(Vector2(start+880,255),tint,1)
					block(Vector2(start+1160,450),Vector2(95,24),tint)
				else:
					block(Vector2(start+880,255),Vector2(110,24),tint)

			block(Vector2(start+760,650),Vector2(100,24),tint)
			if pattern != 4:
				add_trick_platform(Vector2(start+880,605),tint,1)
				block(Vector2(start+1010,560),Vector2(105,24),tint)
				if pattern == 1 or pattern == 2:
					add_quick_trap(Vector2(start+880,681))
			else:
				block(Vector2(start+970,650),Vector2(120,24),tint)
		var fly := Area2D.new()
		fly.name = "ExtraFly%d" % n
		fly.position = fly_pos
		rectangle(fly,Vector2(46,52),Color.TRANSPARENT)
		layout.get_node("Collectibles").add_child(fly)
		var enemy := Area2D.new()
		enemy.name = "ExtraSlime%d" % n
		enemy.position = Vector2(start+15,669)
		rectangle(enemy,Vector2(55,55),Color("#d86b65"))
		if pattern != 4:
			layout.get_node("Enemies").add_child(enemy)
		else:
			enemy.free()
		# Populate easier stretches without crowding checkpoint entrances.
		if pattern == 4 or pattern == 3:
			var guard := Area2D.new()
			guard.name = "EasyStretchSlime%d" % n
			guard.position = Vector2(start+320,669)
			rectangle(guard,Vector2(55,55),Color("#d86b65"))
			layout.get_node("Enemies").add_child(guard)
		if level == 1 and (pattern == 4 or pattern == 3):
			var second_guard := Area2D.new()
			second_guard.name = "FarStretchSlime%d" % n
			second_guard.position = Vector2(start+700,669)
			rectangle(second_guard,Vector2(55,55),Color("#d86b65"))
			layout.get_node("Enemies").add_child(second_guard)
	block(Vector2((cursor+world_width)/2,722.5),Vector2(world_width-cursor,51),tint)
	# Each world has a different final parkour challenge.
	var gate_start := float(world_width-2080)
	match stage:
		0:
			block(Vector2(gate_start+55,565),Vector2(42,264),tint)
			block(Vector2(gate_start+185,185),Vector2(42,268),tint)
			block(Vector2(gate_start+315,565),Vector2(42,264),tint)
			block(Vector2(gate_start+120,380),Vector2(85,22),tint)
			block(Vector2(gate_start+250,380),Vector2(85,22),tint)
		1:
			block(Vector2(gate_start+55,610),Vector2(110,24),tint)
			add_trick_platform(Vector2(gate_start+190,545),tint,1)
			block(Vector2(gate_start+330,480),Vector2(120,24),tint)
			block(Vector2(gate_start+480,550),Vector2(110,24),tint)
		2:
			block(Vector2(gate_start+100,380),Vector2(45,200),tint)
			block(Vector2(gate_start+240,565),Vector2(120,24),tint)
			block(Vector2(gate_start+260,210),Vector2(120,24),tint)
			block(Vector2(gate_start+430,380),Vector2(110,24),tint)
		3:
			block(Vector2(gate_start+65,540),Vector2(45,220),tint)
			block(Vector2(gate_start+210,170),Vector2(45,240),tint)
			add_trick_platform(Vector2(gate_start+340,380),tint,0)
			block(Vector2(gate_start+490,540),Vector2(100,24),tint)
	# Two optional surprise platforms, with the ordinary warning delay.
	add_trick_platform(Vector2(gate_start+620,610),tint,0)
	add_trick_platform(Vector2(gate_start+790,550),tint,2)
	var save := Area2D.new()
	save.name = "ExtensionCheckpoint"
	save.position = Vector2(old_width+100,370)
	rectangle(save,Vector2(40,650),Color(0.2,1,0.5,0.25))
	layout.get_node("Checkpoints").add_child(save)
	var boss_node := layout.get_node("Enemies/Boss") as Area2D
	boss_node.position = Vector2(world_width-520,642)
	var portal := layout.get_node("Teleport/Portal") as Area2D
	portal.position = Vector2(world_width-65,635)
	for child in portal.get_children():
		if child is Polygon2D: child.hide()
	door_block = StaticBody2D.new()
	door_block.position = Vector2(world_width-65,637)
	rectangle(door_block,Vector2(84,120),Color("#754522"))
	door_block.z_index = 4
	add_child(door_block)
	door_handle = ColorRect.new()
	door_handle.position = Vector2(world_width-92,637)
	door_handle.size = Vector2(8,8)
	door_handle.color = Color.GOLD
	door_handle.z_index = 5
	add_child(door_handle)
	for node in platforms.get_children():
		if node is StaticBody2D:
			var shape := node.get_node("CollisionShape2D") as CollisionShape2D
			var size: Vector2 = shape.shape.size
			solid_bounds.append(Rect2(node.position-size/2,size))
	if stage == 2:
		# Fill open grassland spaces without blocking existing routes.
		for x in range(420,6200,240):
			var y := float(570-posmod(int(x/240),3)*55)
			var candidate := Rect2(Vector2(x-65,y-10),Vector2(130,20))
			var clear := true
			for bounds in solid_bounds:
				if bounds.grow(65).intersects(candidate): clear = false
			if clear:
				block(Vector2(x,y),Vector2(130,20),tint)
		# Extra combat and deceptive shortcuts in the generated second half.
		for n in range(6):
			var start := float(old_width+180+n*section_width)
			for offset in [170,550]:
				var guard := Area2D.new()
				guard.name = "ExtraGrassGuard%d_%d" % [n,offset]
				guard.position = Vector2(start+offset,669)
				rectangle(guard,Vector2(55,55),Color("#d86b65"))
				layout.get_node("Enemies").add_child(guard)
			var trick_pos := Vector2(start+570,410)
			add_trick_platform(trick_pos,tint,0,n%2 == 0)
			add_extra_surprise(trick_pos+Vector2(0,-48),2)
			if n%2 == 0:
				add_quick_trap(Vector2(start+570,681))
			else:
				add_extra_surprise(Vector2(start+350,637),3)
	if stage == 3:
		build_desert_gauntlet(layout,tint,old_width,section_width)
	# Give enemies space away from the narrow opening and the pit.
	for enemy in layout.get_node("Enemies").get_children():
		if enemy.name == "Boss" or String(enemy.name).begins_with("Extra"): continue
		if enemy.position.x < 850 or absf(enemy.position.x-(1100 if level == 1 else 2600)) < 450:
			enemy.position.x = old_width+250+float(enemy.position.x)*0.08
			enemy.position.y = 669

# Desert-only opening: alternating gravity gates, false ledges and timed sand traps.
func build_desert_gauntlet(layout: Node2D, tint: Color, old_width: float, section_width: float):
	# Replace the old ice-crystal strip with a staggered desert crossing.
	var hazards := layout.get_node("Hazards")
	for child in hazards.get_children():
		if String(child.name).begins_with("Crystal"):
			child.hide()
			if child is Area2D: child.monitoring = false
	var long_hazard := hazards.get_node("CeilingHazard") as Area2D
	long_hazard.position = Vector2(2100,105)
	var long_shape := long_hazard.get_node("CollisionShape2D") as CollisionShape2D
	long_shape.shape = RectangleShape2D.new()
	long_shape.shape.size = Vector2(300,90)
	var long_art := long_hazard.get_node("Polygon2D") as Polygon2D
	long_art.polygon = PackedVector2Array([Vector2(-150,-45),Vector2(150,-45),Vector2(150,45),Vector2(-150,45)])
	style_trap(long_hazard)
	long_hazard.rotation = PI
	set_trap_active(long_hazard,true)
	for i in range(3):
		block(Vector2(820+i*160,260+i*65),Vector2(105,22),tint)
	add_trick_platform(Vector2(1300,455),tint,1)
	var gates := [Vector2(410,535),Vector2(1160,195),Vector2(1730,535),Vector2(2320,195)]
	for i in range(gates.size()):
		var pos: Vector2 = gates[i]
		block(pos,Vector2(46,310),tint)
		var upper := i%2 == 1
		add_quick_trap(Vector2(pos.x+100,67 if upper else 681),upper)
		add_trick_platform(Vector2(pos.x+150,340),tint,0,true)
	# Keep the original six flies, but put them on alternating routes.
	var fly_positions := [Vector2(180,620),Vector2(540,145),Vector2(1020,545),Vector2(1500,210),Vector2(2100,620),Vector2(2640,145)]
	for i in range(fly_positions.size()):
		var fly := layout.get_node_or_null("Collectibles/Coin%d" % (i+1)) as Area2D
		if fly != null: fly.position = fly_positions[i]
	add_extra_surprise(Vector2(800,350),2)
	add_extra_surprise(Vector2(1980,350),2)
	# The former decoy is the real exit, on an optional elevated ledge.
	var real_pos := Vector2(2510,310)
	block(Vector2(2510,385),Vector2(110,20),tint)
	var real_portal := layout.get_node("Teleport/Portal") as Area2D
	real_portal.position = real_pos
	var real_shape := real_portal.get_node("CollisionShape2D") as CollisionShape2D
	var door_shape := RectangleShape2D.new()
	door_shape.size = Vector2(84,120)
	real_shape.shape = door_shape
	door_block.position = real_pos
	door_handle.position = real_pos+Vector2(-27,0)
	add_extra_surprise(Vector2(world_width-65,637),4)
	# Two more demanding stretches before the midpoint; leave later sections alone.
	for n in range(2):
		var start := old_width+180+n*section_width
		block(Vector2(start+650,505),Vector2(42,380),tint)
		block(Vector2(start+1190,195),Vector2(42,290),tint)
		add_trick_platform(Vector2(start+650,285),tint,0,true)
		add_quick_trap(Vector2(start+575,681))
		add_quick_trap(Vector2(start+1130,67),true)
		add_extra_surprise(Vector2(start+650,225),2)
	# Guards occupy grounded stretches, subject to the usual safe-spawn checks.
	for i in range(4):
		var guard := Area2D.new()
		guard.name = "ExtraDesertGuard%d" % i
		guard.position = Vector2([570,1840,2180,2710][i],669)
		rectangle(guard,Vector2(55,55),Color("#d86b65"))
		layout.get_node("Enemies").add_child(guard)

func celebrate_world():
	var stage := (campaign-1)*2+level
	var completed_ms := Rankings.map_ms
	Rankings.record(stage,completed_ms)
	var full_ms := 0
	if Rankings.full_run and Rankings.next_stage == stage:
		Rankings.next_stage += 1
		if stage == 3:
			full_ms = Rankings.total_ms
			Rankings.record(4,full_ms)
	else: Rankings.full_run = false
	var progress := ConfigFile.new()
	progress.load("user://progress.cfg")
	var cleared := (campaign-1)*2+level+1
	var previous := int(progress.get_value("progress","cleared_maps",0))
	if bool(progress.get_value("progress","level2",false)): previous = maxi(previous,2)
	progress.set_value("progress","cleared_maps",maxi(previous,cleared))
	if cleared >= 2: progress.set_value("progress","level2",true)
	progress.save("user://progress.cfg")
	var restored := mini(2,deaths)
	deaths = maxi(0,deaths-2)
	death_counter.text = "Deaths: %d / 5" % deaths
	death_counter.add_theme_color_override("font_color",Color("#ff3838"))
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	var layer := CanvasLayer.new()
	layer.layer = 25
	add_child(layer)
	var cover := ColorRect.new()
	cover.color = Color(0.03,0.12,0.09,0.78)
	layer.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var message := Label.new()
	message.text = "WORLD CLEARED!\\nThe crown survives another adventure.\\n12 flies caught. Boss defeated.\\nNot bad for a frog XD".replace("\\n","\n")
	message.text += "\n+%d %s restored!" % [restored, "life" if restored == 1 else "lives"]
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size",36)
	cover.add_child(message)
	message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().create_timer(2.5).timeout
	message.hide()
	await Rankings.submission_panel(cover,stage,completed_ms,full_ms)
	Rankings.map_ms = 0
	layer.queue_free()
	if level == 0:
		transition_world()
	elif campaign == 1:
		get_tree().set_meta("level2_unlocked",true)
		if Rankings.full_run:
			campaign = 2
			level = 0
			build_level()
		else: get_tree().change_scene_to_file("res://v2_menu.tscn")
	else:
		victory_panel.show()

func add_quick_trap(pos: Vector2, upside_down: bool = false):
	var trap := zone(pos,Vector2(65,32),Color("#ffb52e"))
	style_trap(trap)
	if upside_down:
		shrink_spike_hitbox(trap,Vector2(0.75,0.70))
	if upside_down:
		trap.rotation = PI
		trap.set_meta("extended",false)
		var art := trap.get_node("TrapArt") as Node2D
		art.scale.y = 0.12 * (0.8 if campaign == 1 and level == 1 else 1.0)
		set_trap_active(trap,false)
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var timer := Timer.new()
		timer.one_shot = true
		trap.add_child(timer)
		timer.timeout.connect(func():
			if not is_instance_valid(trap): return
			set_trap_active(trap,false)
			art.scale.y = 0.35 * (0.8 if campaign == 1 and level == 1 else 1.0)
			await get_tree().create_timer(rng.randf_range(0.16,0.25),false).timeout
			if not is_instance_valid(trap): return
			art.scale.y = 0.8 if campaign == 1 and level == 1 else 1.0
			set_trap_active(trap,true)
			trap.set_meta("extended",true)
			if trap.overlaps_body(player): respawn()
			await get_tree().create_timer(rng.randf_range(0.65,1.05),false).timeout
			if not is_instance_valid(trap): return
			trap.set_meta("extended",false)
			set_trap_active(trap,false)
			art.scale.y = 0.12
			timer.start(rng.randf_range(0.35,1.25)))
		timer.start(rng.randf_range(0.1,1.6))
	else:
		set_trap_active(trap,true)
	trap.body_entered.connect(func(body):
		if body == player and (not upside_down or trap.get_meta("extended",false)): respawn())

func style_trap(trap: Area2D):
	var original := trap.get_node("Polygon2D") as Polygon2D
	original.hide()
	var bounds := Rect2(original.polygon[0],Vector2.ZERO)
	for point in original.polygon: bounds = bounds.expand(point)
	var art := Node2D.new()
	art.name = "TrapArt"
	trap.add_child(art)
	var base := Polygon2D.new()
	var w := bounds.size.x
	var h := bounds.size.y
	var x := bounds.position.x
	var y := bounds.end.y
	base.polygon = PackedVector2Array([Vector2(x,y-5),Vector2(x+w,y-5),Vector2(x+w,y),Vector2(x,y)])
	base.color = Color("#39733b") if level == 0 else Color("#567e99")
	if campaign == 2 and level == 1: base.color = Color("#387447")
	art.add_child(base)
	for i in range(5):
		var spike := Polygon2D.new()
		var left := x+w*i/5.0
		var width := w/5.0
		var height := h*(0.75 if i%2 == 0 else 1.0)
		if campaign == 2 and level == 1:
			var mid := left+width*0.5
			spike.polygon = PackedVector2Array([Vector2(mid-width*0.23,y-4),Vector2(mid-width*0.23,y-height*0.48),Vector2(left,y-height*0.48),Vector2(left,y-height*0.78),Vector2(left+width*0.18,y-height*0.78),Vector2(left+width*0.18,y-height*0.62),Vector2(mid-width*0.23,y-height*0.62),Vector2(mid-width*0.23,y-height),Vector2(mid+width*0.23,y-height),Vector2(mid+width*0.23,y-height*0.40),Vector2(left+width*0.82,y-height*0.40),Vector2(left+width*0.82,y-height*0.68),Vector2(left+width,y-height*0.68),Vector2(left+width,y-height*0.26),Vector2(mid+width*0.23,y-height*0.26),Vector2(mid+width*0.23,y-4)])
		elif level == 1 and campaign == 1:
			spike.polygon = PackedVector2Array([Vector2(left,y-4),Vector2(left+width*0.2,y-height*0.65),Vector2(left+width*0.65,y-height),Vector2(left+width,y-4)])
		else:
			spike.polygon = PackedVector2Array([Vector2(left,y-4),Vector2(left+width*0.25,y-height*0.55),Vector2(left+width*0.7,y-height),Vector2(left+width*0.65,y-height*0.35),Vector2(left+width,y-4)])
		spike.add_to_group("trap_tips")
		art.add_child(spike)
	if campaign == 1 and level == 1:
		art.scale = Vector2(0.85,0.80)
		shrink_spike_hitbox(trap,Vector2(0.85,0.80))
	set_trap_active(trap,false)

func set_trap_active(trap: Area2D, active: bool):
	var art := trap.get_node_or_null("TrapArt")
	if art == null: return
	for part in art.get_children():
		if not part.is_in_group("trap_tips"): continue
		part.color = Color("#ff3838") if active else Color("#ffbf49")
		if not active and campaign == 1 and level == 1:
			part.color = Color("#a6eaff")
		if not active and campaign == 2 and level == 0:
			part.color = Color("#e5ca52")
		if campaign == 2 and level == 1:
			part.color = Color("#a8ce49") if active else Color("#427b3b")

func has_enemy_ground(enemy: Area2D, x: float, radius: float) -> bool:
	var foot := enemy.position.y+radius
	for rock in solid_bounds:
		if x-radius*0.5 >= rock.position.x and x+radius*0.5 <= rock.end.x and absf(foot-rock.position.y) <= 3.0:
			return true
	return false

func ground_enemy(enemy: Area2D, radius: float) -> bool:
	var best := INF
	for rock in solid_bounds:
		if enemy.position.x-radius >= rock.position.x and enemy.position.x+radius <= rock.end.x and rock.position.y >= enemy.position.y-radius:
			best = minf(best,rock.position.y)
	if best == INF: return false
	enemy.position.y = best-radius
	for rock in solid_bounds:
		if rock.intersects(Rect2(enemy.position-Vector2.ONE*radius,Vector2.ONE*radius*2)):
			return false
	return true

func vertical_spikes(hazard: Area2D):
	for child in hazard.get_parent().get_children():
		if child is Polygon2D and (String(child.name).begins_with("Spike") or String(child.name).begins_with("Crystal")):
			child.hide()
	var shape := hazard.get_node("CollisionShape2D") as CollisionShape2D
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(42,320)
	hazard.position.y = 210
	hazard.get_node("Polygon2D").hide()
	for i in range(8):
		var spike := Polygon2D.new()
		var y := -160.0+i*40.0
		spike.polygon = PackedVector2Array([Vector2(-21,y),Vector2(21,y+20),Vector2(-21,y+40)])
		spike.color = Color("#bc4545") if level == 0 else Color("#459fc9")
		spike.z_index = 3
		hazard.add_child(spike)

# A faint patch changes gravity once per entry, only in the indicated direction.
func add_gravity_patch(pos: Vector2, direction: int):
	var patch := zone(pos,Vector2(70,90),Color(0.65,0.35,0.95,0.10))
	patch.collision_layer = 0
	patch.collision_mask = 1
	patch.monitoring = true
	patch.set_meta("gravity_patch_direction",direction)
	var mark := Polygon2D.new()
	mark.polygon = PackedVector2Array([Vector2(-9,5),Vector2(0,-8),Vector2(9,5)])
	mark.scale.y = -direction
	mark.color = Color(0.8,0.65,1.0,0.8)
	patch.add_child(mark)
	patch.body_entered.connect(func(body):
		if body != player or dying or finished or in_secret: return
		if direction == 1 and pos.y <= 100.0:
			if respawn_grace > 0.0: return
			var spikes := Node2D.new()
			patch.add_child(spikes)
			for i in range(5):
				var tip := Polygon2D.new()
				var x := -30.0 + i*12.0
				tip.polygon = PackedVector2Array([Vector2(x,-30),Vector2(x+12,-30),Vector2(x+6,35)])
				tip.color = Color("#ff3838")
				spikes.add_child(tip)
			respawn(1,"Curiosity kills the cat")
			await get_tree().create_timer(0.8,false).timeout
			if is_instance_valid(spikes): spikes.queue_free()
			return
		if player.gravity_locked or player.gravity_direction == direction: return
		player.gravity_direction = direction
		player.up_direction = Vector2.UP * direction
		player.velocity.y = 100.0 * direction
		player.cooldown = 0.35
		player.floor_snap_length = 0.0
		player.sync_gravity_visuals())

# Original variations on reactive platform mechanics.
func add_trick_platform(pos: Vector2, tint: Color, kind: int, instant: bool = false):
	var platform := AnimatableBody2D.new()
	platform.position = pos
	rectangle(platform,Vector2(82,20),tint.lightened(0.12))
	var collision := platform.get_child(0) as CollisionShape2D
	if collision == null:
		platform.free()
		return
	add_child(platform)
	var sensor := Area2D.new()
	sensor.collision_layer = 0
	rectangle(sensor,Vector2(94,72),Color.TRANSPARENT)
	platform.add_child(sensor)
	var stripe := Polygon2D.new()
	stripe.polygon = PackedVector2Array([Vector2(-35,-10),Vector2(35,-10),Vector2(35,-7),Vector2(-35,-7)])
	stripe.color = Color(0.9,0.8,0.5,0.55)
	platform.add_child(stripe)
	sensor.body_entered.connect(func(body):
		if body != player or dying or finished or in_secret or platform.has_meta("busy"): return
		platform.set_meta("busy",true)
		var actual_kind := kind
		for data in enemies:
			if is_instance_valid(data.node) and data.node.position.y > pos.y and data.node.position.y-pos.y < 240 and absf(float(data.origin)-pos.x) < 240:
				actual_kind = 0
				break
		call_deferred("activate_trick_platform",platform,collision,sensor,stripe,pos,actual_kind,instant))

func activate_trick_platform(platform: AnimatableBody2D, collision: CollisionShape2D, sensor: Area2D, stripe: Polygon2D, pos: Vector2, kind: int, instant: bool):
	if not is_instance_valid(platform): return
	stripe.color = Color("#ffb34f")
	if not instant:
		await get_tree().create_timer(0.18,false).timeout
	if not is_instance_valid(platform) or not is_instance_valid(collision): return
	if kind == 0:
		collision.set_deferred("disabled",true)
		platform.modulate.a = 0.0
		await get_tree().create_timer(1.8,false).timeout
		if not is_instance_valid(platform): return
		while is_instance_valid(sensor) and is_instance_valid(player) and sensor.overlaps_body(player):
			await get_tree().create_timer(0.2,false).timeout
			if not is_instance_valid(platform): return
		if not is_instance_valid(collision): return
		collision.set_deferred("disabled",false)
		platform.modulate.a = 1.0
	else:
		var offset := Vector2(45,0) if kind == 1 else Vector2(0,-45)
		var motion := platform.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		motion.tween_property(platform,"position",pos+offset,0.65)
		motion.tween_interval(0.7)
		motion.tween_property(platform,"position",pos,0.65)
		await motion.finished
		if not is_instance_valid(platform): return
	if is_instance_valid(stripe): stripe.color = Color(0.9,0.8,0.5,0.55)
	platform.remove_meta("busy")

func add_bounce_pad(pos: Vector2):
	var pad := zone(pos,Vector2(70,26),Color("#70d5a0"))
	pad.collision_layer = 0
	pad.body_entered.connect(func(body):
		if body != player or dying or finished or in_secret: return
		if player.gravity_direction != 1: return
		player.velocity.y = -680.0)

func add_extra_surprise(pos: Vector2, kind: int):
	var patch := zone(pos,Vector2(48,64),Color(0.65,0.4,0.9,0.13))
	patch.collision_layer = 0
	var art := patch.get_node("Polygon2D") as Polygon2D
	if kind == 2:
		style_fly(patch)
		for child in patch.get_children():
			if child is CollisionShape2D:
				var fly_shape := RectangleShape2D.new()
				fly_shape.size = Vector2(46,52)
				child.shape = fly_shape
	elif kind == 3 or kind == 4:
		art.polygon = PackedVector2Array([Vector2(-42,-60),Vector2(42,-60),Vector2(42,60),Vector2(-42,60)])
		art.color = Color("#51321c")
		var panel := Polygon2D.new()
		panel.polygon = PackedVector2Array([Vector2(-35,-53),Vector2(35,-53),Vector2(35,60),Vector2(-35,60)])
		panel.color = Color("#754522")
		patch.add_child(panel)
		var handle := Polygon2D.new()
		handle.polygon = PackedVector2Array([Vector2(-27,-4),Vector2(-19,-4),Vector2(-19,4),Vector2(-27,4)])
		handle.color = Color.GOLD
		patch.add_child(handle)
		for child in patch.get_children():
			if child is CollisionShape2D:
				child.shape = RectangleShape2D.new()
				child.shape.size = Vector2(84,120)
	patch.body_entered.connect(func(body):
		if body != player or dying or finished or in_secret or patch.has_meta("used"): return
		patch.set_meta("used",true)
		activate_extra_surprise(patch,art,kind))

func activate_extra_surprise(patch: Area2D, art: Polygon2D, kind: int):
	match kind:
		0:
			player.set_meta("reverse_until",Time.get_ticks_msec()+900)
			art.color = Color("#db8fff")
		1:
			art.color = Color("#ffb34f")
			for i in range(3):
				await get_tree().create_timer(0.4,false).timeout
				if not is_instance_valid(patch): return
				add_quick_trap(patch.position+Vector2(i*35,16))
		2:
			var sign := Label.new()
			sign.text = "Not this one"
			sign.position = patch.global_position + Vector2(-70,-45)
			sign.z_index = 25
			sign.add_theme_font_size_override("font_size",24)
			sign.add_theme_color_override("font_color",Color("#fff36a"))
			sign.add_theme_color_override("font_outline_color",Color.BLACK)
			sign.add_theme_constant_override("outline_size",5)
			add_child(sign)
			var motion := sign.create_tween().set_parallel(true)
			motion.tween_property(sign,"position:y",sign.position.y-55,1.2)
			motion.tween_property(sign,"modulate:a",0.0,0.4).set_delay(0.8)
			motion.chain().tween_callback(sign.queue_free)
			patch.hide()
			patch.queue_free()
		4:
			var hint := Label.new()
			hint.text = " u sure this is the real door?"
			hint.position = patch.position + Vector2(-340,-110)
			hint.z_index = 25
			hint.add_theme_font_size_override("font_size",24)
			hint.add_theme_color_override("font_color",Color("#fff36a"))
			hint.add_theme_color_override("font_outline_color",Color.BLACK)
			hint.add_theme_constant_override("outline_size",5)
			add_child(hint)
			var fade := hint.create_tween()
			fade.tween_interval(2.5)
			fade.tween_property(hint,"modulate:a",0.0,0.5)
			fade.tween_callback(hint.queue_free)
			patch.hide()
			patch.queue_free()
		3:
			if level == 1:
				patch.hide()
				patch.queue_free()
				return
			var sign := Label.new()
			sign.text = "Wrong exit XD"
			sign.position = Vector2(-60,-88)
			patch.add_child(sign)

func add_checkpoint_flag(save: Area2D):
	var marker := Node2D.new()
	marker.name = "CheckpointFlag"
	marker.z_index = 6
	var ground_y := 697.0
	# Find the highest intersecting standable surface with room for the flag.
	var zone_top := 0.0
	var zone_bottom := 765.0
	for child in save.get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			zone_top = save.position.y + child.position.y - child.shape.size.y/2.0
			zone_bottom = save.position.y + child.position.y + child.shape.size.y/2.0
			break
	for rock in solid_bounds:
		if save.position.x < rock.position.x or save.position.x > rock.end.x: continue
		if rock.position.y < maxf(85.0,zone_top) or rock.position.y > zone_bottom: continue
		ground_y = minf(ground_y,rock.position.y)
	marker.position = Vector2(0,ground_y-save.position.y)
	save.add_child(marker)
	var pole := Polygon2D.new()
	pole.polygon = PackedVector2Array([Vector2(-3,0),Vector2(3,0),Vector2(3,-76),Vector2(-3,-76)])
	pole.color = Color("#594333")
	marker.add_child(pole)
	var banner := Polygon2D.new()
	banner.name = "Banner"
	banner.polygon = PackedVector2Array([Vector2(3,-76),Vector2(42,-76),Vector2(31,-62),Vector2(42,-48),Vector2(3,-48)])
	banner.color = Color("#ffd45b")
	marker.add_child(banner)

func boss_bonk_effect(x: float, stage: int):
	var effect := Node2D.new()
	effect.position = Vector2(x,550)
	effect.z_index = 12
	add_child(effect)
	var words := Label.new()
	words.text = ["BONK!","Brrr BONK!","BOING!","TOASTED XD"][stage]
	words.position = Vector2(-85,-40)
	words.size = Vector2(170,45)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_theme_font_size_override("font_size",28)
	words.add_theme_color_override("font_color",Color("#fff26a"))
	words.add_theme_color_override("font_outline_color",Color.BLACK)
	words.add_theme_constant_override("outline_size",6)
	effect.add_child(words)
	for i in range(8):
		var square := Polygon2D.new()
		square.polygon = PackedVector2Array([Vector2(-5,-5),Vector2(5,-5),Vector2(5,5),Vector2(-5,5)])
		square.color = [Color("#a8ed62"),Color("#b4eaff"),Color("#ffec72"),Color("#ffab65")][stage]
		effect.add_child(square)
		var movement := square.create_tween()
		movement.tween_property(square,"position",Vector2(cos(i*TAU/8.0)*85,sin(i*TAU/8.0)*85),0.35)
	var fade := effect.create_tween()
	fade.tween_property(effect,"modulate:a",0.0,0.65)
	fade.tween_callback(effect.queue_free)

func show_enemy_coin(pos: Vector2):
	var reward := Label.new()
	reward.text = "+1 Coin"
	reward.position = pos + Vector2(-45,-55)
	reward.z_index = 25
	reward.add_theme_font_size_override("font_size",26)
	reward.add_theme_color_override("font_color",Color("#ffe34f"))
	reward.add_theme_color_override("font_outline_color",Color.BLACK)
	reward.add_theme_constant_override("outline_size",7)
	add_child(reward)
	var motion := reward.create_tween().set_parallel(true)
	motion.tween_property(reward,"position:y",reward.position.y-65,0.9)
	motion.tween_property(reward,"modulate:a",0.0,0.45).set_delay(0.45)
	motion.chain().tween_callback(reward.queue_free)

func shrink_spike_hitbox(trap: Area2D, factor: Vector2):
	for child in trap.get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			var shape := child.shape.duplicate() as RectangleShape2D
			shape.size *= factor
			child.shape = shape

func play_background_music(track: String):
	var audio := AudioStreamPlayer.new()
	audio.volume_db = -12.0
	add_child(audio)
	for folder in ["Music","music"]:
		for file in ResourceLoader.list_directory("res://"+folder+"/"):
			var extension := file.get_extension().to_lower()
			if extension not in ["mp3","wav","ogg"]: continue
			if not file.get_basename().to_lower().contains(track): continue
			var stream := load("res://"+folder+"/"+file) as AudioStream
			if stream == null: continue
			audio.stream = stream
			audio.finished.connect(func(): audio.play())
			audio.play()
			return
	audio.queue_free()
