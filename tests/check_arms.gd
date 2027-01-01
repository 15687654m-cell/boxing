extends SceneTree
## Follows the same two knockdowns the player sees by pressing D.
var errors=0
var max_wrist_error=0.
var max_slip=0.
var supported=[0,0]
var floor_min=1.
var largest_turn=0.
var rotations={}
var forces=Vector2.ZERO

func _initialize():
	run.call_deferred()

func verify(ok,label):
	if not ok:
		if errors<10: printerr("FAIL ",label)
		errors+=1

func inspect_arm(dyn,side):
	var arms=dyn.arms
	var base=(12+42*side) if arms.roo else (6+6*side)
	var lower=base+1 if arms.roo else base+2
	var s=dyn.rig
	var actual=s.get_bone_pose(lower)
	var end=s.get_bone_rest(lower+1).origin if arms.roo else Vector3((1 if side else -1)*.403,.022,-.003)
	var wrist=actual*(end-s.get_bone_rest(lower).origin)
	var mesh=arms.hands[side].get_node("Leather")
	var xf=arms.hands[side].transform*mesh.transform
	var axis=xf.basis.y.normalized()
	max_wrist_error=maxf(max_wrist_error,wrist.distance_to(arms.hands[side].position-axis*arms.cuff))
	verify(xf.basis.is_finite() and xf.origin.is_finite(),"finite glove")
	verify((xf.basis.determinant()<0)==(side==0),"correct handedness")
	verify(axis.dot((xf.origin-actual.origin).normalized())>.999,"cuff direction")
	if dyn.falling:
		var frame=arms.hands[side].global_transform
		var floor_distance=arms.hands[side].position.y-arms.floor_level(arms.hands[side].basis,side)+.004
		floor_min=minf(floor_min,floor_distance)
		if side==0 and arms.support:
			supported[dyn.id]+=1
			var delta=frame.origin-arms.anchor_world
			max_slip=maxf(max_slip,Vector2(delta.x,delta.z).length())
			verify(absf(floor_distance)<.009,"support on mat")
		for n in [base,lower]:
			var q=s.get_bone_pose_rotation(n)
			var key=dyn.id*200+n
			if rotations.has(key):
				largest_turn=maxf(largest_turn,rad_to_deg(rotations[key].angle_to(q)))
			rotations[key]=q

# The current hairstyle permits 58 mm of raw spring travel. Keep the
# 45 mm regression case as a separate impulse test, including settling.
func check_spring(travel: float):
	var spring = preload("res://src/physics/secondary_motion.gd").new(Vector3.ZERO,2.38,.49,travel,.78)
	var pose = Transform3D.IDENTITY
	var peak = 0.
	for frame in 150:
		if frame == 1:
			pose.origin = Vector3(.56,.08,.14)
		var offset = spring.update(1./60.,pose,4.)
		peak = maxf(peak,offset.length())
	verify(peak > .008 and peak <= travel+.00001,"bounded spring travel")
	verify(spring.value.length() < .00001 and spring.rate.length() < .0001,"returns to rest")
	print("Spring travel ",travel," peak ",peak)

func run():
	var game=load("res://scenes/Match.tscn").instantiate()
	root.add_child(game)
	game.use_manual_clock()
	game.audio.enabled=false
	check_spring(.045)
	check_spring(game.secondary.hair.limit)
	game.toggle_demo()
	for f in 2360:
		game.advance_frame(1./60)
		if not game.demo: break
		for dyn in game.dynamics:
			for side in 2: inspect_arm(dyn,side)
		var detail=game.secondary
		forces.x=maxf(forces.x,detail.hair.value.length())
		forces.y=maxf(forces.y,detail.chest.value.length())
		if f==520:
			var before=detail.hair.value
			var cuff=game.dynamics[0].hands[0].global_transform
			game.toggle_play()
			for i in 12: game.advance_frame(.05)
			verify(before==detail.hair.value and cuff==game.dynamics[0].hands[0].global_transform,"frozen at pause")
			game.toggle_play()
		if f%90==0: await process_frame
	verify(game.phase=="ready" and supported.min()>18,"both recover")
	verify(max_wrist_error<.0005,"wrist alignment")
	verify(max_slip<.003,"fixed support")
	verify(floor_min>-.001,"glove above mat")
	verify(largest_turn<14.,"smooth arm rotations")
	verify(forces.x>.008 and forces.y>.002,"both springs active")
	verify(is_equal_approx(game.secondary.hair.limit,.058),"live hair spring configuration")
	verify(forces.x<=game.secondary.hair.limit+.00001 and forces.y<.0116,"damped motion")
	game.secondary.chest_response=0
	game.secondary.hair_response=0
	game.advance_frame(1./60)
	verify(game.secondary.transfer.lean==Vector2.ZERO and game.secondary.soft[0]==Vector3.ZERO and game.secondary.soft[1]==Vector3.ZERO,"response controls")
	print("Wrist error %.4f mm, support drift %.3f mm, min. clearance %.3f mm" % [1000.*max_wrist_error,1000.*max_slip,1000.*floor_min])
	print("Support frames ",supported,", peak angular step %.2f degrees at 60 fps" % largest_turn)
	print("ARMS — ",errors," errors")
	game.queue_free()
	await process_frame
	quit(1 if errors else 0)
