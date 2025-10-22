extends Control


func set_score(value: int):
	$VBoxContainer/ScoreLabel.text = "Score: " + str(value)


func _on_restart_button_pressed():
	queue_free()
	get_tree().change_scene_to_file("res://Main.tscn")


func _on_main_menu_button_pressed():
	queue_free()
	get_tree().change_scene_to_file("res://StartMenu.tscn")
