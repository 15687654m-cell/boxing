extends SceneTree
## Deterministic playback at different display rates and KO transitions at the ropes.
const TICK=1./60.
var b
var failures=0

func _initialize():
	run.call_deferred()

func check(ok:bool,what:String):
	if ok:return
	failures+=1
	push_error(what)

func playback(hz:int):
	b.rng.seed=111
	b.toggle_demo()
	var serial=0
	var events=[]
	for frame in roundi(8.5*hz):
		b.advance_frame(1./hz)
		if b.contacts.serial>serial:
			check(b.contacts.serial==serial+1,"Skipped contact at %d Hz"%hz)
			var c=b.contacts.last
			events.append([snappedf(c.time,.000001),c.result,c.region])
			serial=b.contacts.serial
	check(events.size()>=4 and is_equal_approx(b.age,8.5),"Incomplete replay at %d Hz"%hz)
	var record=[events,b.hits.duplicate(),b.health.duplicate()]
	print("Playback ",hz," Hz ",record)
	b.reset_match()
	return record

func knockout(id:int,side:int):
	b.rng.seed=111
	b.reset_match()
	b.start_round()
	b.state("live")
	b.pair.rotation.y=[0.,.785,-1.57][side]
	b.pair.position=b.pair.basis.x*(1 if id else -1)*[1.90,2.4,1.94][side]+b.pair.basis.z*.98
	b.switch_motion("Guard",0.)
	for k in 4:b.advance_frame(TICK)
	var d=b.dynamics[id]
	var hands=[d.hands[0].global_position,d.hands[1].global_position]
	var tag="KO %d/%d "%[id,side]
	b.health[id]=.5
	b.register_contact([0,"hit",1-id,7.,"hook",1])
	check(b.phase=="down" and b.knockout,tag+"missing fall")
	for k in 2:
		check(hands[k].distance_to(d.hands[k].global_position)<.001,tag+"glove moved at impact")
	b.toggle_play()
	var age=b.age
	b.advance_frame(.5)
	check(b.age==age and d.age==0.,tag+"pause advanced the fall")
	b.toggle_play()
	var peak=0.
	var slide=0.
	var tip_step=0.
	var reach=0.
	var tip=Vector3.ZERO
	if id:tip=d.rig.global_transform*d.rig.get_bone_pose_position(113)
	for frame in 150:
		var done=b.phase=="end"
		b.advance_frame(TICK)
		for k in 2:
			var p=d.hands[k].global_position
			var motion=hands[k].distance_to(p)
			peak=maxf(peak,motion)
			if done:slide=maxf(slide,motion)
			hands[k]=p
		if id:
			for j in range(93,114):
				var point=d.rig.global_transform*d.rig.get_bone_pose_position(j)
				reach=maxf(reach,maxf(absf(point.x),absf(point.z)))
				if j==113:
					tip_step=maxf(tip_step,tip.distance_to(point))
					tip=point
	check(b.phase=="end" and b.winner==1-id and d.landings==1,tag+"incorrect result")
	check(peak<.22 and slide<.001,tag+"glove jumped or drifted after landing")
	check(reach<b.ropes.EDGE and tip_step<.20,tag+"tail crossed the ropes or snapped")
	print(tag,"glove step ",peak," drift ",slide," tail extent ",reach," tip step ",tip_step)

func run():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=111
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	var baseline=playback(60)
	for rate in [30,120,144]:
		check(playback(rate)==baseline,"Display rate affected combat at %d Hz"%rate)
	for id in 2:
		for side in 3:knockout(id,side)
	b.reset_match()
	check(b.camera.kick==0. and b.ropes.tail_dirs.is_empty(),"Stale recoil after reset")
	for d in b.dynamics:
		check(d.age==0. and d.landings==0 and not d.falling,"Stale fall after reset")
	b.queue_free()
	await process_frame
	print("STABILITY — ",failures," errors")
	quit(1 if failures else 0)
