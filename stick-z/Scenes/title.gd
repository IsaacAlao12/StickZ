extends Control

func _ready():
	GameState.style_menu_button($Menu/StartButton)
	GameState.style_menu_button($Menu/InstructionsButton)
	$Menu/StartButton.pressed.connect(_on_start)
	$Menu/InstructionsButton.pressed.connect(_on_instructions)

func _on_start():
	get_tree().change_scene_to_file("res://scenes/fight.tscn")

func _on_instructions():
	get_tree().change_scene_to_file("res://scenes/instructions.tscn")
