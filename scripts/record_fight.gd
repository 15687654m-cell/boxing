extends SceneTree
## Record a short, seeded exhibition round with Godot Movie Maker.
## godot --path . --write-movie fight.avi --fixed-fps 20 --resolution 832x468 -s res://scripts/record_fight.gd
const FPS := 20
var game

func _initialize():
	run.call_deferred()

func run():
	seed(20261227)
	game = load("res://Match.tscn").instantiate()
	game.random_seed = 265
	game.round_seconds = 15
	game.max_rounds = 1
	root.add_child(game)
	game.use_manual_clock()
	game.audio.music_level = 0.0
	game.kit.quality = 0
	game.light_scale = 1.15
	game.adjust_light()
	game.start_round()
	# This exhibition should never update the player's career.
	game.career_penalty_applied = true
	var finished := 0
	var last := ""
	var opening := true
	for frame in range(25 * FPS):
		game.advance_frame(1.0 / FPS)
		if opening and game.phase == "live":
			# Cue a two-foot kick in the first guard. Both AIs then take over.
			opening = false
			game.switch_motion("Guard", 0.18, game.Motion.BOOK.Guard.duration / 1.8)
			game.roo.next_kick = game.age + 0.30
		for control in game.hud.buttons.values():
			control.visible = false
		game.hud.zoom_slider.visible = false
		if last != game.current or frame % FPS == 0:
			print("ROUND ", frame, " ", game.phase, " ", game.current, " kick ", game.roo.kick, " hits ", game.hits)
			last = game.current
		if game.phase == "end":
			finished += 1
			if finished > FPS * 2:
				break
		await process_frame
	print("RESULT frames_at_end=", finished, " hits=", game.hits, " cards=", game.cards, " winner=", game.winner)
	game.queue_free()
	quit(0 if finished > 0 else 1)
