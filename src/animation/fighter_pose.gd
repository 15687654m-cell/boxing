extends "res://src/combat/live_grip.gd"
## Body and limbs are solved from the neutral proportions of each skeleton.
## Solve both trunks before the eyes, then both guards before contact.
const UP = Vector3.UP
const FORWARD = Vector3.RIGHT
const RIGHT = Vector3.BACK
var steps = preload("res://src/animation/combat_steps.gd").new()
var base = [[], []]
var gloves = [[], []]

func start(b):
	end_grip()
	steps.reset(b)
	rocky_motion.reset()
	for d in b.dynamics:
		base[d.id].clear()
		for j in d.rig.get_bone_count():
			base[d.id].append(d.rig.get_bone_pose(j))
		gloves[d.id] = [d.hands[0].transform, d.hands[1].transform]

func flying() -> bool:
	return steps.airborne > 0.

func restore_support(d):
	steps.restore_support(d)

func apply(b, actions: Array, dt: float):
	for d in b.dynamics:
		var i = d.id
		for j in base[i].size():
			d.rig.set_bone_pose(j, base[i][j])
		for k in 2:
			d.hands[k].transform = gloves[i][k]
		d.pose_body(b.clip_time)
		body(b, d, actions[i], dt)
		b.ropes.press(d, dt)
	b.vision.track(dt)
	for d in b.dynamics:
		arms(b, d, actions[d.id])
		b.ropes.edge_fit(d, dt)
		d.finish_pose(b.clip_time, dt, false)

func body(b, d, a, dt: float):
	var i = d.id
	var f = d.facing
	var rig = d.rig
	var hip = rig.get_bone_pose_position(d.hip)
	var rhythm = b.boxing.rhythm[i]
	var tired = 1.-b.stamina[i]*.01
	var rise = steps.bound(b, a, dt) if i else 0.
	var shift = Vector3(0., -.024-.026*tired, .022*sin(rhythm))
	var roll = .037*sin(rhythm)
	var pitch = .046*tired
	var yaw = .049*sin(rhythm+.54)
	if i:
		rocky_motion.update(b,dt,steps.flight if flying() else 0.,steps.gather)
		shift += rocky_motion.shift
		pitch += rocky_motion.pitch
		roll += rocky_motion.lean.z
		yaw += rocky_motion.yaw
		shift.y += rise + .021*sin(rhythm)
		pitch += .032*sin(rhythm) - .59*rise
	else:
		shift.y += .014*sin(2.*rhythm)
		shift.x += .018*cos(rhythm)
	if a:
		var load_up = a.winding()
		var drive = a.extension()
		var w = a.weight()
		var side = -1. if a.side else 1.
		if a.leg:
			pitch -= (.51 if i else .29)*drive + .072*w
			shift.x += f*(.062*drive-.045*load_up)
			if i:
				shift.y -= .068*w
			else:
				shift.z -= .096*side*w
				shift.x += (.076 if not a.side else -.056)*w
				yaw += side*(.62 if a.kind == "roundhouse" else .18)*drive
				roll -= .125*side*drive
				shift.y += .036*w
		elif a.kind in ["slip", "duck", "withdraw", "shell"]:
			var drop = .18 if a.kind == "duck" else .051
			shift.y -= drop*w
			if a.kind == "withdraw":
				pitch -= .235*w
				shift.x -= f*.069*w
			elif a.kind != "shell":
				roll += side*.217*w
				yaw -= side*.18*w
				pitch += .089*w
				shift.z += side*.048*w
		else:
			var short = a.kind == "feint"
			var impulse = drive*(.38 if short else 1.)
			var turn = .22 if i else .29 if a.side else .61
			if a.kind in ["hook","ribs"]:
				turn += .16
			if not a.both:
				yaw += side*turn*(impulse - .45*load_up)
			shift.x += f*(.071*impulse - .035*load_up)
			shift.z += f*side*(.033*load_up - .04*impulse)
			shift.y -= .038*load_up
			pitch += .173*impulse - .037*load_up
			if a.kind == "ribs":
				shift.y -= .114*w
				roll -= side*.116*w
			if a.kind == "uppercut":
				shift.y += .04*drive - .079*load_up
				pitch -= .12*drive
	pitch += grip()*.16
	if not i:
		shift = steps.support(d,a,shift)
	d.actor.position = Vector3(-f*b.distance_between*.5 - hip.x, 0., -hip.z)
	var top = d.pivot(hip, Basis(UP, yaw)*Basis(RIGHT,-pitch*f)*Basis(FORWARD,roll))
	top.origin += shift
	var neck = rig.get_bone_pose_position(d.skull) - UP*.12
	var counter = d.pivot(neck, Basis(UP,-.68*yaw)*Basis(RIGHT,.72*pitch*f))
	d.move_bones(d.torso_bones, top)
	d.move_bones(d.head_bones, top*counter)
	for k in 2:
		d.move_bones(d.left_arm if k else d.right_arm, top)
	if i:
		steps.animal(b, d, a, shift, rise, rocky_motion.counterweight)
	else:
		steps.human(b, d, a, dt, shift)
	var pelvis = d.pivot(hip, Basis(UP,.46*yaw))
	pelvis.origin += shift
	d.move_bones([d.hip], pelvis)

