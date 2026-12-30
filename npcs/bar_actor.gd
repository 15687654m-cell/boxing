extends Skeleton3D
## The two models share the layout of the joints, but keep their own proportions.
## Bind points and primary weights are in model space. Each joint has a global pose.
const JOINTS = ["Hips", "Spine", "Head", "ArmL", "ElbowL", "HandL", "ThighL", "KneeL", "FootL",
	"ArmR", "ElbowR", "HandR", "ThighR", "KneeR", "FootR"]
var rest := PackedVector3Array()
var head_frame := Transform3D.IDENTITY
var spine := Transform3D.IDENTITY

func _init(asset: Resource):
	var stream := StreamPeerBuffer.new()
	var packed: PackedByteArray = asset.get_meta("packed")
	stream.data_array = packed.decompress(asset.get_meta("size"), FileAccess.COMPRESSION_ZSTD)
	var skin := Skin.new()
	for title in JOINTS:
		var joint = add_bone(title)
		var point := Vector3(stream.get_float(), stream.get_float(), stream.get_float())
		rest.append(point)
		set_bone_rest(joint, Transform3D(Basis.IDENTITY, point))
		skin.add_bind(joint, Transform3D(Basis.IDENTITY, -point))
	reset_bone_poses()
	var model := ArrayMesh.new()
	for i in stream.get_32():
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.hex(stream.get_u32())
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.74
		var size := stream.get_32()
		if size:
			var image := Image.new()
			if image.load_jpg_from_buffer(stream.get_data(size)[1]) == OK:
				image.generate_mipmaps()
				mat.albedo_texture = ImageTexture.create_from_image(image)
		var count := stream.get_32()
		var indices := stream.get_32()
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vectors(stream, count)
		data[Mesh.ARRAY_NORMAL] = vectors(stream, count)
		data[Mesh.ARRAY_TEX_UV] = coordinates(stream, count)
		data[Mesh.ARRAY_BONES] = stream.get_data(count * 16)[1].to_int32_array()
		data[Mesh.ARRAY_WEIGHTS] = stream.get_data(count * 16)[1].to_float32_array()
		data[Mesh.ARRAY_INDEX] = stream.get_data(indices * 4)[1].to_int32_array()
		model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		model.surface_set_material(i, mat)
	assert(stream.get_available_bytes() == 0)
	var character := MeshInstance3D.new()
	character.name = "Character"
	character.mesh = model
	character.skin = skin
	character.skeleton = NodePath("..")
	character.custom_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3, 2))
	character.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(character)

func place(index: int, point: Vector3, turn: Basis):
	set_bone_pose_position(index, point)
	set_bone_pose_rotation(index, turn.get_rotation_quaternion())

func pose(sitting: float, lean: float, nod: float, turn: float, stride: float, lift: float, crouch := 0.):
	var pelvis := Vector3(0, lerpf(rest[0].y, 0.852, sitting) + lift-crouch, 0)
	place(0, pelvis, Basis.IDENTITY)
	var base := pelvis + rest[1] - rest[0]
	var bend := Basis(Vector3.RIGHT, lean)
	place(1, base, bend)
	spine = Transform3D(bend, base - bend * rest[1])
	var neck := spine * rest[2]
	var look := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, nod)
	place(2, neck, look)
	head_frame = Transform3D(look, neck)
	for side in [1, -1]:
		var j := 6 if side == 1 else 12
		var hip := pelvis + rest[j] - rest[0]
		var thigh := Basis(Vector3.RIGHT, -1.20 * sitting + side * stride)
		var knee := hip + thigh * (rest[j+1] - rest[j])
		var calf := Basis(Vector3.RIGHT, 0.23 * sitting + side * stride * 0.55 + maxf(0, -side * stride) * 0.45)
		if crouch > 0.:
			# Keep both shoes on the floor when bending to the low table.
			var ankle := knee + calf*(rest[j+2]-rest[j+1]) + Vector3.UP*crouch
			var axis := (ankle-hip).normalized()
			var length := hip.distance_to(ankle)
			var upper := rest[j+1]-rest[j]
			var lower := rest[j+2]-rest[j+1]
			var along := (upper.length_squared()-lower.length_squared()+length*length)/(2.*length)
			var height := sqrt(maxf(0.,upper.length_squared()-along*along))
			knee = hip+axis*along+Vector3.BACK.slide(axis).normalized()*height
			thigh = Basis(Quaternion(upper.normalized(),(knee-hip).normalized()))
			calf = Basis(Quaternion(lower.normalized(),(ankle-knee).normalized()))
		place(j, hip, thigh)
		place(j+1, knee, calf)
		place(j+2, knee + calf * (rest[j+2] - rest[j+1]), Basis.IDENTITY)

# Two-bone reach with a lateral elbow pole. Targets refer to the centre of the palm.
func reach(side: int, palm: Vector3, direction: Vector3):
	var i := 3 if side == 1 else 9
	var shoulder := spine * rest[i]
	var upper := rest[i+1] - rest[i]
	var lower := rest[i+2] - rest[i+1]
	var axis := palm - direction.normalized() * 0.057 - shoulder
	var length := clampf(axis.length(), absf(upper.length()-lower.length())+0.001, upper.length()+lower.length()-0.001)
	axis = axis.normalized()
	var along := (upper.length_squared() - lower.length_squared() + length*length) / (2.0*length)
	var pole := Vector3(0.6*side, -1.0, -0.4).slide(axis).normalized()
	var elbow := shoulder + axis*along + pole*sqrt(maxf(0, upper.length_squared()-along*along))
	var wrist := shoulder + axis*length
	place(i, shoulder, Basis(Quaternion(upper.normalized(), (elbow-shoulder).normalized())))
	place(i+1, elbow, Basis(Quaternion(lower.normalized(), (wrist-elbow).normalized())))
	place(i+2, wrist, Basis(Quaternion(lower.normalized(), direction.normalized())))

func vectors(stream, count):
	var raw = stream.get_data(count * 12)[1].to_float32_array()
	var result := PackedVector3Array()
	result.resize(count)
	for i in count:
		result[i] = Vector3(raw[i*3], raw[i*3+1], raw[i*3+2])
	return result

func coordinates(stream, count):
	var raw = stream.get_data(count * 8)[1].to_float32_array()
	var result := PackedVector2Array()
	result.resize(count)
	for i in count:
		result[i] = Vector2(raw[i*2], raw[i*2+1])
	return result
