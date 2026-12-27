extends RefCounted
## Motion layers in the local frame of the two synchronized clips.
const Spring=preload("res://addons/second_order_dynamics/dynamics_vector3.gd")
const CROSS_TIME=2.28
var game
const Source=preload("res://mocap.gd")
var poses
var contacts=[]
var attempts=0
var drives=[]
var effort=[Vector3.ZERO,Vector3.ZERO]
var next_tie=0.
var lead=0
var clinch
var plan=[]
var grip_side=1.
var shoulder_turn=0.
var weight_shift=0.
var ties=0
var rests=0
var rest_health=[]
var rest_stamina=[]
var recovered=0.
const REGAIN=25.
var lock=0.
var outside=0.
var length=0.
var entry=0.
var exit_time=0.
var skip=false
var steps=[]
var old_frames=[{},{}]
var drift=[{},{}]
var blend_time=0.
var blending=false

func _init(bout):
	game=bout
	poses=preload("res://retarget.gd").new(game)
	clinch=preload("res://boxing_clinch.gd").new(game,self)
	for i in 2:
		var spring=Spring.new()
		spring.start_position=Vector3.ZERO
		spring.frequency=2.34 if i==0 else 2.12
		spring.initial_response=.49
		spring.damping=.94
		spring.compute_constants()
		drives.append(spring)

func clear():
	rest_drives()
	attempts=0
	ties=0
	rests=0

func rest_drives():
	lock=0.
	outside=0.
	skip=false
	blending=false
	old_frames=[{},{}]
	drift=[{},{}]
	for i in 2:
		drives[i].compute_constants()
		drives[i].velocity=Vector3.ZERO
		effort[i]=Vector3.ZERO
	poses.seating=0.
	plan.clear()
	contacts.clear()
	next_tie=game.age+game.rng.randf_range(17.,23.)

func wants_clinch():
	if game.demo or game.remaining<5.0 or game.age<next_tie-.001:return false
	attempts+=1
	var winded=1.-minf(game.stamina[0],game.stamina[1])*.01
	# A hurt or gassed boxer holds on much more often, as in a real fight.
	var hurt=minf(game.health[0],game.health[1])<35. or winded>.65
	next_tie=game.age+game.rng.randf_range(4.,6.) if hurt else game.age+game.rng.randf_range(5.,8.)
	return game.rng.randf()<(.85 if hurt else .55+.2*winded)

func begin_clinch(who,style=0):
	lead=who
	grip_side=1. if who==0 else -1.
	clinch.begin(style)
	contacts=plan.duplicate(true)
	ties+=1
	length=clinch.duration
	game.state("clinch")
	game.switch_motion("Guard",.32,game.Motion.BOOK.Guard.duration/length)
	steps=clinch.sounds()

func begin_break():
	rests+=1
	rest_health=game.health.duplicate()
	rest_stamina=game.stamina.duplicate()
	recovered=0.
	skip=false
	length=8. if game.demo else float(game.rest_seconds)
	entry=CROSS_TIME if game.demo else minf(length*.38,CROSS_TIME+.67+game.pair.position.length()*.46+absf(angle_difference(game.pair.rotation.y,poses.CORNER_ANGLE))*.43)
	exit_time=length-CROSS_TIME
	var rate=game.Motion.BOOK.Guard.duration/length
	game.switch_motion("Guard",.36*rate,rate)
	steps=[]
	for i in 6:steps.append([.31+.43*i,"step"])
	steps.append([2.31,"breathing"])
	steps.append([3.74,"relax"])
	var breath=6.67
	var cycle=0
	while breath<exit_time-.8:
		steps.append([breath,"relax" if cycle%3==1 else "breathing"])
		cycle+=1
		breath+=5.2+.65*cycle
	schedule_return()

func schedule_return():
	for i in 4:steps.append([exit_time+.19+.46*i,"step"])

