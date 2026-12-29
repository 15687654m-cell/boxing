extends RefCounted
## Source motion for live exchanges. Retarget unit segments, never the source
## character's absolute bone lengths. Ring navigation owns horizontal travel.
const Takes = preload("res://fight_takes.gd")
const UP = Vector3.UP
const SIDE = Vector3.BACK
var library = Takes.new()
var neutral = [[], []]
var gloves = [[], []]
var rows = [PackedVector3Array(), PackedVector3Array()]
var gait = ["Idle","RooIdle"]
var phase = [0.,0.]
var speed = [0.,0.]
var previous = ["",""]
var fades = [0.,0.]
var from = [PackedVector3Array(),PackedVector3Array()]
var reaction = ["",""]
var impact = [0.,0.]
var pins = [Vector3.INF,Vector3.INF,Vector3.INF,Vector3.INF]
var airborne := false
var tail_solver = preload("res://roo_exchange.gd").new()
var tail_pin := Vector3.INF
var grip_time := -1.
var used := {}

func start(b):
	grip_time = -1.
	airborne = false
	pins.fill(Vector3.INF)
	tail_pin = Vector3.INF
	used.clear()
	for d in b.dynamics:
		var i = d.id
		neutral[i].clear()
		for j in d.rig.get_bone_count():
			neutral[i].append(d.rig.get_bone_pose(j))
		gloves[i] = [d.hands[0].transform, d.hands[1].transform]
		gait[i] = "RooIdle" if i else "Idle"
		phase[i] = 0.
		speed[i] = 0.
		rows[i] = library.sample(gait[i],0.)
		previous[i] = gait[i]
		reaction[i] = ""
		fades[i] = 0.

func flying() -> bool:
	return airborne

func configure(i: int, a):
	var key = a.kind
	if i:
		if key == "withdraw":
			key = "lean"
		elif key == "feint":
			key = "check"
		elif key in ["paw","rake"]:
			key = "paw" if a.side else "rake"
	var m = Takes.MOVES[key]
	a.source = m[0]
	a.first_frame = m[1]
	a.peak = (m[2]-m[1])/60.
	a.end = (m[3]-m[1])/60.
	a.load_time = maxf(.023, a.peak-(.23 if a.leg else .16))
	if m[4] >= 0:
		a.side = m[4]

func receive(i: int, body: bool):
	reaction[i] = "RooHit" if i else ("BodyHit" if body else "HeadHit")
	impact[i] = 0.

func tie(b):
	grip_time = 0.
	b.motion_layer.ties += 1
	b.audio.cue("tie", b.active_speed, .7)

func paired_tick(b, dt: float):
	grip_time += dt
	var w = b.walk
	var before = w.pos.duplicate()
	var axis = (w.pos[1]-w.pos[0]).normalized()
	var weight = grip()
	var goal = lerpf(1.11, .604, weight)
	var frame = 39.+60.*grip_time
	# Both BVHs share a lab frame, with opposite forward directions.
	var shift = Vector3.ZERO
	for i in 2:
		var key = "19_05" if i else "18_05"
		var delta = library.sample(key,frame)[0] - library.sample(key,frame-60.*dt)[0]
		shift += (axis * delta.x + b.pair.basis.z * delta.z) * (-.22 if i else .22)
	var center = (w.pos[0]+w.pos[1])*.5 + shift
	for i in 2:
		w.vel[i] = Vector3.ZERO
		w.push[i] = Vector3.ZERO
		w.pos[i] = w.limit(w.pos[i].move_toward(center+axis*(i-.5)*goal,dt*1.04))
	w.frame()
	w.shape = b.distance_between
	w.foot_motion(before, dt)
	if grip_time >= 2.:
		grip_time = -1.
		b.combat.wait = [.21,.27]

func grip() -> float:
	return smoothstep(0.,.42,grip_time)*(1.-smoothstep(1.51,2.,grip_time))

func mix_rows(dst: PackedVector3Array, src: PackedVector3Array, w: float):
	for j in mini(dst.size(),src.size()):
		dst[j] = dst[j].lerp(src[j],w)

