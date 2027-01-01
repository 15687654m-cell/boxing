extends SceneTree
var errors=0

func verify(ok,label):
	if not ok:
		if errors<10:printerr("FAIL ",label)
		errors+=1

func _initialize():
	run.call_deferred()

func run():
	var game=load("res://scenes/Match.tscn").instantiate()
	game.random_seed=9
	root.add_child(game)
	game.use_manual_clock()
	game.audio.enabled=false
	await process_frame
	var kit=game.kit
	var h=game.hud
	var c=game.camera
	var ring=game.get_node("Ring")
	verify(ring.visible and not ring.get_node("Hall").visible and game.has_node("NewRing/CreedRooftop"),"rooftop replaces gym")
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
	verify(game.fighters==["Шихо","Рокки"] and not h.buttons.has("Fighter"),"single pairing")
	var actor=game.secondary
	var sk=actor.get_node("Rigify")
	var body=actor.get_node("Body")
	var fabric=actor.get_node("Outfit").material_override
	verify(kit.outfit==-1 and not fabric.get_shader_parameter("custom_color"),"original colors")
	h.toggle_kit()
	kit.set_outfit(3,false)
	h.buttons.Dye1_3.pressed.emit()
	h.buttons.Dye0_2.pressed.emit()
	verify(kit.picks==[2,3] and kit.outfit==3 and fabric.get_shader_parameter("custom_color"),"palette")
	kit.set_outfit(-1,false)
	verify(kit.picks[0]==2 and kit.outfit==-1 and not fabric.get_shader_parameter("custom_color"),"reset only clothing")
	h.close_panels()
	verify(sk.get_bone_count()==289 and actor.keys.size()==13,"original skin and face")
	game.toggle_play()
	var worst=0.
	var poses=0
	for j in 145:
		game.advance_frame(1./60)
		for i in 2:
			var joint=sk.find_bone("DEF-"+("Left" if i else "Right")+" wrist")
			var glove=game.dynamics[0].hands[i]
			var target=glove.position-glove.basis.y.normalized()*.098
			worst=maxf(worst,target.distance_to(sk.transform*sk.get_bone_global_pose(joint).origin))
		if j%8==0:
			for n in sk.get_bone_count():
				verify(sk.get_bone_global_pose(n).is_finite(),"finite skeleton")
				poses+=1
	print(poses," joint samples, maximum wrist error ",worst*1000.," mm")
	verify(worst<.0005,"wrists and cuffs")
	game.register_contact([.0,"hit",1,5.0,"body",-1])
	game.advance_frame(1./60)
	var channel=actor.keys["KK Eyes_squeeze_cl"]
	var squint=body.get_blend_shape_value(channel)
	verify(squint>.1 and body.get_blend_shape_value(actor.keys["KK Eyebrows_angry_op"])>.1,"facial reaction")
	var hold=sk.get_bone_global_pose(sk.find_bone("DEF-Head"))
	game.toggle_play()
	for j in 8:game.advance_frame(1./60)
	verify(hold==sk.get_bone_global_pose(sk.find_bone("DEF-Head")) and squint==body.get_blend_shape_value(channel),"pause freezes face and rig")
	game.toggle_play()
	game.reset_match()
	game.preview_victory()
	for j in 45:game.advance_frame(1./60)
	verify(body.get_blend_shape_value(actor.keys["KK Mouth_smile_op"])>.4,"win expression")
	game.reset_match()
	game.toggle_play()
	for i in 9:
		h.select_view(i)
		for j in 6:game.advance_frame(1./60)
		verify(c.global_transform.is_finite(),"camera")
	print("GYM — ",errors," errors")
	game.queue_free()
	await process_frame
	quit(1 if errors else 0)
