extends SceneTree
## Test the same playable demo through the normal combat clock.
var problems = 0
var voiced = []
var played = []
var bout
var contacts = []
var clinch_contacts = []
var resolved = []
var impacts = []
var clinch_results = []
var lands = []

func require(ok, msg):
	if not ok:
		printerr("FAIL ",msg)
		problems += 1

func _initialize():
	run.call_deferred()

func note(tag, _gain, _pitch):
	played.append(tag)
	if tag in ["hit","guard"]:impacts.append(tag)
	if bout.phase=="clinch" and tag in ["hit","guard"]:
		clinch_contacts.append([tag,bout.contacts.last.region])
	if tag == "hit": contacts.append(bout.age)
	if tag == "thud":
		lands.append(bout.loser)
		var dyn = bout.dynamics[bout.loser]
		require(dyn.landed and dyn.floor_speed>2.8 and dyn.floor_speed<4.8, "impact speed")
		require(absf(dyn.land_time-dyn.age)<.009,"thud at contact")
		print("Landing ",bout.loser, " — %.3f s, %.2f m/s"%[dyn.age,dyn.floor_speed])

func heard(n):
	if voiced.size()>0: require(n!=voiced.back(),"consecutive repetition")
	voiced.append(n)
	require(not contacts.is_empty(),"voice after contact")
	if not contacts.is_empty():
		var delay = bout.age - contacts.back()
		require(delay>=.05 and delay<.095, "reaction delay")
		print("Voice ",n," — %.0f ms after impact"%(1000*delay))

func run():
	bout = load("res://scenes/Match.tscn").instantiate()
	bout.random_seed = 150
	root.add_child(bout)
	bout.use_manual_clock()
	await process_frame
	var audio = bout.audio
	require(audio.reactions.size()==15,"voice pack")
	for take in audio.reactions:
		require(take is AudioStreamWAV and take.get_length()>.20 and take.get_length()<1.25 and take.data.size()>12000,"sample")
	for e in [[0,"guard",1,.24,"jab",1],[0,"miss",1,0.,"cross",-1],[0,"hit",0,6.6,"cross",-1]]:
		if e[1]=="miss":bout.apply_event(e)
		else:bout.register_contact(e)
		require(audio.pending==-1,"no reaction to guard, miss or Shiho attacking")
	bout.hud.reaction_slider.value=0
	bout.register_contact([0,"hit",1,4.0,"jab",1])
	require(audio.pending==-1,"volume at zero")
	bout.hud.reaction_slider.value=86
	bout.hud.sound()
	bout.register_contact([0,"hit",1,4.0,"jab",1])
	require(audio.pending==-1,"muted")
	bout.hud.sound()
	bout.reset_match()
	audio.reaction_started.connect(heard)
	audio.cue_started.connect(note)
	bout.contacts.contact_resolved.connect(func(result,region):
		if bout.phase=="clinch":clinch_results.append([result,region])
		if result in ["hit","guard"]:resolved.append(result)
	)
	bout.hud.buttons.Demo.pressed.emit()
	require(bout.demo and bout.phase=="intro","demo button")
	var previous_heads=[]
	var step_max=0.
	var did_pause=false
	var did_slow=false
	var last_clip=""
	var before_end=false
	for f in 2850:
		if not bout.demo: break
		bout.advance_frame(1./60)
		if not bout.demo: break
		if audio.pending>=0 and not did_pause:
			var pending = audio.delay
			bout.toggle_play()
			for k in 16: bout.advance_frame(1./60)
			require(audio.delay==pending and voiced.is_empty(),"pause keeps pending voice")
			bout.toggle_play()
			did_pause=true
		if bout.phase=="down" and bout.loser==0 and not did_slow:
			bout.speed_index=2
			did_slow=true
		if bout.phase=="down" and bout.phase_time>1.0: bout.speed_index=0
		var heads=[]
		for i in 2:
			var dyn=bout.dynamics[i]
			var p=dyn.rig.global_transform*dyn.rig.get_bone_global_pose(dyn.skull)
			require(p.is_finite() and p.origin.y>.125 and p.origin.y<2.3,"head bounds "+bout.current)
			heads.append(p.origin)
			if previous_heads.size()==2:
				step_max=maxf(step_max,p.origin.distance_to(previous_heads[i]))
			if dyn.falling and dyn.landed and dyn.age<2:
				var hip=dyn.rig.global_transform*dyn.rig.get_bone_global_pose(dyn.hip)
				require(hip.origin.y>=dyn.rest_y-.009,"pelvis did not sink")
			if last_clip!=bout.current:
				for j in dyn.rig.get_bone_count():
					require(dyn.rig.get_bone_pose(j).is_finite(),"pose transition")
		last_clip=bout.current
		previous_heads=heads
		if bout.current=="Down_1" and bout.clip_time>4.7: before_end=true
		if f%120==0: await process_frame
	require(before_end and bout.phase=="ready" and not bout.demo,"get-up and exit")
	require(lands==[0,1],"two ground contacts")
	print("Demo contacts ",resolved," clinch ",clinch_results)
	require(clinch_results==[["hit",bout.contacts.BODY],["hit",bout.contacts.BODY]],"two confirmed inside punches")
	require(resolved.count("hit")==7 and resolved.count("guard")==1,"demo contacts")
	require(clinch_contacts==clinch_results.filter(func(c):return c[0]!="miss"),"clinch cues follow contact type and region")
	require(impacts==resolved and resolved.has("guard") and resolved.has("hit"),"one matching sound per contact, silence on misses")
	require(voiced.size()==4,"only four accepted hits to Shiho")
	require(step_max<.16,"no abrupt head jumps")
	require(audio.pending==-1 and not audio.voice.playing,"stop on reset")
	require(did_pause and did_slow,"pause and quarter speed")
	print("Max head step %.4f m at 60 fps" % step_max)
	bout.toggle_demo()
	bout.advance_frame(.05)
	bout.toggle_demo()
	require(not bout.demo and bout.phase=="ready","cancel demo")
	# Let the audio thread retire pending samples before stopping this accelerated test.
	audio.reset()
	await create_timer(.24).timeout
	bout.queue_free()
	await process_frame
	await create_timer(.12).timeout
	print("IMPACT — ",problems," errors")
	quit(1 if problems else 0)
