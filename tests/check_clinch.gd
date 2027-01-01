extends SceneTree
## Regression tests for both entries, pressure and release, and optional visuals.
var b
var errors=0
var samples=0
var deepest=0.
var glove_gap=0.
var smallest=9.
var largest=0.
var fastest=0.

func verify(ok,label):
	if not ok:
		if errors<10:printerr("FAIL ",label)
		errors+=1

func _initialize():run.call_deferred()

func head(d):
	return d.rig.global_transform*d.rig.get_bone_pose(d.skull)

func exercise(who,style):
	b.reset_match()
	b.start_round()
	for k in 36:b.advance_frame(1./60.)
	var m=b.motion_layer
	m.ties=0 if not style else (style+3-who)%3
	if style and m.ties==0:m.ties=3
	if style:
		b.pair.rotation.y=1.42 if who else -.32
		b.pair.position=Vector3(1.71,0.,1.62)
	m.begin_clinch(who)
	var c=b.contacts
	var before=c.serial
	var planned=m.plan.size()
	var covered=0
	var last=[]
	var paused=false
	for i in 249:
		b.advance_frame(1./60.)
		if b.phase!="clinch":break
		samples+=1
		var hands=[]
		for j in 4:
			var a=c.arms[j]
			var d=b.dynamics[a.owner]
			var shown=d.actor.transform*d.hands[a.side].position
			verify(a.hand.is_finite() and shown.distance_to(a.hand)<.0006,"glove follows hand")
			if last.size():fastest=maxf(fastest,60.*a.hand.distance_to(last[j]))
			hands.append(a.hand)
			for k in range(j+1,4):
				var z=c.arms[k].glove
				glove_gap=maxf(glove_gap,z.r+a.glove.r-c.offset(z,a.glove).length())
		last=hands
		for a in c.core[0]:
			for z in c.core[1]:
				deepest=maxf(deepest,a.r+z.r-c.offset(a,z).length())
		if m.lock>.94:
			var l=(head(b.dynamics[0]).origin-head(b.dynamics[1]).origin).length()
			smallest=minf(smallest,l)
			largest=maxf(largest,l)
			if m.clinch.controlled[0] and m.clinch.controlled[1]:
				covered+=1
			if not paused:
				b.toggle_play()
				var t=b.phase_time
				var g=b.dynamics[0].hands[0].global_position
				b.advance_frame(.09)
				verify(b.phase_time==t and g==b.dynamics[0].hands[0].global_position,"frozen at tie-up")
				b.toggle_play()
				paused=true
	verify(planned==2-style and (c.serial-before)==planned,"inside opportunities")
	verify(b.phase=="live" and m.lock<.001 and covered>0,"separate and reset")
	verify(b.walk.moving and b.distance_between>1.3,"return to independent movement")
	if not planned:verify(b.hits==[0,0] and b.health==[100.,100.],"tied arms do not score")

