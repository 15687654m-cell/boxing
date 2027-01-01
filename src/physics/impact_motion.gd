extends RefCounted
## Pose-space dynamics. This rig stores independent, model-space joints.
## Rotating whole groups about their joint centres keeps the attached gloves aligned.
const Arms = preload("res://src/animation/arm_motion.gd")
const Falls = preload("res://src/physics/fall_motion.gd")
var falls
var arms
const RELEASE = 1.0/6.0
const LAND_POSE = 17.0/30.0
const GRAVITY = 9.81
var actor: Node3D
var rig: Skeleton3D
var motors
var steps
var hands: Array
var id: int
var facing: float
var hip: int
var skull: int
var torso_bones = []
var head_bones = []
var right_arm = []
var left_arm = []
var from_pose: Array[Transform3D] = []
var from_hands: Array[Transform3D] = []
var fade = 0.0
var shown_pose: Array[Transform3D]=[]
var shown_hands: Array[Transform3D]=[]
var spine = Vector3.ZERO
var spine_v = Vector3.ZERO
var neck = Vector3.ZERO
var neck_v = Vector3.ZERO
var guard = 0.0
var guard_v = 0.0
var falling = false
var landed = false
var land_time = 0.0
var height = 0.0
var height_v = 0.0
var rest_y = 0.0
var release_y = 0.0
var release_v = 0.0
var age = 0.0
var slip = Vector3.ZERO
var travel = Vector3.ZERO
var turn = 0.0
var floor_speed = 0.0
var gain = 1.0
var rebound = .12
var landings = 0

func _init(node, index):
	actor = node
	steps=preload("res://src/animation/footwork.gd").new(self)
	arms = Arms.new(node,index)
	falls = Falls.new(node,index)
	id = index
	rig = actor.get_node("Skeleton3D")
	hands = [actor.get_node("RightGlove"),actor.get_node("LeftGlove")]
	facing = 1.0 if id == 0 else -1.0
	hip = 0 if id == 0 else 3
	skull = 2 if id == 0 else 28
	if id == 0:
		torso_bones = [1]
		head_bones = [2]
		right_arm = [6,7,8]
		left_arm = [12,13,14]
	else:
		torso_bones = range(4,11)+[26,27,68]
		head_bones = range(28,53)
		right_arm = range(11,26)
		left_arm = range(53,68)
	reset()

func reset():
	shown_pose.clear()
	shown_hands.clear()
	arms.reset()
	steps.pins=[0.,0.]
	steps.unpin()
	if motors:motors.clear()
	actor.transform = Transform3D.IDENTITY
	spine = Vector3.ZERO
	spine_v = Vector3.ZERO
	neck = Vector3.ZERO
	neck_v = Vector3.ZERO
	guard = 0.0
	guard_v = 0.0
	landings = 0
	age = 0.
	travel = Vector3.ZERO
	slip = Vector3.ZERO
	turn = 0.
	floor_speed = 0.
	falling = false
	landed = false
	fade = 0
	from_pose.clear()
	from_hands.clear()

func capture_transition(seconds):
	fade = seconds
	from_pose.clear()
	from_hands.clear()
	if seconds <= 0: return
	# A player can advance across an exchange boundary in a physics substep.
	# Its raw frame lacks the procedural stance and IK of the last visible frame.
	if not shown_pose.is_empty() and (not falling or not landed):
		from_pose.assign(shown_pose)
		from_hands.assign(shown_hands)
		return
	for i in rig.get_bone_count():
		from_pose.append(rig.get_bone_pose(i))
	for hand in hands:
		from_hands.append(hand.transform)

func smooth_pose(t):
	if fade <= 0 or t >= fade: return
	# Continuous velocity at both ends of the cross-fade, even on a stopped clip.
	var weight = smoothstep(0.0,fade,t)
	for i in from_pose.size():
		rig.set_bone_pose(i, from_pose[i].interpolate_with(rig.get_bone_pose(i),weight))
	for i in 2:
		hands[i].transform = from_hands[i].interpolate_with(hands[i].transform,weight)

func contact(kind, hand, force, block, at=Vector3.INF, part=-1, inward=Vector3.ZERO):
	var k = gain*clampf(force/7.0,.35,1.22)
	var side = facing*hand
	if motors:motors.impulse(kind,hand,force,block,at,part,inward)
	if block:
		guard_v += 3.0*gain
		spine_v.z += .46*gain*facing
		return
	# Rocky has a long mobile neck. The physics rig also supplies recoil,
	# so let the shoulders take the impulse instead of doubling head travel.
	var head_gain = k*(.58 if id == 1 else 1.)
	# The head responds faster than the chest. A body shot folds the guard forwards.
	match kind:
		"body":
			spine_v += Vector3(side*.75,side*.95,-facing*4.25)*k
			neck_v.z -= facing*1.85*head_gain
		"hook":
			spine_v += Vector3(1.68*side,3.47*side,1.82*facing)*k
			neck_v += Vector3(2.8*side,6.6*side,2.4*facing)*head_gain
		"up":
			spine_v += Vector3(.36*side,.54*side,2.75*facing)*k
			neck_v.z += facing*7.70*head_gain
		_:
			spine_v += Vector3(.29*side,.87*side,2.12*facing)*k
			neck_v += Vector3(.58*side,1.88*side,4.95*facing)*head_gain

