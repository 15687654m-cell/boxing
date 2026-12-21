extends SceneTree
var errors=0
var heard={}
func verify(ok,label):
	if not ok:
		if errors<10:printerr("FAIL ",label)
		errors+=1
func _initialize():run.call_deferred()
func note(tag,_v,_p):heard[tag]=true
func run():
	var b=load("res://Match.tscn").instantiate()
	b.random_seed=1502
	root.add_child(b)
	b.use_manual_clock()
	await process_frame
	await physics_frame
	var hud=b.hud
	var k=b.kit
	hud.impact_slider.value=45.
	verify(is_equal_approx(b.dynamics[0].gain,.45) and is_equal_approx(b.dynamics[1].gain,.45),"impact setting")
	hud.impact_slider.value=100.
	var actor=b.secondary
	verify(actor.get_node("Outfit").visible and actor.get_node("Rigify").get_bone_count()==289,"downloaded outfit")
	hud.buttons.Kit.pressed.emit()
	verify(hud.locker.visible,"wardrobe")
	for i in 8:
		hud.swatches[2][i].pressed.emit()
		verify(k.outfit==i and actor.get_node("Outfit").material_override.get_shader_parameter("team_color")==Color(k.COLORS[i]),"clothing palette")
	for who in 2:
		for i in 8:
			var untouched=k.picks[1-who]
			hud.swatches[who][i].pressed.emit()
			verify(untouched==k.picks[1-who] and k.gloves[who].get_shader_parameter("tint")==Color(k.COLORS[i]),"independent palette")
	hud.swatches[2][0].pressed.emit()
	hud.close_panels()
	verify(actor.chains.sim.get_joint_count(0)==3,"two hair links")
	for d in b.dynamics:
		var r=d.motors
		verify(r.controller.is_puppet() and r.controller.is_running(),"running muscle controller")
		verify(r.bodies.size()==15,"physical count")
		for i in 15:
			var node=r.bodies[i]
			verify(node.is_simulating_physics() and node.get_bone_id()==i,"bound physics "+str(i))
			verify((node.joint_type!=PhysicalBone3D.JOINT_TYPE_NONE)==(i>0),"joint "+str(i))
			var shape=node.get_child(0).shape
			verify(shape is SphereShape3D if i==2 else shape is BoxShape3D if i in [0,1,5,8,11,14] else shape is CapsuleShape3D,"collider "+str(i))
			var limits=[4.,6.] if i==2 else [15.,25.] if i<2 else [1.,2.] if i in [5,8,11,14] else [2.,4.] if i in [4,7,10,13] else [4.,8.]
			verify(node.mass>=limits[0] and node.mass<=limits[1],"mass "+str(i))
	b.audio.cue_started.connect(note)
	hud.buttons.View7.pressed.emit()
	b.toggle_demo()
	var peak=0.
	var abs_peak=0.
	var old=Vector3.ZERO
	var angles=0.
	var shots=0
	var minheight=3.
	var drift=0.
	var color_peak=0.
	var falling_frames=[0,0]
	var rising_frames=[0,0]
	var weakest=[1.,1.]
	var on_mat=[false,false]
	for i in 2360:
		if not b.demo:break
		if i in [172,492,780,905]:hud.select_view(8 if i==172 or i==780 else 7)
		if i==310:hud.paint(2,1)
		if i==440:hud.paint(2,0)
		b.advance_frame(1./60)
		await process_frame
		if not b.demo:break
		for dr in b.dynamics:
			var m=dr.motors
			if m.mode=="fall" and not m.controller.is_puppet():
				falling_frames[dr.id]+=1
				if m.bodies[0].global_position.y<.34:on_mat[dr.id]=true
			if m.mode=="rise" and m.controller.is_puppet():
				rising_frames[dr.id]+=1
			if m.mode=="tracking":
				for tone in m.controller.tone.values():weakest[dr.id]=minf(weakest[dr.id],tone)
		var idx=b.camera.mode-7
		verify(idx in [0,1],"POV selection")
		var d=b.dynamics[idx]
		var cam=b.camera.global_transform
		var head=d.rig.global_transform*d.rig.get_bone_global_pose(d.skull)
		verify(cam.is_finite() and cam.origin.distance_to(head.origin)<.236,"camera follows head "+str(i))
		verify(cam.origin.y>=.093,"mat clearance")
		verify(not b.camera.get_cull_mask_value(2+idx),"eye occlusion")
		var other=b.dynamics[1-idx]
		var opp=other.rig.global_transform*other.rig.get_bone_global_pose(other.skull)
		if not b.camera.is_position_behind(opp.origin):angles+=1.
		shots+=1
		minheight=minf(minheight,cam.origin.y)
		peak=maxf(peak,actor.chains.motion[0].length())
		abs_peak=maxf(abs_peak,absf(actor.abs_shift))
		color_peak=maxf(color_peak,k.wear[0].length())
		if i==350:
			b.toggle_play()
			var before=b.camera.global_position
			for r in 5:
				b.advance_frame(1./60)
				await process_frame
			drift=b.camera.global_position.distance_to(before)
			b.toggle_play()
	verify(drift<.0002,"stationary paused POV")
	b.audio.reset()
	verify(shots>1960 and angles/shots>.987,"POV tracks opponent")
	verify(peak>.005 and abs_peak>.02 and actor.chains.callbacks>300,"spring response")
	verify(color_peak>.05,"visible marks")
	for d in b.dynamics:
		print("Drive ",d.id," peak ",d.motors.inertia_peak," impulses ",d.motors.fired," load ",d.steps.shift_peak)
		verify(d.motors.inertia_peak>.00001 and d.motors.fired>=2,"real impulse")
		var motor=d.motors
		print("Fall/rise frames ",falling_frames[d.id],"/",rising_frames[d.id]," tone ",weakest[d.id]," releases ",motor.released," recoveries ",motor.risen," on mat ",on_mat[d.id]," faults ",motor.faults," IK ",d.steps.ik_solves)
		verify(weakest[d.id]<.94 and motor.faults==0,"tone loss and finite physics")
		verify(motor.released==1 and motor.risen==1 and on_mat[d.id],"one fall, mat contact and recovery")
		verify(falling_frames[d.id]>60 and rising_frames[d.id]>40,"controller modes")
		verify(d.steps.ik_solves>600,"Kickback IK")
		verify(d.steps.shift_peak>.008,"weight transfer")
	print("Camera min ",minheight," paused drift ",drift," head in front ",angles,"/",shots," hair ",peak," abdomen ",abs_peak)
	hud.select_view(0)
	b.advance_frame(.016)
	verify(b.camera.get_cull_mask_value(2) and b.camera.get_cull_mask_value(3),"both models visible")
	verify(k.wear[0]==Vector3.ZERO,"clean rematch")
	hud.buttons.Training.pressed.emit()
	verify(b.practice and b.program.size()==22,"technique program")
	var visited={}
	for k2 in 2200:
		if not b.demo:break
		b.advance_frame(1./30.)
		if b.phase=="live":visited[b.moves.code]=1
		if k2%60==0:await process_frame
	verify(visited.size()==22 and b.phase=="ready","both fighters complete eleven drills")
	print("Techniques ",visited.size()," / 22")
	b.audio.result(0)
	verify(heard.has("swing") and heard.has("hit") and heard.keys().any(func(x):return x.begins_with("win")) and heard.keys().any(func(x):return x.begins_with("roo")),"audio triggers")
	b.audio.reset()
	await process_frame
	b.queue_free()
	await process_frame
	print("RINGSIDE — ",errors," errors")
	quit(1 if errors else 0)
