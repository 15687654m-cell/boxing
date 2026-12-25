extends Node3D
## Loads the supplied nested ZIP/OBJ and keeps the separate hair mesh aligned
## with DEF-Head in the character-root coordinate space.

const ARCHIVE := "res://anime-style-short-hair.zip"
const INNER_ARCHIVE := "user://anime_hair_inner.zip"
const HEAD_BONE := "DEF-Head"

var actor_root: Node3D
var rig: Skeleton3D
var head_index := -1
var hair_material: ShaderMaterial
var hair_instance: MeshInstance3D
var hair_to_bone := Transform3D.IDENTITY
# Slightly widen the cap and extend the fringe vertically so it follows the
# head silhouette instead of reading as a small rigid helmet.
var fit_scale := Vector3(0.86, 0.90, 0.86)
# Lower the front edge over the forehead and bring the hairline forward.
var fit_offset := Vector3(0.0, -0.020, 0.012)
var previous_angles := Vector2.ZERO
var spring := Vector2.ZERO
var spring_velocity := Vector2.ZERO
var clock := 0.0

func install(actor: Node) -> bool:
	actor_root = actor as Node3D
	if actor_root == null:
		push_warning("Anime hair: actor root is not a Node3D.")
		return false

	rig = actor_root.get_node_or_null("Rigify") as Skeleton3D
	if rig == null:
		push_warning("Anime hair: direct child Rigify Skeleton3D was not found.")
		return false

	head_index = rig.find_bone(HEAD_BONE)
	if head_index < 0:
		push_warning("Anime hair: bone DEF-Head was not found.")
		return false

	var obj_text := _read_nested_obj()
	if obj_text.is_empty():
		push_warning("Anime hair: OBJ was not found in anime-style-short-hair.zip.")
		return false

	var hair_mesh := _build_mesh(obj_text)
	if hair_mesh == null:
		push_warning("Anime hair: OBJ mesh could not be built.")
		return false

	# The hair node is parented directly to the character root. Its transform
	# below is therefore expressed in exactly the same local space as Rigify.
	# Do not parent it to Rigify: that would inherit Rigify's visual scale.
	process_priority = 1000
	hair_instance = MeshInstance3D.new()
	hair_instance.name = "AnimeShortHair"
	hair_instance.mesh = hair_mesh

	# OBJ vertices are authored in skeleton space. Fit the source mesh around
	# the head's rest origin, then convert the result into DEF-Head local space.
	var head_rest: Transform3D = rig.get_bone_global_rest(head_index)
	var fit_origin := head_rest.origin * (Vector3.ONE - fit_scale) + fit_offset
	var fit_transform := Transform3D(
		Basis.from_scale(fit_scale),
		fit_origin
	)
	hair_to_bone = head_rest.affine_inverse() * fit_transform

	hair_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	hair_material = _make_hair_material()
	hair_instance.material_override = hair_material
	actor_root.add_child(hair_instance)

	# skeleton_updated fires after the final skeleton pose has been calculated.
	if not rig.skeleton_updated.is_connected(_follow_head):
		rig.skeleton_updated.connect(_follow_head)
	_follow_head()

	var initial_euler: Vector3 = rig.get_bone_global_pose(head_index).basis.get_euler()
	previous_angles = Vector2(initial_euler.x, initial_euler.y)
	set_process(true)
	return true

func _follow_head() -> void:
	if actor_root == null or rig == null or hair_instance == null or head_index < 0:
		return

	# get_bone_global_pose() is relative to the Skeleton3D node, not the
	# character. Convert Skeleton3D-local -> character-root-local. Remove only
	# Rigify's node scale, while retaining its translation and orientation.
	var skeleton_to_actor: Transform3D = rig.transform
	skeleton_to_actor.basis = skeleton_to_actor.basis.orthonormalized()
	hair_instance.transform = skeleton_to_actor * rig.get_bone_global_pose(head_index) * hair_to_bone

func _read_nested_obj() -> String:
	var outer := ZIPReader.new()
	if outer.open(ARCHIVE) != OK:
		push_warning("Anime hair: cannot open " + ARCHIVE)
		return ""

	var inner_bytes: PackedByteArray = outer.read_file("source/rambut pendek.zip")
	outer.close()
	if inner_bytes.is_empty():
		push_warning("Anime hair: source/rambut pendek.zip is missing from the outer archive.")
		return ""

	var inner_file := FileAccess.open(INNER_ARCHIVE, FileAccess.WRITE)
	if inner_file == null:
		push_warning("Anime hair: cannot write temporary inner archive.")
		return ""
	inner_file.store_buffer(inner_bytes)
	inner_file.close()

	var inner := ZIPReader.new()
	if inner.open(INNER_ARCHIVE) != OK:
		push_warning("Anime hair: cannot open the inner hairstyle archive.")
		return ""

	var obj_bytes: PackedByteArray = inner.read_file("rambut pendek.obj")
	inner.close()
	if obj_bytes.is_empty():
		push_warning("Anime hair: rambut pendek.obj is missing from the inner archive.")
		return ""
	return obj_bytes.get_string_from_utf8()

