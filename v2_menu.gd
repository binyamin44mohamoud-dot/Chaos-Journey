extends Control

func _ready():
	play_background_music("menu")
	$TextureRect.hide()
	$Panel.hide()
	var jungle := Control.new()
	jungle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(jungle)
	move_child(jungle,0)
	jungle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	jungle.draw.connect(func(): draw_jungle(jungle))
	jungle.resized.connect(jungle.queue_redraw)
	$Label.add_theme_color_override("font_outline_color",Color("#193b23"))
	$Label.add_theme_constant_override("outline_size",10)
	$Credits.add_theme_color_override("font_outline_color",Color("#193b23"))
	$Credits.add_theme_constant_override("outline_size",6)
	$VBoxContainer.position.y -= 65
	$VBoxContainer/Button2.pressed.connect(show_controls)
	var levels := $VBoxContainer/Button3.duplicate(0) as Button
	levels.text = "LEVELS"
	$VBoxContainer.add_child(levels)
	$VBoxContainer.move_child(levels,1)
	levels.pressed.connect(show_levels)
	var ranks := levels.duplicate(0) as Button
	ranks.text = "LEADERBOARDS"
	$VBoxContainer.add_child(ranks)
	$VBoxContainer.move_child(ranks,2)
	ranks.pressed.connect(show_rankings)
	for button in $VBoxContainer.get_children():
		button.add_theme_font_size_override("font_size",30)

func show_controls():
	var panel := ColorRect.new()
	panel.color = Color.TRANSPARENT
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.draw.connect(func(): draw_jungle(panel))
	panel.resized.connect(panel.queue_redraw)
	var center := CenterContainer.new()
	panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",12)
	center.add_child(stack)
	var heading := Label.new()
	heading.text = "CONTROLS"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size",28)
	heading.add_theme_color_override("font_outline_color",Color("#193b23"))
	heading.add_theme_constant_override("outline_size",8)
	stack.add_child(heading)
	var controls := Label.new()
	controls.text = "A — Move left\nD — Move right\nSpace — Jump\nE / Right mouse button — Reverse gravity\nX / Left mouse button — Shoot towards cursor\nR — Respawn (costs a life)\nEsc — Pause / Options"
	controls.add_theme_font_size_override("font_size",20)
	controls.add_theme_color_override("font_outline_color",Color("#193b23"))
	controls.add_theme_constant_override("outline_size",6)
	stack.add_child(controls)
	var back := Button.new()
	back.text = "BACK"
	back.add_theme_font_size_override("font_size",20)
	stack.add_child(back)
	back.pressed.connect(func(): panel.queue_free())

func _on_start_pressed():
	start_level(1,0,true)

func start_level(number: int, map_index: int = 0, full: bool = false):
	Rankings.map_ms = 0
	Rankings.total_ms = 0
	Rankings.next_stage = 0
	Rankings.full_run = full
	get_tree().set_meta("campaign",number)
	get_tree().set_meta("selected_map",map_index)
	get_tree().change_scene_to_file("res://v2.tscn")

func show_levels():
	var cfg := ConfigFile.new()
	cfg.load("user://progress.cfg")
	var cleared := clampi(int(cfg.get_value("progress","cleared_maps",0)),0,4)
	if bool(cfg.get_value("progress","level2",false)) or bool(get_tree().get_meta("level2_unlocked",false)):
		cleared = maxi(cleared,2)
	var panel := ColorRect.new()
	panel.color = Color.TRANSPARENT
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.draw.connect(func(): draw_jungle(panel))
	panel.resized.connect(panel.queue_redraw)
	var center := CenterContainer.new()
	panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 420
	stack.add_theme_constant_override("separation",10)
	center.add_child(stack)
	var heading := Label.new()
	heading.text = "SELECT MAP"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size",32)
	heading.add_theme_color_override("font_outline_color",Color.BLACK)
	heading.add_theme_constant_override("outline_size",6)
	stack.add_child(heading)
	var names := ["Forest","Frozen Mountains","Grassland","Desert"]
	for number in [1,2]:
		var header := Button.new()
		header.text = "LEVEL %d  +" % number
		header.add_theme_font_size_override("font_size",26)
		stack.add_child(header)
		var maps := VBoxContainer.new()
		maps.add_theme_constant_override("separation",5)
		stack.add_child(maps)
		maps.hide()
		for map_index in range(2):
			var index: int = (number-1)*2+map_index
			var button := Button.new()
			button.text = "Map %d - %s" % [map_index+1,names[index]]
			button.disabled = index > cleared
			if button.disabled: button.text += " (Locked)"
			elif index < cleared: button.text += " (Completed)"
			button.add_theme_font_size_override("font_size",21)
			maps.add_child(button)
			button.pressed.connect(start_level.bind(number,map_index))
		header.pressed.connect(func():
			maps.visible = not maps.visible
			header.text = "LEVEL %d  %s" % [number,"-" if maps.visible else "+"])
	var back := Button.new()
	back.text = "BACK"
	back.add_theme_font_size_override("font_size",22)
	stack.add_child(back)
	back.pressed.connect(panel.queue_free)

