extends Node2D

enum State { CHOOSING, RESOLVING, SHOWING_RESULTS, GAME_OVER }

#All balance numbers live here so they're easy to tweak.
const MOVES = {
	"light": {"cost": 1, "damage": 8},
	"heavy": {"cost": 3, "damage": 20},
	"block": {"cost": 1, "damage": 0},
	"rest":  {"cost": 0, "damage": 0},
}
const REST_GAIN = 3
const BLOCKED_LIGHT_DAMAGE = 0       # Block fully stops Light
const INTERRUPTED_HEAVY_DAMAGE = 0   # Light fully stops Heavy
const BLOCK_RECOVER = 1.0            # stamina refunded for blocking a Light
const MAX_HEALTH = 100
const MAX_STAMINA = 6
const RESULT_DELAY = 0.8

#AI tuning
const AI_MEMORY = 3          # recent player moves count double when predicting
const AI_COUNTER_BONUS = 2   # how strongly it leans toward a counter when the player spams
const AI_SKILL = 0.7         # 0 = old weighted AI, 1 = always picks its best-scoring move
const STAMINA_VALUE = 2.0    # how much the AI values 1 point of stamina, in damage terms
#const AI_DEBUG = true        # prints the AI's thinking to the Output panel

#Feedback tuning
const DAMAGE_COLOR = Color(0.85, 0.1, 0.1)    # red damage numbers
const COUNTER_COLOR = Color(0.35, 0.35, 0.35) # gray "BLOCKED!" / "INTERRUPTED!"
const SHAKE_LIGHT = 4                         # pixels of shake for a light hit
const SHAKE_HEAVY = 12                        # pixels of shake for a heavy hit

#Poses
const POSE_NAMES = ["idle", "light", "heavy", "block", "rest", "hit", "ko"]
const POSE_FOLDER = "res://Graphics/animations/"
const POSE_TIME = 0.7   # seconds a pose stays before going back to idle

#Look and feel
const HEALTH_COLOR = Color("#7ed957")    # light green
const STAMINA_COLOR = Color("#7ec8f0")   # light blue
const BAR_BG_COLOR = Color("#e6e6e6")    # light gray behind the bars
const LOG_FONT_SIZE = 28                 # turn text size
const BUTTON_FONT_SIZE = 24              # move button text size
const BAR_FONT_SIZE = 20                 # percentage text on the bars
const BUTTON_COLORS = {
	"light": Color("#e53935"),  # red
	"heavy": Color("#1e88e5"),  # blue
	"block": Color("#43a047"),  # green
	"rest":  Color("#8e24aa"),  # purple
}

var state = State.CHOOSING
var player = {}
var enemy = {}
var turn = 0
#var match_log = []  # one line per turn, saved for playtesting
var player_poses = {}
var enemy_poses = {}

@onready var log_label = $UI/Log
@onready var player_body = $PlayerBody
@onready var enemy_body = $EnemyBody
@onready var buttons = {
	"light": $UI/Actions/LightButton,
	"heavy": $UI/Actions/HeavyButton,
	"block": $UI/Actions/BlockButton,
	"rest":  $UI/Actions/RestButton,
}

func _ready():
	randomize()
	$UI/PlayerStamina.step = 0.01  # lets the bar show partial stamina
	$UI/EnemyStamina.step = 0.01
	style_ui()
	player_poses = load_poses("player")
	enemy_poses = load_poses("enemy")
	for move in buttons:
		buttons[move].text = move.capitalize()
		buttons[move].pressed.connect(_on_move_chosen.bind(move))
	start_match()

func start_match():
	player = {"health": MAX_HEALTH, "stamina": float(MAX_STAMINA), "history": []}
	enemy = {"health": MAX_HEALTH, "stamina": float(MAX_STAMINA)}
	turn = 0
	#match_log.clear()
	log_label.text = "Choose your move."
	set_pose(player_body, player_poses, "idle")
	set_pose(enemy_body, enemy_poses, "idle")
	set_state(State.CHOOSING)

func set_state(new_state):
	state = new_state
	update_ui()

#Turn flow

func _on_move_chosen(player_move):
	if state != State.CHOOSING:
		return  # ignore clicks outside the choosing phase
	set_state(State.RESOLVING)
	var enemy_move = choose_enemy_move()
	resolve_turn(player_move, enemy_move)

	set_state(State.SHOWING_RESULTS)
	await get_tree().create_timer(RESULT_DELAY).timeout

	if player["health"] <= 0 or enemy["health"] <= 0:
		set_state(State.GAME_OVER)
		end_game()
	else:
		set_state(State.CHOOSING)

#Rules

