extends RefCounted
const COLORS = ["ff962b","eb273b","3377ff","13c8a6","ac58ea","f95fa0","faf4dc","282938"]
const NAMES = ["Янтарь","Алый","Синий","Мята","Фиолетовый","Розовый","Белый","Графит"]
const BOXERS=["Рина","Мира","Вега"]
const GENITIVE=["Рины","Миры","Веги"]
const LOOKS=["Короткие рыжие волосы, спортивная форма","Высокий хвост, спортивное бикини","Светлое каре, спортивное бикини"]
var chosen=1
var base_mesh={}
var base_atlas
var models={
	"Body":preload("res://assets/MiraBody.res"),
	"Face":preload("res://assets/MiraFace.res")
}
var new_atlas=preload("res://assets/MiraColor.res")
const KEY = "user://gym.cfg"
var quality=1
var motion_on=true
var outfit = 0
var picks = [0,1]
var gloves = []
var game
var score = .25
var surface = [[],[]]
var wear = [Vector3.ZERO,Vector3.ZERO]
var fresh = [0.,0.]
var side = [0,0]
var torso = [false,false]
var chest_marks=Vector2.ZERO
var chest_visible=Vector2.ZERO
var last_contacts=[Vector3.INF,Vector3.INF]
var fold = 0.
var damp = [0.,0.]
var hit_age = 0.
var volatile_run = false

func _init(bout):
	game = bout
	volatile_run = DisplayServer.get_name()=="headless"
	var cfg=ConfigFile.new()
	if not volatile_run and cfg.load(KEY)==OK:
		chosen=clampi(int(cfg.get_value("look","boxer",1)),0,BOXERS.size()-1)
		quality=clampi(int(cfg.get_value("look","quality",1)),0,2)
		motion_on=bool(cfg.get_value("look","motion",true))
		outfit=clampi(int(cfg.get_value("look","outfit",0)),0,7)
		game.light_scale=clampf(float(cfg.get_value("look","light",1.)),.65,1.30)
		score=clampf(float(cfg.get_value("look","music",.25)),0.,1.)
		for i in 2: picks[i]=clampi(int(cfg.get_value("look","color%d"%i,i)),0,COLORS.size()-1)
	for i in 2:
		var actor=game.pair.get_child(i)
		var glove=ShaderMaterial.new()
		glove.shader=preload("res://leather.gdshader")
		glove.set_shader_parameter("leather",actor.get_node("RightGlove/Leather").get_active_material(0).get_shader_parameter("leather"))
		for arm in ["LeftGlove","RightGlove"]:
			actor.get_node(arm+"/Leather").material_override=glove
		gloves.append(glove)
		tint(i,picks[i],false)
		for mesh in actor.get_children():
			if not mesh is MeshInstance3D: continue
			if mesh.name=="Lashes":continue
			var base=mesh.get_active_material(0)
			var mat=ShaderMaterial.new()
			mat.shader=preload("res://surface.gdshader")
			if i==0:
				base_mesh[str(mesh.name)]=mesh.mesh
				base_atlas=base.get_shader_parameter("atlas")
				mat.set_shader_parameter("atlas",base_atlas)
				mat.set_shader_parameter("athlete",true)
			else:
				mat.set_shader_parameter("atlas",base.albedo_texture)
				mat.set_shader_parameter("albedo",base.albedo_color)
				mat.set_shader_parameter("fur",true)
			mesh.material_override=mat
			surface[i].append([mesh,mat])
	choose(chosen,false)
	set_outfit(outfit,false)
	game.audio.music_level=score
	game.capture_layer.influence=1. if motion_on else 0.

# Only replace skinned surfaces. The skeleton, gloves, pose, impacts and score stay alive.
func choose(index,store=true):
	chosen=clampi(index,0,BOXERS.size()-1)
	for entry in surface[0]:
		var part=entry[0]
		var key=str(part.name)
		if chosen==0:
			part.mesh=base_mesh[key]
		elif chosen==2 and key=="Face":
			part.mesh=base_mesh[key]
		else:
			part.mesh=models[key]
		entry[1].set_shader_parameter("atlas",base_atlas if chosen==0 else new_atlas)
		entry[1].set_shader_parameter("fighter_style",chosen)
	game.fighters[0]=BOXERS[chosen]
	game.camera.names[5]=BOXERS[chosen]
	game.camera.names[7]="Глазами "+GENITIVE[chosen]
	if store:save()

