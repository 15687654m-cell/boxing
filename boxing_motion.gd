extends RefCounted
## Procedural guard, punch preparation and recovery in the fighter's frame.
## The two actors have independent cadence, guard height and lead-hand reach.
const Stepper=preload("res://boxing_steps.gd")
const UP=Vector3.UP
var b
var feet=[Stepper.new(),Stepper.new()]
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
		if travel.bound and travel.swing>=0:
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
			if i==0:
				# Step into the lead, then roll back over the opposite hip.
				forward+=space*(.041*bell(age,-.122,.145)-.026*out)
				yaw-=direction*space*.11*bell(age,-.114,.127)
				across-=direction*space*.027*out
			else:
				var stretch=bell(age,-.12,.154)+.75*bell(age,.165,.19)
				dip+=space*(.034*draw-.039*stretch)
				forward+=space*.049*stretch
				pitch+=space*(.068*stretch-.083*out)
			yaw+=direction*power*(.415*draw-.305*strike+.24*out)
			forward+=power*(.058*strike-.099*draw-.064*out)
			dip+=draw*(.105 if e[4] in ["up","body"] else .052)
			pitch+=.154*draw+.075*strike
			across+=direction*(draw*.081-out*.105)
			roll+=direction*(draw*.124-out*.158)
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
	d.move_bones(d.torso_bones,transform)
	var skull=d.rig.get_bone_pose_position(d.skull)
	var chin=d.pivot(skull-UP*.125,Basis.from_euler(Vector3(-f*roll*.37,-yaw*.7,-f*.092)*weight))
	d.move_bones(d.head_bones,transform*chin)
	for k in 2:
		d.move_bones(d.left_arm if k else d.right_arm,transform)
		d.hands[k].transform=transform*d.hands[k].transform
		var j=69+12*k if i else 3+6*k
		d.steps.align(j,base*d.rig.get_bone_pose_position(j),d.rig.get_bone_pose_position(j+2))

var library=preload("res://recorded_arms.gd").new()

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
	if b.phase=="live" and not d.falling:
		feet[d.id].plant(d,b,dt)
	else:
		feet[d.id].reset()
		d.steps.support(b,dt)
