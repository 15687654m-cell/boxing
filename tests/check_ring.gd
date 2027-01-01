extends SceneTree
## End-to-end test of the regulation clock, steering, flexible ropes and gaze.
var game
var failures=0
var gaze=[0.,0.]
var looked=0
var moving_alone=[0,0]
var edge=[0.,0.]
var last=[Vector3.ZERO,Vector3.ZERO]
var worst_hip=0.
var widest=0.
var peak_tail=0.

func verify(ok,label):
	if not ok:
		if failures<12:printerr("FAIL ",label)
		failures+=1

func _initialize():
	run.call_deferred()

func joint(i,j):
	var d=game.dynamics[i]
	return d.rig.global_transform*d.rig.get_bone_pose_position(j)

func observe():
	var w=game.walk
	widest=maxf(widest,game.distance_between)
	var speed=[w.vel[0].length(),w.vel[1].length()]
	var head=[joint(0,2),joint(1,28)]
	for i in 2:
		var d=game.dynamics[i]
		var at=joint(i,d.hip)
		if speed[i]>.345 and speed[1-i]<.20:moving_alone[i]+=1
		edge[i]=maxf(edge[i],maxf(absf(at.x),absf(at.z)))
		var aim=(head[1-i]-head[i]).normalized()
		var look=game.vision.looking[i]
		verify(at.is_finite() and look.is_finite(),"finite steering and eye contact")
		gaze[i]+=rad_to_deg(look.angle_to(aim))
		if game.phase_time>.25:worst_hip=maxf(worst_hip,last[i].distance_to(at))
		last[i]=at
	var end=joint(1,113)
	peak_tail=maxf(peak_tail,maxf(absf(end.x),absf(end.z)))
	looked+=1

func reference_poses():
	const Ref=preload("res://src/animation/reference_motion.gd")
	for d in game.dynamics:
		var low=1.
		var high=-1.
		var turns=Vector2(1.,-1.)
		for frame in 121:
			for k in 2:
				var rest=Ref.guard(d,k,TAU*frame/120.)
				var y=rest[0].y*d.arms.length_a+rest[1].y*d.arms.length_b
				low=minf(low,y)
				high=maxf(high,y)
				var dt=-.36+frame/150.
				var shot=Ref.strike(d,k,[0.,"hit",d.id,4.,"jab",1],dt)
				for pair in [rest,shot]:
					verify(pair[0].is_normalized() and pair[1].is_normalized(),"unit arm directions")
					verify(pair[0].angle_to(pair[1])<deg_to_rad(152.),"arm flexion")
				turns.x=minf(turns.x,shot[2])
				turns.y=maxf(turns.y,shot[2])
		verify(high-low>.04 and turns.y-turns.x>.20,"guard and wrist articulation")
		if d.id==0:
			verify(low>-.14 and high<.14,"chest guard")
			var body=Ref.strike(d,0,[0.,"hit",0,5.,"body",-1],-.15)
			var cross=Ref.strike(d,0,[0.,"hit",0,5.,"cross",-1],-.15)
			verify(body[1].y<cross[1].y-.15,"lower line to the ribs")
			verify(Ref.torso(0,"body",-.24)[0].y>.06,"lower hips for body shot")
		else:
			verify(high<-.19,"paws below chest")
			for k in 2:
				var reach=Ref.strike(d,k,[0.,"hit",1,4.,"jab",1],-.07)
				verify(reach[1].y>.44,"both forearms rise together")
	var step=preload("res://src/animation/boxing_steps.gd").new()
	step.swing=1
	step.seconds=.18
	step.bound=true
	step.u=.51
	verify(step.flight()>.015 and step.flight()<.023,"short hop")
	step.u=1.
	verify(is_zero_approx(step.flight()),"landing")
	var combo=[[1.,"guard",1,1.,"jab",1],[1.42,"hit",1,5.,"cross",-1]]
	step.prepare(Ref.jump(combo,.706,2.1))
	verify(step.swing==-1 and not step.bound,"jump replaces the travelling skip")
	verify(absf(step.flight()-.0742)<.0002,"two-foot approach at apex")
	step.prepare(Ref.jump(combo,1.,2.1))
	verify(is_zero_approx(step.flight()),"grounded contact")
	verify(Ref.jump(combo,1.30,2.1)==Vector2.ZERO,"no bound inside a combination")
	step.prepare(Ref.jump(combo,1.741,2.1))
	verify(absf(step.flight()-.051)<.0002,"separate jump away")
	verify(Ref.jump(combo,1.741,1.88)==Vector2.ZERO,"skip a truncated landing")
	step.reset()
	verify(step.air==Vector2.ZERO and not step.in_flight and not step.landed,"jump reset")

