@tool
extends Node3D
## Independent follow-through for hair and the supported chest.
## The visible character uses only the author’s original deform rig and facial targets.
signal tissue_advanced(dt: float)
signal tissue_reset
const Spring = preload("res://src/physics/secondary_motion.gd")
@export_range(0.0,1.5,.05) var hair_response: float = 1.25
@export_range(0.0,2.0,.05) var chest_response: float = 1.5
var hair = Spring.new(Vector3(0.,-.12,-.088),2.38,.49,.058,.78)
var chest = Spring.new(Vector3(0.,.291,.131),4.12,.64,.0115,.275)
var blink = 0.0
var exhale = 0.0
var breath_phase = 0.0

var abs_shift=0.
var chains
var lids=0.
var jaw=0.
var soft=[Vector3.ZERO,Vector3.ZERO]
var middle=[Vector3.ZERO,Vector3.ZERO]
var abdominal_motion=Vector3.ZERO
var tissue=preload("res://src/physics/tissue_motion.gd").new()
var transfer
var flinch=0.
var smile=0.
var focus=0.
var strain=0.
var fear=0.
var loss=0.
var grit=0.
var relief=0.
var fatigue=0.
var breath=0.
var adjust=Vector2.ZERO
var keys={}
var swing_amount=0.
var trail_amount=0.
var sight=Vector2.ZERO
var gaze=Vector2.ZERO
var opponent: Skeleton3D

func _ready():
	if not Engine.is_editor_hint():
		# Keep the imported hairstyle from Boxer.scn visible; do not generate or
		# substitute a replacement mesh here.
		var original_hair := get_node_or_null("Hair") as MeshInstance3D
		if original_hair != null:
			original_hair.visible = true

		# Load the supplied nested ZIP/OBJ and attach it to the head bone.
		# Keep the original rigged hair as a fallback if import fails.
		var anime_hair_runtime := preload("res://src/fighters/rapi/anime_hair_runtime.gd").new()
		anime_hair_runtime.name = "AnimeHairRuntime"
		add_child(anime_hair_runtime)
		if anime_hair_runtime.install(self) and original_hair != null:
			original_hair.visible = false

		# Compress only the visible Rigify skin. Combat skeletons, hitboxes,
		# animation timing and foot IK remain in their original coordinate space.
		var visual_rig := get_node_or_null("Rigify") as Skeleton3D
		if visual_rig != null:
			visual_rig.scale = Vector3(0.96, 0.93, 0.96)
		opponent=get_node("../Rocky/Skeleton3D")
		transfer=preload("res://src/fighters/rapi/rigify_motion.gd").new(self)
		for j in $Body.get_blend_shape_count():
			keys[$Body.mesh.get_blend_shape_name(j)]=j
		chains=preload("res://src/physics/springs.gd").new()
		chains.name="ResponseRig"
		add_child(chains)
		chains.configure()

func restart():
	soft.fill(Vector3.ZERO)
	middle.fill(Vector3.ZERO)
	abdominal_motion=Vector3.ZERO
	tissue.reset()
	tissue_reset.emit()
	hair.reset()
	abs_shift=0.
	if chains:chains.reset_motion()
	chest.reset()
	blink = 0
	exhale = 0
	flinch=0.
	focus=0.
	strain=0.
	fear=0.
	loss=0.
	grit=0.
	relief=0.
	fatigue=0.
	breath=0.
	adjust=Vector2.ZERO
	smile=0.
	jaw=0.
	lids=0.
	swing_amount=0.
	trail_amount=0.
	sight=Vector2.ZERO
	gaze=Vector2.ZERO
	if transfer:
		transfer.hair_guard.reset()
		face()

