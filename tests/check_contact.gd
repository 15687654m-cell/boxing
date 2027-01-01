extends SceneTree
## Gameplay regression tests for the actual strike resolver and rendered skeletons.
const Solver=preload("res://src/combat/contact_solver.gd")
var errors=0
var worst_gloves=0.
var worst_target=0.
var worst_body=0.
var samples=0
var scored=0
var blocked=0
var missed=0
var game
var c

func verify(ok,label):
	if not ok:
		if errors<10:printerr("FAIL ",label)
		errors+=1

func _initialize():
	run.call_deferred()

func one_sphere(p:Vector3,r:float,region:int):
	return Solver.Zone.new(p,p,r,region)

func fixture():
	# For short capsules the closest points may be inside both segments.
	var short_a=Solver.Zone.new(Vector3(-.016,0.,0.),Vector3(.016,0.,0.),.1,Solver.BODY)
	var short_b=Solver.Zone.new(Vector3(0.,-.028,.2),Vector3(0.,.028,.2),.1,Solver.STRIKE)
	var gap=Solver.offset(short_a,short_b)
	verify((gap+Solver.offset(short_b,short_a)).length()<.00001 and absf(gap.length()-.2)<.00001,"order independent short capsule distance")
	# Isolate the hit test from footwork. The same glove crosses a guard first,
	# then a face, then a non-scoring leg. None of the endpoints are touching.
	var ev=[0.0,"hit",0,6.,"cross",-1]
	var old=c.history[0]
	var live=Solver.Arm.new(game.dynamics[0],0)
	c.arms[0]=live
	old.glove=one_sphere(Vector3(-.72,1.35,0),.09,Solver.STRIKE)
	live.glove=one_sphere(Vector3(.54,1.35,0),.09,Solver.STRIKE)
	var head=one_sphere(Vector3(.20,1.35,0.),.10,Solver.HEAD)
	c.core[1]=[head]
	c.previous[1]=[head]
	for i in [2,3]:
		for z in [c.arms[i].glove,c.arms[i].lower,c.arms[i].strap,c.arms[i].upper]:
			z.a=Vector3(0,0,2)
			z.b=z.a
	verify(c.resolve(ev).result=="hit","fast glove crossing the head")
	# A retreating head was further forward when the glove first touched it.
	# The impulse belongs on that surface, not on the final head position.
	c.previous[1]=[one_sphere(Vector3(.04,1.35,0.),.10,Solver.HEAD)]
	var moving=c.resolve(ev)
	var t=(.76-.09-.10-Solver.TOUCH)/(1.26-.16)
	var surface=Vector3(.04+.16*t-.10,1.35,0.)
	verify(moving.result=="hit" and moving.point.distance_to(surface)<.00001,"moving target contact point")
	verify(moving.inward.dot(Vector3.RIGHT)>.999,"impulse direction at first touch")
	c.previous[1]=[head]
	var guard=Solver.Zone.new(Vector3(-.2,1.1,0),Vector3(-.2,1.52,0),.042,Solver.GUARD)
	c.arms[2].lower=guard
	verify(c.resolve(ev).result=="guard","forearm arrives first")
	c.arms[2].lower=one_sphere(Vector3(-.2,1.35,0),.099,Solver.STRIKE)
	verify(c.resolve(ev).result=="guard","opposite glove arrives first")
	c.arms[2].lower=one_sphere(Vector3(0,0,2),.04,Solver.GUARD)
	head.kind=Solver.LOWER
	verify(c.resolve(ev).result=="miss","no leg damage")
	head.kind=Solver.BODY
	head.a.z=.205
	head.b.z=.205
	verify(c.resolve(ev).result=="miss","near miss outside leather allowance")
	head.a.z=0.
	head.b.z=0.
	var contact=c.resolve(ev)
	verify(contact.result=="hit" and contact.region==Solver.BODY,"body hit")
	verify(Solver.enter(Vector3(-2,0,0),Vector3(2,0,0),.2)>.44,"sweep entry")
	verify(Solver.enter(Vector3(.5,0,0),Vector3(.5,0,0),.2)<0.,"stationary separation")

func inspect():
	if c.arms.size()!=4:return
	samples+=1
	for i in 4:
		var a=c.arms[i]
		var d=game.dynamics[a.owner]
		verify(a.hand.distance_to(d.actor.transform*d.hands[a.side].position)<.0005,"glove follows rendered pose")
		for j in range(i+1,4):
			var b=c.arms[j]
			worst_gloves=maxf(worst_gloves,a.glove.r+b.glove.r-c.offset(a.glove,b.glove).length())
		for j in 2:
			for z in c.core[j]:
				worst_target=maxf(worst_target,z.r+a.glove.r-c.offset(z,a.glove).length())
	for a in c.core[0]:
		for b in c.core[1]:
			worst_body=maxf(worst_body,a.r+b.r-c.offset(a,b).length())

func run():
	game=load("res://scenes/Match.tscn").instantiate()
	game.random_seed=654
	root.add_child(game)
	game.use_manual_clock()
	game.audio.enabled=false
	c=game.contacts
	await process_frame
	game.advance_frame(1./60)
	game.paused=true
	var key=InputEventKey.new()
	key.pressed=true
	key.keycode=KEY_F2
	game.hud._input(key)
	game.advance_frame(1./60)
	verify(c.viewer and c.viewer.visible and c.viewer.lines.get_surface_count()==1,"F2 hitbox overlay while paused")
	game.hud._input(key)
	verify(c.viewer and not c.viewer.visible,"F2 hides overlay")
	game.paused=false
	# A scripted strike at the starting distance must not damage either boxer.
	game.apply_event([.0,"hit",1,7.,"jab",1])
	game.advance_frame(1./60)
	verify(c.last.result=="miss" and game.hits==[0,0] and game.health==[100.,100.],"no phantom punch")
	verify(game.audio.pending<0 and game.kit.wear[0]==Vector3.ZERO,"no false reaction")
	fixture()
	game.reset_match()
	game.toggle_demo(true)
	for i in 2150:
		var before=c.serial
		var hp=game.health.duplicate()
		var counters=game.hits.duplicate()
		game.advance_frame(1./30.)
		if not game.demo:break
		if game.phase=="live":inspect()
		if c.serial==before:continue
		verify(c.serial==before+1,"one result per opening")
		if c.last.result=="hit":
			scored+=1
			verify(game.hits[0]+game.hits[1]==counters[0]+counters[1]+1,"one point per hit")
		else:
			if c.last.result=="guard":blocked+=1
			else:missed+=1
			verify(hp==game.health and counters==game.hits,"no points or damage through a guard")
	verify(scored>13 and blocked>=2 and missed>=4 and scored+blocked+missed==26,"22 technique clips and both gloves")
	game.reset_match()
	game.toggle_demo()
	for i in 450:
		game.advance_frame(1./60.)
		if game.phase=="clinch":inspect()
		if game.phase=="live" and game.demo_index>2:break
	print("Samples ",samples," / hits ",scored," / guards ",blocked," / misses ",missed)
	print("Maximum overlap (mm) glove-glove ",worst_gloves*1000," glove-target ",worst_target*1000," body-body ",worst_body*1000)
	verify(samples>950 and worst_gloves<.004 and worst_target<.004 and worst_body<.004,"padded contact limits")
	game.queue_free()
	await process_frame
	print("CONTACT — ",errors," errors")
	quit(1 if errors else 0)
