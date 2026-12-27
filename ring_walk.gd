extends RefCounted
## Each fighter has an independent stance centre, foot cadence and steering
## policy. Formation is reconstructed from them for the old two-person clips.
const LIMIT=2.942
const BASE=1.854
const X=Vector3.RIGHT
const UP=Vector3.UP
const Z=Vector3.BACK
var b
var rng=RandomNumberGenerator.new()
var pos=[Vector3.ZERO,Vector3.ZERO]
var vel=[Vector3.ZERO,Vector3.ZERO]
var push=[Vector3.ZERO,Vector3.ZERO]
var side=[1.,-1.]
var advance=[0.,0.]
var change=[0.,0.]
var turn=[0.,0.]
var escape=[0.,0.]
var delta=[Vector3.ZERO,Vector3.ZERO]
var shape=BASE
var start_shape=BASE
var moving=false
var initiative=0
var press_until=0.
var wait=0.
var steps=0
var rope_rebounds=[0,0]
var fall_shift=Vector3.ZERO
var open_until=0.
var next_reset=0.
var runner=0
var route=[Vector3.ZERO,Vector3.ZERO]
var travel_time=0.
# Pressure: who dominates, and how long the other one is held on the ropes.
var boss=-1
var pin_left=0.
var pin_rest=0.
var dash_ready=[0.,0.]
var leapt=[-9.,-9.]

func _init(game):
	b=game

func reset():
	boss=-1
	pin_left=0.
	pin_rest=0.
	dash_ready=[0.,0.]
	leapt=[-9.,-9.]
	moving=false
	rng.seed=(b.rng.seed ^ 694103) + b.round_id*971
	vel.fill(Vector3.ZERO)
	delta.fill(Vector3.ZERO)
	push.fill(Vector3.ZERO)
	escape.fill(0.)
	change.fill(0.)
	turn.fill(0.)
	initiative=rng.randi_range(0,1)
	press_until=b.age+rng.randf_range(5.5,8.5)
	wait=b.age+rng.randf_range(3.,6.)
	shape=BASE
	steps=0
	rope_rebounds.fill(0)
	open_until=0.
	next_reset=b.age+10.
	fall_shift=Vector3.ZERO

func wants_steps():
	if b.demo:return false
	if b.distance_between>2.26:
		# Walk back into range before choosing either a clinch or an attack.
		open_until=0.
		travel_time=clampf(.55+(b.distance_between-2.)*.62,1.,2.15)
		return true
	if b.current=="Guard" or b.remaining<2.8 or b.age<wait:return false
	wait=b.age+rng.randf_range(4.4,8.6)
	travel_time=rng.randf_range(1.33,2.38)
	if b.age>=next_reset and b.remaining>5.:
		next_reset=b.age+rng.randf_range(16.,28.)
		runner=rng.randi_range(0,1) if absf(b.stamina[0]-b.stamina[1])<18. else int(b.stamina[1]<b.stamina[0])
		# Pick an unoccupied sector to pull out into. The other fighter may
		# keep a guard on the spot, cut an angle, or follow with a delay.
		var forward=(pos[runner]-pos[1-runner]).normalized()
		var lateral=forward.cross(UP)
		var flank=1. if pos[runner].dot(lateral)<0. else -1.
		route[runner]=route_target(pos[runner]+forward*2.35+lateral*flank*1.16)
		route[1-runner]=route_target(pos[1-runner]+lateral*rng.randf_range(-.87,.35)*flank-forward*.31)
		open_until=b.age+rng.randf_range(1.78,2.41)
		travel_time=open_until-b.age+1.84
	return true

func begin():
	# Enter/leave paired actions without dropping the visible stance offset.
	if b.demo:return
	if b.phase!="live":
		if moving:
			for d in b.dynamics:d.bake_stance()
			moving=false
		return
	if not moving:
		shape=b.distance_between
		for i in 2:
			pos[i]=b.pair.position+b.pair.basis.x*(i-.5)*shape
			vel[i]=Vector3.ZERO
			delta[i]=Vector3.ZERO
			push[i]=Vector3.ZERO
			change[i]=0.
		moving=true
	start_shape=shape

func tactic(i):
	# A retreat, an angle change or a planted guard lasts for this fighter only.
	change[i]=b.age+rng.randf_range(.73,1.94)
	var pressing=i==initiative
	var hold=rng.randf()<.19
	var urgency=1. if pressing else -1.
	advance[i]=rng.randf_range(.33,.69)*urgency if not hold else rng.randf_range(-.08,.12)
	side[i]=rng.randf_range(.19,.62)*(-1. if rng.randf()<.5 else 1.)
	if hold:side[i]*=.24
	if rng.randf()<.18:advance[i]*=-.45

