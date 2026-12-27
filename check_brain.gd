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

func run():
	var expected := FileAccess.get_file_as_string("res://brain_classic.txt").strip_edges().split("\n")
	var b = load("res://Match.tscn").instantiate()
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
	fight_v2(b)
	print("BRAIN — ", errors, " errors")
	b.queue_free()
	quit(1 if errors else 0)

func fight_v2(b):
	b.reset_match()
	b.start_round()
	b.state("live")
	b.health[1] -= 8.0
	b.downs[1] = 1
	b.decide()
	verify(b.cards == [10, 8] and b.wins == [1, 0], "knockdown deduction")
	b.round_id = 2
	b.max_rounds = 2
	b.start_round()
	verify(b.downs == [0, 0] and b.cards == [10, 8], "new round keeps score only")
	b.state("live")
	b.health[0] -= 5.0
	b.decide()
	verify(b.cards == [19, 18] and b.wins == [1, 1] and b.winner == 0, "decision uses points")
	b.reset_match()
	verify(b.cards == [0, 0], "rematch resets score")
	b.start_round()
	b.state("live")
	b.switch_motion("Guard", 0.0)
	var w = b.walk
	b.health[0] = 70.0
	w.pos = [Vector3(-2.6, 0, 0), Vector3(-0.75, 0, 0)]
	w.pressure(0.1, true, -1)
	verify(w.boss == 1 and w.pin_left > 0.0, "pressure at ropes")
	for i in 12:
		var action = b.brain.choose(b, i % 2)
		verify(b.brain.move_counts.has(action), "record the actual move near the ropes")
	w.pin_left = 4.49
	w.pressure(0.1, true, -1)
	verify(w.pin_left == 0.0 and w.pin_rest > 0.0, "escape window")
	b.reset_match()
	b.start_round()
	b.state("live")
	b.switch_motion("Guard", 0.0, 0.5)
	b.roo.next_kick = 0.0
	b.advance_frame(1.0 / 60.0)
	verify(b.roo.kick >= 0.0 and b.stamina[1] < 94.0, "kick starts in guard")
	b.advance_frame(0.55)
	var d = b.dynamics[1]
	verify(d.rig.get_bone_pose_position(71).y > 0.5 and d.rig.get_bone_pose_position(83).y > 0.5, "both hind feet lift")
	verify(b.roo.resolved and b.hits[1] <= 1, "one kick attempt")
	var score = b.hits.duplicate()
	for zone in b.contacts.core[1]:
		zone.a += Vector3.RIGHT * 3.0
		zone.b += Vector3.RIGHT * 3.0
	for attempt in 15:
		b.roo.resolved = false
		b.roo.resolve_kick()
	verify(b.hits == score, "out-of-reach kick cannot score")
	b.reset_match()
	verify(b.roo.kick < 0 and b.roo.next_kick == 6.0, "rematch resets kick")
	b.start_round()
	b.health[0] = 20.0
	b.damage_scale = 0.1
	for n in 3:
		b.state("live")
		b.switch_motion("Guard", 0.0)
		for attempt in 20:
			b.register_contact([0.0,"hit",1,5.8,"hook",1])
			if b.phase == "down":break
		verify(b.downs[0] == n+1 and b.knockout == (n == 2), "three knockdowns in one round")
	verify(b.health[0] > 0, "stoppage before health depletion")
	b.decide()
	verify(b.winner == 1 and b.phase == "end" and b.cards == [0,0], "stoppage overrides points")
	b.reset_match()
	b.toggle_demo()
	verify(b.demo and b.cards == [0, 0], "demo keeps scorecards clear")
	b.toggle_demo()
	var overlay = b.find_children("*", "CanvasLayer", false, false).filter(func(node): return node.layer == 100)
	verify(overlay.size() == 1 and not overlay[0].visible, "one performance panel, hidden initially")
	if overlay.size() == 1:
		var key := InputEventKey.new()
		key.keycode = KEY_F3
		key.pressed = true
		overlay[0]._input(key)
		overlay[0]._process(0.3)
		verify(overlay[0].visible and overlay[0].label.text.begins_with("FPS"), "show performance panel")
		overlay[0]._input(key)
		verify(not overlay[0].visible, "hide performance panel")
	b.start_round()
	b.state("live")
	b.remaining = 9.99
	var cues := []
	b.audio.enabled = true
	b.audio.cue_started.connect(func(tag, _volume, _pitch): cues.append(tag))
	b.ringside._process(0.01)
	b.ringside._process(0.01)
	verify(cues.count("clapper") == 1, "one ten-second signal per round")
	b.reset_match()
	b.start_round()
	b.state("live")
	b.remaining = 9.99
	b.audio.muted = true
	b.ringside._process(0.01)
	verify(cues.count("clapper") == 1, "ten-second signal respects mute")
	print("Fight v2 checks complete")
