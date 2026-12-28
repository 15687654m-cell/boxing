extends SceneTree

func _initialize():
	run.call_deferred()

func put(buf, pose):
	for v in [pose.basis.x,pose.basis.y,pose.basis.z,pose.origin]:
		for i in 3:
			buf.put_float(v[i])

func run():
	var b = load("res://Match.tscn").instantiate()
	b.random_seed = 265
	root.add_child(b)
	b.use_manual_clock()
	b.audio.music_level = 0.0
	b.audio.enabled = false
	b.audio.has_output = false
	var avatar = b.get_node("Rapi")
	var rig = avatar.body.get_parent()
	var skin = avatar.body.skin
	var ids = []
	for i in skin.get_bind_count():
		var id = rig.find_bone(skin.get_bind_name(i))
		ids.append(id)
		print("BONE ",rig.get_bone_name(id)," ",rig.get_bone_global_rest(id).origin)
	for mode in 2:
		b.reset_match()
		b.toggle_demo(mode == 1)
		for frame in range(1200 if not mode else 830):
			b.advance_frame(1.0/30)
			if not b.demo:
				break
			if frame%18 != 5:continue
			var data = StreamPeerBuffer.new()
			for i in ids.size():
				put(data,rig.get_bone_global_pose(ids[i])*skin.get_bind_pose(i))
			for glove in ["LeftGlove","RightGlove"]:
				put(data,avatar.actor.get_node(glove).transform)
			print("DEFORM ",mode,"_",frame," ",b.phase," ",b.current," ",Marshalls.raw_to_base64(data.data_array))
	b.queue_free()
	await process_frame
	quit()
