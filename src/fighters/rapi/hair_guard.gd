extends RefCounted
## Guide the five authored flowing sections after the combat pose is solved.
## Keep the roots on the head, not on the hips. The surface pass also covers
## skinned vertices between guides, where a coarse bone collider leaves gaps.
var back=[]
var front=[]
var crown=[]
var mesh:MeshInstance3D
var to_upper=Transform3D.IDENTITY
var to_lower=Transform3D.IDENTITY
# Verlet-like damped point masses for the imported hair guide bones.
var hair_position={}
var hair_velocity={}
var hair_ready={}

func reset():
	hair_position.clear()
	hair_velocity.clear()
	hair_ready.clear()

func simulate_bone(j:int,target:Vector3,dt:float)->Vector3:
	if not hair_ready.get(j,false):
		hair_position[j]=target
		hair_velocity[j]=Vector3.ZERO
		hair_ready[j]=true
		return target
	var p:Vector3=hair_position[j]
	var v:Vector3=hair_velocity[j]
	var remain=minf(dt,.05)
	while remain>0.000001:
		var step=minf(remain,1.0/120.0)
		remain-=step
		# Inertia resists sudden head motion; gravity keeps the long strands hanging.
		var acceleration=(target-p)*82.0 + Vector3(0.,-0.92,0.) - v*13.5
		v+=acceleration*step
		p+=v*step
		var offset=p-target
		if offset.length()>.145:
			p=target+offset.normalized()*.145
			v=v.slide(offset.normalized())
	hair_position[j]=p
	hair_velocity[j]=v
	return p

func body_capsules(rig: Skeleton3D):
	# All points are in Rigify skeleton space, the same space used by driver.place().
	# Cover the torso and the full upper limbs: the old chest-only links left
	# large gaps around the shoulders and upper arms.
	var result=[]
	var links=[
		["DEF-Hips","DEF-Spine",.112],
		["DEF-Spine","DEF-Chest",.124],
		["DEF-Chest","DEF-Neck",.078],
		["DEF-Neck","DEF-Head",.067],
		["DEF-Chest","DEF-Left arm",.076],
		["DEF-Chest","DEF-Right arm",.076],
		["DEF-Left arm","DEF-Left elbow",.056],
		["DEF-Right arm","DEF-Right elbow",.056],
		["DEF-Left elbow","DEF-Left wrist",.044],
		["DEF-Right elbow","DEF-Right wrist",.044]
	]
	for link in links:
		var a=rig.find_bone(link[0])
		var b=rig.find_bone(link[1])
		if a<0 or b<0:continue
		result.append([rig.get_bone_global_pose(a).origin,rig.get_bone_global_pose(b).origin,float(link[2])])
	var head=rig.find_bone("DEF-Head")
	if head>=0:
		var head_pos=rig.get_bone_global_pose(head).origin
		# Two overlapping head volumes approximate the skull and rear hairline.
		result.append([head_pos+Vector3(0.,.012,0.),head_pos+Vector3(0.,.012,0.),.102])
		result.append([head_pos+Vector3(0.,-.048,0.),head_pos+Vector3(0.,-.048,0.),.086])
	return result

func keep_outside_body(point:Vector3,capsules:Array,radius:float)->Vector3:
	# Several passes are important where shoulder, chest and arm volumes overlap.
	# A single pass can push a strand out of one capsule and straight into another.
	for pass_index in 4:
		var changed=false
		for capsule in capsules:
			var closest=Geometry3D.get_closest_point_to_segment(point,capsule[0],capsule[1])
			var away=point-closest
			var distance=away.length()
			var minimum=float(capsule[2])+radius
			if distance<minimum:
				var normal=away/distance if distance>.00001 else Vector3(0.,0.,-1.)
				point=closest+normal*minimum
				changed=true
		if not changed:
			break
	return point

func _init(actor,rig,rest):
	mesh=actor.get_node("Hair")
	var flags={}
	for i in rig.get_bone_count():
		if not rig.get_bone_name(i).begins_with("DEF-joint"):continue
		var p=rest[i].origin
		# Crown guides are independent from the side/back locks. Their short
		# travel gives the top tuft a light springy follow-through on head turns.
		if p.y>=1.50 and absf(p.x)<.105:
			crown.append(i)
			flags[i]=Vector2.ZERO
		elif p.z<-.042:
			back.append(i)
			flags[i]=Vector2(1.,0.)
		elif absf(p.x)>.065 and p.y<1.53:
			front.append(i)
			flags[i]=Vector2(0.,1.)
	# Preserve the imported textures, indices, skin and UVs. Mark long strands
	# separately so the vertex correction never pulls the bangs off the head.
	var source=mesh.mesh
	var arr=source.surface_get_arrays(0)
	var pos=arr[Mesh.ARRAY_VERTEX]
	var bone=arr[Mesh.ARRAY_BONES]
	var weight=arr[Mesh.ARRAY_WEIGHTS]
	var colors=PackedColorArray()
	colors.resize(pos.size())
	for i in pos.size():
		var pair=Vector2.ZERO
		for j in 4:
			var n=4*i+j
			pair+=flags.get(bone[n],Vector2.ZERO)*weight[n]
		var w=1.-smoothstep(1.412,1.51,pos[i].y)
		colors[i]=Color(pair.x*w,pair.y*w,clampf((1.50-pos[i].y)/.75,0.,1.),1.)
	arr[Mesh.ARRAY_COLOR]=colors
	var tagged=ArrayMesh.new()
	tagged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	tagged.surface_set_material(0,source.surface_get_material(0))
	mesh.mesh=tagged

