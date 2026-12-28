extends SceneTree
## Record an uninterrupted minute of ordinary AI boxing, with game audio only.
const FPS := 30
const FRAMES := 60 * FPS

func _initialize():
	run.call_deferred()

func run():
	var short := "--stills" in OS.get_cmdline_user_args()
	var b = load("res://Match.tscn").instantiate()
	b.random_seed = 265
	root.add_child(b)
	b.use_manual_clock()
	b.audio.music_level = 0.0
	b.audio.music.stop()
	b.audio.music.stream = null
	b.kit.quality = 1
	b.light_scale = 1.12
	b.adjust_light()
	root.scaling_3d_scale = 1.0
	var model = b.get_node("Rapi")
	if model.face == null or model.body == null or not model.outfit.visible or model.body_rig.get_bone_count() != 35:
		quit(1)
		return
	model.rng.seed = 265
	b.toggle_play()
	b.career_penalty_applied = true
	var stills := [0, 29, 68, 99, 121, 183, 212, 224, 292, 442, 511, 604, 648, 701, 772, 844, 921, 1309, 1342, 1575, 1736, 1799]
	if short:
		DirAccess.make_dir_recursive_absolute(OS.get_environment("RUNNER_TEMP") + "/stills/")
		b.audio.has_output = false
	var previous := -1
	for frame in range(FRAMES + 3):
		# Cuts only affect the spectator. The simulation always advances by 1/30 s.
		var mode := 0
		if frame < 86 or (frame >= 595 and frame < 722) or (frame >= 1284 and frame < 1422):
			mode = 5
		elif (frame >= 320 and frame < 505) or (frame >= 990 and frame < 1145) or frame >= 1680:
			mode = 1
		var cut := mode != previous
		if cut:
			b.camera.choose(mode)
			previous = mode
		b.advance_frame(1.0 / FPS)
		if cut:
			b.camera.update_view(b, 2.0)
		b.hud.visible = mode != 5
		for control in b.hud.buttons.values():
			control.visible = false
		b.hud.zoom_slider.visible = false
		if b.active_speed != 1.0 or b.phase == "end" or not model.outfit.visible:
			quit(1)
			return
		if frame % 150 == 0:
			print("AT ", frame, " clock ", b.remaining, " ", b.phase, " hits ", b.hits)
		if short:
			if frame in stills:
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(OS.get_environment("RUNNER_TEMP") + "/stills/%04d.jpg"%frame, 0.94)
		else:
			await process_frame
	print("RESULT frames_at_end=", Engine.get_frames_drawn(), " hits=", b.hits, " body=", model.body.name, " clock=", b.remaining, " rig=", model.body_rig.get_bone_count())
	b.queue_free()
	quit()