func damage_dealt(attack, defense) -> int:
	var dmg = MOVES[attack]["damage"]
	if attack == "light" and defense == "block":
		dmg = BLOCKED_LIGHT_DAMAGE
	elif attack == "heavy" and defense == "light":
		dmg = INTERRUPTED_HEAVY_DAMAGE  # light is faster and interrupts heavy
	return dmg  # heavy still breaks block; rest takes full damage

func pay_cost(fighter, move):
	if move == "rest":
		fighter["stamina"] = min(fighter["stamina"] + REST_GAIN, MAX_STAMINA)
	else:
		fighter["stamina"] -= MOVES[move]["cost"]

func block_recover(fighter, own_move, other_move) -> bool:
	if own_move == "block" and other_move == "light":
		fighter["stamina"] = min(fighter["stamina"] + BLOCK_RECOVER, MAX_STAMINA)
		return true
	return false

func resolve_turn(p_move, e_move):
	turn += 1
	pay_cost(player, p_move)
	pay_cost(enemy, e_move)
	var player_recovered = block_recover(player, p_move, e_move)
	var enemy_recovered = block_recover(enemy, e_move, p_move)

	var to_enemy = damage_dealt(p_move, e_move)
	var to_player = damage_dealt(e_move, p_move)
	enemy["health"] = max(enemy["health"] - to_enemy, 0)
	player["health"] = max(player["health"] - to_player, 0)
	player["history"].append(p_move)

	var text = "Turn %d — You: %s (%d dmg)   Enemy: %s (%d dmg)" % [turn, p_move, to_enemy, e_move, to_player]
	if player_recovered:
		text += "\nYou blocked it! +%s stamina" % str(BLOCK_RECOVER)
	if enemy_recovered:
		text += "\nEnemy blocked it! +%s stamina" % str(BLOCK_RECOVER)
	log_label.text = text
	#match_log.append("%d,%s,%s,%d,%d" % [turn, p_move, e_move, player["health"], enemy["health"]])

	show_turn_poses(p_move, e_move, to_enemy, to_player)
	play_feedback(p_move, e_move, to_enemy, to_player)

#AI(stage 3 weighted randomness + reads the player + thinks one move ahead)

func choose_enemy_move() -> String:
	var weights = {"light": 3, "heavy": 2, "block": 2, "rest": 1}

	# React to its own stamina
	if enemy["stamina"] <= 2:
		weights["rest"] += 4
	# React to its own health: play safer when low
	if enemy["health"] <= 30:
		weights["block"] += 2
	# React to the player's health: go for the finish
	if player["health"] <= MOVES["heavy"]["damage"]:
		weights["heavy"] += 2

	# React to the player's recent moves
	var history = player["history"]
	var recent = history.slice(max(0, history.size() - AI_MEMORY))

	if recent.count("light") >= 2:
		weights["block"] += AI_COUNTER_BONUS   # Block stops Light
	if recent.count("heavy") >= 2:
		weights["light"] += AI_COUNTER_BONUS   # Light interrupts Heavy
	if recent.count("block") >= 2:
		weights["heavy"] += AI_COUNTER_BONUS   # Heavy breaks Block
	if player["stamina"] < 1:
		weights["heavy"] += AI_COUNTER_BONUS   # player must Rest, punish it

	# Never pick a move it can't afford
	for m in weights:
		if enemy["stamina"] < MOVES[m]["cost"]:
			weights[m] = 0

	# Think one move ahead: score each affordable move against a prediction of the player
	var prediction = predict_player()
	var scores = {}
	var best_move = "rest"
	var best_score = -INF
	for m in MOVES:
		if enemy["stamina"] < MOVES[m]["cost"]:
			continue
		scores[m] = score_move(m, prediction)
		if scores[m] > best_score:
			best_score = scores[m]
			best_move = m

	var choice
	var smart = randf() < AI_SKILL
	if smart:
		choice = best_move
	else:
		choice = weighted_pick(weights)

	#if AI_DEBUG:
		#print("Turn %d  predict: %s" % [turn + 1, str(prediction)])
		#print("         scores: %s  weights: %s" % [str(scores), str(weights)])
		#print("         picked %s (%s)" % [choice, "smart" if smart else "weighted"])
	return choice

# Guess how likely the player is to pick each move, based on their habits
func predict_player() -> Dictionary:
	var counts = {"light": 1.0, "heavy": 1.0, "block": 1.0, "rest": 1.0}  # start even
	var history = player["history"]
	for i in range(history.size()):
		var w = 2.0 if i >= history.size() - AI_MEMORY else 1.0  # recent moves count double
		counts[history[i]] += w
	# The player can't pick a move they can't afford
	for m in counts:
		if player["stamina"] < MOVES[m]["cost"]:
			counts[m] = 0.0
	var total = 0.0
	for m in counts:
		total += counts[m]
	for m in counts:
		counts[m] = snapped(counts[m] / total, 0.01)
	return counts

