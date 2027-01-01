extends RefCounted
## Plan supports in world coordinates. Only an airborne foot changes its
## landing point. The wall constraints are applied to the planned touchdown.
const UP = Vector3.UP
var paws = []
var takeoff = []
var landing = []
var flight := 0.
var airborne := 0.
var gather := 0.
var cooldown := 0.
var landings := 0
var pin := Vector3.ZERO
var pinned := false
var pivot_foot := Vector3.INF
var kicking
var tail = preload("res://src/fighters/rocky/roo_exchange.gd").new()

func reset(b):
	b.boxing.feet[0].reset()
	paws.clear()
	airborne = 0.
	gather = 0.
	flight = 0.
	cooldown = 0.
	landings = 0
	pinned = false
	pivot_foot = Vector3.INF
	kicking = null

func plant(d, j: int, shift: Vector3, ankle: Vector3, pole: Vector3, angle: float, swivel: float):
	var rig = d.rig
	d.steps.align(j, rig.get_bone_pose_position(j)+shift, ankle, pole, 1.)
	var turn = Basis(UP, swivel) * Basis(Vector3.BACK, angle)
	d.move_bones(range(j+2, j+12 if d.id else j+3), d.pivot(rig.get_bone_pose_position(j+2), turn))

# Pin the shoe at launch, before pose_body resets the actor transform.
func pin_support(d,a):
	kicking=a
	pivot_foot=d.rig.global_transform*d.rig.get_bone_pose_position(5+6*(1-a.side))
	pivot_foot.y=.12

func support(d, a, shift: Vector3) -> Vector3:
	if not a or not a.leg:
		kicking = null
		pivot_foot = Vector3.INF
		return shift
	if kicking != a:
		pin_support(d,a)
	var j = 3+6*(1-a.side)
	var rig = d.rig
	var thigh = rig.get_bone_pose_position(j)
	var knee = rig.get_bone_pose_position(j+1)
	var reach = thigh.distance_to(knee)+knee.distance_to(rig.get_bone_pose_position(j+2))
	var delta = rig.global_transform.affine_inverse()*pivot_foot-thigh-shift
	return shift+(delta-delta.limit_length(reach-.005)).limit_length(.135)

func restore_support(d):
	if d.id or kicking == null:
		return
	var j = 3+6*(1-kicking.side)
	var thigh = d.rig.get_bone_pose_position(j)
	var knee = d.rig.get_bone_pose_position(j+1)
	d.steps.align(j,thigh,d.rig.global_transform.affine_inverse()*pivot_foot,knee-thigh,1.)

func human(b, d, a, dt: float, shift: Vector3):
	var step = b.boxing.feet[0]
	var frame = d.rig.global_transform
	var back = frame.affine_inverse()
	var forward = frame.basis.x
	var across = frame.basis.z
	var foot = a.side if a and a.leg else -1
	var hip = b.walk.pos[0]
	var goals = []
	for k in 2:
		var side = 1. if not k else -1.
		var target = step._goal(k, hip, forward, across) + across*side*.043
		goals.append(b.walk.limit(target + b.walk.delta[0]*.105))
	if foot < 0 or not step.valid:
		step._step_feet(goals, forward, across, dt)
		if step.last_foot >= 0:
			d.steps.lock_count += 1
			b.walk.steps += 1
			b.audio.footstep(0, b.walk.delta[0].length(), b.active_speed)
	else:
		step.swing = -1
		step.take_weight = 0.
		step.queued = -1
		step.planted[1-foot] = pivot_foot.slide(UP)
	for k in 2:
		var j = 3+6*k
		var side = 1. if not k else -1.
		var leg = d.rig.get_bone_pose_position(j) + shift
		var height = .12
		if step.swing == k:
			# Keep the sampled stride and any synchronized arm motion in
			# phase with the planted foot in live combat, too.
			step.recorded_lift()
			height += .045*step.take_weight
		var goal = back*(step.planted[k]+UP*height)
		var pole = Vector3(.74, 0., side*.26)
		var pitch = 0.
		var swivel = 0.
		if foot >= 0:
			var lift = a.weight()
			var drive = a.extension()
			var circular = a.kind == "roundhouse"
			if k == foot:
				# Fold at the knee, extend into the line, then fold again.
				var chamber = leg + Vector3(.21, -.345, side*(.31 if circular else .048))
				var end = leg + Vector3(.81, .139, -side*.055)
				end.y = clampf((back*a.aim).y, leg.y+.04, leg.y+.235)
				goal = goal.lerp(chamber, lift).lerp(end, drive)
				goal.z += side*(.20 if circular else .018)*sin(PI*drive)
				pole = pole.lerp(Vector3(.17, .87, side*(.55 if circular else .075)), lift)
				pitch = -.49*lift + (1.29 if not circular else .56)*drive
				swivel = -.44*side*lift + .62*side*drive
			else:
				goal = back*pivot_foot
				swivel = side*(.89 if circular else .21)*lift
		elif a and a.force > 0. and k == 0:
			swivel = .28*a.extension()
			pitch = -.16*a.extension()
			goal.y += .023*a.extension()
		plant(d, j, shift, goal, pole, pitch, swivel)

