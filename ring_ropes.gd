extends RefCounted
## Physical centre lines measured from Ring.scn. Every rope has two load points,
## one for each boxer. The four sides keep their original UVs, straps and maps.
const EDGE=3.08
const SPAN=3.0505
const LEVELS=[.45,.75,1.05,1.35]
const NORMALS=[Vector3.FORWARD,Vector3.LEFT,Vector3.BACK,Vector3.RIGHT]
const UP=Vector3.UP
var b
var cables=[]
var contact=[0.,0.]
var push=[Vector3.ZERO,Vector3.ZERO]
var dwell=[0.,0.]
var peak=0.
var curled=0.
var curl_sign=1.
var tail_dirs:Array[Vector3]=[]
var last_sound=-2.

class Side:
	var normal:Vector3
	var tangent:Vector3
	var mesh:ArrayMesh
	var rest:PackedVector3Array
	var verts:PackedVector3Array
	var row=PackedInt32Array()
	var along=PackedFloat32Array()
	var weight=PackedFloat32Array()
	var load_at=PackedFloat32Array()
	var speed=PackedFloat32Array()
	var bend=PackedFloat32Array()
	var centre=PackedFloat32Array()
	var at=PackedFloat32Array()
	var live=false
	func _init(node,axis):
		normal=axis
		tangent=normal.cross(Vector3.UP)
		var data=node.mesh.surface_get_arrays(0)
		var mat=node.get_active_material(0)
		rest=data[Mesh.ARRAY_VERTEX]
		verts=rest.duplicate()
		for p in rest:
			var r=clampf((p.y-.45)/.30,0.,3.)
			# The fabric ties span multiple rows and stretch between them.
			if absf(roundf(r)-r)<.19:r=roundf(r)
			row.append(floori(r))
			weight.append(r-floorf(r))
			along.append(p.dot(tangent))
		mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
		mesh.surface_set_material(0,mat)
		mesh.custom_aabb=node.get_aabb().grow(.32)
		node.mesh=mesh
		for a in [load_at,speed,bend,centre,at]:a.resize(8)
	func clear():
		load_at.fill(0.)
		speed.fill(0.)
		bend.fill(0.)
		centre.fill(0.)
		at.fill(0.)
		if live:
			verts=rest.duplicate()
			mesh.surface_update_vertex_region(0,0,verts.to_byte_array())
		live=false
	func begin():
		load_at.fill(0.)
	func touch(i,p:Vector3,r:float):
		var depth=p.dot(normal)+r+.042-EDGE
		if depth<=0.:return
		var x=p.dot(tangent)
		var span=r+.157
		for j in 4:
			var diff=absf(p.y-LEVELS[j])
			if diff>=span:continue
			var target=minf(.237,depth*1.35)*(1.-smoothstep(.055,span,diff))
			var k=i*4+j
			if target>load_at[k]:
				load_at[k]=target
				at[k]=clampf(x,-2.83,2.83)
	func capsule(i,z,frame):
		var a=frame*z.a
		var c=frame*z.b
		if maxf(a.dot(normal),c.dot(normal))+z.r<EDGE-.045:return
		touch(i,a,z.r)
		touch(i,c,z.r)
		touch(i,a.lerp(c,.5),z.r)
	func profile(k:int,x:float)->float:
		var dx=x-centre[k]
		var span=maxf(.215,SPAN-centre[k] if dx>0. else SPAN+centre[k])
		var u=clampf(absf(dx)/span,0.,1.)
		return bend[k]*(1.-u)*(1.+u*.56)
	func upload():
		for n in rest.size():
			var x=along[n]
			var j=row[n]
			var offset=profile(j,x)+profile(4+j,x)
			if weight[n]>0.:
				offset=lerpf(offset,profile(j+1,x)+profile(5+j,x),weight[n])
			verts[n]=rest[n]+(normal-Vector3.UP*.135)*clampf(offset,-.045,.255)
		mesh.surface_update_vertex_region(0,0,verts.to_byte_array())
	func animate(dt):
		var active=false
		var count=maxi(1,ceili(120.*dt))
		var h=dt/count
		for k in 8:
			var depth=load_at[k]
			if depth>0.:
				centre[k]=at[k] if absf(bend[k])<.003 else lerpf(centre[k],at[k],1.-exp(-22.*dt))
			elif absf(bend[k])<.00028 and absf(speed[k])<.003:
				bend[k]=0.
				speed[k]=0.
				continue
			active=true
			for step in count:
				var stiffness=680. if depth>0. else 319.+16.*(k%4)
				speed[k]+=h*((depth-bend[k])*stiffness-speed[k]*(37. if depth>0. else 9.2))
				bend[k]=clampf(bend[k]+speed[k]*h,-.043,.252)
			# Immediate contact, damped return and a short travelling vibration.
			bend[k]=maxf(depth*.87,bend[k]) if depth>0. else bend[k]
		if active or live:upload()
		live=active

