extends RefCounted
## Human motion capture. Neutral axes are forward, up, boxer's right.
const Tape=preload("res://src/animation/data/capture_bank.gd")
const STUDY_TIME=12.4
var influence=1.
var used=[{},{}]
var peak=[0.,0.]
var max_contact_shift=0.
var selected=["",""]

# Each pair identifies a CMU recording and a frame with maximum reach.
# The shorter doubles have room for a different return trajectory.
func strike(key,kind,arm,index):
	if kind=="body":return [1,1257] if arm==0 else [0,981]
	if kind=="up":return [1,495]
	if kind=="hook":return [3,248] if arm==1 else [3,312]
	if key in ["Double","Pivot"]:
		return [4,211 if index==0 else 241] if arm==1 else [4,150]
	if key in ["OneTwo","Flurry","Sway"]:
		return [2,226 if index==0 else 416] if arm==1 else [2,317]
	if arm==1:return [0,651 if key=="Slip" else 303]
	return [1,612 if key!="Pull" else 553]

func apply(d,bout):
	if d.falling:return
	var study=bout.phase=="study"
	if not study and (bout.phase!="live" or influence<.001 or d.steps.events.is_empty()):return
	var t=bout.clip_time
	if study:
		var s=bout.phase_time
		var second=s>=6.2
		var part=fposmod(s,6.2)
		var clip=2 if second!=(d.id==0) else 4
		var fade=smoothstep(.02,.53,part)*(1.-smoothstep(5.64,6.18,part))
		var frame=lerpf(19.,763.,part/6.2) if clip==2 else lerpf(103.,723.,part/6.2)
		if clip==4 and part>5.85:frame=687.+(part-5.85)*99.
		drive(d,clip,frame,fade,-1,0.,true)
		return
	var chain=d.steps.events
	for index in chain.size():
		var e=chain[index]
		if e.size()<6:continue
		var dt=t-e[0]
		var pre=.352
		var post=.382
		if index>0:pre=minf(pre,(e[0]-chain[index-1][0])*.5)
		if index<chain.size()-1:post=minf(post,(chain[index+1][0]-e[0])*.5)
		if dt<=-pre or dt>=post:continue
		var arm=1 if e[5]>0 else 0
		var sample=strike(d.steps.active,e[4],arm,index)
		var a=smoothstep(-pre,-pre*.45,dt)*(1.-smoothstep(post*.46,post,dt))
		var contact=1.-smoothstep(.032,.19,absf(dt))
		# Keep special punch arcs and the defensive opponent on the paired tracks.
		var strength=.51 if e[4] in ["hook","up"] else .83
		var span=[31.,27.,37.,14.,14.][sample[0]]
		var frame=sample[1]+span*dt/(pre if dt<0. else post)
		drive(d,sample[0],frame,a*influence*strength,arm,contact,false)

func drive(d,which,frame,w,active,lock,study):
	if w<=.00001:return
	var data=Tape.sample(which,frame)
	var id=d.id
	selected[id]=Tape.NAMES[which]
	used[id][which]=true
	var f=d.facing
	var mirror=Vector3(f,1.,f)
	var rig=d.rig
	var hip=rig.get_bone_pose_position(d.hip)
	var chest=data[0]
	var head=data[1]
	var axis=data[2].slide(Vector3.UP)
	var recoil=data[3].limit_length(.073)*mirror
	var unit=axis*mirror
	var shoulders=[12,54] if id==1 else [6,12]
	var current=rig.get_bone_pose_position(shoulders[1])-rig.get_bone_pose_position(shoulders[0])
	var angle=current.slide(Vector3.UP).signed_angle_to(unit,Vector3.UP)
	angle=clampf(angle,-.84,.84)
	var rotation=Basis.from_euler(Vector3(f*chest.z*.38,angle*(.85 if study else .43),-f*(chest.x-.083)*.42)*w)
	var frame_x=d.pivot(hip,rotation)
	frame_x.origin+=recoil*w*(.83 if study else .47)
	var nod=d.pivot(rig.get_bone_pose_position(d.skull)-Vector3.UP*.135,Basis.from_euler(Vector3(head.z*.21*f,-angle*.62,-(head.x-.08)*.28*f)*w))
	d.move_bones(d.torso_bones,frame_x)
	d.move_bones(d.head_bones,frame_x*nod)
	for arm in 2:
		var old=d.hands[arm].position
		var j=shoulders[arm]
		var low=j+(1 if id==1 else 2)
		d.move_bones(d.right_arm if arm==0 else d.left_arm,frame_x)
		var s=rig.get_bone_pose_position(j)
		var e=rig.get_bone_pose_position(low)
		var a=d.arms
		var u=(data[4+2*arm]*mirror).normalized()
		var v=(data[5+2*arm]*mirror).normalized()
		var hand=s+u*a.length_a+v*a.length_b
		var blend=w*(1. if study or arm==active else .32)
		var wanted=(frame_x*old).lerp(hand,blend)
		if arm==active:wanted=wanted.lerp(old,lock)
		var path=wanted-s
		var dir=path.normalized()
		if dir.length_squared()<.9:dir=Vector3(f,0.,0.)
		var reach=clampf(path.length(),absf(a.length_a-a.length_b)+.025,a.length_a+a.length_b-.001)
		var glove=s+dir*reach
		var hint=(e-s).normalized().lerp(u,blend)
		var pole=hint.slide(dir)
		var backup=Vector3(-.25*f,-1.,(.56 if arm==0 else -.56)*f).slide(dir).normalized()
		pole=pole.lerp(backup,(1.-smoothstep(.04,.27,pole.length()))*.63)
		if pole.length_squared()<.001:pole=backup
		var elbow=a.elbow_ik(s,glove,pole)
		# The shoulders may move back just enough to keep the impact on the keyed spot.
		if arm==active and lock>0.:
			var correction=(old-glove)*lock
			var shift=correction.limit_length(.037)
			glove+=shift
			elbow+=shift
			rig.set_bone_pose_position(j,s+shift)
			if lock>.999:max_contact_shift=maxf(max_contact_shift,glove.distance_to(old))
		rig.set_bone_pose_position(low,e.lerp(elbow,smoothstep(.0,.32,blend)))
		d.hands[arm].position=old.lerp(glove,smoothstep(.0,.215,w))
		peak[id]=maxf(peak[id],d.hands[arm].position.distance_to(old))
