extends SceneTree
## Stress the transitions while the physical simulator is actually running.
## Launch with --headless --fixed-fps 60 --script res://tests/check_active.gd.
var b
var errors=0

func _initialize():run.call_deferred()

func verify(ok,label):
	if not ok:
		if errors<10:printerr("FAIL ",label)
		errors+=1

func trial(who,slow,ko):
	b.reset_match()
	b.start_round()
	b.state("live")
	b.pair.rotation.y=.72 if who==0 else -.28
	b.switch_motion("R_Hook" if who==0 else "H_Uppercut",0.)
	for f in 18:
		b.advance_frame(1./60.)
		await process_frame
	b.speed_index=2 if slow else 4
	b.demo=not ko
	b.health[who]=1. if ko else 94.
	var d=b.dynamics[who]
	var m=d.motors
	var prior=m.released
	var stood=m.risen
	var impulses=m.fired
	var paused=false
	var peak=0.
	var max_rest=0.
	var mask=0
	b.register_contact([0,"hit",1-who,7.23,"hook" if not who else "up",1])
	for f in 620:
		b.advance_frame(1./60.)
		await process_frame
		if b.phase!="down":break
		if m.mode=="fall":
			mask|=1
			verify(not m.controller.is_puppet(),"release")
			var err=m.bodies[2].global_position.distance_to((m.goal[2]*m.bodies[2].body_offset).origin)
			peak=maxf(err,peak)
			if d.age>=1.15:max_rest=maxf(err,max_rest)
		if m.mode=="rise":mask|=2
		if d.age>.29 and not paused:
			b.toggle_play()
			var hold=m.controller._t
			var pose=d.rig.get_bone_pose(d.skull)
			for j in 12:
				b.advance_frame(1./60.)
				await process_frame
			verify(hold==m.controller._t and d.rig.get_bone_pose(d.skull)==pose,"pause")
			b.toggle_play()
			paused=true
		if slow and d.age>.66:b.speed_index=1
		if d.age>1.41:b.speed_index=3
		if d.age>2.87:b.speed_index=0
	verify(paused and m.faults==0 and m.released==prior+1,"one release")
	verify(m.fired==impulses+1 and d.landings==1,"one contact and landing")
	verify(max_rest<.155 and peak<(.18 if slow else .56),"bounded fall")
	if ko:
		verify(mask==1 and m.risen==stood and b.phase=="end" and b.winner==1-who,"no get up after KO")
	else:
		verify(mask==3 and m.risen==stood+1 and b.phase=="live","get up once")
	print("Fighter ",who,", initial speed ",.25 if slow else 2.,", KO ",ko,", max head error flight / rest (m) ",snappedf(peak,.001)," / ",snappedf(max_rest,.001))

func run():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=9491
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	await physics_frame
	for i in 2:
		b.hud.paint(i,i)
		for slow in [false,true]:
			await trial(i,slow,slow==bool(i))
	b.reset_match()
	b.advance_frame(1./60.)
	await process_frame
	for d in b.dynamics:
		verify(d.motors.controller.is_puppet() and d.motors.mode=="tracking","rematch")
	b.queue_free()
	await process_frame
	print("ACTIVE — ",errors," errors")
	quit(1 if errors else 0)
