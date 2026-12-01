extends Control

func _ready():
	if GameState.draw:
		$Content/ResultLabel.text = "DRAW!"
	elif GameState.player_won:
		$Content/ResultLabel.text = "YOU WIN!"
	else:
		$Content/ResultLabel.text = "YOU LOSE!"
	#$Content/ResultLabel.text += "\nThe fight lasted %d turns." % GameState.turns
	GameState.style_menu_button($Content/RestartButton)
	GameState.style_menu_button($Content/MenuButton)
	$Content/RestartButton.pressed.connect(_on_restart)
	$Content/MenuButton.pressed.connect(_on_menu)

func _on_restart():
	get_tree().change_scene_to_file("res://Scenes/Fight.tscn")

func _on_menu():
	get_tree().change_scene_to_file("res://Scenes/Title.tscn")
