extends Node
## Ringside cues share the game's sound pool, mute and pause controls.
var game
var lines := {}
var warned := false
var roped := false
var last_phase := ""

func _ready() -> void:
	game = get_parent()
	game.audio.sounds["clapper"] = _clapper()
	game.heavy_hit.connect(say.bind("heavy"))
	for key in ["round", "down", "heavy", "ropes", "ten", "win"]:
		lines[key] = []
		for i in range(1, 7):
			var path := "res://voice/%s_%d.wav" % [key, i]
			if ResourceLoader.exists(path):
				lines[key].append(path)
				game.audio.sounds[path] = load(path)

func reset() -> void:
	warned = false
	roped = false
	last_phase = ""

# Three wooden claps: the "ten seconds left" signal at ringside.
func _clapper() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 2)
	var noise := RandomNumberGenerator.new()
	for i in rate:
		var t := fmod(float(i) / rate, 0.22)
		var loud := exp(-t * 70.0) if i < rate * 0.66 else 0.0
		data.encode_s16(i * 2, int(noise.randf_range(-1.0, 1.0) * loud * 22000.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = rate
	wave.data = data
	return wave

func say(key: String) -> void:
	if not lines[key].is_empty() and game.audio.voice_level > 0.001:
		game.audio.cue(lines[key].pick_random(), 1.0, game.audio.voice_level)

func _process(_delta: float) -> void:
	if game.paused or game.preview or game.demo:
		return
	var phase: String = game.phase
	if phase != last_phase:
		if phase == "intro":say("round")
		if phase == "end":say("win")
		last_phase = phase
	var live := phase in ["live", "clinch"]
	if live and game.remaining <= 10.0 and not warned:
		warned = true
		game.audio.cue("clapper", 1.0, 0.58)
		say("ten")
	var held: bool = live and game.walk.pin_left > 0.8
	if held and not roped:
		say("ropes")
	roped = held
