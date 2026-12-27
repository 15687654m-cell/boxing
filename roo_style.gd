extends RefCounted
## Extra movement in open play. Paired clinches retain their own IK and
## the non-scoring tail push from roo_exchange.gd.
const Contact = preload("res://contact_solver.gd")
const Video = preload("res://roo_video.gd")
const KICKS := true
const KICK_TIME := 1.15
const KICK_DAMAGE := 6.0
var b
var rng := RandomNumberGenerator.new()
var kick := -1.0
var resolved := false
var next_kick := 6.0
var tall := 0.0
var motion = preload("res://rocky_motion.gd").new()
var tail_support = preload("res://roo_exchange.gd").new()

func _init(game) -> void:
	b = game
	tail_support.style = b.Roo.PUSH

func reset() -> void:
	motion.clear()
	rng.seed = (b.rng.seed ^ 71337) + b.round_id
	next_kick = b.age + 6.0
	kick = -1.0
	resolved = false
	tall = 0.0

func apply(d, dt: float) -> void:
	if b.phase == "clinch" and not b.demo and not b.motion_layer.clinch.roo.style:
		# Only move the held gloves, not an inside punch in progress.
		if b.motion_layer.clinch.controlled[1]:
			for k in 2:
				var t: float = b.phase_time * 11.0 + k * PI
				d.hands[k].position += Vector3(-0.03 * cos(t), 0.04 * sin(t), 0.0) * b.motion_layer.lock
	var drill := ""
	if b.demo and b.demo_index > 0 and b.current == "Guard":
		drill = b.program[b.demo_index - 1]
	if (b.demo and drill not in ["RooRise", "RooKick"]) or b.phase != "live" or b.series.active or d.falling:
		kick = -1.0
		tall = 0.0
		return
	if drill == "RooRise":
		kick = -1.0
	elif drill == "RooKick":
		kick = b.clip_time / b.clip_rate - 0.34
		if kick < 0.0 or kick >= KICK_TIME:
			kick = -1.0
	else:
		_timers(dt)
	# Work on this tick's fresh pose, before glove IK and rope confinement.
	# Do not rotate a recorded punch or its target out of alignment.
	var guarding: bool = b.current == "Guard"
	tall = move_toward(tall, 1.0 if guarding else 0.0, dt * 4.0)
	if tall <= 0.0:
		return
	var rig: Skeleton3D = d.rig
	var hips := rig.get_bone_pose_position(d.hip)
	var rear := smoothstep(0.0, 0.34, kick) * (1.0 - smoothstep(0.75, KICK_TIME, kick))
	# Keep the approach and the contact test on their gameplay clocks.
	# Use the traced hocks for timing. The CC0 take still supplies the
	# head and ears, the ankle roll and part of the backward lean.
	var trace := []
	var lean := 0.0
	var ankle_turn := 0.0
	if kick >= 0.0:
		var frame := kick * 56.0 if kick <= 0.5 else 28.0 + 32.0 * (kick - 0.5) / (KICK_TIME - 0.5)
		var key: Array = motion.sample("Tail_Kick", frame)
		var foot_key: Vector3 = key[3]
		trace = Video.kick(kick, KICK_TIME)
		var trunk: Vector2 = trace[0] - trace[1]
		ankle_turn = smoothstep(-0.06, 0.22, foot_key.z)
		lean = -key[0].x * 0.42 + (0.34 - atan2(trunk.x, trunk.y)) * 0.50 * rear
		motion.expression(d, key[1] * Vector3(0.68, 0.72, 0.72))
	var foe = b.dynamics[0]
	var target: Vector3 = foe.actor.transform * foe.rig.get_bone_pose_position(foe.hip)
	if rear > 0.0:
		# Hop into range before extending the legs. A retreat can still
		# outrun the bounded approach, in which case there is no hit.
		var gap: float = (d.actor.transform * hips).x - target.x
		d.actor.position.x -= rear * clampf(gap - 1.06, 0.0, 0.87)
	var chest: Transform3D = d.pivot(hips, Basis(Vector3.FORWARD, 0.16 * tall + 0.25 * rear + lean))
	d.move_bones(d.torso_bones, chest)
	d.move_bones(d.head_bones, chest)
	for k in 2:
		d.move_bones(d.right_arm if k == 0 else d.left_arm, chest)
		d.hands[k].transform = chest * d.hands[k].transform
		if not trace.is_empty():
			# Calibrate travel against the 53 px forward reach and 50 px
			# standing hock drop. The far leg retracts several frames first.
			var heel: Vector2 = trace[0] - trace[2 + k]
			var strike := smoothstep(12.0, 50.0, heel.x) * rear
			var tuck := smoothstep(-50.0, -19.0, heel.y) * (1.0 - strike) * rear
			if strike + tuck <= 0.0:
				continue
			var j := 69 + k * 12
			var foot := rig.get_bone_pose_position(j + 2)
			var goal := hips + Vector3(-0.77, 0.08, -0.09 if k == 0 else 0.09)
			goal.z += clampf(target.z - hips.z, -0.14, 0.14)
			goal.y = clampf(target.y + 0.12, hips.y, hips.y + 0.24)
			var pole := Vector3(-0.63, 0.81, -0.15 if k == 0 else 0.15)
			var folded := hips + Vector3(-0.17, -0.30, -0.13 if k == 0 else 0.13)
			var aim := foot + (folded - foot) * tuck + (goal - foot) * strike
			d.steps.align(j, rig.get_bone_pose_position(j), aim, pole, minf(1.0, tuck + strike))
			var ankle := rig.get_bone_pose_position(j + 2)
			d.move_bones(range(j + 2, j + 12), d.pivot(ankle, Basis(Vector3.FORWARD, (0.72 + 0.32 * ankle_turn) * strike + 0.32 * tuck)))
	if rear > 0.0:
		# Plant the tail using the curved chain from the existing push.
		tail_support.tail(d, Vector3.ZERO, 1.73 + kick * 1.085 / KICK_TIME)

	if guarding and drill != "RooKick":
		_rise(d, drill == "RooRise")

