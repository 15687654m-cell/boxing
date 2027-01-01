extends RefCounted
## Arms are solved in model space after the two AnimationPlayers and the impact springs.
## Each control point gives time, upper arm direction and forearm direction.
## Direction components are forward, up and away from the centre line.
const DROP = [
	[.12, Vector3(.51,-.70,.46), Vector3(.4,.86,-.31)],
	[.29, Vector3(.40,-.76,.48), Vector3(.64,.72,-.24)],
	[.44, Vector3(.41,-.74,.54), Vector3(.94,.33,-.02)],
	[.56, Vector3(.49,-.64,.57), Vector3(.96,.13,.23)],
	[.675,Vector3(.57,-.48,.68), Vector3(.94,-.04,.31)],
	[.785,Vector3(.62,-.39,.73), Vector3(.95,.04,.24)],
	[.96, Vector3(.68,-.38,.65), Vector3(.98,.05,.18)]
]
const LIFT = [
	[2.68, Vector3(.65,-.39,.69), Vector3(.97,.07,.23)],
	[3.10, Vector3(.71,-.53,.46), Vector3(.82,.54,-.18)],
	[3.40, Vector3(.54,-.73,.37), Vector3(.76,.55,-.32)],
	[3.72, Vector3(.42,-.82,.36), Vector3(.73,.61,-.25)],
	[4.13, Vector3(.55,-.74,.29), Vector3(.93,.36,-.11)],
	[4.37, Vector3(.74,-.59,.29), Vector3(.87,.47,-.16)],
	[4.60, Vector3(.64,-.69,.32), Vector3(.57,.78,-.26)],
	[4.85, Vector3(.59,-.75,.3), Vector3(.47,.82,-.28)]
]
const PUSH = [
	[4.04,Vector3(-.54,-.70,.45), Vector3(.25,-.94,-.06)],
	[4.27,Vector3(-.46,-.80,.37), Vector3(.16,-.98,.03)],
	[4.39,Vector3(-.34,-.89,.29), Vector3(.79,-.58,-.09)],
	[4.54,Vector3(.01,-.95,.29), Vector3(.87,.45,-.14)],
	[4.71,Vector3(.39,-.87,.33), Vector3(.51,.83,-.28)],
	[4.87,Vector3(.51,-.79,.34), Vector3(.38,.88,-.31)]
]
var actor: Node3D
var rig: Skeleton3D
var hands: Array
var roo: bool
var facing: float
var length_a: float
var length_b: float
var cuff: float
var paw_anchors = [Vector3.ZERO,Vector3.ZERO]
var anchor_world = Vector3.ZERO
# Longitudinal offsets use the same local +Y and origin as the hand
# targets. In particular the striking centre can be behind the IK target.
var pad_radius: float
var front: float
var rear: float
var band_radius: float
var band_front: float
var band_rear: float
var fore_end: float
var contact_points = PackedVector3Array()
var palms = [Vector3.ZERO,Vector3.ZERO]
var axes = [Vector3.ZERO,Vector3.ZERO]
var support = false
var extra_roll = [0.,0.]
var wrists = [Vector3.ZERO,Vector3.ZERO]

func _init(node,index):
	actor = node
	rig = node.get_node("Skeleton3D")
	hands = [node.get_node("RightGlove"),node.get_node("LeftGlove")]
	roo = index==1
	facing = -1.0 if roo else 1.0
	length_a = .286 if roo else .273
	length_b = .373 if roo else .331
	cuff = .108 if roo else .098
	# In the supplied mesh +Y is cuff to knuckles, +X is the palm and +Z is the thumb.
	# The unmirrored mesh fits the left hand.
	hands[0].get_node("Leather").transform = Transform3D(Basis.from_scale(Vector3(-1,1,1)), Vector3.ZERO)
	hands[1].get_node("Leather").transform = Transform3D.IDENTITY

