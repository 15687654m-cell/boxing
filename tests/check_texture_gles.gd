extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func log_material_textures(label: String, material: Material) -> void:
	if material == null:
		return
	for property_info in material.get_property_list():
		var property_name: StringName = property_info["name"]
		var value = material.get(property_name)
		if value is Texture2D:
			var texture := value as Texture2D
			var rid := texture.get_rid()
			var dimensions := texture.get_size()
			verify(dimensions.x > 0.0 and dimensions.y > 0.0 and rid.is_valid(),
					"material texture has a valid RID and non-zero size: " + label + " / " + str(property_name))
			print("MATERIAL_TEXTURE ", label, " property=", property_name,
					" class=", texture.get_class(),
					" path=", texture.resource_path,
					" size=", dimensions,
					" rid_valid=", rid.is_valid(),
					" local_to_scene=", texture.resource_local_to_scene,
					" size_override=", texture.get("size_override"))

func inspect_model_textures(root_node: Node) -> void:
	for node in root_node.find_children("*", "MeshInstance3D", true, true):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		log_material_textures(str(mesh_instance.get_path()) + " override", mesh_instance.material_override)
		for surface_index in mesh_instance.mesh.get_surface_count():
			log_material_textures(str(mesh_instance.get_path()) + " surface " + str(surface_index),
					mesh_instance.get_active_material(surface_index))

func run() -> void:
	print("PROJECT_GLES_STARTUP_BEGIN")
	var packed := load("res://scenes/Match.tscn") as PackedScene
	verify(packed != null, "Match.tscn loads on GLES3")
	if packed == null:
		quit(1)
		return

	var game := packed.instantiate()
	root.add_child(game)
	game.random_seed = 1
	game.use_manual_clock()
	game.audio.enabled = false
	await process_frame
	await process_frame

	verify(game.get_node_or_null("Formation/Boxer") != null, "Boxer appears on GLES3")
	verify(game.get_node_or_null("Formation/Rocky") != null, "Rocky appears on GLES3")
	verify(game.get_node_or_null("NewRing/CreedRooftop") != null, "rooftop appears on GLES3")
	verify(game.get_node_or_null("Ring/Ropes0") != null, "dynamic ring ropes appear on GLES3")
	var boxer := game.get_node_or_null("Formation/Boxer") as Node3D
	if boxer != null:
		inspect_model_textures(boxer)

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
