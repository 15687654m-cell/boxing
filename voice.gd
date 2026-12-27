extends Node
## The referee's voice. Plays res://voice/<name>_<n>.wav, from
## optional recordings. Without those files it stays silent.
var game
var clips := {}
var last_phase := ""
var last_count := 0

func _ready() -> void:
	game = get_parent()
	var names := ["box", "break", "down", "ko", "decision"]
	for i in range(1, 9):
		names.append("count_%d" % i)
	for i in range(1, 13):
		names.append("round_%d" % i)
	for title in names:
		var found := []
		for index in 9:
			var path := "res://voice/%s_%d.wav" % [title, index]
			if ResourceLoader.exists(path):
				game.audio.sounds[path] = load(path)
				found.append(path)
		if not found.is_empty():
			clips[title] = found

func say(title: String) -> void:
	if clips.has(title) and game.audio.voice_level > 0.001:
		game.audio.cue(clips[title].pick_random(), 1.0, game.audio.voice_level)

func _process(_delta: float) -> void:
	if game.paused or game.preview or game.demo:return
	if game.phase != last_phase:
		if game.phase == "intro":
			say("round_%d" % game.round_id)
		elif game.phase == "live" and last_phase in ["intro", "study", "down", "break"]:
			say("box")
		elif game.phase == "break":
			say("break")
		elif game.phase == "down":
			say("ko" if game.knockout else "down")
			last_count = 0
		elif game.phase == "end":
			say("ko" if game.knockout else "decision")
		last_phase = game.phase
	if game.phase == "down" and not game.knockout:
		var count := clampi(int(game.phase_time), 0, 8)
		if count > last_count and count >= 2: # the first second is "Нокдаун!"
			last_count = count
			say("count_%d" % count)