# A low watch, slow rise and two little changes of support. In a live
# exchange the walk solver retains the feet and the ropes take precedence.
func _rise(d, showcase: bool) -> void:
	var duration: float = b.Motion.BOOK.Guard.duration / b.clip_rate
	var progress: float = b.clip_time / b.Motion.BOOK.Guard.duration
	var t := progress * Video.RISE_TIME
	var w := smoothstep(0.0, 0.41, t) * (1.0 - smoothstep(2.40, Video.RISE_TIME, t))
	if not showcase:
		w *= 0.65 * b.boxing.room(1) * smoothstep(1.25, 1.90, b.distance_between)
		w *= smoothstep(0.7, 1.25, duration)
		if kick >= 0.0:
			w *= 1.0 - smoothstep(0.0, 0.20, kick) * (1.0 - smoothstep(0.95, KICK_TIME, kick))
	if w <= 0.0:
		return
	var row := Video.sample(Video.RISE, 2358.0 + t * Video.FPS)
	var trunk: Vector2 = row[0] - row[1]
	var wrist: Vector2 = row[2] - row[1]
	var lift: Vector2 = row[3] * 0.012 if showcase else Vector2.ZERO
	var low := smoothstep(0.40, 0.91, atan2(trunk.x, trunk.y))
	var shift := Vector3(0.065 * low, minf(lift.x, lift.y) - 0.092 * low, 0.0) * w
	var rig: Skeleton3D = d.rig
	var hips := rig.get_bone_pose_position(d.hip)
	var pitch := (atan2(trunk.x, trunk.y) - 0.31) * 0.94 * w
	var chest: Transform3D = d.pivot(hips, Basis(Vector3.BACK, pitch))
	chest.origin += shift
	var skull := rig.get_bone_pose_position(d.skull)
	var nod: Transform3D = d.pivot(skull - Vector3.UP * 0.12, Basis(Vector3.BACK, -pitch * 0.80))
	rig.set_bone_pose_position(d.hip, hips + shift)
	d.move_bones(d.torso_bones, chest)
	d.move_bones(d.head_bones, chest * nod)
	b.boxing.balance_tail(d, Transform3D(Basis.IDENTITY, shift), 0.0, 0.0, 0.0)
	for k in 2:
		var j := 69 + k * 12
		var ankle := rig.get_bone_pose_position(j + 2) + Vector3.UP * lift[k] * w
		d.steps.align(j, rig.get_bone_pose_position(j) + shift, ankle)
		d.move_bones(d.left_arm if k else d.right_arm, chest)
		d.hands[k].transform = chest * d.hands[k].transform
		var shoulder := rig.get_bone_pose_position(b.motion_layer.shoulder(d, k))
		var side := 1.0 if k else -1.0
		var paw := Vector3(-0.093 + wrist.x * 0.010, -wrist.y * 0.012 + side * 0.035, side * 0.057)
		b.motion_layer.place_hand(d, k, shoulder + paw, Vector3(0.50, -0.61, side * 0.54), w)

func _timers(dt: float) -> void:
	if kick < 0.0:
		if not KICKS or not b.walk.moving or b.current != "Guard" or b.age < next_kick:
			return
		var gap: float = b.walk.pos[0].distance_to(b.walk.pos[1])
		var window: float = (b.Motion.BOOK.Guard.duration - b.clip_time) / b.clip_rate
		if gap > 1.0 and gap < 2.2 and b.stamina[1] > 18.0 and b.remaining > 2.0 and window >= KICK_TIME:
			kick = 0.0
			resolved = false
			next_kick = b.age + rng.randf_range(7.0, 13.0)
			b.stamina[1] = maxf(0.0, b.stamina[1] - 7.0)
			b.audio.cue("swing", b.active_speed, 0.5)
		return
	if b.current != "Guard":
		kick = -1.0
		return
	kick += dt
	if kick >= KICK_TIME:
		kick = -1.0

# Wait for the final skinned-foot and torso capsules, after body separation.
func resolve_kick() -> void:
	if b.demo or resolved or kick < 0.5 or b.phase != "live" or b.current != "Guard":
		return
	resolved = true
	for foot in b.contacts.core[1]:
		if foot.skin_bone not in [71, 83]:
			continue
		for torso in b.contacts.core[0]:
			if torso.skin_bone not in [0, 1]:
				continue
			if Contact.offset(foot, torso).length() <= foot.r + torso.r + Contact.TOUCH:
				_hit()
				return

func _hit() -> void:
	var line: Vector3 = b.walk.pos[0] - b.walk.pos[1]
	if line.length() > 2.1 or rng.randf() < 0.3 + 0.3 * b.stamina[0] * 0.01:
		return
	b.health[0] = maxf(1.0, b.health[0] - KICK_DAMAGE)
	b.stamina[0] = maxf(0.0, b.stamina[0] - 6.0)
	b.hits[1] += 1
	b.walk.push[0] += line.normalized() * 2.4
	b.boxing.impact(0, KICK_DAMAGE, "body", 1, false)
	b.audio.accent("body", 5.5, b.active_speed)