func save():
	if volatile_run:return
	var cfg=ConfigFile.new()
	cfg.set_value("look","boxer",chosen)
	cfg.set_value("look","quality",quality)
	cfg.set_value("look","motion",motion_on)
	cfg.set_value("look","outfit",outfit)
	cfg.set_value("look","music",score)
	for i in 2:cfg.set_value("look","color%d"%i,picks[i])
	cfg.set_value("look","light",game.light_scale)
	cfg.save(KEY)

func tint(index,choice,store=true):
	picks[index]=choice
	gloves[index].set_shader_parameter("tint",Color(COLORS[choice]))
	if store:save()

func set_outfit(choice,store=true):
	outfit=choice
	for e in surface[0]:e[1].set_shader_parameter("team_color",Color(COLORS[choice]))
	if store:save()

func clear():
	wear=[Vector3.ZERO,Vector3.ZERO]
	fresh=[0.,0.]
	damp=[0.,0.]
	fold=0.
	chest_marks=Vector2.ZERO
	chest_visible=Vector2.ZERO
	last_contacts=[Vector3.INF,Vector3.INF]

func hit(i,kind,hand,damage):
	var force=clampf(damage/7.,.38,1.30)
	fresh[i]=minf(force,1.2)
	torso[i]=kind=="body"
	side[i]=0 if hand<0 else 1
	var region=2 if torso[i] else side[i]
	wear[i][region]=minf(1.,wear[i][region]+force*.26)
	if i==0:
		fold=maxf(fold,minf(1.,force))
		if torso[i]:
			# One glove can land on either side as the defender leans away.
			# Use the last displayed position, not the raw track being advanced now.
			var point=last_contacts[side[i]]
			if point.is_finite() and point.z>.02 and point.z<.29 and absf(point.x)<.19 and absf(point.y-.30)<.18:
				side[i]=0 if point.distance_squared_to(Vector3(-.044,.344,.147))<point.distance_squared_to(Vector3(.046,.338,.15)) else 1
			var h=side[i]
			chest_marks[h]=minf(1.,chest_marks[h]+.61*force)

func v4(p,amp):return Vector4(p.x,p.y,p.z,amp)

func update(dt):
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
		var head=rig.global_transform*rig.get_bone_global_pose(d.skull)
		var body=rig.global_transform*rig.get_bone_global_pose(1 if i==0 else 5)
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
		var left=body*Vector3(-.044,.344,.147)
		var right=body*Vector3(.046,.338,.15)
		if torso[i] and not i:
			punch=rib.lerp(left if side[i]==0 else right,.68)
		for entry in surface[i]:
			if not entry[0].visible:continue
			var mat=entry[1]
			mat.set_shader_parameter("spot",v4(punch,fresh[i]))
			mat.set_shader_parameter("omit",v4(head.origin+head.basis.z*(.106 if i else .0),(.239 if i else .137) if game.camera.mode==7+i else 0.))
			if i:continue
			mat.set_shader_parameter("close_eyes",game.secondary.lids)
			mat.set_shader_parameter("speak",game.secondary.jaw)
			mat.set_shader_parameter("cheek_l",v4(cheek[0],wear[i].x))
			mat.set_shader_parameter("cheek_r",v4(cheek[1],wear[i].y))
			mat.set_shader_parameter("ribs",v4(rib,wear[i].z))
			mat.set_shader_parameter("chest_l",v4(left,chest_visible.x))
			mat.set_shader_parameter("chest_r",v4(right,chest_visible.y))
			mat.set_shader_parameter("sweat",damp[i])
			mat.set_shader_parameter("strain",minf(1.,fold+absf(game.secondary.abs_shift)*.46))
			mat.set_shader_parameter("abdomen",game.secondary.abs_shift)
			mat.set_shader_parameter("belly",belly)
			mat.set_shader_parameter("up_axis",body.basis.y.normalized())