func start_fall(kind, hand, force, elasticity):
	falling = true
	landed = false
	age = 0
	floor_speed = 0
	var power = clampf(force/7.0,.46,1.21)
	rest_y = .173 if id == 0 else .242
	release_y = .867 if id == 0 else .82
	release_v = (.08 if kind=="up" else -.24) - power*(.68 if kind=="body" else .26)
	# Solve the flight time, then re-time the knee and arm tracks to the same contact.
	land_time = RELEASE + (release_v+sqrt(release_v*release_v+2.0*GRAVITY*(release_y-rest_y)))/GRAVITY
	height = release_y
	height_v = release_v
	rebound = elasticity
	var side = hand*facing
	turn = side*(.196 if kind == "hook" else .062)*power
	slip = Vector3(-.57*facing,0,side*(.52 if kind=="hook" else .24))*power
	travel = Vector3.ZERO

func fall_pose_time(t):
	# Descent ends on contact. The rise has a longer push from the supporting hand.
	if t <= RELEASE: return t
	if t < land_time:
		var u = (t-RELEASE)/(land_time-RELEASE)
		return t + (LAND_POSE-land_time)*smoothstep(0.0,1.0,u)
	var s = LAND_POSE+t-land_time
	if s < 2.28: return s
	# Spend less time completely still. Slow down the final drive back to standing.
	return s + .45*smoothstep(2.28,3.34,s) - .45*smoothstep(3.34,4.82,s)

func tick(dt):
	spine_v -= (244.0*spine + 22.2*spine_v)*dt
	spine = (spine + spine_v*dt).limit_length(.158)
	var braced = id == 1 and not falling
	neck_v -= (497.0*neck + (43. if braced else 30.)*neck_v)*dt
	neck = (neck + neck_v*dt).limit_length(.094 if braced else .216)
	guard_v -= (620.0*guard + 33.0*guard_v)*dt
	guard += guard_v*dt
	if not falling: return false
	age += dt
	if age < RELEASE: return false
	var hit_floor = false
	if not landed:
		var t = minf(age,land_time)-RELEASE
		height = release_y + release_v*t - .5*GRAVITY*t*t
		height_v = release_v-GRAVITY*t
		if age >= land_time:
			landed = true
			landings += 1
			hit_floor = true
			floor_speed = -height_v
			height = rest_y
			height_v = floor_speed*rebound
			spine_v.z -= facing*floor_speed*.38
			neck_v.z -= facing*floor_speed*.71
	else:
		if height_v != 0.0 or height > rest_y:
			height += (height_v-.5*GRAVITY*dt)*dt
			height_v -= GRAVITY*dt
			if height <= rest_y:
				height = rest_y
				height_v = 0
		# Coulomb friction on the mat, no perpetual sliding.
		var prev = slip
		slip = slip.move_toward(Vector3.ZERO,3.68*dt)
		travel += (prev+slip)*(.5*dt)
	return hit_floor

func pivot(p: Vector3, r: Basis) -> Transform3D:
	return Transform3D(r,p-r*p)

func move_bones(indices, transform):
	for i in indices:
		rig.set_bone_pose(i,transform*rig.get_bone_pose(i))

func draw_pose(t,dt):
	pose_body(t)
	steps.apply(t,dt)
	finish_pose(t,dt)

func finish_pose(t,dt,store=true):
	if motors:motors.feed()
	arms.solve(falling,t,dt)
	if motors and falling:motors.targets()
	if store:remember()

func remember():
	shown_pose.resize(rig.get_bone_count())
	for j in rig.get_bone_count():shown_pose[j]=rig.get_bone_pose(j)
	shown_hands=[hands[0].transform,hands[1].transform]

func bake_stance():
	# Store the exact world-space stance once when leaving independent
	# footwork or a clinch. A transition starts with an identity actor.
	for i in shown_pose.size():shown_pose[i]=actor.transform*shown_pose[i]
	for i in shown_hands.size():shown_hands[i]=actor.transform*shown_hands[i]
	actor.transform=Transform3D.IDENTITY

