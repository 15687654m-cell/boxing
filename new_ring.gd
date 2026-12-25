extends Node3D
## Instantiates the Creed rooftop environment while retaining the four
## deformable rope meshes from Ring.scn.
const FILE := "res://creed_rooftop.glb"
const LIFT := 0.0 # The imported model's canvas is authored at y = 0.
const HIDE: Array[String] = []

func _ready() -> void:
	var model := open_model()
	if model == null:
		notice("Не удалось загрузить creed_rooftop.glb. Проверь, что файл лежит в корне проекта.")
		return

	model.name = "CreedRooftop"
	add_child(model)
	position.y = LIFT

	# Use the game's lighting and keep the replacement environment inexpensive.
	for part in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_part := part as MeshInstance3D
		mesh_part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	for pattern in HIDE:
		for part in model.find_children(pattern, "", true, false):
			part.visible = false

	# Keep Ring/Ropes0..3 alive: ring_ropes.gd deforms these meshes on impact.
	# Hide only the static geometry that the imported environment replaces.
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

func open_model() -> Node3D:
	if ResourceLoader.exists(FILE):
		var packed := load(FILE) as PackedScene
		if packed != null:
			return packed.instantiate() as Node3D

	# Fallback for a fresh checkout before the GLB import cache exists.
	if FileAccess.file_exists(FILE):
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(FILE, state) == OK:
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