func corner_bias(p):
	# A soft inward preference only applies in the four corner pockets.
	# The middle of each rope remains usable for natural circling and rebounds.
	var x_weight=smoothstep(1.72,2.76,absf(p.x))
	var z_weight=smoothstep(1.72,2.76,absf(p.z))
	var strength=x_weight*z_weight*.82
	return Vector3(-signf(p.x),0.,-signf(p.z)).normalized()*strength

func route_target(p):
	var v=limit(p)
	return limit(v+corner_bias(v)*.78)

func goal(i,dir,gap,attack,walking):
	if b.age>=change[i]:tactic(i)
	var forward=dir*(1. if i==0 else -1.)
	var across=forward.cross(UP)
	var pace=lerpf(.70,1.,b.stamina[i]*.01)
	var distance=gap-shape
	var drive=advance[i]
	if attack==i:drive+=.16
	if distance>.23:drive+=minf(.86,distance*1.52)
	if distance<-.09:drive+=maxf(-.66,distance*2.9)
	var inward=corner_bias(pos[i])
	var cmd=forward*drive+across*side[i]+inward
	if b.age<escape[i]:
		cmd=across*turn[i]*.88+forward*.42-wall_normal(pos[i])*.29+inward*1.2
	elif walking and b.age<open_until:
		var step=(route[i]-pos[i])*1.9+inward*1.15
		return step.limit_length(1.19 if i==runner else .53)*pace
	elif walking and gap>2.09:
		cmd=forward*clampf((gap-1.89)*1.62,.35,1.18)+across*side[i]*.32+inward
	if boss>=0 and not (walking and b.age<open_until):
		var other=pos[1-boss]
		if i==boss:
			# Stand between the opponent and the middle of the ring, and walk them back.
			var outward=other.normalized() if other.length()>.3 else forward
			cmd+=((other-outward*shape)-pos[i]).limit_length(1.)*1.1+forward*.3
		elif pin_rest<=0.:
			cmd=cmd*.5-forward*.45
	return cmd.limit_length(1.15)*pace*(1.12 if walking else .89)

func pressure(dt,walking,attack):
	var edge=(b.health[0]-b.health[1])+(b.stamina[0]-b.stamina[1])*.4
	boss=-1
	if absf(edge)>10.:
		boss=0 if edge>0. else 1
		initiative=boss
		press_until=maxf(press_until,b.age+1.)
	var pinned=boss>=0 and maxf(absf(pos[1-boss].x),absf(pos[1-boss].z))>2.45
	pin_rest=maxf(0.,pin_rest-dt)
	if pinned and pin_rest<=0.:pin_left+=dt
	else:pin_left=maxf(0.,pin_left-dt)
	if pin_left>4.5: # after this long the pinned boxer gets a chance to slip out
		pin_left=0.
		pin_rest=5.
	for i in 2:
		if b.age<dash_ready[i] or (pinned and i!=boss and pin_rest<=0.):continue
		var rate=1.1 if not walking and attack==1-i else .16
		# Hit and move: step off right after finishing a punch or a combination.
		if not walking and attack==i and b.clip_time>b.Motion.BOOK[b.current].duration*.7:rate=1.8
		if boss>=0 and pin_rest>0. and i!=boss:rate=2.5
		if rng.randf()<rate*dt:dash(i)

# A sharp step off the line, around the opponent and away from the ropes.
func dash(i):
	var toward=(pos[1-i]-pos[i]).normalized()
	var across=toward.cross(UP)
	if across.dot(pos[i])>0.:across=-across
	push[i]+=across*3.1+toward*(.9 if pos[i].distance_to(pos[1-i])>1.6 else .15)
	dash_ready[i]=b.age+rng.randf_range(2.4,4.8)
	leapt[i]=b.age

func wall_normal(p):
	return Vector3(signf(p.x),0,0) if absf(p.x)>absf(p.z) else Vector3(0,0,signf(p.z))

func rebound(i,normal,amount):
	if not moving or b.age<escape[i]:return
	if boss==1-i and pin_rest<=0.: # held on the ropes: no easy way out
		push[i]-=normal*.15
		vel[i]=vel[i].slide(normal)
		return
	# Release tangentially towards open canvas instead of walking into the post.
	var across=(pos[1-i]-pos[i]).normalized().cross(UP)
	turn[i]=1. if across.dot(-pos[i])>=0. else -1.
	escape[i]=b.age+rng.randf_range(.92,1.63)
	push[i]-=normal*(.42+.54*amount)
	vel[i]=vel[i].slide(normal)
	rope_rebounds[i]+=1
	if initiative!=i:press_until=minf(press_until,b.age+.61)

func hit(i,power,blocked,inward=Vector3.ZERO):
	if not moving or b.series.striking:return
	var dir=(pos[i]-pos[1-i]).normalized()
	var normal=inward.slide(UP)
	if normal.length_squared()>.01:
		dir=dir.lerp(normal.normalized(),.36 if blocked else .48).normalized()
	push[i]+=dir*clampf(power*.119,.15,.93)*(.43 if blocked else 1.)

