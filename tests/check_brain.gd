extends SceneTree
## Classic style must repeat the recorded 500-exchange sequence.
var errors = 0

func verify(ok, label):
	if not ok:
		if errors < 8:
			printerr("FAIL ", label)
		errors += 1

func _initialize():
	run.call_deferred()

# No third-party motion is needed for this test. Feed a short asymmetric
# rig sample through the same parser, mirror and match pipeline as an FBX.
func check_capture(game):
	var bank = game.boxing.mixamo
	var original = bank.clips
	var pose = [[0.10,-0.97,0.2],[0.61,0.76,-0.18],[0.35,-0.91,-0.2],[0.66,0.67,0.33],
		[0.10,0.99,0.01],[0.04,0.01,0.99],[0.18,0.98,0.02],
		[-0.22,-0.87,0.12],[0.19,-0.95,0.04],[0.24,-0.83,-0.12],[0.26,-0.91,-0.06],[0,0,0]]
	var extended = pose.duplicate(true)
	extended[2] = [0.98,0.05,-0.12]
	extended[3] = [0.99,0.04,0.03]
	var frames = [pose,extended,pose]
	var sample = {"fps":60,"clips":{"Idle":frames,"JabLeft":frames,"Advance":frames}}
	verify(bank.read_clips(JSON.parse_string(JSON.stringify(sample))), "import local motion")
	verify(not bank.read_clips({"fps":60,"clips":{"Idle":[[],[]]}}), "reject incomplete sample")
	verify(bank.clips.JabLeft.peak == 1, "find reach marker")
	var left = bank.sample("JabLeft",0.5,1.0,false)
	var right = bank.sample("JabLeft",0.5,-1.0,true)
	verify(left[2].x>0.95 and right[0].x< -0.95 and is_equal_approx(left[2].z,right[0].z), "mirror and opponent facing")
	game.reset_match()
	game.start_round()
	game.state("live")
	game.switch_motion("Guard",0.0)
	for i in 6:
		game.advance_frame(1.0/60.0)
	verify(bank.active == ["Idle","Idle"],"both fighters sample imported guard")
	game.switch_motion("H_Jab",0.0)
	var played = false
	for i in 90:
		game.advance_frame(1.0/60.0)
		if bank.active[0]=="JabLeft" and bank.weights[0]>0.75:
			played = true
			break
	verify(played, "jab routed to imported motion")
	game.kit.motion_on = false
	game.advance_frame(1.0/60.0)
	verify(bank.weights == [0.0,0.0], "disable imported tracks")
	game.kit.motion_on = true
	bank.clips = original
	print("MOTION IMPORT — validation, handedness, both guards, punch and fallback")

func run():
	var expected := FileAccess.get_file_as_string("res://tests/data/brain_classic.txt").strip_edges().split("\n")
	var b = load("res://scenes/Match.tscn").instantiate()
	b.random_seed = 20261222
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled = false
	await process_frame
	verify(b.style_shiho == "Классика" and b.style_rocky == "Классика", "classic defaults")
	b.phase = "live"
	var got: PackedStringArray = []
	for n in 500:
		b.current = "Guard"
		b.remaining = 4.0
		b.demo = false
		var attacker = b.next_attacker
		if b.stamina[attacker] < 15 and b.stamina[1 - attacker] > 29:
			attacker = 1 - attacker
		b.select_exchange()
		got.append("%d:%s" % [attacker, b.previous[attacker]])
	verify(got.size() == expected.size(), "length")
	var mismatch = -1
	for i in mini(got.size(), expected.size()):
		if got[i] != expected[i]:
			mismatch = i
			break
	verify(mismatch < 0, "choice %s got %s expected %s" % [mismatch, got[mismatch] if mismatch >= 0 else "", expected[mismatch] if mismatch >= 0 else ""])
	print("Brain classic ", got.size(), " choices, first mismatch ", mismatch)
	check_capture(b)
	print("BRAIN — ", errors, " errors")
	b.queue_free()
	quit(1 if errors else 0)
