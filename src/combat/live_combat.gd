extends RefCounted
## Two independent clocks for ordinary, unscripted rounds. A fall, a tie-up
## or a rope sequence temporarily takes ownership of both rigs.
const Action = preload("res://src/combat/fight_action.gd")
const Pose = preload("res://src/animation/fighter_pose.gd")
const UP = Vector3.UP
# Limit the push from fast straights. When hands are the only option,
# compensate for the missing kicks without pushing Rocky out of range.
const BOXING_STRAIGHT_IMPULSE := .78
const KICKBOXING_STRAIGHT_IMPULSE := .94
const BOXING_PUNCH_DAMAGE := 1.24
var b
var enabled := false
var active := false
var pose_driver
var captured := false
var actions = [null, null]
var follow = [[], []]
var wait = [0., 0.]
var replied = [false, false]
var kick_after = [0., 0.]
var desired = [1.12, 1.07]
var grab_after := 0.
var last_punch := -INF
var rng = RandomNumberGenerator.new()
var stats = {}
var trace := false

func _init(game):
	b = game
	pose_driver = preload("res://src/animation/capture/capture_pose.gd").new()
	captured = pose_driver.library.open()
	if not captured:
		pose_driver = Pose.new()

func reset():
	active = false
	enabled = false
	stats.clear()
	kick_after.fill(0.)
	grab_after = 0.
	rng.seed = b.rng.seed ^ (912677 + b.round_id * 431)
	clear_actions()

func clear_actions():
	pose_driver.end_grip()
	actions.fill(null)
	replied.fill(false)
	for queue in follow:
		queue.clear()

func begin():
	clear_actions()
	b.switch_motion("Guard", .23)
	b.moves.events = []
	active = true
	last_punch = -INF
	pose_driver.start(b)
	grab_after = maxf(grab_after,b.age+4.2)
	var first = maxi(0, b.next_attacker)
	wait[first] = .21
	wait[1-first] = rng.randf_range(.43, .69)
	desired = [1.12, 1.07]

func attacking(i: int) -> bool:
	return actions[i] != null and actions[i].force > 0.

func start(i: int, kind: String, k: int):
	var a = Action.new(kind, k, b.stamina[i])
	# Snapshot the rules on entry so switching with L won't change a punch in flight.
	if i == 0 and a.force > 0. and not a.leg:
		if not b.kit.boxer_kicks:
			a.damage_multiplier = BOXING_PUNCH_DAMAGE
		if kind in ["jab", "cross"]:
			a.force *= KICKBOXING_STRAIGHT_IMPULSE if b.kit.boxer_kicks else BOXING_STRAIGHT_IMPULSE
	if captured:
		pose_driver.configure(i,a)
	elif not i and a.leg:
		pose_driver.steps.pin_support(b.dynamics[i],a)
	actions[i] = a
	replied[1-i] = false
	b.stamina[i] = maxf(0., b.stamina[i] - a.effort)
	var w = b.walk
	var forward = (w.pos[1-i] - w.pos[i]).normalized()
	var lateral = forward.cross(UP)
	var offset = .30 if i == 0 else .094
	var height = 1.535 if i == 0 else 1.46
	if a.line == "body":
		height = .96 if kind == "hind" else 1.075
		offset = .142
	if a.kind == "roundhouse":
		height = 1.01
	# Small lead on the centre of mass, never follow a late slip.
	a.aim = w.pos[1-i] - forward * offset + UP * height
	a.aim += lateral * (rng.randf_range(-.047, .047) + (.055 if not k else -.055))
	a.aim += w.delta[1-i].limit_length(.7) * .095
	if a.leg:
		kick_after[i] = b.age + rng.randf_range(3.1, 5.2)
		if i:
			grab_after = maxf(grab_after,b.age+4.3)
		if captured:
			kick_after[i] += 1.5 if i else 2.8
	elif not i and a.force > 0.:
		last_punch = b.age
	if trace:
		print("%.3f %d %s  gap %.2f" % [b.age, i, kind, b.distance_between])

func reaction(i: int) -> bool:
	var a = actions[1-i]
	if not attacking(1-i) or replied[i] or a.t < .105 or a.t > a.peak:
		return false
	replied[i] = true
	var style = b.brain.style_of(b, i)
	var chance = .76 if style == "Контрпанчер" else .45
	if rng.randf() > chance * (.58 + .0042 * b.stamina[i]):
		return false
	var kind = "withdraw" if i else ("slip" if rng.randf() < .55 else "shell")
	if a.leg:
		kind = "withdraw" if i or rng.randf() < .44 else "shell"
	start(i, kind, 1-a.side)
	return true

