extends RefCounted
## Only consecutive clean hits against the same rope can start a series.
## There is no timer, designated victim or automatic drive from centre ring.
enum Stage { OFF, DRIVE, STRIKE }
const UP=Vector3.UP
const DEPTH=2.86
const OPENING=1.854
var b
var rng=RandomNumberGenerator.new()
var stage=Stage.OFF
var used=false
var variant=0
var rolls=0
const STREAK_LIMIT=2.65
var first_hitter=-1
var side_at_hit=Vector3.ZERO
var expires=0.
var checked=false
var grip_arm=[0.,0.]
var attacker=-1
var defender=-1
var rail
var normal=Vector3.ZERO
var finish=Vector3.ZERO
var back=Vector3.ZERO
var heading=0.
var start_yaw=0.
var initial_gap=0.
var strikes=[]
var last_hit=[]
var grip=0.
var outcome=false
var active:bool:
	get:return stage!=Stage.OFF
var striking:bool:
	get:return stage==Stage.STRIKE

func _init(bout):
	b=bout

func interrupt():
	first_hitter=-1
	side_at_hit=Vector3.ZERO
	expires=0.
	checked=false

func clear():
	interrupt()
	grip_arm.fill(0.)
	stage=Stage.OFF
	grip=0.
	strikes.clear()
	last_hit=[]
	rail=null
	attacker=-1
	defender=-1
	outcome=false

func new_round():
	clear()
	used=false
	rolls=0
	rng.seed=b.rng.state ^ (b.round_id*149963)

func won_draw():
	return b.rope_series_chance>=100. or rng.randf()*100.<b.rope_series_chance

func choose_variant():
	# A double jab or, more rarely, a change of level before the last hook.
	var x=rng.randf()
	return 2 if x<.11 else 1 if x<.41 else 0

func wall_for(victim):
	if not b.walk.moving:return Vector3.ZERO
	var d=b.dynamics[victim]
	var hip=(d.rig.global_transform*d.rig.get_bone_pose_position(d.hip)).slide(UP)
	var wall=b.walk.wall_normal(hip)
	var gap=b.ropes.EDGE-hip.dot(wall)
	var axis=b.pair.basis.x*(1 if victim else -1)
	if gap>.48 or gap<.025 or axis.dot(wall)<.69:return Vector3.ZERO
	if hip.slide(wall).length()>1.74 or b.walk.pos[victim].dot(wall)<2.54:return Vector3.ZERO
	return wall

func watch():
	if first_hitter<0:return
	if b.phase!="live" or b.age>expires or wall_for(1-first_hitter)!=side_at_hit:
		interrupt()

func consider(event):
	if event[1]!="hit":
		interrupt()
		return false
	if b.phase!="live" or b.demo or active or used or b.paused:return false
	if b.rope_series_chance<=0. or b.remaining<4.2:return false
	var who=int(event[2])
	var wall=wall_for(1-who)
	if wall==Vector3.ZERO or b.distance_between>1.92:
		interrupt()
		return false
	if who!=first_hitter or b.age>expires or wall!=side_at_hit:
		first_hitter=who
		side_at_hit=wall
		expires=b.age+STREAK_LIMIT
		checked=false
		return false
	# One draw at the second scoring punch. A longer uninterrupted flurry
	# cannot buy extra chances, even at high frame rates.
	if checked:return false
	checked=true
	rolls+=1
	if not won_draw():return false
	begin(1-who,wall)
	return true

# Follow a clean shot with an ordinary punch when there is time and stamina.
# Walking and blocking stay live. The second punch still has to connect.
func try_follow_up():
	if first_hitter<0 or checked or b.age+1.15>expires:return false
	if b.stamina[first_hitter]<18. or b.distance_between>2.12:return false
	if rng.randf()>.68:return false
	var i=first_hitter
	var choice="Body" if b.current.ends_with("Cross") else "Cross"
	b.next_attacker=1-i
	b.opponent_can_reply=false
	b.switch_motion(("H_" if i==0 else "R_")+choice,.237,1.08)
	return true

func exchange():
	if striking:
		# The defender stayed upright. Let the ropes spring back and step
		# away on the tangent before normal exchanges resume.
		var i=defender
		b.walk.rebound(i,normal,.76)
		clear()
		b.next_attacker=i
		b.opponent_can_reply=true
		b.switch_motion("Guard",.19,b.Motion.BOOK.Guard.duration/1.17)
		return true
	if stage==Stage.DRIVE:
		stage=Stage.STRIKE
		var code=("H_" if attacker==0 else "R_")+("Pivot" if variant==1 else "Flurry")
		for e in b.Motion.BOOK[code].events:
			if e[1] not in ["hit","guard"]:continue
			var shot=e.duplicate()
			if shot[1]=="guard":
				shot[1]="hit"
				shot[3]=4.6
				if variant==2:shot[4]="body"
			strikes.append(shot)
		b.switch_motion(code,.24,[1.09,1.04,.98][variant])
		b.dynamics[attacker].steps.events=strikes.duplicate(true)
		return true
	return try_follow_up()

func draw_knockout():
	return rng.randi_range(0,1)==1

