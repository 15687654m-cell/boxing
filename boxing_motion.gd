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

func begin(code):
	cue.clear()
	accent=-1
	if b.phase!="live":return
	serial+=1
	var info=b.Motion.BOOK[code]
	for e in info.events:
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

func body(d):
	if d.falling or not fights():return
	var i=d.id
	var f=d.facing
	var r=rhythm[i]
	var drive=clampf(intensity[i],0.,1.)
	var tired=1.-b.stamina[i]*.01
	var wobble=sin(r*.53+.53*i)
	var travel=feet[i]
	var load=sin(r)*.023
	if travel.swing>=0:load=sin(travel.u*PI)*(.041 if travel.swing else -.041)
	var weight=blend(d)
	var roll=.034*wobble
	var yaw=.066*sin(r*.67+i)
	var forward=.023*cos(.71*r)
	var dip=.017+.012*cos(r*2.)+.013*drive
	var across=load+.014*wobble
	var pitch=.024+tired*.042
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
			yaw+=direction*power*(.365*draw-.27*strike+.21*out)
			forward+=power*(.048*strike-.088*draw-.053*out)
			dip+=draw*(.088 if e[4] in ["up","body"] else .043)
			pitch+=.134*draw+.062*strike
			across+=direction*(draw*.068-out*.089)
			roll+=direction*(draw*.107-out*.138)
		else:
			var avoid=bell(age,-.042,.257)
			var evade=.95 if e[1]=="miss" else .28
			roll+=direction*evade*avoid*.23
			across+=direction*evade*avoid*.105
			dip+=avoid*(.07 if e[1]=="miss" else .023)
			forward-=avoid*.055
			yaw+=direction*(.18*avoid-.094*out)
			pitch+=.075*out
	# Recovery is driven by the confirmed strike, including a short delay
	# between the shoulders buckling and the feet catching the load.
	var hit=recoil(i)
	dip+=hit*(.072 if to_ribs[i] else .031)
	pitch+=hit*(.189 if to_ribs[i] else -.124)
	forward-=hit*.073
	roll+=hit*side[i]*.077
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

func hands(d):
	if d.falling or not fights():return
	var i=d.id
	var f=d.facing
	var t=b.clip_time
	var head=d.rig.get_bone_pose_position(d.skull)
	var tired=1.-b.stamina[i]*.01
	var phase=rhythm[i]
	var weight=blend(d)
	var tempo=sin(phase*.83+i)
	for k in 2:
		var z=f*(1. if k==0 else -1.)
		var lead=k==1
		var reach=.245 if lead else .153
		if i:reach+=.051
		var level=-.055 if lead else .012
		var spread=.143 if lead else .166
		if pattern[i]==1 and lead:
			reach+=.059
			level-=.068
		if pattern[i]==2:
			spread+=.021
			level+=.034
		var probe=pow(maxf(0.,tempo),4.) if lead else 0.
		var goal=head+Vector3(f*(reach+.041*probe),level-.103*tired+.019*sin(phase+k),z*(spread+.018*cos(phase+k)))
		if i==accent and lead:
			goal+=Vector3(f*.166,.052,z*.014)*bell(t,.34,.133)
		goal.y+=recoil(i)*(-.167 if to_ribs[i] else .045)
		var pole=Vector3(-f*.25,-1.,z*.48)
		var mix=.93*weight
		for e in cue:
			var age=t-e[0]
			if age<-.52 or age>.46:continue
			var active=k==int(e[5]>0)
			var attack=i==e[2]
			var wind=bell(age,-.245,.205)
			var aim=bell(age,-.085,.10)
			var follow=bell(age,.158,.158)
			var keep=1.-smoothstep(.048,.175 if age<0 else .271,absf(age))
			if attack and active:
				match e[4]:
					"jab":
						goal+=Vector3(f*(.126*bell(age,-.364,.124)-.064*wind),.031*wind,z*.011)
					"hook":
						goal+=Vector3(f*.056,-.062,z*.227)*wind
						goal.z+=z*.115*(aim+follow)
						pole+=Vector3(-f*.47,.88,z*.39)*wind
					"up":
						goal+=Vector3(-.069*f,-.333,z*.051)*wind
						goal.y+=.084*follow
					"body":
						goal+=Vector3(f*.074,-.25,z*.072)*(wind+.33*follow)
					_:
						goal+=Vector3(-f*.144,.029,z*.094)*wind
				goal+=Vector3(.059*f,-.022,z*.041)*follow
			elif attack:
				goal=goal.lerp(head+Vector3(f*.133,.01,z*.153),bell(age,0.,.36))
			elif e[1]=="guard":
				goal.y+=wind*.083
				goal.z-=z*.032*wind
			else:
				goal.y+=wind*.036-follow*.086
				goal.x-=f*.061*follow
			mix*=1.-keep
		if b.series.striking and i==b.series.defender:mix*=1.-b.series.grip
		b.motion_layer.place_hand(d,k,goal,pole,mix)
		if b.series.striking and b.series.variant==2 and b.series.attacker==i and k==0:
			# Cut under the elbows, then bring the glove back by the ribs.
			var body_shot=b.series.strikes[1]
			var low=bell(t,body_shot[0],.25)
			var foe=b.dynamics[1-i]
			var rib=foe.rig.get_bone_pose_position(foe.hip)+foe.actor.position-d.actor.position
			rib+=Vector3(-f*(.36 if foe.id else .34),.265,z*.08)
			b.motion_layer.place_hand(d,k,rib,Vector3(-f,-.89,z*.78),low)

func support(d,dt):
	if b.phase=="live" and not d.falling:
		feet[d.id].plant(d,b,dt)
	else:
		feet[d.id].reset()
		d.steps.support(b,dt)