func arms(b, d, a):
	var i = d.id
	var f = d.facing
	var head = d.rig.get_bone_pose_position(d.skull)
	var rest = b.boxing.rhythm[i]
	var motion = b.boxing.mixamo
	if not i:
		# Optional local motion capture only supplies human arm directions.
		b.boxing.cue.clear()
		if a and a.force > 0. and not a.leg:
			var ev = a.event(i)
			ev[0] = b.clip_time + a.peak - a.t
			b.boxing.cue.append(ev)
		motion.choose(d, b, b.boxing)
	for k in 2:
		var j = 12+k*42 if i else 6+k*6
		var shoulder = d.rig.get_bone_pose_position(j)
		var out = RIGHT*f*(1. if not k else -1.)
		var fore = FORWARD*f
		var goal = head + fore*(.236 if k else .146) + out*.152
		goal.y += -.077 - .052*(1.-b.stamina[i]*.01) + .015*sin(rest+2.*k)
		var pole = -UP + out*.41 + fore*.21
		if i:
			# Forepaws hang below the shoulder. Keep the wrists loose.
			goal = shoulder + fore*(.315+.041*sin(rest+k)) - UP*(.338+.041*cos(rest+2.*k))
			pole = -UP + out*.54 - fore*.31
		elif b.kit.motion_on:
			var dirs = b.boxing.library.guard(d, k, b.age)
			if motion.weights[i] > 0.:
				dirs = [motion.frames[i][2*k],motion.frames[i][2*k+1]]
			var sampled = shoulder + dirs[0]*d.arms.length_a + dirs[1]*d.arms.length_b
			goal = goal.lerp(sampled, .17 + .53*motion.weights[i])
		if a:
			var w = a.weight()
			var drive = a.extension()
			if a.leg:
				if i:
					goal = goal.lerp(shoulder+fore*.56+out*.047-UP*.17, w)
				else:
					var pad = head+fore*.185+out*.142-UP*.055
					goal = goal.lerp(pad,w)
					if k == a.side:
						goal += (out*.067-UP*.055)*drive
			elif a.kind == "shell":
				goal = goal.lerp(head+fore*.167+out*.102-UP*.053,w)
				pole -= out*.36*w
			elif a.kind == "feint" and k == a.side:
				goal += (fore*.136+UP*.064)*drive
			elif a.force > 0. and (a.side == k or a.both):
				var target = d.rig.global_transform.affine_inverse() * a.aim
				if a.both:
					target.z = out.z*.114
				var arc = sin(PI*drive)
				var curve = Vector3.ZERO
				if a.kind in ["hook","ribs","rake"]:
					curve += out*(.195 if i else .253)
					pole += (out*1.27+UP*.86)*w
				if a.kind == "rake":
					curve.y += .255
				if a.kind in ["uppercut","ribs"]:
					curve.y -= .209
				goal -= fore*.052*a.winding()
				goal = goal.lerp(target,drive) + curve*arc
				d.arms.extra_roll[k] = drive*(.72 if a.line == "up" else -.18)
			elif not i:
				goal = goal.lerp(head+fore*.158+out*.139-UP*.041,w)
		if not i and (not a or a.kind in ["slip","withdraw","duck"]):
			goal = goal.lerp(head+fore*(.211 if k else .158)+out*.139-UP*.041,.44)
		if i:
			goal = rocky_motion.paw(shoulder,goal,k,a)
		if grip_time >= 0.:
			goal = grip_goal(b,d,k,goal)
		goal = shoulder + (goal-shoulder).limit_length(d.arms.length_a+d.arms.length_b-.003)
		var elbow = d.arms.elbow_ik(shoulder, goal, pole)
		d.rig.set_bone_pose_position(j+(1 if i else 2), elbow)
		d.hands[k].position = goal
