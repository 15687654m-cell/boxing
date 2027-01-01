extends Node
## Rapi instead of Shiho's old body: same "Rigify" skeleton, plus facial
## expressions and moving hair that stays outside the body. The gloves stay.
const FILE="res://assets/rapi/rapi_body.bin"
const SHORTEN=0.0 # metres taken out of the legs, if they should look shorter
const BOUNCE=1.0 # chest motion, 1.0 = the game's own amount
# [bone, rest point, bone, rest point, radius]: the hair cannot enter these.
const BODY=[
	["DEF-Head",Vector3(0,1.53,-.015),"DEF-Head",Vector3(0,1.53,-.015),.085],
	["DEF-Neck",Vector3(0,1.394,-.018),"DEF-Head",Vector3(0,1.5,-.018),.05],
	["DEF-Chest",Vector3(0,1.22,-.01),"DEF-Chest",Vector3(0,1.38,-.015),.075],
	["DEF-Spine",Vector3(0,1.05,0),"DEF-Chest",Vector3(0,1.22,-.01),.065],
	["DEF-Hips",Vector3(-.075,.95,-.055),"DEF-Hips",Vector3(.075,.95,-.055),.095],
	["DEF-Chest",Vector3(-.11,1.355,-.02),"DEF-Chest",Vector3(.11,1.355,-.02),.055],
	["DEF-Chest",Vector3(.07,1.29,.08),"DEF-Chest",Vector3(.07,1.29,.08),.07],
	["DEF-Chest",Vector3(-.07,1.29,.08),"DEF-Chest",Vector3(-.07,1.29,.08),.07],
	["DEF-Left arm",Vector3(.111,1.361,-.025),"DEF-Left elbow",Vector3(.369,1.361,-.044),.042],
	["DEF-Right arm",Vector3(-.111,1.361,-.025),"DEF-Right elbow",Vector3(-.369,1.361,-.043),.042]]

# Each mood is one ready face, mixed from the model's own shapes.
const MOODS={
	"blink":{"Eye_Close":1.},
	"focus":{"browDownLeft":.5,"browDownRight":.5},
	"effort":{"browDownLeft":.5,"browDownRight":.5,"Mth_AaShout":.7},
	"pain":{"Eye_Close":.9,"Mth_Ii":1.,"browDownLeft":1.,"browDownRight":1.},
	"tired":{"jawOpen":.25,"Eye_HalfClose":.35},
	"down":{"Eye_HalfClose":.9,"jawOpen":.35,"browInnerUp":.6},
	"happy":{"mouthSmileLeft":1.,"mouthSmileRight":1.,"browInnerUp":.35},
	"sad":{"Eye_Sad":.9,"browInnerUp":1.}}

var game
var body_rig
var bound=[] # for every bone of body_rig: [name, game bone, rest inverse]
var skin_paint=[] # [mesh node, material] pairs for the game's sweat and bruises
var painted=false
var lift=Vector3.ZERO
var actor
var rig
var hair
var face
var shapes=[]
var weights=[]
var chains=[]
var zones=[]
var rest_inverse={}
var rng=RandomNumberGenerator.new()
var last_health=[100.,100.]
var pain=0.
var effort=0.
var blink=0.
var blink_wait=2.
var clock=0.

