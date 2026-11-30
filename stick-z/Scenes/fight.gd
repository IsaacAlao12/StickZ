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

var state = State.CHOOSING
var player = {}
var enemy = {}
var turn = 0
var match_log = []  # one line per turn, saved for playtesting

@onready var log_label = $UI/Log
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
	for move in buttons:
		buttons[move].text = move.capitalize()
		buttons[move].pressed.connect(_on_move_chosen.bind(move))
	start_match()

func start_match():
	player = {"health": MAX_HEALTH, "stamina": float(MAX_STAMINA), "history": []}
	enemy = {"health": MAX_HEALTH, "stamina": float(MAX_STAMINA)}
	turn = 0
	match_log.clear()
	log_label.text = "Choose your move."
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
	match_log.append("%d,%s,%s,%d,%d" % [turn, p_move, e_move, player["health"], enemy["health"]])

#AI(stage 1 weighted randomness)

func choose_enemy_move() -> String:
	var weights = {"light": 3, "heavy": 2, "block": 2, "rest": 1}

	# React to its own stamina
	if enemy["stamina"] <= 2:
		weights["rest"] += 4
	# React to its own health: play safer when low
	if enemy["health"] <= 30:
		weights["block"] += 2
	# React to the player's health: go for the finish
	if player["health"] <= 20:
		weights["heavy"] += 2

	# Never pick a move it can't afford
	for m in weights:
		if enemy["stamina"] < MOVES[m]["cost"]:
			weights[m] = 0
	return weighted_pick(weights)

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

#User Interface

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
	var winner = "player" if enemy["health"] <= 0 else "enemy"
	save_match_log(winner)
	log_label.text += "\n" + ("YOU WIN!" if winner == "player" else "YOU LOSE!")
	# Phase 5 replaces this with a scene change to game_over.tscn

func save_match_log(winner):
	var path = "user://playtest_log.csv"
	var exists = FileAccess.file_exists(path)
	var f = FileAccess.open(path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if not exists:
		f.store_line("turn,player_move,enemy_move,player_hp,enemy_hp")
	f.seek_end()
	for line in match_log:
		f.store_line(line)
	f.store_line("RESULT,%s,,," % winner)
	f.close()