func restore_pose():
	# AnimationPlayer.advance() replaces the IK solution with the raw key.
	# Restore the complete last contact pose, including the glove transforms.
	for j in shown_pose.size():rig.set_bone_pose(j,shown_pose[j])
	for i in shown_hands.size():hands[i].transform=shown_hands[i]

func pose_body(t):
	smooth_pose(t)
	var hips = rig.get_bone_pose_position(hip)
	actor.transform = Transform3D.IDENTITY
	if falling:
		var recover = 1.0-smoothstep(2.9,4.61,t)
		var yaw = turn*smoothstep(.13,.87,t)*recover
		var offset = travel*recover
		if age >= RELEASE:
			# Keep the animated roll and get-up, while constraining the pelvis to the mat.
			var w = smoothstep(RELEASE,RELEASE+.055,age)*(1.0-smoothstep(.94,1.26,t))
			var settle = (.032 if id==0 else .003)*smoothstep(.68,.93,t)*(1.-smoothstep(3.02,3.53,t))
			offset.y = lerpf(settle,height-hips.y,w)
			if id == 0:
				offset.y = maxf(offset.y,.167-hips.y)
				offset.y += .011*smoothstep(4.03,4.14,t)*(1.-smoothstep(4.225,4.33,t))
		actor.transform = pivot(hips,Basis(Vector3.UP,yaw))
		actor.position += offset
		plant_feet(t)
		falls.apply(t)
	if spine.length_squared()+neck.length_squared()+guard*guard < .00000005: return
	var shoulder = pivot(hips+Vector3.UP*.095,Basis.from_euler(spine))
	var head = rig.get_bone_pose_position(skull)
	var nod = pivot(head-Vector3.UP*.115,Basis.from_euler(neck))
	move_bones(torso_bones,shoulder)
	move_bones(head_bones,shoulder*nod)
	for i in 2:
		var arm = right_arm if i==0 else left_arm
		var start = rig.get_bone_pose_position(arm[0])
		var arm_xform = shoulder*pivot(start,Basis(Vector3.BACK,guard*facing))
		move_bones(arm,arm_xform)
		hands[i].transform = arm_xform*hands[i].transform

# Solve each leg around its animated knee plane. This keeps the feet from
# following the added vertical movement of the pelvis during a fall.
func plant_feet(t):
	var lying = smoothstep(.56,.78,t)*(1.-smoothstep(3.0,3.48,t))
	for side in 2:
		var thigh = 3+6*side if id == 0 else 69+12*side
		var ankle = thigh+2
		var height_adjust = actor.position.y
		var foot = rig.get_bone_pose_position(ankle)
		var target = foot
		if id == 0:
			var clearance = lerpf(.123,.081,lying)
			clearance += .017*smoothstep(4.21,4.32,t)*(1.-smoothstep(4.40,4.52,t))
			var drop = smoothstep(.188,.4,t)*(1.0-smoothstep(.44,.63,t))
			var support = smoothstep(3.95,4.12,t)*(1.0-smoothstep(4.27,4.52,t))
			var weight = maxf(lying,maxf(drop*(.75+.19*side),support*.84))
			target.y = lerpf(foot.y,clearance,weight) - height_adjust
			target.y = maxf(target.y,clearance-height_adjust)
		else:
			var grounded = smoothstep(.15,.36,t)*(1.-smoothstep(.54,.66,t))
			target.y = foot.y - height_adjust*grounded
			target.y = maxf(target.y,.082-height_adjust)
		if absf(target.y-foot.y)<.0001: continue
		var a = rig.get_bone_pose_position(thigh)
		var b = rig.get_bone_pose_position(thigh+1)
		var upper = a.distance_to(b)
		var lower = b.distance_to(foot)
		var direction = (target-a).normalized()
		var dist = clampf(a.distance_to(target),absf(upper-lower)+.0001,upper+lower-.0001)
		var along = (upper*upper-lower*lower+dist*dist)/maxf(.0001,2.0*dist)
		var pole = (b-a).slide(direction)
		if pole.length_squared() < .000001: continue
		var knee = a + direction*along + pole.normalized()*sqrt(maxf(0,upper*upper-along*along))
		target = a+direction*dist
		var upper_basis = Basis(Quaternion((b-a).normalized(),(knee-a).normalized()))
		var lower_basis = Basis(Quaternion((foot-b).normalized(),(target-knee).normalized()))
		var femur = rig.get_bone_pose(thigh)
		var shin = rig.get_bone_pose(thigh+1)
		rig.set_bone_pose(thigh,Transform3D(upper_basis*femur.basis,a))
		rig.set_bone_pose(thigh+1,Transform3D(lower_basis*shin.basis,knee))
		for j in range(ankle,ankle+(1 if id==0 else 10)):
			rig.set_bone_pose_position(j,rig.get_bone_pose_position(j)+(target-foot))
