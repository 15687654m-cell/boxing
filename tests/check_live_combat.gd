extends SceneTree
## Exercise the same match entry point, IK and swept volumes used by Space.
var game
var failures := 0

func _initialize():
	run.call_deferred()

func verify(ok: bool, label: String):
	if ok:
		return
	if failures < 12:
		printerr("FAIL ", label)
	failures += 1

func joint(i: int, n: int) -> Vector3:
	var d = game.dynamics[i]
	return d.rig.global_transform * d.rig.get_bone_pose_position(n)

func setup(gap: float):
	game.rng.seed = 39284
	game.reset_match()
	game.start_round()
	game.advance_frame(1.)
	var c = game.combat
	verify(c.active, "live controller selected by the opening bell")
	c.clear_actions()
	c.wait = [9.,9.]
	var w = game.walk
	w.pos = [Vector3.LEFT*gap*.5, Vector3.RIGHT*gap*.5]
	w.vel.fill(Vector3.ZERO)
	w.delta.fill(Vector3.ZERO)
	w.change.fill(9.)
	w.advance.fill(0.)
	w.side.fill(0.)
	w.frame()
	# A test teleport invalidates the previous world-space supports.
	if c.captured:
		c.pose_driver.reset_contacts()
	else:
		c.pose_driver.steps.reset(game)
	game.advance_frame(.16)
	# Reset the centres after settling the rigs. Remove inherited velocity
	# and give the target forward pressure rather than a running start.
	w.pos = [Vector3.LEFT*gap*.5, Vector3.RIGHT*gap*.5]
	w.vel.fill(Vector3.ZERO)
	w.delta.fill(Vector3.ZERO)
	w.frame()

func kick(kind: String, gap: float):
	setup(gap)
	var c = game.combat
	var i = int(kind == "hind")
	var k = int(kind == "teep")
	game.walk.initiative = 1-i
	c.start(i, kind, k)
	var a = c.actions[i]
	var serial = game.contacts.serial
	var high = 0.
	var tail_height = INF
	var drift = 0.
	var heel = joint(0, 5+6*(1-k))
	var started = false
	for frame in 80:
		game.advance_frame(1./60.)
		if c.actions[i] == null:
			break
		if i:
			high = maxf(high, minf(joint(1,71).y, joint(1,83).y))
			if a.weight() > .96:
				tail_height = minf(tail_height, joint(1,113).y)
		else:
			high = maxf(high, joint(0,5+6*k).y)
			drift = maxf(drift, joint(0,5+6*(1-k)).distance_to(heel))
		if not started and a.fired:
			started = true
			game.toggle_play()
			var snapshot = [game.remaining, a.t, joint(i,71 if i else 5)]
			game.advance_frame(.3)
			verify(snapshot == [game.remaining, a.t, joint(i,71 if i else 5)], "pause during extension")
			game.toggle_play()
	var calls = game.contacts.serial-serial
	print(kind," at ",gap," m: ",a.result," apex ", high," drift ",drift," tail ",tail_height," calls ",calls)
	verify(high > .64, "lift and extend " + kind)
	if i:
		verify(tail_height < .098, "tail support before hind extension")
	else:
		verify(drift < .06, "support foot stays planted")
	if gap > 2.:
		verify(a.result == "miss" and calls == 0, "out-of-range kick")
	else:
		verify(a.result in ["hit", "guard"] and calls == 1, "one contact per strike")
	if a.result != "hit":
		verify(game.health == [100.,100.] and game.hits == [0,0], "no damage on block or miss")
	else:
		verify(game.health[1-i] < 100. and game.hits[i] == 1, "exactly one score")

