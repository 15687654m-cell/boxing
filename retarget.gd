extends RefCounted
# Map the source joints to the two rigs. All targets are in formation space.
const Source=preload("res://mocap.gd")
const WINS=["victory","victory-fist-pump","cheer-two-arms"]
var game
# The seat is permanent. Its local +X faces the centre of the ring.
const CORNER_ANGLE=PI*.25
const SEAT_DISTANCE=3.54
var chair
var seating=0.
var clip="sitting-idle"
var u=0.
var animal_u=0.
var rest_forward=0.
var rest_wipe=0.
var rest_glance=0.

func _init(bout):
	game=bout
	chair=preload("res://corner_chair.gd").new()
	bout.add_child(chair)
	chair.rotation.y=CORNER_ANGLE
	chair.position=-chair.basis.x*SEAT_DISTANCE
	chair.show()

func inside(time,lead):
	if time<-.34 or time>.43:return Vector3.ZERO
	var name="punch-jab" if lead==0 else "punch-cross"
	var mark=.26 if lead==0 else .30
	var v=lerpf(0.,mark,(time+.34)/.34) if time<0. else lerpf(mark,1.,time/.43)
	var wind=smoothstep(-.34,-.16,time)*(1.-smoothstep(-.16,.0,time))
	var reach=Source.at(name,v,7 if lead==0 else 4)-Source.at(name,v,0)
	var a=clampf((reach.x-(.31 if lead==0 else .16))/(.416 if lead==0 else .555),0.,1.)
	var swing=Source.at("melee-hook",.45+v*.54,4)-Source.at("melee-hook",.45+v*.54,0)
	var window=smoothstep(-.17,.0,time)*(1.-smoothstep(.0,.32,time))
	return Vector3(a*window,wind,clampf(swing.z*.22,-.035,.10)*window)

func seated_track(t,entry,leaving):
	var descent=entry-.38
	var start=leaving-.93
	animal_u=fposmod(t/Source.duration("sit"),1.)
	var rest_cycle=fposmod(maxf(0.,t-entry),9.43)
	rest_forward=smoothstep(.72,1.42,rest_cycle)*(1.-smoothstep(2.44,3.10,rest_cycle))
	rest_wipe=smoothstep(3.42,4.14,rest_cycle)*(1.-smoothstep(5.15,5.92,rest_cycle))
	rest_glance=smoothstep(6.35,7.02,rest_cycle)*(1.-smoothstep(8.20,8.94,rest_cycle))
	if t<descent+1.23:
		clip="sitting-enter"
		u=clampf((t-descent)/1.23,0.,1.)
	elif t<start:
		clip="sitting-idle"
		u=fposmod((t-descent-1.23)/Source.duration(clip),1.)
	else:
		clip="sitting-exit"
		u=clampf((t-start)/1.04,0.,1.)
	seating=smoothstep(descent,descent+.69,t)*(1.-smoothstep(start+.43,start+1.04,t))

