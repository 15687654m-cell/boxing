extends SceneTree
## Run with godot --headless --path . --script res://tests/check.gd from the project folder, with or without an import cache.
var errors = 0

func check(ok, what):
	if not ok:
		printerr("FAIL: ", what)
		errors += 1

func _initialize():
	run.call_deferred()

func run():
	var main_path = ProjectSettings.get_setting("application/run/main_scene")
	check(main_path == "res://scenes/Match.tscn" and FileAccess.file_exists(main_path), "main scene in scenes")
	for scene_file in ["scenes/fighters/Boxer.scn","scenes/fighters/Rocky.scn","scenes/arena/Ring.scn","scenes/audio/Samples.scn","scenes/audio/Ringside.scn"]:
		var dependencies = ResourceLoader.get_dependencies("res://"+scene_file)
		for path in dependencies:
			var resolved=path.split("::")[-1]
			check(ResourceLoader.exists(resolved),scene_file+" missing "+resolved)
	var b = load(main_path).instantiate()
	b.random_seed = 8675309
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled = false
	await process_frame
	check(b.phase=="ready","start phase")
	check(b.hud.HEAVY.has_char("Х".unicode_at(0)) and b.hud.BODY.has_char("Я".unicode_at(0)), "Russian fonts")
	for cue_name in b.audio.sounds:
		check(b.audio.sounds[cue_name] is AudioStreamWAV and b.audio.sounds[cue_name].get_length()>0,"sound "+cue_name)
	for i in 2:
		var actor = b.pair.get_child(i)
		for mesh in actor.get_children():
			if mesh is MeshInstance3D:
				var mat = mesh.get_active_material(0)
				if mat is ShaderMaterial:
					if mesh.name=="AnimeShortHair":
						check(mat.shader!=null and mat.get_shader_parameter("head_size") is Vector3,"procedural hair material")
					else:
						check(mat.get_shader_parameter("atlas") is Texture2D,"texture "+mesh.name)
				else:
					check(mat is StandardMaterial3D and mat.albedo_texture is Texture2D and mat.albedo_texture.get_width()>128,"texture "+mesh.name)
		var material = actor.get_node("LeftGlove/Leather").get_active_material(0)
		check(material is ShaderMaterial and material.get_shader_parameter("leather") != null,"glove material")
	check(b.hud.size.x>=1200,"UI covers the viewport")
	var atlas_widths={"Body":6144,"Outfit":8192,"Hair":4096,"Tongue":260}
	for part in atlas_widths:
		var section=b.secondary.get_node(part)
		check(section.get_blend_shape_count()==(13 if part=="Body" else 0),"motion channels "+part)
		check(section.skin==b.secondary.get_node("Body").skin and section.skin.get_bind_count()==289,"rig "+part)
		check(section.skeleton==NodePath("../Rigify") and section.mesh.surface_get_array_len(0)>100,"skinned geometry "+part)
		check(section.get_active_material(0).get_shader_parameter("atlas").get_width()==atlas_widths[part],"atlas "+part)
	check(b.secondary.get_node("Skeleton3D").get_bone_count()==15,"physics targets")
	var native=b.secondary.get_node("Rigify")
	check(native.get_bone_count()==289 and native.find_bone("DEF-Head")>=0,"Shiho Rigify")
	check(b.get_node("Formation/Rocky/Skeleton3D").get_bone_count()==114,"kangaroo rig")
	for i in 2:
		var actor=b.pair.get_child(i)
		var player=actor.get_node("AnimationPlayer")
		var skel=actor.get_node("Skeleton3D")
		check(player.get_animation_list().size()==44,"animation library")
		for k in b.Motion.BOOK:
			var info=b.Motion.BOOK[k]
			var anim=player.get_animation(k)
			check(abs(anim.length-info.duration)<.0001, "duration "+k)
			check(anim.get_track_count()==(skel.get_bone_count()+2)*3,"transform tracks "+k)
			player.play(k,0)
			player.advance(info.duration*.33)
			for j in skel.get_bone_count():
				var x=skel.get_bone_global_pose(j)
				check(x.is_finite() and x.basis.determinant()>.00000001,"invalid pose "+str(i)+" "+k+" "+str(j))
			var head=skel.get_bone_global_pose(2 if not i else 28).origin
			check(head.length()<3,"head bounds")
			if k.begins_with("H_") or k.begins_with("R_"):
				check(head.y>.86 and head.y<2.25,"head height "+k)
			check(actor.get_node("RightGlove").position.y>.025,"glove height "+k)
		print(actor.name, " — ",skel.get_bone_count()," joints, ",player.get_animation_list().size()," clips verified")
	b.reset_match()
	var first=b.secondary.get_node("RightGlove").position
	for n in 28: b.advance_frame(1.0/60)
	check(first.distance_to(b.secondary.get_node("RightGlove").position)>.006,"glove moves")
	b.toggle_play()
	for n in 65: b.advance_frame(1.0/60)
	check(b.phase=="live","opening bell")
	b.toggle_play()
	var stop=b.clip_time
	var clock=b.remaining
	for i in 9:
		b.hud.select_view(i)
		b.advance_frame(.05)
		check(b.camera.transform.is_finite(),"camera "+str(i))
	check(b.clip_time==stop and b.remaining==clock,"pause")
	check(b.get_node("Ring").visible and b.has_node("NewRing/CreedRooftop"),"rooftop ring")
	b.hud.toggle_hud()
	check(not b.hud.buttons.Camera.visible,"hide interface")
	b.hud.show_interface()
	b.hud.speed()
	check(b.active_speed==.5,"slow motion")
	b.hud.restart()
	check(b.phase=="ready" and b.active_speed==1,"reset")
	for mode in 3:
		b.max_rounds=[3,12,3][mode]
		b.round_seconds=[60,10,60][mode]
		b.damage_scale=[2.9,.55,1.0][mode]
		b.toggle_play()
		b.speed_index=4
		var count=0
		while b.phase!="end" and count<4500:
			if b.phase=="break" and b.phase_time<.1:b.motion_layer.skip_break()
			b.advance_frame(1.0/15)
			count+=1
			if count%60==0:
				if b.phase=="clinch":
					var roo=b.motion_layer.clinch.roo
					var t=b.phase_time
					var expected=lerpf(b.previous_gap,1.82,smoothstep(0.,.39,t))-1.05*b.motion_layer.lock
					if roo.style:
						var gap=roo.hips(1,t).x-roo.hips(0,t).x
						expected=lerpf(b.previous_gap,gap,smoothstep(0.,.31,t))
					check(absf(b.distance_between-expected)<.01 and b.distance_between>.60,"clinch spacing")
				elif b.combat.active:
					var minimum=.869 if b.combat.captured else .955
					if b.combat.pose_driver.grip_time>=0.:minimum=.64
					check(b.distance_between>=minimum-.001,"live spacing "+str(b.distance_between))
				else:check(b.distance_between>1.0,"exchange spacing")
				for d in b.dynamics:
					var centre=d.rig.global_transform*d.rig.get_bone_pose_position(d.hip)
					check(maxf(absf(centre.x),absf(centre.z))<3.19,"pelvis inside flexible ropes")
				await process_frame
		print("Match ",mode+1," — ",b.phase,", rounds ",b.wins,", hits ",b.hits,", KO ",b.knockout)
		check(b.phase=="end" and b.winner in [-1,0,1],"match result")
		check(b.hits[0]+b.hits[1]>0,"scoring")
		if not b.knockout:
			check(b.round_id==b.max_rounds and b.wins[0]+b.wins[1]<=b.max_rounds,"full distance")
			check(b.winner==(-1 if b.wins[0]==b.wins[1] else b.wins.find(b.wins.max())),"scorecards")
		if mode==1:check(b.round_id==12,"twelve rounds without an early points decision")
		b.toggle_play()
		check(b.phase=="intro" and b.wins==[0,0],"rematch")
		b.reset_match()
	b.queue_free()
	await process_frame
	print("CHECKS — ",errors," errors")
	quit(1 if errors else 0)
