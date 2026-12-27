extends SceneTree

func _initialize():
	run.call_deferred()

func snapshot(game, title, eye, focus, angle):
	var cam = game.camera
	cam.global_position = eye
	cam.fov = angle
	cam.look_at(focus)
	cam.reset_physics_interpolation()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(OS.get_environment("RUNNER_TEMP") + "/stills/"+title+".jpg", 0.99)
	print("SNAP ", title)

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
	var r = b.get_node("Rapi")
	if r.face == null or r.body == null:
		quit(1)
		return
	print("RAPI ",r.body.mesh.get_surface_count()," ",r.face.mesh.get_surface_count()," ",r.hair.get_bone_count())
	b.hud.visible = false
	DirAccess.make_dir_recursive_absolute(OS.get_environment("RUNNER_TEMP") + "/stills/")
	for frame in range(643):
		if frame == 36:
			b.toggle_play()
		b.advance_frame(1.0 / 30.0)
		b.hud.visible = false
		if frame in [5, 28, 67, 87, 181, 231, 329, 642]:
			var d = b.dynamics[0]
			var skull = d.rig.global_transform * d.rig.get_bone_pose(2)
			var point = skull.origin - Vector3.UP*0.13
			for view in [-0.86, -0.45, -0.17]:
				var axis = b.pair.basis * Vector3(cos(view), 0.22, sin(view))
				await snapshot(b,str(frame)+"_"+str(roundi(-view*100)),point+axis*1.16,point,40.0)
		if frame==5:
			await snapshot(b,"bar",Vector3(4.0,1.1,-4.65),Vector3(5.6,0.26,-8.0),40.0)
			await snapshot(b,"lounge",Vector3(5.0,0.97,1.84),Vector3(8.04,0.14,1.01),43.0)
	b.queue_free()
	await process_frame
	await process_frame
	quit()
