extends Control
func _ready():
	$VBoxContainer/Button2.pressed.connect(func(): $Label.text = "A/D · SPACE · E / RMB · X / LMB")
func _on_start_pressed():
	get_tree().change_scene_to_file("res://v2.tscn")
func _on_exit_pressed():
	get_tree().quit()