# How much the fighter's stamina would change this turn
func stamina_change(fighter, own_move, other_move) -> float:
	var before = fighter["stamina"]
	var after
	if own_move == "rest":
		after = min(before + REST_GAIN, MAX_STAMINA)
	else:
		after = before - MOVES[own_move]["cost"]
	if own_move == "block" and other_move == "light":
		after = min(after + BLOCK_RECOVER, MAX_STAMINA)
	return after - before

# How good an AI move is, averaged over what the player might do
func score_move(ai_move, prediction) -> float:
	var score = 0.0
	for p_move in prediction:
		var chance = prediction[p_move]
		if chance == 0:
			continue
		var dealt = damage_dealt(ai_move, p_move)
		var taken = damage_dealt(p_move, ai_move)
		var value = dealt - taken
		value += STAMINA_VALUE * stamina_change(enemy, ai_move, p_move)
		if dealt >= player["health"]:
			value += 50   # this would win the match
		if taken >= enemy["health"]:
			value -= 50   # this could lose the match
		score += chance * value
	return snapped(score, 0.01)

func weighted_pick(weights) -> String:
	var total = 0
	for m in weights:
		total += weights[m]
	var roll = randi() % total
	for m in weights:
		roll -= weights[m]
		if roll < 0:
			return m
	return "rest"

#Poses

# Load all 7 pose images for one fighter ("player" or "enemy")
func load_poses(prefix) -> Dictionary:
	var poses = {}
	for pose_name in POSE_NAMES:
		poses[pose_name] = load(POSE_FOLDER + "%s_%s.png" % [prefix, pose_name])
	return poses

func set_pose(body, poses, pose_name):
	body.texture = poses[pose_name]

# Show each fighter's move, or "hit" if they got hit without landing anything
func show_turn_poses(p_move, e_move, to_enemy, to_player):
	var p_pose = "hit" if to_player > 0 and to_enemy == 0 else p_move
	var e_pose = "hit" if to_enemy > 0 and to_player == 0 else e_move
	set_pose(player_body, player_poses, p_pose)
	set_pose(enemy_body, enemy_poses, e_pose)
	# Go back to idle after a moment (this timer stops automatically if the scene closes)
	var tw = create_tween()
	tw.tween_interval(POSE_TIME)
	tw.tween_callback(back_to_idle)

func back_to_idle():
	if state == State.GAME_OVER:
		return  # don't stand the KO'd fighter back up
	set_pose(player_body, player_poses, "idle")
	set_pose(enemy_body, enemy_poses, "idle")

#Feedback effects

func play_feedback(p_move, e_move, to_enemy, to_player):
	# Attackers lunge toward each other
	lunge(player_body, p_move, 1)    # player moves right
	lunge(enemy_body, e_move, -1)    # enemy moves left

	# What happened to the enemy
	if to_enemy > 0:
		show_popup("-%d" % to_enemy, enemy_body, DAMAGE_COLOR)
		hit_flash(enemy_body)
	elif p_move == "light" and e_move == "block":
		show_popup("BLOCKED!", enemy_body, COUNTER_COLOR)
	elif p_move == "heavy" and e_move == "light":
		show_popup("INTERRUPTED!", player_body, COUNTER_COLOR)

	# What happened to the player
	if to_player > 0:
		show_popup("-%d" % to_player, player_body, DAMAGE_COLOR)
		hit_flash(player_body)
	elif e_move == "light" and p_move == "block":
		show_popup("BLOCKED!", player_body, COUNTER_COLOR)
	elif e_move == "heavy" and p_move == "light":
		show_popup("INTERRUPTED!", enemy_body, COUNTER_COLOR)

	# Shake the screen based on the biggest hit this turn
	var biggest = max(to_enemy, to_player)
	if biggest >= MOVES["heavy"]["damage"]:
		shake(SHAKE_HEAVY)
	elif biggest > 0:
		shake(SHAKE_LIGHT)

# Attacker hops toward the opponent and back
func lunge(body, move, direction):
	if move != "light" and move != "heavy":
		return
	var distance = 30 if move == "light" else 70
	var start = body.position
	var tw = create_tween()
	tw.tween_property(body, "position", start + Vector2(distance * direction, 0), 0.1)
	tw.tween_property(body, "position", start, 0.15)

