extends Skeleton3D
## The two fighters share a compact articulated skeleton. The actual character rigs keep
## their own authored tracks, wrist constraints, foot contacts and camera attachment.
const Active = preload("res://addons/active_ragdoll/active_ragdoll.gd")
const Profile = preload("res://addons/active_ragdoll/ragdoll_profile.gd")
const Builder = preload("res://addons/active_ragdoll/ragdoll_builder.gd")
const Impact = preload("res://addons/kickback/impact_profile.gd")
const NAMES = ["Hips","UpperChest","Head","RightUpperArm","RightLowerArm","RightHand","RightUpperLeg","RightLowerLeg","RightFoot","LeftUpperArm","LeftLowerArm","LeftHand","LeftUpperLeg","LeftLowerLeg","LeftFoot"]
const PARENTS = [-1,0,1,1,3,4,0,6,7,1,9,10,0,12,13]
const MASS = [16.,19.,5.,4.3,2.4,1.3,6.6,3.2,1.4,4.3,2.4,1.3,6.6,3.2,1.4]
const GROUP = ["spine","spine","head","arms","arms","arms","legs","legs","legs","arms","arms","arms","legs","legs","legs"]
# Impulse in Ns, transferred fraction, lift, loss of tone, balance loss, recovery rate.
const STRIKES = {
	"guard":[5.3,.27,.005,.35,.08,4.3],
	"jab":[10.0,.38,.03,.57,.17,3.65],
	"cross":[16.2,.43,.062,.76,.35,2.55],
	"hook":[17.8,.46,.035,.83,.50,2.37],
	"up":[17.2,.40,.73,.77,.39,2.46],
	"body":[23.0,.39,.01,.74,.57,2.23]
}
var controller
var sim
var bodies=[]
var goal=[]
var dyn
var bout
var running=false
var sync=true
var pending=[]
var profiles={}
var pulse=0.
var offset=Vector3.ZERO
var chest=Vector3.ZERO
var spin=Vector3.ZERO
var turn=Vector3.ZERO
var deflect=[Vector3.ZERO,Vector3.ZERO]
var inertia_peak=0.
var fired=0
var released=0
var risen=0
var mode="tracking"
var stored=[]
var was_paused=false
var time_in_mode=0.
var muscle_min=1.
var faults=0
var landing_targets=[]
var mat_error=0.
var airborne_error=0.
var fatigue=0.
var speed_factor=1.
var latest_point=Vector3.ZERO
var last_kind=""
var support_step=Vector3.ZERO
var balance_events=0

func points(j):
	return dyn.rig.global_transform*dyn.rig.get_bone_global_pose(j)

# Segment Y follows the line between joints, with anatomical twist from the animation.
func along(a,b):
	var axis=(b-a.origin).normalized()
	var basis0=a.basis.orthonormalized()
	if axis.length_squared()>.99:
		basis0=Basis(Quaternion(basis0.y,axis))*basis0
	return Transform3D(basis0.orthonormalized(),a.origin)

func targets():
	var roo=dyn.id==1
	var hip=points(dyn.hip).orthonormalized()
	var torso=points(6 if roo else 1).orthonormalized()
	if not roo:torso.origin+=torso.basis.y*.135
	var head=points(dyn.skull).orthonormalized()
	if roo:head.origin+=head.basis.z*.078
	head.origin-=head.basis.y*(.032 if roo else .061)
	goal=[along(hip,torso.origin),along(torso,head.origin),head]
	for i in 2:
		var arm=12+42*i if roo else 6+6*i
		var leg=69+12*i if roo else 3+6*i
		var elbow=points(arm+1 if roo else arm+2)
		var glove=dyn.hands[i].global_transform.orthonormalized()
		var wrist=glove.origin-(glove.origin-elbow.origin).normalized()*dyn.arms.cuff
		goal.append(along(points(arm),elbow.origin))
		goal.append(along(elbow,wrist))
		goal.append(along(Transform3D(glove.basis,wrist),glove.origin))
		var knee=points(leg+1)
		var foot=points(leg+2).orthonormalized()
		goal.append(along(points(leg),knee.origin))
		goal.append(along(knee,foot.origin))
		goal.append(foot)

