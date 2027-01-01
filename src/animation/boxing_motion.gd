extends RefCounted
## Procedural guard, punch preparation and recovery in the fighter's frame.
## The two actors have independent cadence, guard height and lead-hand reach.
const Stepper=preload("res://src/animation/boxing_steps.gd")
const UP=Vector3.UP
const Ref=preload("res://src/animation/reference_motion.gd")
var b
var mixamo = preload("res://src/animation/capture/mixamo_motion.gd").new()
var feet=[preload("res://src/fighters/rapi/shiho_footwork.gd").new(),Stepper.new()]
var rhythm=[0.,1.61]
var intensity=[0.,0.]
var last_impact=[-10.,-10.]
var force=[0.,0.]
var to_ribs=[false,false]
var accent=-1
var rng=RandomNumberGenerator.new()
var cue=[]
var side=[1.,-1.]
var pattern=[0,0]
var serial=0

func _init(bout):
	b=bout

func reset():
	for step in feet:step.reset()
	feet[0].rng.seed=b.rng.state ^ 723127
	rhythm=[0.,1.61]
	intensity.fill(0.)
	last_impact.fill(-10.)
	force.fill(0.)
	accent=-1
	rng.seed=b.rng.state ^ 1830567
	side=[1.,-1.]
	pattern=[0,0]
	serial=0
	cue.clear()

func begin(code,events=null):
	cue.clear()
	accent=-1
	if b.phase!="live":return
	serial+=1
	var info=b.Motion.BOOK[code]
	for e in (info.events if events==null else events):
		if e[1] in ["hit","guard","miss"]:cue.append(b.series.punch(e) if b.series.striking else e)
	if not b.demo and not b.series.active and rng.randf()<.04:
		accent=int(info.id) if info.id>=0 else rng.randi_range(0,1)
	for i in 2:
		# Vary the exit shoulder, hand position and timing from exchange to exchange.
		pattern[i]=(serial+2*i+int(info.id==i))%3
		side[i]=1. if (serial+i)%2==0 else -1.

func impact(id,amount,kind,hand,block):
	last_impact[id]=b.age
	force[id]=b.reaction_strength*(.17 if block else clampf(amount*.14,.25,1.))
	side[id]=hand
	to_ribs[id]=kind=="body" and not block

func recoil(i):
	var age=b.age-last_impact[i]
	return force[i]*smoothstep(0.,.092,age)*(1.-smoothstep(.096,.49,age))

# Only retime the body tracks. Keep the impact, scoring and round clocks
# exact. The load lingers, then the gloves accelerate into a held contact.
func sample_time(t):
	if b.phase!="live":return t
	var sample=t
	for e in cue:
		var dt=t-e[0]
		var power=1. if e[4] in ["cross","hook","up","body"] else .63
		if e[1]=="miss":power*=.61
		if dt<-.314 or dt>.183:continue
		if dt<-.026:
			var u=(dt+.314)/.288
			sample-=.031*power*pow(sin(u*PI),2.)
		if dt>0.:
			var linger=dt*(1.-smoothstep(.026,.171,dt))
			sample-=.73*power*linger
	return sample

func fights():
	return b.phase in ["ready","intro","live"]

func bell(t,center,span):
	return 1.-smoothstep(0.,span,absf(t-center))

func clock(dt):
	for i in 2:
		var movement=b.walk.delta[i].length() if b.walk.moving else 0.
		var rate=(5.28 if i==0 else 4.12)+clampf(movement,0.,1.4)*2.1
		rhythm[i]+=dt*rate*lerpf(.72,1.,b.stamina[i]*.01)
		intensity[i]=lerpf(intensity[i],movement,1.-exp(-11.*dt))

func blend(d):
	return smoothstep(0.,maxf(d.fade,.08),b.clip_time) if d.fade>0. else 1.

# Blend back to the braced stance as the back approaches a rope.
# Free bobbing here can unload the cable before its recoil reaches the hips.
func room(i):
	if b.phase!="live" or not b.walk.moving:return 1.
	var pos=b.walk.pos[i]
	return 1.-smoothstep(2.28,2.67,maxf(absf(pos.x),absf(pos.z)))