func mood(game,dt):
	var tired=1.-game.stamina[0]*.01
	var hurt=1.-game.health[0]*.01
	var over=game.phase=="end"
	var resting=game.phase=="break"
	var won=game.winner==0
	var defeat=over and game.winner==1 and not game.knockout
	var active=game.phase in ["live","clinch"]
	var progress=game.phase_time
	var threat=0.
	var punching=0.
	if active:
		for e in game.Motion.BOOK[game.current].events:
			if e[1] not in ["hit","guard","miss"]:continue
			var u=e[0]-game.clip_time
			if u<-.18 or u>.41:continue
			var pulse=smoothstep(-.18,.06,u)*(1.-smoothstep(.06,.41,u))
			if e[2]==0:punching=maxf(punching,pulse)
			else:threat=maxf(threat,pulse)
	var tired_face=smoothstep(.13,.96,hurt*.86+tired*.39)
	fatigue=lerpf(fatigue,tired_face,1.-exp(-3.2*dt))
	strain=lerpf(strain,tired_face if active else .42*tired_face if resting else 0.,1.-exp(-5.*dt))
	loss=lerpf(loss,1. if defeat else .29 if resting and game.winner==1 else 0.,1.-exp(-3.4*dt))
	relief=lerpf(relief,.38 if resting and won else 0.,1.-exp(-2.2*dt))
	grit=lerpf(grit,punching,1.-exp(-19.*dt))
	fear=lerpf(fear,threat*(.22+.78*strain),1.-exp(-17.*dt))
	var nod=Vector2.ZERO
	if defeat:
		nod=Vector2(.11*sin(progress*1.72),-.38+.051*sin(progress*2.35))
	elif over and won:
		nod=Vector2(.14*sin(progress*1.6),.089+.057*sin(progress*3.1))
	elif resting:
		nod=Vector2(.116*sin(progress*.92),-.105-fatigue*.17+.048*sin(breath_phase))
	adjust=adjust.lerp(nod,1.-exp(-3.2*dt))

func follow(dt,age,energy,eyes_closed,voiced=0.0,celebrating=false,fighting=false):
	if dt <= .000001: return
	var head = $Skeleton3D.global_transform*$Skeleton3D.get_bone_global_pose(2)
	var thorax = $Skeleton3D.global_transform*$Skeleton3D.get_bone_global_pose(1)
	var tips = hair.update(dt,head,4.0)*hair_response
	var upper = chest.update(dt,thorax,1.5)
	chains.tick(head,thorax,dt)
	var m=chains.motion
	tips=(tips*.95+m[0]*.41*hair_response).limit_length(.053)
	upper=(upper*.98+(m[1]+m[2])*.133).limit_length(.014)
	tissue.advance(dt,thorax,upper,m)
	apply_tissue()
	abs_shift=lerpf(abs_shift,clampf(m[3].z*31.+upper.z*31.+.22*sin(breath_phase),-1.,1.),1.-exp(-22.*dt))
	var off_mat = smoothstep(.20,.43,head.origin.y)
	# Suppress hair travel through the floor while the head is supported.
	var swing = clampf(tips.x/.04,-1.,1.)*lerpf(.36,1.,off_mat)
	var trail = clampf(tips.z/.04,-1.,.72)*lerpf(.14,1.,off_mat)
	blink = maxf(0,blink-4.9*dt)
	exhale = maxf(0,exhale-2.65*dt)
	var rhythm=age+1.13+.34*sin(age*.86)
	var closed=1.-smoothstep(.01,.083+.035*fatigue,absf(fposmod(rhythm,3.82)-.124))
	var effort = 1.0-energy*.01
	breath_phase += dt*TAU*(.32+effort*.22+fatigue*.145)
	breath=.5+.5*sin(breath_phase)
	var droop=loss*(.27+.18*breath)+fatigue*.138+grit*.155+fear*.18
	lids=1.0 if eyes_closed else maxf(maxf(blink,closed),minf(droop,.72))
	jaw=maxf(voiced,exhale+.13*effort)
	swing_amount=swing
	trail_amount=trail
	flinch=move_toward(flinch,0.,dt*2.7)
	smile=move_toward(smile,1. if celebrating else 0.,dt*2.1)
	focus=move_toward(focus,1. if fighting else 0.,dt*3.1)
	if eyes_closed:jaw=0.
	else:jaw=clampf(jaw+.03+.08*breath*(.24+effort)+(.062+.35*breath)*fatigue+.08*loss,0.,1.)
	# Keep the chin tucked while looking at the opponent. Let recoil and falls take over.
	var look=Vector2.ZERO
	if fighting and not eyes_closed:
		var aim=opponent.global_transform*opponent.get_bone_global_pose(28)*Vector3(0.,.068,.083)
		var offset=head.affine_inverse()*aim-Vector3(0.,.04,.057)
		var engage=smoothstep(.95,1.30,head.origin.y)*smoothstep(.10,.51,offset.z)*(1.-flinch)
		look=Vector2(atan2(offset.x,offset.z),atan2(offset.y,Vector2(offset.x,offset.z).length()))*engage
	var neck=Vector2(clampf(look.x*.4,-.115,.115),clampf(look.y*.65,-.10,.275))
	sight=sight.lerp(neck+adjust,1.-exp(-12.*dt))
	var eye_shift=((look-sight).limit_length(.225) if fighting else Vector2(0.,-.115*loss))*(1.-lids)
	gaze=gaze.lerp(eye_shift,1.-exp(-23.*dt))
	face()
	sync_pose(dt)
	tissue_advanced.emit(dt)