func begin(target:int,wall:Vector3):
	interrupt()
	used=true
	variant=choose_variant()
	stage=Stage.DRIVE
	attacker=1-target
	defender=target
	outcome=draw_knockout()
	normal=wall
	rail=b.ropes.cables[b.ropes.NORMALS.find(normal)]
	var axis=normal if target else -normal
	heading=atan2(-axis.z,axis.x)
	start_yaw=b.pair.rotation.y
	back=b.walk.pos[target]
	initial_gap=b.distance_between
	finish=normal*(DEPTH-OPENING*.5)+back.slide(normal).limit_length(1.67)
	var duration=clampf(.46+.44*absf(angle_difference(start_yaw,heading)),.46,.86)
	b.walk.open_until=0.
	b.walk.escape.fill(0.)
	b.walk.push.fill(Vector3.ZERO)
	b.walk.vel.fill(Vector3.ZERO)
	# Keep the solved impact pose. Pivot the attacker around the defender.
	for d in b.dynamics:d.bake_stance()
	b.walk.shape=initial_gap
	var rate=b.Motion.BOOK.Guard.duration/duration
	b.switch_motion("Guard",.34*rate,rate)
	for d in b.dynamics:d.restore_pose()

func move_pair(gap:float):
	var w=b.walk
	if stage==Stage.DRIVE:
		var t=smoothstep(0.,b.Motion.BOOK.Guard.duration,b.clip_time)
		var axis=Vector3.RIGHT.rotated(UP,lerp_angle(start_yaw,heading,t))
		var span=lerpf(initial_gap,OPENING,t)
		w.pos[defender]=back.lerp(finish+normal*(OPENING*.5),t)
		w.pos[attacker]=w.limit(w.pos[defender]+axis*span*(1. if attacker else -1.))
		w.shape=lerpf(w.start_shape,OPENING,t)
	else:
		var t=b.clip_time
		var last=strikes.back()[0]
		var release=minf(last+.60,b.Motion.BOOK[b.current].duration-.024)
		for k in 2:
			var late=k==int(variant==1)
			var delay=.095 if late else 0.
			grip_arm[k]=smoothstep(.01+delay,.48+delay,t)*(1.-smoothstep(last+.056+delay,release,t))
		grip=minf(grip_arm[0],grip_arm[1])
		w.shape=gap
		w.pos[defender]=finish+normal*(OPENING*.5)
		# The original cross stopped at a raised guard. Step through the
		# extra distance now that both defending gloves are on the rope.
		var step=0.
		for i in strikes.size():
			var reach=[.065,.25,.079][i] if variant!=1 else [.072,.19,.085][i]
			step+=reach*(1.-smoothstep(.043,.33,absf(t-strikes[i][0])))
		var roll=sin(PI*smoothstep(.12,last+.55,t))
		var angle=[.035,-.083,.078][variant]*roll
		w.pos[attacker]=w.pos[defender]-normal.rotated(UP,angle)*(gap-step)
	w.frame()

func in_combo(e):
	return striking and e[2]==attacker

func punch(event):
	for shot in strikes:
		if shot[0]==event[0]:return shot
	return event

func after_punch(event):
	# A miss or block never adds a hit. If the last swing misses, the
	# defender can still buckle from an earlier confirmed impact.
	if not in_combo(event) or event[0]!=strikes.back()[0]:return
	if outcome and not last_hit.is_empty():
		b.health[defender]=0.
		b.begin_fall(defender,last_hit)

func brace(d):
	if d.id!=defender or maxf(grip_arm[0],grip_arm[1])<=.0001:return
	# Both padded fists rest over the loaded upper cable. The hand targets
	# follow its actual deflection, in the same frame used by the elbow IK.
	var inv=d.rig.global_transform.affine_inverse()
	var center=finish.slide(normal)
	for k in 2:
		var sign_z=d.facing*(1. if k==0 else -1.)
		var width=(.508 if d.id else .468)+(.028 if k==variant else -.016)
		var grip_at=center+rail.tangent*signf(b.pair.basis.z.dot(rail.tangent))*sign_z*width
		var x=grip_at.dot(rail.tangent)
		var bend=clampf(rail.profile(3,x)+rail.profile(7,x),-.045,.255)
		var goal=grip_at+normal*(b.ropes.EDGE-.047+bend)+UP*(b.ropes.LEVELS[3]+.087-bend*.135)
		var pole=Vector3(d.facing*.28,-1.,sign_z*.44)
		b.motion_layer.place_hand(d,k,inv*goal,pole,grip_arm[k])

func load_rope(side):
	if side!=rail or grip<=0.:return
	var k=4*defender+3
	var pulse=0.
	for e in strikes:
		var t=b.clip_time-e[0]
		pulse=maxf(pulse,smoothstep(-.02,.067,t)*(1.-smoothstep(.067,.30,t)))
	# A pinned glove follows the cable. Feeding its displaced position
	# back as penetration would make the cable stretch to its hard stop.
	side.at[k]=lerpf(side.at[k],finish.dot(side.tangent),grip)
	side.load_at[k]=lerpf(side.load_at[k],.048+.073*pulse,grip)