func locomotion(b, i: int, dt: float):
	var v = b.pair.basis.inverse()*b.walk.delta[i]
	speed[i] = lerpf(speed[i],v.length(),1.-exp(-10.*dt))
	var next = "RooIdle" if i else "Idle"
	if i:
		if speed[i] > .48 or (gait[i] == "RooHop" and phase[i] < library.frames("RooHop")-2):
			next = "RooHop"
	elif speed[i] > .17:
		next = "Advance" if v.x > 0. else "Retreat"
		if absf(v.z) > absf(v.x)*1.13:
			next = "SideStepLeft"
	if gait[i] != next:
		gait[i] = next
		phase[i] = 0.
	var length = library.frames(next)-1.
	var rate = 1. if next.ends_with("Idle") else clampf(speed[i]/(.75 if i else .83),.73,1.3)
	phase[i] = fposmod(phase[i]+dt*60.*rate,length)
	var reverse = next == "SideStepLeft" and v.z > 0.
	var row = library.sample(next,length-phase[i] if reverse else phase[i])
	if next == "RooHop":
		# Compress a travelling bound to the short hops possible in the ring.
		var idle = library.sample("RooIdle",fposmod(b.age*60.,library.frames("RooIdle")-1.))
		mix_rows(row,idle,clampf(.83-speed[i]*.32,.37,.73))
	return row

func play(b, d, a, dt: float):
	var i = d.id
	var row = locomotion(b,i,dt)
	var key = gait[i]
	var tag = key
	if a:
		key = a.source
		tag = key+str(a.first_frame)
		var t = a.t
		if a.result == "interrupted":
			t = a.recoil_at
		row = library.sample(key, a.first_frame+60.*t)
		var out = smoothstep(maxf(a.peak,a.end-.155),a.end,a.t)
		if a.result == "interrupted":
			out = smoothstep(a.recoil_at,a.end,a.t)
		mix_rows(row,library.sample("RooIdle" if i else "Idle",0.),out)
	if grip_time >= 0.:
		key = "19_05" if i else "18_05"
		tag = key
		var lab = library.sample(key,39.+grip_time*60.)
		# Use the reaching arm, weight shift and resistance of each performer.
		# Keep the animal's leg and tail anatomy and the boxer's free guard.
		row = library.sample("RooIdle" if i else "Idle",grip_time*60.)
		var w = grip()
		for j in [0,1,2,3,4,7 if i else 5,8 if i else 6]:
			row[j] = row[j].lerp(lab[j], w*(.45 if j in [2,4] else 1.))
		# The original pull turns one actor away. Constrain the rib cages
		# toward the grip so the shoulders stay inside both arm spans.
		var brace = Vector3(.26 if i else .24,lab[1].y,lab[1].z*.34)
		brace.x += clampf(lab[1].x*.24,-.089,.075)
		row[1] = row[1].lerp(brace.normalized(),w)
		if not i:
			for j in range(9,17):
				row[j] = row[j].lerp(lab[j], w*.30)
		row[0].x = 0.
		row[0].z = 0.
	if tag != previous[i]:
		from[i] = rows[i].duplicate()
		fades[i] = .105 if a else .18
		previous[i] = tag
	if fades[i] > 0.:
		fades[i] = maxf(0.,fades[i]-dt)
		mix_rows(row,from[i],smoothstep(0.,.105 if a else .18,fades[i]))
	if reaction[i] != "":
		impact[i] += dt
		var t = impact[i]
		var hit = library.sample(reaction[i],t*60.)
		var strength = smoothstep(0.,.08,t)*(1.-smoothstep(.2,.62,t))
		mix_rows(row,hit,strength*(.22 if a and a.fired else .66))
		used[reaction[i]] = true
		if t >= .62:
			reaction[i] = ""
	used[key] = true
	rows[i] = row

func axis(v: Vector3, f: float) -> Vector3:
	return Vector3(v.x*f,v.y,v.z*f)

func frame(up: Vector3, side: Vector3) -> Basis:
	var y = up.normalized()
	var z = side.slide(y).normalized()
	return Basis(y.cross(z),y,z)