func sit(d,t,entry,leaving):
	seated_track(t,entry,leaving)
	if seating<=.00001:return
	var rig=d.rig
	var animal=d.id==1
	var f=d.facing
	var hips=rig.get_bone_pose_position(d.hip)
	var root=Source.at(clip,u,0)
	var head=Source.at(clip,u,1)-root
	var depth=clampf((.884-root.y)/.345,0.,1.)
	var fox=Source.at("sit",animal_u,0)
	var nose=Source.at("sit",animal_u,1)-fox
	var pause=fposmod(t-entry,9.43)
	var ease=smoothstep(1.04,1.79,pause)*(1.-smoothstep(2.32,3.31,pause))
	var scan=smoothstep(4.08,4.91,pause)*(1.-smoothstep(5.58,6.73,pause))
	var shift=lerpf(.43,(root.x+.33)*.39,smoothstep(.0,.93,depth))
	var goal:Vector3
	var goal_world:Vector3
	if animal:
		# Rocky's target is authored in Formation space.
		goal=Vector3(1.94,.852-depth*.583+(fox.y-.39)*.3,0.)
		goal_world=game.pair.to_global(goal)
	else:
		# Shiho's pelvis target is authored in the chair's own frame. Convert
		# it through world space because the chair and fighter have different
		# parents and the fighter turns toward the corner during the break.
		goal=Vector3(.032,.565+(root.y-.54)*.98,0.)
		# Keep the hip at the authored cushion height. Raising it by another
		# 3.5 cm put the pelvis just outside the chair-height tolerance.
		goal.x+=.03*depth
		goal_world=chair.to_global(goal)
	# Bone pose positions belong to Skeleton3D local space, not Actor space.
	# Include the skeleton's own transform, Formation translation, and turn.
	var rig_inverse=rig.global_transform.affine_inverse()
	var local_goal=rig_inverse*goal_world
	var center=hips.lerp(local_goal,seating)
	var motion=Transform3D(Basis.IDENTITY,center-hips)
	d.move_bones(range(rig.get_bone_count()),motion)
	for hand in d.hands:hand.position+=motion.origin
	var spine=rig.get_bone_pose_position(d.skull)-center
	var desire=atan2(nose.x,nose.y)*.45 if animal else atan2(head.x,head.y)
	var tilt=atan2(f*spine.x,spine.y)
	desire+=(.085*ease-.13*scan) if not animal else (.042*ease-.19*scan)
	desire+=rest_glance*(.12 if animal else -.09)
	var yaw=scan*(.113 if animal else -.089)+rest_glance*.12+rest_wipe*.025
	var pitch=-f*(desire-tilt+(rest_forward*.14+rest_wipe*.08)*seating)*seating
	var roll=(rest_forward*.045+rest_wipe*.018)*seating
	var bend=d.pivot(center,Basis(Vector3.UP,yaw*seating)*Basis(Vector3.BACK,pitch)*Basis(Vector3.RIGHT,roll))
	d.move_bones(d.torso_bones,bend)
	d.move_bones(d.head_bones,bend)
	for arm in 2:
		d.move_bones(d.right_arm if arm==0 else d.left_arm,bend)
		d.hands[arm].transform=bend*d.hands[arm].transform
		var knee=Source.at(clip,u,8+2*arm)-root
		var foot=Source.at(clip,u,9+2*arm)
		var j=69+12*arm if animal else 3+6*arm
		var side=f*(1. if arm==0 else -1.)
		var foot_goal_world=chair.to_global(Vector3(.33+foot.x,.118,side*.206)) if not animal else game.pair.to_global(Vector3(-SEAT_DISTANCE+.33+foot.x,.118,side*.206))
		var target=rig_inverse*foot_goal_world
		var pole=Vector3(.51,.06+clampf(knee.y,-.35,.03),side*.085)
		if animal:
			var paw=Source.at("sit",animal_u,9+arm*2)-fox
			var paw_goal_world=game.pair.to_global(Vector3(goal.x-.29-paw.x*.68,.161,side*.292))
			target=rig_inverse*paw_goal_world
			pole=Vector3(-.26,.59,side*.31)
		var old=rig.get_bone_pose_position(j+2)-motion.origin
		var progress=seating*(.54+.46*depth)
		var planted=old.lerp(target,progress)
		planted.y=lerpf(old.y,target.y,seating)+(.046*sin(PI*progress) if animal else 0.)
		d.steps.align(j,rig.get_bone_pose_position(j),planted,pole,seating)
	if animal:
		d.falls.floor_y=0.
		d.falls.tail(center,1.+.045*sin(t*2.),seating)

