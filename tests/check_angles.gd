extends SceneTree
## Exercise the same contact solver and paired stepping as the T button.
var b
var failures=0

func _initialize():run.call_deferred()

func verify(ok,label):
	if ok:return
	if failures<10:printerr("FAIL ",label)
	failures+=1

func drills(rate):
	b.reset_match()
	b.toggle_demo(true)
	var seen={}
	var high=0.
	var baseline=0.
	var saved=[]
	var serial=0
	var min_drop=INF
	var min_side=INF
	for n in rate*22:
		b.advance_frame(1./rate)
		if b.demo_index>8:break
		if b.phase!="live":continue
		var m=b.moves
		var c=b.contacts
		var other=1-m.attacker
		var hit=c.arms[2*m.attacker+m.hand]
		var skull=c.core[other][0].a
		if b.clip_time<m.impact-.54:
			high=skull.y
			baseline=b.dynamics[other].rig.get_bone_pose_position(b.dynamics[other].hip).y
			saved=b.health.duplicate()
		if serial==c.serial:continue
		serial=c.serial
		verify(not seen.has(m.code),"duplicate "+m.code)
		seen[m.code]=true
		verify(b.boxing.library.used[m.actor].has(m.key),"source not played "+m.code)
		if m.duck:
			var drop=high-skull.y
			min_drop=minf(min_drop,drop)
			var hip=b.dynamics[other].rig.get_bone_pose_position(b.dynamics[other].hip).y
			verify(drop>.19 and baseline-hip>.09 and hit.glove.b.y>skull.y+.15,"duck leg and head clearance "+m.code)
			verify(c.last.result=="miss" and b.health==saved,"no damage during successful duck "+m.code)
			b.toggle_play()
			var t=b.clip_time
			b.advance_frame(.10)
			verify(b.clip_time==t and c.core[other][0].a==skull,"pause during duck")
			b.toggle_play()
		elif m.ribs:
			var rib=c.core[other][3 if other else 2]
			var off=c.last.point-rib.closest(c.last.point)
			var signed_side=off.z*b.dynamics[m.attacker].facing*(1. if not m.hand else -1.)
			min_side=minf(min_side,signed_side)
			verify(c.last.result=="hit" and c.last.region==c.BODY and signed_side>.09,"lateral torso contact "+m.code)
			verify(b.health[other]<saved[other] and b.health[m.attacker]==saved[m.attacker],"recipient "+m.code)
	verify(seen.size()==8 and serial==8,"all eight demonstrations")
	print("At ",rate," fps, minimum head drop ",min_drop," m, lateral contact ",min_side," m")

func run():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=111
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	for rate in [30,60]:drills(rate)
	b.reset_match()
	b.start_round()
	b.state("live")
	b.rng.seed=177
	var actual={}
	for i in 300:
		b.select_exchange()
		if b.moves.actor>=0:actual[b.moves.code]=true
		if actual.size()==8:break
	verify(actual.size()==8,"all moves selectable in regular combat")
	for side in ["H_","R_"]:
		verify(b.Motion.BOOK[side+"Hook"].events.any(func(e):return e[1]=="hit" and e[4]=="hook"),"original high hook preserved")
	b.queue_free()
	await process_frame
	print("ANGLES — ",failures," errors")
	quit(1 if failures else 0)