func shiho_steps():
	var step = game.boxing.feet[0]
	var forward = Vector3.RIGHT.rotated(Vector3.UP, 0.63)
	var right = forward.cross(Vector3.UP)
	var stance = [step._goal(0, Vector3.ZERO, forward, right), step._goal(1, Vector3.ZERO, forward, right)]
	for hz in [30, 60, 120]:
		var dt = 1.0 / hz
		for row in [[forward, 1, "Advance"], [-forward, 0, "Retreat"], [right, 0, "SideStepRight"], [-right, 1, "SideStepLeft"]]:
			step.reset()
			step._step_feet(stance, forward, right, dt)
			var goals = [stance[0] + row[0]*0.18, stance[1] + row[0]*0.18]
			step._step_feet(goals, forward, right, dt)
			verify(step.swing == row[1] and step.take == row[2], "first foot " + row[2])
			var order = []
			for frame in ceili(0.4 * hz):
				var planted = 1 - step.swing
				var support = step.planted[planted]
				step._step_feet(goals, forward, right, dt)
				verify(step.planted[planted] == support, "stationary support " + row[2])
				if step.last_foot >= 0:
					order.append(step.last_foot)
				if step.swing < 0:
					break
			verify(order == [row[1], 1 - row[1]] and step.planted == goals, "step and drag " + row[2])
	step.next_feint = 0.0
	verify(step._feint(0.1, 2.3, true) == 0.0 and step.feint < 0.0, "wait outside range")
	step._feint(0.01, 1.8, true)
	verify(step._feint(0.13, 1.8, true) > 0.99, "guard feint")
	verify(step._feint(0.01, 1.8, false) == 0.0 and step.feint < 0.0, "cancel before strike")
	game.reset_match()
	game.start_round()
	game.state("live")
	game.switch_motion("Guard", 0.0)
	step.next_feint = 0.0
	for frame in 6:
		game.advance_frame(1.0/60.0)
	verify(step.valid and step.feint > 0.0 and game.hits == [0, 0], "live guard feint without scoring")
	game.toggle_play()
	var before = [step.clock, step.feint, step.planted.duplicate()]
	game.advance_frame(0.2)
	verify(before == [step.clock, step.feint, step.planted], "pause footwork")
	game.reset_match()
	verify(not step.valid and step.queued == -1 and step.feint < 0.0, "rematch clears steps and feints")
	print("SHIHO STEPS — four directions at 30/60/120 Hz, guard, pause and reset")

func corner_steering():
	game.reset_match()
	game.start_round()
	game.state("live")
	game.switch_motion("Guard",0.)
	var w=game.walk
	w.pos=[Vector3(2.68,0.,2.68),Vector3(-2.68,0.,-2.68)]
	w.change=[game.age+20.,game.age+20.]
	w.advance=[0.,0.]
	w.side=[0.,0.]
	var dir=(w.pos[1]-w.pos[0]).normalized()
	for i in 2:
		var inward=Vector3(-w.pos[i].x,0.,-w.pos[i].z).normalized()
		var command=w.goal(i,dir,w.shape,-1,false)
		verify(command.dot(inward)>.2,"steering leaves corner pocket")
		var route=w.route_target(w.pos[i])
		verify(minf(absf(route.x),absf(route.z))<2.35,"circling route avoids corner pocket")
	game.reset_match()

func walls():
	# Force a stationary guard against each of the four physical mesh sides.
	for side in 4:
		game.reset_match()
		game.start_round()
		game.state("live")
		game.switch_motion("Guard",0.)
		var s=game.ropes.cables[side]
		var w=game.walk
		var loaded=side%2
		w.pos[loaded]=s.normal*2.941
		w.pos[1-loaded]=s.normal*(2.941-w.shape)
		w.change=[10.,10.]
		w.advance=[0.,0.]
		w.side=[0.,0.]
		w.frame()
		var deflection=0.
		var anchored=0.
		for k in 30:
			game.advance_frame(1./60.)
			for j in s.rest.size():
				var distance=s.verts[j].distance_to(s.rest[j])
				deflection=maxf(deflection,distance)
				if absf(s.along[j])>3.048:anchored=maxf(anchored,distance)
			if k==10:
				var p=s.verts.duplicate()
				game.toggle_play()
				game.advance_frame(.05)
				verify(p==s.verts,"rope motion pauses")
				game.toggle_play()
		print("Side ",side," bend ",snappedf(deflection,.001)," m, rebound ",w.rope_rebounds)
		verify(deflection>.012 and deflection<.27,"mesh bends under load")
		verify(anchored<.0005,"corner anchors")
		verify(w.rope_rebounds[loaded]>0,"pushed away from rope")
		game.state("ready")
		for k in 145:game.ropes.update(1./60.)
		verify(not s.live and s.verts==s.rest,"damped return to rest")

