extends RefCounted
const COLORS = ["ff962b","eb273b","3377ff","13c8a6","ac58ea","f95fa0","faf4dc","282938"]
const NAMES = ["Янтарь","Алый","Синий","Мята","Фиолетовый","Розовый","Белый","Графит"]
# Keep saved indices 0–7. The three following rows are shell / piping
# combinations, including the three distinct metallic finishes.
const ACCENTS = ["ed0908","ff6300","ecbf2b","a6ff00","00581b","0098ff","0012ff","5800e0","ff0046","fab3e0"]
const LABELS = ["Красный","Оранжевый","Жёлтый","Лайм","Зелёный","Голубой","Синий","Фиолетовый","Малиновый","Розовый"]
const GOLD = "e1b044"
const SWATCHES = [8,11,12,12]
var shells := COLORS.duplicate()
var names := NAMES.duplicate()
var trims := ["181928","fff6e6","e6f4ff","15232d","fde9c8","511c46","2b3045","f2bd51"]
var pair_loader = preload("res://src/equipment/luxvet.gd").new()

func make_palette():
	for row in 3:
		var light := row == 1
		var ground := "ffffff" if light else "000000"
		for k in ACCENTS.size():
			shells.append(ACCENTS[k] if row == 0 else ground)
			trims.append("ffffff" if row == 0 else ACCENTS[k])
			names.append(LABELS[k]+" / белый" if row == 0 else ("Белый / " if light else "Чёрный / ")+LABELS[k].to_lower())
		if row == 0:
			shells.append(GOLD)
			trims.append("ffffff")
			names.append("Золото / белый")
		else:
			shells.append_array([ground,ground])
			trims.append_array(["000000" if light else "ffffff",GOLD])
			names.append_array(["Белый / чёрный","Белый / золото"] if light else ["Чёрный / белый","Чёрный / золото"])

func corner_color(who: int) -> Color:
	var i: int = picks[who]
	return Color(trims[i] if i >= 19 else shells[i])

const KEY = "user://ringside_solo.cfg"
const NODE_RIGIFY := "Rigify"
const BONE_HEAD := "DEF-Head"
const NODE_BODY := "Body"
const NODE_OUTFIT := "Outfit"
const NODE_HAIR := "Hair"
const NODE_LASHES := "Lashes"
const NODE_GLOVE_L := "LeftGlove"
const NODE_GLOVE_R := "RightGlove"
const NODE_LEATHER := "Leather"
var quality=1
var motion_on=true
var boxer_kicks=true
var visible_cuts=true
var ringside_detail=true
var flush=[Vector3.ZERO,Vector3.ZERO]
var developed=[Vector3.ZERO,Vector3.ZERO]
var bruises=[[],[]]
var drip_clock=0.
# x is the nose, y/z the left and right brow. Intensity is independent of
# score and only changes on a confirmed contact with the head.
var cuts=Vector3.ZERO
var shown_cuts=Vector3.ZERO
var face_joint=-1
var face_bind=Transform3D.IDENTITY
var outfit = -1
var picks = [8,2]
var gloves = []
var game
var fallback_atlas: Texture2D
var fallback_leather: Texture2D
var score = .25
var surface = [[],[]]
var wear = [Vector3.ZERO,Vector3.ZERO]
var fresh = [0.,0.]
var side = [0,0]
var torso = [false,false]
var chest_marks=Vector2.ZERO
var chest_visible=Vector2.ZERO
var contact_local=[Vector3.INF,Vector3.INF]
var last_contacts=[Vector3.INF,Vector3.INF]
var fold = 0.
var damp = [0.,0.]
var volatile_run = false

