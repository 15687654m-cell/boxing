extends Node3D
## The whole Creed rooftop bar instead of the old hall and ring. The model is
## already in metres, with the ring canvas at height 0. The old ropes stay,
## because they bend under the boxers.
const FILE="res://creed_rooftop.glb"
const LIFT=0.0 # scene up (+) or down (-), metres
const HIDE=[] # parts of the new scene to hide, e.g. ["Ceiling*","Roof*"]

func _ready():
	var model=open_model()
	if model==null:
		notice("Здание не загружено: игра не видит файл creed_rooftop.glb рядом с Match.tscn")
		return
	add_child(model)
	position.y=LIFT
	# The game has its own lights: the roof must not put the ring in shadow.
	for part in model.find_children("*","MeshInstance3D",true,false):
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for pattern in HIDE:
		for part in model.find_children(pattern,"",true,false):
			part.visible=false
	for title in ["Corners","Platform","Floor","Hall","Windows","Roof"]:
		get_parent().get_node("Ring/"+title).visible=false

func open_model():
	if ResourceLoader.exists(FILE):
		var scene=load(FILE)
		if scene:return scene.instantiate()
	# The file is there but Godot has not imported it yet: read it directly.
	if FileAccess.file_exists(FILE):
		var reader=GLTFDocument.new()
		var state=GLTFState.new()
		if reader.append_from_file(FILE,state)==OK:return reader.generate_scene(state)
	return null

# Show the problem on screen, not only in the editor's console.
func notice(message):
	push_warning(message)
	var layer=CanvasLayer.new()
	var label=Label.new()
	label.text=message
	label.position=Vector2(20,130)
	label.add_theme_font_size_override("font_size",22)
	label.add_theme_color_override("font_color",Color.RED)
	layer.add_child(label)
	add_child(layer)