func _ready():
	process_priority=100 # after the fight has posed the skeleton
	game=get_parent()
	if not FileAccess.file_exists(FILE):
		push_warning("Нет файла "+FILE+": остаётся старая модель.")
		return
	actor=game.get_node("Formation/Boxer")
	var skeleton=actor.get_node("Rigify")
	var file=FileAccess.open(FILE,FileAccess.READ)
	if file.get_buffer(4).get_string_from_ascii()!="RAP3":
		push_warning("Нужен новый файл "+FILE+".")
		return
	var skin=Skin.new()
	body_rig=Skeleton3D.new()
	body_rig.name="RapiBodyRig"
	for i in file.get_32():
		var title=text(file)
		# The two chest bones are our own: they follow the game's soft motion.
		var bone=skeleton.find_bone("DEF-Chest" if title.begins_with("RapiBust") else title)
		if bone<0:
			push_warning("Нет кости "+title+": остаётся старая модель.")
			return
		var rest=skeleton.get_bone_global_rest(bone)
		if segment(title).size()>0:rest=Transform3D(Basis(),rest.origin)
		body_rig.add_bone(title)
		body_rig.set_bone_rest(i,rest)
		skin.add_named_bind(title,rest.affine_inverse())
		bound.append([title,bone,rest.affine_inverse()])
	body_rig.reset_bone_poses()
	for zone in BODY:
		for title in [zone[0],zone[2]]:
			var bone=skeleton.find_bone(title)
			if bone<0:return
			rest_inverse[title]=[bone,skeleton.get_bone_global_rest(bone).affine_inverse()]
	rig=skeleton
	for i in file.get_32():shapes.append(text(file))
	weights.resize(MOODS.size())
	weights.fill(0.)
	hair=Skeleton3D.new()
	var hair_skin=Skin.new()
	hair.add_bone("h0")
	hair_skin.add_named_bind("h0",Transform3D.IDENTITY)
	for i in file.get_32():
		var count=file.get_32()
		var points=vectors(file,count)
		var chain={"rest":points,"radius":file.get_buffer(count*4).to_float32_array(),"p":[],"old":[],"first":hair.get_bone_count()}
		for j in count-1:
			var title="h%d"%hair.get_bone_count()
			var bone=hair.add_bone(title)
			hair.set_bone_rest(bone,Transform3D(Basis(),points[j]))
			hair_skin.add_named_bind(title,Transform3D(Basis(),-points[j]))
		chains.append(chain)
	hair.reset_bone_poses()
	var meshes=[ArrayMesh.new(),ArrayMesh.new(),ArrayMesh.new()] # body, face, hair
	# The targets are whole positions, so the mode must be "normalized".
	# (The default adds them on top, which blew the face up to a giant size.)
	meshes[1].blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for title in MOODS:meshes[1].add_blend_shape(title)
	for surface in file.get_32():
		var kind=file.get_32()
		var material=text(file)
		var color=Color(file.get_float(),file.get_float(),file.get_float())
		var count=file.get_32()
		var indices=file.get_32()
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vectors(file,count)
		arrays[Mesh.ARRAY_NORMAL]=vectors(file,count)
		arrays[Mesh.ARRAY_TEX_UV]=pairs(file,count)
		var cloth=material.contains("Swimsuit")
		if cloth: # lets the "Экипировка" colour work on the swimsuit
			var mask=PackedVector2Array()
			mask.resize(count)
			mask.fill(Vector2(1,0))
			arrays[Mesh.ARRAY_TEX_UV2]=mask
		arrays[Mesh.ARRAY_BONES]=file.get_buffer(count*16).to_int32_array()
		arrays[Mesh.ARRAY_WEIGHTS]=file.get_buffer(count*16).to_float32_array()
		arrays[Mesh.ARRAY_INDEX]=file.get_buffer(indices*4).to_int32_array()
		var targets=[]
		if kind==1:
			var base=arrays[Mesh.ARRAY_VERTEX]
			var raw=[]
			for i in shapes.size():raw.append(vectors(file,count))
			for mood in MOODS:
				var points=base.duplicate()
				for part in MOODS[mood]:
					var k=shapes.find(part)
					if k<0:continue
					var amount=MOODS[mood][part]
					for v in count:points[v]+=(raw[k][v]-base[v])*amount
				var target=[]
				target.resize(Mesh.ARRAY_MAX)
				target[Mesh.ARRAY_VERTEX]=points
				target[Mesh.ARRAY_NORMAL]=arrays[Mesh.ARRAY_NORMAL]
				targets.append(target)
		var mesh=meshes[kind]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,targets)
		var paint
		var flesh=material.contains("Skin") or material.ends_with("_Face")
		if flesh or cloth:
			paint=game_skin(color,cloth)
			skin_paint.append([kind,paint])
		else:
			paint=StandardMaterial3D.new()
			paint.albedo_color=color
			paint.roughness=.75
			paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(mesh.get_surface_count()-1,paint)
	# Old body, outfit and hair are not drawn any more.
	for part in actor.get_children():
		if part is MeshInstance3D:
			part.visible=false
			part.layers=0
	body_rig.transform=rig.transform
	actor.add_child(body_rig)
	var body=attach(body_rig,meshes[0],skin,"RapiBody")
	face=attach(body_rig,meshes[1],skin,"RapiFace")
	for entry in skin_paint:entry[0]=face if entry[0]==1 else body
	hair.name="RapiHairRig"
	hair.transform=rig.transform
	actor.add_child(hair)
	attach(hair,meshes[2],hair_skin,"RapiHair").layers=2
	face.layers=2

