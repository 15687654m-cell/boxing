extends SceneTree
func _initialize():
	var d = load("res://Rocky.scn").instantiate()
	root.add_child(d)
	var rig = d.get_node("Skeleton3D")
	var anim = d.get_node("AnimationPlayer")
	anim.play("Guard")
	anim.advance(0.0)
	for i in rig.get_bone_count():
		print("BONE ",i," ",rig.get_bone_name(i)," ",rig.get_bone_pose_position(i))
	d.queue_free()
	quit()
