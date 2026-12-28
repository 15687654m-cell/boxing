extends Skeleton3D
## Rapi's own rotation-only chains. Rigify supplies directions and effectors in
## actor space. Its translations, twist segments and render scale stay separate.
const LEFT = 5
const RIGHT = 16
const TRUNK = [-1, 0, 1, 2, 3]
# Each side has collar, upper arm, forearm, hand, elbow helper,
# thigh, shin, foot, knee helper, hip helper and shoulder helper.
const LIMB = [-1, 0, 1, 2, 1, -1, 5, 6, 5, -1, 0]
var rest := PackedVector3Array()
var frames: Array[Basis] = []
var points := PackedVector3Array()
var driver: Skeleton3D
var source := {}
var inverse := {}
var gloves: Array

func build(actor: Node3D, names: Array, anchors: PackedVector3Array, skin: Skin) -> bool:
	name = "RapiRig"
	if names.size() != RIGHT + LIMB.size():
		return false
	driver = actor.get_node("Rigify")
	gloves = [actor.get_node("LeftGlove"), actor.get_node("RightGlove")]
	rest = anchors
	for i in names.size():
		var parent_index: int
		if i < LEFT:
			parent_index = TRUNK[i]
		else:
			var start := LEFT if i < RIGHT else RIGHT
			var offset := i - start
			parent_index = start + LIMB[offset]
			if LIMB[offset] < 0:
				parent_index = 2 if offset == 0 else 0
		add_bone(names[i])
		var local := anchors[i]
		if parent_index >= 0:
			set_bone_parent(i, parent_index)
			local -= anchors[parent_index]
		set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
		skin.add_named_bind(names[i], Transform3D(Basis.IDENTITY, -anchors[i]))
		frames.append(Basis.IDENTITY)
		points.append(anchors[i])
	for key in [0, 2, 4, LEFT+1, LEFT+2, LEFT+5, LEFT+6, LEFT+7, RIGHT+1, RIGHT+2, RIGHT+5, RIGHT+6, RIGHT+7]:
		var j := driver.find_bone(names[key])
		if j < 0:
			return false
		source[key] = j
		inverse[key] = driver.get_bone_global_rest(j).affine_inverse()
	reset_bone_poses()
	return true

func rotation_of(i: int) -> Basis:
	return (driver.get_bone_global_pose(source[i]) * inverse[i]).basis.orthonormalized()

func position_of(i: int) -> Vector3:
	return driver.get_bone_global_pose(source[i]).origin

# In the pose only the pelvis may translate. Local offsets are always the
# imported rest offsets, including at the extra pivots which share a joint.
func rotate_joint(i: int, axes: Basis):
	var p := get_bone_parent(i)
	frames[i] = axes.orthonormalized()
	var local := frames[i]
	if p >= 0:
		points[i] = points[p] + frames[p] * (rest[i] - rest[p])
		local = frames[p].transposed() * frames[i]
	set_bone_pose_rotation(i, local.get_rotation_quaternion().normalized())

func aim(frame: Basis, original: Vector3, target: Vector3) -> Basis:
	if target.length_squared() < 0.0000001:
		return frame
	return Basis(Quaternion((frame * original).normalized(), target.normalized())) * frame

func sync():
	points[0] = position_of(0)
	set_bone_pose_position(0, points[0])
	var hips := rotation_of(0)
	var chest := rotation_of(2)
	rotate_joint(0, hips)
	var spine_base := points[0] + hips * (rest[1] - rest[0])
	var back := aim(chest, rest[2] - rest[1], position_of(2) - spine_base)
	rotate_joint(1, hips.slerp(back, 0.81))
	rotate_joint(2, chest)
	var head := rotation_of(4)
	rotate_joint(3, chest.slerp(head, 0.46))
	rotate_joint(4, head)
	for start in [LEFT, RIGHT]:
		arm(start)
		leg(start)

# Solve the hinge on the circle at which two constant-length links meet.
# The recorded elbow/knee selects the bend plane, including during a fall.
func hinge(root: Vector3, end: Vector3, guide: Vector3, fallback: Vector3, a: float, b: float) -> Vector3:
	var ray := end - root
	if ray.length_squared() < 0.0000001:
		return root + fallback.normalized()*a
	var axis := ray.normalized()
	var d := clampf(ray.length(), absf(a - b) + 0.0001, a + b - 0.0001)
	var pole := (guide - root).slide(axis)
	if pole.length_squared() < 0.000001:
		pole = fallback.slide(axis)
	if pole.length_squared() < 0.000001:
		pole = axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT)
	var along := (d*d + a*a - b*b) / (2.0*d)
	return root + axis*along + pole.normalized()*sqrt(maxf(0.0, a*a - along*along))

func arm(i: int):
	var glove: Transform3D = gloves[0 if i == LEFT else 1].transform
	var cuff := glove.origin - glove.basis.y.normalized()*0.098
	var collar := points[2] + frames[2] * (rest[i] - rest[2])
	var link := rest[i+1] - rest[i]
	var upper := rest[i+2] - rest[i+1]
	var lower := rest[i+3] - rest[i+2]
	var direction := (position_of(i+1) - collar).normalized()
	var goal := cuff - collar
	# Protract the clavicle on long punches instead of extending the arm.
	if goal.length_squared() > 0.0001:
		var reach := upper.length() + lower.length() - 0.001
		var cosine := (goal.length_squared() + link.length_squared() - reach*reach) / (2.0*goal.length()*link.length())
		var angle := direction.angle_to(goal)
		if angle > 0.001 and cosine > cos(angle):
			direction = direction.slerp(goal.normalized(), 1.0-acos(clampf(cosine,-1.0,1.0))/angle)
	rotate_joint(i, aim(frames[2], link, direction))
	var shoulder := points[i] + frames[i]*link
	var elbow := hinge(shoulder, cuff, position_of(i+2), frames[2]*Vector3.DOWN, upper.length(), lower.length())
	var arm_frame := aim(frames[i], upper, elbow - shoulder)
	var fore_frame := aim(arm_frame, lower, cuff - elbow)
	rotate_joint(i+1, arm_frame)
	rotate_joint(i+2, fore_frame)
	rotate_joint(i+3, fore_frame)
	rotate_joint(i+4, arm_frame.slerp(fore_frame, 0.5))
	rotate_joint(i+10, frames[i].slerp(arm_frame, 0.5))

func leg(i: int):
	var hip := points[0] + frames[0]*(rest[i+5] - rest[0])
	var foot := rotation_of(i+7)
	var ankle := position_of(i+7) + foot * Vector3(0,0.011,0)
	var thigh := rest[i+6] - rest[i+5]
	var calf := rest[i+7] - rest[i+6]
	var knee := hinge(hip, ankle, position_of(i+6), frames[0]*Vector3.BACK, thigh.length(), calf.length())
	var top := aim(rotation_of(i+5), thigh, knee - hip)
	var bottom := aim(top, calf, ankle - knee)
	rotate_joint(i+5, top)
	rotate_joint(i+6, bottom)
	rotate_joint(i+7, foot)
	rotate_joint(i+8, top.slerp(bottom, 0.5))
	rotate_joint(i+9, frames[0].slerp(top, 0.5))
