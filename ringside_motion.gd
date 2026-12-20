extends RefCounted
## Motion layers in the local frame of the two synchronized clips.
const Spring=preload("res://addons/second_order_dynamics/dynamics_vector3.gd")
const HOLD_TIME=3.88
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
	poses.chair.hide()
	contacts.clear()
	next_tie=game.age+game.rng.randf_range(17.,23.)

func wants_clinch():
	if game.demo or game.remaining<5.0 or game.age<next_tie-.001:return false
	attempts+=1
	next_tie=game.age+game.rng.randf_range(7.,11.)
	var winded=1.-minf(game.stamina[0],game.stamina[1])*.01
	return game.rng.randf()<.38+.14*winded

func begin_clinch(who):
	lead=who
	contacts=[[1.49,lead],[2.30,1-lead]]
	ties+=1
	length=HOLD_TIME
	game.state("clinch")
	game.switch_motion("Guard",.32,game.Motion.BOOK.Guard.duration/length)
	steps=[[.25,"step"],[.56,"hop"],[.92,"step"],[1.13,"mitt0"],[1.34,"swing"],[1.96,"step"],[2.15,"swing"],[2.62,"exhale"],[3.14,"step"],[3.45,"hop"]]

func begin_break():
	rests+=1
	rest_health=game.health.duplicate()
	rest_stamina=game.stamina.duplicate()
	recovered=0.
	skip=false
	length=8. if game.demo else float(game.rest_seconds)
	entry=CROSS_TIME if game.demo else minf(length*.38,CROSS_TIME+game.pair.position.length()*.54)
	exit_time=length-CROSS_TIME
	poses.chair.show()
	game.switch_motion("Guard",.33,game.Motion.BOOK.Guard.duration/length)
	steps=[]
	for i in 5:steps.append([.31+.361*i,"step" if i%2==0 else "hop"])
	steps.append([2.31,"breathing"])
	steps.append([3.74,"roo0"])
	if length>9.:steps.append([6.67,"breathing"])
	schedule_return()

func schedule_return():
	for i in 4:steps.append([exit_time+.19+.43*i,"hop" if i%2 else "step"])

func skip_break():
	if game.phase!="break" or game.paused or skip or game.phase_time>=exit_time:return
	# Finish walking into the corner before taking the return steps.
	skip=true
	exit_time=minf(exit_time,maxf(game.phase_time+.95,entry+1.57))
	length=exit_time+CROSS_TIME
	steps=steps.filter(func(row):return row[0]<exit_time)
	schedule_return()
	game.clip_rate=(game.Motion.BOOK.Guard.duration-game.clip_time)/maxf(.01,length-game.phase_time)

func tick(dt):
	var t=game.phase_time
	while not steps.is_empty() and steps[0][0]<=t:
		var cue=steps.pop_front()[1]
		if cue=="breathing":game.audio.recovery(game.age)
		else:game.audio.cue(cue,game.active_speed,.44 if cue=="mitt0" else .62)
	if game.phase=="clinch":
		lock=smoothstep(.12,1.14,t)*(1.-smoothstep(2.61,3.75,t))
		while not contacts.is_empty() and t>=contacts[0][0]:
			var striker=contacts.pop_front()[1]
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
			game.health[i]=minf(100.,rest_health[i]+recovered)
			game.stamina[i]=minf(100.,rest_stamina[i]+recovered)
		outside=smoothstep(.06,entry,t)*(1.-smoothstep(exit_time,length-.08,t))
		if t>=length-.000001:
			outside=0.
			game.round_id+=1
			game.start_round()
			return true
	return false

func travel():
	if game.phase=="break":
		var diagonal=PI*.25+roundf((game.angle_start-PI*.25)/(PI*.5))*PI*.5
		var t=game.phase_time
		poses.chair.rotation.y=diagonal
		poses.chair.position=Vector3(-2.51,0,0).rotated(Vector3.UP,diagonal)
		# Slide the seat in and take it out along the corner diagonal.
		var show=smoothstep(.04,1.25,t)*(1.-smoothstep(exit_time+.18,exit_time+1.44,t))
		poses.chair.visible=show>.001
		poses.chair.position+=Vector3(-1.73,0,0).rotated(Vector3.UP,diagonal)*(1.-show)
		game.pair.position=game.anchor*(1.-smoothstep(0.,entry,t))
		game.pair.rotation.y=lerp_angle(game.angle_start,diagonal,smoothstep(0.,entry,t))
		game.distance_between=lerpf(game.previous_gap,1.82,smoothstep(0.,.39,t))+2.54*outside
	elif game.phase=="clinch":
		var goal=game.anchor.clamp(Vector3(-1.86,0,-1.86),Vector3(1.86,0,1.86))
		if game.demo:goal=game.anchor*.62
		game.pair.position=game.anchor.lerp(goal,smoothstep(.12,1.3,game.phase_time))
		game.pair.rotation.y=game.angle_start+(.224 if lead==0 else -.224)*smoothstep(.76,3.26,game.phase_time)
		game.distance_between=lerpf(game.previous_gap,1.82,smoothstep(0.,.35,game.phase_time))-1.21*lock