func body_hit(world_point,world_direction,strength):
	var thorax=($Skeleton3D.global_transform*$Skeleton3D.get_bone_global_pose(1)).orthonormalized()
	var point=thorax.affine_inverse()*world_point if world_point.is_finite() else Vector3(0.,.135,.121)
	tissue.strike(point,thorax.basis.transposed()*world_direction,strength)

func apply_tissue():
	for j in 2:
		middle[j]=tissue.displacement(j,chest_response)
		soft[j]=tissue.displacement(j+2,chest_response)
	abdominal_motion=tissue.displacement(4,chest_response)

func sync_pose(dt: float = 1.0 / 60.0):
	transfer.update(soft,middle,swing_amount,trail_amount,sin(breath_phase),sight,gaze,dt)

func expression(key,weight):
	$Body.set_blend_shape_value(keys[key],clampf(weight,0.,1.))

func face():
	# Share weight between the original 13 face shapes. A flinch interrupts
	# expression, and a full blink completely covers the open-eye shapes.
	var opened=1.-lids
	var happy=clampf(smile*(.88+.12*breath)+relief,0.,1.)*(1.-flinch)
	var calm=(1.-flinch)*(1.-happy)
	var hurt=clampf(.57*strain+.72*loss+.25*fear,0.,1.)
	var pain=flinch+calm*hurt
	var set_brow=focus*(1.-hurt)*calm
	var guarded=clampf(.65*grit+.18*fear,0.,1.)
	expression("KK Eyes_default_cl",lids*(1.-flinch))
	expression("KK Eyes_squeeze_cl",lids*flinch)
	expression("KK Eyes_serious_op",opened*set_brow*(.67+.28*guarded))
	expression("KK Eyes_pain_op",opened*pain)
	expression("KK Eyes_smile_op",opened*happy*.93)
	expression("KK Eyebrows_serious_op",set_brow*(.54-.25*guarded))
	expression("KK Eyebrows_angry_op",flinch*.62+guarded*calm*.68)
	expression("KK Eyebrows_worried_op",flinch*.25+calm*clampf(.46*strain+.98*loss+.31*fear,0.,1.))
	expression("KK Mouth_smile_op",happy*(.86+.12*breath))
	var open=jaw*(1.-happy)
	expression("KK Mouth_a_small_op",open*(.76-.34*loss))
	expression("KK Mouth_u_small_op",open*(.22+.33*loss))
	expression("KK Mouth_angry_op",(flinch*.8+calm*(.41*grit+.16*strain))*(1.-jaw))
	expression("KK Mouth_serious_2_cl",(set_brow*.49+loss*.74*calm)*(1.-jaw))