func spec(i):
	var next
	var radius=.05
	var limits=[67,67]
	if i==0:
		next="UpperChest"
		radius=.11
	elif i==1:
		next=.315 if dyn.id else .266
		radius=.12
		limits=[39,44]
	elif i==2:
		next=.137
		radius=.117 if dyn.id else .105
		limits=[48,59]
	elif i in [3,4,6,7,9,10,12,13]:
		next=NAMES[i+1]
		var part=(i-3)%6
		radius=[.049,.041,0.,.068,.049][part]
		limits=[[89,83],[88,70],[],[77,61],[84,44]][part]
	else:
		next=.139 if i in [5,11] else .067
		radius=.054
		limits=[52,44]
	return {"to":next,"radius":radius,"mass":MASS[i]*(1.12 if dyn.id else 1.),"group":GROUP[i],"joint":"" if i==0 else "cone","limits":limits}

func fit_shape(i,pb):
	var c=pb.get_child(0)
	if i==2:
		var sphere=SphereShape3D.new()
		sphere.radius=.117 if dyn.id else .105
		c.shape=sphere
	elif i in [0,1,5,8,11,14]:
		var box=BoxShape3D.new()
		var local=Transform3D.IDENTITY
		if i<2:
			box.size=Vector3(.269,.179,.172) if i==0 else Vector3(.272,.278,.183)
			local.origin.y=.055 if i==0 else .138
		elif i in [5,11]:
			if not dyn.id:
				box.size=Vector3(.072,.10,.087)
				local.origin.y=.05
			else:
				box.size=Vector3(.096,.14,.112)
				local.origin.y=.068
		else:
			box.size=Vector3(.103,.078,.22)
			local.origin=Vector3(0,-.071,.048) if not dyn.id else Vector3(0,-.096,.103)
		c.shape=box
		c.transform=pb.body_offset.affine_inverse()*local
	pb.can_sleep=false

func setup(game,driver):
	bout=game
	dyn=driver
	targets()
	modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	var profile=Profile.new()
	profile.linear_damp=.17
	profile.angular_damp=.53
	for i in NAMES.size():
		add_bone(NAMES[i])
		var bone_transform=goal[i]
		var parent_index=PARENTS[i]
		if parent_index>=0:
			set_bone_parent(i,parent_index)
			bone_transform=goal[parent_index].affine_inverse()*bone_transform
		set_bone_rest(i,bone_transform)
		set_bone_pose(i,bone_transform)
		profile.bones[NAMES[i]]=spec(i)
	var built=Builder.build(self,profile,"Motors")
	sim=built.simulator
	for i in NAMES.size():
		var pb=built.bones[NAMES[i]]
		fit_shape(i,pb)
		bodies.append(pb)
	controller=Active.new()
	controller.name="ActiveRagdoll"
	add_child(controller)
	controller.setup(self,sim,built.bones)
	controller.add_target_modifier()
	# Separate Jolt layers keep the two driven rigs from fighting the swept
	# contact solver. Each rig may collide with its own non-adjacent links.
	controller.collision_layer=32 if dyn.id else 8
	controller.collision_mask=16
	controller.self_collision=true
	controller.frequency=16.
	controller.pin_rate=18.
	controller.pin_weights={"spine":.53,"head":.46,"legs":.42,"arms":.39}
	controller.stumble_min_speed=.28
	controller.stumble_time=.68
	controller.balance_max_drift=.35
	controller.max_angular_step=16.
	controller.balance_lost.connect(_balance_lost)
	for kind in STRIKES:
		var row=STRIKES[kind]
		var hit=Impact.create_melee()
		hit.profile_name=kind
		hit.base_impulse=row[0]
		hit.impulse_transfer_ratio=row[1]
		hit.upward_bias=row[2]
		hit.strength_reduction=row[3]
		hit.recovery_rate=row[5]
		profiles[kind]=hit
	start.call_deferred()

