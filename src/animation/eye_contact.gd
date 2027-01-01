extends RefCounted
## Both combat rigs face a moving point between the opponent's eyes.
## Apply this before hit detection, so the muzzle and jaw follow the head.
var b
var neck=[Vector2.ZERO,Vector2.ZERO]
var eyes=Vector2.ZERO
var looking=[Vector3.ZERO,Vector3.ZERO]
var rocky_facing := Quaternion.IDENTITY
var tracking_rocky := false

func _init(game):
	b=game

func reset():
	neck.fill(Vector2.ZERO)
	looking.fill(Vector3.ZERO)
	eyes=Vector2.ZERO
	tracking_rocky=false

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

# Motor feedback runs after track(). Limit the final skull in the moving
# pair frame, before the muzzle colliders are sampled. A ring turn must
# not be interpreted as neck rotation. Leave falls and celebrations alone.
func steady_rocky(dt: float):
	var d=b.dynamics[1]
	if b.phase not in ["live","clinch"] or d.falling:
		tracking_rocky=false
		return
	var head: Transform3D=d.rig.get_bone_pose(d.skull)
	var neck_top: Vector3=d.rig.get_bone_pose_position(27)
	var upper: Vector3=neck_top-d.rig.get_bone_pose_position(26)
	var anchor=neck_top+upper
	var attached=anchor+(head.origin-anchor).limit_length(.032)
	var frame: Basis=d.actor.basis.orthonormalized()
	var current=frame*head.basis.orthonormalized()
	var rival=b.dynamics[0]
	var line: Vector3=rival.actor.transform*rival.rig.get_bone_pose_position(rival.skull)-d.actor.transform*attached
	# At close range the eye targets can cross. Keep looking down the
	# fighting line instead of following a target behind the muzzle.
	var close=b.phase=="clinch" or b.combat.pose_driver.grip_time>=0.
	var yaw_limit=.34 if close else .19
	var yaw=clampf(atan2(line.z,maxf(.32,-line.x)),-.27,.27)
	var tilt=clampf(atan2(line.y,maxf(.42,-line.x)),-.34,.22)
	var aim=Basis(Vector3.UP,-PI*.5+yaw)*Basis(Vector3.RIGHT,-tilt)
	var deviation=(aim.inverse()*current).get_euler()
	var bounds=Vector3(.19,yaw_limit,.15)
	var goal=(aim*Basis.from_euler(deviation.clamp(-bounds,bounds))).get_rotation_quaternion()
	if tracking_rocky:
		var distance=rocky_facing.angle_to(goal)
		if distance>.0001:
			goal=rocky_facing.slerp(goal,minf(1.,4.5*dt/distance)).normalized()
	tracking_rocky=true
	rocky_facing=goal
	var correction=frame.transposed()*Basis(goal)*current.transposed()*frame
	d.move_bones(d.head_bones,Transform3D(correction,attached-correction*head.origin))
	looking[1]=b.pair.global_basis.orthonormalized()*Basis(goal)*rotation(eyes).z
