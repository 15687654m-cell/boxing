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
	var wall=Vector3.RIGHT
	b.pair.rotation.y=0. if victim else PI
	b.pair.position=wall*1.89+wall.cross(Vector3.UP)*.38
	b.switch_motion("Guard",0.)
	for k in 6:b.advance_frame(1./60.)
	# Drive the confirmation path with two known contacts. Geometric
	# sweeps (including guards and misses) run in check_contact.gd.
	var d=b.dynamics[victim]
	var initial=b.health[victim]
	for n in 2:
		var point=d.actor.transform*d.rig.get_bone_pose_position(d.skull)
		var event=[0.,"hit",1-victim,5.,"cross" if n else "jab",1 if n else -1]
		b.contacts.confirm(event,{"result":"hit","region":b.contacts.HEAD,"point":point,
			"bone":d.skull,"inward":Vector3.RIGHT if victim else Vector3.LEFT,"skin_bone":-1})
		verify(b.contacts.serial==n+1 and b.health[victim]<initial,"clean contact must register and score")
		initial=b.health[victim]
		if not n:
			verify(not b.series.active and b.series.rolls==0,"no lottery on first hit")
			b.advance_frame(1./60.)
	verify(b.series.active and b.series.defender==victim and b.series.rolls==1,"two live hits must trigger one draw")

func run():
	b=load("res://scenes/Match.tscn").instantiate()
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
