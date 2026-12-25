extends SceneTree
## Verifies the imported rooftop scene, preserved dynamic ropes and outfit clipping.
var failures := 0

func verify(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var packed := load("res://Match.tscn") as PackedScene
	verify(packed != null, "Match scene loads")
	if packed == null:
		quit(1)
		return

	var game := packed.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame

	var rooftop := game.get_node_or_null("NewRing/CreedRooftop")
	verify(rooftop != null, "Creed rooftop GLB instantiated")
	if rooftop != null:
		var meshes := rooftop.find_children("*", "MeshInstance3D", true, false)
		verify(not meshes.is_empty(), "rooftop contains visible mesh nodes")
		print("ROOFTOP MODEL — ", meshes.size(), " mesh nodes")
		for i in mini(meshes.size(), 24):
			var mesh := meshes[i] as MeshInstance3D
			print("  ", mesh.get_path(), " local AABB ", mesh.get_aabb())

	var old_ring := game.get_node_or_null("Ring")
	verify(old_ring != null, "legacy Ring.scn remains for dynamic ropes")
	if old_ring != null:
		for title in ["Corners", "Platform", "Floor", "Hall", "Windows", "Roof"]:
			var part := old_ring.get_node_or_null(title)
			verify(part != null, "legacy node exists: " + title)
			if part != null:
				verify(not part.visible, "legacy static part hidden: " + title)
		for side in 4:
			var rope := old_ring.get_node_or_null("Ropes%d" % side)
			verify(rope != null and rope.visible, "dynamic rope %d remains visible" % side)

	var outfit := game.secondary.get_node_or_null("Outfit") as MeshInstance3D
	verify(outfit != null, "Shiho Outfit mesh exists")
	if outfit != null:
		var material := outfit.material_override as ShaderMaterial
		verify(material != null, "Shiho outfit uses surface shader")
		if material != null:
			verify(material.get_shader_parameter("bare_torso") == true, "upper outfit clipping enabled")
			verify(material.get_shader_parameter("bare_lower") == true, "lower outfit clipping enabled")
			verify(is_equal_approx(float(material.get_shader_parameter("bare_lower_cut")), 1.02), "lower clip threshold")

	game.queue_free()
	await process_frame
	print("ROOFTOP / OUTFIT — ", failures, " errors")
	quit(1 if failures > 0 else 0)
