extends SceneTree
## Verifies the imported rooftop, animated NPCs, lighting, dynamic ropes and outfit.
const Routine = preload("res://src/arena/npc.gd")
const Chest = preload("res://src/fighters/rapi/rapi_chest_mesh.gd")
const Pressure = preload("res://src/fighters/rapi/rapi_pressure.gd")
const Contacts = preload("res://src/combat/contact_solver.gd")
var failures := 0

func verify(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func check_actor(slots: Node, slot_name: String, clips: Array) -> Routine:
	var actor := slots.get_node_or_null(slot_name + "/Character") as Node3D
	verify(actor != null, slot_name + " model loaded")
	if actor == null:
		return null
	var rigs := actor.find_children("*", "Skeleton3D", true, false)
	verify(rigs.size() == 1, slot_name + " has one skeleton")
	if rigs.size() == 1:
		var rig := rigs[0] as Skeleton3D
		for side in ["L", "R"]:
			var parent := rig.find_bone(side + "Hand")
			verify(parent >= 0, slot_name + " hand")
			for joint in ["Fingers", "Thumb"]:
				var index := rig.find_bone(side + joint)
				verify(index >= 0 and rig.get_bone_parent(index) == parent, slot_name + " " + side + joint)
			var tips := rig.find_bone(side + "FingerTips")
			verify(tips >= 0 and rig.get_bone_parent(tips) == rig.find_bone(side + "Fingers"), slot_name + " finger curl")
	var meshes := actor.find_children("*", "MeshInstance3D", true, false)
	verify(not meshes.is_empty() and actor.is_visible_in_tree(), slot_name + " has visible geometry")
	for part in meshes:
		verify(part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, slot_name + " skips shadow pass")
	var routine := actor.get_node_or_null("Routine") as Routine
	verify(routine != null and routine.player != null, slot_name + " has an animation controller")
	if routine == null or routine.player == null:
		return null
	for clip in clips:
		var animation: Animation = routine.player.get_animation(clip) if routine.player.has_animation(clip) else null
		verify(animation != null and animation.get_track_count() > 0, slot_name + " plays " + clip)
		if animation != null:
			var wrists := {}
			for track in animation.get_track_count():
				if animation.track_get_type(track) != Animation.TYPE_ROTATION_3D:
					continue
				var bone := String(animation.track_get_path(track).get_concatenated_subnames())
				if bone in ["LHand", "RHand"] and animation.track_get_key_count(track) > 1:
					wrists[bone] = true
			verify(wrists.size() == 2, slot_name + " animated wrists in " + clip)
	verify(routine.player.current_animation == clips[0], slot_name + " starts in its routine")
	return routine

func check_reactions(game, slots: Node) -> void:
	var bar := check_actor(slots, "Bartender", ["work", "watch", "shake", "cheer"])
	var guest := check_actor(slots, "LoungeSpectator", ["idle", "wow", "cheer"])
	if bar == null or guest == null:
		return
	game.use_manual_clock()
	game.audio.enabled = false
	game.start_round()
	game.state("live")
	game.register_contact([0.0, "guard", 1, 0.53, "hook", 1])
	game.register_contact([0.0, "hit", 1, 4.0, "jab", 1])
	verify(bar.player.current_animation == "work" and guest.player.current_animation == "idle", "block and jab leave routines alone")
	game.register_contact([0.0, "hit", 1, 7.23, "hook", 1])
	verify(bar.player.current_animation == "watch" and guest.player.current_animation == "wow", "heavy hit at normal damage scale")
	game.paused = true
	for npc in [bar, guest]:
		var before: float = npc.wait
		npc._process(4.0)
		verify(npc.player.speed_scale == 0.0 and npc.wait == before, "pause freezes animation and reaction timer")
	game.paused = false
	game.state("down")
	bar._process(0.0)
	guest._process(0.0)
	verify(bar.player.current_animation == "cheer" and guest.player.current_animation == "wow", "knockdown overrides cooldown")
	for phase in ["break", "end"]:
		game.state(phase)
		for npc in [bar, guest]:
			npc._process(0.0)
			verify(npc.player.current_animation == "cheer" and npc.player.speed_scale == 1.0, "cheer at " + phase)
			npc._process(2.6)
			verify(npc.player.current_animation != "cheer", "routine resumes after " + phase)

func check_mirror(pair: Array):
	var right: Array = pair[0].get_node("Leather").mesh.surface_get_arrays(0)
	var left: Array = pair[1].get_node("Leather").mesh.surface_get_arrays(0)
	var mirror := Vector3(-1,1,1)
	var points: PackedVector3Array = left[Mesh.ARRAY_VERTEX]
	verify(right[Mesh.ARRAY_VERTEX].size()==points.size(),"matching glove meshes")
	var error := 0.
	for i in points.size():
		var other: Vector3 = right[Mesh.ARRAY_VERTEX][i]
		error = maxf(error,other.distance_to(mirror*points[i]))
		var normal: Vector3 = right[Mesh.ARRAY_NORMAL][i]
		verify(normal.distance_to(mirror*left[Mesh.ARRAY_NORMAL][i]) < .001,"mirrored glove normals")
	verify(error < .0001,"right hand mirrors the left shell")
	var indices: PackedInt32Array = right[Mesh.ARRAY_INDEX]
	for i in range(0,indices.size(),3):
		for corner in 3:
			var source: int = i + (3-corner)%3
			var expected: int = left[Mesh.ARRAY_INDEX][source] if left[Mesh.ARRAY_INDEX]!=null else source
			verify(indices[i+corner]==expected,"outward glove winding")

func check_pairs(game) -> void:
	var kit = game.kit
	var initial = kit.picks.duplicate()
	for i in 2:
		var other = kit.picks[1-i]
		var options = game.hud.swatches[i]
		var samples := {}
		verify(options.size()==43,"eight original and 35 paired colours")
		for k in range(options.size()):
			if k < 8: continue
			options[k].pressed.emit()
			verify(kit.picks[i]==k and kit.picks[1-i]==other,"independent equipment")
			var ink := Color(kit.shells[k])
			var edge := Color(kit.trims[k])
			samples[ink.to_html()+edge.to_html()] = true
			for mat in kit.gloves[i]:
				verify(mat.get_shader_parameter("tint")==ink and mat.get_shader_parameter("trim")==edge,"both hands repainted")
		verify(samples.size()==35,"distinct two-tone finishes")
		kit.tint(i,initial[i],false)
		var pair = game.dynamics[i].hands
		if i or not kit.pair_loader.loaded:check_mirror(pair)
		for hand in pair:
			var shell = hand.get_node("Leather")
			var box: AABB = shell.mesh.get_aabb()
			var arms = game.dynamics[i].arms
			if i==0 and kit.pair_loader.loaded:
				var extents := Vector3(.074693,.138043,.100042)
				verify(box.size.distance_to(extents)<.00001,"FBX dimensions in metres")
				verify(absf(box.position.y+.036708)<.00001,"FBX joint at wrist")
				verify(absf(arms.front+arms.pad_radius-(box.end.y-arms.cuff))<.00001,"striking surface ends at knuckles")
				verify(absf(arms.band_rear-arms.band_radius-(box.position.y-arms.cuff))<.00001,"cuff collision ends at hem")
			else:
				var shaped: AABB = shell.transform*box
				var length_m := .17192 if i else .13805
				verify(absf(shaped.size.y-length_m)<.0001,"fitted shell length")
				verify(absf(shaped.end.y-arms.front-arms.pad_radius)<.00001,"fitted knuckle reach")
				verify(shaped.position.y < -arms.cuff-.025 and shaped.position.y > -arms.cuff-.04,"cuff covers wrist")
			verify(shell.mesh.surface_get_arrays(0)[0].size()==game.dynamics[i].arms.contact_points.size(),"floor samples match shell")
			if i or kit.pair_loader.loaded:
				verify(shell.material_override.get_shader_parameter("paired")==(not bool(i)),"correct glove shader")
		if i == 1:
			var data = pair[0].get_node("Leather").mesh.surface_get_arrays(0)
			verify(data[Mesh.ARRAY_COLOR] != null,"Rocky panel colours")
		elif kit.pair_loader.loaded:
			verify(kit.pair_loader.masks[0]!=kit.pair_loader.masks[1],"independent L/R masks")
			verify(kit.pair_loader.grain != null and kit.pair_loader.rough != null,"leather detail")
	game.hud.refresh_kit()

func check_fighter(game) -> void:
	var model = game.get_node_or_null("Rapi")
	verify(model != null and model.body != null and model.face != null, "Rapi loaded")
	if model == null or model.body == null or model.face == null:
		return
	var actor = game.secondary
	var rig = actor.get_node("RapiBodyRig")
	for key in ["Body", "Outfit", "Hair", "AnimeShortHair", "Tongue"]:
		verify(not actor.get_node(key).is_visible_in_tree(), "no duplicate mesh " + key)
	for key in ["LeftGlove", "RightGlove"]:
		verify(actor.get_node(key + "/Leather").is_visible_in_tree(), "visible glove " + key)
	for mesh in [model.body, model.face, model.outfit]:
		verify(mesh.is_visible_in_tree() and mesh.get_parent() == rig, "skin follows Rapi rig")
		for i in mesh.skin.get_bind_count():
			verify(rig.find_bone(mesh.skin.get_bind_name(i)) >= 0, "skin bone resolves")
	verify(model.face.get_blend_shape_count() == 8, "eight face expressions")
	verify(model.chains.size() == 3 and model.hair.get_bone_count() == 16 and model.hair.get_node("RapiHair").is_visible_in_tree(), "hair chain")
	verify(model.outfit.visible and model.outfit.skin == model.body.skin, "outfit starts on, same skeleton")
	verify(model.skin_mat is ShaderMaterial and model.face_mat is ShaderMaterial and model.fabric is StandardMaterial3D, "skin effects separate from fabric")
	verify(model.skin_mat.get_shader_parameter("albedo").is_equal_approx(Color(0.87,0.63,0.53)), "RAP3 skin")
	verify(model.fabric.albedo_color.is_equal_approx(Color(0.90,0.12,0.15)), "RAP3 outfit")
	game.hud.buttons.Kit.pressed.emit()
	verify(not game.hud.buttons.Outfit.disabled and game.hud.swatches.size() == 2, "only glove palettes")
	check_pairs(game)
	var unchanged = model.body.mesh
	game.hud.buttons.Outfit.pressed.emit()
	verify(model.skin_mat.get_shader_parameter("show_pigment") == true, "skin pigment enabled")
	verify(not model.outfit.visible and model.body.is_visible_in_tree() and model.body.mesh == unchanged, "only clothing hidden")
	for key in ["LeftGlove", "RightGlove"]:
		verify(actor.get_node(key + "/Leather").is_visible_in_tree(), "kept glove " + key)
	game.hud.buttons.Outfit.pressed.emit()
	verify(model.outfit.is_visible_in_tree() and model.skin_mat.get_shader_parameter("show_pigment") == false, "redress")
	game.hud.close_panels()
	for mode in [7, 0]:
		game.camera.choose(mode)
		game.camera.update_view(game, 0.1)
		verify(game.camera.get_cull_mask_value(2) == (mode != 7), "first-person head mask")
	var paused_before = game.paused
	game.paused = true
	var clock_before = model.clock
	model._process(0.1)
	verify(model.clock == clock_before, "facial animation pauses")
	game.paused = paused_before
	print("RAPI — ",model.body.skin.get_bind_count()," binds, ",model.face.get_blend_shape_count()," expressions")

func palm(actor) -> Vector3:
	var h: Transform3D = actor.get_bone_pose(5)
	return h*actor.palm_offset

func check_bar(game):
	var bar = game.bar_service
	for actor in [bar.sleeper, bar.server]:
		verify(actor.get_bone_count() == 17 and actor.get_node("Character").mesh.get_surface_count() >= 6, "bar guest rig and materials")
	var home = bar.bottle.position
	for actor in [bar.sleeper,bar.server]:
		verify(actor.find_bone("FingersL") == 15 and actor.find_bone("FingerTipsL") == 16,"grip binds")
		verify(actor.get_bone_pose_rotation(5).angle_to(actor.get_bone_pose_rotation(16)) < .001,"relaxed fingers")
	var worst := 0.
	for frame in range(11,290):
		var t := frame/30.
		bar.clock = 11.+t
		bar.sleep_pose()
		if t >= 1.52 and t < 5.25:
			var point: Vector3 = bar.bottle.transform*bar.HANDLE
			var wrist: Quaternion = bar.sleeper.get_bone_pose_rotation(5)
			verify(wrist.angle_to(bar.sleeper.get_bone_pose_rotation(16)) > 1.4,"fingers close before lifting")
			worst = maxf(worst,palm(bar.sleeper).distance_to(point))
		bar.since_call = t
		bar.serve_pose()
		var stem: Vector3 = bar.server.transform.affine_inverse()*bar.cocktail.position
		worst = maxf(worst,palm(bar.server).distance_to(stem+bar.STEM))
	verify(worst < .002,"hand follows held bottle and glass to within 2 mm")
	bar.reset()
	bar.tick(14.4, "ready")
	verify(bar.bottle.position.distance_to(home) > 0.1 and bar.bottle.rotation.x < -1.5, "drink reaches mouth")
	bar.tick(5.5, "ready")
	verify(bar.bottle.position.is_equal_approx(home), "bottle returned")
	var chosen = 0
	for roll in 100:
		bar.begin_round(roll)
		chosen += int(bar.waiting)
	verify(chosen == 20, "exactly 20 of the 100 rolls request a cocktail")
	bar.begin_round(20)
	bar.tick(5.0, "live")
	verify(bar.since_call < 0 and not bar.delivered, "no service on miss")
	bar.begin_round(19)
	bar.tick(4.1, "live")
	verify(bar.guest.player.current_animation == "wow" and not bar.waiting, "spectator calls once")
	bar.tick(5.0, "live")
	verify(bar.server.position.distance_to(bar.HOME) > 2.0 and bar.cocktail.position.distance_to(bar.server.position) < 1.5, "carrying glass")
	bar.tick(5.0, "live")
	verify(bar.delivered and bar.cocktail.position.is_equal_approx(bar.TABLE), "cocktail served on table")
	bar.tick(12.0, "live")
	verify(bar.server.position.is_equal_approx(bar.HOME) and bar.cocktail.position.is_equal_approx(bar.TABLE), "server back at stool")
	bar.reset()
	verify(not bar.delivered and not bar.waiting and bar.since_call < 0, "reset service")
	print("BAR — two characters, sip, 20/100 calls, delivery and return")

func check_effects(game) -> void:
	var model = game.get_node("Rapi")
	game.use_manual_clock()
	game.reset_match()
	game.start_round()
	game.state("live")
	game.kit.visible_cuts = true
	game.kit.ringside_detail = true
	var d = game.dynamics[0]
	var point: Vector3 = d.rig.global_transform * d.rig.get_bone_pose(d.skull) * Vector3(-0.042, -0.035, 0.073)
	game.register_contact([0.0, "guard", 1, 6.0, "hook", -1], point)
	verify(game.kit.bruises[0].is_empty() and game.kit.cuts == Vector3.ZERO, "block leaves skin clear")
	game.register_contact([0.0, "hit", 1, 6.0, "hook", -1], point)
	for i in 120:
		game.kit.update(1.0/60.0)
	model.dress()
	verify(model.face_mat.get_shader_parameter("marks").length() > 0.1, "cut reaches Rapi face")
	for mat in [model.skin_mat, model.face_mat]:
		verify(mat.get_shader_parameter("sweat") > 0.0, "perspiration on Rapi")
		verify(mat.get_shader_parameter("contact_a").w > 0.2, "hit produces an attached bruise")
	game.kit.visible_cuts = false
	model.dress()
	verify(model.face_mat.get_shader_parameter("marks") == Vector3.ZERO, "hide cuts")
	game.kit.visible_cuts = true
	game.reset_match()
	game.kit.update(0.0)
	model.dress()
	verify(model.skin_mat.get_shader_parameter("sweat") == 0.0 and model.face_mat.get_shader_parameter("marks") == Vector3.ZERO and model.skin_mat.get_shader_parameter("contact_a").w == 0.0, "rematch clears wear")
	var saved: Array = model.chains[0].p.duplicate()
	game.paused = true
	model._process(0.05)
	verify(model.chains[0].p == saved, "hair stops during pause")
	game.paused = false
	print("RAPI SURFACE — block, hit, bruise, blood, sweat, pause and reset")

func check_chest(game) -> void:
	var model = game.get_node("Rapi")
	var point := Vector3(.069, 1.256, .154)
	var rest := Chest.sculpt(point)
	var front := Chest.sculpt(point, 1)
	var side := Chest.sculpt(point, 3)
	verify(rest.z > .17 and rest.y < point.y, "fuller, lower rest profile")
	verify(front.z < rest.z-.025 and front.x > rest.x, "front pressure spreads the surface")
	verify(side.x < rest.x and side.y > rest.y and side.z > rest.z, "side pressure gathers and lifts")
	verify(Chest.sculpt(point, 0) == rest and Chest.freedom(Vector3(.07,1.30,.037)) == 0.0, "opposite side and root stay anchored")
	# RAP3's first off-centre seam vertex under full bilateral compression.
	# Each pivot can carry this point about 34 mm towards the other side.
	var seam := Vector3(.0054, 1.243, .1377)
	var gathered := Chest.sculpt(seam, 2) + Chest.sculpt(seam, 3) - Chest.sculpt(seam)
	var inward := .034 * Chest.MOBILE_WEIGHT * Chest.freedom(seam) * (2.0*Chest.left_share(seam.x)-1.0)
	verify(gathered.x - inward > .001, "swimsuit bridge stays on its side of the centreline")
	for part in [model.body, model.outfit]:
		verify(part.get_blend_shape_count() == 4, "four pressure channels on " + str(part.name))
		var tip := 0.0
		for i in part.mesh.get_surface_count():
			var data: Array = part.mesh.surface_get_arrays(i)
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
			for j in vertices.size():
				if vertices[j].z < .15:
					continue
				tip = maxf(tip, vertices[j].z)
				var total := 0.0
				for k in 4:
					total += weights[4*j+k]
				verify(absf(total-1.0) < .0001, "normalized skin weights")
		verify(tip > .17 and tip < .18, "rest profile on loaded mesh")
	var identity := Transform3D.IDENTITY
	var pad := Pressure.CENTERS[0] + Vector3.BACK*.075
	var arm := Pressure.CENTERS[1] + Vector3.RIGHT*.075
	var capsules := [Contacts.Zone.new(pad, pad, .04, Contacts.STRIKE),
			Contacts.Zone.new(arm+Vector3.DOWN*.1, arm+Vector3.UP*.1, .04, Contacts.GUARD)]
	for hz in [30, 60, 144]:
		var response := Pressure.new()
		for frame in hz:
			response.advance(1.0/hz, identity, identity, capsules)
		var a := response.shape(0, Vector3.ZERO, 1.0)
		var b := response.shape(1, Vector3.ZERO, 1.0)
		verify(a.x > .95 and a.y < .01 and b.y > .95 and b.x < .01, "independent pressure at %d Hz" % hz)
		response.advance(1.0/hz, identity, identity, [])
		var release := response.shape(0, Vector3.ZERO, 1.0).x
		verify(release > .5 and release < a.x, "gradual release")
		for frame in hz:
			response.advance(1.0/hz, identity, identity, [])
		verify(response.load_by_side[0].length() < .001, "settles after release")
	var back := Transform3D(Basis(Vector3.RIGHT, -PI*.5), Vector3.UP)
	var forward := Transform3D(Basis(Vector3.RIGHT, PI*.5), Vector3.UP)
	var pressure = model.pressure
	pressure.reset()
	for i in 60:
		pressure.advance(1./60., back, identity, [])
	verify(pressure.shape(0, Vector3.ZERO, 1.0).x > .6 and pressure.shift(0, 1.0).x < 0.0, "supine spread")
	for i in 60:
		pressure.advance(1./60., forward, identity, [])
	verify(pressure.shift(0, 1.0).z > .015, "hangs forward under gravity")
	forward.origin.y = .14
	for i in 30:
		pressure.advance(1./60., forward, identity, [])
	verify(pressure.shape(0, Vector3.ZERO, 1.0).x > .95, "floor compresses the downward-facing surface")
	for i in 30:
		pressure.advance(1./60., identity, identity, capsules)
	game.paused = true
	model._process(.05)
	var frozen: float = model.body.get_blend_shape_value(0)
	game.advance_frame(.10)
	model._process(.05)
	verify(frozen > .3 and model.body.get_blend_shape_value(0) == frozen, "pause freezes pressure")
	game.hud.tissue_slider.value = 0.
	model._process(.05)
	for k in 4:
		verify(model.body.get_blend_shape_value(k) == 0.0 and model.outfit.get_blend_shape_value(k) == 0.0, "slider disables deformation")
	game.hud.tissue_slider.value = 150.
	model._process(.05)
	verify(model.body.get_blend_shape_value(0) == frozen, "restore the paused deformation")
	game.reset_match()
	verify(pressure.down == Vector3.DOWN and pressure.load_by_side[0] == Vector2.ZERO, "rematch clears pressure")
	print("RAPI PROFILE — rest, contact, release, gravity, pause and reset")

func check_rig_lengths(game):
	var model = game.get_node("Rapi")
	var rig = model.body_rig
	if not rig:
		verify(false, "Rapi rig required for length checks")
		return
	verify(rig.scale.is_equal_approx(Vector3.ONE) and rig.get_bone_count() == 35, "unscaled visual skeleton")
	game.use_manual_clock()
	game.reset_match()
	game.toggle_demo()
	# RAP3 binds are siblings. Measure the physical links explicitly.
	var chains := [["DEF-Hips", "DEF-Spine", "DEF-Chest", "DEF-Neck", "DEF-Head"]]
	for side in ["Left", "Right"]:
		var prefix: String = "DEF-" + side + " "
		for parts in [["arm", "elbow", "wrist"], ["leg", "knee", "ankle"]]:
			var chain := []
			for part in parts.slice(0, 2):
				for suffix in ["", ".001", ".002"]:
					chain.append(prefix + part + suffix)
			chain.append(prefix + parts[2])
			chains.append(chain)
	var links := []
	for chain in chains:
		for i in range(1, chain.size()):
			var a: int = rig.find_bone(chain[i-1])
			var b: int = rig.find_bone(chain[i])
			if a < 0 or b < 0:
				verify(false, "missing RAP3 bind")
				return
			links.append([a, b, rig.get_bone_rest(a).origin.distance_to(rig.get_bone_rest(b).origin)])
	verify(links.size() == 28, "checked all limb and trunk lengths")
	var max_drift := 0.0
	var max_scale := 0.0
	var max_cuff := 0.0
	var max_strand := 0.0
	var max_soft := 0.0
	var max_pressure := 0.0
	var max_contact := Vector2.ZERO
	var max_lag := 0.0
	var phases := {}
	var poses := 0
	for frame in range(960):
		game.advance_frame(1.0 / 30.0)
		if not game.demo:
			break
		model._process(1.0/30.0)
		var rib: Transform3D = model.moved("DEF-Chest")
		verify(rib.origin.distance_to(model._pressure_frame().origin) < .0001, "contact probes follow the corrected torso")
		for load_sample in model.pressure.load_by_side:
			max_contact = max_contact.max(load_sample)
		var total := 0.0
		for channel in 4:
			var value: float = model.body.get_blend_shape_value(channel)
			total += value
			verify(value >= 0.0 and value == model.outfit.get_blend_shape_value(channel), "synchronized pressure channels")
		max_pressure = maxf(max_pressure, total)
		verify(total <= 1.00001, "normalized deformation budget")
		var head: Transform3D = model.actor.get_global_transform_interpolated() * model.moved("DEF-Head")
		for strand in model.chains:
			for n in range(1, strand.p.size()):
				var length_error: float = strand.p[n].distance_to(strand.p[n-1]) - strand.rest[n].distance_to(strand.rest[n-1])
				max_strand = maxf(max_strand, absf(length_error))
				verify(strand.p[n].is_finite(), "finite hair")
			max_lag = maxf(max_lag, strand.p[-1].distance_to(head*strand.rest[-1]))
		for k in 2:
			var anchor := Vector3(-0.069 if k == 0 else 0.069, 1.256, 0.154)
			var moving: Transform3D = model.moved("RapiBustR" if k == 0 else "RapiBustL")
			max_soft = maxf(max_soft, (moving*anchor).distance_to(model.moved("DEF-Chest")*anchor))
		phases[game.phase] = true
		poses += 1
		for i in rig.get_bone_count():
			var pose: Transform3D = rig.get_bone_global_pose(i)
			verify(pose.is_finite(), "finite transform in " + game.phase)
			max_scale = maxf(max_scale, pose.basis.get_scale().distance_to(Vector3.ONE))
		for link in links:
			var actual: float = rig.get_bone_pose_position(link[0]).distance_to(rig.get_bone_pose_position(link[1]))
			max_drift = maxf(max_drift, absf(actual - link[2]))
		for side in ["Left", "Right"]:
			var glove: Transform3D = game.secondary.get_node(side + "Glove").transform
			var wrist: Vector3 = rig.get_bone_global_pose(rig.find_bone("DEF-" + side + " wrist")).origin
			max_cuff = maxf(max_cuff, wrist.distance_to(glove.origin - glove.basis.y.normalized()*0.098))
			if game.kit.pair_loader.loaded:
				var shell: Transform3D = glove * game.secondary.get_node(side+"Glove/Leather").transform
				verify(shell.basis.get_scale().abs().distance_to(Vector3.ONE)<.0001,"unscaled in motion")
				verify(wrist.distance_to(shell.origin)<.0001,"glove follows actual wrist")
	for phase in ["live", "clinch", "break", "down"]:
		verify(phases.has(phase), "sampled Rapi in " + phase)
	verify(max_drift < 0.00001 and max_scale < 0.00001, "no scaling or bone length changes")
	verify(max_cuff < 0.0005, "wrists stay in glove cuffs")
	verify(max_soft > 0.001 and max_soft < 0.05, "supported chest motion within range")
	verify(max_pressure > .01, "visible compression during the match")
	print("RAPI PRESSURE — peak combined weight ", max_pressure, " front / side contacts ", max_contact)
	verify(max_strand < 0.00001 and max_lag > 0.012, "hair responds without stretching")
	print("RAPI MOTION — max chest displacement ", max_soft, " hair length error ", max_strand, " tip response ", max_lag)
	print("LENGTHS poses=", poses, " max drift=", max_drift, " scale error=", max_scale, " cuff offset=", max_cuff)

func run() -> void:
	var packed := load("res://scenes/Match.tscn") as PackedScene
	verify(packed != null, "Match scene loads")
	if packed == null:
		quit(1)
		return

	var game = packed.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame

	var rooftop := game.get_node_or_null("NewRing/CreedRooftop")
	verify(rooftop != null, "Creed rooftop GLB instantiated")
	if rooftop != null:
		var meshes := rooftop.find_children("*", "MeshInstance3D", true, false)
		verify(not meshes.is_empty(), "rooftop contains visible mesh nodes")
		var shadow_casters := 0
		for item in meshes:
			var mesh := item as MeshInstance3D
			if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				shadow_casters += 1
		verify(shadow_casters > 0, "architectural meshes cast shadows")
		print("ROOFTOP MODEL — ", meshes.size(), " mesh nodes / ", shadow_casters, " shadow casters")
		var canvas := rooftop.find_child("S_ArenaRing_Canvas_197", true, false) as MeshInstance3D
		verify(canvas != null, "imported ring canvas exists")
		if canvas != null:
			var canvas_point := canvas.global_transform * Vector3(0.0, 1.0, 0.0)
			verify(absf(canvas_point.y) < 0.025, "ring canvas top remains aligned with world floor Y=0")
		for i in mini(meshes.size(), 24):
			var mesh := meshes[i] as MeshInstance3D
			print("  ", mesh.get_path(), " local AABB ", mesh.get_aabb())

	var old_ring := game.get_node_or_null("Ring")
	verify(old_ring != null, "legacy Ring.scn remains for dynamic ropes")
	if old_ring != null:
		for title in ["Corners", "Platform", "Floor", "Hall", "Windows", "Roof"]:
			var part := old_ring.get_node_or_null(title)
			verify(part != null, "legacy node exists: " + title)
			if part != null:
				verify(not part.visible, "legacy static part hidden: " + title)
		for side in 4:
			var rope := old_ring.get_node_or_null("Ropes%d" % side)
			verify(rope != null and rope.visible, "dynamic rope %d remains visible" % side)

	var npc_slots := game.get_node_or_null("NewRing/NPCSlots")
	verify(npc_slots != null, "NPC anchor container exists")
	if npc_slots != null:
		for slot_name in ["Bartender", "LoungeSpectator", "TableSpectator"]:
			var slot := npc_slots.get_node_or_null(slot_name) as Marker3D
			verify(slot != null, "NPC slot exists: " + slot_name)
			if slot != null:
				verify(slot.has_meta("asset_path"), "NPC slot has model path: " + slot_name)

	var world_env := game.get_node("World").environment as Environment
	verify(world_env.background_color.r < 0.1 and world_env.background_color.b < 0.2, "night environment is enabled")
	for quality in [2, 0, 1]:
		game.kit.quality = quality
		game.lighting.adjust(game)
		verify(game.get_node("Sun").shadow_enabled == (quality == 2), "directional shadows on ultra")
		verify(game.lighting.ring_spot.shadow_enabled == (quality > 0), "ring shadows above low")
		verify(game.lighting.fighter_lights[1].visible == (quality > 0), "second fighter light above low")
		verify(is_equal_approx(root.scaling_3d_scale, [0.77, 0.9, 1.0][quality]), "3D resolution matches quality")
		var active_lights := 0
		for light in game.lighting.interior_lights:
			if light.visible:
				active_lights += 1
		verify(active_lights == (6 if quality == 2 else 3), "interior light count matches quality")
		for disk in game.lighting.disks:
			verify(disk.visible, "contact shadows remain visible at every quality level")
	var visible_rig := game.secondary.get_node("Rigify") as Skeleton3D
	verify(visible_rig.scale.is_equal_approx(Vector3(0.96, 0.93, 0.96)), "legacy Shiho rig proportions unchanged")
	var contact_plane := game.get_node_or_null("ContactPlane") as StaticBody3D
	verify(contact_plane != null, "combat contact plane exists")
	if contact_plane != null:
		verify(absf(contact_plane.global_position.y) < 0.001, "combat contact plane remains at Y=0")
	var source_rig: Skeleton3D = game.dynamics[0].rig
	var right_foot := source_rig.global_transform * source_rig.get_bone_global_pose(5).origin
	var left_foot := source_rig.global_transform * source_rig.get_bone_global_pose(11).origin
	print("SHIHO FOOT ANKLES — ", right_foot.y, " / ", left_foot.y)
	verify(minf(right_foot.y, left_foot.y) > -0.05 and maxf(right_foot.y, left_foot.y) < 0.28, "Shiho ankle positions stay in the floor contact band")

	# Every generated surface shader must receive a real texture sampler,
	# even when an imported source material has no albedo texture.
	for actor_index in game.kit.surface.size():
		for entry in game.kit.surface[actor_index]:
			var surface_material := entry[1] as ShaderMaterial
			verify(surface_material != null, "surface material exists")
			if surface_material != null:
				verify(surface_material.get_shader_parameter("atlas") is Texture2D, "surface atlas texture is non-null")

	var generated_hair := game.secondary.get_node_or_null("AnimeShortHair") as MeshInstance3D
	verify(generated_hair != null, "runtime anime hair exists after kit initialization")
	if generated_hair != null:
		verify(generated_hair.material_override is ShaderMaterial, "runtime anime hair keeps its own shader material")

	var outfit := game.secondary.get_node_or_null("Outfit") as MeshInstance3D
	verify(outfit != null, "Shiho Outfit mesh exists")
	if outfit != null:
		var material := outfit.material_override as ShaderMaterial
		verify(material != null, "Shiho outfit uses surface shader")
		if material != null:
			verify(material.get_shader_parameter("bare_torso") == true, "upper outfit clipping enabled")
			verify(material.get_shader_parameter("bare_lower") == true, "lower outfit clipping enabled")
			verify(is_equal_approx(float(material.get_shader_parameter("bare_lower_cut")), 1.02), "lower clip threshold")

	check_fighter(game)
	if npc_slots != null:
		check_reactions(game, npc_slots)
	check_bar(game)
	check_effects(game)
	check_chest(game)
	check_rig_lengths(game)
	game.queue_free()
	await process_frame
	print("ROOFTOP / OUTFIT — ", failures, " errors")
	quit(1 if failures > 0 else 0)