func _on_exit_pressed():
	get_tree().quit()

func draw_jungle(canvas: Control):
	var s := canvas.size
	var k := s / Vector2(1152,648)
	canvas.draw_set_transform(Vector2.ZERO,0,k)
	canvas.draw_rect(Rect2(0,0,1152,648),Color("#a4cf83"))
	canvas.draw_rect(Rect2(0,330,1152,318),Color("#79b65c"))
	for x in [35,120,1030,1110]:
		canvas.draw_rect(Rect2(x-23,0,46,570),Color("#62452d"))
		canvas.draw_rect(Rect2(x-12,0,10,570),Color("#89603c"))
		canvas.draw_rect(Rect2(x-85,0,170,135),Color("#285c36"))
	for i in range(15):
		var x := i*84-20
		canvas.draw_rect(Rect2(x,0,110,42+posmod(i*23,65)),Color("#245b34"))
		var length := 80+posmod(i*57,125)
		canvas.draw_rect(Rect2(x+35,25,7,length),Color("#387b40"))
		for j in range(4):
			var y := 45+j*length/5
			canvas.draw_rect(Rect2(x+22+(j%2)*13,y,25,12),Color("#52984a"))
	for i in range(9):
		var x := float(i*32-25) if i < 5 else float(980+(i-5)*48)
		canvas.draw_rect(Rect2(x,470-posmod(i*37,90),105,178),Color("#326f3b"))
		canvas.draw_rect(Rect2(x+12,450-posmod(i*37,90),75,45),Color("#468e43"))
	# One daisy in the clearing.
	canvas.draw_rect(Rect2(573,444,6,47),Color("#326b32"))
	canvas.draw_rect(Rect2(558,468,18,8),Color("#408c38"))
	for i in range(8):
		var angle := TAU*i/8.0
		canvas.draw_circle(Vector2(576,440)+Vector2(cos(angle),sin(angle))*12,8,Color("#fffbea"))
	canvas.draw_circle(Vector2(576,440),8,Color("#efc43c"))
	# Peek the original frog sprite out of the left bush.
	var scene := preload("res://player.tscn").instantiate()
	var sprite := scene.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if sprite != null and sprite.sprite_frames != null:
		var names := sprite.sprite_frames.get_animation_names()
		if names.size() > 0 and sprite.sprite_frames.get_frame_count(names[0]) > 0:
			var tex := sprite.sprite_frames.get_frame_texture(names[0],0)
			if tex != null: canvas.draw_texture_rect(tex,Rect2(95,410,110,110),false)
	scene.free()
	canvas.draw_rect(Rect2(75,493,150,85),Color("#326f3b"))
	canvas.draw_rect(Rect2(92,482,65,24),Color("#468e43"))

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

func show_rankings():
	var panel := ColorRect.new()
	panel.color = Color.TRANSPARENT
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.draw.connect(func(): draw_jungle(panel))
	panel.resized.connect(panel.queue_redraw)
	var center := CenterContainer.new()
	panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 480
	center.add_child(stack)
	var heading := Label.new()
	heading.text = "GLOBAL LEADERBOARDS"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size",30)
	stack.add_child(heading)
	var select := OptionButton.new()
	for title in Rankings.NAMES: select.add_item(title)
	stack.add_child(select)
	var full_hint := Label.new()
	full_hint.text = "You need to play from the start in order to submit this score"
	full_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	full_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	full_hint.add_theme_color_override("font_color",Color("#fff36a"))
	full_hint.add_theme_color_override("font_outline_color",Color.BLACK)
	full_hint.add_theme_constant_override("outline_size",4)
	stack.add_child(full_hint)
	full_hint.hide()
	select.item_selected.connect(func(index: int): full_hint.visible = index == 4)
	var results := RichTextLabel.new()
	results.custom_minimum_size = Vector2(480,350)
	stack.add_child(results)
	select.item_selected.connect(func(index: int): results.text = "Personal best: "+Rankings.personal_best(index)+"\n\nLoad rankings to view scores.")
	var refresh := Button.new()
	refresh.text = "LOAD RANKINGS"
	stack.add_child(refresh)
	var back := Button.new()
	back.text = "BACK"
	stack.add_child(back)
	back.pressed.connect(panel.queue_free)
	refresh.pressed.connect(func():
		refresh.disabled = true
		select.disabled = true
		results.text = "Loading..."
		var rows := await Rankings.rankings(select.selected)
		if not is_instance_valid(panel): return
		results.text = "Personal best: "+Rankings.personal_best(select.selected)+"\n\n"
		if rows.is_empty(): results.text += "Connection unavailable." if Rankings.last_failed else "No scores submitted yet."
		for entry in rows:
			if not entry is Dictionary: continue
			var person_data = entry.get("player",{})
			var person: Dictionary = person_data if person_data is Dictionary else {}
			results.text += "%s. %s — %s\n" % [entry.get("rank",0),person.get("name","Guest"),Rankings.format_time(int(entry.get("score",0)))]
		refresh.disabled = false
		select.disabled = false)
