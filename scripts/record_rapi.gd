extends SceneTree
## An in-engine tour of the bar. Pass --ring after -- for the original fight-only cut.
const FPS := 30
const INTRO := 84
const LENGTH := INTRO + 11 * FPS

func _initialize():
	if "--ring" in OS.get_cmdline_user_args():
		run.call_deferred()
	else:
		tour.call_deferred()

func run():
	seed(20261227)
	var b = load("res://Match.tscn").instantiate()
	b.random_seed = 265
	root.add_child(b)
	b.use_manual_clock()
	b.audio.music_level = 0.0
	b.kit.quality = 1
	b.light_scale = 1.24
	b.adjust_light()
	root.scaling_3d_scale = 1.0
	var model = b.get_node("Rapi")
	if model.face == null or model.body == null:
		quit(1)
		return
	var anchor: Vector3
	for frame in range(LENGTH):
		if frame == INTRO:
			b.toggle_play()
			b.career_penalty_applied = true
			b.camera.choose(0)
			b.camera.update_view(b, 2.0)
		b.advance_frame(1.0 / FPS)
		b.hud.visible = frame >= INTRO
		for control in b.hud.buttons.values():
			control.visible = false
		b.hud.zoom_slider.visible = false
		if frame < INTRO:
			var d = b.dynamics[0]
			var skull = d.rig.global_transform * d.rig.get_bone_pose(2)
			var t = float(frame) / INTRO
			var target = skull.origin - Vector3.UP*(0.059+0.19*t)
			if not frame:
				anchor = target
			anchor = anchor.lerp(target, 0.13)
			var yaw = 0.13 + 0.7*t
			var axis = b.pair.basis * Vector3(cos(yaw), 0.21, sin(yaw))
			b.camera.global_position = anchor + axis.normalized()*(0.91 + 0.68*t)
			b.camera.fov = 43.0
			b.camera.look_at(anchor)
			b.camera.reset_physics_interpolation()
		await process_frame
	print("RESULT frames_at_end=", Engine.get_frames_drawn(), " hits=", b.hits, " body=", model.body.name, " clock=", b.remaining)
	b.queue_free()
	quit()

func frame_view(camera, eye, target, fov):
	camera.global_position = eye
	camera.fov = fov
	camera.look_at(target)
	camera.reset_physics_interpolation()

func tour():
	var b = load("res://Match.tscn").instantiate()
	b.random_seed = 265
	root.add_child(b)
	b.use_manual_clock()
	b.audio.music_level = 0.0
	b.audio.enabled = false
	b.audio.has_output = false
	b.kit.quality = 1
	b.light_scale = 1.24
	b.adjust_light()
	root.scaling_3d_scale = 1.0
	var bar = b.bar_service
	var cam = b.camera
	b.toggle_play()
	b.career_penalty_applied = true
	# Cue a successful order only in this recording. Game odds are unchanged.
	bar.begin_round(0)
	bar.delay = 500.0
	bar.clock = 7.7
	for frame in range(22 * FPS):
		var t = float(frame)/FPS
		if frame == 9*FPS:
			bar.delay = 0.0
		if frame == 20*FPS:
			for i in range(188):
				b.advance_frame(1.0/FPS)
		b.advance_frame(1.0/FPS)
		b.hud.hide()
		if t < 2.3:
			var d = b.dynamics[0]
			var skull = d.rig.global_transform * d.rig.get_bone_pose(2)
			var point = skull.origin - Vector3.UP*0.22
			var axis = b.pair.basis * Vector3(cos(-0.67+t*0.14),0.22,sin(-0.67+t*0.14))
			frame_view(cam,point+axis*1.52,point,40.0)
		elif t < 4.0:
			frame_view(cam,Vector3(3.92+0.19*(t-2.3),1.04,-4.21),Vector3(5.47,0.12,-6.84),36)
		elif t < 8.95:
			frame_view(cam,Vector3(3.46+0.107*(t-4.0),0.64,-7.70),Vector3(4.81,0.20,-6.58),40)
		elif t < 10.1:
			frame_view(cam,Vector3(5.5,0.79,1.73),Vector3(8.04,0.14,1.01),38)
		elif t < 12.7:
			frame_view(cam,Vector3(5.05,0.83,-4.74),Vector3(6.53,0.04,-6.11),48)
		elif t < 16.9:
			var look = bar.server.position + Vector3.UP*0.96
			frame_view(cam,look+Vector3(-1.39+0.25*(t-12.7),0.55,2.4),look,43.0)
		elif t < 20.0:
			frame_view(cam,Vector3(5.17+0.19*(t-16.9),0.87,3.54),Vector3(7.12,-0.01,1.38),44)
		else:
			frame_view(cam,Vector3(4.05,0.98,-4.04),Vector3(5.73,0.15,-6.66),39)
		await process_frame
	print("RESULT frames_at_end=", Engine.get_frames_drawn(), " delivered=", bar.delivered)
	var success = bar.delivered
	b.queue_free()
	await process_frame
	quit(0 if success else 1)
