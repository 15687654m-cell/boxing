extends RefCounted
## The AnimationPlayers keep the existing paired steps and timing.
## ACCAD supplies the extra body tracks and the two arm chains.
const Source=preload("res://src/animation/capture/recorded_arms.gd")
const BASE={"DuckLeft":"Hook","DuckRight":"Cross","BodyHookLeft":"Hook","BodyHookRight":"Body"}
const LABEL={
	"DuckLeft":"Нырок влево под боковой удар",
	"DuckRight":"Нырок вправо под прямой удар",
	"BodyHookLeft":"Левый боковой по рёбрам",
	"BodyHookRight":"Правый боковой по рёбрам"
}
var code=""
var key=""
var events=[]
var duck=false
var ribs=false
var attacker=-1
var hand=-1
var impact=0.
var actor=-1

func base(request):
	return request.left(2)+BASE[request.substr(2)] if request.substr(2) in BASE else request

func begin(request,book):
	code=request
	key=request.substr(2) if request.substr(2) in BASE else ""
	var backing=base(request)
	var info=book[backing]
	events=info.events
	duck=key.begins_with("Duck")
	ribs=key.begins_with("BodyHook")
	actor=-1
	attacker=-1
	if key.is_empty():return backing
	attacker=int(info.id)
	actor=1-attacker if duck else attacker
	hand=int(key.ends_with("Left"))
	# Never edit the original paired animation's shared event array.
	events=info.events.duplicate(true)
	for e in events:
		if e[1]!="hit":continue
		impact=e[0]
		if ribs:
			e[4]="body"
			e[5]=1 if hand else -1
	return backing

func weight(dt):
	return smoothstep(-.52,-.23,dt)*(1.-smoothstep(.25,.55,dt))

func sample_time(dt):
	var clip:Animation=Source.BANK.get_animation(key)
	return clampf(Source.MARK[key]*clip.step+dt*(1.12 if ribs else .96),0.,clip.length)

func track(clip,j,t,facing):
	return clip.position_track_interpolate(j,t)*Vector3(facing,1.,facing)

func body(d,b):
	if d.id!=actor or d.falling or b.phase!="live":return
	var dt=b.boxing.sample_time(b.clip_time)-impact
	var w=weight(dt)
	if w<.00001:return
	var clip:Animation=Source.BANK.get_animation(key)
	var t=sample_time(dt)
	var f=d.facing
	var root=track(clip,4,t,f)
	var neutral=track(clip,5,0.,f)
	var spine=track(clip,5,t,f)
	var line=track(clip,6,t,f).slide(Vector3.UP).normalized()
	var start=track(clip,6,0.,f).slide(Vector3.UP).normalized()
	var yaw=start.signed_angle_to(line,Vector3.UP)
	if ribs:
		var right=d.rig.get_bone_pose_position(b.motion_layer.shoulder(d,0))
		var left=d.rig.get_bone_pose_position(b.motion_layer.shoulder(d,1))
		yaw=(right-left).slide(Vector3.UP).normalized().signed_angle_to(line,Vector3.UP)
	# Scale root travel to the stance. The paired step already supplies
	# most of a hook's lunge, but a duck needs the full knee bend.
	var shift=root*(Vector3(.32,1.,.51) if duck else Vector3(1.0 if d.id else .57,.40,.29))*w
	var lean=Quaternion(neutral.normalized(),spine.normalized())
	var rotation=Basis(Quaternion.IDENTITY.slerp(lean,w*(.80 if duck else .52)))
	rotation*=Basis(Vector3.UP,yaw*w*(.58 if duck else .80))
	var hip=d.rig.get_bone_pose_position(d.hip)
	var pelvis=d.pivot(hip,Basis(Vector3.UP,.27*yaw*w))
	pelvis.origin+=shift
	var top=d.pivot(hip,rotation)
	top.origin+=shift
	d.move_bones([d.hip],pelvis)
	d.move_bones(d.torso_bones,top)
	d.move_bones(d.head_bones,top)
	for i in 2:
		d.move_bones(d.left_arm if i else d.right_arm,top)
		d.hands[i].transform=top*d.hands[i].transform
		var j=69+12*i if d.id else 3+6*i
		d.steps.align(j,pelvis*d.rig.get_bone_pose_position(j),d.rig.get_bone_pose_position(j+2))

func pose(d,k,pair,layer,t):
	if d.id!=actor and not ribs:return
	var dt=t-impact
	var w=weight(dt)
	if w<=0.:return
	if d.id==actor:
		layer.library.overlay(pair,layer.library.sample_arm(d,k,key,sample_time(dt)),w)
	else:
		# A high guard opens a line to the ribs. The forearm still
		# blocks if the punch actually runs into it.
		layer.library.overlay(pair,layer.library.around(d,k,"BlockMiddleHigh",dt),.65*w)

# Aim at the side of the torso capsule. Leave a moving target free to
# dodge or intercept the glove. Scoring uses the normal swept hit test.
func rib_axis(f):
	return Vector3(-.25*f,0.,(.968 if hand==0 else -.968)*f).normalized()

func anchor(d,b,k,elbow,goal,t):
	if not ribs:return goal
	var dt=t-impact
	if d.id!=attacker:
		var head=d.rig.get_bone_pose_position(d.skull)
		var shield=head+Vector3(d.facing*(.195 if d.id else .143),.024,d.facing*(.155 if k==0 else -.155))
		return goal.lerp(shield,.90*weight(dt))
	if hand!=k:return goal
	var w=smoothstep(-.365,-.047,dt)*(1.-smoothstep(.032,.27,dt))
	if w<=0.:return goal
	var foe=b.dynamics[1-attacker]
	var frame=d.actor.transform.affine_inverse()*foe.actor.transform
	var p:Vector3
	if foe.id:
		p=foe.rig.get_bone_pose_position(6).lerp(foe.rig.get_bone_pose_position(9),.48)
	else:
		p=foe.rig.get_bone_pose(1).orthonormalized()*Vector3(0.,.133,.01)
	var surface=frame*p+rib_axis(d.facing)*((.152 if foe.id else .11)+d.arms.pad_radius)
	var center=surface-(surface-elbow).normalized()*d.arms.front
	return goal.lerp(center,w)

func guide_ribs(solver,arm,dt):
	var f=solver.game.dynamics[attacker].facing
	var other=1-attacker
	var rib=solver.core[other][3 if other else 2]
	var axis=rib_axis(f)
	var point=rib.a.lerp(rib.b,.48 if other else .012)+axis*(rib.r+arm.glove.r+.001)
	var w=smoothstep(-.28,-.028,dt)*(1.-smoothstep(.024,.225,dt))
	var delta=(point-arm.glove.a).limit_length(.44)*w
	arm.hand+=delta
	arm.elbow+=delta*.44
	arm.force=w
	arm.fit()
