extends "res://src/combat/live_grip.gd"
## Source motion for live exchanges. Retarget unit segments, never the source
## character's absolute bone lengths. Ring navigation owns horizontal travel.
const Takes = preload("res://src/animation/capture/fight_takes.gd")
const Clips = preload("res://src/animation/capture/ring_clips.gd")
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
var transfer = [0.,0.,0.,0.]
var takeoff = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var airborne := false
var hop_time := 0.
var hop_length := 0.
var hop_cooldown := 0.
var hop_rise := 0.
var travel_clip := "RooHop"
var landings := 0
var support_foot := Vector3.INF
var active_kick
var paw_guard := 0.
var tail_solver = preload("res://src/fighters/rocky/roo_exchange.gd").new()
var tail_pin := Vector3.INF
var used := {}

func reset_contacts():
	rocky_motion.reset()
	airborne = false
	hop_time = 0.
	hop_length = 0.
	hop_cooldown = 0.
	hop_rise = 0.
	landings = 0
	support_foot = Vector3.INF
	active_kick = null
	paw_guard = 0.
	pins.fill(Vector3.INF)
	transfer.fill(0.)
	tail_pin = Vector3.INF

func start(b):
	reset_contacts()
	end_grip()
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
		previous[i] = "RooGait" if i else gait[i]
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
	var m = Takes.MOVES[key]
	a.source = m[0]
	a.first_frame = m[1]
	a.peak = (m[2]-m[1])/60.
	a.end = (m[3]-m[1])/60.
	a.load_time = maxf(.023, a.peak-(.23 if a.leg else .16))
	Clips.set_timing(a)
	if m[4] >= 0 and key not in ["paw","rake"]:
		a.side = m[4]

func receive(i: int, body: bool):
	reaction[i] = "RooHit" if i else ("BodyHit" if body else "HeadHit")
	impact[i] = 0.

func tie(b, rocky := false):
	super.tie(b,rocky)
	hop_length = 0.
	hop_rise = 0.
	airborne = false

func pull(b,dt: float) -> Vector3:
	var axis = b.pair.basis.x
	var frame = minf(160.,39.+60.*grip_time)
	# Both BVHs share a lab frame, with opposite forward directions.
	var shift = Vector3.ZERO
	for i in 2:
		var key = "19_05" if i else "18_05"
		var delta = library.sample(key,frame)[0] - library.sample(key,minf(160.,39.+60.*(grip_time-dt)))[0]
		shift += (axis * delta.x + b.pair.basis.z * delta.z) * (-.22 if i else .22)
	return shift

func mix_rows(dst: PackedVector3Array, src: PackedVector3Array, w: float):
	for j in mini(dst.size(),src.size()):
		dst[j] = dst[j].lerp(src[j],w)

# Contact and flight have distinct clocks. Finish a complete bound even
# when steering speed falls below the threshold halfway through the hop.
func ready_animal(b):
	var idle = library.sample("RooIdle",fposmod(b.age*60.,library.frames("RooIdle")-1.))
	var ready = library.sample("RooBox",12.+7.*paw_guard)
	for j in range(5,9):
		idle[j] = idle[j].lerp(ready[j],.25+.47*paw_guard)
	return idle

func animal_gait(b,dt: float):
	var a = b.combat.actions[1]
	var close = 1.-smoothstep(1.00,1.58,b.distance_between)
	paw_guard = move_toward(paw_guard,close,dt*3.1)
	var idle = ready_animal(b)
	hop_cooldown = maxf(0.,hop_cooldown-dt)
	if a or grip_time >= 0.:
		hop_length = 0.
		hop_rise = 0.
		airborne = false
	elif hop_length == 0. and hop_cooldown == 0. and speed[1] > .32:
		var fast = speed[1] > .85 and library.clips.has("RooHop_Fast")
		travel_clip = "RooHop_Fast" if fast else "RooHop"
		hop_length = .34 if fast else .405
		hop_time = 0.
	if hop_length == 0.:
		gait[1] = "RooIdle"
		return idle
	gait[1] = travel_clip
	hop_time += dt
	var u = minf(hop_time/hop_length,1.)
	var row = library.sample(travel_clip,u*(library.frames(travel_clip)-1))
	# Keep the hocks planted during compression and after the paired landing.
	var flight = hop_length*.59
	var t = clampf(hop_time-.23*hop_length,0.,flight)
	var flying_now = t > 0. and t < flight
	if airborne and not flying_now:
		landings += 1
		b.walk.steps += 1
		b.audio.footstep(1,maxf(.53,speed[1]),b.active_speed)
	airborne = flying_now
	hop_rise = 4.905*t*(flight-t)
	var blend = smoothstep(0.,.26,u)*(1.-smoothstep(.72,1.,u))
	var w = blend*clampf(.20+.27*speed[1],.29,.62)
	mix_rows(idle,row,w)
	idle[0].y = hop_rise + minf(0.,row[0].y)*w
	if u >= 1.:
		hop_length = 0.
		hop_cooldown = .042 if speed[1] > .85 else .085
	return idle

