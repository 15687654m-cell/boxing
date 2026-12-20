@tool
extends Node3D
## Independent follow-through for hair and the supported chest.
## The visible character uses only the author’s original deform rig and facial targets.
const Spring = preload("res://secondary_motion.gd")
@export_range(0.0,1.5,.05) var hair_response: float = 1.0
@export_range(0.0,1.5,.05) var chest_response: float = 1.0
var hair = Spring.new(Vector3(0.,-.12,-.088),2.62,.55,.045,.67)
var chest = Spring.new(Vector3(0.,.291,.131),4.12,.64,.0115,.275)
var blink = 0.0
var exhale = 0.0
var breath_phase = 0.0

var abs_shift=0.
var chains
var lids=0.
var jaw=0.
var soft=[Vector3.ZERO,Vector3.ZERO]
var soft_v=[Vector3.ZERO,Vector3.ZERO]
var transfer
var flinch=0.
var smile=0.
var focus=0.
var keys={}
var swing_amount=0.
var trail_amount=0.
var sight=Vector2.ZERO
var gaze=Vector2.ZERO
var opponent: Skeleton3D

func _ready():
	if not Engine.is_editor_hint():
		opponent=get_node("../Rocky/Skeleton3D")
		transfer=preload("res://rigify_motion.gd").new(self)
		for j in $Body.get_blend_shape_count():
			keys[$Body.mesh.get_blend_shape_name(j)]=j
		chains=preload("res://springs.gd").new()
		chains.name="ResponseRig"
		add_child(chains)
		chains.configure()

func restart():
	soft.fill(Vector3.ZERO)
	soft_v.fill(Vector3.ZERO)
	hair.reset()
	abs_shift=0.
	if chains:chains.reset_motion()
	chest.reset()
	blink = 0
	exhale = 0
	flinch=0.
	focus=0.
	smile=0.
	jaw=0.
	lids=0.
	swing_amount=0.
	trail_amount=0.
	sight=Vector2.ZERO
	gaze=Vector2.ZERO
	if transfer:face()

func follow(dt,age,energy,eyes_closed,voiced=0.0,celebrating=false,fighting=false):
	if dt <= .000001: return
	var head = $Skeleton3D.global_transform*$Skeleton3D.get_bone_global_pose(2)
	var thorax = $Skeleton3D.global_transform*$Skeleton3D.get_bone_global_pose(1)
	var tips = hair.update(dt,head,4.0)*hair_response
	var upper = chest.update(dt,thorax,1.5)*chest_response
	chains.tick(head,thorax,dt)
	var m=chains.motion
	tips=(tips*.95+m[0]*.41*hair_response).limit_length(.053)
	upper=(upper*.98+(m[1]+m[2])*.133*chest_response).limit_length(.014)
	abs_shift=lerpf(abs_shift,clampf(m[3].z*31.+upper.z*31.+.22*sin(breath_phase),-1.,1.),1.-exp(-22.*dt))
	var off_mat = smoothstep(.20,.43,head.origin.y)
	# Suppress hair travel through the floor while the head is supported.
	var swing = clampf(tips.x/.04,-1.,1.)*lerpf(.36,1.,off_mat)
	var trail = clampf(tips.z/.04,-1.,.72)*lerpf(.14,1.,off_mat)
	blink = maxf(0,blink-4.9*dt)
	exhale = maxf(0,exhale-2.65*dt)
	var closed = 1.0-smoothstep(.011,.09,abs(fmod(age+1.13,3.82)-.09))
	var effort = 1.0-energy*.01
	breath_phase += dt*TAU*(.32+effort*.22)
	lids=1.0 if eyes_closed else maxf(blink,closed)
	jaw=maxf(voiced,exhale+.13*effort)
	# Two damped local fields with a weak coupling across the upper body.
	# Every displacement is in the body's frame, including the fabric.
	var prev=soft.duplicate()
	for j in 2:
		var target=(upper*.77+m[j+1]*.34*chest_response).limit_length(.018)
		var count=maxi(1,ceili(dt*120.))
		var h=dt/count
		for iter in count:
			var accel=(target-soft[j])*912.-soft_v[j]*36.+(prev[1-j]-soft[j])*86.
			soft_v[j]=(soft_v[j]+accel*h).limit_length(.53)
			soft[j]=(soft[j]+soft_v[j]*h).limit_length(.018)
		if chest_response==0.:
			soft[j]=Vector3.ZERO
			soft_v[j]=Vector3.ZERO
	swing_amount=swing
	trail_amount=trail
	flinch=move_toward(flinch,0.,dt*2.7)
	smile=move_toward(smile,1. if celebrating else 0.,dt*2.1)
	focus=move_toward(focus,1. if fighting else 0.,dt*3.1)
	if eyes_closed:jaw=0.
	else:jaw=clampf(jaw+.03+.08*(.5+.5*sin(breath_phase))*(.24+effort),0.,1.)
	# Keep the chin tucked while looking at the opponent. Let recoil and falls take over.
	var look=Vector2.ZERO
	if fighting and not eyes_closed:
		var aim=opponent.global_transform*opponent.get_bone_global_pose(28).origin
		var offset=head.affine_inverse()*aim
		var engage=smoothstep(.95,1.30,head.origin.y)*smoothstep(.10,.51,offset.z)*(1.-flinch)
		look=Vector2(atan2(offset.x,offset.z),atan2(offset.y,Vector2(offset.x,offset.z).length()))*engage
	var neck=Vector2(clampf(look.x*.4,-.115,.115),clampf(look.y*.65,-.10,.275))
	sight=sight.lerp(neck,1.-exp(-12.*dt))
	var eye_shift=(look-sight).limit_length(.118)*(1.-lids)
	gaze=gaze.lerp(eye_shift,1.-exp(-23.*dt))
	face()
	sync_pose()

func sync_pose():
	transfer.update(soft,swing_amount,trail_amount,sin(breath_phase),sight,gaze)

func expression(key,weight):
	$Body.set_blend_shape_value(keys[key],clampf(weight,0.,1.))

func face():
	# Closed lids, expression and speech each share a limited weight budget.
	var opened=1.-lids
	var calm=(1.-flinch)*(1.-smile)
	expression("KK Eyes_default_cl",lids*(1.-flinch))
	expression("KK Eyes_squeeze_cl",lids*flinch)
	expression("KK Eyes_serious_op",opened*focus*calm*.68)
	expression("KK Eyes_pain_op",opened*flinch)
	expression("KK Eyes_smile_op",opened*smile*.7)
	expression("KK Eyebrows_serious_op",focus*calm*.44)
	expression("KK Eyebrows_angry_op",flinch*.42)
	expression("KK Eyebrows_worried_op",flinch*.21)
	expression("KK Mouth_smile_op",smile*.71)
	expression("KK Mouth_a_small_op",jaw*(1.-smile)*.74)
	expression("KK Mouth_u_small_op",jaw*(1.-smile)*.24)
	expression("KK Mouth_angry_op",flinch*(1.-jaw)*.75)
	expression("KK Mouth_serious_2_cl",focus*calm*(1.-jaw)*.51)