func ordinary():
	game.rng.seed = 39284
	game.reset_match()
	game.start_round()
	var simultaneous = false
	var seen = [{},{}]
	var c = game.combat
	for frame in 900:
		game.advance_frame(1./60.)
		if not c.active:
			continue
		if c.actions[0] and c.actions[1]:
			simultaneous = true
		for i in 2:
			var a = c.actions[i]
			if a:
				seen[i][a.kind] = true
				verify(not (a.kind in (["teep","roundhouse","jab","hook","cross","uppercut","ribs"] if i else ["paw","rake","shove","hind"])), "species-specific action")
			verify(joint(i,3 if i else 0).is_finite(), "finite hip pose")
	print("Live actions ", seen, " outcomes ", c.stats)
	verify(simultaneous and seen[0].size() >= 3 and seen[1].size() >= 3, "independent action clocks")
	verify(game.walk.steps > 8, "planted steps and paired landings")
	game.reset_match()
	verify(not c.active and c.stats.is_empty() and c.actions == [null,null], "clean reset")
	game.toggle_demo(true,true)
	game.advance_frame(1.)
	verify(game.demo and game.practice and not c.active, "dedicated choreography stays separate")

func clinch():
	setup(1.035)
	var c = game.combat
	var p = c.pose_driver
	game.age = 6.
	game.walk.open_until = 0.
	game.walk.initiative = 1
	c.grab_after = 0.
	game.stamina[1] = 12.
	verify(not c.try_grab(), "winded animal cannot force a catch")
	game.stamina[1] = 95.
	var serial = game.contacts.serial
	var score = game.hits[1]
	var lift = 0.
	var contact = false
	var paused = false
	# Both action clocks are free. Let the AI pick the entry.
	for tick in 480:
		game.advance_frame(1./60.)
		if p.driving:
			var a = c.actions[1]
			verify(c.actions[0] == null and a.kind == "hind" and p.grip() > .97, "one held kick")
			if not paused:
				var prior = [p.grip_time,a.t]
				game.toggle_play()
				game.advance_frame(.16)
				game.toggle_play()
				verify(prior == [p.grip_time,a.t], "pause holds both clocks")
				paused = true
			if absf(a.t-a.peak) < .035:
				lift = maxf(lift,minf(joint(1,71).y,joint(1,83).y))
				verify(joint(1,113).y < .11,"tail planted in clinch")
			if a.result in ["hit","guard"]:
				contact = true
		elif paused and p.grip_time < 0.:
			break
	verify(game.motion_layer.lead == 1 and c.stats.get("clinch/rocky",0) == 1, "Rocky initiates")
	verify(contact and lift > .60 and game.contacts.serial == serial+1,"one swept contact")
	verify(game.hits[1]-score == c.stats.get("clinch/hit",0),"guard cannot score")
	verify(p.grip_time < 0. and not p.driving and not c.try_grab(),"release and cooldown")
	print("Clinch ",c.stats," lift ",lift," age ",game.age," released ",p.grip_time," next ",c.grab_after)

func rules():
	setup(1.11)
	var c = game.combat
	var saved = c.rng.state
	var initial = game.kit.boxer_kicks
	if initial:
		game.hud.toggle_kicks()
	game.age = 5.
	c.kick_after.fill(0.)
	var hind = false
	for trial in 40:
		verify(not c.can_kick(0,1.11), "boxing never selects a kick")
		if c.can_kick(1,1.11):
			hind = true
	verify(hind,"kangaroo retains hind kicks")
	game.hud.toggle_kicks()
	var human = false
	for trial in 40:
		if c.can_kick(0,1.11):
			human = true
	verify(human,"allow kicks again")
	if not initial:
		game.hud.toggle_kicks()
	c.rng.state = saved

func run():
	game = load("res://scenes/Match.tscn").instantiate()
	game.random_seed = 39284
	root.add_child(game)
	game.use_manual_clock()
	game.audio.enabled = false
	await process_frame
	for kind in ["teep","roundhouse","hind"]:
		kick(kind, 1.075)
		kick(kind, 2.85)
	ordinary()
	clinch()
	rules()
	game.queue_free()
	await process_frame
	print("LIVE COMBAT — ",failures," errors")
	quit(1 if failures else 0)