func _init(bout):
	game = bout
	make_palette()
	pair_loader.find_pair()
	var skin=game.secondary.get_node(NODE_RIGIFY)
	face_joint=skin.find_bone(BONE_HEAD)
	face_bind=skin.get_bone_global_rest(face_joint).affine_inverse()
	volatile_run = DisplayServer.get_name()=="headless"
	var cfg=ConfigFile.new()
	if not volatile_run and cfg.load(KEY)==OK:
		load_settings(cfg)
	var rocky_shell = preload("res://src/equipment/rocky_glove.gd").new().create()
	for i in 2:
		var actor=game.pair.get_child(i)
		var actor_gloves=[]
		for side_index in 2:
			var arm: Node3D = actor.get_node([NODE_GLOVE_L,NODE_GLOVE_R][side_index])
			var leather_node := arm.get_node(NODE_LEATHER) as MeshInstance3D
			var glove := ShaderMaterial.new()
			if i == 1 or pair_loader.loaded:
				glove.shader=preload("res://shaders/glove_finish.gdshader")
				glove.set_shader_parameter("paired",i==0)
				if i == 1:
					leather_node.mesh = rocky_shell
					glove.set_shader_parameter("leather",_make_fallback_leather())
				else:
					leather_node.mesh = pair_loader.meshes[side_index]
					glove.set_shader_parameter("leather",pair_loader.masks[side_index])
					glove.set_shader_parameter("grain",pair_loader.grain)
					glove.set_shader_parameter("pores",pair_loader.rough)
			else:
				glove.shader=preload("res://shaders/leather.gdshader")
				var source: Material = leather_node.get_active_material(0)
				var leather_texture: Texture2D
				if source is ShaderMaterial:
					leather_texture = source.get_shader_parameter("leather") as Texture2D
				if not _is_valid_texture(leather_texture):
					leather_texture = _make_fallback_leather()
				glove.set_shader_parameter("leather",leather_texture)
			if arm.name == NODE_GLOVE_R:
				leather_node.mesh = preload("res://src/equipment/glove_mesh.gd").right_hand(leather_node.mesh)
			leather_node.material_override=glove
			actor_gloves.append(glove)
			var driver = game.dynamics[i].arms
			driver.fit_pair(leather_node,side_index,i==0 and pair_loader.loaded)
			_add_liner(arm,driver.cuff,i==1)
		gloves.append(actor_gloves)
		tint(i,picks[i],false)
		for mesh in actor.get_children():
			if not mesh is MeshInstance3D: continue
			if mesh.name==NODE_LASHES:continue
			# AnimeShortHair owns a dedicated untextured spatial shader. Do not
			# replace it with the skin/fabric shader or read BaseMaterial3D fields
			# from its ShaderMaterial.
			if mesh.name=="AnimeShortHair":continue
			var base: Material=mesh.get_active_material(0)
			var base_color := _material_albedo_color(base)
			var atlas := _material_albedo_texture(base)
			var mat=ShaderMaterial.new()
			mat.shader=preload("res://shaders/surface.gdshader")
			mat.set_shader_parameter("atlas",atlas)
			if i==0:
				mat.set_shader_parameter("athlete",true)
				mat.set_shader_parameter("fabric",mesh.name==NODE_OUTFIT)
				mat.set_shader_parameter("bare_torso",mesh.name==NODE_OUTFIT)
				mat.set_shader_parameter("bare_torso_cut",1.02)
				# The upper outfit is already clipped; also remove the lower bikini mesh.
				mat.set_shader_parameter("bare_lower",mesh.name==NODE_OUTFIT)
				mat.set_shader_parameter("bare_lower_cut",1.02)
				mat.set_shader_parameter("hair",mesh.name==NODE_HAIR)
				mat.set_shader_parameter("skin_surface",mesh.name==NODE_BODY)
			else:
				mat.set_shader_parameter("albedo",base_color)
				mat.set_shader_parameter("fur",true)
			mesh.material_override=mat
			surface[i].append([mesh,mat])
	set_outfit(outfit,false)
	game.audio.music_level=score
	game.capture_layer.influence=1. if motion_on else 0.


func _is_valid_texture(texture: Texture2D) -> bool:
	if texture == null:
		return false
	var dimensions := texture.get_size()
	return dimensions.x > 0.0 and dimensions.y > 0.0 and texture.get_rid().is_valid()

func _make_fallback_leather() -> Texture2D:
	if fallback_leather != null:
		return fallback_leather
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var grain := float((x * 13 + y * 7 + (x * y) % 5) % 7) * 0.004
			var seam := 0.012 if y % 8 == 0 else 0.0
			image.set_pixel(x, y, Color(0.36 + grain, 0.105 + grain * 0.35, 0.052 + seam, 1.0))
	fallback_leather = ImageTexture.create_from_image(image)
	return fallback_leather

func _material_albedo_color(material: Material) -> Color:
	if material is BaseMaterial3D:
		return (material as BaseMaterial3D).albedo_color
	if material is ShaderMaterial:
		var value=(material as ShaderMaterial).get_shader_parameter("albedo")
		if value is Color:
			return value
	return Color.WHITE

