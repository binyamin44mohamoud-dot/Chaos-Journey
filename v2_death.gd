extends Control
var timer_fraction := 0.0
func _process(delta: float):
	timer_fraction += delta*1000.0
	var elapsed := int(timer_fraction)
	timer_fraction -= elapsed
	Rankings.map_ms += elapsed
	if Rankings.full_run: Rankings.total_ms += elapsed

func _on_retry_pressed():
	get_tree().change_scene_to_file("res://v2.tscn")
func _on_main_menu_pressed():
	get_tree().change_scene_to_file("res://v2_menu.tscn")