func fit_pair(shell: MeshInstance3D, side: int, from_fbx: bool):
	# A rigid wrist frame keeps IK and rendering in the same units. Only
	# the two built-in meshes need converting from their legacy envelopes.
	if not from_fbx:
		var factor := Vector3.ONE*.56 if roo else Vector3(.39,.45,.50)
		var pivot := .105 if roo else .076
		shell.basis = shell.basis.orthonormalized().scaled_local(factor)
		shell.position = Vector3.UP*(pivot*factor.y-cuff)
	else:
		shell.position = Vector3.DOWN*cuff
	var bounds := shell.transform * shell.mesh.get_aabb()
	pad_radius = .050 if roo else .040
	front = bounds.end.y - pad_radius
	rear = .057 - cuff if roo else .043 - cuff
	band_radius = .037 if roo else .025
	band_front = .012 - cuff
	band_rear = bounds.position.y + band_radius
	fore_end = bounds.position.y
	if side == 0:
		contact_points = shell.transform * (shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)

func reset():
	extra_roll.fill(0.)
	palms = [Vector3.ZERO,Vector3.ZERO]
	axes = [Vector3.ZERO,Vector3.ZERO]
	support = false

func pin(center: Transform3D):
	# Stationary point on the mat. Account for the small recentering of the pair.
	paw_anchors[0] = center*Vector3(.428,0,-.405)
	paw_anchors[1] = center*Vector3(.512,0,.258)
	anchor_world = paw_anchors[0] if roo else center*Vector3(-1.23,0,.402)

func curve(keys, t, component):
	if t <= keys[0][0]: return keys[0][component].normalized()
	for j in range(1,keys.size()):
		if t > keys[j][0]: continue
		var a=keys[maxi(0,j-2)]
		var b=keys[j-1]
		var c=keys[j]
		var d=keys[mini(j+1,keys.size()-1)]
		var span=c[0]-b[0]
		var u=(t-b[0])/span
		var v=1.0-u
		var start=(c[component]-a[component])*span/(c[0]-a[0])
		var end=(d[component]-b[component])*span/(d[0]-b[0])
		return (b[component].lerp(c[component],u*u*(3-2*u))+u*v*(start*v-end*u)).normalized()
	return keys[-1][component].normalized()

func glove_basis(axis,side,roll,dt,commit):
	if not axis.is_normalized():
		axis = axes[side] if axes[side].is_normalized() else Vector3.RIGHT*facing
	var sign_side = 1.0 if side==0 else -1.0
	var inward = Vector3(0,0,-facing*sign_side)
	var palm = inward.slide(axis)
	if palms[side].length_squared()>.1 and axes[side].is_normalized():
		# Opposing axes have infinitely many half-turns. Keep the palm
		# as the hinge instead of letting Quaternion choose a random roll.
		var transported = palms[side]
		if axes[side].dot(axis)>-.9999:
			transported = Quaternion(axes[side],axis)*transported
		transported = transported.slide(axis).normalized()
		if palm.length_squared()>.018:
			var desired = palm.normalized().rotated(axis,roll*sign_side)
			var angle = transported.signed_angle_to(desired,axis)
			var speed = (1.0-exp(-40.0*dt))*smoothstep(.018,.18,palm.length_squared())
			palm = transported.rotated(axis,clampf(angle*speed,-15.*dt,15.*dt))
		else:
			palm = transported
	else:
		if palm.length_squared()<.001: palm = Vector3.UP.slide(axis)
		palm = palm.normalized().rotated(axis,roll*sign_side)
	palm = palm.slide(axis).normalized()
	if commit:
		palms[side]=palm
		axes[side]=axis
	var x = -sign_side*palm
	return Basis(x,axis,x.cross(axis).normalized())

func floor_level(frame,side):
	var v = Vector3(frame.x.y*(-1.0 if side==0 else 1.0),frame.y.y,frame.z.y)
	var bottom = 0.0
	for p in contact_points: bottom = minf(bottom,v.dot(p))
	return .004-bottom-actor.position.y

func elbow_ik(s,goal,pole):
	var ray = goal-s
	var distance = clampf(ray.length(),absf(length_a-length_b)+.025,length_a+length_b-.0015)
	var n = ray.normalized()
	var along = (length_a*length_a-length_b*length_b+distance*distance)/(2.0*distance)
	var height = sqrt(maxf(.0,length_a*length_a-along*along))
	return s+n*along+pole.slide(n).normalized()*height

