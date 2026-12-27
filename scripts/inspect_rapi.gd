extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var b = load("res://Match.tscn").instantiate()
	b.random_seed = 265
	root.add_child(b)
	b.use_manual_clock()
	b.audio.music_level = 0.0
	# The still pass advances many game ticks per display frame without an audio mixer.
	b.audio.has_output = false
	b.audio.enabled = false
	b.kit.quality = 0
	b.light_scale = 1.24
	b.adjust_light()
	root.scaling_3d_scale = 1.0
	var r = b.get_node("Rapi")
	if r.face == null or r.body == null:
		quit(1)
		return
	print("RAPI ",r.body.mesh.get_surface_count()," ",r.face.mesh.get_surface_count()," ",r.hair.get_bone_count())
	b.hud.visible = false
	b.toggle_play()
	var out = OS.get_environment("RUNNER_TEMP") + "/stills/"
	DirAccess.make_dir_recursive_absolute(out)
	for frame in range(670):
		b.advance_frame(1.0 / 30.0)
		b.hud.visible = false
		if frame in [0,30,51,110,194,249,316,642]:
			for view in ([0,5] if frame in [0,51,194,642] else [5]):
				b.camera.choose(view)
				b.camera.update_view(b, 2.0)
				if view == 5:
					var d = b.dynamics[0]
					var skull = d.rig.global_transform * d.rig.get_bone_pose(2)
					var point = skull.origin - Vector3.UP*0.16
					b.camera.global_position = point + (b.pair.basis * Vector3(1.0, 0.21, 0.78)).normalized()*1.52
					b.camera.look_at(point)
					b.camera.reset_physics_interpolation()
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(out+str(frame)+"_"+str(view)+".jpg",0.97)
				print("SNAP ", frame," ",view, " ",b.current)
		elif frame % 12 == 0:
			await process_frame
	b.audio.enabled = false
	b.queue_free()
	await process_frame
	await process_frame
	quit()