func attach(parent,mesh,skin,title):
	var node=MeshInstance3D.new()
	node.name=title
	node.mesh=mesh
	parent.add_child(node)
	node.skin=skin
	node.skeleton=NodePath("..")
	node.custom_aabb=AABB(Vector3(-2,-1,-2),Vector3(4,4,4))
	return node

func _process(delta):
	if face==null:return
	var step=0. if game.paused else minf(delta,.05)*game.active_speed
	pose_body()
	dress()
	express(step)
	swing(step)

# The game's own skin shader: sweat, bruises, cuts and outfit colour.
func game_skin(color,cloth):
	var shader=Shader.new()
	var code=load("res://shaders/surface.gdshader").code
	code=code.replace("uniform float sweat = 0.;","uniform float sweat = 0.;\nuniform vec3 shift = vec3(0.);")
	code=code.replace("rest_position=(head_to_rest*vec4(VERTEX,1.)).xyz;","rest_position=(head_to_rest*vec4(VERTEX-shift,1.)).xyz;")
	code=code.replace("world_pos=VERTEX;","world_pos=VERTEX-shift;")
	shader.code=code
	var white=Image.create(2,2,false,Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	var paint=ShaderMaterial.new()
	paint.shader=shader
	paint.set_shader_parameter("atlas",ImageTexture.create_from_image(white))
	paint.set_shader_parameter("albedo",color)
	paint.set_shader_parameter("athlete",true)
	paint.set_shader_parameter("skin_surface",not cloth)
	paint.set_shader_parameter("fabric",cloth)
	return paint

# Hand our materials to the game once it is ready, then keep the face cuts in step.
func dress():
	if game.kit==null:return
	if not painted:
		painted=true
		for entry in skin_paint:game.kit.surface[0].append(entry)
		game.kit.set_outfit(game.kit.outfit,false)
	var old=actor.get_node("Body").material_override
	var moved_by=(actor.global_transform*rig.transform).basis*lift
	for entry in skin_paint:
		entry[1].set_shader_parameter("shift",moved_by)
		if old is ShaderMaterial:
			for key in ["marks","head_to_rest"]:
				entry[1].set_shader_parameter(key,old.get_shader_parameter(key))

# How much of the shortening a bone takes: all at the hips and shoulders,
# nothing at the ankles and wrists, so feet and gloves stay where they were.
func share(title):
	var number=title.right(1).to_int() if title.contains(".00") else 0
	if title.contains(" leg") or title.contains(" arm"):return 1.-number/6.
	if title.contains("knee") or title.contains("elbow"):return .5-number/6.
	if title.contains("ankle") or title.contains("wrist"):return 0.
	return 1.

func pose_body():
	var seated=0.
	if game.phase=="break":seated=clampf(game.motion_layer.poses.seating,0.,1.)
	lift=moved_raw("DEF-Hips").basis.y.normalized()*(-SHORTEN*(1.-seated))
	var turns={}
	for side in ["Left","Right"]:
		var chest=swing_turn(moved_raw("DEF-Chest").basis)
		var hips=swing_turn(moved_raw("DEF-Hips").basis)
		turns[side+"arm"]=limb_turn(side,"arm","elbow",chest)
		turns[side+"elbow"]=limb_turn(side,"elbow","wrist",turns[side+"arm"][0])
		turns[side+"leg"]=limb_turn(side,"leg","knee",hips)
		turns[side+"knee"]=limb_turn(side,"knee","ankle",turns[side+"leg"][0])
	for i in bound.size():
		var title=bound[i][0]
		var part=segment(title)
		if part.size()>0:
			# [turn, stretch, joint now, joint at rest]
			var limb=turns[part[0]+part[1]]
			var size=Basis.from_scale(limb[1])
			var place=limb[2]+limb[0]*size*(body_rig.get_bone_rest(i).origin-limb[3])
			body_rig.set_bone_pose_position(i,place+lift*share(title))
			body_rig.set_bone_pose_rotation(i,limb[0].get_rotation_quaternion())
			body_rig.set_bone_pose_scale(i,limb[1])
			continue
		var pose=rig.get_bone_global_pose(bound[i][1])
		if title.begins_with("RapiBust"):
			var chest=pose*bound[i][2]
			pose.origin+=chest.basis*game.secondary.soft[1 if title.ends_with("L") else 0]*BOUNCE
		pose.origin+=lift*share(title)
		body_rig.set_bone_pose_position(i,pose.origin)
		body_rig.set_bone_pose_rotation(i,pose.basis.get_rotation_quaternion())
		body_rig.set_bone_pose_scale(i,pose.basis.get_scale())

# ["Left", "arm"] for upper arm, forearm, thigh and shin bones, else [].
func segment(title):
	for side in ["Left","Right"]:
		for part in ["arm","elbow","leg","knee"]:
			if title.begins_with("DEF-"+side+" "+part):return [side,part]
	return []

func swing_turn(basis):
	return Basis(basis.get_rotation_quaternion())

# Point the limb where the game has it, without twisting it.
func limb_turn(side,from,to,parent):
	var a=rig.find_bone("DEF-"+side+" "+from)
	var b=rig.find_bone("DEF-"+side+" "+to)
	var a0=rig.get_bone_global_rest(a).origin
	var b0=rig.get_bone_global_rest(b).origin
	var a1=rig.get_bone_global_pose(a).origin
	var b1=rig.get_bone_global_pose(b).origin
	var before=(parent*(b0-a0)).normalized()
	var turn=Basis(Quaternion(before,(b1-a1).normalized()))*parent
	var stretch=clampf(a1.distance_to(b1)/a0.distance_to(b0),.7,1.3)
	var scale=Vector3(stretch,1,1) if from in ["arm","elbow"] else Vector3(1,stretch,1)
	return [turn,scale,a1,a0]

func express(step):
	clock+=step
	pain=maxf(0.,pain-step)
	effort=maxf(0.,effort-step)
	if game.health[0]<last_health[0]-.5:pain=.45
	if game.health[1]<last_health[1]-.5:effort=.3
	last_health=game.health.duplicate()
	blink=maxf(0.,blink-step)
	blink_wait-=step
	if blink_wait<=0.:
		blink=.13
		blink_wait=rng.randf_range(2.,5.)
	var mood=""
	var strength=1.
	var down=game.loser==0 and game.phase in ["down","end"]
	if down:mood="down"
	elif game.phase=="end" and game.winner==0:mood="happy"
	elif game.phase=="end" and game.winner==1:mood="sad"
	elif game.phase=="break":
		mood="tired"
		strength=.75+.25*sin(clock*5.)
	elif game.phase in ["live","clinch"]:
		mood="focus"
		if effort>0.:mood="effort"
		if pain>0.:mood="pain"
	if blink>0. and not down:
		mood="blink"
		strength=1.
	var rate=1.-exp(-step*18.)
	var names=MOODS.keys()
	var total=0.
	for i in names.size():
		weights[i]=lerpf(weights[i],strength if names[i]==mood else 0.,rate)
		total+=weights[i]
	# Never more than one whole face at once.
	for i in names.size():face.set_blend_shape_value(i,weights[i]/maxf(1.,total))

# How a bone has moved from its rest place, in skeleton space.
func moved_raw(title):
	return rig.get_bone_global_pose(rest_inverse[title][0])*rest_inverse[title][1]

func moved(title):
	var frame=moved_raw(title)
	frame.origin+=lift*share(title)
	return frame

func swing(step):
	var world=actor.get_global_transform_interpolated()*rig.transform
	var head_local=moved("DEF-Head")
	var head=world*head_local
	zones.clear()
	for zone in BODY:
		zones.append([world*(moved(zone[0])*zone[1]),world*(moved(zone[2])*zone[3]),zone[4]])
	for chain in chains:
		var rest=chain.rest
		# First frame or a jump (new round): start again from the hairstyle.
		if chain.p.is_empty() or chain.p[0].distance_to(head*rest[0])>.6:
			chain.p.clear()
			chain.old.clear()
			for point in rest:
				chain.p.append(head*point)
				chain.old.append(head*point)
		chain.p[0]=head*rest[0]
		if step<=0.:continue
		var steps=maxi(1,ceili(step*90.))
		var h=step/steps
		for s in steps:
			for i in range(1,rest.size()):
				var now=chain.p[i]
				var speed=(now-chain.old[i])*pow(.02,h)
				chain.old[i]=now
				chain.p[i]=now+speed+Vector3(0,-9.8*h*h,0)
			for i in range(1,rest.size()):
				var back=chain.p[i-1]
				var length=rest[i].distance_to(rest[i-1])
				var shape=back+head.basis*(rest[i]-rest[i-1])
				var point=chain.p[i].lerp(shape,lerpf(.12,.02,float(i)/(rest.size()-1)))
				point=back+(point-back).normalized()*length
				point=outside(point,chain.radius[i])
				var middle=(back+point)*.5
				point+=(outside(middle,chain.radius[i])-middle)*1.5
				point=outside(point,chain.radius[i])
				point.y=maxf(point.y,.015)
				chain.p[i]=point
	pose_hair(world,head_local)

func outside(point,radius):
	for zone in zones:
		var near=zone[0]
		if zone[0]!=zone[1]:near=Geometry3D.get_closest_point_to_segment(point,zone[0],zone[1])
		var away=point-near
		var distance=away.length()
		if distance<zone[2]+radius and distance>.00001:point=near+away*((zone[2]+radius)/distance)
	return point

func pose_hair(world,head_local):
	var turn=head_local.basis.get_rotation_quaternion()
	hair.set_bone_pose_position(0,head_local.origin)
	hair.set_bone_pose_rotation(0,turn)
	var inverse=world.affine_inverse()
	for chain in chains:
		for j in chain.rest.size()-1:
			var a=inverse*chain.p[j]
			var b=inverse*chain.p[j+1]
			var was=(head_local.basis*(chain.rest[j+1]-chain.rest[j])).normalized()
			hair.set_bone_pose_position(chain.first+j,a)
			hair.set_bone_pose_rotation(chain.first+j,Quaternion(was,(b-a).normalized())*turn)

func text(file):
	return file.get_buffer(file.get_32()).get_string_from_utf8()

func pairs(file,count):
	var raw=file.get_buffer(count*8).to_float32_array()
	var out=PackedVector2Array()
	out.resize(count)
	for i in count:out[i]=Vector2(raw[i*2],raw[i*2+1])
	return out

func vectors(file,count):
	var raw=file.get_buffer(count*12).to_float32_array()
	var out=PackedVector3Array()
	out.resize(count)
	for i in count:out[i]=Vector3(raw[i*3],raw[i*3+1],raw[i*3+2])
	return out