func locomotion(b, i: int, dt: float):
	var v = b.pair.basis.inverse()*b.walk.delta[i]
	speed[i] = lerpf(speed[i],v.length(),1.-exp(-10.*dt))
	if i:
		return animal_gait(b,dt)
	var next = "Idle"
	if speed[i] > .17:
		next = "Advance" if v.x > 0. else "Retreat"
		if absf(v.z) > absf(v.x)*1.13:
			next = "SideStepLeft"
	if gait[i] != next:
		gait[i] = next
		phase[i] = 0.
	var length = library.frames(next)-1.
	var rate = 1. if next.ends_with("Idle") else clampf(speed[i]/.83,.73,1.3)
	phase[i] = fposmod(phase[i]+dt*60.*rate,length)
	var reverse = next == "SideStepLeft" and v.z > 0.
	var row = library.sample(next,length-phase[i] if reverse else phase[i])
	return row

func play(b, d, a, dt: float):
	var i = d.id
	var row = locomotion(b,i,dt)
	var key = gait[i]
	var tag = "RooGait" if i else key
	if a:
		key = a.source
		tag = key+str(a.first_frame)+str(a.side)
		row = library.sample(key,Clips.source_frame(a))
		if i:
			Clips.animal_pose(library,row,a)
		elif a.leg:
			Clips.kick_pose(library,row,a)
		var out = smoothstep(maxf(a.peak,a.end-.155),a.end,a.t)
		if a.result == "interrupted":
			out = smoothstep(a.recoil_at,a.end,a.t)
		if i:
			mix_rows(row,ready_animal(b),out)
		else:
			mix_rows(row,library.sample("Idle",0.),out)
	if grip_time >= 0.:
		key = "19_05" if i else "18_05"
		tag = key
		var lab = library.sample(key,minf(160.,39.+grip_time*60.))
		var strike = row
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
		if i and driving:
			used[a.source] = true
			var blend = smoothstep(0.,.13,a.t)*(1.-smoothstep(.93,1.13,a.t))
			for j in range(9,22):
				row[j] = row[j].lerp(strike[j],blend)
			for j in [0,1,2,3,4]:
				row[j] = row[j].lerp(strike[j],blend*(.47 if j == 1 else .82))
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

func body(b,d,dt: float):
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
		var punch = b.combat.actions[0]
		if punch and punch.force > 0. and not punch.leg:
			# Transfer weight over the lead shoe without extending the arm.
			var step_in = smoothstep(.91,1.14,b.distance_between)
			shift.x += .056*step_in*punch.extension()
			if punch.kind in ["jab","cross"]:
				# Preserve the dip on the load, then rise onto the lead leg.
				shift.y += .093*smoothstep(.02,punch.peak,punch.t)*(1.-smoothstep(punch.peak,punch.end,punch.t))
	else:
		shift.x = -clampf(r[0].x,-.10,.10)
		# Preserve the recorded crouch and flight. Use the same response
		# to the ring velocity and landing impulse as procedural footwork.
		rocky_motion.update(b,dt,hop_length*.59 if airborne else 0.,0.)
		shift += rocky_motion.shift
		var swat = b.combat.actions[1]
		if swat and swat.kind in ["rake","paw"]:
			# Preserve the forward shoulder of the source across its short reach.
			shift.x -= (.142 if swat.kind == "rake" else .075)*swat.extension()
	if not i:
		var kick = b.combat.actions[0]
		if kick and kick.leg:
			if active_kick != kick:
				active_kick = kick
				var support = 5+6*(1-kick.side)
				support_foot = rig.global_transform*rig.get_bone_pose_position(support)
				if d.shown_pose.size() > support:
					support_foot = rig.global_transform*d.shown_pose[support].origin
				support_foot.y = .071
			var loaded = smoothstep(0.,.17,kick.t)*(1.-smoothstep(kick.end-.22,kick.end,kick.t))
			var target = b.pair.global_transform.affine_inverse()*support_foot
			var local = target-Vector3(-b.distance_between*.5,0.,0.)
			shift.x = lerpf(shift.x,clampf(local.x,-.23,.23),loaded*.76)
			shift.z = lerpf(shift.z,clampf(local.z,-.20,.20),loaded*.87)
			# At the edge of a stance lower the pelvis just enough to
			# reach the anchor, rather than stretching the support leg.
			var j = 3+6*(1-kick.side)
			var n = neutral[i]
			var reach = n[j].origin.distance_to(n[j+1].origin)+n[j+1].origin.distance_to(n[j+2].origin)
			var across = frame(UP,axis(r[4],f))*frame(UP,width).inverse()
			var start_leg = across*(n[j].origin-hip)+shift
			var radius = (local-start_leg).slide(UP).length()
			var max_y = local.y+sqrt(maxf(0.,reach*reach-radius*radius-.003))
			shift.y -= clampf(hip.y+start_leg.y-max_y,0.,.09)
		else:
			active_kick = null
			support_foot = Vector3.INF
	var goal = frame(axis(r[1],f),axis(r[2],f))
	var turn = goal * frame(spine,chest-other).inverse()
	if i:
		turn = Basis.from_euler(Vector3(rocky_motion.lean.z,rocky_motion.yaw,rocky_motion.pitch))*turn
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
		foot(b,d,k,pelvis,dt)
	if i:
		tail(b,d,shift)

