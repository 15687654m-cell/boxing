extends MeshInstance3D
## FurniMesh seat, with its feet on the local floor and cushion at 0.48 m.
const SEAT = preload("res://assets/arena/CornerSeat.glb")

func _init():
	name = "CornerChair"
	var scene = SEAT.instantiate()
	var part = scene.find_children("*", "MeshInstance3D", true, false)[0]
	mesh = part.mesh
	scene.free()
	visible = false