func release_grip():
	lock=0.
	contacts.clear()
	for d in game.dynamics:
		for j in d.shown_pose.size():d.shown_pose[j]=d.actor.transform*d.shown_pose[j]
		for k in d.shown_hands.size():d.shown_hands[k]=d.actor.transform*d.shown_hands[k]
		d.actor.transform=Transform3D.IDENTITY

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
	var travel_x=0.
	var step_cycles=1.
	if close:
		var centered=-f*.31-rig.get_bone_pose_position(d.hip).x
		travel_x=lerpf(f*.593,centered,tie)+(.015 if lead==0 else -.015)
	elif rest:
		travel_x=-f*(1.55 if i==0 else .99)
		step_cycles=3. if not i else 2.
	d.actor.position.x=travel_x*rate
	d.actor.position.z=f*tie*(.121+.012*sway)
	var hip=rig.get_bone_pose_position(d.hip)
	var settle=Vector3(f*(.023*tired+.019*hurt_tilt*sway),-.039*tired-.043*hurt_tilt,.026*hurt_tilt*sway)
	settle.y+=breath*(.006*tired+.012*low)-.047*tie-.029*low
	settle.x+=f*(.018*sin(5.2*t)*tie-.023*away)
	var pitch=.113*tired+.074*hurt_tilt+.093*low+.022*low*breath
	pitch+=tie*(.171 if i==0 else .091)+tie*sin(4.4*t+float(i))*.024
	var idle_u=fposmod(clock*.62+i*.31,1.)
	var guard=Source.at("fighting-idle",idle_u,1)-Source.at("fighting-idle",0.,1)
	var body_pulse=poses.inside(i,t,lead) if close else Vector3.ZERO
	settle+=Vector3(f*guard.x,guard.y,guard.z*f)*.28*room*intro
	settle.x+=f*body_pulse.x*.024
	pitch+=body_pulse.x*.062
	var roll=.062*hurt_tilt*sway+f*tie*.087
	var top=d.pivot(hip,Basis.from_euler(Vector3(roll,.05*hurt_tilt*sway+(.11 if lead else -.11)*body_pulse.x,-f*pitch)))
	top.origin+=settle
	var skull=rig.get_bone_pose_position(d.skull)
	var nod=d.pivot(skull-Vector3.UP*.14,Basis(Vector3.BACK,-f*(.129*tired+.158*hurt_tilt+.16*low+.143*tie)))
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
			var cycle=step_cycles*rate
			var phase=fposmod(cycle,1.)
			var ahead=(foot==1)==close
			var half=smoothstep(0.,.61,phase) if ahead else smoothstep(.39,1.,phase)
			var step=(floorf(cycle)+half)/step_cycles
			target.x+=clampf(travel_x*(step-rate),-.147,.147)
			target.y+=sin(half*PI)*(.064 if i else .073)
			d.steps.align(j,rig.get_bone_pose_position(j)+settle,target)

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
		var other=game.dynamics[1-d.id]
		for arm in 2:
			var sign_z=f*(1. if arm==0 else -1.)
			var high=arm==lead
			var j=shoulder(other,1-arm)
			var at=other.rig.get_bone_pose_position(j)+other.actor.position-d.actor.position
			var reach=Vector3(.092*f,.045+.016*sin(t*4.),.088*sign_z)
			var pole=Vector3(-f,-.5,sign_z*1.94)
			if not high:
				reach=Vector3(-.118*f,-.171+.018*sin(t*5.),.089*sign_z)
				pole=Vector3(-f,-1.7,.73*sign_z)
				var strike=poses.inside(d.id,t,lead)
				var torso=other.rig.get_bone_pose_position(other.hip)+other.actor.position-d.actor.position
				if other.id:
					var ribs=other.rig.get_bone_pose_position(6).lerp(other.rig.get_bone_pose_position(9),.29)
					torso=ribs+other.actor.position-d.actor.position+Vector3(-f*.25,.025,sign_z*.060)
				else:
					var ribs=other.rig.get_bone_pose(1)*Vector3(.097,.248,.106)
					torso=ribs+other.actor.position-d.actor.position+Vector3(-f*.219,.015,sign_z*.014)
				var free=at+reach
				free.x-=f*.137*strike.y
				free.y-=.066*strike.y
				# Hold the free glove outside the ribs until the short punch starts.
				free.z+=sign_z*(strike.z+.08*strike.y+(.076 if d.id else .025))
				reach=free.lerp(torso,strike.x)-at
				pole.z+=sign_z*(.74*strike.x+.8*strike.y)
			var clasp=smoothstep(.17,.95,lock)
			at.z+=.125*sign_z*sin(PI*clasp)
			place_hand(d,arm,at+reach,pole,clasp)
	elif game.phase=="break":
		for arm in 2:
			var s=f*(1. if arm==0 else -1.)
			var p=d.rig.get_bone_pose_position(shoulder(d,arm))
			var goal=p+Vector3(f*(.19+.051*sin(3.21*t+arm)),(-.396 if not d.id else -.323)+.024*sin(3.34*t),s*.085)
			var w=poses.seating
			goal=goal.lerp(poses.rest_glove(d,arm),w)
			var pole=Vector3(-f,-.96,s*.54)
			if d.id:pole=pole.lerp(Vector3(.24,.16,s*1.38),w)
			place_hand(d,arm,goal,pole,smoothstep(.04,.74,outside))