func foot(b,d,k: int,pelvis: Transform3D,dt: float):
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
	if i and driving:
		# The original take has room for a full extension. In a hold,
		# fold the hocks sooner and present the soles towards the ribs.
		# Limit travel at the near side of the pelvis, never extend to hit.
		var brace = smoothstep(.34,.485,shot.t)*(1.-smoothstep(.59,.72,shot.t))
		var opponent = b.dynamics[0]
		var pelvis_world = opponent.rig.global_transform*opponent.rig.get_bone_pose_position(opponent.hip)
		var stop = d.rig.global_transform.affine_inverse()*pelvis_world
		ankle.x = maxf(ankle.x,stop.x+.122)
		ankle.y += .078*brace
		ankle.z *= 1.-.42*brace
		toe = toe.lerp(Vector3(-.14,.99,0.),.87*brace).normalized()
	if i and not free:
		lift = .04+hop_rise*1.52 if airborne else 0.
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
	if i and not free:
		planted = not airborne
	elif not i and not free and not planted:
		# If both source ankles rise on the same frame the lower one is
		# still a support until the other foot has landed.
		planted = r[p+3].y <= r[16 if not k else 12].y
	var supporting = not i and not free and support_foot != Vector3.INF
	if not free:
		ankle.y = sole+maxf(0.,lift-.04)
	else:
		ankle.y = maxf(sole,ankle.y)
	if supporting:
		transfer[id] = 0.
		pins[id] = support_foot
		ankle = d.rig.global_transform.affine_inverse()*support_foot
		ankle.y = sole
	elif planted:
		ankle.y = sole
		var world = d.rig.global_transform * ankle
		if pins[id] == Vector3.INF or pins[id].distance_to(world) > .54:
			transfer[id] = 0.
			if b.clip_time > .14 and (not i or (free and k == 0)):
				b.walk.steps += 1
				b.audio.footstep(i,b.walk.delta[i].length(),b.active_speed)
			pins[id] = world
		var other = 2*i+1-k
		var root_world = d.rig.global_transform*root
		var reach = n[j].origin.distance_to(n[j+1].origin)+n[j+1].origin.distance_to(n[j+2].origin)
		var drift = pins[id].distance_to(world)
		var stretched = root_world.distance_to(pins[id]) > reach-.026
		# Keep one sole fixed as the other is transferred. A small shuffle
		# absorbs retargeting error when the stance centre moves past a pin.
		if not free and transfer[id] <= 0. and transfer[other] <= 0. and pins[other] != Vector3.INF:
			if drift > (.255 if i else .195) or (stretched and drift > .085):
				takeoff[id] = pins[id]
				transfer[id] = .125
		if transfer[id] > 0.:
			transfer[id] = maxf(0.,transfer[id]-dt)
			var u = 1.-transfer[id]/.125
			pins[id] = takeoff[id].lerp(world,smoothstep(0.,1.,u))
			pins[id].y += .028*sin(PI*u)
		ankle = d.rig.global_transform.affine_inverse() * pins[id]
	else:
		pins[id] = Vector3.INF
		transfer[id] = 0.
	if supporting:
		# Keep the supporting knee over the toes while the planted foot turns.
		var outward = -1. if k else 1.
		upper = upper.lerp(Vector3(.5,-.74,.34*outward),.73).normalized()
	d.steps.align(j,root,ankle,upper,1.)
	# The model's ankle basis is flat. Source toe directions also
	# contain a bind-pose slope, which must not tilt a planted sole.
	var tilt = smoothstep(.025,.205,lift)
	if not i:
		var yaw = atan2(toe.x,toe.z)
		if supporting:
			# Keep a single contact patch and turn the toes out with the hip.
			var turn_out = 1.12 if shot.kind == "roundhouse" else .18
			var planted_dir = n[j+2].basis.z
			var ref_yaw = atan2(planted_dir.x,planted_dir.z)
			yaw = ref_yaw+turn_out*shot.weight()
			tilt = 0.
		var pitch = clampf(-asin(clampf(toe.y,-1.,1.))-.39,-1.34,1.04)
		var basis = Basis(UP,yaw)*Basis(Vector3.RIGHT,lerpf(.035,pitch,tilt))
		d.rig.set_bone_pose_rotation(j+2,basis.get_rotation_quaternion())
	else:
		var rest = (n[j+4].origin-n[j+2].origin).normalized()
		var turn = Basis(Quaternion.IDENTITY.slerp(Quaternion(rest,toe),tilt))
		d.move_bones(range(j+2,j+12),d.pivot(d.rig.get_bone_pose_position(j+2),turn))