func _balance_lost():
	balance_events+=1
	if not dyn.falling:
		support_step=(dyn.actor.global_basis.inverse()*controller.drift()).limit_length(.055)

func start():
	if not is_inside_tree():return
	running=true
	recenter()

func clear():
	landing_targets.clear()
	sync=true
	pending.clear()
	pulse=0.
	fatigue=0.
	support_step=Vector3.ZERO
	offset=Vector3.ZERO
	chest=Vector3.ZERO
	spin=Vector3.ZERO
	turn=Vector3.ZERO
	deflect=[Vector3.ZERO,Vector3.ZERO]

func write_pose():
	for i in NAMES.size():
		var t=goal[i]
		if i>0:t=goal[PARENTS[i]].affine_inverse()*t
		set_bone_pose(i,t)
		controller._target_mod.targets[NAMES[i]]=goal[i]

func recenter():
	write_pose()
	if not controller.is_puppet():controller.puppet(true,controller.is_running())
	controller.set_physics_process(false)
	controller.strength=1.
	controller._prev_target_w.clear()
	controller._hold.clear()
	controller._stumble=false
	controller._getup_until=0.
	controller._fall_at=-1.
	controller._last_hit=-99.
	for i in bodies.size():
		var n=NAMES[i]
		controller._pin_mul[n]=1.
		controller._tone_mul[n]=1.
		controller.tone[n]=1.
		var b=bodies[i]
		var body_transform=goal[i]*b.body_offset
		b.global_transform=body_transform
		PhysicsServer3D.body_set_state(b.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,body_transform)
		b.linear_velocity=Vector3.ZERO
		b.angular_velocity=Vector3.ZERO
	mode="tracking"
	time_in_mode=0.
	sync=false

func impulse(kind,hand,power,blocked,contact_point=Vector3.INF,part=-1,inward=Vector3.ZERO):
	if dyn.gain<=0.:return
	var k="guard" if blocked else kind if profiles.has(kind) else "cross"
	var fist=bout.dynamics[1-dyn.id].hands[0 if hand<0 else 1]
	var at=contact_point if contact_point.is_finite() else fist.global_position+fist.global_basis.y.normalized()*.06
	var index=1 if kind=="body" else 2
	if part>=0 and part<bodies.size():index=part
	elif blocked:
		index=5 if dyn.hands[0].global_position.distance_to(at)<dyn.hands[1].global_position.distance_to(at) else 11
	pending.append([k,index,hand,power,at,inward])

func strike(job):
	if not controller.is_puppet():return
	var k=job[0]
	var part=job[1]
	var sign_side=job[2]
	var hit=profiles[k]
	var power=clampf(job[3]/6.1,.55,1.46)
	var exhausted=clampf((100.-bout.stamina[dyn.id])*.005+fatigue,0.,.75)
	var axis=Vector3(-dyn.facing,hit.upward_bias,.105*sign_side)
	if k=="hook":axis.z=sign_side*.89
	if k=="body":axis.y=-.09
	var direction=dyn.actor.global_basis.orthonormalized()*axis.normalized()
	# The contact normal is measured in world space before switching clips.
	# Let a glancing blow deflect the limb without reversing the punch.
	if not job[5].is_zero_approx():
		direction=direction.lerp(job[5],.48 if k=="guard" else .34).normalized()
	var force=direction*hit.base_impulse*power*dyn.gain*minf(1.,speed_factor)
	var center=bodies[part].global_position
	var contact=job[4]-center
	if contact.length_squared()<.00002:contact=Vector3(0,.025,.03*sign_side)
	latest_point=center+contact.limit_length(.104 if part==2 else .142)
	controller.hit_share=1.-hit.impulse_transfer_ratio
	controller.recover_rate=hit.recovery_rate*(1.-.4*exhausted)
	var release_weight=clampf(dyn.gain*hit.strength_reduction*(.88+.20*power+.13*exhausted),0.,.95)
	var balance=clampf(STRIKES[k][4]*power*(1.+.26*exhausted)*dyn.gain,0.,.82)
	controller.puppet_hit(NAMES[part],force,release_weight,balance,.036+.063*power,latest_point)
	fatigue=minf(.39,fatigue+power*(.019 if k=="guard" else .053))
	last_kind=k
	fired+=1
	pulse=.55 if k=="guard" else 1.

