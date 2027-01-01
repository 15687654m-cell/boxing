extends Node
## Living decoration: plays a routine and reacts to the fight.
var game: Node
var bartender := false
var player: AnimationPlayer
var routine: Array = []
var turn := 0
var wait := 0.0
var quiet := 0.0
var last_phase := ""
var pacing := 1.0

func _ready() -> void:
	player = get_parent().find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or game == null:
		set_process(false)
		return
	# Apply pause before the imported AnimationPlayer advances this frame.
	process_priority = player.process_priority - 1
	game.connect("heavy_hit", _on_heavy_hit)
	for title in player.get_animation_list():
		if title != "RESET":
			player.get_animation(title).loop_mode = Animation.LOOP_LINEAR
	# [animation, seconds]
	if bartender:
		routine = [["work", 16.0], ["watch", 8.0], ["shake", 6.0], ["watch", 6.0]]
	else:
		routine = [["idle", 8.0]]
	_next()

func _process(delta: float) -> void:
	player.speed_scale = 0.0 if game.paused else game.active_speed*pacing
	if game.paused:
		return
	wait -= delta*game.active_speed
	quiet -= delta*game.active_speed
	if game.phase != last_phase:
		last_phase = game.phase
		if last_phase == "down":
			_react("cheer" if bartender else "wow", 3.0)
		elif last_phase == "break" or last_phase == "end":
			_react("cheer", 2.5)
		elif last_phase == "ready" and quiet > 0.0:
			quiet = 0.0
			turn = 0
			_next()
	if wait <= 0.0:
		_next()

func _on_heavy_hit() -> void:
	if not game.paused and game.phase == "live" and quiet <= 0.0:
		_react("watch" if bartender else "wow", 3.0)

func _next() -> void:
	var item: Array = routine[turn % routine.size()]
	turn += 1
	_play(item[0], item[1])

func _react(title: String, seconds: float) -> void:
	quiet = seconds + 4.0
	_play(title, seconds)

func _play(title: String, seconds: float) -> void:
	# Fast attention changes, softer returns to work. Neighbours watch
	# at independent speeds without consuming any of the fight RNG.
	var routine_clip := title in ["idle","work","shake"]
	pacing = 1.0
	if routine_clip:
		pacing = .96+.057*sin(get_parent().global_position.x*2.7+turn*1.21)
	if player.has_animation(title):
		if not player.is_playing() or player.current_animation != title:
			player.play(title,.47 if routine_clip else .18)
		player.speed_scale = 0.0 if game.paused else game.active_speed*pacing
	wait = seconds

func call_waitress() -> void:
	if not bartender:
		_react("wow", 2.4)
