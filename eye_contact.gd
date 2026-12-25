extends RefCounted
## Both combat rigs face a moving point between the opponent's eyes.
## Apply this before hit detection, so the muzzle and jaw follow the head.
var b
var neck=[Vector2.ZERO,Vector2.ZERO]
var eyes=Vector2.ZERO
var looking=[Vector3.ZERO,Vector3.ZERO]

func _init(game):
	b=game

func reset():
	neck.fill(Vector2.ZERO)
	looking.fill(Vector3.ZERO)
	eyes=Vector2.ZERO

func angles(v):
	return Vector2(atan2(v.x,v.z),atan2(v.y,maxf(.001,Vector2(v.x,v.z).length())))

func rotation(v):
	return Basis(Vector3.UP,v.x)*Basis(Vector3.RIGHT,-v.y)

func track(dt):
	if b.phase not in ["live","intro","clinch","ready"]:
		reset()
		return
	var targets=[]
	for d in b.dynamics:
		var frame=d.rig.global_transform*d.rig.get_bone_pose(d.skull)
		targets.append(frame*(Vector3(0.,.068,.083) if d.id else Vector3(0.,.04,.057)))
	for i in 2:
		var d=b.dynamics[i]
		var rig=d.rig
		var skull=rig.get_bone_pose(d.skull)
		var parent=rig.global_transform
		var dir=targets[1-i]-targets[i]
		var distance=dir.length()
		var frame=(parent.basis*skull.basis).orthonormalized()
		var local=frame.transposed()*dir
		var tracking=smoothstep(.04,.31,distance)*(1.-smoothstep(.028,.19,d.neck.length())*.89)
		if b.phase=="clinch":tracking*=1.-.89*b.motion_layer.lock
		var aim=angles(local)
		var look=(aim*.82).clamp(Vector2(-.58,-.34),Vector2(.58,.47))*tracking
		if b.phase=="clinch":
			# As the gap closes, tuck the chin beside the opponent's shoulder
			# and angle the long muzzle off the line between the two heads.
			var clinch_turn=-b.motion_layer.grip_side*(.31 if i else .115)
			look.x=lerpf(look.x,clinch_turn,b.motion_layer.lock)
		neck[i]=neck[i].lerp(look,1.-exp(-14.*dt))
		var r=rotation(neck[i])
		var pivot=skull.basis.orthonormalized()
		var turn=pivot*r*pivot.transposed()
		d.move_bones(d.head_bones,d.pivot(skull.origin,turn))
		looking[i]=frame*r.z
		if i==1:
			var residual=angles(r.transposed()*local).limit_length(.225)*tracking
			eyes=eyes.lerp(residual,1.-exp(-29.*dt))
			var world=pivot*r
			var shift=world*rotation(eyes)*world.transposed()
			for j in [37,48]:
				var pose=rig.get_bone_pose(j)
				pose.basis=shift*pose.basis
				rig.set_bone_pose(j,pose)
			looking[i]=frame*r*rotation(eyes).z
