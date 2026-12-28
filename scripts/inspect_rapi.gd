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
	b.advance_frame(0.06)
	var bar = b.bar_service
	await snapshot(b, "bar", Vector3(3.9,1.05,-4.21), Vector3(5.48,0.12,-6.84), 36)
	await snapshot(b, "sleep", Vector3(3.56,0.54,-7.41), Vector3(4.79,0.13,-6.63), 40)
	await snapshot(b, "counter", Vector3(5.65,0.79,-8.51), Vector3(5.58,0.2,-6.59), 42)
	await snapshot(b, "server", Vector3(7.43,0.64,-7.72), Vector3(6.34,0.18,-6.53), 42)
	await snapshot(b, "duo", Vector3(5.52,0.65,-7.76), Vector3(5.53,0.19,-6.54), 54)
	bar.tick(14.38, "ready")
	await snapshot(b, "drink", Vector3(5.62,0.54,-8.25), Vector3(5.58,0.19,-6.5), 46)
	await snapshot(b, "sip", Vector3(3.67,0.63,-7.93), Vector3(4.81,0.21,-6.51), 37)
	bar.begin_round(0)
	bar.tick(4.01, "live")
	for sec in [1.32, 2.55, 5.2, 8.52, 9.55, 14.0, 19.1]:
		bar.since_call = sec
		bar.serve_pose()
		var look = bar.server.position + Vector3.UP*0.93
		if sec < 3:
			await snapshot(b,"stand"+str(sec),look+Vector3(-1.6,0.97,1.5),look,47)
		elif sec < 7 or sec > 12:
			await snapshot(b,"walk"+str(sec),look+Vector3(-1.5,0.74,2.4),look,44)
		else:
			await snapshot(b,"serve"+str(sec),Vector3(5.35,0.93,3.54),Vector3(7.12,-0.01,1.38),44)
			await snapshot(b,"glass"+str(sec),Vector3(7.15,0.69,3.5),Vector3(7.27,-0.11,1.43),44)
	var d = b.dynamics[0]
	var skull = d.rig.global_transform * d.rig.get_bone_pose(2)
	var point = skull.origin - Vector3.UP*0.24
	var axis = b.pair.basis * Vector3(cos(-0.45), 0.22, sin(-0.45))
	await snapshot(b,"642",point+axis*1.52,point,40.0)
	b.hud.show()
	b.hud.toggle_kit()
	await snapshot(b, "locker",point+axis*1.52,point,40.0)
	b.hud.hide()
	b.hud.close_panels()
	b.toggle_play()
	for frame in range(210):
		b.advance_frame(1.0/30)
		if frame in [27,93,151,208]:
			var center = (b.dynamics[0].hands[0].global_position + b.dynamics[1].hands[0].global_position)*0.5
			await snapshot(b, "outfit"+str(frame),center+b.pair.basis*Vector3(0.71,0.38,2.4),center,39)
	b.queue_free()
	await process_frame
	await process_frame
	quit()
