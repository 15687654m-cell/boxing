extends SceneTree
## Record a short, seeded exhibition round with Godot Movie Maker.
## godot --path . --write-movie fight.avi --fixed-fps 30 --resolution 1280x720 -s res://scripts/record_fight.gd
const FPS := 30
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
	game.light_scale = 1.24
	game.adjust_light()
	root.scaling_3d_scale = 1.0
	game.start_round()
	# This exhibition should never update the player's career.
	game.career_penalty_applied = true
	var finished := 0
	var min_distance := INF
	var last := ""
	var opening := true
	for frame in range(25 * FPS):
		game.advance_frame(1.0 / FPS)
		if opening and game.phase == "live":
			# Cue a two-foot kick in the first guard. Both AIs then take over.
			opening = false
			game.switch_motion("Guard", 0.18, game.Motion.BOOK.Guard.duration / 1.8)
			game.roo.next_kick = game.age + 0.30
		if game.phase == "live":
			min_distance = minf(min_distance, game.camera.position.distance_to(game.camera.target))
			if game.roo.kick > 0.46 and game.roo.kick < 0.56:
				var gap := INF
				for foot in game.contacts.core[1]:
					if foot.skin_bone not in [71, 83]:continue
					for torso in game.contacts.core[0]:
						if torso.skin_bone in [0, 1]:
							gap = minf(gap, game.contacts.offset(foot, torso).length() - foot.r - torso.r)
				print("TEST_KICK frame ", frame, " surface gap ", gap, " hits ", game.hits)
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
	print("MIN_CAMERA_RANGE ", min_distance)
	print("RESULT frames_at_end=", finished, " hits=", game.hits, " cards=", game.cards, " winner=", game.winner)
	game.queue_free()
	quit(0 if finished > 0 else 1)
