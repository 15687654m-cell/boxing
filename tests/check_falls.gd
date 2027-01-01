extends SceneTree
## Exercise regular knockdowns and final knockouts with different impact vectors.
var errors = 0
var count = 0
var game
var min_glove = 1.
var drift = 0.

func _initialize():
	run.call_deferred()

func verify(ok, msg):
	if not ok:
		if errors<10: printerr("FAIL ",msg)
		errors+=1

func joint(dyn, index):
	return dyn.actor.transform*dyn.rig.get_bone_pose_position(index)

func inspect(dyn, clock):
	var h = joint(dyn,dyn.hip)
	var skull = joint(dyn,dyn.skull)
	verify(skull.is_finite() and skull.y>.122, "head height")
	var arms = dyn.arms
	for side in 2:
		var g = arms.hands[side]
		var y = g.position.y+.004-arms.floor_level(g.basis,side)
		min_glove=minf(min_glove,y)
		if y<-.001: verify(false,"glove below floor at %.3f"%clock)
		if dyn.id==1 and clock>1. and clock<3.36:
			var change = g.global_position-arms.paw_anchors[side]
			drift=maxf(drift,Vector2(change.x,change.z).length())
			verify(absf(y)<.009,"both paws grounded")
	if clock<1. or clock>2.14: return
	if dyn.id==0:
		verify(joint(dyn,6).y+.20<joint(dyn,12).y,"right shoulder is lower")
		verify(joint(dyn,8).y<.094 and skull.x<h.x-.36,"rest on right forearm")
		verify(joint(dyn,11).distance_to(h)+.05<joint(dyn,5).distance_to(h),"staggered legs")
	else:
		verify(skull.x<h.x-.56 and skull.y<.235,"snout forward, head low")
		verify(joint(dyn,113).x>h.x+.86,"tail trails hips")
		for n in [69,81]:
			verify(joint(dyn,n+1).x+.26<joint(dyn,n+2).x,"hocks behind knees")

func exercise(i, kind, hand, fps, ko):
	game.reset_match()
	game.start_round()
	game.state("live")
	game.pair.rotation.y = .913*hand
	game.pair.position = Vector3(.26*hand,0,.33)
	game.demo = not ko
	game.current = "R_Hook" if i==0 else "H_Uppercut"
	game.health[i] = 1. if ko else 80.
	game.register_contact([0,"hit",1-i,7.23,kind,hand])
	verify(game.phase=="down" and game.knockout==ko,"correct knockdown")
	var dyn=game.dynamics[i]
	var hold=false
	for frame in range(6*fps):
		game.advance_frame(1./fps)
		if game.phase!="down": break
		inspect(dyn,game.clip_time)
		if game.clip_time>1.5: hold=true
		if frame%95==0: await process_frame
	verify(hold and dyn.landings==1,"one landing")
	if ko:
		var still=joint(dyn,dyn.skull)
		for f in 18: game.advance_frame(.05)
		verify(game.phase=="end" and game.winner==1-i,"KO outcome")
		verify(still==joint(dyn,dyn.skull),"no recovery after KO")
	else:
		verify(game.phase=="live" and not dyn.falling,"back to live")
		verify(joint(dyn,dyn.skull).y>1.14,"returned to stance")
	count+=1

func run():
	game=load("res://scenes/Match.tscn").instantiate()
	game.random_seed=167
	root.add_child(game)
	game.use_manual_clock()
	game.audio.enabled=false
	for i in 2:
		for hand in [-1,1]:
			await exercise(i,"hook",hand,30,false)
			await exercise(i,"up" if hand==1 else "body",hand,60,true)
	verify(drift<.003,"both animal paw contacts stay fixed")
	print("%d trials, minimum glove clearance %.3f mm, rear and lead paw drift %.3f mm"%[count,min_glove*1000.,drift*1000.])
	print("FALLS — ",errors," errors")
	game.queue_free()
	await process_frame
	quit(1 if errors else 0)
