extends Node
## Rapi instead of Shiho's old body: same "Rigify" skeleton, plus facial
## expressions and moving hair that stays outside the body. The gloves stay.
const FILE = "res://assets/RapiFighter.tres"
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
var actor
var rig
var hair
var face
var body
var fabric
var skin_mat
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
	actor = game.get_node("Formation/Boxer")
	var skeleton = actor.get_node("Rigify")
	var asset = load(FILE) if ResourceLoader.exists(FILE) else null
	if not asset or not asset.has_meta("packed"):
		push_warning("Missing Rapi asset. Using the original fighter.")
		return
	var file = StreamPeerBuffer.new()
	var packed: PackedByteArray = asset.get_meta("packed")
	file.data_array = packed.decompress(asset.get_meta("size"), FileAccess.COMPRESSION_ZSTD)
	if file.get_available_bytes() < 4 or bytes(file, 4).get_string_from_ascii() != "RAP3":
		push_warning("Invalid Rapi asset. Using the original fighter.")
		return
	var skin=Skin.new()
	for i in file.get_32():
		var title=text(file)
		var bone=skeleton.find_bone(title)
		if bone<0:
			push_warning("Нет кости "+title+": остаётся старая модель.")
			return
		skin.add_named_bind(title,skeleton.get_bone_global_rest(bone).affine_inverse())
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
		var chain={"rest":points,"radius":bytes(file,count*4).to_float32_array(),"p":[],"old":[],"first":hair.get_bone_count()}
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
		var role = text(file)
		var color = Color.from_string(text(file), Color.WHITE)
		var count=file.get_32()
		var indices=file.get_32()
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vectors(file,count)
		arrays[Mesh.ARRAY_NORMAL]=vectors(file,count)
		arrays[Mesh.ARRAY_BONES]=bytes(file,count*16).to_int32_array()
		arrays[Mesh.ARRAY_WEIGHTS]=bytes(file,count*16).to_float32_array()
		arrays[Mesh.ARRAY_INDEX]=bytes(file,indices*4).to_int32_array()
		# Planar fabric coordinates for the weave and the team's colour mask.
		if role == "Skin" or role == "Kit":
			var uv := PackedVector2Array()
			var mask := PackedVector2Array()
			for point in arrays[Mesh.ARRAY_VERTEX]:
				uv.append(Vector2(point.x + point.z * 0.6, point.y))
				mask.append(Vector2(1.0 if role == "Kit" else 0.0, 1.0 if point.y > 1.445 else 0.0))
			arrays[Mesh.ARRAY_TEX_UV] = uv
			arrays[Mesh.ARRAY_TEX_UV2] = mask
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
		mesh.surface_set_material(mesh.get_surface_count()-1, material_for(role, color))
	if file.get_available_bytes() != 0 or not fabric or not skin_mat:
		push_warning("Incomplete fighter skin")
		rig=null
		hair.free()
		return
	# Old body, outfit and hair are not drawn any more.
	for part in actor.get_children():
		if part is MeshInstance3D:
			part.visible=false
	for glove in ["LeftGlove", "RightGlove"]:
		extend_wrap(actor.get_node(glove))
	body=attach(rig,meshes[0],skin,"RapiBody")
	# Preserve the existing head-space damage parameters and locker controls.
	game.kit.surface[0].append([body, fabric])
	game.kit.set_outfit(game.kit.outfit, false)
	face=attach(rig,meshes[1],skin,"RapiFace")
	hair.name="RapiHairRig"
	hair.transform=rig.transform
	actor.add_child(hair)
	attach(hair,meshes[2],hair_skin,"RapiHair").layers=2
	face.layers=2
	swing(0.0)

# The new forearm stops inside the cuff. Cover the joint through wrist turns.
func extend_wrap(glove: Node3D) -> void:
	var cotton := MeshInstance3D.new()
	cotton.name = "CuffLining"
	var sleeve := CylinderMesh.new()
	sleeve.top_radius = 0.045
	sleeve.bottom_radius = 0.032
	sleeve.height = 0.064
	sleeve.radial_segments = 24
	cotton.mesh = sleeve
	cotton.position = Vector3(0, -0.084, 0)
	cotton.material_override = glove.get_node("HandWrap_0").material_override
	glove.add_child(cotton)

func material_for(role: String, color: Color) -> Material:
	if role == "Skin":
		# kit.face_marks writes to this same material for both face and torso.
		if skin_mat == null:
			skin_mat = actor.get_node("Body").material_override
			skin_mat.set_shader_parameter("solid_color", true)
			skin_mat.set_shader_parameter("albedo", color)
		return skin_mat
	if role == "Kit":
		fabric = actor.get_node("Outfit").material_override.duplicate()
		fabric.set_shader_parameter("solid_color", true)
		fabric.set_shader_parameter("albedo", color)
		fabric.set_shader_parameter("bare_torso", false)
		fabric.set_shader_parameter("bare_lower", false)
		return fabric
	var paint := StandardMaterial3D.new()
	paint.albedo_color=color
	paint.roughness=0.56 if role == "Hair" else 0.78
	paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	return paint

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
	if face==null or game.paused:return
	var step=minf(delta,.05)*game.active_speed
	express(step)
	swing(step)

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
	var down=game.loser==0 and (game.phase=="down" or (game.phase=="end" and game.knockout))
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
func moved(title):
	return rig.get_bone_global_pose(rest_inverse[title][0])*rest_inverse[title][1]

func swing(step):
	var world=actor.global_transform*rig.transform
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
		# Transport most of the root displacement directly. The tips lag,
		# but a camera jump or fast step must not throw hair over the face.
		var shift = head*rest[0] - chain.p[0]
		for i in range(1, rest.size()):
			var carry = shift * lerpf(0.94, 0.62, float(i) / (rest.size() - 1))
			chain.p[i] += carry
			chain.old[i] += carry
		chain.p[0] = head * rest[0]
		if step <= 0.0:
			continue
		var steps = maxi(1, ceili(step * 90.0))
		var h = step / steps
		for s in steps:
			for i in range(1, rest.size()):
				var now = chain.p[i]
				var speed = (now - chain.old[i]).limit_length(h * 2.7) * exp(-12.0 * h)
				chain.old[i] = now
				var predicted = now + speed + Vector3(0, -9.8*h*h, 0)
				var back = chain.p[i-1]
				var offset = head.basis * (rest[i] - rest[i-1])
				var influence = float(i) / (rest.size() - 1)
				var target = head * rest[i]
				var point = predicted.lerp(target, 1.0-exp(-h*lerpf(14.0, 3.2, influence)))
				point = outside(point, chain.radius[i])
				# Limit the swing of each segment relative to its rest direction.
				var direction = (point-back).normalized()
				var deviation = offset.angle_to(direction)
				var limit = lerpf(0.22, 0.88, influence)
				if deviation > limit:
					direction = offset.normalized().slerp(direction, limit / deviation)
				point = back + direction * offset.length()
				point = outside(point, chain.radius[i])
				point.y = maxf(point.y, 0.015)
				chain.p[i] = point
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
	var turn=head_local.basis.orthonormalized().get_rotation_quaternion()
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

func bytes(file: StreamPeerBuffer, count: int) -> PackedByteArray:
	return file.get_data(count)[1]

func text(file):
	return bytes(file,file.get_32()).get_string_from_utf8()

func vectors(file,count):
	var raw=bytes(file,count*12).to_float32_array()
	var out=PackedVector3Array()
	out.resize(count)
	for i in count:out[i]=Vector3(raw[i*3],raw[i*3+1],raw[i*3+2])
	return out