func skip_break():
	if game.phase!="break" or game.paused or skip or game.phase_time>=exit_time:return
	# Finish walking into the corner before taking the return steps.
	skip=true
	exit_time=minf(exit_time,maxf(game.phase_time+.95,entry+1.57))
	length=exit_time+CROSS_TIME
	steps=steps.filter(func(row):return row[0]<exit_time)
	schedule_return()
	game.clip_rate=(game.Motion.BOOK.Guard.duration-game.clip_time)/maxf(.01,length-game.phase_time)

func tick(_dt):
	var t=game.phase_time
	while not steps.is_empty() and steps[0][0]<=t:
		var cue=steps.pop_front()[1]
		if cue=="breathing":game.audio.recovery(game.age)
		elif cue=="relax":game.audio.animal_voice(game.active_speed,.49)
		elif cue=="tie":game.audio.cue(game.audio.take("hold",0,3),game.active_speed,.22)
		elif cue=="separate":game.audio.cue(game.audio.take("shift",0,3),game.active_speed,.18)
		elif cue in ["step","hop"]:game.audio.footstep(int(cue=="hop"),.78,game.active_speed)
		else:game.audio.cue(cue,game.active_speed,.44 if cue=="mitt0" else .62)
	if game.phase=="clinch":
		clinch.phase(t)
		while not contacts.is_empty() and t>=contacts[0][0]:
			var striker=contacts.pop_front()[1]
			if clinch.controlled[striker]:continue
			var impact=game.rng.randf_range(1.95,2.85)
			game.stamina[striker]=maxf(0.,game.stamina[striker]-3.2)
			game.contacts.queue_strike([t,"hit",striker,impact,"body",1 if lead==0 else -1])
			if game.phase!="clinch":return true
		if t>=length:
			lock=0.
			var pressure=1.-minf(game.health[0],game.health[1])*.01
			next_tie=game.age+game.rng.randf_range(24.,32.)-2.0*pressure
			game.next_attacker=1-lead
			game.opponent_can_reply=false
			game.state("live")
			game.select_exchange()
			return true
	else:
		# Interpolate from the bell, including a shortened watch via Enter.
		# Never stack recovery or lose it on the next round reset.
		recovered=maxf(recovered,REGAIN*clampf(t/length,0.,1.))
		if t>=length-.000001:recovered=REGAIN
		for i in 2:
			var gained=recovered*game.recovery_efficiency[i]
			game.health[i]=minf(100.,rest_health[i]+gained)
			game.stamina[i]=minf(100.,rest_stamina[i]+gained)
		outside=smoothstep(.06,entry-.36,t)*(1.-smoothstep(exit_time+.12,length-.08,t))
		if t>=length-.000001:
			outside=0.
			game.round_id+=1
			game.start_round()
			return true
	return false

func travel():
	if game.phase=="break":
		var t=game.phase_time
		# Return from the ropes before opening up along the fixed diagonal.
		# Both fighters reach their seats before the descent starts.
		game.pair.position=game.anchor*(1.-smoothstep(0.,entry*.70,t))
		game.pair.rotation.y=lerp_angle(game.angle_start,poses.CORNER_ANGLE,smoothstep(.0,entry-.38,t))
		game.distance_between=lerpf(game.previous_gap,1.82,smoothstep(0.,.39,t))+(poses.SEAT_DISTANCE+.03)*outside
	elif game.phase=="clinch":
		clinch.travel()

func release_grip():
	lock=0.
	plan.clear()
	contacts.clear()
	for d in game.dynamics:d.bake_stance()

func transition(seconds):
	blending=seconds>0. and game.phase not in ["down","end"]
	blend_time=minf(.25,seconds)

