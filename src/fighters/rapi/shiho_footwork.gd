extends "res://src/animation/boxing_steps.gd"
## Shiho's step-and-drag from footwork.zip. Share the match's step clock
## with the recorded arm tracks, the audio cues and the leg solver.
const STANCE_LEAD := 0.24
const STANCE_REAR := 0.22
const STEP_TIME := 0.15
const BOUNCE := 0.014
const WEAVE := 0.045
const LEAD := 1 # 0 right, 1 left
var rng := RandomNumberGenerator.new()
var queued := -1
var calm := 0.0
var clock := 0.0
var feint := -1.0
var next_feint := 3.0

func reset():
	super.reset()
	queued = -1
	calm = 0.0
	clock = 0.0
	feint = -1.0
	next_feint = 3.0

func _goal(k: int, hips: Vector3, forward: Vector3, right: Vector3) -> Vector3:
	var aside := right * (0.12 if k == 0 else -0.12)
	return hips.slide(UP) + forward * (STANCE_LEAD if k == LEAD else -STANCE_REAR) + aside

func _lift(k: int) -> void:
	swing = k
	origin = planted[k]
	u = 0.0

# Only the travelling foot can leave its support. Finish its step before
# dragging the other foot, even if the pair turns during the first step.
func _step_feet(goals: Array, forward: Vector3, right: Vector3, dt: float) -> void:
	last_foot = -1
	var offset := maxf(planted[0].distance_to(goals[0]), planted[1].distance_to(goals[1]))
	if not valid or offset > 0.9:
		planted = goals.duplicate()
		swing = -1
		queued = -1
		take_weight = 0.0
		valid = true
		return
	if swing >= 0:
		u = minf(1.0, u + dt / STEP_TIME)
		planted[swing] = origin.lerp(goals[swing], smoothstep(0.0, 1.0, u))
		if u < 1.0 - 0.000001:
			return
		planted[swing] = goals[swing]
		last_foot = swing
		swing = -1
		take_weight = 0.0
	if queued >= 0:
		_lift(queued)
		queued = -1
		return
	if maxf(planted[0].distance_to(goals[0]), planted[1].distance_to(goals[1])) < 0.11:
		return
	var error: Vector3 = ((goals[0] - planted[0]) + (goals[1] - planted[1])) * 0.5
	var ahead := error.dot(forward)
	var sideways := error.dot(right)
	var first: int
	if absf(ahead) >= absf(sideways):
		first = LEAD if ahead > 0.0 else 1 - LEAD
		take = "Advance" if ahead > 0.0 else "Retreat"
	else:
		first = 0 if sideways > 0.0 else 1
		take = "SideStepRight" if sideways > 0.0 else "SideStepLeft"
	_lift(first)
	queued = 1 - first

func _feint(dt: float, gap: float, guarding: bool) -> float:
	next_feint -= dt
	if not guarding:
		feint = -1.0
		return 0.0
	if feint < 0.0:
		if next_feint <= 0.0 and gap < 2.2:
			feint = 0.0
			next_feint = rng.randf_range(3.0, 6.0)
		return 0.0
	feint += dt / 0.26
	if feint >= 1.0:
		feint = -1.0
		return 0.0
	return sin(PI * feint)

func plant(d, b, dt):
	var rig: Skeleton3D = d.rig
	var space := rig.global_transform
	var back := space.affine_inverse()
	var hips := space * rig.get_bone_pose_position(d.hip)
	var opponent = b.dynamics[1]
	var there: Vector3 = opponent.rig.global_transform * opponent.rig.get_bone_pose_position(opponent.hip)
	var forward := (there - hips).slide(UP)
	forward = forward.normalized() if forward.length() > 0.01 else space.basis.x.normalized()
	var right := forward.cross(UP).normalized()
	var goals := []
	for k in 2:
		goals.append(b.walk.limit(_goal(k, hips, forward, right)))
	_step_feet(goals, forward, right, dt)
	if last_foot >= 0 and b.phase == "live":
		d.steps.lock_count += 1
		b.walk.steps += 1
		var speed: float = b.walk.delta[0].length()
		if speed > 0.22:
			b.audio.footstep(0, speed, b.active_speed)

	# Apply once to the freshly sampled pose, before arm IK and contact tests.
	clock += dt
	calm = move_toward(calm, 1.0 if b.current == "Guard" else 0.0, dt * 6.0)
	var still := 1.0 if swing < 0 else 0.3
	var sway := sin(clock * 2.1)
	var upper := UP * (BOUNCE * absf(sin(clock * 7.5)) * still - 0.02 * (1.0 - absf(sway)) * calm)
	upper += right * WEAVE * sway * calm
	var jab := _feint(dt, hips.distance_to(there), b.phase == "live" and b.current == "Guard")
	var weight: float = b.boxing.blend(d) * b.boxing.room(0)
	var pivot := 0.0
	for event in b.boxing.cue:
		var age: float = b.clip_time - event[0]
		weight *= smoothstep(0.043, 0.171, absf(age))
		if event[2] == 0 and event[4] in ["cross", "hook"]:
			pivot = maxf(pivot, 0.55 * b.boxing.bell(age, 0.0, 0.24))
	var shift := back.basis * upper * weight
	var reach := back.basis * forward * (0.13 * jab * weight)
	rig.set_bone_pose_position(d.hip, rig.get_bone_pose_position(d.hip) + shift * 0.4)
	d.move_bones(d.torso_bones, Transform3D(Basis.IDENTITY, shift))
	d.move_bones(d.head_bones, Transform3D(Basis.IDENTITY, shift * 1.15))
	for k in 2:
		var arm: Array = d.left_arm if k else d.right_arm
		d.move_bones(arm, Transform3D(Basis.IDENTITY, shift))
		d.hands[k].position += shift
		if k == LEAD:
			for j in [arm[1], arm[2]]:
				rig.set_bone_pose_position(j, rig.get_bone_pose_position(j) + reach * 0.5)
			d.hands[k].position += reach

	# Keep support in world space. Use the existing sole samples and
	# two-bone solver so the new stance cannot lengthen either shin.
	for k in 2:
		var thigh: int = 3 + 6 * k
		var boot := rig.get_bone_pose(thigh + 2)
		if k != LEAD and pivot > 0.0:
			boot.basis = Basis((back.basis * UP).normalized(), pivot) * boot.basis
			rig.set_bone_pose(thigh + 2, boot)
		var floor_y := 0.118
		for point in d.steps.SOLE[k]:
			floor_y = maxf(floor_y, 0.001 - (boot.basis * point).y)
		var lift := 0.0
		if swing == k:
			# Keep the synchronized arm sample while following the supplied 5 cm arc.
			recorded_lift()
			lift = 0.05 * sin(PI * smoothstep(0.0, 1.0, u))
			lift = b.boxing.mixamo.lift(0, k, u, lift)
		var spot: Vector3 = planted[k]
		spot.y = floor_y + lift + (0.022 if k != LEAD else 0.0)
		var root := rig.get_bone_pose_position(thigh) + shift * 0.4
		var pole := back.basis * forward
		var motion = b.boxing.mixamo
		if motion.weights[0] > 0.0:
			var recorded: Vector3 = motion.frames[0][8+2*k]
			var horizontal := recorded.slide(UP)
			if horizontal.length_squared() > 0.001:
				pole = pole.lerp(horizontal.normalized(), motion.weights[0]*0.55)
		d.steps.align(thigh, root, back * spot, pole, 1.0)
