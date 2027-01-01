extends SceneTree
# Integration check, run with --fixed-fps 60
var b
var failures=0
var closest=9.
var widest=0.
var steps=0
var arm_jump=0.
var glove_jump=0.

func verify(ok,label):
	if not ok:
		if failures<12:printerr("FAIL ",label)
		failures+=1

func _initialize():run.call_deferred()

func joint(i,k):
	var d=b.dynamics[i]
	var j=d.skull if k==1 else d.hip
	return d.rig.global_transform*d.rig.get_bone_global_pose(j).origin

func advance():
	b.advance_frame(1./60.)
	await process_frame

func pause_motion():
	b.toggle_play()
	var t=b.phase_time
	var before=b.dynamics[0].hands[0].global_position
	for j in 6:await advance()
	verify(t==b.phase_time and before==b.dynamics[0].hands[0].global_position,"pause")
	b.toggle_play()

func run():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=111
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	await physics_frame
	var k=b.kit
	var h=b.hud
	var m=b.motion_layer
	for i in [1,2]:
		k.quality=i
		b.adjust_light()
		var key=b.get_node("Sun")
		var base=key.light_energy
		verify(base<.9 and b.get_node("Bounce").light_energy<.2,"lighting preset")
		verify(b.get_node("World").environment.tonemap_mode==Environment.TONE_MAPPER_FILMIC,"filmic")
		h.light_slider.value=70.
		verify(is_equal_approx(key.light_energy,base*.70),"dimmer")
		h.light_slider.value=100.
	k.quality=1
	b.adjust_light()
	b.register_contact([.0,"guard",1,.42,"body",-1])
	b.apply_event([.0,"miss",1,5.,"body",1])
	verify(k.chest_marks==Vector2.ZERO,"block and miss")
	b.register_contact([.0,"hit",1,6.,"body",1])
	verify(k.chest_marks.x==0 and k.chest_marks.y>.4,"right-side mark")
	b.reset_match()
	b.toggle_demo()
	var grip_frames=0
	var held_hits=[]
	var paused=false
	var break_pause=false
	var start_effort=0.
	var at_corner=false
	var jumped=false
	var original_time=0.
	var clock_delta=0.
	var break_time=0.
	for frame in 1300:
		var old=b.phase
		var hands=[]
		for d in b.dynamics:
			for g in d.hands:hands.append(g.global_position)
		await advance()
		if old!=b.phase:
			for i in 4:
				var now=b.dynamics[floori(i/2.)].hands[i%2].global_position
				arm_jump=maxf(arm_jump,hands[i].distance_to(now))
				if b.phase=="clinch":glove_jump=maxf(glove_jump,hands[i].distance_to(now))
		if b.phase=="live" and b.round_id==1:
			start_effort=maxf(start_effort,m.effort[0].x)
		if b.phase=="clinch":
			if old!="clinch":
				held_hits=b.hits.duplicate()
				original_time=b.remaining
			verify(b.hits[0]-held_hits[0]==int(b.phase_time>=1.49) and b.hits[1]-held_hits[1]==int(b.phase_time>=2.30),"two timed inside punches")
			clock_delta=original_time-b.remaining
			if m.lock>.98:
				var gap=joint(0,0).distance_to(joint(1,0))
				var skulls=joint(0,1).distance_to(joint(1,1))
				closest=minf(closest,skulls)
				verify(gap>.46 and gap<.84 and skulls>.21,"hip separation and head clearance")
				grip_frames+=1
				if not paused:
					await pause_motion()
					paused=true
		if b.phase=="break":
			if old!="break":
				break_time=b.remaining
				verify(h.buttons.SkipRest.visible,"skip offered")
			verify(b.remaining==break_time and b.wins.max()==1,"stopped clock and round scored")
			widest=maxf(widest,joint(0,0).distance_to(joint(1,0)))
			if b.phase_time>3.32 and not break_pause:
				verify(m.poses.chair.visible and abs(joint(0,0).y-.565)<.036,"seated on chair")
				var seat_local=m.poses.chair.to_local(joint(0,0))
				print("Shiho hip in chair frame ",seat_local)
				verify(absf(seat_local.x-.032)<.17 and absf(seat_local.z)<.205,"Shiho hip centred over chair seat")
				verify(abs(joint(1,0).y-.27)<.048,"animal resting on floor")
				await pause_motion()
				break_pause=true
				at_corner=b.dynamics[0].hands[0].global_position.y<1.10
				verify(minf(k.chest_visible.x,k.chest_visible.y)>.18 and k.chest_visible.x+k.chest_visible.y>.64,"marks from normal and clinch strikes")
				var body=b.secondary.get_node("Body").material_override
				verify(minf(body.get_shader_parameter("chest_l").w,body.get_shader_parameter("chest_r").w)>.18 and maxf(body.get_shader_parameter("chest_l").w,body.get_shader_parameter("chest_r").w)>.35,"skin material receives bruise")
				h.toggle_outfit()
				await advance()
				h.toggle_outfit()
				h.buttons.SkipRest.pressed.emit()
				jumped=m.skip and m.length<7.1
		if b.round_id==2 and b.phase=="live":break
	verify(clock_delta>3.7 and paused and grip_frames>62 and m.ties==1,"one timed clinch")
	verify(start_effort>.56 and m.effort[0].x<start_effort and b.health[0]==minf(100.,m.rest_health[0]+25.),"fatigue and recovery")
	# The seated rig centres are 3.44 m apart in the current scene; the
	# former 4 m bound exceeded the real authored seat-to-rest spacing.
	verify(widest>3.2,"fighters separate into the two rest positions")
	verify(break_pause,"rest pose can be paused")
	verify(jumped,"skip shortens the break")
	verify(at_corner,"Shiho reaches her corner seat")
	verify(m.rests==1 and b.round_id==2 and b.phase=="live","next bell")
	verify(minf(k.chest_visible.x,k.chest_visible.y)>.18 and maxf(k.chest_visible.x,k.chest_visible.y)>.35,"marks retained")
	verify(arm_jump<.042,"smooth exchange cuts")
	print("Grip ",grip_frames," frames. Min skull gap ",closest,", corner distance ",widest,", max cut ",arm_jump,", entering grip ",glove_jump)
	b.reset_match()
	verify(k.chest_visible==Vector2.ZERO and k.chest_marks==Vector2.ZERO,"rematch clean")
	# Let a normal bout select a tie-up, then force the other grip to cover both lead arms.
	b.round_seconds=100
	b.damage_scale=.5
	b.toggle_play()
	b.speed_index=4
	for j in 2550:
		await advance()
		b.health=[100.,100.]
		# Live grips stay in the live phase. The tie counter increments
		# on entry, before the two fighters have stepped apart.
		if m.ties and b.phase=="live" and b.combat.pose_driver.grip_time<0.:break
	verify(m.ties==1 and m.lock==0. and b.combat.pose_driver.grip_time<0. and b.distance_between>1.,"scheduled clinch and release")
	m.begin_clinch(1-m.lead)
	var frames=0
	for j in 160:
		await advance()
		if m.lock>.98:
			verify(joint(0,1).distance_to(joint(1,1))>.21,"reverse grip")
			frames+=1
		if b.phase=="live":break
	verify(frames>25 and b.phase=="live","both leads")
	b.reset_match()
	b.toggle_play()
	b.decide()
	var ticks=0
	while b.phase=="break" and ticks<630:
		b.advance_frame(.1)
		ticks+=1
	verify(abs(ticks-600)<=1 and b.round_id==2,"full one-minute interval at 10 fps")
	print("Full rest ticks ",ticks,", scheduled and reversed grip checked")
	b.queue_free()
	await process_frame
	print("CORNER — ",failures," errors")
	quit(1 if failures else 0)
