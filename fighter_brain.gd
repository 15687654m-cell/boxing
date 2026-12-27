extends RefCounted
## One decision per exchange. Rope pressure can override the style choice.
## Record the final move once, after any override.
const WEIGHTS = {
	"Классика": {
		"tired": 28.0,
		"evasion_scale": 0.15,
		"evasion_bias": 0.37,
		"block_cut": 0.31,
		"combo_cut": 0.7,
	},
	"Атакующий": {
		"SINGLE": 1.55, "COMBOS": 1.85, "EVASIONS": 0.38, "BLOCKS": 0.34, "LOW_COST": 0.8,
		"Jab": 1.25, "Cross": 1.2, "Hook": 1.15, "Body": 1.1, "Uppercut": 1.1,
		"Double": 1.2, "OneTwo": 1.15, "HighLow": 1.1, "Inside": 1.05,
		"Rush": 1.45, "Flurry": 1.45, "Pressure": 1.35, "Pivot": 0.85,
	},
	"Контрпанчер": {
		"SINGLE": 0.62, "COMBOS": 0.48, "EVASIONS": 2.05, "BLOCKS": 1.95, "LOW_COST": 1.05,
		"Slip": 1.35, "Roll": 1.25, "DuckLeft": 1.3, "DuckRight": 1.3, "Pull": 1.15, "Sway": 1.15,
		"Cover": 1.3, "Probe": 1.05, "counter_strike": 2.6,
	},
	"Аутфайтер": {
		"SINGLE": 0.7, "COMBOS": 0.18, "EVASIONS": 1.25, "BLOCKS": 0.85, "LOW_COST": 1.85,
		"Jab": 3.6, "Probe": 3.3, "Slip": 1.2, "Pull": 1.15,
		"Rush": 0.12, "Flurry": 0.12, "Pressure": 0.16, "HighLow": 0.28,
		"Double": 0.4, "OneTwo": 0.45, "Inside": 0.32, "Pivot": 0.7,
	},
	"finish_health": 25.0,
	"finish_stamina": 30.0,
	"finish_pool": 2.15,
	"finish_moves": 1.9,
	"defend_health": 25.0,
	"defend_pool": 2.05,
	"late_seconds": 20.0,
	"late_pool": 1.65,
	"history": 4,
	"repeat_cap": 2,
}
const POOLS = ["SINGLE", "COMBOS", "EVASIONS", "BLOCKS", "LOW_COST"]
const FINISH_MOVES = ["Rush", "Flurry", "Pressure"]
var history := [[], []]
var answered := [false, false]
var pool_counts := {}
var move_counts := {}
var last_pool := ""
var exchanges := 0

func _init():
	reset()

func reset():
	history = [[], []]
	answered = [false, false]
	clear_counts()

func clear_counts():
	pool_counts = {}
	move_counts = {}
	for pool in POOLS:
		pool_counts[pool] = 0
	exchanges = 0
	last_pool = ""

func style_of(game, i) -> String:
	var raw = game.style_shiho if i == 0 else game.style_rocky
	return "Классика" if raw == "" or not WEIGHTS.has(raw) else raw

func choose(game, i) -> String:
	var style = style_of(game, i)
	var choice = _classic(game, i) if style == "Классика" else _styled(game, i, style)
	choice = _on_the_ropes(game, i, choice)
	if style != "Классика":
		answered[i] = last_pool in ["EVASIONS", "BLOCKS"]
	_note(choice)
	game.previous[i] = choice
	_remember(i, choice, style)
	return choice

# One fighter is pinned: the other unloads combinations, the pinned one covers up.
func _on_the_ropes(game, i, choice) -> String:
	var walk = game.walk
	if walk == null or walk.boss < 0 or walk.pin_rest > 0.0:
		return choice
	var other: Vector3 = walk.pos[1 - walk.boss]
	if maxf(absf(other.x), absf(other.z)) < 2.3 or game.rng.randf() > 0.5:
		return choice
	if i == walk.boss and game.stamina[i] > 30.0:
		last_pool = "COMBOS"
		return game.COMBOS[game.rng.randi_range(0, game.COMBOS.size() - 1)]
	if i != walk.boss:
		last_pool = "BLOCKS"
		return game.BLOCKS[game.rng.randi_range(0, game.BLOCKS.size() - 1)]
	return choice

