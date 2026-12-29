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
	var grounded=[0,0]
	var in_flight=0
	var tail_braces=0
	var lifted=false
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
			# Rocky has three support modes. Test sliding only between
			# two grounded frames, and measure the actual hocks in flight.
			if id==1:
				var prior=lifted
				lifted=false
				if b.combat.active:
					var stance=b.combat.pose_driver if b.combat.captured else b.combat.pose_driver.steps
					var a=b.combat.actions[1]
					if b.combat.pose_driver.flying():
						lifted=true
						var height=stance.hop_rise if b.combat.captured else .5*9.81*stance.airborne*(stance.flight-stance.airborne)
						if height>.02:
							in_flight+=1
							verify(foot[0].y>.192+height*.9 and foot[1].y>.157+height*.9,"both hocks clear the floor")
					elif a and a.kind=="hind" and a.weight()>.02:
						lifted=true
						if a.weight()>.95:
							var tip=d.rig.global_transform*d.rig.get_bone_pose_position(113)
							verify(tip.y<.103,"tail supports the rear kick")
							tail_braces+=1
				if lifted or prior:continue
			grounded[id]+=1
			if supported:planted[id]+=1
	print("Jump apex samples ",in_flight," tail braces ",tail_braces)
	verify(in_flight>30 and grounded[1]>N*.25,"alternate air and ground phases")
	for id in 2:
		print("Foot support ",id," ",planted[id],"/",grounded[id])
		verify(planted[id]>.80*grounded[id],"sliding feet "+str(id))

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
