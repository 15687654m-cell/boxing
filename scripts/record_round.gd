extends SceneTree
## One standard round with two live AIs. Use --fixed-fps 30 for both
## the headless check and Movie Maker. Optional integer after -- sets the seed.
const FPS := 30
const SECONDS := 180

func _initialize():
	run.call_deferred()

func run():
	var args := OS.get_cmdline_user_args()
	var match_seed := 265 if args.is_empty() else args[0].to_int()
	seed(20261227)
	var game = load("res://Match.tscn").instantiate()
	game.random_seed = match_seed
	game.round_seconds = SECONDS
	game.max_rounds = 1
	root.add_child(game)
	game.use_manual_clock()
	game.audio.music_level = 0.0
	game.kit.quality = 0
	game.light_scale = 1.24
	game.adjust_light()
	root.scaling_3d_scale = 1.0
	game.toggle_play()
	game.career_penalty_applied = true
	var first := -1
	var zero := -1
	var result := -1
	var kicking := false
	var previous_phase := ""
	var last_hits := [0, 0]
	for frame in range((SECONDS + 12) * FPS):
		game.advance_frame(1.0 / FPS)
		for control in game.hud.buttons.values():
			control.visible = false
		game.hud.zoom_slider.visible = false
		if first < 0 and game.phase == "live":
			first = frame
		if zero < 0 and game.remaining <= 0.0:
			zero = frame
		if game.phase != previous_phase or frame % (FPS * 10) == 0 or last_hits != game.hits:
			print("ROUND ", frame, " ", game.phase, " ", game.current, " clock ", snappedf(game.remaining, 0.01), " hits ", game.hits, " downs ", game.downs)
			previous_phase = game.phase
			last_hits = game.hits.duplicate()
		if game.roo.kick >= 0.0 and not kicking:
			print("KICK ", frame)
		kicking = game.roo.kick >= 0.0
		if game.phase == "end":
			if result < 0:
				result = frame
			if frame >= result + 3 * FPS:
				break
		await process_frame
	var full := first >= 0 and zero - first == SECONDS * FPS and result >= zero
	print("RESULT full=", full, " seed=", match_seed, " first=", first, " zero=", zero, " result=", result, " frames=", Engine.get_frames_drawn(), " hits=", game.hits, " downs=", game.downs, " cards=", game.cards, " winner=", game.winner)
	game.queue_free()
	quit(0 if full else 2)