func decide(i: int):
	var gap = b.distance_between
	if b.age < b.walk.open_until or gap > 1.48:
		return
	if i and pose_driver.flying():
		return
	if wait[i] > 0.:
		if wait[i] < .28 and follow[i].is_empty():
			reaction(i)
		return
	if not follow[i].is_empty() and gap < 1.29 and b.stamina[i] >= 7.:
		var action = follow[i].pop_front()
		start(i, action[0], action[1])
		return
	follow[i].clear()
	if reaction(i):
		return
	if i and closing() and gap < 1.38:
		# Stay available for a catch on the next recovery, even when
		# the two action clocks are out of phase.
		return
	if b.stamina[i] < 6.:
		wait[i] = .66
		return
	var choice = b.brain.choose(b, i)
	var k = rng.randi_range(0, 1)
	if choice in b.EVASIONS:
		var evade = "withdraw" if i else ("duck" if choice in ["DuckLeft", "DuckRight", "Roll"] else "slip")
		start(i, evade, int(choice.ends_with("Left")) if choice.begins_with("Duck") else k)
	elif choice == "Cover":
		start(i, "withdraw" if i else "shell", k)
	elif choice == "Probe" and rng.randf() < .56:
		start(i, "feint", 1)
	elif can_kick(i, gap):
		var kick = "hind" if i else ("teep" if rng.randf() < .54 else "roundhouse")
		if captured and not i:
			# Front foot checks a closing opponent. Set up the rear kick
			# with the hands and only turn when there is enough room.
			kick = "roundhouse" if b.age-last_punch < 2.65 and gap < 1.23 else "teep"
		start(i, kick, int(kick == "teep"))
	elif gap > (1.285 if i else 1.36):
		start(i, "feint", 1)
	elif i:
		# A paw check, a downward rake or a two-paw push, never a
		# mirrored human combination.
		if captured and choice in b.COMBOS:
			follow[i].append(["rake" if gap < 1.04 else "paw", 1-k])
			start(i,"paw",k)
		elif choice in b.COMBOS:
			follow[i].append(["rake", 1-k])
			start(i, "paw", k)
		elif choice in ["Body", "BodyHookLeft", "BodyHookRight", "Cross"]:
			start(i, "rake" if captured else "shove", k)
		else:
			start(i, "paw" if choice in ["Jab", "Probe"] else "rake", k)
	else:
		match choice:
			"Cross": start(0, "cross", 0)
			"Hook": start(0, "hook", 1)
			"Uppercut": start(0, "uppercut", 0)
			"Body", "BodyHookLeft", "BodyHookRight":
				start(0, "ribs", int(choice.ends_with("Left")))
			_:
				if choice in b.COMBOS:
					if choice == "Double":
						follow[0].append(["jab", 1])
					follow[0].append(["ribs" if choice in ["HighLow", "Inside"] else "cross", 0])
					if choice in ["Rush", "Pressure", "Flurry"]:
						follow[0].append(["hook", 1])
				start(0, "jab", 1)

func can_kick(i: int, gap: float) -> bool:
	if not i and not b.kit.boxer_kicks:
		return false
	if captured:
		if i and (gap > 1.23 or pose_driver.flying()):
			return false
		if not i and (gap < 1.035 or gap > 1.29 or b.age < 1.95):
			return false
	if attacking(1-i) and actions[1-i].leg:
		return false
	if b.age < kick_after[i] or b.stamina[i] < 22. or gap < .98 or gap > 1.36:
		return false
	if i and not room_for_tail():
		return false
	return rng.randf() < (.53 if i else .32)

func room_for_tail() -> bool:
	var tip = b.walk.pos[1] + b.pair.basis.x * .91
	return b.walk.limit(tip).distance_to(tip) <= .04

func closing() -> bool:
	return b.age >= grab_after and b.remaining >= 4. and b.stamina[1] >= 21. and room_for_tail()

func try_grab() -> bool:
	# A grounded, fresh Rocky can close after a short exchange. Let an
	# already committed punch, a queued combination or a hop finish first.
	if actions != [null,null] or not closing() or b.age < b.walk.open_until:
		return false
	if b.distance_between > 1.22 or pose_driver.flying():
		return false
	if not follow[0].is_empty() or not follow[1].is_empty():
		return false
	var pressing = b.walk.initiative == 1 or b.distance_between < 1.045
	if rng.randf() > (.88 if pressing else .62):
		grab_after = b.age + rng.randf_range(1.4,2.7)
		return false
	grab_after = b.age + rng.randf_range(8.7,12.4)
	b.motion_layer.next_tie = maxf(b.motion_layer.next_tie,b.age+8.5)
	stats["clinch/rocky"] = stats.get("clinch/rocky",0)+1
	pose_driver.tie(b,true)
	return true

func advance_action(i: int,a,dt: float):
	a.t += dt * a.speed
	if a.force > 0. and not a.fired and a.t >= a.load_time:
		a.fired = true
		b.audio.cue("swing", b.active_speed, .57 if not a.leg else .83)
		if i:
			b.audio.effort(b.active_speed)
		else:
			b.secondary.exhale = .76