func body(d):
	if d.falling or not fights():return
	var i=d.id
	var f=d.facing
	var r=rhythm[i]
	var drive=clampf(intensity[i],0.,1.)
	var space=room(i)
	var tired=1.-b.stamina[i]*.01
	var wobble=sin(r*.53+.53*i)
	var travel=feet[i]
	travel.lead_push=0.
	var custom=b.moves.ribs or b.moves.actor==i or b.series.active
	if i and b.phase=="live":
		var leap=Ref.jump(cue,b.clip_time,b.Motion.BOOK[b.current].duration)
		if custom or (space<.18 and travel.air.y==0.):leap=Vector2.ZERO
		travel.prepare(leap)
	var step_load=sin(r)*.029
	if travel.swing>=0:step_load=sin(travel.u*PI)*(.049 if travel.swing else -.049)
	var weight=blend(d)
	var roll=.042*wobble
	var yaw=.082*sin(r*.67+i)
	var forward=.028*cos(.71*r)
	var dip=.019+.015*cos(r*2.)+.017*drive
	var across=step_load+.018*wobble
	var pitch=.029+tired*.050
	if i==0:
		# Two light knee compressions per weight transfer; shoulders follow.
		var spring=cos(2.*r)
		dip+=.011*space*spring*(1.-.5*tired)
		yaw+=.056*space*sin(r-.34)
		forward+=.022*space*sin(r+.47)
	else:
		# Upright balance over the hocks, with a deeper load before take-off.
		pitch-=.084*space
		yaw*=1.-.47*space
		roll*=1.-.38*space
		if travel.air.y>0.:
			var air=travel.air
			var loading=bell(air.x,-.039,.044)
			var landing=bell(air.x,air.y+.025,.044)
			dip+=space*(.036*loading+.041*landing)
			across*=.43
		elif travel.bound and travel.swing>=0:
			dip+=space*(.032*bell(travel.u,.15,.15)+.025*bell(travel.u,.87,.13))
	var locked=0.
	var t=b.clip_time
	for e in cue:
		var age=t-e[0]
		if age<-.54 or age>.52:continue
		var direction=1. if e[5]>0 else -1.
		var strike=bell(age,0.,.193)
		var draw=bell(age,-.268,.252)
		var out=bell(age,.289,.224)
		locked=maxf(locked,1.-smoothstep(.043,.171,absf(age)))
		if i==e[2]:
			var power=1. if e[4] in ["hook","cross","up"] else .64
			var trace=Ref.torso(i,e[4],age)
			var shift_key=trace[0]
			var turn_key=trace[1]
			var match_style=space*(.87 if i or e[4] in ["body","jab","cross"] else .40) if not custom else 0.
			# Retain a smaller part of the source wind-up for curved punches.
			var arc=1.-match_style
			yaw+=direction*(match_style*turn_key.y+arc*power*(.415*draw-.305*strike+.24*out))
			forward+=match_style*shift_key.x+arc*power*(.058*strike-.099*draw-.064*out)
			dip+=match_style*shift_key.y+arc*draw*(.105 if e[4] in ["up","body"] else .052)
			pitch+=match_style*turn_key.z+arc*(.154*draw+.075*strike)
			across+=direction*(match_style*shift_key.z+arc*(draw*.081-out*.105))
			roll+=direction*(match_style*turn_key.x+arc*(draw*.124-out*.158))
			if not i and e[5]>0:
				travel.lead_push=maxf(travel.lead_push,match_style*bell(age,-.23,.26))
		else:
			var avoid=bell(age,-.042,.257)
			var evade=.95 if e[1]=="miss" else .28
			roll+=direction*evade*avoid*.25
			across+=direction*evade*avoid*.12
			dip+=avoid*(.082 if e[1]=="miss" else .028)
			forward-=avoid*.064
			yaw+=direction*(.205*avoid-.108*out)
			pitch+=.086*out
	# Recovery is driven by the confirmed strike, including a short delay
	# between the shoulders buckling and the feet catching the load.
	var hit=recoil(i)
	dip+=hit*(.084 if to_ribs[i] else .036)
	pitch+=hit*(.211 if to_ribs[i] else -.139)
	forward-=hit*.088
	roll+=hit*side[i]*.090
	if i==accent:
		var bait=bell(t,.34,.196)-.57*bell(t,.59,.185)
		yaw+=.159*bait
		across-=.081*bait
		dip+=.044*absf(bait)
	if b.series.striking and i==b.series.attacker and b.series.variant==2:
		dip+=.087*bell(t,b.series.strikes[1][0]-.19,.28)
	mixamo.choose(d, b, self)
	var captured: float = mixamo.weights[i]
	if captured > 0.0:
		var frame: Array = mixamo.frames[i]
		var spine: Vector3 = frame[4]
		var shoulders: Vector3 = frame[5]
		var offset: Vector3 = frame[11]
		var turn = Vector3.BACK*f
		var twist = turn.signed_angle_to(shoulders.slide(UP).normalized(), UP)
		roll = lerpf(roll, clampf(spine.z*f,-.34,.34), captured)
		yaw = lerpf(yaw, clampf(twist,-.65,.65), captured)
		pitch = lerpf(pitch, clampf(spine.x*f,-.24,.42), captured)
		dip = lerpf(dip, clampf(.022-offset.y,-.014,.14), captured)
		forward = lerpf(forward, clampf(offset.x*f,-.084,.084), captured)
		across = lerpf(across, clampf(offset.z*f,-.109,.109), captured)
	# Return exactly to the paired contact pose before the leather is tested.
	weight*=1.-locked
	if b.series.striking and i==b.series.defender:weight*=1.-.86*b.series.grip
	var hip=d.rig.get_bone_pose_position(d.hip)
	var shift=Vector3(f*forward,-dip,f*across)*weight
	travel.hop=travel.flight()*weight*space
	shift.y+=travel.hop
	var base=d.pivot(hip,Basis(UP,yaw*.48*weight))
	base.origin+=shift
	var transform=d.pivot(hip,Basis.from_euler(Vector3(f*roll,yaw,-f*pitch)*weight))
	transform.origin+=shift
	d.move_bones([d.hip],base)
	if i and b.phase=="live" and not custom:
		balance_tail(d,base,travel.hop,space*weight,r)
	d.move_bones(d.torso_bones,transform)
	var skull=d.rig.get_bone_pose_position(d.skull)
	var neck=Vector3(-f*roll*.37,-yaw*.7,-f*.092)
	if captured > 0.0:
		var head_axis: Vector3 = mixamo.frames[i][6]
		neck.x = lerpf(neck.x, clampf(head_axis.z-f*roll, -.28, .28), captured)
		neck.z = lerpf(neck.z, clampf(-head_axis.x+f*pitch, -.32, .32), captured)
	var chin=d.pivot(skull-UP*.125,Basis.from_euler(neck*weight))
	d.move_bones(d.head_bones,transform*chin)
	for k in 2:
		d.move_bones(d.left_arm if k else d.right_arm,transform)
		d.hands[k].transform=transform*d.hands[k].transform
		var j=69+12*k if i else 3+6*k
		d.steps.align(j,base*d.rig.get_bone_pose_position(j),d.rig.get_bone_pose_position(j+2))