func body(b,d):
	var i = d.id
	var f = d.facing
	var rig = d.rig
	var r = rows[i]
	var hip = rig.get_bone_pose_position(d.hip)
	var chest = rig.get_bone_pose_position(12 if i else 6)
	var other = rig.get_bone_pose_position(54 if i else 12)
	var spine = (chest+other)*.5 - hip
	var leg = 69 if i else 3
	var width = rig.get_bone_pose_position(leg)-rig.get_bone_pose_position(81 if i else 9)
	var shift = Vector3(0.,clampf(r[0].y,-.18,.18),0.)
	if not i:
		shift.y -= .062
		shift.z = clampf(r[0].z*.56,-.1,.1)
		shift.x = clampf(r[0].x*.24,-.06,.105)
	else:
		shift.x = -clampf(r[0].x,-.10,.10)
	var goal = frame(axis(r[1],f),axis(r[2],f))
	var turn = goal * frame(spine,chest-other).inverse()
	var top = d.pivot(hip,turn)
	top.origin += shift
	var pelvis = d.pivot(hip,frame(UP,axis(r[4],f))*frame(UP,width).inverse())
	pelvis.origin += shift
	d.move_bones(d.torso_bones,top)
	d.move_bones(d.right_arm,top)
	d.move_bones(d.left_arm,top)
	d.move_bones([d.hip],pelvis)
	var neck = rig.get_bone_pose_position(d.skull)-UP*.125
	var nod = Basis(Quaternion(UP,axis(r[3],f).normalized()))
	d.move_bones(d.head_bones,top*d.pivot(neck,turn.inverse()*nod))
	var offset = Vector3(-f*b.distance_between*.5 - hip.x,0.,-hip.z)
	d.actor.position = offset
	for k in 2:
		foot(b,d,k,pelvis)
	if i:
		tail(b,d,shift)


func foot(b,d,k: int,pelvis: Transform3D):
	var i = d.id
	var r = rows[i]
	var f = d.facing
	var j = 69+12*k if i else 3+6*k
	var p = 9+4*k
	var n = neutral[i]
	var root = pelvis*n[j].origin
	var upper = axis(r[p],f).normalized()
	var lower = axis(r[p+1],f).normalized()
	var toe = axis(r[p+2],f).normalized()
	var lift = r[p+3].y + r[0].y + (.735 if i else .785)
	var shot = b.combat.actions[i]
	var free = shot != null and shot.leg and (shot.both or shot.side == k)
	if free and i:
		# Rocky has a short femur and a long tibia. Align the recorded
		# hock extension to the target leg plane as the feet come forward.
		var correction = Basis(SIDE,-.48*smoothstep(.04,.71,r[p+3].x))
		upper = correction*upper
		lower = correction*lower
	var ankle = root + upper*n[j].origin.distance_to(n[j+1].origin) + lower*n[j+1].origin.distance_to(n[j+2].origin)
	if i and not free and gait[i] != "RooHop":
		lift = minf(lift,.028)
	if i and k == 0:
		airborne = not shot and gait[i] == "RooHop" and lift > .08
	var sole = n[j+2].origin.y if i else .071
	if not free:
		var side = f*(1. if not k else -1.)
		ankle.z = side*maxf(.094,ankle.z*side)
		if not i:
			var flat = (ankle-root).slide(UP).limit_length(.353)
			ankle.x = root.x+flat.x
			ankle.z = root.z+flat.z
	var id = 2*i+k
	var planted = lift < .05 and (not free or lift < .028)
	if not free:
		ankle.y = sole+maxf(0.,lift-.04)
	else:
		ankle.y = maxf(sole,ankle.y)
	if planted:
		var world = d.rig.global_transform * ankle
		if pins[id] == Vector3.INF:
			if b.clip_time > .14:
				b.walk.steps += 1
				b.audio.footstep(i,b.walk.delta[i].length(),b.active_speed)
			pins[id] = world
		# A foot may pivot, but should not skate out of its contact patch.
		pins[id] = world + (pins[id]-world).limit_length(.105)
		ankle = d.rig.global_transform.affine_inverse() * pins[id]
		ankle.y = sole
	else:
		pins[id] = Vector3.INF
	d.steps.align(j,root,ankle,upper,1.)
	# The model's ankle basis is flat. Source toe directions also
	# contain a bind-pose slope, which must not tilt a planted sole.
	var tilt = smoothstep(.025,.205,lift)
	if not i:
		var yaw = atan2(toe.x,toe.z)
		var pitch = clampf(-asin(clampf(toe.y,-1.,1.))-.39,-1.34,1.04)
		var basis = Basis(UP,yaw)*Basis(Vector3.RIGHT,lerpf(.035,pitch,tilt))
		d.rig.set_bone_pose_rotation(j+2,basis.get_rotation_quaternion())
	else:
		var rest = (n[j+4].origin-n[j+2].origin).normalized()
		var turn = Basis(Quaternion.IDENTITY.slerp(Quaternion(rest,toe),tilt))
		d.move_bones(range(j+2,j+12),d.pivot(d.rig.get_bone_pose_position(j+2),turn))

