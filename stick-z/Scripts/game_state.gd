extends Node

var player_won = false
var draw = false
#var turns = 0

const MENU_BUTTON_COLOR = Color("#000000")   # black
const MENU_BUTTON_FONT_SIZE = 26

# Black button with white text, used on the title, instructions, and game over screens
func style_menu_button(button):
	button.add_theme_stylebox_override("normal", make_box(MENU_BUTTON_COLOR))
	button.add_theme_stylebox_override("hover", make_box(MENU_BUTTON_COLOR.lightened(0.25)))
	button.add_theme_stylebox_override("pressed", make_box(MENU_BUTTON_COLOR.lightened(0.1)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for font_state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(font_state, Color.WHITE)
	button.add_theme_font_size_override("font_size", MENU_BUTTON_FONT_SIZE)

func make_box(color) -> StyleBoxFlat:
	var box = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(8)
	return box