# Keep the outgoing velocity at a cut, fading it to zero before the next strike.
func carry(d,dt):
	var i=d.id
	var rig=d.rig
	var j=d.hip
	var p=rig.get_bone_pose_position(j)
	if d.falling:
		old_frames[i].clear()
		return
	var before=old_frames[i]
	var t=game.clip_time
	if not before.is_empty():
		if blending and t<blend_time and t<=dt*game.clip_rate+.0002:
			drift[i]={"v":before.v.limit_length(.84)}
		if blending and t<blend_time and drift[i].has("v"):
			var move=drift[i].v*t*pow(1.-t/blend_time,2.)
			move.y*=.42
			for b in rig.get_bone_count():rig.set_bone_pose_position(b,rig.get_bone_pose_position(b)+move)
			for hand in d.hands:hand.position+=move
			p+=move
	var v=Vector3.ZERO if before.is_empty() else (p-before.p)/maxf(.001,dt)
	old_frames[i]={"p":p,"v":v}

func shoulder(d,arm):return (12+42*arm) if d.id else (6+6*arm)

func posture(d,dt):
	var i=d.id
	var s=drives[i]
	var hurt=clampf(1.-game.health[i]*.01,0.,1.)
	var wind=clampf(1.-game.stamina[i]*.01,0.,1.)
	var fatigue=clampf(hurt*.86+wind*.43,0.,1.)
	var exhausted=smoothstep(.46,1.,fatigue)
	s.set_target(Vector3(fatigue,exhausted,hurt))
	var substeps=maxi(1,ceili(dt*90.))
	for k in substeps:effort[i]=s.update(dt/substeps)
	if d.falling or game.phase in ["ready","end"]:return
	var f=d.facing
	var rig=d.rig
	var clock=game.age
	var intro=smoothstep(0.,maxf(.02,d.fade),game.clip_time)
	var breath=sin(clock*(3.28+.21*i)+i*1.52)
	var sway=sin(clock*2.7+.61*i)
	var work=effort[i].x*intro
	var slump=effort[i].y*intro
	var t=game.phase_time
	var rest=game.phase=="break"
	var close=game.phase=="clinch"
	if close and clinch.roo.style:
		clinch.roo.body(d,t)
		return
	var tie=lock if close else 0.
	var away=outside if rest else 0.
	var extension=0.
	if game.phase=="live" and game.Motion.BOOK[game.current].id==i:
		for e in d.steps.events:
			extension=maxf(extension,1.-smoothstep(.04,.31,absf(game.clip_time-e[0])))
	var room=(1.-extension*.77)*(1.-tie*.83)*(1.-away*.77)
	var tired=work*room
	var hurt_tilt=slump*room
	var low=away*(1.-.53*smoothstep(entry,exit_time,t)) if rest and exit_time>entry else away
	var rate=tie if close else away
	var corner_turn=smoothstep(.08,.8,t)*(1.-smoothstep(entry-1.1,entry-.4,t)) if rest else 0.
	d.actor.rotation.y=PI*corner_turn
	var travel_x=0.
	var step_cycles=1.
	if close:
		var centered=-f*(.307+.008*weight_shift)-rig.get_bone_pose_position(d.hip).x
		travel_x=lerpf(f*.586,centered,tie)+grip_side*.013
		step_cycles=1.
	elif rest:
		travel_x=-f*(poses.SEAT_DISTANCE-1.36 if i==0 else .99)
		step_cycles=4. if not i else 2.
	var step_in=clinch.entry(i,t) if close else rate
	d.actor.position.x=travel_x*step_in
	d.actor.position.z=f*tie*grip_side*(.124+.005*sway)
	var hip=rig.get_bone_pose_position(d.hip)
	# Turn on the spot, around her own hips. Turning around the middle of the
	# pair mirrored both fighters back to the centre of the ring.
	var stand=Vector3(hip.x,0.,hip.z)
	d.actor.position+=stand-stand.rotated(Vector3.UP,d.actor.rotation.y)
	var settle=Vector3(f*(.023*tired+.019*hurt_tilt*sway),-.039*tired-.043*hurt_tilt,.026*hurt_tilt*sway)
	settle.y+=breath*(.006*tired+.012*low)-(.057 if i==lead else .043)*tie-.029*low
	settle.x+=f*(.018*sin(5.2*t)*tie-.023*away)
	var pitch=.113*tired+.074*hurt_tilt+.093*low+.022*low*breath
	if close:
		var step_inward=smoothstep(.08,.38,t)*(1.-smoothstep(.42,.93,t))
		var split=smoothstep(clinch.release,clinch.release+.22,t)*(1.-smoothstep(clinch.release+.25,length,t))
		settle+=Vector3(-f*.036*split,-.063*step_inward-.032*split,grip_side*f*.041*step_inward)
		pitch+=.125*step_inward-.074*split
	pitch+=tie*(.184 if i==0 else .089)+tie*sin(4.4*t+float(i))*.014
	var idle_u=fposmod(clock*.62+i*.31,1.)
	var guard=Source.at("fighting-idle",idle_u,1)-Source.at("fighting-idle",0.,1)
	var body_pulse=clinch.strike(i,t) if close else Vector3.ZERO
	settle+=Vector3(f*guard.x,guard.y,guard.z*f)*.28*room*intro
	settle.x+=f*body_pulse.x*.024
	pitch+=body_pulse.x*.062
	if close:
		settle.x+=tie*(.018*grip_side*weight_shift+.009*f*shoulder_turn)
		settle.z+=tie*grip_side*.014*shoulder_turn
	var roll=.062*hurt_tilt*sway+f*tie*grip_side*(.124+.012*weight_shift)
	var top=d.pivot(hip,Basis.from_euler(Vector3(roll,.05*hurt_tilt*sway+grip_side*(tie*(.055+.043*shoulder_turn)-.19*body_pulse.x),-f*pitch)))
	top.origin+=settle
	var skull=rig.get_bone_pose_position(d.skull)
	var nod=d.pivot(skull-Vector3.UP*.14,Basis(Vector3.BACK,-f*(.129*tired+.158*hurt_tilt+.16*low+.218*tie)))
	d.move_bones(d.torso_bones,top)
	d.move_bones(d.head_bones,top*nod)
	for arm in 2:
		var arm_list=d.right_arm if arm==0 else d.left_arm
		d.move_bones(arm_list,top)
		d.hands[arm].transform=top*d.hands[arm].transform
		var shoulder_point=rig.get_bone_pose_position(shoulder(d,arm))
		var limit=.37*tired+.39*hurt_tilt
		limit*=1. if arm==(1 if i else 0) else .77
		var relax=d.pivot(shoulder_point,Basis(Vector3.BACK,-f*(limit+.048*breath*tired)))
		d.move_bones(arm_list,relax)
		d.hands[arm].transform=relax*d.hands[arm].transform
	if settle.length_squared()>.00000001 or rate>0.:
		rig.set_bone_pose_position(d.hip,hip+settle)
		for foot in 2:
			var j=69+12*foot if i else 3+6*foot
			var target=rig.get_bone_pose_position(j+2)
			var cycle=step_cycles*step_in
			var phase=fposmod(cycle,1.)
			if close:
				target=clinch.foot(d,foot,target,t,step_in,travel_x)
			else:
				var half=smoothstep(0.,.61,phase) if foot==0 else smoothstep(.39,1.,phase)
				var step=(floorf(cycle)+half)/step_cycles
				target.x+=clampf(travel_x*(step-rate),-.147,.147)*cos(d.actor.rotation.y)
				target.y+=sin(half*PI)*(.064 if i else .073)
				if rest and not i:
					# Bring the rear foot forward before settling back onto the
					# cushion. Keep both heels in front of the wooden frame.
					var ready=smoothstep(.72,.99,step_in)*(1.-corner_turn)
					var stance_world=poses.chair.to_global(Vector3(.44,0.,.19 if foot==0 else -.19))
					var stance_local=rig.global_transform.affine_inverse()*stance_world
					target.x=lerpf(target.x,stance_local.x,ready)
					target.z=lerpf(target.z,stance_local.z,ready)
			var facing_seat=smoothstep(.52,.81,step_in) if rest and not i else 0.
			var forward_knee=Vector3(.51,-.22,.075 if foot==0 else -.075)
			d.steps.align(j,rig.get_bone_pose_position(j)+settle,target,forward_knee,facing_seat)

	if rest:poses.sit(d,t,entry,exit_time)

