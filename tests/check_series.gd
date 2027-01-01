extends SceneTree
## The corner, the two-hit lottery and both possible finishes on each side.
const DT=1./60.
var b
var failures=0
var chair
var fixed

func _initialize():run.call_deferred()

func verify(ok:bool,what:String):
	if ok:return
	if failures<10:printerr("FAIL ",what)
	failures+=1

func step():
	b.advance_frame(DT)
	verify(chair.visible and chair.global_transform.is_equal_approx(fixed),"seat moved")
	verify(b.phase=="break" or b.motion_layer.poses.seating==0.,"sitting outside break")

func corner(angle:float):
	b.reset_match()
	b.start_round()
	b.state("live")
	b.pair.rotation.y=angle
	b.pair.position=Vector3(1.05,0.,-.84)
	b.switch_motion("Guard",0.)
	for frame in 6:step()
	b.decide()
	var d=b.dynamics[0]
	var seated=0
	for frame in 660:
		step()
		if b.phase!="break":break
		for j in [5,11]:
			var foot=chair.to_local(d.rig.global_transform*d.rig.get_bone_pose_position(j))
			if absf(foot.z)<.30:verify(foot.x>.30,"foot crossed chair "+str(foot))
			if b.motion_layer.outside>.99:
				var thigh=chair.to_local(d.rig.global_transform*d.rig.get_bone_pose_position(j-2))
				var knee=chair.to_local(d.rig.global_transform*d.rig.get_bone_pose_position(j-1))
				verify(knee.x>=(thigh.x+foot.x)*.5-.01,"backwards knee at chair")
		if b.phase_time<b.motion_layer.entry+1.2:continue
		if seated<30:
			var hip=chair.to_local(d.rig.global_transform*d.rig.get_bone_pose_position(d.hip))
			verify(absf(hip.x)<.14 and absf(hip.z)<.13 and absf(hip.y-.565)<.039,"seat contact")
			seated+=1
			if seated==30:b.motion_layer.skip_break()
	verify(seated==30 and b.round_id==2 and b.phase=="intro","return after seated pause")

func lottery():
	var enabled=0
	var knockouts=0
	var count=10000
	var s=b.series
	b.reset_match()
	b.rng.seed=739
	verify(b.rope_series_chance==3.,"default chance")
	for k in count:
		b.rng.randi()
		s.new_round()
		if s.won_draw():enabled+=1
		if s.draw_knockout():knockouts+=1
		s.clear()
	print("Selected ",enabled," / ",count,". KO rolls ",knockouts," / ",count)
	verify(enabled>225 and enabled<375 and knockouts>4800 and knockouts<5200,"qualifying hit and KO draws")
	b.rope_series_chance=100.
	b.start_round()
	b.state("live")
	b.switch_motion("Guard",0.)
	for k in 6:step()
	verify(not s.consider([0,"hit",0,6.,"hook",1]) and s.rolls==0,"no series at centre")
	verify(not s.exchange(),"no scheduled drive across the ring")
	b.reset_match()