func rest_glove(d,arm):
	var hip=d.rig.get_bone_pose_position(d.hip)
	var side=d.facing*(1. if arm==0 else -1.)
	if d.id:
		var paw=Source.at("sit",animal_u,4+arm*3)-Source.at("sit",animal_u,2+arm*3)
		var animal_resting=Vector3(-.41-paw.x*.42,.346+paw.y*.29,side*.216)
		# Alternate between paws on the knees, a quick muzzle wipe and a relaxed glance.
		animal_resting=animal_resting.lerp(Vector3(-.53,.22,side*.26),rest_forward*.54)
		animal_resting=animal_resting.lerp(Vector3(-.28,.43,side*.29),rest_wipe*.62)
		animal_resting=animal_resting.lerp(Vector3(-.16,.33,side*.38),rest_glance*.38)
		return hip+animal_resting
	var glove=Source.at(clip,u,4+arm*3)-Source.at(clip,u,0)
	var shiho_resting=Vector3(.212+glove.x*.73,maxf(.123,glove.y+.064),side*.082+glove.z*.67)
	# Shiho relaxes both gloves to her thighs, wipes her brow and stretches a shoulder.
	shiho_resting=shiho_resting.lerp(Vector3(.11,.18,side*.19),rest_forward*.58)
	shiho_resting=shiho_resting.lerp(Vector3(.19,.42,side*.15),rest_wipe*(.72 if arm==0 else .44))
	shiho_resting=shiho_resting.lerp(Vector3(.26,.29,side*.29),rest_glance*.44)
	return hip+shiho_resting

func celebrate(d):
	var name=WINS[game.victory_id]
	var t=game.phase_time
	var seconds=maxf(0.,t-.15)/Source.duration(name)*.78
	# Only the salute has different first and last frames. Keep the final pose.
	var v=minf(1.,seconds) if name=="victory-fist-pump" else fposmod(seconds,1.)
	var weight=smoothstep(.03,.54,t)
	var rig=d.rig
	var hip=rig.get_bone_pose_position(0)
	var root=Source.at(name,v,0)
	var start=Source.at(name,0.,0)
	var head=Source.at(name,v,1)-root
	var salute=smoothstep(.24,.81,t)*(1.-smoothstep(.91,1.67,t))
	var turn=[-.27,.32,-.17][game.victory_id]*salute
	var lift=(root-start)*Vector3(.59,.82,.59)*weight+Vector3(.055*salute,.012*salute,.07*turn)
	var base=d.pivot(hip,Basis.from_euler(Vector3(head.z*.91,turn,(.065-head.x)*1.3)*weight))
	base.origin+=lift
	d.move_bones([0,1,2,6,7,8,12,13,14],base)
	for arm in 2:
		var j=3+6*arm
		var leg=rig.get_bone_pose_position(j)
		var foot=rig.get_bone_pose_position(j+2)
		var stride=Source.at(name,v,9+2*arm)-Source.at(name,0.,9+2*arm)
		stride.y=maxf(0.,stride.y)
		d.steps.align(j,leg+lift,foot+stride*Vector3(.33,.86,.55)*weight)
		var shoulder=rig.get_bone_pose_position(6+6*arm)
		var up=Source.at(name,v,2+arm*3)
		var elbow=Source.at(name,v,3+arm*3)
		var hand=Source.at(name,v,4+arm*3)
		var k=8+6*arm
		var upper=(rig.get_bone_pose_position(k)-shoulder).normalized()
		var fore=(base*d.hands[arm].position-rig.get_bone_pose_position(k)).normalized()
		var lift_glove=Basis.IDENTITY
		if arm==0 and name=="victory-fist-pump":
			lift_glove=Basis(Vector3.BACK,1.08*smoothstep(.25,.55,v))
		var e=shoulder+upper.slerp(lift_glove*(elbow-up).normalized(),weight)*d.arms.length_a
		var g=e+fore.slerp(lift_glove*(hand-elbow).normalized(),weight)*d.arms.length_b
		rig.set_bone_pose_position(k,e)
		d.hands[arm].position=g
		var cue=salute if arm==0 else smoothstep(.49,1.18,t)*(1.-smoothstep(1.31,1.94,t))
		var z=1. if arm==0 else -1.
		var reach=[Vector3(.23,.39,z*.19),Vector3(.18,.12 if arm else .49,z*.11),Vector3(.06,.37,z*.29)][game.victory_id]
		game.motion_layer.place_hand(d,arm,shoulder+reach,Vector3(-.37,-.63,z*.69),cue*.69)