func place_hand(d,arm,goal,pole,w):
	if w<.00001:return
	var rig=d.rig
	var start=shoulder(d,arm)
	var lower=start+(1 if d.id else 2)
	var shoulder_point=rig.get_bone_pose_position(start)
	var hand=d.hands[arm]
	var a=d.arms
	var target=hand.position.lerp(goal,w)
	var line=target-shoulder_point
	var dist=clampf(line.length(),absf(a.length_a-a.length_b)+.03,a.length_a+a.length_b-.004)
	var dir=line.normalized()
	target=shoulder_point+dir*dist
	var elbow=rig.get_bone_pose_position(lower)
	var hint=elbow-shoulder_point
	var base=hint.slide(dir).normalized()
	var want=pole.slide(dir).normalized()
	if want.length_squared()<.2:want=Vector3.DOWN
	if base.length_squared()<.2:base=want
	var bend=base.slerp(want,w)
	if bend.slide(dir).length_squared()<.001:bend=want
	var fit=a.elbow_ik(shoulder_point,target,bend)
	rig.set_bone_pose_position(lower,elbow.lerp(fit,smoothstep(0.,.63,w)))
	hand.position=target

func hands(d):
	if d.falling:return
	var f=d.facing
	var t=game.phase_time
	if game.phase=="end" and game.winner==1 and not d.id and not game.knockout:
		# Let the guard drop as she exhales after a loss on points.
		for arm in 2:
			var side=1. if arm==0 else -1.
			var shoulder_at=d.rig.get_bone_pose_position(shoulder(d,arm))
			var release=smoothstep(.04+arm*.14,1.08+arm*.17,t)
			var low=Vector3(.142+.031*sin(t*3.1+arm),-.515+.018*sin(4.2*t),side*.117)
			place_hand(d,arm,shoulder_at+low,Vector3(-1.,-.37,side*1.17),release)
		return
	if game.phase=="clinch":
		clinch.hands(d,t)
	elif game.phase=="break":
		for arm in 2:
			var s=f*(1. if arm==0 else -1.)
			var p=d.rig.get_bone_pose_position(shoulder(d,arm))
			var goal=p+Vector3(f*(.19+.051*sin(3.21*t+arm)),(-.396 if not d.id else -.323)+.024*sin(3.34*t),s*.085)
			var w=poses.seating
			goal=goal.lerp(poses.rest_glove(d,arm),w)
			# Recover in the corner. Rest one forearm, then lift the other
			# glove to the brow. Rocky shifts a forepaw when looking up.
			var cycle=fposmod(t-entry,9.43)
			var active=smoothstep(.94,1.71,cycle)*(1.-smoothstep(2.27,3.01,cycle))
			var check=smoothstep(4.14,4.87,cycle)*(1.-smoothstep(5.67,6.51,cycle))
			if not d.id and arm==0:
				var brow=d.rig.get_bone_pose_position(d.skull)+Vector3(.171,.103,.119-.074*smoothstep(1.7,2.4,cycle))
				goal=goal.lerp(brow,w*active*.96)
			if not d.id and arm==1:goal+=Vector3(.06,.099,-.078)*w*check
			if d.id:goal+=Vector3(-.065,.104,s*.072)*w*(check if arm else active*.58)
			var pole=Vector3(-f,-.96,s*.54)
			if d.id:pole=pole.lerp(Vector3(.24,.16,s*1.38),w)
			place_hand(d,arm,goal,pole,smoothstep(.04,.74,outside))