func details():
	b.reset_match()
	b.start_round()
	b.state("live")
	b.switch_motion("Guard",0.)
	for k in 5:b.advance_frame(1./60.)
	var kit=b.kit
	var mat=b.secondary.get_node("Body").material_override
	verify(mat.shader.get_shader_uniform_list().size()>=30,"shader parses")
	verify(kit.visible_cuts and kit.ringside_detail,"both visual options on")
	b.register_contact([0,"guard",1,.53,"hook",1])
	b.apply_event([0,"miss",1,7.,"jab",1])
	verify(kit.bruises[0].is_empty() and kit.cuts==Vector3.ZERO,"guard and miss stay clean")
	b.register_contact([0,"hit",1,6.,"body",-1])
	verify(kit.cuts==Vector3.ZERO,"body contacts spare the face")
	var frame=head(b.dynamics[0])
	b.register_contact([0,"hit",1,6.1,"cross",1],frame*Vector3(0.,-.034,.094))
	b.register_contact([0,"hit",1,6.9,"hook",-1],frame*Vector3(-.061,.012,.07))
	for k in 92:b.advance_frame(1./60.)
	var marks=mat.get_shader_parameter("marks")
	verify(marks.x>.3 and marks.y>.3 and marks.z<.001,"nose and correct brow")
	verify(kit.bruises[0].size()==2 and mat.get_shader_parameter("contact_a").w>.1,"local bruising develops")
	verify(mat.get_shader_parameter("sweat")>.01,"sweat after work")
	var tr: Transform3D = mat.get_shader_parameter("head_to_rest")
	# Face marks are drawn on the visible Rigify skin. Its head bone may have
	# a presentation-only scale, so compare against the same skeleton's actual
	# bind/rest pose rather than a hard-coded height or the combat skeleton.
	var face_rig := b.secondary.get_node("Rigify") as Skeleton3D
	var face_joint := face_rig.find_bone("DEF-Head")
	var visible_head := face_rig.global_transform * face_rig.get_bone_global_pose(face_joint)
	var reference: Vector3 = face_rig.get_bone_global_rest(face_joint).origin
	var mark_head_position: Vector3 = tr * visible_head.origin
	print("Face mark head space ", mark_head_position, " expected rest ", reference)
	verify(mark_head_position.distance_to(reference) < .001, "marks track the visible head")
	b.toggle_play()
	var t=kit.drip_clock
	var score=b.hits.duplicate()
	for k in 6:b.advance_frame(.05)
	verify(kit.drip_clock==t and kit.shown_cuts==marks,"pause holds droplets")
	var key=InputEventKey.new()
	key.pressed=true
	key.keycode=KEY_J
	b.hud._input(key)
	verify(mat.get_shader_parameter("marks")==Vector3.ZERO and kit.ringside_detail,"J only hides cuts")
	b.hud.buttons.Wear.pressed.emit()
	verify(not mat.get_shader_parameter("ringside_detail") and b.hits==score,"normal detail toggle")
	key.keycode=KEY_U
	b.hud._input(key)
	b.hud.buttons.Marks.pressed.emit()
	verify(mat.get_shader_parameter("marks")==marks and kit.ringside_detail,"both restored")
	b.toggle_play()
	b.decide()
	for i in 92:b.advance_frame(.1)
	verify(kit.cuts.x<.01 and kit.cuts.y<marks.y,"corner care")
	b.reset_match()
	verify(kit.shown_cuts==Vector3.ZERO and kit.bruises[0].is_empty() and kit.damp[0]==0.,"rematch clean")

func scatter():
	var rng := RandomNumberGenerator.new()
	rng.seed = 4815162342
	var worst := 0.0
	var gloves := 0.0
	var where := ""
	for n in 40:
		b.reset_match()
		b.start_round()
		for k in 6:
			b.advance_frame(1.0 / 60.0)
		var ang := rng.randf_range(-PI, PI)
		var rad := rng.randf_range(0.0, 2.92)
		b.pair.rotation.y = rng.randf_range(-PI, PI)
		b.pair.position = Vector3(cos(ang), 0.0, sin(ang)) * rad
		var gap := rng.randf_range(0.42, 2.2)
		b.distance_between = gap
		b.previous_gap = gap
		b.motion_layer.begin_clinch(rng.randi_range(0, 1))
		var local := 0.0
		for i in 160:
			b.advance_frame(1.0 / 60.0)
			if b.phase != "clinch":
				break
			var c = b.contacts
			for a in c.core[0]:
				for z in c.core[1]:
					local = maxf(local, a.r + z.r - c.offset(a, z).length())
			for j in 4:
				var a = c.arms[j]
				for k in range(j + 1, 4):
					var z = c.arms[k].glove
					gloves = maxf(gloves, z.r + a.glove.r - c.offset(z, a.glove).length())
		if local > worst:
			worst = local
			where = "n=%d gap=%.3f" % [n, gap]
	print("Clinch scatter penetration ", worst, " / ", gloves, " at ", where)
	verify(worst < .005 and gloves < .005, "no interpenetration in scattered clinches")

func rocky_exit():
	const Roo=preload("res://src/fighters/rocky/roo_exchange.gd")
	for style in [Roo.POST,Roo.PUSH]:
		b.reset_match()
		b.start_round()
		b.state("live")
		b.switch_motion("Guard",0.)
		b.motion_layer.begin_clinch(1,style)
		var serial=b.contacts.serial
		var checked=0
		var d=b.dynamics[1]
		for frame in 260:
			b.advance_frame(1./60.)
			if b.phase!="clinch":break
			var t=b.phase_time
			if t<2.19 or t>2.33:continue
			checked+=1
			var a=d.actor.transform*d.rig.get_bone_pose_position(71)
			var z=d.actor.transform*d.rig.get_bone_pose_position(83)
			var tip=d.actor.transform*d.rig.get_bone_pose_position(113)
			if style==Roo.PUSH:
				verify(minf(a.y,z.y)>.74 and absf(a.y-z.y)<.045,"both hocks extend")
				verify(tip.distance_to(Vector3(1.492,.062,0.))<.055,"tail planted under load")
			else:
				verify(maxf(a.y,z.y)<.24,"forepaw push keeps feet on canvas")
		verify(checked>2 and b.phase=="live","complete kangaroo break")
		verify(b.contacts.serial==serial and b.hits==[0,0],"no extra scored strike")
		verify(b.health==[100.,100.],"no damage from separation")
	b.reset_match()
	b.toggle_demo(true,true)
	verify(b.program==b.ROO_DRILLS and b.practice,"dedicated Rocky demonstration")
	b.toggle_demo(true,true)
	verify(b.phase=="ready" and not b.demo,"end Rocky demonstration")

