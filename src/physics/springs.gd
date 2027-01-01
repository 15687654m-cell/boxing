extends Skeleton3D
## A small independent rig transfers native spring joint deflection to the skinned mesh and its fabric.
var sim = SpringBoneSimulator3D.new()
var ends = [Vector3(0,-.31,-.07), Vector3(-.004,-.05,.078),Vector3(.004,-.05,.078), Vector3(0,-.105,.043)]
var motion = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var lower=Vector3.ZERO
var force=Vector3.ZERO
var warming=true
var callbacks=0

func configure():
	modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var names=["Locks","ChestL","ChestR","Abs"]
	for i in 4:
		var b=i*3
		for suffix in ["Mount","Pivot","Tip"]:
			add_bone(names[i]+suffix)
		set_bone_parent(b+1,b)
		set_bone_parent(b+2,b+1)
		set_bone_rest(b+2,Transform3D(Basis.IDENTITY,ends[i]))
		set_bone_pose_position(b+2,ends[i])
	add_bone("LocksEnd")
	set_bone_parent(12,2)
	add_child(sim)
	sim.name="Follow"
	sim.set_setting_count(4)
	for i in 4:
		sim.set_root_bone(i,3*i+1)
		sim.set_end_bone(i,3*i+2)
		sim.set_extend_end_bone(i,false)
		sim.set_stiffness(i,[3.5,6.1,6.1,7.8][i])
		sim.set_drag(i,[.36,.55,.55,.64][i])
		sim.set_gravity(i,[.12,.031,.031,.025][i])
		sim.set_radius(i,.012)
	sim.set_end_bone(0,12)
	tune()
	sim.modification_processed.connect(sample)

func tune():
	# A shorter upper link controls the roots. Long tips have their own inertia.
	var length_factor=.53
	ends[0]=Vector3(0,-.174,-.049)*length_factor
	lower=Vector3(0,-.19,-.026)*length_factor
	set_bone_rest(2,Transform3D(Basis.IDENTITY,ends[0]))
	set_bone_pose_position(2,ends[0])
	set_bone_rest(12,Transform3D(Basis.IDENTITY,lower))
	set_bone_pose_position(12,lower)
	sim.set_stiffness(0,5.1)
	sim.set_drag(0,.50)
	reset_motion()

func struck(direction,amount):
	force=(force+direction*clampf(amount,0.,1.4)*2.1).limit_length(2.85)

func sample():
	callbacks+=1
	for i in 4:
		var b=3*i
		var m=get_bone_global_pose(b).affine_inverse()*get_bone_global_pose(b+2).origin
		if i==0:
			var end=get_bone_global_pose(0).affine_inverse()*get_bone_global_pose(12).origin
			motion[0]=((m-ends[0])*.48+(end-ends[0]-lower)*.52).limit_length(.109)
		else:
			motion[i]=(m-ends[i]).limit_length(.024)

func reset_motion():
	force=Vector3.ZERO
	warming=true
	motion.fill(Vector3.ZERO)

func tick(head,torso,dt):
	for i in 4:
		var t=head if i==0 else torso
		var local=global_transform.affine_inverse()*t
		local.origin+=local.basis*[Vector3(0,.044,-.086),Vector3(-.086,.266,.100),Vector3(.086,.266,.100),Vector3(0,.116,.075)][i]
		set_bone_pose(i*3,local.orthonormalized())
	if warming:
		sim.reset()
		warming=false
	sim.set_external_force(force)
	force*=exp(-17.*dt)
	advance(minf(.042,dt))
