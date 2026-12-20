extends SceneTree
## Use the same stepping, animation and contact pipeline as a live match.
var b
var failures=0

func _initialize():run.call_deferred()

func verify(ok:bool,what:String):
	if ok:return
	if failures<10:printerr("FAIL ",what)
	failures+=1

func footwork():
	b.rope_series_chance=0.
	b.toggle_play()
	var last=[[],[]]
	var planted=[0,0]
	const N=1210
	for frame in N:
		b.advance_frame(1./60.)
		for d in b.dynamics:
			var id=d.id
			var foot=[]
			var supported=false
			for j in 2:
				var p=d.rig.global_transform*d.rig.get_bone_pose_position(71+j*12 if id else 5+j*6)
				foot.append(p)
				if frame and p.y<(.204 if id else .147) and p.distance_to(last[id][j])*60.<.155:
					supported=true
			last[id]=foot
			if supported:planted[id]+=1
	for id in 2:
		print("Foot support ",id," ",planted[id],"/",N)
		verify(planted[id]>.80*N,"sliding feet "+str(id))

func timing():
	b.reset_match()
	b.start_round()
	b.state("live")
	for code in b.Motion.BOOK:
		b.boxing.begin(code)
		var prev=0.
		var duration=b.Motion.BOOK[code].duration
		for j in ceili(duration*240.):
			var t=b.boxing.sample_time(j/240.)
			verify(t>=prev-.00001 and t<=duration,code+" playback reversed or out of bounds")
			prev=t
		for ev in b.boxing.cue:
			verify(absf(b.boxing.sample_time(ev[0])-ev[0])<.00001,code+" impact drift")

func trigger(victim:int):
	b.reset_match()
	b.rope_series_chance=100.
	b.rng.seed=455 if victim else 451
	b.start_round()
	b.state("live")
	b.pair.rotation.y=0.
	b.pair.position=Vector3(1.91 if victim else -1.76,0.,.05)
	b.switch_motion("H_OneTwo" if victim else "R_Cross",.18)
	b.walk.change.fill(b.age+6.)
	b.walk.advance[0]=.02 if victim else -.08
	b.walk.advance[1]=.02 if victim else .28
	b.walk.side.fill(0.)
	var count=0
	for frame in 175:
		# Exercise both a single one-two and contacts across a clip boundary.
		if not victim and frame==97:b.switch_motion("R_Cross",.22,1.08)
		b.advance_frame(1./60.)
		if b.contacts.serial>count:
			count=b.contacts.serial
			verify(b.contacts.last.result=="hit","expected clean contact")
		if b.series.active:break
		verify(b.series.rolls==0 and count<2,"wrong time for lottery")
	verify(count==2 and b.series.active and b.series.defender==victim and b.series.rolls==1,"two live hits must trigger one draw")

func run():
	b=load("res://Match.tscn").instantiate()
	b.random_seed=111
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	footwork()
	timing()
	for victim in 2:trigger(victim)
	b.queue_free()
	await process_frame
	print("MOTION — ",failures," errors")
	quit(1 if failures else 0)
