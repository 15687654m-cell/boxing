extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var b = load("res://Match.tscn").instantiate()
	root.add_child(b)
	b.use_manual_clock()
	var rig = b.secondary.get_node("Rigify")
	print("RIG ", rig.transform)
	for idx in rig.get_bone_count():
		var label: String = rig.get_bone_name(idx)
		if label.begins_with("DEF-") or label.begins_with("cf_s_bust") or label.contains("Eye"):
			print("BONE ",label," ",rig.get_bone_global_rest(idx).origin)
	for child in b.secondary.get_children():
		if child is MeshInstance3D:print("PART ",child.name," ",child.visible," ",child.layers," ",child.get_aabb())
	b.queue_free()
	quit()