# Both front paws catch the forward roll. The elbows fold outward along
# the ribs, leaving room for the muzzle between the gloves.
func paw_pose(t,side,s,old_elbow,old_glove,dt):
	var sign_side = -1. if side==0 else 1.
	var w = smoothstep(.1,.36,t)*(1.-smoothstep(4.44,4.84,t))
	var open = smoothstep(.13+.056*side,.681+.06*side,t)
	var rise = smoothstep(3.66+.084*side,4.48+.094*side,t)
	var reach = open*(1.-rise)
	var catch=sin(PI*smoothstep(.13+.053*side,.66+.053*side,t))
	var plant = smoothstep(.437+.018*side,.737+.05*side,t)*(1.-smoothstep(3.46+.085*side,3.98+.09*side,t))
	var a = Vector3(-.44,-.80,sign_side*.39).lerp(Vector3(.05,-.76,sign_side*.65),reach)
	var b = Vector3(-.50,.84,-sign_side*.18).normalized().slerp(Vector3(-.94,-.32,sign_side*.15).normalized(),reach)
	a+=Vector3(.175,.112,sign_side*.29)*catch
	b+=Vector3(-.081,-.12,-sign_side*.084)*catch
	a = (old_elbow-s).normalized().lerp(a,w).normalized()
	b = (old_glove-old_elbow).normalized().lerp(b,w).normalized()
	var e = s+length_a*a
	var g = e+length_b*b
	var roll = lerpf(.20,-.44,reach)
	if plant>0.:
		var fixed = actor.to_local(paw_anchors[side])
		var free = g
		var hint = a.lerp(Vector3(.78,-.47,sign_side*.93),plant)
		for j in 4:
			var y = floor_level(glove_basis((g-e).normalized(),side,roll,dt,false),side)
			fixed.y = y
			g = free.lerp(fixed,plant)
			g.y = maxf(y,g.y)
			g = s+(g-s).limit_length(length_a+length_b-.0015)
			e = elbow_ik(s,g,hint)
			var bottom = .062-actor.position.y
			if e.y<bottom:
				# Limit the elbow angle on its circle of possible solutions.
				var dir = (g-s).normalized()
				var center = s+dir*dir.dot(e-s)
				var up = Vector3.UP.slide(dir)
				var lateral = dir.cross(up).normalized()*(-sign_side)
				var radius = center.distance_to(e)
				var amount = clampf((bottom-center.y)/maxf(.0001,up.length()*radius),-.999,.999)
				e = center+radius*(up.normalized()*amount+lateral*sqrt(1.-amount*amount))
		if side==0: support=plant>.9999
	return [e,g,roll,w]

const Recorded=preload("res://src/animation/capture/recorded_arms.gd")