# Floating text that rises and fades above a fighter
func show_popup(text, body, color):
	var label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", 32)
	label.position = body.position + Vector2(body.size.x / 2 - 30, -50)
	add_child(label)
	var tw = create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "position:y", label.position.y - 60, 0.8)
	tw.tween_property(label, "modulate:a", 0.0, 0.8)
	tw.chain().tween_callback(label.queue_free)

# Fighter blinks twice when hit
func hit_flash(body):
	var tw = create_tween()
	for i in range(2):
		tw.tween_property(body, "modulate:a", 0.2, 0.06)
		tw.tween_property(body, "modulate:a", 1.0, 0.06)

# Jiggle the whole fight scene (the UI stays still)
func shake(strength):
	var tw = create_tween()
	for i in range(6):
		var offset = Vector2(randf_range(-strength, strength), randf_range(-strength, strength))
		tw.tween_property(self, "position", offset, 0.04)
	tw.tween_property(self, "position", Vector2.ZERO, 0.04)

#User Interface

# Colors and text sizes for the bars, buttons, and turn text
func style_ui():
	for bar_name in ["PlayerHealth", "EnemyHealth"]:
		style_bar($UI.get_node(bar_name), HEALTH_COLOR)
	for bar_name in ["PlayerStamina", "EnemyStamina"]:
		style_bar($UI.get_node(bar_name), STAMINA_COLOR)
	log_label.add_theme_font_size_override("font_size", LOG_FONT_SIZE)
	for move in buttons:
		style_button(buttons[move], BUTTON_COLORS[move])

# A colored box with a black outline and rounded corners
func make_box(color, border_width = 2) -> StyleBoxFlat:
	var box = StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = Color.BLACK
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(6)
	return box

func style_bar(bar, color):
	bar.add_theme_stylebox_override("fill", make_box(color, 0))
	bar.add_theme_stylebox_override("background", make_box(BAR_BG_COLOR))
	bar.add_theme_color_override("font_color", Color.BLACK)
	bar.add_theme_font_size_override("font_size", BAR_FONT_SIZE)

func style_button(button, color):
	button.add_theme_stylebox_override("normal", make_box(color))
	button.add_theme_stylebox_override("hover", make_box(color.lightened(0.2)))
	button.add_theme_stylebox_override("pressed", make_box(color.darkened(0.2)))
	button.add_theme_stylebox_override("disabled", make_box(color.lerp(Color(0.85, 0.85, 0.85), 0.7)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for font_state in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(font_state, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.45))
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)

func update_ui():
	$UI/PlayerHealth.max_value = MAX_HEALTH
	$UI/PlayerHealth.value = player.get("health", MAX_HEALTH)
	$UI/PlayerStamina.max_value = MAX_STAMINA
	$UI/PlayerStamina.value = player.get("stamina", MAX_STAMINA)
	$UI/EnemyHealth.max_value = MAX_HEALTH
	$UI/EnemyHealth.value = enemy.get("health", MAX_HEALTH)
	$UI/EnemyStamina.max_value = MAX_STAMINA
	$UI/EnemyStamina.value = enemy.get("stamina", MAX_STAMINA)
	for move in buttons:
		var too_expensive = player.get("stamina", 0) < MOVES[move]["cost"]
		buttons[move].disabled = state != State.CHOOSING or too_expensive

#Match Over

func end_game():
	var player_down = player["health"] <= 0
	var enemy_down = enemy["health"] <= 0
	#save_match_log(winner)
	if player_down and enemy_down:
		log_label.text += "\nDOUBLE KO! IT'S A DRAW!"
		set_pose(player_body, player_poses, "ko")
		set_pose(enemy_body, enemy_poses, "ko")
	elif enemy_down:
		log_label.text += "\nYOU WIN!"
		set_pose(enemy_body, enemy_poses, "ko")
		set_pose(player_body, player_poses, "idle")
	else:
		log_label.text += "\nYOU LOSE!"
		set_pose(player_body, player_poses, "ko")
		set_pose(enemy_body, enemy_poses, "idle")
	GameState.draw = player_down and enemy_down
	GameState.player_won = enemy_down and not player_down
	#GameState.turns = turn
	await get_tree().create_timer(1.5).timeout  # let the player see the final hit
	get_tree().change_scene_to_file("res://Scenes/Game_Over.tscn")

#func save_match_log(winner):
	#var path = "user://playtest_log.csv"
	#var exists = FileAccess.file_exists(path)
	#var f = FileAccess.open(path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	#if not exists:
		#f.store_line("turn,player_move,enemy_move,player_hp,enemy_hp")
	#f.seek_end()
	#for line in match_log:
		#f.store_line(line)
	#f.store_line("RESULT,%s,,," % winner)
	#f.close()
