extends RefCounted
## Only consecutive clean hits against the same rope can start a series.
## There is no timer, designated victim or automatic drive from centre ring.
enum Stage { OFF, DRIVE, STRIKE }
const UP=Vector3.UP
const DEPTH=2.945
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
const SUPPORT_LEVEL=2
var support:int:
	get:return 1 if variant==1 or (variant==2 and defender==1) else 0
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
var rope_offset=0.
var rest_axis=Vector3.DOWN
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
	if b.combat.active and b.combat.captured:return false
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
	rope_offset=0.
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
			var late=k==support
			var delay=.095 if late else 0.
			grip_arm[k]=smoothstep(.01+delay,.48+delay,t)*(1.-smoothstep(last+.056+delay,release,t))
		grip=minf(grip_arm[0],grip_arm[1])
		w.shape=gap
		w.pos[defender]=finish+normal*(OPENING*.5+rope_offset*grip_arm[support])
		# The original cross stopped at a raised guard. Step through the
		# extra distance under the free arm when changing levels.
		var step=0.
		for i in strikes.size():
			var reach=[[.078,.25,.096],[.100,.19,.108],[.118,.25,.104]][variant][i]
			step+=reach*(1.-smoothstep(.043,.33,absf(t-strikes[i][0])))
		var roll=sin(PI*smoothstep(.12,last+.55,t))
		var angle=[.035,-.083,-.045][variant]*roll
		w.pos[attacker]=w.pos[defender]-normal.rotated(UP,angle)*(gap-step+.032*grip)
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

# One rear forearm bears the load, the opposite glove protects the jaw.
# Sinking at the knees keeps the support elbow low, even as the head recoils.
func lean(d):
	if d.id!=defender or grip<=0.:return
	var f=d.facing
	var side=f*(1. if support==0 else -1.)
	var hip=d.rig.get_bone_pose_position(d.hip)
	var grip_load=grip*(.80+.20*sin(b.clip_time*5.7))
	var shift=Vector3(-f*.015,-.052,side*.018)*grip_load
	var torso_transform=d.pivot(hip,Basis.from_euler(Vector3(side*.072,side*.116,-f*.091)*grip_load))
	torso_transform.origin+=shift
	d.rig.set_bone_pose_position(d.hip,hip+shift)
	d.move_bones(d.torso_bones,torso_transform)
	d.move_bones(d.head_bones,torso_transform)
	for k in 2:
		d.move_bones(d.left_arm if k else d.right_arm,torso_transform)
		d.hands[k].transform=torso_transform*d.hands[k].transform
		var j=69+12*k if d.id else 3+6*k
		d.steps.align(j,d.rig.get_bone_pose_position(j)+shift,d.rig.get_bone_pose_position(j+2))

func seat_position():
	var side=b.pair.basis.z*(1. if not defender else -1.)*(1. if not support else -1.)
	return finish.slide(normal)+side*(.27 if defender else .244)

func brace(d):
	if d.id!=defender or maxf(grip_arm[0],grip_arm[1])<=.0001:return
	var inv=d.rig.global_transform.affine_inverse()
	var f=d.facing
	var outward=f*(1. if not support else -1.)
	var at=seat_position()
	var x=at.dot(rail.tangent)
	var bend=clampf(rail.profile(SUPPORT_LEVEL,x)+rail.profile(4+SUPPORT_LEVEL,x),-.045,.255)
	# The back of the elbow rests on the cable. Putting the glove
	# there would require bending the elbow behind the fighter.
	var target=at+normal*(b.ropes.EDGE-.05+bend)+UP*(b.ropes.LEVELS[SUPPORT_LEVEL]+.031-bend*.135)
	var j=b.motion_layer.shoulder(d,support)
	var s=d.rig.get_bone_pose_position(j)
	var low=j+(1 if d.id else 2)
	var hold=grip_arm[support]
	# Adjust the pair's footing together, without extending one arm to
	# compensate for the difference between the two shoulder widths.
	var offset=(target-d.rig.global_transform*s).dot(normal)
	rope_offset=clampf(rope_offset+clampf((offset-.162)*.32,-.011,.011),-.052,.245)
	var delta=inv*target-s
	delta.z=outward*maxf(.114,absf(delta.z))
	rest_axis=delta.normalized()
	var elbow=s+rest_axis*d.arms.length_a
	var fore=b.boxing.library.sample_arm(d,1,"Bounce",(90.+pingpong(b.age*30.,50.))/30.)[1]
	if not support:fore.z=-fore.z
	var glove=elbow+fore*d.arms.length_b
	d.rig.set_bone_pose_position(low,d.rig.get_bone_pose_position(low).lerp(elbow,hold))
	d.hands[support].position=d.hands[support].position.lerp(glove,hold)
	var front=1-support
	var face=d.rig.get_bone_pose_position(d.skull)
	var reach=.124 if d.id and variant==2 else (.16 if d.id else .126)
	var near=face+Vector3(f*reach,-.105-.088*(1.-b.health[d.id]*.01)+.023*sin(7.*b.clip_time),-outward*.205)
	b.motion_layer.place_hand(d,front,near,b.boxing.library.guard(d,front,b.age)[0],grip_arm[front])

func load_rope(side):
	if side!=rail or grip<=0.:return
	var k=4*defender+SUPPORT_LEVEL
	var pulse=0.
	for e in strikes:
		var t=b.clip_time-e[0]
		pulse=maxf(pulse,smoothstep(-.02,.067,t)*(1.-smoothstep(.067,.30,t)))
	# Load the cable under the supporting elbow without positive feedback.
	side.at[k]=lerpf(side.at[k],seat_position().dot(side.tangent),grip)
	side.load_at[k]=lerpf(side.load_at[k],.048+.073*pulse,grip)
