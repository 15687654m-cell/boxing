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

	var game = packed.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame

	var rooftop := game.get_node_or_null("NewRing/CreedRooftop")
	verify(rooftop != null, "Creed rooftop GLB instantiated")
	if rooftop != null:
		var meshes := rooftop.find_children("*", "MeshInstance3D", true, false)
		verify(not meshes.is_empty(), "rooftop contains visible mesh nodes")
		var shadow_casters := 0
		for item in meshes:
			var mesh := item as MeshInstance3D
			if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				shadow_casters += 1
		verify(shadow_casters > 0, "architectural meshes cast shadows")
		print("ROOFTOP MODEL — ", meshes.size(), " mesh nodes / ", shadow_casters, " shadow casters")
		var canvas := rooftop.find_child("S_ArenaRing_Canvas_197", true, false) as MeshInstance3D
		verify(canvas != null, "imported ring canvas exists")
		if canvas != null:
			var canvas_point := canvas.global_transform * Vector3(0.0, 1.0, 0.0)
			verify(absf(canvas_point.y) < 0.025, "ring canvas top remains aligned with world floor Y=0")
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

	var npc_slots := game.get_node_or_null("NewRing/NPCSlots")
	verify(npc_slots != null, "NPC anchor container exists")
	if npc_slots != null:
		for slot_name in ["Bartender", "LoungeSpectator", "TableSpectator"]:
			var slot := npc_slots.get_node_or_null(slot_name) as Marker3D
			verify(slot != null, "NPC slot exists: " + slot_name)
			if slot != null:
				verify(slot.has_meta("asset_path"), "NPC slot has model path: " + slot_name)

	var world_env := game.get_node("World").environment as Environment
	verify(world_env.background_color.r < 0.1 and world_env.background_color.b < 0.2, "night environment is enabled")
	verify(game.get_node("Sun").shadow_enabled, "directional shadows enabled")
	verify(game.lighting.ring_spot != null and game.lighting.ring_spot.shadow_enabled, "ring spotlight with shadows enabled")
	verify(game.lighting.interior_lights.size() >= 4, "interior fill lights created")
	var visible_rig := game.secondary.get_node("Rigify") as Skeleton3D
	verify(visible_rig.scale.is_equal_approx(Vector3(0.96, 0.93, 0.96)), "visible Shiho rig proportions compressed")
	var contact_plane := game.get_node_or_null("ContactPlane") as StaticBody3D
	verify(contact_plane != null, "combat contact plane exists")
	if contact_plane != null:
		verify(absf(contact_plane.global_position.y) < 0.001, "combat contact plane remains at Y=0")
	var source_rig: Skeleton3D = game.dynamics[0].rig
	var right_foot := source_rig.global_transform * source_rig.get_bone_global_pose(5).origin
	var left_foot := source_rig.global_transform * source_rig.get_bone_global_pose(11).origin
	print("SHIHO FOOT ANKLES — ", right_foot.y, " / ", left_foot.y)
	verify(minf(right_foot.y, left_foot.y) > -0.05 and maxf(right_foot.y, left_foot.y) < 0.28, "Shiho ankle positions stay in the floor contact band")
	game.kit.quality = 0
	game.lighting.adjust(game)
	var all_shadow_disks_visible := true
	for disk in game.lighting.disks:
		all_shadow_disks_visible = all_shadow_disks_visible and disk.visible
	verify(all_shadow_disks_visible, "contact shadows remain visible on low graphics quality")
	game.kit.quality = 1
	game.lighting.adjust(game)

	# Every generated surface shader must receive a real texture sampler,
	# even when an imported source material has no albedo texture.
	for actor_index in game.kit.surface.size():
		for entry in game.kit.surface[actor_index]:
			var surface_material := entry[1] as ShaderMaterial
			verify(surface_material != null, "surface material exists")
			if surface_material != null:
				verify(surface_material.get_shader_parameter("atlas") is Texture2D, "surface atlas texture is non-null")

	var generated_hair := game.secondary.get_node_or_null("AnimeShortHair") as MeshInstance3D
	verify(generated_hair != null, "runtime anime hair exists after kit initialization")
	if generated_hair != null:
		verify(generated_hair.material_override is ShaderMaterial, "runtime anime hair keeps its own shader material")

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
