extends RefCounted
## Shiho's mood during the fight. She has no spoken or on-screen lines.
var game
var dominance := 0.52
var aggression := 0.78
var cooldown := 0.0
var quiet_time := 0.0
var streak := 0
var taken := 0
var last_line := ""
var recent: Array[String] = []
var dice := RandomNumberGenerator.new()

func setup(owner) -> void:
	game = owner
	dice.randomize()

func reset() -> void:
	dominance = 0.52
	aggression = 0.78
	cooldown = 0.0
	quiet_time = 0.0
	streak = 0
	taken = 0
	last_line = ""
	recent.clear()

func tick(dt: float) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	if game == null or game.phase != "live" or game.demo or game.practice:
		return
	quiet_time += dt
	if quiet_time >= 14.0 and cooldown <= 0.0:
		_say("idle")

func on_round_start(_round_number: int) -> void:
	cooldown = 0.0
	streak = 0
	taken = 0
	_say("start", "", true)

func on_her_hit(_power: float, kind: String) -> void:
	dominance = clampf(dominance + 0.105, 0.0, 1.0)
	aggression = clampf(aggression + 0.018, 0.0, 1.0)
	streak += 1
	taken = 0
	_say("hit", kind)

func on_her_hurt(power: float, kind: String) -> void:
	dominance = clampf(dominance - 0.19, 0.0, 1.0)
	aggression = clampf(aggression + 0.14, 0.0, 1.0)
	taken += 1
	streak = 0
	_say("hurt", kind, power >= 5.8)

func on_her_block() -> void:
	dominance = clampf(dominance + 0.045, 0.0, 1.0)
	_say("block")

func on_her_strike_blocked() -> void:
	dominance = clampf(dominance - 0.035, 0.0, 1.0)
	_say("blocked")

func on_her_dodge() -> void:
	dominance = clampf(dominance + 0.075, 0.0, 1.0)
	_say("dodge")

func on_her_miss() -> void:
	dominance = clampf(dominance - 0.055, 0.0, 1.0)
	aggression = clampf(aggression + 0.075, 0.0, 1.0)
	streak = 0
	_say("miss")

func on_rocky_falls() -> void:
	cooldown = 0.0
	dominance = clampf(dominance + 0.24, 0.0, 1.0)
	_say("rocky_down", "", true)

func on_shiho_falls() -> void:
	cooldown = 0.0
	dominance = clampf(dominance - 0.25, 0.0, 1.0)
	_say("shiho_down", "", true)

func on_match_end(winner: int) -> void:
	cooldown = 0.0
	dominance = clampf(dominance + (0.2 if winner == 0 else -0.2 if winner == 1 else 0.0), 0.0, 1.0)
	_say("win" if winner == 0 else "lose" if winner == 1 else "draw", "", true)

func _say(_event: String, _kind: String = "", _interrupt: bool = false) -> void:
	# Lines are disabled; the callers above still update her mood.
	quiet_time = 0.0