func arm_pose(t,side,s,old_elbow,old_glove,dt):
	if roo: return paw_pose(t,side,s,old_elbow,old_glove,dt)
	var lead = side==1
	var mirror = Vector3(facing,1.,facing*(-1. if lead else 1.))
	var local = t + (.025 if lead else -.009)*smoothstep(.15,.48,t)
	var a = curve(DROP,local,1)
	var b = curve(DROP,local,2)
	# Take the landing on the right forearm. Keep the opposite elbow
	# folded over the ribs until the boxer lifts her head.
	var side_roll = smoothstep(.28,.78,t)*(1.-smoothstep(2.64,3.37,t))
	if not lead:
		a = a.lerp(Vector3(-.02,-.26,.99).normalized(),side_roll)
		b = b.lerp(Vector3(.99,.06,-.12).normalized(),side_roll)
	var rise = smoothstep(2.67,3.22,t) if lead else smoothstep(4.06,4.34,t)
	var track = LIFT if lead else PUSH
	a = a.lerp(curve(track,t,1),rise).normalized()*mirror
	b = b.slerp(curve(track,t,2),rise).normalized()*mirror
	if lead:
		# Follow the rib cage while rolling. Keep the glove in front of the
		# opposite shoulder until there is room to bring it back into guard.
		var chest = rig.get_bone_pose(1).basis.orthonormalized()
		var cover = smoothstep(.23,.625,t)*(1.-smoothstep(3.05,3.78,t))
		a = a.slerp(chest*Vector3(.34,-.65,.69).normalized(),cover)
		b = b.slerp(chest*Vector3(-.59,.537,.60).normalized(),cover)
	var w = smoothstep(.095,.315,t)*(1.-smoothstep(4.56 if lead else 4.63,4.84,t))
	# The free hand arcs outside the raised knee. The supporting hand clears
	# the other knee only after the load on the mat has been released.
	if lead:
		var clear=smoothstep(3.00,3.60,t)*(1.-smoothstep(4.24,4.62,t))
		a=a.slerp(Vector3(.35,-.49,-.80).normalized(),clear)
		b=b.slerp(Vector3(.75,.64,.04).normalized(),clear)
	else:
		var clear=smoothstep(4.13,4.34,t)*(1.-smoothstep(4.50,4.77,t))
		a=a.slerp(Vector3(-.25,-.77,.58).normalized(),clear*.65)
		b=b.slerp(Vector3(.71,-.49,.50).normalized(),clear*.83)
	var slide=sin(PI*smoothstep(.097,.56,t))
	var recover=sin(PI*smoothstep(2.85,4.57,t))
	if lead:
		a=a.slerp(Vector3(.61,-.27,-.78).normalized(),slide*.52)
		b=b.slerp(Vector3(.31,.91,-.21).normalized(),slide*.67)
		b=b.slerp(Vector3(.29,.92,.16).normalized(),recover*.64)
	var upper = (old_elbow-s).normalized().lerp(a,w).normalized()
	var fore = (old_glove-old_elbow).normalized().lerp(b,w).normalized()
	# Layer the downloaded free-arm motion only outside the support
	# interval. The forearm on the canvas is constrained below.
	var lift=t>2.65
	var key="Move_get_up_from_the_ground" if lift else "Death_fall_backwards"
	var time=(t-2.65)*.75 if lift else t
	var free=sin(PI*smoothstep(2.75 if lead else 4.1,4.76,t)) if lift else sin(PI*smoothstep(.10,.71 if lead else .39,t))
	if free>.001:
		var pair=Recorded.read(key,side,time,facing)
		upper=upper.slerp(pair[0],free*.24)
		fore=fore.slerp(pair[1],free*.24)
	var roll = .24 + .49*smoothstep(.41,.95,t)*(1.-smoothstep(2.7,3.6,t))
	if not lead:
		var air=smoothstep(.23,.44,t)*(1.-smoothstep(.44,.64,t))
		fore=fore.slerp(Vector3(.86,.43,.29).normalized(),air*.39)
	var e = s + length_a*upper
	var g = e + length_b*fore
	var down = smoothstep(.49,.733,t)*(1.-smoothstep(2.65,3.3,t)) if not lead else 0.
	var plant = 0.0 if lead else smoothstep(2.64,3.35,t)*(1.-smoothstep(4.15,4.37,t))
	var low = maxf(down,plant)
	if low>.0001:
		var clearance = .067
		var rest_y = clearance-actor.position.y+.019*exp(-16*maxf(0,t-.80))*smoothstep(.8,.85,t)
		var v = clampf((rest_y-s.y)/length_a,-.965,.965)
		var planar = Vector3(upper.x,0,upper.z).normalized()
		var u = upper.lerp(planar*sqrt(1.-v*v)+Vector3.UP*v,down).normalized()
		if s.y+length_a*u.y<clearance-actor.position.y:
			var vertical = clampf((clearance-actor.position.y-s.y)/length_a,-.998,.998)
			u = planar*sqrt(1.-vertical*vertical)+Vector3.UP*vertical
		e = s+length_a*u
		g = e + length_b*fore
		var anchor = actor.to_local(anchor_world)
		var relax = g
		var goal = relax.lerp(anchor,plant)
		var base_elbow = e
		var pole = Vector3(-.89,-.33,.68)*mirror
		roll = lerpf(roll,.01,plant)
		for k in 3:
			var y = floor_level(glove_basis(fore,side,roll,dt,false),side)
			goal.y = maxf(y,lerpf(relax.y,y,maxf(down,plant)))
			var slope = clampf((goal.y-base_elbow.y)/length_b,-.997,.997)
			var flat = Vector3(b.x,0,b.z).normalized()
			var normal = flat*sqrt(1.-slope*slope)+Vector3.UP*slope
			var relaxed = base_elbow+length_b*normal
			if plant>.00001:
				var fixed = Vector3(anchor.x,y,anchor.z)
				goal = relaxed.lerp(fixed,plant)
				var dir = (goal-s).normalized()
				var hint = (base_elbow-s).normalized().lerp(pole,plant)
				if hint.slide(dir).length_squared()<.0001: hint=Vector3.BACK*mirror.z
				e = elbow_ik(s,goal,hint)
				g = s+(goal-s).limit_length(length_a+length_b-.0015)
			else:
				g=relaxed
			fore=(g-e).normalized()
		if not lead: support = plant>.9999
	return [e,g,roll,w]

