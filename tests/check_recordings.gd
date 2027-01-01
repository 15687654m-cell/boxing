extends SceneTree
## Confirm source provenance, real in-game playback and arm limits.
const Player=preload("res://src/animation/capture/recorded_arms.gd")
var failures=0
var peak_bend=0.
var stretch=0.
var samples=0
var peak_roll=0.

func verify(ok:bool,label:String):
	if ok:return
	if failures<10:printerr("FAIL ",label)
	failures+=1

func _initialize():run.call_deferred()

func sources():
	var archive=ZIPReader.new()
	if archive.open("res://docs/ArmSources.zip")!=OK:
		verify(false,"originals missing")
		return
	var count=0
	var names={}
	for key in Player.BANK.get_animation_list():
		var a:Animation=Player.BANK.get_animation(key)
		var filename=a.get_meta("source")
		verify(not names.has(filename) and archive.file_exists(filename),filename)
		names[filename]=true
		var h=HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(archive.read_file(filename))
		verify(h.finish().hex_encode()==a.get_meta("sha256"),"checksum "+filename)
		var step=key in ["Advance","Retreat","SideStepLeft","SideStepRight"]
		var torso=key.begins_with("Duck") or key.begins_with("BodyHook")
		verify(a.get_track_count()==(7 if step or torso else 4),"arm and body tracks "+key)
		var frames=a.track_get_key_count(0)
		count+=frames
		for j in a.get_track_count():
			verify(a.track_get_type(j)==Animation.TYPE_POSITION_3D and a.track_get_key_count(j)==frames,"incomplete track "+key)
			for k in frames:
				var axis=a.track_get_key_value(j,k)
				verify(axis.is_finite() and (j>=4 or absf(axis.length()-1.)<.0002),"direction "+key)
		if Player.MARK.has(key):verify(Player.MARK[key]<frames,"marker "+key)
	archive.close()
	verify(names.size()==35 and count==2841,"source count")
	print(names.size()," recorded clips / ",count," source frames")

func run():
	sources()
	var game=load("res://scenes/Match.tscn").instantiate()
	game.random_seed=111
	root.add_child(game)
	game.use_manual_clock()
	game.audio.enabled=false
	await process_frame
	var prev={}
	for tech in [false,true]:
		game.reset_match()
		game.toggle_demo(tech)
		for frame in 4100:
			game.advance_frame(1./60.)
			if not game.demo:break
			if game.phase not in ["live","clinch"] or game.contacts.arms.size()!=4:
				prev.clear()
				continue
			for a in game.contacts.arms:
				var d=game.dynamics[a.owner]
				var u=a.elbow-a.shoulder
				var v=a.hand-a.elbow
				stretch=maxf(stretch,maxf(absf(u.length()-d.arms.length_a),absf(v.length()-d.arms.length_b)))
				peak_bend=maxf(peak_bend,rad_to_deg(u.angle_to(v)))
				var j=game.motion_layer.shoulder(d,a.side)
				for k in [j,j+(1 if d.id else 2)]:
					var key=100*a.owner+k
					var q=d.rig.get_bone_pose_rotation(k)
					verify(q.is_finite(),"finite rotation")
					if prev.has(key):peak_roll=maxf(peak_roll,rad_to_deg(prev[key].angle_to(q)))
					prev[key]=q
				samples+=1
	for id in 2:
		var used=game.boxing.library.used[id]
		print("Fighter ",id," played ",used.keys())
		verify(used.size()>=10 and used.has("JabLeft") and used.has("UppercutRight"),"two fighters")
	verify(samples>6500 and peak_bend<152. and stretch<.003,"elbow limits")
	verify(peak_roll<35.,"skin rotation spike")
	print("Across ",samples," arm samples, peak flexion ",peak_bend," degrees, rotation step ",peak_roll," degrees, length error ",stretch*1000," mm")
	game.queue_free()
	await process_frame
	print("RECORDINGS — ",failures," errors")
	quit(1 if failures else 0)
