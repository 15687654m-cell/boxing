extends SceneTree

const SCENE_PATH := "res://scenes/fighters/Boxer.scn"
const TEMP_PATH := "res://scenes/fighters/Boxer.repaired.scn"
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
			boxer.free()
			quit(1)
			return

		# Repair the instance override as well as mesh surface materials. The
		# broken PortableCompressedTexture2D was serialized into both places.
		var old_override: Material = glove_mesh.material_override
		var safe_override := _repair_material(old_override, node_path + " override")
		if safe_override != old_override:
			glove_mesh.material_override = safe_override

		var repaired_mesh := glove_mesh.mesh.duplicate(true) as Mesh
		if repaired_mesh == null:
			printerr("BOXER_REPAIR_FAIL: Could not duplicate mesh at ", node_path)
			boxer.free()
			quit(1)
			return

		var mesh_changed := false
		for surface_index in repaired_mesh.get_surface_count():
			var old_material: Material = repaired_mesh.surface_get_material(surface_index)
			var safe_material := _repair_material(old_material, node_path + " surface " + str(surface_index))
			if safe_material != old_material:
				repaired_mesh.surface_set_material(surface_index, safe_material)
				mesh_changed = true

		if mesh_changed:
			glove_mesh.mesh = repaired_mesh

	if replacements == 0:
		print("BOXER_REPAIR_NOT_NEEDED: All glove leather textures already have valid dimensions.")
		boxer.free()
		quit(0)
		return

	var repaired_scene := PackedScene.new()
	var pack_error := repaired_scene.pack(boxer)
	if pack_error != OK:
		printerr("BOXER_REPAIR_FAIL: PackedScene.pack returned ", pack_error)
		boxer.free()
		quit(1)
		return

	var save_error := ResourceSaver.save(repaired_scene, TEMP_PATH)
	if save_error != OK:
		printerr("BOXER_REPAIR_FAIL: ResourceSaver.save returned ", save_error)
		boxer.free()
		quit(1)
		return

	# Reload the temporary scene and verify the replacement texture is valid
	# before replacing the original binary resource.
	var verification_scene := ResourceLoader.load(TEMP_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if verification_scene == null:
		printerr("BOXER_REPAIR_FAIL: Could not reload repaired scene.")
		boxer.free()
		quit(1)
		return

	var verification_boxer := verification_scene.instantiate()
	for node_path in GLOVE_PATHS:
		var glove_mesh := verification_boxer.get_node_or_null(node_path) as MeshInstance3D
		if glove_mesh == null:
			printerr("BOXER_REPAIR_FAIL: Repaired scene is missing ", node_path)
			verification_boxer.free()
			boxer.free()
			quit(1)
			return
		var materials: Array[Material] = [glove_mesh.material_override]
		for surface_index in glove_mesh.mesh.get_surface_count():
			materials.append(glove_mesh.get_active_material(surface_index))
		for material in materials:
			if material is ShaderMaterial:
				var texture := (material as ShaderMaterial).get_shader_parameter("leather") as Texture2D
				if texture == null or texture.get_size().x <= 0.0 or texture.get_size().y <= 0.0 or texture.get_image().is_empty():
					printerr("BOXER_REPAIR_FAIL: Repaired glove still has an invalid leather texture at ", node_path)
					verification_boxer.free()
					boxer.free()
					quit(1)
					return

	verification_boxer.free()
	boxer.free()

	# Replace the original binary scene only after the repaired scene was saved
	# and reloaded successfully.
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
	quit(0)

func _repair_material(material: Material, label: String) -> Material:
	if not material is ShaderMaterial:
		return material
	var shader_material := material as ShaderMaterial
	var source_texture = shader_material.get_shader_parameter("leather")
	if not _texture_is_invalid(source_texture):
		return material

	var safe_material := shader_material.duplicate(true) as ShaderMaterial
	safe_material.set_shader_parameter("leather", _make_fallback_texture())
	replacements += 1
	print("BOXER_REPAIR_REPLACED: ", label)
	return safe_material

func _texture_is_invalid(value: Variant) -> bool:
	if value == null or not value is Texture2D:
		return true
	var texture := value as Texture2D
	var dimensions := texture.get_size()
	if dimensions.x <= 0.0 or dimensions.y <= 0.0:
		return true
	if not texture.get_rid().is_valid():
		return true
	var image := texture.get_image()
	return image == null or image.is_empty()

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
