extends SceneTree

var failures := 0
const TEXTURE_PATHS := [
	"res://assets/AtlasBody.res",
	"res://assets/AtlasHair.res",
	"res://assets/AtlasOutfit.res",
	"res://assets/AtlasTongue.res",
	"res://assets/RingColor.res",
	"res://assets/RingNormal.res",
	"res://assets/RingOrm.res",
	"res://assets/RockyFur.res",
	"res://assets/RockyKangaroo.res",
	"res://assets/RockyLashes.res"
]

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func run() -> void:
	print("GLES3 texture probe started.")
	for path in TEXTURE_PATHS:
		print("TEXTURE_BEGIN ", path)
		var resource := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		verify(resource != null, "resource loads: " + path)
		if resource == null:
			continue
		if not resource is Texture2D:
			print("TEXTURE_SKIP_NOT_TEXTURE ", path, " class=", resource.get_class())
			continue

		var texture := resource as Texture2D
		var dimensions := texture.get_size()
		verify(dimensions.x > 0 and dimensions.y > 0, "texture has non-zero dimensions: " + path)
		var rid := texture.get_rid()
		verify(rid.is_valid(), "texture RID is valid: " + path)
		var image := texture.get_image()
		verify(image != null and not image.is_empty(), "texture image data is readable: " + path)
		print("TEXTURE_OK ", path, " class=", texture.get_class(),
				" size=", dimensions, " rid_valid=", rid.is_valid(),
				" image_empty=", image == null or image.is_empty())
		await process_frame

	const DEPENDENCIES := [
		"res://Boxer.scn",
		"res://Rocky.scn",
		"res://Ring.scn",
		"res://Spectator.tscn",
		"res://Interface.tscn",
		"res://Reactions.scn",
		"res://Samples.scn",
		"res://Ringside.scn",
		"res://Impacts.scn",
		"res://RingAudio.scn"
	]
	for dependency_path in DEPENDENCIES:
		print("SCENE_DEPENDENCY_BEGIN ", dependency_path)
		var dependency_list := ResourceLoader.get_dependencies(dependency_path)
		print("SCENE_DEPENDENCIES ", dependency_path, " => ", dependency_list)
		var dependency := ResourceLoader.load(dependency_path, "", ResourceLoader.CACHE_MODE_IGNORE)
		verify(dependency != null, "dependency loads: " + dependency_path)
		if dependency is PackedScene:
			print("SCENE_DEPENDENCY_OK ", dependency_path)
		else:
			print("SCENE_DEPENDENCY_TYPE ", dependency_path, " class=", dependency.get_class() if dependency != null else "NULL")
		await process_frame

	print("MATCH_SCENE_BEGIN")
	var packed := load("res://Match.tscn") as PackedScene
	verify(packed != null, "Match.tscn loads under GLES3")
	if packed != null:
		var game := packed.instantiate()
		root.add_child(game)
		await process_frame
		await process_frame
		verify(game.get_node_or_null("Formation/Boxer") != null, "Boxer appears under GLES3")
		verify(game.get_node_or_null("NewRing/CreedRooftop") != null, "rooftop appears under GLES3")
		game.queue_free()
		await process_frame

	print("GLES3 texture probe finished: ", failures, " failures.")
	quit(1 if failures > 0 else 0)