func rocky_landing():
	var motion=preload("res://src/fighters/rocky/rocky_motion.gd").new()
	var depths=[]
	for hz in [60,120]:
		motion.reset()
		var dt=1./hz
		for n in hz:
			motion.balance(Vector3(-.72,0.,.45),dt,.24,0.)
		verify(motion.lean.x>0. and motion.counterweight.z<0.,"lean into travel and trail a turn")
		var depth=0.
		for n in hz:
			motion.balance(Vector3.ZERO,dt,0.,0.)
			depth=minf(depth,motion.lean.y)
		depths.append(depth)
		verify(depth<-.025 and depth>-.05,"absorb a paired landing")
		verify(motion.lean.length()<.001 and motion.landing_speed==0.,"settle without repeated landings")
	verify(absf(depths[0]-depths[1])<.001,"consistent suspension at both time steps")

func rocky_live(held_kick):
	b.reset_match()
	b.start_round()
	b.advance_frame(1.)
	var c=b.combat
	var p=c.pose_driver
	var d=b.dynamics[1]
	c.clear_actions()
	b.walk.pos=[Vector3.LEFT*.51,Vector3.RIGHT*.51]
	b.walk.vel.fill(Vector3.ZERO)
	b.walk.delta.fill(Vector3.ZERO)
	b.walk.frame()
	if c.captured:
		p.reset_contacts()
	else:
		p.steps.reset(b)
	p.tie(b,held_kick)
	var serial=b.contacts.serial
	var lift=0.
	var braced=false
	var reach=-INF
	var low=INF
	for tick in 139:
		b.advance_frame(1./60.)
		if p.grip_time<0.:break
		var height=d.hands[1].position.y-d.rig.get_bone_pose_position(54).y
		if p.grip_time<.55:reach=maxf(reach,height)
		if p.grip_time>.90 and p.grip_time<1.20:low=minf(low,height)
		if tick==20:
			var snapshot=[p.grip_time,p.rocky_motion.lean,d.hands[1].position]
			b.toggle_play()
			b.advance_frame(.16)
			b.toggle_play()
			verify(snapshot==[p.grip_time,p.rocky_motion.lean,d.hands[1].position],"pause holds catch and balance")
		if not p.driving:continue
		var tip=d.rig.global_transform*d.rig.get_bone_pose_position(113)
		var ankles=minf(d.rig.get_bone_pose_position(71).y,d.rig.get_bone_pose_position(83).y)
		if ankles<.27 and tip.y<.11:braced=true
		if ankles>.54:
			verify(braced and tip.y<.11,"tail takes load before both hocks rise")
		lift=maxf(lift,ankles)
	print("Rocky held kick ",held_kick," catch ",reach," regrip ",low," lift ",lift," contacts ",b.contacts.serial-serial)
	verify(reach>low+.045,"high post then regrip")
	verify(p.grip_time<0. and not p.driving,"release after push")
	if held_kick:
		verify(lift>.60 and b.contacts.serial==serial+1,"one contact from the paired kick")
	else:
		verify(b.contacts.serial==serial and b.hits==[0,0],"two-paw separation does not score")

func run():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=654
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	for i in 2:
		for variant in 3:
			exercise(i,variant)
			await process_frame
	print("Clinch samples ",samples," head gap ",smallest," to ",largest," glove speed ",fastest," penetration ",deepest," / ",glove_gap)
	verify(smallest>.205 and largest<.68,"sustained close position")
	verify(deepest<.005 and glove_gap<.005,"no interpenetration in pressure and exit")
	details()
	scatter()
	rocky_exit()
	rocky_landing()
	rocky_live(false)
	rocky_live(true)
	b.queue_free()
	await process_frame
	print("CLINCH — ",errors," errors")
	quit(1 if errors else 0)
