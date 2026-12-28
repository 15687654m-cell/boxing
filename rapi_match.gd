extends "res://new_boxer.gd"
## Match integration for the supplied RAP3 loader. Keep both source files intact.
var body: MeshInstance3D
var outfit: MeshInstance3D
var skin_mat: StandardMaterial3D
var fabric: StandardMaterial3D
var _links := {}
var _trunk := []

func _ready():
	super._ready()
	if face == null:
		return
	# These positions already use the actor's contact space. Don't inherit
	# the scale used to compress the original Shiho meshes.
	body_rig.transform = Transform3D.IDENTITY
	hair.transform = Transform3D.IDENTITY
	for key in ["DEF-Hips", "DEF-Spine", "DEF-Chest", "DEF-Neck", "DEF-Head"]:
		_trunk.append(body_rig.find_bone(key))
	pose_body()
	swing(0.0)

# Keep the BIN colours. Do not register Rapi with the damage or tint shader.
func game_skin(color, cloth):
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.75
	if cloth:
		fabric = mat
	else:
		skin_mat = mat
	return mat

func dress():
	pass

# The BIN stores the swimsuit as one surface of the same mesh as the hair
# and body. Split the surfaces once and share the original skin and binds.
func attach(parent, mesh, skin, title):
	if title != "RapiBody":
		return super.attach(parent, mesh, skin, title)
	var figure := ArrayMesh.new()
	var kit := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(i)
		var dest := kit if mat == fabric else figure
		dest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(i))
		dest.surface_set_material(dest.get_surface_count() - 1, mat)
	body = super.attach(parent, figure, skin, title)
	if kit.get_surface_count() > 0:
		outfit = super.attach(parent, kit, skin, "RapiOutfit")
	return body

func toggle_outfit():
	if outfit:
		outfit.visible = not outfit.visible

# The RAP3 skeleton uses flat, independent binds. Rebuild a two-link
# chain for each arm/leg and keep its intermediate twist points rigid.
func limb_turn(side, from, to, parent):
	var key: String = "DEF-" + side + " "
	if from in ["arm", "leg"]:
		var tip: String = "wrist" if from == "arm" else "ankle"
		var first: int = rig.find_bone(key + from)
		var middle: int = rig.find_bone(key + to)
		var last: int = rig.find_bone(key + tip)
		var start: Vector3 = rig.get_bone_global_pose(first).origin
		var guide: Vector3 = rig.get_bone_global_pose(middle).origin
		var goal: Vector3 = rig.get_bone_global_pose(last).origin
		var a: Vector3 = rig.get_bone_global_rest(first).origin
		var b: Vector3 = rig.get_bone_global_rest(middle).origin
		var c: Vector3 = rig.get_bone_global_rest(last).origin
		var upper := a.distance_to(b)
		var lower := b.distance_to(c)
		var ray := goal - start
		var axis := ray.normalized() if ray.length_squared() > 0.0000001 else Vector3.DOWN
		var length_now := clampf(ray.length(), absf(upper - lower) + 0.00001, upper + lower - 0.00001)
		# Follow the cuff or planted foot. At full reach the shoulder/hip
		# can shift slightly without lengthening any segment.
		start = goal - axis * length_now
		var along := (length_now*length_now + upper*upper - lower*lower)/(2.0*length_now)
		var pole := (guide - start).slide(axis)
		if pole.length_squared() < 0.0000001:
			pole = axis.cross(Vector3.RIGHT if absf(axis.x) < 0.95 else Vector3.UP)
		var pivot := start + axis*along + pole.normalized()*sqrt(maxf(0.0, upper*upper - along*along))
		_links[key + from] = [a, b, start, pivot]
		_links[key + to] = [b, c, pivot, goal]
	var pair: Array = _links[key + from]
	var before: Vector3 = parent * (pair[1] - pair[0])
	var after: Vector3 = pair[3] - pair[2]
	var turn: Basis = Basis(Quaternion(before.normalized(), after.normalized())) * parent
	return [turn.orthonormalized(), Vector3.ONE, pair[2], pair[0]]

func pose_body():
	super.pose_body()
	# The neck and spine also use fixed offsets. Preserve the rotations
	# and the local motion of both secondary chest binds from the loader.
	for k in range(1, _trunk.size()):
		var p: int = _trunk[k - 1]
		var j: int = _trunk[k]
		var delta: Transform3D = body_rig.get_bone_pose(p) * bound[p][2]
		var point: Vector3 = delta * body_rig.get_bone_rest(j).origin
		if k == 2:
			var shift: Vector3 = point - body_rig.get_bone_pose_position(j)
			for label in ["RapiBustL", "RapiBustR"]:
				var index: int = body_rig.find_bone(label)
				body_rig.set_bone_pose_position(index, body_rig.get_bone_pose_position(index) + shift)
		body_rig.set_bone_pose_position(j, point)

func moved(title):
	var j: int = body_rig.find_bone(title)
	return body_rig.get_bone_pose(j) * bound[j][2]

func swing_turn(basis):
	return basis.orthonormalized()
