extends RefCounted
## Plan one footfall at a time in ring space. The planted foot stays on
## the canvas even while the formation translates and turns underneath it.
const UP=Vector3.UP
var planted=[Vector3.ZERO,Vector3.ZERO]
var origin=Vector3.ZERO
var landing=Vector3.ZERO
var last_hip=Vector3.ZERO
var velocity=Vector3.ZERO
var swing=-1
var last_foot=-1
var u=0.
var seconds=0.
var clearance=0.
var hop=0.
var bound=false
# For a paired jump, X measures seconds since toe-off and Y the air time.
# Begin with a short preload. Ground coordinates live in ring space.
var air=Vector2.ZERO
var takeoff=[Vector3.ZERO,Vector3.ZERO]
var arrival=[Vector3.ZERO,Vector3.ZERO]
var in_flight=false
var landed=false
var preload_lift=[0.,0.]
var last_lift=[0.,0.]
var lead_push=0.
var valid=false
var settled=0.
const BANK=preload("res://assets/BoxingArms.res")
# Source frames at mid-swing, indexed by stepping foot (R, L).
const PEAK={"Advance":[95,57],"Retreat":[88,73],"SideStepLeft":[31,23],"SideStepRight":[22,31]}
var take=""
var take_at=0.
var take_weight=0.

func recorded_lift():
	var a:Animation=BANK.get_animation(take)
	var peak=PEAK[take][swing]
	var span=5. if take.begins_with("Side") else 6.
	take_at=(peak+span*(2.*u-1.))*a.step
	take_weight=sin(PI*u)
	# Remove any difference in floor level between the two recorded contacts.
	var track=4+swing
	var start=a.position_track_interpolate(track,(peak-span)*a.step).y
	var end=a.position_track_interpolate(track,(peak+span)*a.step).y
	var top=a.position_track_interpolate(track,peak*a.step).y-.5*(start+end)
	var rise=a.position_track_interpolate(track,take_at).y-lerpf(start,end,u)
	return clampf(rise/maxf(.01,top),0.,1.)


# The quick travelling skip and the two-foot leap both use the same gravity.
# The planned leap has priority, so they cannot sum on the same step.
func flight():
	if air.y>0.:
		var elapsed=clampf(air.x,0.,air.y)
		return .5*9.81*elapsed*(air.y-elapsed)
	if not bound or swing<0:return 0.
	var at=clampf(u-.16,0.,.70)
	return .5*9.81*seconds*seconds*at*(.70-at)

func prepare(window:Vector2):
	if window.y>0. and air.y==0.:
		preload_lift=last_lift.duplicate()
		swing=-1
		take_weight=0.
		bound=false
		settled=0.
	air=window
	if air.y==0.:
		in_flight=false
		landed=false

func jump_feet(b,aim,fore,across,dt):
	if air.x<0.:return
	var phase=clampf(air.x/air.y,0.,1.)
	if not in_flight:
		in_flight=true
		takeoff=planted.duplicate()
		arrival=planted.duplicate()
	for k in 2:
		var target=aim[k]+velocity*maxf(0.,air.y-air.x)*.71
		var side=1. if k==0 else -1.
		# Tuck the hocks closer under the pelvis without crossing the legs.
		target+=fore*(.068 if not k else -.035)
		target+=across*side*maxf(0.,.128-(target-last_hip).dot(across)*side)
		if phase<.84:
			var goal=b.walk.limit(takeoff[k]+(target-takeoff[k]).limit_length(.48))
			arrival[k]=arrival[k].move_toward(goal,dt*3.1)
		planted[k]=takeoff[k].lerp(arrival[k],smoothstep(0.,1.,phase))
	if phase>=1. and not landed:
		landed=true
		b.walk.steps+=1
		b.audio.footstep(1,maxf(.53,velocity.length()),b.active_speed)

func reset():
	air=Vector2.ZERO
	in_flight=false
	landed=false
	last_lift.fill(0.)
	preload_lift.fill(0.)
	lead_push=0.
	hop=0.
	bound=false
	take=""
	take_weight=0.
	valid=false
	swing=-1
	last_foot=-1
	velocity=Vector3.ZERO
	settled=0.
	u=0.