func tick(dt: float):
	b.clip_time += dt
	var w = b.walk
	if pose_driver.grip_time >= 0.:
		pose_driver.paired_tick(b,dt)
		return
	if actions == [null, null]:
		if try_grab():
			return
		if b.distance_between < 1.45 and not pose_driver.flying() and b.motion_layer.wants_clinch():
			grab_after = maxf(grab_after,b.age+5.5)
			if captured:
				clear_actions()
				pose_driver.tie(b)
			else:
				b.enter_clinch()
			return
		if b.age >= w.wait and b.age >= w.open_until:
			w.plan_route()
	for i in 2:
		wait[i] -= dt
		var a = actions[i]
		if a == null:
			decide(i)
			continue
		advance_action(i,a,dt)
		if a.t >= a.end:
			if a.force > 0. and a.result.is_empty():
				miss(i, a)
			actions[i] = null
			var delay = rng.randf_range(.33, .71) + .21 * (1.-.01*b.stamina[i])
			if a.kind in ["shell","slip","duck","withdraw"]:
				delay *= .37
			if a.leg:
				delay += .22
			wait[i] = .015 if not follow[i].is_empty() else delay
	steer(dt)

func steer(dt: float):
	var w = b.walk
	if b.age >= w.press_until:
		w.initiative = 1-w.initiative
		w.press_until = b.age + rng.randf_range(4.5, 7.8)
		w.change[w.initiative] = 0.
	var before = w.pos.duplicate()
	var axis = (w.pos[1]-w.pos[0]).normalized()
	var gap = b.distance_between
	var opening = b.age < w.open_until
	for i in 2:
		var a = actions[i]
		var f = axis * (1. if not i else -1.)
		var target = 1.17 if i else 1.26
		if i and not a and closing():
			target = .88
		if a and a.leg:
			target = (.965 if captured else 1.105) if i else 1.14
		elif attacking(i):
			target = .99 if i else 1.055
			if captured:
				target = .89 if i else .94
		elif a and a.kind == "withdraw":
			target = 1.53
		# Enter punching range with the feet when the actual striking
		# surface ends at the knuckles instead of beyond the IK marker.
		if not a or (not a.leg and a.kind != "withdraw"):
			target -= .104 if i else .13
		desired[i] = move_toward(desired[i], target, dt*1.6)
		var cmd = w.goal(i, axis, gap, i if attacking(i) else -1, true)
		if not opening and b.age >= w.escape[i]:
			var drive = clampf((gap - desired[i]) * (3.4 if attacking(i) else 2.45), -.69, 1.14)
			var urgency = .32 if i == w.initiative else -.32
			if gap > 1.52:
				urgency = 0.
			var drift = .24 * w.advance[i] + urgency
			cmd = cmd.slide(f) * .73 + f * (drive + drift) + w.corner_bias(w.pos[i]) * .48
			cmd = cmd.limit_length(1.34) * lerpf(.76, 1., b.stamina[i]*.01)
		# Pivot on the support foot during extension. The defender can
		# leave range; no position is corrected to make an attack land.
		var lock = 0.
		if a:
			lock = a.weight() if a.leg else .58*a.extension()
			if captured and a.leg:
				lock = smoothstep(0.,.115,a.t)*(1.-smoothstep(a.end-.14,a.end,a.t))
		w.vel[i] = w.vel[i].move_toward(cmd*(1.-lock), dt*(6.4 if lock > .12 else 3.65))
		w.pos[i] = w.limit(w.pos[i] + (w.vel[i] + w.push[i])*dt)
		w.push[i] *= exp(-6.9*dt)
	var need = (.869 if captured else .955) - w.pos[0].distance_to(w.pos[1])
	if need > 0.:
		for i in 2:
			w.pos[i] = w.limit(w.pos[i] + axis * (need * (i-.5)))
	w.frame()
	w.shape = b.distance_between
	w.foot_motion(before, dt)

func pose(dt: float):
	pose_driver.apply(b, actions, dt)
	b.contacts.solve(dt)
	b.series.watch()

func count_result(a, result: String):
	var key = a.kind + "/" + result
	stats[key] = stats.get(key, 0) + 1
	if pose_driver.driving and a.kind == "hind":
		stats["clinch/"+result] = stats.get("clinch/"+result,0)+1
	if trace:
		print("  %.3f %s %s" % [b.age, a.kind, result])

func miss(i: int, a):
	a.result = "miss"
	count_result(a, "miss")
	var ev = a.event(i)
	ev[1] = "miss"
	b.apply_event(ev)

# Called once per solved pose while the previous swept volumes still exist.
func detect(solver):
	for i in 2:
		var a = actions[i]
		if not a or not a.striking():
			continue
		var ev = a.event(i)
		var hit = solver.strike_contact(ev, a.leg, a.both)
		if hit.result == "miss":
			if a.t > a.peak + .024:
				miss(i, a)
			continue
		a.connects(hit.result)
		count_result(a, hit.result)
		var other = actions[1-i]
		if hit.result == "hit":
			if captured:
				pose_driver.receive(1-i,hit.region in [solver.BODY,solver.LOWER])
			follow[1-i].clear()
			wait[1-i] = maxf(wait[1-i], .15)
			if other and not other.fired and other.force > 0.:
				other.connects("interrupted")
		elif not other:
			wait[1-i] = minf(wait[1-i], .09)
		if solver.confirm(ev, hit):
			return