func play(id:int,ko:bool,wall:Vector3,variant:int):
	b.reset_match()
	b.start_round()
	b.state("live")
	b.pair.rotation.y=atan2(-wall.z,wall.x)+(0. if id else PI)
	b.pair.position=wall*1.89+wall.cross(Vector3.UP)*.38
	b.switch_motion("Guard",0.)
	for k in 6:step()
	var s=b.series
	var e=[0.0,"hit",1-id,6.,"hook",1]
	b.rope_series_chance=0.
	verify(not s.consider(e),"disabled")
	b.rope_series_chance=100.
	verify(not s.consider([0,"guard",1-id,.33,"hook",1]),"no series on block")
	verify(not s.consider([0,"miss",1-id,0.,"hook",1]),"no series on miss")
	verify(not s.consider([0,"hit",id,6.,"hook",1]),"attacker against wall")
	b.demo=true
	verify(not s.consider(e),"no series in demo")
	b.demo=false
	var left=b.remaining
	b.remaining=3.
	verify(not s.consider(e),"no series at the bell")
	b.remaining=left
	# Force a failed draw. A third or fourth hit in this streak must not reroll.
	b.rope_series_chance=.00001
	s.rng.seed=104
	for k in 4:verify(not s.consider(e),"unexpected series during failed draw")
	verify(s.rolls==1 and s.checked,"one lottery per uninterrupted streak")
	s.interrupt()
	s.rolls=0
	b.rope_series_chance=100.
	verify(not s.consider(e) and s.rolls==0 and not s.active,"no single-hit trigger")
	s.consider([0,"guard",1-id,.33,"hook",1])
	verify(not s.consider(e) and s.rolls==0,"block breaks streak")
	s.consider([0,"miss",1-id,0.,"hook",1])
	verify(not s.consider(e) and s.rolls==0,"miss breaks streak")
	s.consider([0,"hit",id,6.,"hook",1])
	verify(not s.consider(e) and s.rolls==0,"counter breaks streak")
	s.expires=b.age-.01
	s.watch()
	verify(not s.consider(e) and s.rolls==0,"stale hit discarded")
	var old=b.pair.position
	b.pair.position=Vector3.ZERO
	s.watch()
	b.pair.position=old
	verify(not s.consider(e) and s.rolls==0,"leaving rope breaks streak")
	step()
	verify(s.consider(e) and s.rolls==1,"second consecutive clean hit")
	verify(s.defender==id and s.attacker==1-id and s.normal==wall,"keep roles and side")
	s.variant=variant
	var prev=b.contacts.serial
	var held=0
	var attempts=0
	var landed=0
	var peak=0.
	var furthest=0.
	b.health[id]=97. if ko else 1.
	s.outcome=ko
	var cable=s.rail
	var clock=b.remaining
	for k in 480:
		step()
		if b.contacts.serial>prev:
			attempts+=1
			prev=b.contacts.serial
			if b.contacts.last.result=="hit":landed+=1
			if attempts<3:verify(b.phase=="live" and b.health[id]>0.,"premature knockdown")
		if s.grip>.999:
			held+=1
			var planted=b.contacts.arms[2*id+s.support]
			var free=b.contacts.arms[2*id+1-s.support]
			var p=b.pair.global_transform*planted.elbow
			var u=planted.elbow-planted.shoulder
			var v=planted.hand-planted.elbow
			var limbs=b.dynamics[id].arms
			verify(rad_to_deg(u.angle_to(v))<155.,"support elbow overfolded")
			verify(absf(u.length()-limbs.length_a)<.003 and absf(v.length()-limbs.length_b)<.003,"support arm stretched")
			var fist=b.pair.global_transform*planted.hand
			verify(fist.dot(wall)<p.dot(wall)-.045,"supporting fist in front of elbow "+str([id,p,fist]))
			var x=p.dot(cable.tangent)
			var bend=cable.profile(2,x)+cable.profile(6,x)
			peak=maxf(peak,bend)
			var gap=Vector2(p.dot(wall)-b.ropes.EDGE-bend,p.y-1.05+.135*bend).length()
			furthest=maxf(furthest,gap)
			var skull=b.dynamics[id].rig.global_transform*b.dynamics[id].rig.get_bone_pose_position(b.dynamics[id].skull)
			var guard=b.pair.global_transform*free.glove.b
			verify(p.y<1.265 and guard.dot(wall)<p.dot(wall)-.12,"support below shoulder and other glove in front "+str([id,p,guard]))
			verify(guard.distance_to(skull)<.42,"free glove guards face "+str([id,guard.distance_to(skull)]))
			if held==15:
				b.toggle_play()
				var t=b.remaining
				b.advance_frame(.5)
				verify(t==b.remaining and s.grip>.999,"pause during series")
				b.toggle_play()
		if not s.active:break
	verify(held>62 and peak>.055 and peak<.17 and furthest<.148,"elbow on loaded third rope "+str([id,s.variant,held,peak,furthest]))
	verify(attempts==3 and landed>=2 and b.hits[1-id]==landed,"confirmed punches only")
	verify(b.remaining<clock-2. and s.used and not s.consider(e),"clock or second series")
	if ko:
		for k in 150:step()
		verify(b.phase=="end" and b.winner==1-id and b.knockout and b.health[id]==0.,"KO result")
		verify(b.dynamics[id].landings==1 and b.motion_layer.rests==0,"single fall and no break after KO")
	else:
		verify(b.phase=="live" and b.health[id]==1. and not b.knockout,"survival at low HP")
		verify(b.walk.rope_rebounds[id]>0,"rope release")
		for k in 48:step()
		verify(b.walk.pos[id].dot(wall)<2.78 and not s.active,"step away after release")
	print("Variant ",variant," defender ",id," side ",wall," knockout ",ko," hits ",landed," held ",held," frames, max cable distance ",furthest)

func run():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=111
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	chair=b.motion_layer.poses.chair
	fixed=chair.global_transform
	verify(chair.visible and fixed.origin.x<-2.35 and fixed.origin.z>2.35,"permanent seat")
	verify(b.walk.limit(fixed.origin).distance_to(fixed.origin)>.8,"corner reserved")
	for angle in [PI*.25,-PI*.75,PI*.75]:corner(angle)
	lottery()
	for i in 2:
		for j in 6:play(i,j%2==1,b.ropes.NORMALS[j%4],j/2)
	b.queue_free()
	await process_frame
	print("SERIES — ",failures," errors")
	quit(1 if failures else 0)