func limit(p):
	var v=p.clamp(Vector3(-LIMIT,0,-LIMIT),Vector3(LIMIT,0,LIMIT))
	# Keep room for corner pads.
	if absf(v.x)+absf(v.z)>5.39:
		var normal=Vector3(signf(v.x),0,signf(v.z)).normalized()
		v-=normal*(v.dot(normal)-5.39/sqrt(2.))
	# Reserve the seat and space for the feet in the occupied corner.
	var to_seat=-b.motion_layer.poses.chair.basis.x
	var depth=v.dot(to_seat)-(b.motion_layer.poses.SEAT_DISTANCE-.84)
	return v-to_seat*maxf(0.,depth)

func frame():
	var line=pos[1]-pos[0]
	b.pair.position=(pos[0]+pos[1])*.5
	b.pair.rotation.y=atan2(-line.z,line.x)
	b.distance_between=line.length()

func move(dt,gap,blend):
	if dt<=0.:return
	if b.series.active:
		var last=pos.duplicate()
		b.series.move_pair(gap)
		foot_motion(last,dt)
		return
	if b.age>=press_until:
		initiative=1-initiative
		press_until=b.age+rng.randf_range(4.7,8.1)
		change[initiative]=0.
	var old=pos.duplicate()
	var line=pos[1]-pos[0]
	var dir=line.normalized()
	var dist=line.length()
	var info=b.Motion.BOOK[b.current]
	var walking=info.id<0
	var attack=int(info.id)
	var contact=0.
	for e in info.events:
		if e[1] in ["hit","guard","miss"]:
			contact=maxf(contact,1.-smoothstep(.056,.474,absf(e[0]-b.clip_time)))
	pressure(dt,walking,attack)
	var next_shape=lerpf(start_shape,gap,blend)
	var stretch=next_shape-shape
	for i in 2:
		var target=goal(i,dir,dist,attack,walking)
		vel[i]=vel[i].move_toward(target,dt*(3.25 if b.age<escape[i] else 2.4))
		# The attacker's planted foot carries more of the recorded lunge.
		var share=.5 if walking else .76 if i==attack else .24
		var forward=dir*(1. if i==0 else -1.)
		var drift=vel[i].lerp(vel[i].slide(forward),contact*.66)
		pos[i]+=dt*(drift*(1.-contact*.44)+push[i])-forward*stretch*share
		push[i]*=exp(-6.9*dt)
	shape=next_shape
	# Draw into punching range only during an actual exchange. Either fighter
	# can still miss a moving target. Do not tunnel through the other stance.
	var separation=pos[1]-pos[0]
	var gap_error=separation.length()-shape
	var freedom=INF if walking else lerpf(.36,.006,contact)
	var adjust=gap_error-clampf(gap_error,-minf(.195,freedom),freedom)
	adjust=clampf(adjust,-dt*2.,dt*2.)
	var axis=separation.normalized()
	for i in 2:
		var share=.5 if walking else .67 if i==attack else .33
		pos[i]=limit(pos[i]+axis*adjust*(1. if not i else -1.)*share)
	# If one boxer is pinned, stop the other at a safe fighting distance.
	var actual=pos[1].distance_to(pos[0])
	var missing=maxf(0.,maxf(1.085,shape-.18)-actual)
	if missing>0.:
		var first=0 if pos[0].length_squared()<pos[1].length_squared() else 1
		pos[first]=limit(pos[first]+axis*missing*(1. if first else -1.))
	frame()
	foot_motion(old,dt)

func foot_motion(old,dt):
	for i in 2:
		delta[i]=delta[i].lerp((pos[i]-old[i])/dt,1.-exp(-14.*dt))

func place(d):
	if not moving or b.phase!="live":return
	d.actor.position.x-=d.facing*(b.distance_between-shape)*.5

# Rocky boxes, but moves like a kangaroo: small bounces while moving,
# a real leap on a sharp step, feet down while punching.
func hop() -> Vector2:
	var speed=Vector2(delta[1].x,delta[1].z).length()
	var bounce=.038*smoothstep(.10,.55,speed)*absf(sin(b.age*7.4))
	if int(b.Motion.BOOK[b.current].id)==1:bounce*=.2
	# Use the recorded approach and landing during punches.
	var t=clampf(b.age-leapt[1],0.,.32)
	var lift=.5*9.81*t*(.32-t) if b.current=="Guard" and b.roo.kick<0. else 0.
	return Vector2(lift,bounce)

func prepare_fall():
	var axis=b.pair.basis.x
	var reach=axis*(-2.13 if b.loser==0 else 1.86)
	var margin=Vector3(2.94,0.,2.94)
	var end=b.anchor+reach
	fall_shift=limit(end.clamp(-margin,margin))-end

func landing(root,t):
	var p=b.anchor+root.rotated(UP,b.angle_start)
	if b.demo:return p.limit_length(.93)
	return p+fall_shift*smoothstep(.03,.81,t)