func plant(d,b,dt):
	var frame=d.rig.global_transform
	var inv=frame.affine_inverse()
	var hip=frame*d.rig.get_bone_pose_position(d.hip)
	var aim=[]
	var height=[]
	var legs=[69,81] if d.id else [3,9]
	var fore=frame.basis.x*d.facing
	var across=frame.basis.z*d.facing
	if valid and hip.distance_to(last_hip)>.67:reset()
	if valid:
		var v=(hip-last_hip).slide(UP)/maxf(dt,.00001)
		velocity=velocity.lerp(v.limit_length(1.7),1.-exp(-13.*dt))
	last_hip=hip
	for k in 2:
		var pose=d.rig.get_bone_pose(legs[k]+2)
		var point=frame*pose.origin
		var y=.165 if d.id else .118
		if not d.id:
			for vertex in d.steps.SOLE[k]:
				y=maxf(y,.001-(pose.basis*vertex).y)
		height.append(y)
		var forward=(.244+.072*lead_push if k else -.232) if not d.id else (-.047 if k else -.233)
		var neutral=hip+fore*forward+across*((-.182 if k else .182) if not d.id else (-.173 if k else .18))
		# A wider base for a human boxer and a short, trailing hock for Rocky.
		var desired=neutral.lerp(point,.38 if d.id else .23).slide(UP)
		aim.append(desired)
		if not valid:planted[k]=point.slide(UP)
	valid=true
	var speed=velocity.length()
	var fatigue=1.-b.stamina[d.id]*.01
	var error=[aim[0]-planted[0],aim[1]-planted[1]]
	if air.y>0.:
		jump_feet(b,aim,fore,across,dt)
	elif swing<0:
		settled+=dt
		var forward=velocity.dot(fore)
		var leg=1 if forward>=0. or lead_push>.32 else 0
		if absf(velocity.dot(across))>absf(forward):leg=0 if velocity.dot(across)>0. else 1
		if last_foot==leg and error[1-leg].length()>.068:leg=1-leg
		if error[1-leg].length()>error[leg].length()+.115:leg=1-leg
		var need=error[leg].length()
		var urgent=need>.18
		if urgent or (settled>.036 and (need>.105 or (need>.042 and speed>.43))):
			swing=leg
			take="Advance" if forward>=0. else "Retreat"
			if absf(velocity.dot(across))>absf(forward):
				take="SideStepLeft" if velocity.dot(across)<0. else "SideStepRight"
			u=0.
			origin=planted[leg]
			seconds=clampf(.203+.022*fatigue-.055*speed-(.029 if urgent else 0.),.146,.222)
			if d.id:seconds*=.96
			var target=aim[leg]+velocity*(seconds*.78)
			landing=origin+(target-origin).limit_length(.45)
			bound=d.id==1 and swing==1 and take=="Advance" and (landing-origin).dot(fore)>.135
			clearance=clampf(landing.distance_to(origin)*.205,.030,.082)*(.78 if d.id else 1.)
	if swing>=0:
		u=minf(1.,u+dt/seconds)
		if u<.74:
			var predicted=aim[swing]+velocity*(seconds*(1.-u)+.044)
			landing=landing.move_toward(predicted,dt*.94)
		# The stepping foot lands under its own hip, never across its partner.
		var side=1. if swing==0 else -1.
		var spread=(landing-hip).dot(across)*side
		landing+=across*side*maxf(0.,.098-spread)
		landing=b.walk.limit(origin+(landing-origin).limit_length(.46))
		planted[swing]=origin.lerp(landing,smoothstep(0.,1.,u))
		if u>=1.:
			take_weight=0.
			last_foot=swing
			swing=-1
			settled=0.
			d.steps.lock_count+=1
			b.walk.steps+=1
			if speed>.22:b.audio.footstep(d.id,speed,b.active_speed)
	for k in 2:
		var j=legs[k]
		var thigh=d.rig.get_bone_pose_position(j)
		var foot=planted[k]
		var side=1. if k==0 else -1.
		var lift=lerpf(sin(PI*u),recorded_lift(),.63 if not d.id else .46)*clearance if k==swing else 0.
		if k==swing and air.y==0.:
			lift=b.boxing.mixamo.lift(d.id,k,u,lift)
		if air.y>0.:
			var phase=clampf(air.x/air.y,0.,1.)
			lift=preload_lift[k]*(1.-smoothstep(-.067,0.,air.x))
			lift+=hop*.41*pow(sin(phase*PI),2.)
		last_lift[k]=lift
		# Emergency recovery under an impact, bounded by the actual leg reach.
		var ray=foot-hip.slide(UP)
		var max_span=.536 if d.id else .431
		if ray.length()>max_span:
			foot=hip.slide(UP)+ray.limit_length(max_span)
			planted[k]=foot
		foot.y=height[k]+lift+hop
		var pole=Vector3(d.facing*.59,-.14,d.facing*side*.17)
		d.steps.align(j,thigh,inv*foot,pole,.44 if d.id else .87)