func bound(b, a, dt: float) -> float:
	var w = b.walk
	var forward = -b.pair.basis.x
	var across = -b.pair.basis.z
	var goals = []
	for k in 2:
		var side = 1. if not k else -1.
		goals.append(w.limit(w.pos[1] - forward*(.102 if k else .179) + across*.17*side))
	if paws.is_empty():
		paws = goals.duplicate()
	gather = 0.
	cooldown -= dt
	if airborne > 0.:
		airborne = maxf(0., airborne-dt)
		var u = 1.-airborne/flight
		for k in 2:
			if u < .72:
				var to = w.limit(goals[k] + w.delta[1]*airborne)
				landing[k] = landing[k].move_toward(to, dt*2.35)
			paws[k] = takeoff[k].lerp(landing[k], smoothstep(0., 1., u))
		if airborne <= 0.:
			w.steps += 1
			landings += 1
			b.dynamics[1].steps.lock_count += 1
			cooldown = .112
			b.audio.footstep(1, maxf(.53, w.delta[1].length()), b.active_speed)
		return .5*9.81*airborne*(flight-airborne)
	if a and a.leg:
		# Replant below the new hips after a held kick. Change the landing
		# sockets only while the rear feet are completely folded off the mat.
		if a.weight() > .99:
			paws = goals.duplicate()
		return 0.
	if b.combat.pose_driver.grip_time >= 0. or cooldown > 0.:
		return 0.
	var error = maxf(goals[0].distance_to(paws[0]), goals[1].distance_to(paws[1]))
	gather = smoothstep(.032,.118,error)*smoothstep(.05,.35,w.delta[1].length())
	if error > .102 and (not a or a.force == 0. or error > .245):
		flight = .171 + .079*minf(1., w.delta[1].length())
		airborne = flight
		takeoff = paws.duplicate()
		landing = goals.duplicate()
		for k in 2:
			landing[k] = w.limit(goals[k] + w.delta[1]*flight)
	return 0.

func animal(b, d, a, shift: Vector3, rise: float, counterweight: Vector3):
	var frame = d.rig.global_transform
	var back = frame.affine_inverse()
	# Tip down, then lift both hocks. The same sequence reverses on recovery,
	# including when a strike is interrupted before it can fire.
	var load_weight = a.weight() if a and a.leg else 0.
	var support = smoothstep(0.,.34,load_weight)
	var lift = smoothstep(.34,1.,load_weight)
	var drive = a.extension() if a and a.leg else 0.
	if support > 0. and not pinned:
		pin = b.walk.pos[1] + b.pair.basis.x*.91 + UP*.062
		pinned = true
	if support <= 0.:
		pinned = false
	for k in 2:
		var side = 1. if not k else -1.
		var j = 69+12*k
		var thigh = d.rig.get_bone_pose_position(j)+shift
		var goal = back*(paws[k]+UP*((.192 if not k else .157)+maxf(0.,rise)*1.31))
		var tuck = thigh+Vector3(-.052,-.359,-.037*side)
		var target = thigh+Vector3(-.83,.123,.059*side)
		goal = goal.lerp(tuck,lift).lerp(target,drive)
		# Fold both long feet under the hips on a bound, then open them
		# together for touchdown. The ground anchors stay in world space.
		var fold = maxf(0.,rise)*4.
		goal.x += .13*fold
		var pole = Vector3(-.71, .87*lift+.37*fold, -.175*side)
		plant(d, j, shift, goal, pole, -.34*lift-.76*drive+.43*fold, 0.)
	tail.tail(d, shift, b.age, support, back*pin, counterweight)
