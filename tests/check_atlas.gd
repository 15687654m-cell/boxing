extends SceneTree
var errors=0
var b
func verify(ok,context):
	if ok:return
	if errors<10:printerr("FAIL ",context)
	errors+=1

func _initialize():go.call_deferred()

func go():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=654
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	var c=b.camera
	var m=b.motion_layer
	var d=b.dynamics[0]
	var r=b.dynamics[1]
	var tri=0
	for key in ["Body","Outfit","Hair","Tongue"]:
		var mesh=b.secondary.get_node(key).mesh
		var arr=mesh.surface_get_arrays(0)
		tri+=arr[Mesh.ARRAY_INDEX].size()/3
		var w=arr[Mesh.ARRAY_WEIGHTS]
		var ix=arr[Mesh.ARRAY_BONES]
		for k in range(0,w.size(),4):
			verify(absf(w[k]+w[k+1]+w[k+2]+w[k+3]-1.)<.001,"normalized skin")
			for j in 4:verify(ix[k+j]>=0 and ix[k+j]<289,"bone index")
	verify(tri==149050,"Shiho body, outfit, hair, tongue")
	print("Skin verified ",tri," triangles")
	b.toggle_play()
	b.toggle_play()
	var start=c.position
	b.hud.select_view(3)
	var before=c.basis
	c.drag(Vector2(170.,-30.))
	for k in 20:c.fly(.025,Vector3(.4,.6,-1.),false,b)
	verify(c.position.distance_to(start)>.6 and not c.basis.is_equal_approx(before),"fly, pitch, yaw")
	c.fly(.04,Vector3(1.,0.,0.),true,b)
	verify(c.velocity.length()>2.2 and b.paused and b.phase_time==0.,"fly on pause")
	b.hud.select_view(0)
	b.toggle_play()
	for i in 235:b.advance_frame(1./60.)
	verify(d.steps.lock_count>0 and r.steps.lock_count>0,"support on both sides")
	print("Support locks ",d.steps.lock_count," / ",r.steps.lock_count)
	var wins=[]
	for idx in 3:
		b.reset_match()
		b.preview_victory()
		var peak=0.
		var height=0.
		var peak_l=0.
		var old=d.hands[0].position
		var step=0.
		for k in 270:
			b.advance_frame(1./60.)
			peak=maxf(d.hands[0].position.y,peak)
			peak_l=maxf(d.hands[1].position.y,peak_l)
			height=maxf(height,d.rig.get_bone_pose_position(0).y)
			if k>1:step=maxf(step,old.distance_to(d.hands[0].position))
			old=d.hands[0].position
			verify(old.is_finite(),"victory movement")
		verify(b.victory_id==idx and b.phase=="end" and peak>1.55,"raised glove")
		verify(step<.115,"no jumps at victory loop boundary")
		wins.append(Vector3(peak,peak_l,height))
		print("Celebration ",idx," peaks ",wins.back()," max glove step ",step)
	verify(wins[0].distance_to(wins[1])>.10 and wins[2].distance_to(wins[1])>.10,"different poses")
	for i in 2:
		b.reset_match()
		b.toggle_play()
		for j in 40:b.advance_frame(1./60.)
		m.begin_clinch(i)
		b.health[1-i]=.1
		for j in 315:b.advance_frame(1./60.)
		verify(b.phase=="end" and b.knockout and b.winner==i and m.lock==0.,"inside knockout")
		verify(b.dynamics[1-i].rig.get_bone_pose_position(b.dynamics[1-i].hip).y<.51,"loser stays down")
		verify(m.poses.chair.visible and m.poses.seating==0. and m.rests==0,"fixed empty chair after KO")
	b.reset_match()
	b.toggle_play()
	b.round_id=b.max_rounds
	b.health=[80.,50.]
	b.decide()
	for i in 260:b.advance_frame(1./60.)
	verify(b.phase=="end" and not b.preview and b.winner==0,"points victory")
	print("ATLAS — ",errors," errors")
	b.queue_free()
	await process_frame
	quit(1 if errors else 0)