func _material_albedo_texture(material: Material) -> Texture2D:
	if material is BaseMaterial3D:
		var texture=(material as BaseMaterial3D).albedo_texture
		if texture != null:
			return texture
	if material is ShaderMaterial:
		var value=(material as ShaderMaterial).get_shader_parameter("atlas")
		if value is Texture2D:
			return value
	# surface.gdshader always samples atlas. Supply a real white texture when
	# the imported material has no texture instead of sending a null sampler.
	if fallback_atlas == null:
		var image=Image.create(1,1,false,Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		fallback_atlas=ImageTexture.create_from_image(image)
	return fallback_atlas

func _add_liner(parent: Node3D, cuff: float, roo: bool):
	# A short tapered wrap takes up the space between the wrist and the
	# inside of the unscaled cuff. It is carried by the same hand transform.
	var liner := MeshInstance3D.new()
	liner.name = "WristLiner"
	var wrap := CylinderMesh.new()
	wrap.top_radius = .025 if roo else .021
	wrap.bottom_radius = .021 if roo else .016
	wrap.height = .024
	wrap.radial_segments = 24
	liner.position.y = -cuff-(.029 if roo else .036)
	liner.mesh = wrap
	var cotton := StandardMaterial3D.new()
	cotton.albedo_color = Color("35343b")
	cotton.roughness = .93
	liner.material_override = cotton
	parent.add_child(liner)

# Preferences are independent of career progress and the current match.
func load_settings(cfg: ConfigFile):
	quality=clampi(int(cfg.get_value("look","quality",1)),0,2)
	boxer_kicks=bool(cfg.get_value("fight","boxer_kicks",true))
	motion_on=bool(cfg.get_value("look","motion",true))
	game.secondary.chest_response=clampf(float(cfg.get_value("look","tissue",game.secondary.chest_response)),0.,2.0)
	visible_cuts=bool(cfg.get_value("look","cuts",true))
	ringside_detail=bool(cfg.get_value("look","wear",true))
	outfit=clampi(int(cfg.get_value("look","outfit",-1)),-1,7)
	game.light_scale=clampf(float(cfg.get_value("look","light",1.)),.65,1.30)
	score=clampf(float(cfg.get_value("look","music",.25)),0.,1.)
	for i in 2: picks[i]=clampi(int(cfg.get_value("look","color%d"%i,picks[i])),0,shells.size()-1)
	game.reaction_strength=clampf(float(cfg.get_value("fight","impact",game.reaction_strength)),0.,1.35)
	game.audio.muted=bool(cfg.get_value("audio","muted",false))
	game.audio.voice_level=clampf(float(cfg.get_value("audio","breathing",.52)),0.,1.)
	game.audio.change_reactions(clampf(float(cfg.get_value("audio","reactions",.86)),0.,1.))
	game.audio.music_level=score

func settings_file() -> ConfigFile:
	var cfg=ConfigFile.new()
	cfg.set_value("fight","impact",game.reaction_strength)
	cfg.set_value("audio","muted",game.audio.muted)
	cfg.set_value("audio","breathing",game.audio.voice_level)
	cfg.set_value("audio","reactions",game.audio.reaction_level)
	cfg.set_value("look","quality",quality)
	cfg.set_value("look","motion",motion_on)
	cfg.set_value("fight","boxer_kicks",boxer_kicks)
	cfg.set_value("look","tissue",game.secondary.chest_response)
	cfg.set_value("look","cuts",visible_cuts)
	cfg.set_value("look","wear",ringside_detail)
	cfg.set_value("look","outfit",outfit)
	cfg.set_value("look","music",score)
	for i in 2:cfg.set_value("look","color%d"%i,picks[i])
	cfg.set_value("look","light",game.light_scale)
	return cfg

func save():
	if volatile_run:return
	var err=settings_file().save(KEY)
	if err!=OK and game.hud:
		game.hud.toast="Не удалось сохранить настройки"
		game.hud.toast_time=3.2

func tint(index,choice,store=true):
	if index not in [0,1] or choice < 0 or choice >= shells.size():return
	picks[index]=choice
	for glove in gloves[index]:
		glove.set_shader_parameter("tint",Color(shells[choice]))
		glove.set_shader_parameter("trim",Color(trims[choice]))
		glove.set_shader_parameter("metallic_shell",shells[choice]==GOLD)
		glove.set_shader_parameter("metallic_trim",trims[choice]==GOLD)
	if store:save()

func set_outfit(choice,store=true):
	outfit=choice
	for e in surface[0]:
		e[1].set_shader_parameter("custom_color",choice>=0)
		e[1].set_shader_parameter("team_color",Color(COLORS[choice]) if choice>=0 else Color.WHITE)
	if store:save()

func clear():
	flush.fill(Vector3.ZERO)
	developed.fill(Vector3.ZERO)
	bruises=[[],[]]
	drip_clock=0.
	cuts=Vector3.ZERO
	shown_cuts=Vector3.ZERO
	game.secondary.get_node(NODE_BODY).material_override.set_shader_parameter("marks",Vector3.ZERO)
	contact_local.fill(Vector3.INF)
	wear=[Vector3.ZERO,Vector3.ZERO]
	fresh=[0.,0.]
	damp=[0.,0.]
	fold=0.
	chest_marks=Vector2.ZERO
	chest_visible=Vector2.ZERO
	last_contacts=[Vector3.INF,Vector3.INF]

func hit(i,kind,hand,damage,at=Vector3.INF,skin_bone=-1):
	var d=game.dynamics[i]
	var joint=skin_bone if skin_bone>=0 and skin_bone<d.rig.get_bone_count() else ((5 if i else 1) if kind=="body" else d.skull)
	var frame=d.rig.global_transform*d.rig.get_bone_global_pose(joint)
	contact_local[i]=frame.affine_inverse()*at if at.is_finite() else Vector3.INF
	var force=clampf(damage/7.,.38,1.30)
	fresh[i]=minf(force,1.2)
	torso[i]=kind=="body"
	side[i]=0 if hand<0 else 1
	if not torso[i] and contact_local[i].is_finite() and absf(contact_local[i].x)>.017:
		side[i]=int(contact_local[i].x>0.)
	var region=2 if torso[i] else side[i]
	flush[i][region]=minf(1.,flush[i][region]+force*.72)
	# Keep several hit centres in the receiving bone's space. Repeated blows
	# deepen the same bruise. A distant contact starts its own patch.
	if contact_local[i].is_finite():
		var found=false
		for patch in bruises[i]:
			if patch.bone==joint and patch.where.distance_squared_to(contact_local[i])<.0019:
				patch.amount=minf(1.,patch.amount+.38*force)
				patch.age=maxf(patch.age,.65)
				found=true
				break
		if not found:
			if bruises[i].size()>=8:bruises[i].pop_front()
			bruises[i].append({"bone":joint,"where":contact_local[i],"age":0.,"amount":.46*force})
	wear[i][region]=minf(1.,wear[i][region]+force*.26)
	if i==0:
		if not torso[i] and damage>=4.65:
			var p=contact_local[0]
			var wide=kind in ["hook","overhand"] or (p.is_finite() and absf(p.x)>.056)
			var left=p.x<0. if p.is_finite() else hand<0
			var channel=(1 if left else 2) if wide else 0
			cuts[channel]=minf(1.,cuts[channel]+clampf((damage-3.1)*.177,.30,.68))
		fold=maxf(fold,minf(1.,force))
		if torso[i]:
			# One glove can land on either side as the defender leans away.
			# Use the last displayed position, not the raw track being advanced now.
			var point=contact_local[i] if contact_local[i].is_finite() else last_contacts[side[i]]
			if point.is_finite() and point.z>.02 and point.z<.29 and absf(point.x)<.19 and absf(point.y-.30)<.18:
				side[i]=0 if point.distance_squared_to(Vector3(-.118,.239,.147))<point.distance_squared_to(Vector3(.118,.239,.147)) else 1
			var h=side[i]
			chest_marks[h]=minf(1.,chest_marks[h]+.61*force)

func v4(p,amp):return Vector4(p.x,p.y,p.z,amp)

func face_marks(dt):
	var mat=game.secondary.get_node(NODE_BODY).material_override
	if game.phase=="break" and game.motion_layer.poses.seating>.78:
		cuts.x=move_toward(cuts.x,0.,dt*.23)
		cuts.y=move_toward(cuts.y,0.,dt*.032)
		cuts.z=move_toward(cuts.z,0.,dt*.032)
	shown_cuts=shown_cuts.lerp(cuts,1.-exp(-3.45*dt))
	if not ringside_detail and (not visible_cuts or shown_cuts.length_squared()<.00001):
		mat.set_shader_parameter("marks",Vector3.ZERO)
		return
	var rig=game.secondary.get_node(NODE_RIGIFY)
	var pose=rig.global_transform*rig.get_bone_global_pose(face_joint)*face_bind
	mat.set_shader_parameter("head_to_rest",pose.affine_inverse())
	mat.set_shader_parameter("marks",shown_cuts if visible_cuts else Vector3.ZERO)

func update(dt):
	face_marks(dt)
	if game.phase not in ["ready","end"]:drip_clock+=dt
	game.capture_layer.influence=move_toward(game.capture_layer.influence,1. if motion_on else 0.,dt*4.)
	fold*=exp(-5.4*dt)
	chest_visible=chest_visible.lerp(chest_marks,1.-exp(-1.85*dt))
	for i in 2:
		fresh[i]*=exp(-16.*dt)
		if game.phase=="break":damp[i]=maxf(.0,damp[i]-dt*.019)
		if game.phase in ["live","down","clinch"]:
			damp[i]=clampf(damp[i]+dt*(.009+.00028*(100.-game.stamina[i])),0.,1.)
		var d=game.dynamics[i]
		var rig=d.rig
		flush[i]*=exp(-.30*dt)
		developed[i]=developed[i].lerp(wear[i],1.-exp(-.72*dt))
		var head=rig.global_transform*rig.get_bone_global_pose(d.skull)
		var body=rig.global_transform*rig.get_bone_global_pose(1 if i==0 else 5)
		var marks_local=[]
		for k in 8:marks_local.append(Vector4.ZERO)
		for k in mini(bruises[i].size(),8):
			var patch=bruises[i][k]
			patch.age+=dt
			var patch_transform=rig.global_transform*rig.get_bone_global_pose(patch.bone)
			var level=patch.amount*smoothstep(.04,1.73,patch.age)
			marks_local[k]=v4(patch_transform*patch.where,level)
		var shade=(developed[i]*1.18+flush[i]*.32).clamp(Vector3.ZERO,Vector3.ONE) if ringside_detail else wear[i]
		var cheek=[head*Vector3(-.045,-.045,.090),head*Vector3(.045,-.045,.090)]
		var belly=body*Vector3(0,.098,.086) if i==0 else body.origin
		var rib=belly+body.basis.y*.041
		if i:cheek=[head*Vector3(-.047,.048,.118),head*Vector3(.047,.048,.118)]
		var punch=rib if torso[i] else cheek[side[i]]
		# Centers and tilt follow the actual upper body, including a roll on the mat.
		if not i and dt>0.:
			var inv=body.affine_inverse()
			for hand in 2:
				var glove=game.dynamics[1].hands[hand]
				last_contacts[hand]=inv*(glove.global_position+glove.global_basis.y*.060)
		var left=body*Vector3(-.118,.239,.147)
		var right=body*Vector3(.118,.239,.147)
		if not i:
			left+=body.basis*game.secondary.soft[0]
			right+=body.basis*game.secondary.soft[1]
		if torso[i] and not i:
			punch=rib.lerp(left if side[i]==0 else right,.68)
		if contact_local[i].is_finite():punch=(body if torso[i] else head)*contact_local[i]
		for entry in surface[i]:
			# Hidden Boxer meshes still supply the skin and outfit parameters.
			if not entry[0].visible and entry[0].name not in [NODE_BODY, NODE_OUTFIT]:continue
			var mat=entry[1]
			mat.set_shader_parameter("spot",v4(punch,fresh[i]))
			mat.set_shader_parameter("omit",v4(head.origin+head.basis.z*(.106 if i else .0),(.239 if i else .137) if game.camera.mode==7+i else 0.))
			mat.set_shader_parameter("cheek_l",v4(cheek[0],shade.x))
			mat.set_shader_parameter("cheek_r",v4(cheek[1],shade.y))
			mat.set_shader_parameter("ribs",v4(rib,shade.z))
			mat.set_shader_parameter("ringside_detail",ringside_detail)
			mat.set_shader_parameter("sweat",damp[i])
			if ringside_detail:
				mat.set_shader_parameter("contact_a",marks_local[0])
				mat.set_shader_parameter("contact_b",marks_local[1])
				mat.set_shader_parameter("contact_c",marks_local[2])
				mat.set_shader_parameter("contact_d",marks_local[3])
				mat.set_shader_parameter("contact_e",marks_local[4])
				mat.set_shader_parameter("contact_f",marks_local[5])
				mat.set_shader_parameter("contact_g",marks_local[6])
				mat.set_shader_parameter("contact_h",marks_local[7])
				mat.set_shader_parameter("drip_clock",drip_clock)
			if i:continue
			mat.set_shader_parameter("chest_l",v4(left,chest_visible.x))
			mat.set_shader_parameter("chest_r",v4(right,chest_visible.y))
			mat.set_shader_parameter("strain",minf(1.,fold+absf(game.secondary.abs_shift)*.46))
			mat.set_shader_parameter("abdomen",game.secondary.abs_shift*game.secondary.chest_response)
			mat.set_shader_parameter("tissue_offset",body.basis*game.secondary.abdominal_motion)
			mat.set_shader_parameter("belly",belly)
			mat.set_shader_parameter("up_axis",body.basis.y.normalized())