func mood():
	game.reset_match()
	game.start_round()
	game.state("live")
	game.switch_motion("Guard",0.)
	var face=game.secondary
	var body=face.get_node("Body")
	for j in 35:game.advance_frame(1./60.)
	var calm=body.get_blend_shape_value(face.keys["KK Eyebrows_worried_op"])
	game.health[0]=10.
	game.stamina[0]=12.
	for j in 45:game.advance_frame(1./60.)
	verify(face.strain>.76 and body.get_blend_shape_value(face.keys["KK Eyebrows_worried_op"])>calm+.3,"health expression")
	# This is a presentation-only result test, not a completed career bout.
	game.preview=true
	game.round_id=game.max_rounds
	game.decide()
	for j in 60:game.advance_frame(1./60.)
	verify(game.dynamics[0].hands[0].global_position.y<joint(0,2).y-.21,"defeated guard lowers")
	verify(game.winner==1 and face.loss>.86 and face.smile<.01 and face.sight.y<-.17,"defeat by points")
	game.reset_match()
	game.preview_victory()
	for j in 48:game.advance_frame(1./60.)
	verify(face.smile>.8 and face.loss<.01 and body.get_blend_shape_value(face.keys["KK Mouth_smile_op"])>.50,"winner smiles")
	game.reset_match()
	# The knockout below is only a facial-animation test; do not apply
	# a persistent career recovery penalty to subsequent interval tests.
	game.preview=true
	game.start_round()
	game.health[0]=.1
	game.register_contact([0.,"hit",1,7.,"hook",1])
	for j in 45:game.advance_frame(.06)
	verify(game.knockout and game.winner==1 and face.lids==1. and face.jaw==0.,"KO eyes closed")

func interval():
	# Each interval test starts with fresh, full recovery efficiency regardless
	# of any earlier presentation scenario in this test script.
	game.recovery_efficiency[0]=1.0
	game.recovery_efficiency[1]=1.0
	game.career_penalty_applied=false
	game.health=[38.,91.]
	game.stamina=[96.,13.]
	game.decide()
	verify(game.phase=="break","first bell")
	for i in 300:game.advance_frame(.1)
	verify(absf(game.health[0]-50.5)<.01 and absf(game.stamina[1]-25.5)<.01,"gradual recovery")
	game.toggle_play()
	var t=game.phase_time
	for frame in 6:game.advance_frame(.1)
	verify(game.phase_time==t,"break paused")
	game.toggle_play()
	for i in 300:game.advance_frame(.1)
	verify(game.round_id==2 and game.phase=="intro" and game.remaining==180.,"60 s interval")
	verify(game.health==[63.,100.] and game.stamina==[100.,38.],"25 point cap and carry")
	game.health=[61.,85.]
	game.stamina=[40.,13.]
	game.decide()
	verify(game.winner==0 and game.phase=="break","round-local score")
	game.motion_layer.skip_break()
	for i in 85:
		game.advance_frame(.1)
		if game.phase!="break":break
	verify(game.round_id==3 and game.health==[86.,100.] and game.stamina==[65.,38.],"skip only shortens the wait")
	game.reset_match()
	verify(game.health==[100.,100.] and game.stamina==[100.,100.],"clean rematch")

func run():
	game=load("res://scenes/Match.tscn").instantiate()
	game.random_seed=265
	root.add_child(game)
	game.use_manual_clock()
	game.audio.enabled=false
	await process_frame
	verify(game.round_seconds==180 and game.rest_seconds==60,"default clocks")
	reference_poses()
	shiho_steps()
	corner_steering()
	walls()
	mood()
	game.reset_match()
	game.toggle_play()
	interval()
	game.rng.seed=265
	game.reset_match()
	game.toggle_play()
	var result=0.
	for n in 1870:
		game.advance_frame(.1)
		if game.phase=="live":observe()
		if game.phase in ["break","end"]:
			result=game.age
			break
		if n%50==0:await process_frame
	print("Clock ",result," HP ",game.health," stamina ",game.stamina," hits ",game.hits," tie-ups ",game.motion_layer.ties)
	print("Max range ",widest," independent frames ",moving_alone," edges ",edge," hip step ",worst_hip," tail ",peak_tail," gaze ",gaze[0]/maxi(looked,1)," / ",gaze[1]/maxi(looked,1)," rebounds ",game.walk.rope_rebounds)
	verify(game.phase=="break" and game.remaining==0. and absf(result-180.83)<.102,"regulation round")
	verify(widest>3. and moving_alone.min()>4 and edge.min()>2.25 and edge.max()<3.16,"independent motion within ropes")
	verify(looked>1400 and gaze.max()/looked<12.,"both faces track opponent")
	verify(game.walk.steps>80 and game.ropes.peak>.012 and game.walk.rope_rebounds.max()>0,"steps and rope pressure")
	verify(game.hits.min()>2 and game.motion_layer.ties>0,"live fighting")
	game.queue_free()
	await process_frame
	print("RING — ",failures," errors")
	quit(1 if failures else 0)