func _build_mesh(source: String) -> ArrayMesh:
	var vertices: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var normals: Array[Vector3] = []
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	for raw_line in source.split("\n"):
		var line := raw_line.strip_edges().replace("\t", " ")
		if line.is_empty() or line.begins_with("#"):
			continue
		var fields := line.split(" ", false)
		if fields.is_empty():
			continue

		match fields[0]:
			"v":
				if fields.size() >= 4:
					vertices.append(Vector3(float(fields[1]), float(fields[2]), float(fields[3])))
			"vt":
				if fields.size() >= 3:
					uvs.append(Vector2(float(fields[1]), 1.0 - float(fields[2])))
			"vn":
				if fields.size() >= 4:
					normals.append(Vector3(float(fields[1]), float(fields[2]), float(fields[3])).normalized())
			"f":
				if fields.size() < 4:
					continue
				# The supplied OBJ uses triangles and quads; fan triangulation
				# also handles convex n-gons.
				for i in range(2, fields.size() - 1):
					# Match Godot's own OBJ importer: reverse the first two
					# vertices of each triangle so front faces use Godot's
					# clockwise winding. Keep UVs and normals attached to tokens.
					if not _add_obj_vertex(surface, fields[i], vertices, uvs, normals):
						return null
					if not _add_obj_vertex(surface, fields[1], vertices, uvs, normals):
						return null
					if not _add_obj_vertex(surface, fields[i + 1], vertices, uvs, normals):
						return null

	if vertices.is_empty() or uvs.is_empty() or normals.is_empty():
		return null

	surface.generate_tangents()
	return surface.commit()

func _add_obj_vertex(surface: SurfaceTool, token: String, vertices: Array[Vector3],
		uvs: Array[Vector2], normals: Array[Vector3]) -> bool:
	var parts := token.split("/")
	if parts.is_empty() or parts.size() < 3:
		return false

	var vi := _resolve_obj_index(int(parts[0]), vertices.size())
	var ti := _resolve_obj_index(int(parts[1]), uvs.size())
	var ni := _resolve_obj_index(int(parts[2]), normals.size())
	if vi < 0 or vi >= vertices.size():
		return false
	if ti < 0 or ti >= uvs.size():
		return false
	if ni < 0 or ni >= normals.size():
		return false

	surface.set_uv(uvs[ti])
	surface.set_normal(normals[ni])
	surface.add_vertex(vertices[vi])
	return true

func _resolve_obj_index(index: int, count: int) -> int:
	if index > 0:
		return index - 1
	if index < 0:
		return count + index
	return -1

func _make_hair_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_back;
uniform float motion_time = 0.0;
uniform vec2 sway = vec2(0.0);
void vertex() {
	float crown = smoothstep(1.535, 1.785, VERTEX.y);
	VERTEX.x += crown * (sway.x * 0.024 + sin(motion_time * 8.0 + VERTEX.z * 20.0) * 0.0025);
	VERTEX.z += crown * (sway.y * 0.028 + sin(motion_time * 7.0 + VERTEX.x * 17.0) * 0.0035);
}
void fragment() {
	ALBEDO = vec3(0.025, 0.032, 0.055);
	ROUGHNESS = 0.48;
	SPECULAR = 0.42;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material

func _process(delta: float) -> void:
	if rig == null or head_index < 0 or hair_material == null:
		return

	clock += delta
	_follow_head()

	var euler: Vector3 = rig.get_bone_global_pose(head_index).basis.get_euler()
	var angles := Vector2(euler.x, euler.y)
	var angular_speed := Vector2(
		wrapf(angles.x - previous_angles.x, -PI, PI),
		wrapf(angles.y - previous_angles.y, -PI, PI)
	) / maxf(delta, 0.0001)
	previous_angles = angles

	# A damped spring makes only the upper tuft lag behind head turns.
	var target := Vector2(-angular_speed.y, angular_speed.x) * 0.075
	target = target.limit_length(1.0)
	spring_velocity += (target - spring) * 34.0 * delta
	spring_velocity *= exp(-8.5 * delta)
	spring += spring_velocity * delta
	spring = spring.limit_length(1.0)

	hair_material.set_shader_parameter("motion_time", clock)
	hair_material.set_shader_parameter("sway", spring)
