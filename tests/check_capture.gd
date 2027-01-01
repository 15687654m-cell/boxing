extends SceneTree
## Run against the installed private capture resource, never a placeholder.
func _initialize():
	run.call_deferred()

func run():
	var b = load("res://scenes/Match.tscn").instantiate()
	b.random_seed = 39284
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled = false
	b.damage_scale = .15
	b.reset_match()
	b.start_round()
	var c = b.combat
	if not c.captured:
		printerr("Capture pack missing")
		quit(1)
		return
	var anchored = 0
	var gripped = 0
	var held_kicks = 0
	var straights = 0
	var above_shoulder = 0

	var errors = 0
	for tick in 2400:
		b.advance_frame(1./60.)
		if tick == 1050 and c.active and c.pose_driver.grip_time < 0.:
			c.clear_actions()
			c.pose_driver.tie(b,true)
		if tick == 275:
			var age = b.age
			b.paused = true
			b.advance_frame(.16)
			if not is_equal_approx(age,b.age):
				errors += 1
			b.paused = false
		if not c.active:
			continue
		var punch = c.actions[0]
		if punch and punch.kind in ["jab","cross"] and punch.result != "interrupted" and absf(punch.t-punch.peak)<.016:
			var arm = b.contacts.arms[punch.side]
			straights += 1
			if arm.hand.y > arm.shoulder.y:
				above_shoulder += 1
		var a = c.actions[1]
		if a and a.kind == "hind" and absf(a.t-a.peak)<.04:
			var d = b.dynamics[1]
			var tip = d.rig.global_transform*d.rig.get_bone_pose_position(113)
			if tip.y > .108:
				errors += 1
			anchored += 1
		if c.pose_driver.grip() > .98:
			if c.pose_driver.driving:
				if not a or a.kind != "hind" or c.actions[0]:
					errors += 1
				elif absf(a.t-a.peak)<.04:
					held_kicks += 1
			elif c.actions != [null,null]:
				errors += 1
			gripped += 1
		for d in b.dynamics:
			for j in d.rig.get_bone_count():
				if not d.rig.get_bone_pose(j).is_finite():
					errors += 1
			for hand in d.hands:
				if not hand.transform.is_finite():
					errors += 1
	print("Straight punches above shoulder at extension ",above_shoulder,"/",straights)
	if straights < 3 or above_shoulder < .65*straights:
		errors += 1
	print("Supports ", anchored," grip ",gripped," held peaks ",held_kicks)
	print("RESULT ",b.hits," ",c.stats," clips ",c.pose_driver.used.keys()," steps ",b.walk.steps," errors ",errors)
	if errors or anchored == 0 or held_kicks == 0 or gripped < 30 or b.hits.min() <= 0 or not c.pose_driver.used.has("18_05") or not c.pose_driver.used.has("19_05"):
		quit(1)
		return
	print("FIGHT_PLAYBACK_OK")
	quit()
