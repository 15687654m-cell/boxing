extends RefCounted
## One lottery per round, independent of the number of frames and exchanges.
## Reuse the two recorded three-punch combinations and the live contact solver.
enum Stage { OFF, DRIVE, STRIKE }
const UP=Vector3.UP
const DEPTH=2.86
const OPENING=1.854
var b
var rng=RandomNumberGenerator.new()
var stage=Stage.OFF
var due=INF
var attacker=-1
var defender=-1
var rail
var normal=Vector3.ZERO
var finish=Vector3.ZERO
var start=Vector3.ZERO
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

func clear():
	due=INF
	stage=Stage.OFF
	grip=0.
	strikes.clear()
	last_hit=[]
	rail=null
	attacker=-1
	defender=-1
	outcome=false

func schedule():
	clear()
	if b.demo or b.rope_series_chance<=0.:return
	# A separate stream keeps ordinary combinations and damage rolls intact.
	rng.seed=b.rng.state ^ (b.round_id*149963)
	if b.rope_series_chance>=100. or rng.randf()*100.<b.rope_series_chance:
		due=b.round_seconds*rng.randf_range(.19,.62)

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
		var code="H_Flurry" if attacker==0 else "R_Flurry"
		for e in b.Motion.BOOK[code].events:
			if e[1] not in ["hit","guard"]:continue
			var shot=e.duplicate()
			if shot[1]=="guard":
				shot[1]="hit"
				shot[3]=4.6
			strikes.append(shot)
		b.switch_motion(code,.24,1.08)
		return true
	if b.round_seconds-b.remaining<due or b.remaining<6.9 or b.distance_between>2.3:return false
	# Keep their order. Use the nearer end of the current line of attack.
	var axis=b.pair.basis.x
	var side=b.walk.wall_normal(axis)
	var offset=b.pair.position.dot(side)
	var target=1 if offset>.22 else 0 if offset<-.22 else rng.randi_range(0,1)
	begin(target,side if target else -side)
	return true

func draw_knockout():
	return rng.randi_range(0,1)==1

func begin(target:int,wall:Vector3):
	due=INF
	stage=Stage.DRIVE
	attacker=1-target
	defender=target
	outcome=draw_knockout()
	normal=wall
	rail=b.ropes.cables[b.ropes.NORMALS.find(normal)]
	var axis=normal if target else -normal
	heading=atan2(-axis.z,axis.x)
	start_yaw=b.pair.rotation.y
	start=b.pair.position
	initial_gap=b.distance_between
	# Keep clear of the posts, turnbuckles and permanent corner chair.
	finish=normal*(DEPTH-OPENING*.5)+start.slide(normal).limit_length(1.34)
	var duration=clampf(.78+start.distance_to(finish)*.83,1.23,3.8)
	b.walk.open_until=0.
	b.walk.escape.fill(0.)
	b.walk.push.fill(Vector3.ZERO)
	b.walk.vel.fill(Vector3.ZERO)
	b.switch_motion("Guard",.23,b.Motion.BOOK.Guard.duration/duration)

func move_pair(gap:float):
	var w=b.walk
	if stage==Stage.DRIVE:
		var t=smoothstep(0.,b.Motion.BOOK.Guard.duration,b.clip_time)
		var axis=Vector3.RIGHT.rotated(UP,lerp_angle(start_yaw,heading,t))
		var center=start.lerp(finish,t)
		var span=lerpf(initial_gap,OPENING,t)
		for i in 2:w.pos[i]=w.limit(center+axis*(i-.5)*span)
		w.shape=lerpf(w.start_shape,OPENING,t)
	else:
		var t=b.clip_time
		var last=strikes.back()[0]
		grip=smoothstep(.04,.64,t)*(1.-smoothstep(last+.055,last+.61,t))
		w.shape=gap
		w.pos[defender]=finish+normal*(OPENING*.5)
		# The original cross stopped at a raised guard. Step through the
		# extra distance now that both defending gloves are on the rope.
		var step=0.
		for i in strikes.size():
			var reach=[.065,.25,.079][i]
			step+=reach*(1.-smoothstep(.043,.33,absf(t-strikes[i][0])))
		w.pos[attacker]=w.pos[defender]-normal*(gap-step)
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
	if d.id!=defender or grip<=.0001:return
	# Both padded fists rest over the loaded upper cable. The hand targets
	# follow its actual deflection, in the same frame used by the elbow IK.
	var inv=d.rig.global_transform.affine_inverse()
	var center=finish.slide(normal)
	for k in 2:
		var sign_z=d.facing*(1. if k==0 else -1.)
		var grip_at=center+b.pair.basis.z*sign_z*(.522 if d.id else .49)
		var x=grip_at.dot(rail.tangent)
		var bend=clampf(rail.profile(3,x)+rail.profile(7,x),-.045,.255)
		var goal=grip_at+normal*(b.ropes.EDGE-.047+bend)+UP*(b.ropes.LEVELS[3]+.087-bend*.135)
		var pole=Vector3(d.facing*.28,-1.,sign_z*.44)
		b.motion_layer.place_hand(d,k,inv*goal,pole,grip)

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