func transition(next):
	mode=next
	time_in_mode=0.
	match mode:
		"fall":
			controller.release("fall",dyn.actor.global_basis.orthonormalized()*Vector3(-dyn.facing*.56,-.44,0)*minf(1.,speed_factor))
			landing_targets.clear()
			released+=1
		"rise":
			controller.get_up(1.81,.58,true)
			controller.set_physics_process(false)
			landing_targets.clear()
			risen+=1
		"tracking":
			controller.strength=1.

func pause_switch(on):
	if was_paused==on:return
	was_paused=on
	if on:
		stored.clear()
		for b in bodies:
			stored.append([b.global_transform,b.linear_velocity,b.angular_velocity])
			b.custom_integrator=true
			b.linear_velocity=Vector3.ZERO
			b.angular_velocity=Vector3.ZERO
	else:
		for i in bodies.size():
			var b=bodies[i]
			b.custom_integrator=false
			b.global_transform=stored[i][0]
			PhysicsServer3D.body_set_state(b.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,stored[i][0])
			b.linear_velocity=stored[i][1]
			b.angular_velocity=stored[i][2]
		stored.clear()

# The two falls have opposite support strategies. Keep the released bodies close to
# the landing path using damped, bounded velocity changes. No body is teleported.
func guide_fall(dt):
	var loading=smoothstep(.082+.013*minf(speed_factor,1.),.082+.162*minf(speed_factor,1.),dyn.age)
	var next=[]
	for i in bodies.size():
		var b=bodies[i]
		var desired=(goal[i]*b.body_offset).origin
		next.append(desired)
		var delta=desired-b.global_position
		var carry=Vector3.ZERO
		if not landing_targets.is_empty():
			carry=((desired-landing_targets[i])/dt).limit_length(5.2)
		if i==2:
			if dyn.age>=1.15:mat_error=maxf(mat_error,delta.length())
			else:airborne_error=maxf(airborne_error,delta.length())
		# Soft grip on trunk and hips. Leave hands, tail and feet free to absorb the impact.
		var k=1. if i<3 else .58 if i in [3,6,9,12] else .35
		var ratio=1.-exp(-dt*39.*k*loading)
		var want=carry+(delta*17.).limit_length(5.6)
		var dv=((want-b.linear_velocity)*ratio).limit_length(74.*dt)
		b.linear_velocity+=dv
	landing_targets=next

func set_rate(target_rate):
	if is_equal_approx(speed_factor,target_rate):return
	var rate=clampf(target_rate,.25,1.35)
	for b in bodies:
		b.gravity_scale=rate*rate
		var ratio=rate/clampf(speed_factor,.25,1.35)
		b.linear_velocity*=ratio
		b.angular_velocity*=ratio
	speed_factor=target_rate

