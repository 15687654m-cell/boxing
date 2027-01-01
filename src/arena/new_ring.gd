extends Node3D
## Creed rooftop environment plus the original deformable ropes.
const FILE := "res://assets/arena/creed_rooftop.glb"
const LIFT := 0.0 # The GLB canvas and combat floor are both at Y=0.
const HIDE: Array[String] = []
const NPC_SLOTS := [
	{"name": "Bartender", "asset": "res://assets/npcs/bartender.glb", "position": Vector3(5.6, -1.0, -8.0), "yaw": 0.0},
	{"name": "LoungeSpectator", "asset": "res://assets/npcs/lounge_spectator.glb", "position": Vector3(8.04, -1.0, 1.01), "yaw": -1.224},
	{"name": "TableSpectator", "asset": "res://assets/npcs/table_spectator.glb", "position": Vector3(-7.5, -1.0, 5.0), "yaw": -0.98}
]

func _ready() -> void:
	var model := open_model()
	if model == null:
		notice("Не удалось загрузить creed_rooftop.glb. Проверь папку assets/arena.")
		return
	model.name = "CreedRooftop"
	add_child(model)
	position.y = LIFT

	# Large architecture and furniture cast shadows. Small props and translucent
	# glass stay non-casters to keep the Compatibility renderer efficient.
	var shadow_casters := 0
	for part in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_part := part as MeshInstance3D
		var bounds := mesh_part.get_aabb()
		var extent := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		var material := mesh_part.get_active_material(0)
		var translucent := false
		if material is BaseMaterial3D:
			translucent = (material as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		var casts := extent >= 0.55 and not translucent
		mesh_part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if casts:
			shadow_casters += 1
	print("ROOFTOP SHADOW CASTERS — ", shadow_casters)

	merge(model)

	for pattern in HIDE:
		for part in model.find_children(pattern, "", true, false):
			part.visible = false

	# Keep Ring/Ropes0..3 alive: ring_ropes.gd deforms these meshes on impact.
	var old_ring := get_parent().get_node_or_null("Ring")
	if old_ring == null:
		notice("Не найдена старая сцена Ring.scn: новая арена загружена без замены старой.")
		return
	for title in ["Corners", "Platform", "Floor", "Hall", "Windows", "Roof"]:
		var old_part := old_ring.get_node_or_null(title)
		if old_part != null:
			old_part.visible = false
		else:
			push_warning("Ring replacement: node Ring/%s was not found." % title)

	_create_npc_slots()

func _create_npc_slots() -> void:
	var slots := Node3D.new()
	slots.name = "NPCSlots"
	add_child(slots)
	for definition in NPC_SLOTS:
		var anchor := Marker3D.new()
		anchor.name = definition["name"]
		anchor.position = definition["position"]
		anchor.rotation.y = float(definition["yaw"])
		anchor.set_meta("asset_path", definition["asset"])
		slots.add_child(anchor)

		# The table seat stays vacant until its optional model is supplied.
		var asset_path: String = definition["asset"]
		var character := open_model(asset_path)
		if character == null:
			if anchor.name != "TableSpectator" or FileAccess.file_exists(asset_path):
				push_warning("NPC slot %s: failed to load %s" % [anchor.name, asset_path])
			continue
		character.name = "Character"
		anchor.add_child(character)
		for part in character.find_children("*", "MeshInstance3D", true, false):
			(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var brain := preload("res://src/arena/npc.gd").new()
		brain.name = "Routine"
		brain.game = get_parent()
		brain.bartender = definition["name"] == "Bartender"
		character.add_child(brain)

# Hundreds of small objects cost one draw call each, for every shadowed light.
# Join everything that shares a material into one mesh.
func merge(model: Node3D) -> void:
	var tools := {}
	var parts := model.find_children("*", "MeshInstance3D", true, false)
	# The canvas has its own material. Keep its transform for floor alignment.
	parts.erase(model.find_child("S_ArenaRing_Canvas_197", true, false))
	var into := model.global_transform.affine_inverse()
	for part in parts:
		var place: Transform3D = into * part.global_transform
		for s in part.mesh.get_surface_count():
			var key := [part.get_active_material(s), part.cast_shadow]
			if not tools.has(key):
				tools[key] = SurfaceTool.new()
			var source: Mesh = part.mesh
			var index: int = s
			if place.basis.determinant() < 0.0: # mirrored: keep the front faces in front
				var arrays: Array = source.surface_get_arrays(s)
				var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				for i in range(0, order.size(), 3):
					var swap := order[i + 1]
					order[i + 1] = order[i + 2]
					order[i + 2] = swap
				arrays[Mesh.ARRAY_INDEX] = order
				var flipped := ArrayMesh.new()
				flipped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				source = flipped
				index = 0
			tools[key].append_from(source, index, place)
	for key in tools:
		var joined := MeshInstance3D.new()
		joined.mesh = tools[key].commit()
		joined.material_override = key[0]
		joined.cast_shadow = key[1]
		model.add_child(joined)
	for part in parts:
		part.get_parent().remove_child(part)
		part.queue_free()

func open_model(path: String = FILE) -> Node3D:
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			return packed.instantiate() as Node3D
	# Fallback for a fresh checkout before the GLB import cache exists.
	if FileAccess.file_exists(path):
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(path, state) == OK:
			return document.generate_scene(state) as Node3D
	return null

func notice(message: String) -> void:
	push_warning(message)
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.text = message
	label.position = Vector2(20, 130)
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color.RED)
	layer.add_child(label)
	add_child(layer)
