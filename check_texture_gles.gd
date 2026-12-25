extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func run() -> void:
	print("PROJECT_GLES_STARTUP_BEGIN")
	var packed := load("res://Match.tscn") as PackedScene
	verify(packed != null, "Match.tscn loads on GLES3")
	if packed == null:
		quit(1)
		return

	var game := packed.instantiate()
	game.random_seed = 1
	game.use_manual_clock()
	root.add_child(game)
	game.audio.enabled = false
	await process_frame
	await process_frame

	verify(game.get_node_or_null("Formation/Boxer") != null, "Boxer appears on GLES3")
	verify(game.get_node_or_null("Formation/Rocky") != null, "Rocky appears on GLES3")
	verify(game.get_node_or_null("NewRing/CreedRooftop") != null, "rooftop appears on GLES3")
	verify(game.get_node_or_null("Ring/Ropes0") != null, "dynamic ring ropes appear on GLES3")

	const TEXTURE_PATHS := [
		"res://assets/AtlasBody.res",
		"res://assets/AtlasHair.res",
		"res://assets/AtlasOutfit.res",
		"res://assets/AtlasTongue.res",
		"res://assets/RingColor.res",
		"res://assets/RingNormal.res",
		"res://assets/RingOrm.res",
		"res://assets/RockyFur.res"
	]
	for path in TEXTURE_PATHS:
		var texture := ResourceLoader.load(path) as Texture2D
		verify(texture != null, "texture resource resolves after Match startup: " + path)
		if texture == null:
			continue
		var rid := texture.get_rid()
		var image := texture.get_image()
		var override_value = texture.get("size_override")
		print("TEXTURE_AFTER_START ", path,
				" class=", texture.get_class(),
				" dimensions=", texture.get_size(),
				" rid_valid=", rid.is_valid(),
				" local_to_scene=", texture.resource_local_to_scene,
				" size_override=", override_value,
				" image_empty=", image == null or image.is_empty())

	game.queue_free()
	await process_frame
	print("PROJECT_GLES_STARTUP_FINISHED failures=", failures)
	quit(1 if failures > 0 else 0)