func restore_support(d):
	# A horizontal body separation may move the hip after the first IK solve.
	# Restore world contacts without moving the striking leg or scoring twice.
	for k in 2:
		var id = d.id*2+k
		if pins[id] == Vector3.INF or transfer[id] > 0.:
			continue
		var j = 69+k*12 if d.id else 3+k*6
		var root = d.rig.get_bone_pose_position(j)
		var knee = d.rig.get_bone_pose_position(j+1)
		var ankle = d.rig.global_transform.affine_inverse()*pins[id]
		d.steps.align(j,root,ankle,knee-root,1.)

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
		var bend = rocky_motion.counterweight*((2.*(j-93)-1.)/400.)
		chain.append(chain[-1]+axis(dir,-1.).normalized()*length+bend)
	# Plant before both hind feet lift. Project the capture onto the
	# measured target chain, retaining the full length of every link.
	var a = b.combat.actions[1]
	var hold = 0.
	if a and a.kind == "hind":
		hold = smoothstep(.015,.195,a.t)*(1.-smoothstep(.97,1.13,a.t))
		if a.result == "interrupted":
			hold *= 1.-smoothstep(a.recoil_at,a.end,a.t)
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
		# Guide the free hand into a high guard in head space.
		if not i:
			var a = b.combat.actions[0]
			var sign_side = 1. if k == 0 else -1.
			var head = d.rig.get_bone_pose_position(d.skull)
			var pad = head+Vector3(.158 if not k else .211,-.041,.139*sign_side)
			var tight = .51
			if a and a.leg:
				tight = lerpf(tight,.59 if a.kind == "roundhouse" and not k else .86,a.weight())
			elif a and a.force > 0.:
				if k == a.side:
					# The source punches angle down at a shorter opponent.
					# Rotate both links together to the line chosen on the load.
					# No homing, extra length or scoring without a swept contact.
					var target = d.rig.global_transform.affine_inverse()*a.aim
					var aim = (target-shoulder).normalized()
					var reach = goal-shoulder
					var turn = Quaternion(reach.normalized(),aim)
					var align = smoothstep(.015,a.peak*.84,a.t)*(1.-smoothstep(a.peak,a.end-.035,a.t))
					if a.kind in ["hook","uppercut"]:
						align *= .58
					if a.result == "interrupted":
						align *= 1.-smoothstep(a.recoil_at,a.end,a.t)
					var arc = Quaternion.IDENTITY.slerp(turn,align)
					goal = shoulder+arc*reach
					upper = arc*upper
					var returning = minf(a.peak,a.recoil_at)
					tight *= 1.-smoothstep(0.,a.load_time,a.t)+smoothstep(returning,a.end,a.t)
				else:
					tight += .34*a.weight()
			elif a and a.kind == "feint" and k == 1:
				tight *= 1.-a.weight()
			elif a and a.kind == "shell":
				pad += Vector3(-.013,.039,-.026*sign_side)*a.weight()
				tight += .28*a.weight()
			tight *= 1.-grip()
			goal = goal.lerp(pad,clampf(tight,0.,1.))
			var pole = upper.lerp(Vector3(.13,-1.,.28*sign_side),tight*.64)
			goal = shoulder+(goal-shoulder).limit_length(d.arms.length_a+d.arms.length_b-.003)
			elbow = d.arms.elbow_ik(shoulder,goal,pole)
		else:
			var paw = rocky_motion.paw(shoulder,goal,k,b.combat.actions[1])
			goal = goal.lerp(paw,.64)
			goal = shoulder+(goal-shoulder).limit_length(d.arms.length_a+d.arms.length_b-.003)
			elbow = d.arms.elbow_ik(shoulder,goal,upper)
		if grip_time >= 0.:
			goal = grip_goal(b,d,k,goal)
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
		body(b,d,dt)
		b.ropes.press(d,dt)
	b.vision.track(dt)
	for d in b.dynamics:
		arms(b,d)
		var offset = d.actor.position
		d.pose_body(b.clip_time)
		d.actor.position = offset
		b.ropes.edge_fit(d,dt)
		d.finish_pose(b.clip_time,dt,false)
