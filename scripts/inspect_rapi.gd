extends SceneTree

func _initialize():
	run.call_deferred()

func snap(b, title, yaw, dist, drop):
	var cam = b.camera
	var model = b.get_node("Rapi")
	var hip = model.rig.global_transform * model.rig.get_bone_global_pose(model.rig.find_bone("DEF-Hips")).origin
	var head = model.rig.global_transform * model.rig.get_bone_global_pose(model.rig.find_bone("DEF-Head")).origin
	var focus = hip.lerp(head,0.68) - Vector3.UP*drop
	cam.global_position = focus + b.pair.basis * Vector3(cos(yaw),0.17,sin(yaw))*dist
	cam.fov = 40
	cam.look_at(focus)
	cam.reset_physics_interpolation()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(OS.get_environment("RUNNER_TEMP") + "/stills/"+title+".jpg", 0.98)
	print("SNAP ", title," ",b.phase, " ",b.current)

func run():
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
	DirAccess.make_dir_recursive_absolute(OS.get_environment("RUNNER_TEMP") + "/stills/")
	b.toggle_demo()
	var last = ""
	var step = 0
	for frame in range(1080):
		b.advance_frame(1.0/30.0)
		b.hud.hide()
		if not b.demo:break
		if b.phase + b.current != last:
			last = b.phase + b.current
			step = 0
		if frame == 5:
			await snap(b,"642",0.75,1.76,0.06)
		if (b.phase == "live" and step in [9,20] and b.current != "Guard") or (b.phase == "break" and step in [70,125]) or (b.phase in ["down","clinch"] and step in [26,54]):
			await snap(b,"f"+str(frame),1.25,2.38,0.28)
		step += 1
	b.queue_free()
	await process_frame
	quit()
