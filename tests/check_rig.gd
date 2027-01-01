extends SceneTree
## Inspect the corrected render poses as well as the fixed physics samples.
const STEP=1./60.
var b
var errors=0
var worst_wrist=0.
var max_turn=0.
var max_offset=0.
var samples=0
var finger_samples=0

func verify(ok:bool,label:String):
	if ok:return
	if errors<10:printerr("FAIL ",label)
	errors+=1

func _initialize():
	run.call_deferred()

func inspect(d,side):
	var rig=d.rig
	var glove=d.hands[side].transform
	var cuff=glove.origin-glove.basis.y.normalized()*d.arms.cuff
	var elbow=13+42*side if d.id else 8+6*side
	var bind=rig.get_bone_rest(elbow+1).origin if d.id else Vector3((1 if side else -1)*.403,.022,-.003)
	var end=rig.get_bone_pose(elbow)*(bind-rig.get_bone_rest(elbow).origin)
	verify(end.is_finite() and glove.is_finite(),"finite arm")
	worst_wrist=maxf(worst_wrist,end.distance_to(cuff))
	if not d.id:
		var skin=b.get_node("Rapi").body_rig
		var joint=skin.find_bone("DEF-"+("Left" if side else "Right")+" wrist")
		var actual=skin.transform*skin.get_bone_global_pose(joint).origin
		worst_wrist=maxf(worst_wrist,actual.distance_to(cuff))
	samples+=1

func inspect_fingers(model):
	var mesh=model.body.mesh
	var rig=model.body_rig
	for label in ["Left","Right"]:
		var joint=rig.find_bone("DEF-"+label+" wrist")
		var rest=rig.get_bone_rest(joint).origin
		var axis=Vector3.RIGHT if label=="Left" else Vector3.LEFT
		var count=0
		for s in mesh.get_surface_count():
			var arrays=mesh.surface_get_arrays(s)
			for i in arrays[Mesh.ARRAY_VERTEX].size():
				for j in range(i*4,i*4+4):
					if arrays[Mesh.ARRAY_BONES][j]!=joint or arrays[Mesh.ARRAY_WEIGHTS][j]<.9:continue
					var delta=arrays[Mesh.ARRAY_VERTEX][i]-rest
					if delta.dot(axis)<.02:continue
					verify(delta.dot(axis)<.056 and delta.slide(axis).length()<.026,"finger inside padding")
					count+=1
		verify(count>0,"skinned fist "+label)
		finger_samples+=count

func gloves():
	var result=[]
	for d in b.dynamics:
		for hand in d.hands:result.append(hand.transform)
	return result

# The manual test clock disables Node3D interpolation. Supply a moving
# render transform for each hand so that the wrist test also checks the
# arc between consecutive hand rotations, including fast changes of roll.
func sample_gloves(before,after,weight:float):
	for d in b.dynamics:
		for k in 2:
			var i=2*d.id+k
			d.hands[k].transform=before[i].interpolate_with(after[i],weight) if weight<1. else after[i]

func run():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=401
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	inspect_fingers(b.get_node("Rapi"))
	print("Fingers under padding ",finger_samples)
	b.start_round()
	b.advance_frame(1.)
	b.combat.clear_actions()
	b.combat.wait.fill(20.)
	b.combat.grab_after=b.age+20.
	var rocky=b.dynamics[1]
	var skeleton=rocky.rig
	var previous=Quaternion.IDENTITY
	for frame in 180:
		if frame in [8,52,96,140]:
			rocky.contact("hook" if frame<90 else "cross",1 if frame in [8,96] else -1,7.,false)
		if frame==32:b.combat.start(0,"jab",1)
		if frame==116:b.combat.start(1,"paw",0)
		var before=gloves()
		b.advance_frame(STEP)
		var after=gloves()
		verify(b.phase=="live" and not rocky.falling,"standing reaction")
		var head=skeleton.get_bone_pose(rocky.skull)
		var orientation=(rocky.actor.basis*head.basis).orthonormalized().get_rotation_quaternion()
		var anchor=2.*skeleton.get_bone_pose_position(27)-skeleton.get_bone_pose_position(26)
		max_offset=maxf(max_offset,head.origin.distance_to(anchor))
		if frame>0:max_turn=maxf(max_turn,previous.angle_to(orientation))
		previous=orientation
		for fraction in [.25,.5,.75]:
			sample_gloves(before,after,fraction)
			b._blend_pose_snapshots(fraction)
			b.get_node("Rapi").pose_body()
			for d in b.dynamics:
				for side in 2:inspect(d,side)
			sample_gloves(before,after,1.)
			b._restore_pose_snapshots()
			verify(skeleton.get_bone_pose(rocky.skull).is_equal_approx(head),"restore simulation pose")
	verify(worst_wrist<.0005,"visible cuffs within 0.5 mm")
	verify(max_offset<.0321,"neck extension")
	verify(max_turn<=4.5*STEP+.001,"angular speed after impacts")
	print("RIG samples %d, wrist %.4f mm, head offset %.2f mm, turn %.2f deg/frame, errors %d" % [samples,1000.*worst_wrist,1000.*max_offset,rad_to_deg(max_turn),errors])
	b.queue_free()
	await process_frame
	quit(1 if errors else 0)
