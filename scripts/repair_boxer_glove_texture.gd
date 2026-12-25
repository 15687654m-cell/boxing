extends SceneTree

const SCENE_PATH := "res://Boxer.scn"
const TEMP_PATH := "res://Boxer.repaired.scn"
const GLOVE_PATHS := [
	"RightGlove/Leather",
	"LeftGlove/Leather"
]

var fallback_texture: Texture2D
var replacements := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var packed := ResourceLoader.load(SCENE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		printerr("BOXER_REPAIR_FAIL: Could not load ", SCENE_PATH)
		quit(1)
		return

	var boxer := packed.instantiate()
	for node_path in GLOVE_PATHS:
		var glove_mesh := boxer.get_node_or_null(node_path) as MeshInstance3D
		if glove_mesh == null or glove_mesh.mesh == null:
			printerr("BOXER_REPAIR_FAIL: Missing glove mesh ", node_path)
			quit(1)
			return

		var repaired_mesh := glove_mesh.mesh.duplicate(true) as ArrayMesh
		if repaired_mesh == null:
			printerr("BOXER_REPAIR_FAIL: Expected ArrayMesh at ", node_path)
			quit(1)
			return

		var changed := false
		for surface_index in repaired_mesh.get_surface_count():
			var source_material := repaired_mesh.surface_get_material(surface_index) as ShaderMaterial
			if source_material == null:
				continue

			var source_texture = source_material.get_shader_parameter("leather")
			if not _texture_is_invalid(source_texture):
				continue

			var safe_material := source_material.duplicate(true) as ShaderMaterial
			safe_material.set_shader_parameter("leather", _make_fallback_texture())
			repaired_mesh.surface_set_material(surface_index, safe_material)
			replacements += 1
			changed = true
			print("BOXER_REPAIR_REPLACED: ", node_path, " surface=", surface_index)

		if changed:
			glove_mesh.mesh = repaired_mesh

	if replacements == 0:
		print("BOXER_REPAIR_NOT_NEEDED: All glove leather textures already have valid dimensions.")
		boxer.queue_free()
		quit(0)
		return

	var repaired_scene := PackedScene.new()
	var pack_error := repaired_scene.pack(boxer)
	if pack_error != OK:
		printerr("BOXER_REPAIR_FAIL: PackedScene.pack returned ", pack_error)
		quit(1)
		return

	var save_error := ResourceSaver.save(repaired_scene, TEMP_PATH)
	if save_error != OK:
		printerr("BOXER_REPAIR_FAIL: ResourceSaver.save returned ", save_error)
		quit(1)
		return

	# Replace the original binary scene only after the repaired scene was saved.
	var original_absolute := ProjectSettings.globalize_path(SCENE_PATH)
	var temp_absolute := ProjectSettings.globalize_path(TEMP_PATH)
	var remove_error := DirAccess.remove_absolute(original_absolute)
	if remove_error != OK:
		printerr("BOXER_REPAIR_FAIL: Could not remove original Boxer.scn: ", remove_error)
		quit(1)
		return

	var rename_error := DirAccess.rename_absolute(temp_absolute, original_absolute)
	if rename_error != OK:
		printerr("BOXER_REPAIR_FAIL: Could not install repaired Boxer.scn: ", rename_error)
		quit(1)
		return

	print("BOXER_REPAIR_OK: Replaced ", replacements, " empty glove texture reference(s).")
	boxer.queue_free()
	quit(0)

func _texture_is_invalid(value: Variant) -> bool:
	if value == null or not value is Texture2D:
		return true
	var texture := value as Texture2D
	var dimensions := texture.get_size()
	return dimensions.x <= 0.0 or dimensions.y <= 0.0 or not texture.get_rid().is_valid()

func _make_fallback_texture() -> Texture2D:
	if fallback_texture != null:
		return fallback_texture

	# Warm leather grain. The shader uses the warm red channel as its tint mask.
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var grain := float((x * 13 + y * 7 + (x * y) % 5) % 7) * 0.004
			var seam := 0.012 if y % 8 == 0 else 0.0
			image.set_pixel(x, y, Color(0.36 + grain, 0.105 + grain * 0.35, 0.052 + seam, 1.0))
	fallback_texture = ImageTexture.create_from_image(image)
	return fallback_texture