func _physics_process(dt):
	if not running:return
	pause_switch(bout.paused)
	if bout.paused:return
	if sync:recenter()
	write_pose()
	var playback_rate=1. if bout.phase in ["ready","end"] else bout.active_speed
	set_rate(playback_rate)
	var h=dt*playback_rate
	time_in_mode+=h
	fatigue=maxf(0.,fatigue-.039*h)
	for job in pending:strike(job)
	pending.clear()
	if dyn.falling and mode=="tracking" and dyn.age>=.082:
		transition("fall")
	elif mode=="fall" and not bout.knockout and (not dyn.falling or bout.clip_time>=2.74):
		transition("rise")
	elif mode=="rise" and not dyn.falling:
		transition("tracking")
	if mode=="rise":
		controller.strength=lerpf(.30,1.,smoothstep(0.,.58,time_in_mode))
	elif mode=="tracking":
		controller.strength=1.-fatigue*.14
	controller.step_muscles(h,dt)
	if mode=="fall":guide_fall(dt)
	for key in controller.tone:muscle_min=minf(muscle_min,controller.tone[key])
	read_feedback(dt,h)

func read_feedback(dt,h):
	var local=dyn.actor.global_basis.orthonormalized().transposed()
	var rate=1.-exp(-34.*dt)
	var offset_errors=[]
	for i in bodies.size():
		var b=bodies[i]
		var desired=goal[i]*b.body_offset
		var err=local*(b.global_position-desired.origin)
		offset_errors.append(err.limit_length(.16))
		if not b.global_transform.is_finite() or err.length()>5.5:
			faults+=1
			sync=true
			return
	var w=pulse
	if mode=="fall":w=maxf(w,lerpf(.76,.19,smoothstep(.22,.91,dyn.age)))
	if mode=="rise":w=maxf(w,.45*(1.-smoothstep(.25,1.05,time_in_mode)))
	w*=minf(1.,dyn.gain)
	offset=offset.lerp(offset_errors[2]*w,rate)
	chest=chest.lerp(offset_errors[1]*w,rate)
	spin=spin.lerp((local*bodies[2].angular_velocity).limit_length(10.)*w,rate)
	turn=turn.lerp((local*bodies[1].angular_velocity).limit_length(6.)*w,rate)
	for i in 2:
		deflect[i]=deflect[i].lerp(offset_errors[5+i*6]*w,rate)
	if controller.stumbling() and not dyn.falling:
		support_step=support_step.lerp((local*controller.drift()).limit_length(.05),rate)
	else:
		support_step=support_step.lerp(Vector3.ZERO,1.-exp(-11.*h))
	inertia_peak=maxf(inertia_peak,offset.length()+chest.length())
	pulse*=exp(-5.4*h)

func feed():
	targets()
	if not running:return
	# Keep all planted wrists and paws on their authored contact patch.
	var w=1.
	if dyn.falling:
		w=lerpf(1.,.15,smoothstep(.19,.51,dyn.age))
		if mode=="rise":w=lerpf(.15,.38,smoothstep(.04,.31,time_in_mode))*(1.-smoothstep(.84,1.26,time_in_mode))
	if w<=0. or (offset.length_squared()+chest.length_squared()+support_step.length_squared()<.00000003):return
	var pivot=dyn.rig.get_bone_pose_position(dyn.hip)
	var rot=Basis.from_euler((Vector3(chest.z*.63,0.,-chest.x*.65)+turn*.012).limit_length(.118)*w)
	var upper=Transform3D(rot,pivot-rot*pivot+(chest*.21+support_step*.43)*w)
	var head=dyn.rig.get_bone_pose_position(dyn.skull)
	var pitch=Basis.from_euler((Vector3(offset.z,0.,-offset.x)*1.12+spin*.015).limit_length(.147)*w)
	dyn.move_bones(dyn.torso_bones,upper)
	dyn.move_bones(dyn.head_bones,upper*Transform3D(pitch,head-pitch*head+offset*.16*w))
	for i in 2:
		dyn.move_bones(dyn.right_arm if i==0 else dyn.left_arm,upper)
		dyn.hands[i].transform=upper*dyn.hands[i].transform
		if not dyn.falling:
			dyn.hands[i].position+=deflect[i]*.32
