extends SceneTree
## Record an uninterrupted minute of ordinary AI boxing, with game audio only.
const FPS := 30
const FRAMES := 60 * FPS

func _initialize():
	run.call_deferred()

func run():
	seed(20261227)
	var take := OS.get_environment("SHOT").to_int()
	var edges := [0, 320, 595, 990, 1284, 1680, FRAMES]
	var begin: int = edges[take]
	var end: int = edges[take+1]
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
	# Simulate every frame (including physics, audio and idle callbacks).
	# Suppress only the 3D draw pass until this shot starts.
	root.disable_3d = begin > 0
	var previous := -1
	for frame in range(end + 1):
		if frame == begin:
			root.disable_3d = false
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
		# In this offline replay the contact proxies lag the rendered poses.
		# Use the spectator's smoothed orbit without the ragdoll raycast
		# pulling the camera between the two fighters.
		var cam = b.camera
		var distance: float = cam.radius
		var focus: Vector3 = cam.target
		var yaw: float = cam.orbit
		var pitch: float = cam.elevation
		if mode == 5:
			var face = b.dynamics[0].rig
			var head: Vector3 = face.global_transform * face.get_bone_pose_position(2)
			focus = focus.lerp(head, 0.42) + Vector3.UP*0.043
			distance = 1.94 + 0.15*sin(frame*0.026)
			yaw = b.pair.rotation.y + 0.56 + 0.18*sin(frame*0.018)
			pitch = 0.138
		var direction := Vector3(sin(yaw)*cos(pitch), sin(pitch), cos(yaw)*cos(pitch))
		cam.global_position = focus + direction*maxf(1.80, distance)
		cam.look_at(focus)
		cam.walls(b)
		cam.reset_physics_interpolation()
		b.hud.visible = frame >= begin and mode != 5
		for control in b.hud.buttons.values():
			control.visible = false
		b.hud.zoom_slider.visible = false
		if b.active_speed != 1.0 or b.phase == "end" or not model.outfit.visible:
			quit(1)
			return
		if frame % 150 == 0:
			print("AT ", frame, " clock ", b.remaining, " ", b.phase, " hits ", b.hits)
		if frame == begin or frame == end:
			print("BOUNDARY ", frame, " ", b.phase, " ", b.current, " hits=", b.hits, " HP=", b.health, " time=", b.remaining, " pos=", b.pair.position)
		await process_frame
	print("RESULT frames_at_end=", Engine.get_frames_drawn(), " hits=", b.hits, " body=", model.body.name, " clock=", b.remaining, " rig=", model.body_rig.get_bone_count())
	b.queue_free()
	quit()
