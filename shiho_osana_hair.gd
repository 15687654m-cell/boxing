extends Node3D
## Attaches the supplied Osana hairstyle FBX to Shiho's existing head bone.
## The source FBX contains a HairRoot bone; its rest pose is aligned to the
## character's head so the imported hair rig follows head movement.

const HAIR_SCENE_PATH := "res://assets/osana_hair/OsanaHairNewNP.fbx"
const HAIR_TEXTURE_PATH := "res://assets/osana_hair/OsanaHairNew_NP.webp"
const HEAD_BONE_CANDIDATES: Array[String] = ["DEF-Head", "Head", "head", "ORG-Head"]
const HAIR_ROOT_BONE := "HairRoot"

@export_range(0.7, 1.3, 0.01) var fit_scale: float = 1.0
@export var fit_offset: Vector3 = Vector3.ZERO

var _installed := false

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	call_deferred("_install")

func _install() -> void:
	if _installed:
		return

	var boxer := get_parent() as Node3D
	if boxer == null:
		push_warning("Osana hair: boxer parent was not found.")
		return

	var rig := boxer.get_node_or_null("Rigify") as Skeleton3D
	if rig == null:
		push_warning("Osana hair: Rigify skeleton was not found; original hair remains visible.")
		return

	var head_index := -1
	for candidate in HEAD_BONE_CANDIDATES:
		head_index = rig.find_bone(candidate)
		if head_index >= 0:
			break
	if head_index < 0:
		push_warning("Osana hair: no compatible head bone was found; original hair remains visible.")
		return

	var attachment := BoneAttachment3D.new()
	attachment.name = "OsanaHairHeadAttachment"
	attachment.bone_name = rig.get_bone_name(head_index)
	rig.add_child(attachment)

		var hair_scene := load(HAIR_SCENE_PATH) as PackedScene
	if hair_scene == null:
		push_warning("Osana hair: FBX has not been imported yet; original hair remains visible.")
		return

	var imported_instance: Node = hair_scene.instantiate()
	if not (imported_instance is Node3D):
		attachment.queue_free()
		push_warning("Osana hair: FBX root is not Node3D; original hair remains visible.")
		return

	var imported_root := imported_instance as Node3D
	imported_root.name = "OsanaHairImported"
	attachment.add_child(imported_root)

	# Wait until Godot has updated the imported skeleton's transforms before
	# calculating the FBX HairRoot rest pose relative to the imported scene.
	await get_tree().process_frame

	if not _has_mesh(imported_root):
		attachment.queue_free()
		push_warning("Osana hair: FBX contains no renderable mesh; original hair remains visible.")
		return

	var source_skeleton := _find_skeleton(imported_root)
	if source_skeleton != null:
		var root_index := source_skeleton.find_bone(HAIR_ROOT_BONE)
		if root_index >= 0:
			var root_pose_in_scene: Transform3D = (
				imported_root.global_transform.affine_inverse()
				* source_skeleton.global_transform
				* source_skeleton.get_bone_global_rest(root_index)
			)
			var fit_transform := Transform3D(
				Basis.IDENTITY.scaled(Vector3.ONE * fit_scale),
				fit_offset
			)
			imported_root.transform = fit_transform * root_pose_in_scene.affine_inverse()
		else:
			push_warning("Osana hair: HairRoot bone not found; using exported FBX origin.")
			imported_root.scale = Vector3.ONE * fit_scale
			imported_root.position = fit_offset
	else:
		push_warning("Osana hair: no internal skeleton found; using exported FBX origin.")
		imported_root.scale = Vector3.ONE * fit_scale
		imported_root.position = fit_offset

	var hair_texture := load(HAIR_TEXTURE_PATH) as Texture2D
	if hair_texture == null:
		attachment.queue_free()
		push_warning("Osana hair: texture is not imported yet; original hair remains visible.")
		return
	_apply_texture(imported_root, hair_texture)

	# Hide the original mesh only after the replacement has been instantiated
	# and a renderable mesh has been verified.
	var original_hair := boxer.get_node_or_null("Hair")
	if original_hair is GeometryInstance3D:
		(original_hair as GeometryInstance3D).visible = false
	elif original_hair != null:
		original_hair.hide()

	_installed = true

func _has_mesh(node: Node) -> bool:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return true
	for child in node.get_children():
		if _has_mesh(child):
			return true
	return false

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _apply_texture(node: Node, hair_texture: Texture2D) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture = hair_texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.82
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	_apply_material_recursive(node, material)

func _apply_material_recursive(node: Node, material: StandardMaterial3D) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				mesh_instance.set_surface_override_material(surface_index, material)
	for child in node.get_children():
		_apply_material_recursive(child, material)
