extends SceneTree
## Only the application resource is installed. No FBX, BVH or JSON in res://.
const Takes = preload("res://src/animation/capture/fight_takes.gd")

func _initialize():
	var args = OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass the absolute path to the sampled JSON after --")
		quit(1)
		return
	var doc = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not doc is Dictionary or doc.get("fps") != 60 or not doc.get("clips") is Dictionary:
		quit(1)
		return
	var takes = Takes.new()
	var keys = Takes.required()
	for key in Takes.OPTIONAL:
		if doc.clips.has(key):
			keys[key] = Takes.OPTIONAL[key]
	for key in keys:
		var data = PackedVector3Array()
		for row in doc.clips.get(key, []):
			if row.size() != Takes.stride(key):
				printerr("Unexpected joints in ", key)
				quit(1)
				return
			for v in row:
				data.append(Vector3(v[0],v[1],v[2]))
		takes.clips[key] = data
	if not takes.valid():
		printerr("Missing, short or unpaired source clips")
		quit(1)
		return
	var bank = Resource.new()
	bank.set_meta("fight_format", 1)
	bank.set_meta("takes", takes.clips)
	var err = ResourceSaver.save(bank, Takes.PATH, ResourceSaver.FLAG_COMPRESS)
	if err == OK:
		print("FIGHT_CAPTURE_OK ", takes.clips.size(), " clips")
	quit(err)
