extends SceneTree
# Tests event routing on the same timeline as a match, without needing speakers.
var b
var failures=0
var heard=[]
var moments=[]
var foot_takes={}
var last_walk=[-1.,-1.]

func _initialize():run.call_deferred()

func verify(ok,label):
	if not ok:
		printerr("FAIL ",label)
		failures+=1

func capture(tag,gain,pitch):
	verify(is_finite(gain) and gain>0. and pitch>0.,"gain / pitch "+tag)
	heard.append(tag)
	moments.append([b.age,b.phase,tag])
	if tag.begins_with("sit") or tag.begins_with("rise"):
		verify(b.phase=="break","chair only during rest")
	if tag.begins_with("canvas") or tag.begins_with("pad"):
		var i=int(tag.begins_with("pad"))
		if b.phase=="live":
			verify(b.age-last_walk[i]>=.25,"rapid step "+tag)
			last_walk[i]=b.age

func count(prefix):
	return heard.filter(func(k):return k.begins_with(prefix)).size()

func run():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=111
	root.add_child(b)
	b.use_manual_clock()
	await process_frame
	var a=b.audio
	a.cue_started.connect(capture)
	var ring=a.get_node("RingAudio")
	verify(ring.get_resource_list().size()==46,"packed sounds")
	for k in ring.get_resource_list():
		var wav=ring.get_resource(k)
		verify(wav is AudioStreamWAV and wav.mix_rate==24000 and wav.data.size()>=800,k)
		verify((wav.loop_mode==AudioStreamWAV.LOOP_FORWARD)==(k=="hall"),"loop "+k)
	verify(a.hall.stream==a.sounds.hall and a.hall.stream.loop_end==480000,"20 s loop")
	verify(a.sounds.bell==a.sounds.gong0 and a.sounds.end==a.sounds.gong1,"bell routing")
	b.hud.buttons.Demo.pressed.emit()
	for i in 2350:
		b.advance_frame(1./60.)
		if i==50:
			b.toggle_play()
			var n=heard.size()
			for frozen in 30:b.advance_frame(1./60.)
			verify(a.suspended and n==heard.size(),"pause")
			b.toggle_play()
			verify(not a.suspended,"resume")
		if not b.demo:break
	verify(count("sit")==1 and count("rise")==1,"one sitting and rising")
	for tag in ["canvas","pad","snap","bodyBass","hold","shift","mat","thud","bell","end","confirm","rooMove"]:
		verify(count(tag)>0,"missing in demo "+tag)
	print("Spectator demo ",heard.size()," cues, ",count("hit")," hits, ",count("guard")," blocks")
	heard.clear()
	b.reset_match()
	last_walk.fill(-1.)
	b.toggle_demo(true)
	for i in 585:b.advance_frame(1./60.)
	verify(count("pass")==2 and count("weave")==2,"both duck directions")
	verify(count("hit")==2 and count("bodyBass")==2,"hooks reach ribs")
	b.reset_match()
	heard.clear()
	for i in 50:
		a.rope_load(0,.32,1.)
		a.step(.01,1.)
	a.rope_load(0,0.,1.)
	verify(count("strain")==1 and count("creak")==1 and not heard.has("step"),"rope load and release")
	a.result(1)
	a.result(1)
	verify(count("rooMove")==1,"single animal reaction after victory")
	b.hud.sound()
	var previous=heard.size()
	a.air_pass(1.,true)
	a.accent("body",6.,1.)
	a.action("Start")
	a.rope_load(1,.95,1.)
	a.result(1)
	verify(heard.size()==previous and not a.hall.playing,"mute")
	b.hud.sound()
	b.reset_match()
	last_walk.fill(-1.)
	b.rng.seed=451
	b.toggle_play()
	for i in 1560:
		b.advance_frame(1./60.)
		for foot in b.boxing.feet:
			if foot.take_weight>0.:
				foot_takes[foot.take]=true
				verify(foot.take_at>0. and foot.take_weight<=1.,"recorded step phase")
		if foot_takes.size()==4 and i>420:break
	print("Live motion ",foot_takes.keys())
	verify(foot_takes.size()==4,"four directions of travel")
	b.queue_free()
	await process_frame
	print("SOUNDSCAPE — ",failures," errors")
	quit(1 if failures else 0)
