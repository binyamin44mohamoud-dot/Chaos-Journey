extends Control

func _ready():
	$VBoxContainer/Button2.pressed.connect(show_controls)

func show_controls():
	var panel := ColorRect.new()
	panel.color = Color("#172a38")
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	stack.add_child(heading)
	var controls := Label.new()
	controls.text = "A — Move left\nD — Move right\nSpace — Jump\nE / Right mouse button — Reverse gravity\nX / Left mouse button — Attack\nR — Respawn (costs a life)\nEsc — Pause / Options"
	controls.add_theme_font_size_override("font_size",20)
	stack.add_child(controls)
	var back := Button.new()
	back.text = "BACK"
	back.add_theme_font_size_override("font_size",20)
	stack.add_child(back)
	back.pressed.connect(func(): panel.queue_free())

func _on_start_pressed():
	get_tree().change_scene_to_file("res://v2.tscn")

func _on_exit_pressed():
	get_tree().quit()