func _init(game):
	b=game
	for j in 4:cables.append(Side.new(b.get_node("Ring/Ropes"+str(j)),NORMALS[j]))

func reset():
	for s in cables:s.clear()
	contact.fill(0.)
	push.fill(Vector3.ZERO)
	dwell.fill(0.)
	peak=0.
	last_sound=-2.
	curled=0.
	curl_sign=1.
	tail_dirs.clear()

func press(d,_dt):
	# A braced back and shoulder yield slightly under load.
	if d.falling or b.phase not in ["live","clinch"]:return
	var p=push[d.id]
	if p.length_squared()<.00001:return
	var local=b.pair.basis.transposed()*p
	var hip=d.rig.get_bone_pose_position(d.hip)
	var lean=d.pivot(hip,Basis.from_euler(Vector3(local.z*.11,0.,-local.x*.11)))
	lean.origin.y-=p.length()*.035
	d.move_bones(d.torso_bones,lean)
	d.move_bones(d.head_bones,lean)
	for k in 2:
		d.move_bones(d.left_arm if k else d.right_arm,lean)
		d.hands[k].transform=lean*d.hands[k].transform

func edge_fit(d,dt):
	if b.demo or b.phase not in ["live","clinch","down","break","end"]:return
	var xf=d.rig.global_transform
	var hip=xf*d.rig.get_bone_pose_position(d.hip)
	var edge=maxf(absf(hip.x),absf(hip.z))
	if edge>2.13 and not d.falling:
		# Do not let rear feet leave the platform when the back hits a rope.
		for k in 2:
			var j=69+12*k if d.id else 3+6*k
			var foot=xf*d.rig.get_bone_pose_position(j+2)
			var safe=foot.clamp(Vector3(-2.992,0.,-2.992),Vector3(2.992,1.6,2.992))
			if safe.distance_squared_to(foot)>.000001:
				d.steps.align(j,d.rig.get_bone_pose_position(j),xf.affine_inverse()*safe)
	if not d.id:return
	if not d.falling:curl_tail(d,dt,xf,hip,edge)
	if edge>1.41:contain_tail(d,xf,dt)
	else:tail_dirs.clear()

func curl_tail(d,dt,xf,hip,edge):
	# Turn the long tail parallel to the nearest rope, preserving segment lengths.
	var edge_dir=b.walk.wall_normal(hip)
	var side=xf.basis*Vector3.RIGHT
	var tip=xf*d.rig.get_bone_pose_position(113)
	var protrudes=smoothstep(2.84,3.38,maxf(absf(tip.x),absf(tip.z)))
	var target=maxf(protrudes,smoothstep(1.94,2.65,edge)*smoothstep(.09,.79,side.dot(edge_dir)))
	if curled<.02:curl_sign=1. if side.cross(edge_dir).y<=0. else -1.
	curled=move_toward(curled,target,dt*(6.65 if target>curled else 2.8))
	if curled<.001:return
	var base=d.rig.get_bone_pose_position(93)
	var prev=base
	var current=base
	for j in range(94,114):
		var bone_transform=d.rig.get_bone_pose(j)
		var turn=Basis(UP,curled*curl_sign*1.85*smoothstep(93.,103.,float(j)))
		current+=turn*(bone_transform.origin-prev)
		prev=bone_transform.origin
		d.rig.set_bone_pose(j,Transform3D(turn*bone_transform.basis,current))

