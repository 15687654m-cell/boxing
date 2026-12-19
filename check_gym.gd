extends SceneTree
var errors=0

func verify(ok,label):
	if not ok:
		if errors<10:printerr("FAIL ",label)
		errors+=1

func _initialize():
	run.call_deferred()

func run():
	var game=load("res://Match.tscn").instantiate()
	game.random_seed=9
	root.add_child(game)
	game.set_process(false)
	game.audio.enabled=false
	await process_frame
	var kit=game.kit
	var h=game.hud
	var c=game.camera
	var ring=game.get_node("Ring")
	verify(ring.visible and ring.has_node("Hall") and ring.has_node("Windows") and ring.has_node("Roof") and ring.has_node("Floor"),"enclosed empty gym")
	var tri=0
	for part in ["Platform","Corners","Ropes0","Ropes1","Ropes2","Ropes3"]:
		var o=ring.get_node(part)
		tri+=o.mesh.surface_get_array_index_len(0)/3
		var m=o.get_active_material(0)
		verify(m.albedo_texture.get_width()==2048 and m.normal_texture.get_width()==2048 and m.roughness_texture.get_width()==1024,"material maps")
	verify(tri==10224,"complete ring")
	for i in 4:
		c.position=Vector3.FORWARD.rotated(Vector3.UP,i*PI/2)*4.0
		c.walls(game)
		for j in 4:
			verify((ring.get_node("Ropes"+str(j)).cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)==(i==j),"rope occlusion")
	c.position=Vector3.UP
	c.walls(game)
	for j in 4:
		verify(ring.get_node("Ropes"+str(j)).cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED,"visible ropes")
	verify(kit.chosen==1 and game.fighters[0]=="Мира","default")
	h.toggle_kit()
	h.buttons.Dye2_3.pressed.emit()
	h.buttons.Dye0_2.pressed.emit()
	var player=game.secondary.get_node("AnimationPlayer")
	var bones=game.secondary.get_node("Skeleton3D")
	var sections=[]
	for i in [1,2,0]:
		h.buttons["Boxer"+str(i)].pressed.emit()
		verify(kit.chosen==i and c.names[5]==kit.BOXERS[i] and h.buttons.View7.text.ends_with(kit.GENITIVE[i]),"model and UI")
		verify(game.secondary.get_node("AnimationPlayer")==player and game.secondary.get_node("Skeleton3D")==bones,"shared rig")
		var count=0
		for key in ["Face","Body"]:
			var part=game.secondary.get_node(key)
			var mat=part.material_override
			verify(part.get_blend_shape_count()==10 and part.skin.get_bind_count()==15,"shape keys and binds")
			verify(mat.get_shader_parameter("fighter_style")==i,"style")
			verify(mat.get_shader_parameter("team_color")==Color(kit.COLORS[3]) and kit.picks[0]==2,"palette retained")
			var arr=part.mesh.surface_get_arrays(0)
			count+=arr[Mesh.ARRAY_INDEX].size()/3
			var w=arr[Mesh.ARRAY_WEIGHTS]
			var id=arr[Mesh.ARRAY_BONES]
			for j in range(0,w.size(),4):
				verify(absf(w[j]+w[j+1]+w[j+2]+w[j+3]-1.)<.001,"normalized weights")
				for k in 4:verify(id[j+k]>=0 and id[j+k]<15,"bone index")
		sections.append(count)
		print(kit.BOXERS[i]," ",count," triangles")
	verify(sections[0]>sections[1] and sections[1]>100000 and sections[2]==146711,"three silhouettes")
	h.close_panels()
	game.toggle_play()
	for j in 120:game._process(1./60)
	var rem=game.remaining
	var now=game.current
	var pose=bones.get_bone_global_pose(1)
	h.buttons.Fighter.pressed.emit()
	verify(kit.chosen==1 and game.current==now and rem==game.remaining and bones.get_bone_global_pose(1)==pose,"instant in-place switch")
	for i in 9:
		h.select_view(i)
		for j in 6:game._process(1./60)
		verify(c.global_transform.is_finite(),"camera")
	print("GYM — ",errors," errors")
	game.queue_free()
	await process_frame
	quit(1 if errors else 0)