func solve(driver,head,torso,base,swing,trail,soft,dt):
	var rig=driver.rig
	var frame=rig.global_transform
	var colliders=body_capsules(rig)
	to_upper=torso.affine_inverse()
	to_lower=base.affine_inverse()
	# Short crown strands lag slightly behind the skull, then settle back.
	# Keep their roots attached to the head; only the guide tips receive inertia.
	for j in crown:
		var p=driver.rest[j].origin
		var root=smoothstep(1.50,1.565,p.y)
		var target=head*p
		var at=simulate_bone(j,target,dt)
		var offset=(at-target).limit_length(.042)
		at=target+offset*root
		hair_position[j]=at
		driver.place(j,driver.at_point(head.basis,p,at))
	for j in back:
		var p=driver.rest[j].origin
		var root=smoothstep(1.33,1.54,p.y)
		var lower=1.-smoothstep(.93,1.18,p.y)
		var w=1.-smoothstep(.88,1.52,p.y)
		var bone_transform=torso.interpolate_with(base,.88*lower).interpolate_with(head,root)
		var q=to_upper*(bone_transform*p)
		q.x+=swing*.074*w*w
		q.z+=trail*.052*w*w
		# Shape the lower silhouette into a soft layered bob instead of a
		# straight curtain: the tips lift slightly and tuck toward the nape.
		var bob_tip=1.-smoothstep(1.00,1.34,p.y)
		q.y+=.034*bob_tip
		q.x=lerpf(q.x,signf(p.x)*.018,bob_tip*.32)
		# Skin thickness of the shoulder blades, narrowing to the lumbar region.
		var curve=.142-.014*(1.-smoothstep(1.13,1.29,q.y))
		var limit=-curve+.045*smoothstep(1.36,1.49,q.y)
		q.z=lerpf(minf(q.z,limit),q.z,smoothstep(1.435,1.537,p.y))
		var at=torso*q
		if lower>0.:
			var hp=to_lower*at
			hp.z=minf(hp.z,-.124-.077*lower)
			at=base*hp
		at=simulate_bone(j,at,dt)
		var before_collision=at
		at=keep_outside_body(at,colliders,.032)
		# Inertia and collision response can move tips back through the
		# torso. Project in the moving body frame before storing the state.
		if p.y<=1.39:
			var local=(to_lower if p.y<1.09 else to_upper)*at
			local.z=minf(local.z,-.142 if p.y<1.09 else -.082)
			at=(base if p.y<1.09 else torso)*local
		if at.distance_squared_to(before_collision)>.0000001:
			hair_position[j]=at
			hair_velocity[j]=hair_velocity[j].slide((at-before_collision).normalized())
		driver.place(j,driver.at_point(bone_transform.basis,p,at))
	for j in front:
		var p=driver.rest[j].origin
		var w=1.-smoothstep(1.32,1.515,p.y)
		var head_transform=head.interpolate_with(torso,w)
		var q=to_upper*(head_transform*p)
		var side=signf(p.x)
		var fall=1.-smoothstep(1.20,1.416,p.y)
		# Curve over the clavicle. Side locks move with the surface they rest on.
		q.x=lerpf(q.x,side*(.092+.021*fall)+swing*.017*fall,w)
		# Layer the cheek-framing locks: narrow their tips toward the jaw and
		# give them a gentle inward curl rather than a stiff vertical drop.
		q.x=lerpf(q.x,side*.074,fall*.28)
		q.y+=.045*fall
		q.z+=.014*fall
		var depth=.064+.166*(1.-smoothstep(1.20,1.41,q.y))
		q.z=lerpf(q.z,maxf(q.z,depth+trail*.012*fall),w)
		q+=soft[1 if side>0. else 0]*fall*.86
		var at=simulate_bone(j,torso*q,dt)
		var before_collision=at
		at=keep_outside_body(at,colliders,.028)
		if p.y<=1.34:
			var local=to_upper*at
			local.z=maxf(local.z,.060)
			at=torso*local
		if at.distance_squared_to(before_collision)>.0000001:
			hair_position[j]=at
			hair_velocity[j]=hair_velocity[j].slide((at-before_collision).normalized())
		driver.place(j,driver.at_point(head_transform.basis,p,at))
	var mat=mesh.material_override
	if mat is ShaderMaterial:
		mat.set_shader_parameter("hair_upper",(frame*torso).affine_inverse())
		mat.set_shader_parameter("hair_pelvis",(frame*base).affine_inverse())
		for k in 2:
			var shoulder=frame*driver.motion.get_bone_pose_position(6+k*6)
			var elbow=frame*driver.motion.get_bone_pose_position(8+k*6)
			mat.set_shader_parameter("hair_shoulder"+str(k),shoulder)
			mat.set_shader_parameter("hair_elbow"+str(k),elbow)