# Follow the perimeter with the whole chain, including the release and
# landing frames. Y stays with the floor solver. Rotate each link in XZ
# rather than clamping the tip and shortening the tail.
func contain_tail(d,xf:Transform3D,dt:float):
	var inv=xf.affine_inverse()
	var prev=xf*d.rig.get_bone_pose_position(93)
	var at=prev
	var next_dirs:Array[Vector3]=[]
	for j in range(94,114):
		var bone=d.rig.get_bone_pose(j)
		var raw=xf*bone.origin
		var step=raw-prev
		prev=raw
		var planar=step.slide(UP)
		var length=planar.length()
		var reach=EDGE-.048-.029*(114-j)/20.
		var last=tail_dirs[j-94] if j-94<tail_dirs.size() else Vector3.ZERO
		if length>.00001:
			# Keep the bend on the same side of the rope when a falling
			# pose turns through the normal. Limit only the swing, not Y.
			if last.length_squared()>.9:
				var turn=last.signed_angle_to(planar/length,UP)
				planar=last.rotated(UP,clampf(turn,-dt*5.2,dt*5.2))*length
			for n in NORMALS:
				var room=reach-at.dot(n)
				var outward=planar.dot(n)
				if room>.39 or outward<=0.:continue
				# Steer early enough to spread the bend over adjacent joints.
				var allow=minf(maxf(room,0.),length*smoothstep(.02,.39,room))
				if outward<=allow:continue
				var tangent=UP.cross(n)
				var sign_t=signf(tangent.dot(planar))
				if absf(tangent.dot(planar))<.0002:sign_t=curl_sign
				if absf(last.dot(tangent))>.01:sign_t=signf(last.dot(tangent))
				if sign_t*at.dot(tangent)>reach-length:sign_t=-sign_t
				planar=n*allow+tangent*sign_t*sqrt(maxf(0.,length*length-allow*allow))
		next_dirs.append(planar.normalized() if length>.00001 else last)
		var goal=planar+UP*step.y
		at+=goal
		if goal.distance_squared_to(step)>.000000001:
			var swing=Basis(Quaternion(step.normalized(),goal.normalized()))
			bone.basis=inv.basis*swing*xf.basis*bone.basis
		bone.origin=inv*at
		d.rig.set_bone_pose(j,bone)
	tail_dirs=next_dirs

func update(dt):
	var active=b.phase in ["live","clinch","down"] and b.contacts.arms.size()==4
	var frame=b.pair.global_transform
	var loads=[0.,0.]
	var normals=[Vector3.ZERO,Vector3.ZERO]
	for s in cables:
		s.begin()
		if active:
			for i in 2:
				var d=b.dynamics[i]
				var hip=d.rig.global_transform*d.rig.get_bone_pose_position(d.hip)
				if hip.dot(s.normal)<1.76:continue
				for z in b.contacts.core[i]:s.capsule(i,z,frame)
				for k in 2:
					var arm=b.contacts.arms[2*i+k]
					for z in [arm.upper,arm.lower,arm.glove,arm.strap]:s.capsule(i,z,frame)
				if i==1:
					for bone in [93,96,99,102]:
						s.touch(1,d.rig.global_transform*d.rig.get_bone_pose_position(bone),.066)
				if b.series.striking and i==b.series.defender:b.series.load_rope(s)
				var force=0.
				for k in 4:
					force=maxf(force,s.load_at[i*4+k])
				if force>loads[i]:
					normals[i]=s.normal
					loads[i]=force
		s.animate(dt)
	for i in 2:
		var force=clampf(loads[i]/.18,0.,1.)
		peak=maxf(peak,loads[i])
		if b.phase in ["live","clinch","down"]:b.audio.rope_load(i,force,b.active_speed)
		contact[i]=force
		push[i]=push[i].lerp(normals[i]*force,1.-exp(-16.*dt))
		dwell[i]=dwell[i]+dt if force>.045 else 0.
		if dwell[i]>.225 and b.phase=="live" and b.walk.moving and not b.series.active:
			var hip=b.walk.pos[i].dot(normals[i])
			if hip<2.53:continue
			if dwell[i]<.225+dt and b.age-last_sound>.62:
				last_sound=b.age
				b.camera.kick=maxf(b.camera.kick,.0028*force)
			b.walk.rebound(i,normals[i],force)
