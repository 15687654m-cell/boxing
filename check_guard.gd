extends SceneTree
## Regression coverage for close-up hair, Jolt filters, sound routing and scorecards.
var b
var failures=0
var heard=[]
var samples=0
var short_hair

func _initialize():run.call_deferred()

func verify(ok:bool,label:String):
	if ok:return
	if failures<12:printerr("FAIL ",label)
	failures+=1

func cards():
	verify(b.max_rounds==12,"regulation limit")
	b.max_rounds=16
	verify(b.max_rounds==12,"hard limit")
	for prior in [[8,3],[5,6],[5,5]]:
		b.reset_match()
		b.start_round()
		b.state("live")
		b.wins=prior.duplicate()
		b.cards=[110-prior[1],110-prior[0]]
		b.round_id=12
		if prior[0]==8:b.health[0]-=5.
		if prior[1]==6:b.health[1]-=5.
		b.decide()
		verify(b.phase=="end" and not b.knockout,"points after final bell")
		verify(b.winner==(0 if prior[0]==8 else -1),"overall score or draw")
		for n in 10:b.advance_frame(1./60.)
		if b.winner<0:verify(b.secondary.loss<.1 and b.secondary.smile<.1,"neutral draw")
	b.reset_match()
	b.start_round()
	b.state("live")
	b.round_id=11
	b.wins=[8,2]
	b.decide()
	verify(b.phase=="break" and b.wins==[8,2] and b.winner==-1,"no gifted round or early win")
	b.reset_match()

func effects():
	var a=b.audio
	a.enabled=true
	a.cue_started.connect(func(key,_volume,_pitch):heard.append(key))
	for k in ["pillow","leather","rooHit","rooMove"]:
		var count={"pillow":3,"leather":12,"rooHit":9,"rooMove":8}[k]
		for index in count:
			var wav=a.sounds[k+str(index)]
			verify(wav is AudioStreamWAV and wav.mix_rate==24000 and wav.get_length()>.05 and wav.get_length()<.55,"edited sample "+k)
	a.punch(6.,true,1,1.)
	verify(heard==["guard"],"block has no hit or grunt")
	for i in 2:
		var last=""
		for j in 28:
			heard.clear()
			a.punch(4. if j<14 else 7.,false,i,1.)
			verify(a.last_impact!=last and a.sounds.hit==a.sounds[a.last_impact],"different contact sounds")
			verify(a.last_impact.begins_with("pillow" if i else "leather"),"correct defender")
			verify(heard.size()==1+i and heard[0]=="hit","one impact per hit")
			if i:verify(heard.back().begins_with("rooHit"),"kangaroo reacts")
			last=a.last_impact
	a.change_reactions(0.)
	heard.clear()
	a.punch(6.,false,1,1.)
	verify(heard==["hit"],"muted reactions")
	a.change_reactions(.86)
	a.muted=true
	a.punch(6.,false,0,1.)
	verify(heard==["hit"],"master mute")
	a.muted=false
	a.enabled=false
	a.reset()

func check_pose():
	if short_hair:
		# The manual bout clock does not drive the runtime node.
		short_hair._process(1./15.)
		var skeleton=short_hair.rig
		var frame=skeleton.transform.orthonormalized()
		var expected=frame*skeleton.get_bone_global_pose(short_hair.head_index)*short_hair.hair_to_bone
		var actual=short_hair.hair_instance.transform
		verify(actual.is_finite() and actual.is_equal_approx(expected),"short hair follows head during motion")
		for key in short_hair.UNIFORMS:
			var offset=short_hair.hair_material.get_shader_parameter(key)
			verify(offset is Vector3 and offset.is_finite() and (actual.basis*offset).length()<.095,"short hair sway "+key)
		samples+=1
		return
	# These clearance limits are for the rigged long-hair fallback only.
	var driver=b.secondary.transfer
	var g=driver.hair_guard
	for j in g.back:
		var anchor=driver.rest[j].origin
		if anchor.y>1.39:continue
		var point=driver.rig.get_bone_global_pose(j).origin
		var local=(g.to_lower if anchor.y<1.09 else g.to_upper)*point
		verify(local.is_finite() and local.z<(-.139 if anchor.y<1.09 else -.079),"rear guide "+str([j,local]))
	for j in g.front:
		if driver.rest[j].origin.y>1.34:continue
		var p=g.to_upper*driver.rig.get_bone_global_pose(j).origin
		verify(p.is_finite() and p.z>.056,"side guide "+str([j,p]))
	samples+=1

func run():
	b=load("res://Match.tscn").instantiate()
	b.random_seed=775
	root.add_child(b)
	b.use_manual_clock()
	await process_frame
	await process_frame
	var g=b.secondary.transfer.hair_guard
	if b.secondary.has_node("AnimeShortHair"):
		short_hair=b.secondary.get_node("AnimeHairRuntime")
		verify(short_hair.hair_instance.visible and not g.mesh.visible,"short hair replaces fallback mesh")
	else:
		verify(g.mesh.visible and not g.back.is_empty() and not g.front.is_empty() and not g.crown.is_empty(),"fallback guide groups")
	var a=g.mesh.mesh.surface_get_arrays(0)
	verify(a[Mesh.ARRAY_COLOR].size()==a[Mesh.ARRAY_VERTEX].size(),"strand mask")
	for i in 2:
		var rig=b.dynamics[i].motors
		var layer=32 if i else 8
		verify(rig.controller.self_collision and rig.bodies.size()==15,"articulated rig")
		for bone in rig.bodies:
			verify(bone.collision_layer==layer and bone.collision_mask==(16|layer),"floor and own bones only")
	effects()
	cards()
	b.toggle_demo()
	var falls=0
	var rest=0
	for k in 2900:
		b.advance_frame(1./60.)
		if not b.demo:break
		if k%4==0:check_pose()
		if b.phase=="down" and b.loser==0:falls+=1
		if b.phase=="break":rest+=1
	verify(falls>50 and rest>60 and samples>200,"coverage during falls and rest")
	print("Checked hair guides in ",samples," poses, ",falls," falling and ",rest," resting frames")
	b.queue_free()
	await process_frame
	print("GUARD — ",failures," errors")
	quit(1 if failures else 0)