# The base follows the hips. The distal links lag and skim the canvas on
# landing. Rebuild each segment at its sampled length before rope confinement.
func balance_tail(d,base,hop,weight,r):
	var prev=d.rig.get_bone_pose_position(93)
	var pos=base*prev
	var delta=pos-prev
	d.rig.set_bone_pose_position(93,pos)
	for j in range(94,114):
		var bone=d.rig.get_bone_pose(j)
		var segment=bone.origin-prev
		prev=bone.origin
		var u=(j-93)/20.
		var target=prev+delta*(1.-smoothstep(0.,.84,u))
		target.y+=hop*.52*smoothstep(.22,.96,u)
		target.z+=.072*weight*u*u*sin(.71*r-2.9*u)
		var length=segment.length()
		if length<.00001:
			d.rig.set_bone_pose_position(j,pos)
			continue
		var aim=target-pos
		if aim.length_squared()<.000001:aim=segment
		var link=aim.normalized()*length
		var floor_y=.057+.052*(1.-u)
		if pos.y+link.y<floor_y:
			var rise=clampf(floor_y-pos.y,-length,length)
			var tangent=link.slide(UP).normalized()
			if tangent.is_zero_approx():tangent=Vector3.RIGHT
			link=tangent*sqrt(maxf(0.,length*length-rise*rise))+UP*rise
		var turn=Basis(Quaternion(segment.normalized(),link.normalized()))
		pos+=link
		d.rig.set_bone_pose(j,Transform3D(turn*bone.basis,pos))

var library=preload("res://src/animation/capture/recorded_arms.gd").new()

func hands(d):
	if d.falling or not fights():return
	library.apply(d,b,self)
	if b.series.striking and b.series.variant==2 and b.series.attacker==d.id:
		var shot=b.series.strikes[1]
		var foe=b.dynamics[1-d.id]
		var rib=foe.rig.get_bone_pose_position(foe.hip)+foe.actor.position-d.actor.position
		rib+=Vector3(-d.facing*(.36 if foe.id else .34),.265,d.facing*.08)
		var pole=library.around(d,0,"BodyJabRight",b.clip_time-shot[0])[0]
		b.motion_layer.place_hand(d,0,rib,pole,bell(b.clip_time,shot[0],.25))

func support(d,dt):
	if not d.falling and (b.phase=="live" or (d.id==0 and fights())):
		feet[d.id].plant(d,b,dt)
	else:
		feet[d.id].reset()
		d.steps.support(b,dt)
