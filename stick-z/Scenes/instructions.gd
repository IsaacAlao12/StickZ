extends Control

func _ready():
	GameState.style_menu_button($Content/BackButton)
	$Content/BackButton.pressed.connect(_on_back)

func _on_back():
	get_tree().change_scene_to_file("res://scenes/title.tscn")
