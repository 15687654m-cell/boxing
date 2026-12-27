extends SceneTree
## Record the same Shift + T sequence that is available from the main menu.
const FPS := 30

func _initialize():
	run.call_deferred()

func run():
	seed(20261227)
	var game = load("res://Match.tscn").instantiate()
	game.random_seed = 265
	root.add_child(game)
	game.use_manual_clock()
	game.audio.music_level = 0.0
	game.kit.quality = 0
	game.light_scale = 1.24
	game.adjust_light()
	root.scaling_3d_scale = 1.0
	game.toggle_demo(true, true)
	var finished := false
	var last := ""
	for frame in range(25 * FPS):
		game.advance_frame(1.0 / FPS)
		if not game.demo:
			finished = true
			break
		for control in game.hud.buttons.values():
			control.visible = false
		game.hud.zoom_slider.visible = false
		if last != game.current or frame % FPS == 0:
			print("ROUND ", frame, " ", game.phase, " ", game.current, " kick ", game.roo.kick, " hits ", game.hits)
			last = game.current
		await process_frame
	print("RESULT frames_at_end=", Engine.get_frames_drawn(), " complete=", finished)
	game.queue_free()
	quit(0 if finished else 1)