func rotate_segment(original,local_vector,new_dir,frame,weight):
	var local = local_vector.normalized()
	var inherited = original.orthonormalized()
	var first = Basis(Quaternion((inherited*local).normalized(),new_dir))*inherited
	var calculated = Basis(Quaternion((frame*local).normalized(),new_dir))*frame
	return first.slerp(calculated,weight).orthonormalized()

func fit_bone(rotation, scale, rest_delta, wanted):
	# A scale extracted from the source skin loses shear. Refit the longitudinal
	# component, then aim the end of the actual weighted segment at its landmark.
	var axis = rest_delta.normalized()
	var length_ratio = wanted.length() / (scale*rest_delta).length()
	var cross_section = scale * (Vector3.ONE + axis.abs()*(length_ratio-1.0))
	cross_section *= wanted.length() / (cross_section*rest_delta).length()
	var frame = rotation.scaled_local(cross_section)
	return Basis(Quaternion((frame*rest_delta).normalized(),wanted.normalized()))*frame

func solve(falling,t,dt):
	support = false
	for side in 2:
		var base = (12+42*side) if roo else (6+6*side)
		var lower = base+1 if roo else base+2
		var upper_pose = rig.get_bone_pose(base)
		var fore_pose = rig.get_bone_pose(lower)
		var s = upper_pose.origin
		var e = fore_pose.origin
		var g = hands[side].position
		var forward = (g.x-s.x)*facing
		var extension = smoothstep(.375,.57,forward)
		var roll = lerpf(.23,-1.36,extension) + extra_roll[side]
		# Consumed once. Falls, clinches and corner poses supply their own rolls.
		extra_roll[side] = 0.
		var weight = 0.0
		if falling and t>.095 and t<4.85:
			var pose = arm_pose(t,side,s,e,g,dt)
			e = pose[0]
			g = pose[1]
			weight = pose[3]
			roll = lerpf(roll,pose[2],weight)
		var axis = (g-e).normalized()
		var upper = (e-s).normalized()
		var rest_s = rig.get_bone_rest(base).origin
		var rest_e = rig.get_bone_rest(lower).origin
		var rest_w = rig.get_bone_rest(lower+1).origin if roo else Vector3((1 if side else -1)*.403,.022,-.003)
		var arm_rot = rotate_segment(upper_pose.basis,rest_e-rest_s,upper,Basis(Vector3.UP,PI/2*facing),weight)
		var fore_rot = rotate_segment(fore_pose.basis,rest_w-rest_e,axis,arm_rot,weight)
		var arm_scale = upper_pose.basis.get_scale()
		var fore_scale = fore_pose.basis.get_scale()
		var wrist = g - cuff*axis
		wrists[side] = wrist
		var arm_frame = fit_bone(arm_rot,arm_scale,rest_e-rest_s,e-s)
		var fore_frame = fit_bone(fore_rot,fore_scale,rest_w-rest_e,wrist-e)
		rig.set_bone_pose(base,Transform3D(arm_frame,s))
		rig.set_bone_pose(lower,Transform3D(fore_frame,e))
		if roo:
			for j in range(lower+1,lower+13):
				rig.set_bone_pose_position(j,wrist+axis*.033)
		else:
			var joint = rig.get_bone_pose(base+1)
			var middle = arm_rot.slerp(fore_rot,.48).orthonormalized()
			joint.basis = joint.basis.orthonormalized().slerp(middle,weight)
			joint.origin = e
			rig.set_bone_pose(base+1,joint)
		hands[side].transform = Transform3D(glove_basis(axis,side,roll,dt,true),wrist+axis*cuff)

