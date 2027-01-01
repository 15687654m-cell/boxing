extends SceneTree
## Mechanical and integration checks for the five moving masses.
const Tissue=preload("res://src/physics/tissue_motion.gd")
const ZERO=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var errors=0

func _initialize():run.call_deferred()

func verify(ok,label):
	if not ok:
		if errors<10:printerr("FAIL ",label)
		errors+=1

func pulse(hz):
	var t=Tissue.new()
	t.advance(1./hz,Transform3D.IDENTITY,Vector3.ZERO,ZERO)
	t.strike(Vector3(-.092,.31,.16),Vector3(-.25,-.16,-.95),1.)
	var dip=0.
	var rebound=0.
	var inward=0.
	var other=0.
	for i in hz*2:
		t.advance(1./hz,Transform3D.IDENTITY,Vector3.ZERO,ZERO)
		var pos=t.offset[2]
		dip=minf(dip,pos.y)
		rebound=maxf(rebound,pos.y)
		inward=minf(inward,pos.z)
		other=minf(other,t.offset[3].z)
	verify(inward<-.012 and absf(other)<absf(inward)*.42,"near side compresses first")
	verify(dip<-.005 and rebound>.0015,"return past equilibrium")
	verify(t.offset[2].length()<.0001 and t.velocity[2].length()<.001,"settles after impact")
	return Vector3(dip,rebound,inward)

func mechanics():
	var reference=pulse(120)
	for hz in [30,60,144]:
		verify(pulse(hz).distance_to(reference)<.0025,"bounded response at %d Hz"%hz)
	var t=Tissue.new()
	var peak=0.
	var twist=0.
	for i in 180:
		var s=float(i)/60.
		var xf=Transform3D(Basis(Vector3.UP,.23*sin(9.*s)),Vector3(0.,.019*sin(14.*s),0.))
		t.advance(1./60.,xf,Vector3.ZERO,ZERO)
		peak=maxf(peak,absf(t.offset[3].y))
		twist=maxf(twist,absf(t.offset[2].z-t.offset[3].z))
	verify(peak>.005 and twist>.003,"independent motion during steps and turns")
	t.advance(.016,Transform3D(Basis.IDENTITY,Vector3(3.,0.,0.)),Vector3.ZERO,ZERO)
	verify(t.offset[2]==Vector3.ZERO and t.lift==Vector2.ZERO,"reposition without a phantom kick")
	# A brief change of level, then a stationary torso. Check rebound without
	# introducing an idle sine wave or requiring a direct hit.
	t.reset()
	var low := 0.
	var high := 0.
	for frame in 180:
		var step := .041*smoothstep(0.,8.,float(frame))
		t.advance(1./60.,Transform3D(Basis.IDENTITY,Vector3.UP*step),Vector3.ZERO,ZERO)
		low = minf(low,t.offset[2].y)
		if frame>8:high = maxf(high,t.offset[2].y)
	verify(low<-.007 and high>.004,"landing and vertical return")
	verify(t.offset[2].length()<.0001 and t.velocity[2].length()<.001,"stable idle after landing")
	for i in 60:
		t.strike(Vector3(-.11,.29,.12),Vector3.FORWARD,2.)
		t.advance(.083,Transform3D.IDENTITY,Vector3.ZERO,ZERO)
		for j in 5:
			var u=t.displacement(j,1.5)/t.LIMIT[j>>1]
			verify(u.is_finite() and u.length()<1.181,"finite response under repeated impulses")
	print("Isolated impact, mm (dip / rebound / compression) ",reference*1000.,"  step / turn ",peak*1000.," / ",twist*1000.)

func run():
	mechanics()
	var b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=111
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	var sk=b.secondary
	var t=sk.tissue
	var bar=b.hud.tissue_slider
	verify(bar.value==150 and bar.max_value==200 and sk.chest_response==1.5,"150 percent default and 200 percent maximum")
	var frame=b.dynamics[0].rig.global_transform*b.dynamics[0].rig.get_bone_pose(1)
	var point=frame*Vector3(.1,.30,.18)
	b.register_contact([0,"guard",1,.53,"body",1],point)
	b.apply_event([0,"miss",1,7.,"body",1])
	b.register_contact([0,"hit",1,5.,"cross",1])
	b.register_contact([0,"hit",0,6.,"body",-1])
	verify(t.velocity.all(func(v):return v==Vector3.ZERO),"only direct body hits give a local impulse")
	b.register_contact([0,"hit",1,5.,"body",1],point)
	verify(t.velocity[3].length()>.35 and t.velocity[2].length()<.06,"receive the correct glove side")
	t.reset()
	b.register_contact([0,"hit",1,5.,"body",1],frame*Vector3(0.,.10,.10))
	verify(t.velocity[4].length()>.25 and t.velocity[3].length()<.01,"lower impact reaches abdomen")
	b.reset_match()
	verify(t.velocity.all(func(v):return v==Vector3.ZERO),"clear stored energy")
	b.toggle_demo()
	var before=0.
	var after=0.
	var difference=0.
	var tissue_peak=0.
	for i in 179:
		b.advance_frame(1./60.)
		if i<120:before=maxf(before,absf(sk.soft[0].y))
		if i in range(128,168):
			after=maxf(after,absf(sk.soft[0].y))
			difference=maxf(difference,sk.soft[0].distance_to(sk.soft[1]))
		tissue_peak=maxf(tissue_peak,sk.abdominal_motion.length())
		if i==131:
			b.toggle_play()
			var snapshot=sk.soft.duplicate()
			var scores=b.hits.duplicate()
			var health=b.health.duplicate()
			var support=t.support.duplicate()
			for k in 6:b.advance_frame(.05)
			verify(sk.soft==snapshot and sk.soft[0].length()>.003,"freeze at contact")
			var rig=sk.get_node("Rigify")
			var id=rig.find_bone("cf_s_bust03_R")
			var original=rig.get_bone_global_pose(id)
			bar.value=0.
			verify(sk.soft[0]==Vector3.ZERO and sk.middle[1]==Vector3.ZERO and sk.abdominal_motion==Vector3.ZERO,"slider off while paused")
			verify(original.origin.distance_to(rig.get_bone_global_pose(id).origin)>.003,"visible rig follows slider")
			bar.value=200.
			verify(sk.soft[0].length()>=snapshot[0].length(),"increased response at 200 percent")
			bar.value=150.
			verify(sk.soft==snapshot and rig.get_bone_global_pose(id).is_equal_approx(original),"restore same sample")
			verify(t.support==support and scores==b.hits and health==b.health,"no scoring or volume changes")
			b.toggle_play()
		if i%45==0:await process_frame
	verify(before>.002 and after>.009 and difference>.006,"visible movement before and after the strike")
	var mat=sk.get_node("Body").material_override
	var suit=sk.get_node("Outfit").material_override
	verify(bool(suit.get_shader_parameter("bare_torso")) and is_equal_approx(suit.get_shader_parameter("bare_torso_cut"),1.02),"upper garment and straps clipped")
	var delta=mat.get_shader_parameter("tissue_offset")
	verify(tissue_peak>.002 and delta!=null and delta==suit.get_shader_parameter("tissue_offset"),"skin and fabric move together")
	b.reset_match()
	verify(sk.soft[0]==Vector3.ZERO and sk.abdominal_motion==Vector3.ZERO,"clean rematch")
	print("Demo, mm (before / after / side difference / abdomen) ",before*1000.," / ",after*1000.," / ",difference*1000.," / ",tissue_peak*1000.)
	b.queue_free()
	await process_frame
	print("TISSUE — ",errors," errors")
	quit(1 if errors else 0)