func tail(b,d,shift: Vector3):
	var n = neutral[1]
	var start = n[93].origin + shift
	var chain = [start]
	var lengths = []
	for j in range(94,114):
		var u = clampf((j-94)*.25,0.,4.)
		var k = floori(u)
		var dir = rows[1][17+k].lerp(rows[1][mini(21,18+k)],u-k)
		var length = n[j].origin.distance_to(n[j-1].origin)
		lengths.append(length)
		chain.append(chain[-1]+axis(dir,-1.).normalized()*length)
	# Plant before both hind feet lift. Project the capture onto the
	# measured target chain, retaining the full length of every link.
	var a = b.combat.actions[1]
	var hold = 0.
	if a and a.kind == "hind":
		hold = smoothstep(.06,.41,a.t)*(1.-smoothstep(1.33,1.65,a.t))
	if hold > 0.:
		var xf = d.rig.global_transform
		if tail_pin == Vector3.INF:
			tail_pin = xf*(start.slide(UP)+Vector3(.66,.062,0.))
		tail_solver.support_arc(chain,lengths,xf.affine_inverse()*tail_pin,hold)
	else:
		tail_pin = Vector3.INF
	var pos = start
	d.rig.set_bone_pose_position(93,pos)
	for k in 20:
		var j = 94+k
		var link = n[j].origin-n[j-1].origin
		var step = (chain[k+1]-chain[k]).normalized()*lengths[k]
		if pos.y+step.y < .062:
			var rise = .062-pos.y
			step = step.slide(UP).normalized()*sqrt(maxf(0.,link.length_squared()-rise*rise))+UP*rise
		pos += step
		var rot = Basis(Quaternion(link.normalized(),step.normalized()))
		d.rig.set_bone_pose(j,Transform3D(rot*n[j].basis,pos))

func arms(b,d):
	var i = d.id
	var r = rows[i]
	for k in 2:
		var j = 12+k*42 if i else 6+k*6
		var shoulder = d.rig.get_bone_pose_position(j)
		var upper = axis(r[5+2*k],d.facing).normalized()
		var lower = axis(r[6+2*k],d.facing).normalized()
		var elbow = shoulder+upper*d.arms.length_a
		var goal = elbow+lower*d.arms.length_b
		if grip_time >= 0.:
			var partner = b.dynamics[1-i]
			var joint = (6 if i else 54) if k == i else 12
			var target = partner.rig.get_bone_pose_position(joint)
			var high = k == i
			target += Vector3(.055*d.facing if high else -.067*d.facing,
				.018 if high else -.147,.092 if high else -.093)
			var lock = d.rig.global_transform.affine_inverse()*(partner.rig.global_transform*target)
			goal = goal.lerp(lock,grip())
			goal = shoulder+(goal-shoulder).limit_length(d.arms.length_a+d.arms.length_b-.003)
			elbow = d.arms.elbow_ik(shoulder,goal,upper)
		d.rig.set_bone_pose_position(j+(1 if i else 2),elbow)
		d.hands[k].position = goal

func apply(b,actions: Array,dt: float):
	for d in b.dynamics:
		var i = d.id
		for j in neutral[i].size():
			d.rig.set_bone_pose(j,neutral[i][j])
		for k in 2:
			d.hands[k].transform = gloves[i][k]
		play(b,d,actions[i],dt)
		body(b,d)
		b.ropes.press(d,dt)
	b.vision.track(dt)
	for d in b.dynamics:
		arms(b,d)
		var offset = d.actor.position
		d.pose_body(b.clip_time)
		d.actor.position = offset
		b.ropes.edge_fit(d,dt)
		d.finish_pose(b.clip_time,dt,false)
