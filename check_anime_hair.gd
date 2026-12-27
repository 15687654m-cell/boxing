extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func verify(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", label)

func run() -> void:
	var packed := load("res://Match.tscn") as PackedScene
	verify(packed != null, "Match.tscn loads")
	if packed == null:
		quit(1)
		return

	var game = packed.instantiate()
	root.add_child(game)
	game.random_seed = 1
	game.use_manual_clock()
	game.audio.enabled = false
	await process_frame

	var boxer := game.get_node_or_null("Formation/Boxer") as Node3D
	verify(boxer != null, "Boxer instance exists")
	if boxer == null:
		_finish()
		return

	var runtime := boxer.get_node_or_null("AnimeHairRuntime")
	verify(runtime != null, "AnimeHairRuntime was installed")
	var hair := boxer.get_node_or_null("AnimeShortHair") as MeshInstance3D
	verify(hair != null, "AnimeShortHair is parented to the character root")
	if runtime != null:
		var hair_fit_scale: Vector3 = runtime.get("fit_scale")
		var hair_fit_offset: Vector3 = runtime.get("fit_offset")
		verify(hair_fit_scale.is_equal_approx(Vector3(0.86, 0.90, 0.86)), "hair proportions are fitted to head width and fringe height")
		verify(hair_fit_offset.y < -0.015 and hair_fit_offset.z > 0.0, "hairline sits lower and slightly forward over the forehead")
	if hair == null:
		_finish()
		return

	verify(hair.mesh != null, "hair mesh exists")
	if hair.mesh == null or hair.mesh.get_surface_count() == 0:
		_finish()
		return

	var arrays := hair.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	verify(vertices.size() > 0 and vertices.size() % 3 == 0, "mesh has complete triangle data")
	verify(normals.size() == vertices.size(), "every hair vertex has a normal")
	verify(uvs.size() == vertices.size(), "every hair vertex has UV coordinates")

	var wrong_winding := 0
	var degenerate := 0
	for i in range(0, vertices.size() - 2, 3):
		var face_normal := (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i])
		if face_normal.length_squared() < 0.0000000000000001:
			degenerate += 1
			continue
		var average_normal := (normals[i] + normals[i + 1] + normals[i + 2]).normalized()
		if face_normal.dot(average_normal) >= 0.0:
			wrong_winding += 1
	verify(wrong_winding == 0, "all non-degenerate triangles use Godot front-face winding")

	var rig := boxer.get_node_or_null("Rigify") as Skeleton3D
	verify(rig != null, "Rigify skeleton exists")
	if rig != null and runtime != null:
		var head_index := rig.find_bone("DEF-Head")
		verify(head_index >= 0, "DEF-Head bone exists")
		if head_index >= 0:
			runtime.call("_follow_head")
			var skeleton_to_actor := rig.transform
			skeleton_to_actor.basis = skeleton_to_actor.basis.orthonormalized()
			var hair_to_bone: Transform3D = runtime.get("hair_to_bone")
			var expected := skeleton_to_actor * rig.get_bone_global_pose(head_index) * hair_to_bone
			var actual := hair.transform
			var origin_error := actual.origin.distance_to(expected.origin)
			var basis_error := maxf(
				maxf((actual.basis.x - expected.basis.x).length(), (actual.basis.y - expected.basis.y).length()),
				(actual.basis.z - expected.basis.z).length()
			)
			verify(origin_error < 0.00001 and basis_error < 0.00001, "hair transform follows DEF-Head in character-root space")

	print("Anime hair test: ", int(float(vertices.size()) / 3.0), " triangles; ", degenerate, " degenerate triangles; ", wrong_winding, " winding errors.")
	_finish()

func _finish() -> void:
	if failures == 0:
		print("Anime hair checks passed.")
		quit(0)
	else:
		printerr("Anime hair checks failed: ", failures)
		quit(1)