# Refit the weighted arm after collision projection, retaining the animated roll.
func refit(side,elbow,glove):
	var base=12+42*side if roo else 6+6*side
	var lower=base+(1 if roo else 2)
	var s=rig.get_bone_pose_position(base)
	var e=rig.get_bone_pose_position(lower)
	var g=hands[side].position
	var axis=(glove-elbow).normalized()
	var wrist=glove-axis*cuff
	if wrist.distance_squared_to(elbow)<.001 or elbow.distance_squared_to(s)<.001:return
	var upper=rig.get_bone_pose(base)
	var fore=rig.get_bone_pose(lower)
	var turn1=Basis(Quaternion((e-s).normalized(),(elbow-s).normalized()))
	var turn2=Basis(Quaternion((g-e).normalized(),axis))
	var rest_s=rig.get_bone_rest(base).origin
	var rest_e=rig.get_bone_rest(lower).origin
	var rest_w=rig.get_bone_rest(lower+1).origin if roo else Vector3((1 if side else -1)*.403,.022,-.003)
	upper.basis=fit_bone(turn1*upper.basis.orthonormalized(),upper.basis.get_scale(),rest_e-rest_s,elbow-s)
	fore.basis=fit_bone(turn2*fore.basis.orthonormalized(),fore.basis.get_scale(),rest_w-rest_e,wrist-elbow)
	fore.origin=elbow
	rig.set_bone_pose(base,upper)
	rig.set_bone_pose(lower,fore)
	if roo:
		for j in range(lower+1,lower+13):
			rig.set_bone_pose_position(j,wrist+axis*.033)
	else:
		var middle=rig.get_bone_pose(base+1)
		middle.origin=elbow
		middle.basis=turn1.slerp(turn2,.5)*middle.basis
		rig.set_bone_pose(base+1,middle)
	wrists[side]=wrist
	# The contact pass can redirect a forearm after solve(). Carry the
	# resulting palm to the next tick, not the pre-contact direction.
	var fitted = (turn2*hands[side].basis).orthonormalized()
	hands[side].transform=Transform3D(fitted,glove)
	axes[side]=fitted.y
	palms[side]=fitted.x*(1. if side else -1.)

# The render thread interpolates glove nodes in world space. An interpolated
# forearm transform alone does not keep its end on the same curved path.
# Refit only the visible skeleton. No changes to collision or contact history.
func render_wrist(side: int, glove: Transform3D):
	var low = 13+42*side if roo else 8+6*side
	var frame = rig.get_bone_pose(low)
	var axis = glove.basis.y.normalized()
	var wrist = glove.origin-axis*cuff
	var span = wrist-frame.origin
	if span.length_squared()<.00001 or not axis.is_normalized():
		return
	var bind = rig.get_bone_rest(low+1).origin if roo else Vector3((1 if side else -1)*.403,.022,-.003)
	frame.basis = fit_bone(frame.basis.orthonormalized(),frame.basis.get_scale(),
		bind-rig.get_bone_rest(low).origin,span)
	rig.set_bone_pose(low,frame)
	if roo:
		for j in range(low+1,low+13):
			rig.set_bone_pose_position(j,wrist+axis*.033)

# Swing the skin basis onto the solved bone, then follow the recorded
# twist at a bounded speed. This preserves the joint endpoints exactly.
func stabilize_roll(side,previous,dt):
	var root=12+42*side if roo else 6+6*side
	var low=root+(1 if roo else 2)
	if previous.size()<=low:return
	for j in [root,low]:
		var rest=rig.get_bone_rest(j).origin
		var span=rig.get_bone_rest(low).origin-rest if j==root else (rig.get_bone_rest(low+1).origin-rest if roo else Vector3((1 if side else -1)*.403,.022,-.003)-rest)
		var pose=rig.get_bone_pose(j)
		var axis=(pose.basis*span).normalized()
		var old=previous[j].basis
		var from=(old*span).normalized()
		if not from.is_normalized() or not axis.is_normalized():continue
		var swing=Basis(Quaternion(from,axis))
		var base=swing*old.orthonormalized()
		var target=pose.basis.orthonormalized()
		var ref=Vector3.UP if absf(target.y.dot(axis))<.8 else Vector3.FORWARD
		var turn=(base*ref).slide(axis).signed_angle_to((target*ref).slide(axis),axis)
		var limit=(12. if j==low else 9.)*dt
		pose.basis=Basis(axis,clampf(turn,-limit,limit)-turn)*pose.basis
		rig.set_bone_pose(j,pose)
		if not roo and j==root:
			var middle=rig.get_bone_pose(j+1)
			middle.basis=pose.basis.orthonormalized().scaled_local(middle.basis.get_scale())
			rig.set_bone_pose(j+1,middle)
