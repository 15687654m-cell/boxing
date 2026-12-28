extends SceneTree

func _initialize():
	run.call_deferred()

var anchor := Vector3.ZERO

func snap(b, title, yaw, dist, drop):
	var cam = b.camera
	var model = b.get_node("Rapi")
	var hip = model.rig.global_transform * model.rig.get_bone_global_pose(model.rig.find_bone("DEF-Hips")).origin
	var head = model.rig.global_transform * model.rig.get_bone_global_pose(model.rig.find_bone("DEF-Head")).origin
	var focus = hip.lerp(head,0.68) - Vector3.UP*drop
	if title == "642" or title in ["pose000", "pose034", "pose061", "pose121"]:
		anchor = focus
	else:
		anchor = anchor.lerp(focus, 0.19)
	cam.global_position = anchor + b.pair.basis * Vector3(cos(yaw),0.17,sin(yaw))*dist
	cam.fov = 40
	cam.look_at(anchor)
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
	var number = 0
	for frame in range(360):
		b.advance_frame(1.0/30.0)
		b.hud.hide()
		if frame == 0:
			await snap(b,"642",0.86,1.81,0.12)
		if frame >= 2 and frame < 36:
			await snap(b,"pose%03d"%number,0.84+0.009*frame,1.89+0.013*frame,0.16)
		elif frame >= 91 and frame < 118:
			await snap(b,"pose%03d"%number,1.39,2.52,0.29)
		elif frame >= 195 and frame < 255:
			await snap(b,"pose%03d"%number,1.27,2.68,0.30)
		elif frame >= 303 and frame < 359:
			await snap(b,"pose%03d"%number,1.18,2.66,0.30)
		else:
			continue
		number += 1
	print("CAPTURED ", number)
	b.queue_free()
	await process_frame
	quit()