func _classic(game, i) -> String:
	var cut = WEIGHTS["Классика"]
	var chance = game.rng.randf()
	var pool = game.SINGLE
	var pool_name = "SINGLE"
	if game.stamina[i] < cut["tired"]:
		pool = game.LOW_COST
		pool_name = "LOW_COST"
	elif chance < cut["evasion_scale"] * (game.stamina[1 - i] / 100.0 + cut["evasion_bias"]):
		pool = game.EVASIONS
		pool_name = "EVASIONS"
	elif chance < cut["block_cut"]:
		pool = game.BLOCKS
		pool_name = "BLOCKS"
	elif chance < cut["combo_cut"]:
		pool = game.COMBOS
		pool_name = "COMBOS"
	var options = pool.duplicate()
	options.erase(game.previous[i])
	var choice = options[game.rng.randi_range(0, options.size() - 1)]
	last_pool = pool_name
	return choice

func _styled(game, i, style) -> String:
	var row = WEIGHTS[style]
	var tired = game.stamina[i] < WEIGHTS["Классика"]["tired"]
	var names = ["LOW_COST"] if tired else ["SINGLE", "COMBOS", "EVASIONS", "BLOCKS"]
	var masses: Array[float] = []
	for pool_name in names:
		masses.append(float(row.get(pool_name, 1.0)) * _pool_bias(game, i, style, pool_name, tired))
	var pool_name = _weighted(game, names, masses)
	var source = game.LOW_COST if pool_name == "LOW_COST" else game.SINGLE if pool_name == "SINGLE" else game.COMBOS if pool_name == "COMBOS" else game.EVASIONS if pool_name == "EVASIONS" else game.BLOCKS
	var options = _diverse(i, source)
	var masses_move: Array[float] = []
	for move in options:
		masses_move.append(_move_bias(game, i, style, move))
	var choice = _weighted(game, options, masses_move)
	last_pool = pool_name
	return choice

func _pool_bias(game, i, style, pool_name, tired) -> float:
	if tired:
		return 1.0
	var bias = 1.0
	var opp = 1 - i
	if game.health[opp] < WEIGHTS["finish_health"] and game.stamina[i] > WEIGHTS["finish_stamina"] and pool_name == "COMBOS":
		bias *= WEIGHTS["finish_pool"]
	if game.health[i] < WEIGHTS["defend_health"] and pool_name in ["EVASIONS", "BLOCKS"]:
		bias *= WEIGHTS["defend_pool"]
	if game.remaining < WEIGHTS["late_seconds"] and game.hits[i] < game.hits[opp] and pool_name in ["SINGLE", "COMBOS"]:
		bias *= WEIGHTS["late_pool"]
	if style == "Контрпанчер" and answered[i] and pool_name in ["SINGLE", "COMBOS"]:
		bias *= WEIGHTS["Контрпанчер"]["counter_strike"]
	return bias

func _move_bias(game, i, style, move) -> float:
	var bias = float(WEIGHTS[style].get(move, 1.0))
	var opp = 1 - i
	if game.health[opp] < WEIGHTS["finish_health"] and game.stamina[i] > WEIGHTS["finish_stamina"] and move in FINISH_MOVES:
		bias *= WEIGHTS["finish_moves"]
	return maxf(bias, 0.0001)

func _diverse(i, source) -> Array:
	var blocked := {}
	var recent: Array = history[i]
	var window = int(WEIGHTS["history"])
	var cap = int(WEIGHTS["repeat_cap"])
	var seen := {}
	var start = maxi(0, recent.size() - (window - 1))
	for k in range(start, recent.size()):
		var name = recent[k]
		seen[name] = int(seen.get(name, 0)) + 1
		if seen[name] >= cap:
			blocked[name] = true
	if recent.size():
		blocked[recent[recent.size() - 1]] = true
	var options := []
	for name in source:
		if not blocked.has(name):
			options.append(name)
	if options.is_empty():
		for name in source:
			if recent.is_empty() or name != recent[recent.size() - 1]:
				options.append(name)
	if options.is_empty():
		options = source.duplicate()
	return options

func _weighted(game, names, masses) -> String:
	var total = 0.0
	for mass in masses:
		total += mass
	var roll = game.rng.randf() * total
	var walked = 0.0
	for k in names.size():
		walked += masses[k]
		if roll <= walked or k == names.size() - 1:
			return names[k]
	return names[0]

func _note(choice):
	pool_counts[last_pool] = int(pool_counts.get(last_pool, 0)) + 1
	move_counts[choice] = int(move_counts.get(choice, 0)) + 1
	exchanges += 1

func _remember(i, choice, _style):
	history[i].append(choice)
	if history[i].size() > 8:
		history[i].pop_front()
