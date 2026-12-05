extends Control
func _process(delta: float):
	Rankings.map_ms += int(delta*1000.0)
	if Rankings.full_run: Rankings.total_ms += int(delta*1000.0)

func _on_retry_pressed():
	get_tree().change_scene_to_file("res://v2.tscn")
func _on_main_menu_pressed():
	get_tree().change_scene_to_file("res://v2_menu.tscn")
