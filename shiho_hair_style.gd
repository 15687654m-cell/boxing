extends Node3D
## Adds an actual layered bob mesh to Shiho, attached to the animated head bone.
## The imported hair remains in the scene for compatibility with hair_guard.gd,
## but is hidden so the new silhouette is the one rendered.

const HAIR_COLOR := Color(0.035, 0.025, 0.045, 1.0)
const HIGHLIGHT_COLOR := Color(0.075, 0.055, 0.085, 1.0)

var attachment: BoneAttachment3D

func _ready() -> void:
	var rig := get_parent().get_node_or_null("Rigify") as Skeleton3D
	if rig == null:
		push_warning("Shiho hair: Rigify skeleton was not found.")
		return

	var old_hair := get_parent().get_node_or_null("Hair") as MeshInstance3D
	if old_hair != null:
		old_hair.visible = false

	var head_bone := rig.find_bone("DEF-Head")
	if head_bone < 0:
		push_warning("Shiho hair: DEF-Head bone was not found.")
		return

	attachment = BoneAttachment3D.new()
	attachment.name = "ShihoLayeredBob"
	attachment.bone_name = "DEF-Head"
	rig.add_child(attachment)

	var dark := _make_material(HAIR_COLOR)
	var highlight := _make_material(HIGHLIGHT_COLOR)

	# Rounded crown: sits over the scalp and keeps a soft, natural silhouette.
	_add_ellipsoid("Crown", Vector3(0.0, 0.035, -0.012),
		Vector3(0.112, 0.125, 0.112), dark)

	# Layered rear section, cut into a curved bob ending around the nape.
	_add_ellipsoid("BackLayer", Vector3(0.0, -0.135, -0.047),
		Vector3(0.108, 0.185, 0.083), dark)
	_add_ellipsoid("BackLeftLayer", Vector3(-0.061, -0.155, -0.018),
		Vector3(0.058, 0.145, 0.075), dark)
	_add_ellipsoid("BackRightLayer", Vector3(0.061, -0.155, -0.018),
		Vector3(0.058, 0.145, 0.075), dark)

	# Side locks frame the cheeks and taper toward the jaw instead of forming
	# two straight, uniform curtains.
	_add_ellipsoid("LeftSideLock", Vector3(-0.096, -0.105, 0.048),
		Vector3(0.034, 0.178, 0.048), dark, -0.10)
	_add_ellipsoid("RightSideLock", Vector3(0.096, -0.105, 0.048),
		Vector3(0.034, 0.178, 0.048), dark, 0.10)
	_add_ellipsoid("LeftLayerTip", Vector3(-0.085, -0.225, 0.064),
		Vector3(0.027, 0.067, 0.038), highlight, -0.18)
	_add_ellipsoid("RightLayerTip", Vector3(0.085, -0.225, 0.064),
		Vector3(0.027, 0.067, 0.038), highlight, 0.18)

	# Swept, separated fringe. Three overlapping locks create a visible
	# layered fringe rather than a single flat band.
	_add_ellipsoid("FringeCenter", Vector3(0.0, 0.075, 0.092),
		Vector3(0.074, 0.048, 0.039), dark, -0.04)
	_add_ellipsoid("FringeLeft", Vector3(-0.052, 0.055, 0.086),
		Vector3(0.052, 0.043, 0.041), dark, -0.28)
	_add_ellipsoid("FringeRight", Vector3(0.052, 0.058, 0.086),
		Vector3(0.052, 0.043, 0.041), highlight, 0.22)

func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _add_ellipsoid(
	part_name: String,
	local_position: Vector3,
	local_scale: Vector3,
	material: StandardMaterial3D,
	roll: float = 0.0
) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12

	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = sphere
	part.material_override = material
	part.position = local_position
	part.scale = local_scale
	part.rotation.z = roll
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	attachment.add_child(part)
