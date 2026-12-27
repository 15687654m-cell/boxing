extends SceneTree
## A short ringside view. Hold on the fighter before the opening bell.
const FPS := 30
const INTRO := 84
const LENGTH := INTRO + 11 * FPS

func _initialize():
	run.call_deferred()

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
