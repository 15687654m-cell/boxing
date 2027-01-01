extends RefCounted
## Shared live clinch clock. The arms stay engaged while the ordinary
## two-foot strike runs through the same contact solver as an open kick.
var grip_time := -1.
var drive_pending := false
var driving := false
const RockyMotion = preload("res://src/fighters/rocky/rocky_motion.gd")
var rocky_motion = RockyMotion.new()

func end_grip():
	grip_time = -1.
	drive_pending = false
	driving = false

func tie(b, rocky := false):
	grip_time = 0.
	drive_pending = rocky
	driving = false
	b.motion_layer.ties += 1
	b.motion_layer.lead = 1 if rocky else b.next_attacker
	b.audio.cue("tie",b.active_speed,.7)

func grip() -> float:
	return smoothstep(0.,.42,grip_time)*(1.-smoothstep(1.65,2.14,grip_time))

func pull(_b, _dt: float) -> Vector3:
	return Vector3.ZERO

func paired_tick(b, dt: float):
	grip_time += dt
	var c = b.combat
	var w = b.walk
	var before = w.pos.duplicate()
	var axis = (w.pos[1]-w.pos[0]).normalized()
	var goal = lerpf(1.11,.64,grip())
	if drive_pending and grip_time >= .43:
		drive_pending = false
		if b.distance_between < .86 and c.room_for_tail() and b.stamina[1] >= 16.:
			c.start(1,"hind",0)
			var kick = c.actions[1]
			kick.speed = maxf(.96,kick.speed)
			# A held opponent has little room to evade, but the hocks
			# also have less distance to accelerate than in open space.
			kick.force *= .50
			driving = true
			c.stats["clinch/kick"] = c.stats.get("clinch/kick",0)+1
	if driving:
		var a = c.actions[1]
		c.advance_action(1,a,dt)
		# Make room for the hocks as the hips rock back, keeping the
		# shoulders within reach. Do not pull either foot onto the target.
		goal += .165*smoothstep(.04,.40,a.t)*(1.-smoothstep(.72,1.10,a.t))
		if a.t >= a.end:
			if a.result.is_empty():
				c.miss(1,a)
			c.actions[1] = null
			driving = false
	var center = (w.pos[0]+w.pos[1])*.5 + pull(b,dt)
	for i in 2:
		w.vel[i] = Vector3.ZERO
		w.push[i] *= exp(-6.9*dt)
		w.pos[i] = w.limit(w.pos[i].move_toward(center+axis*(i-.5)*goal,dt*1.04))
	w.frame()
	w.shape = b.distance_between
	w.foot_motion(before,dt)
	if grip_time >= 2.14:
		end_grip()
		c.wait = [.16,.38]
		c.desired = [1.12,1.07]

func grip_goal(b,d,k: int,goal: Vector3) -> Vector3:
	var i = d.id
	var partner = b.dynamics[1-i]
	var joint = (12 if k == 0 else 6) if i else (54 if k == 0 else 12)
	var target = partner.rig.get_bone_pose_position(joint)
	if i:
		target += RockyMotion.grip_offset(k,grip_time)
	else:
		target += Vector3(.055,.018,.092) if k == 0 else Vector3(-.067,-.147,-.093)
	var lock = d.rig.global_transform.affine_inverse()*(partner.rig.global_transform*target)
	# Rocky reaches first. The second paw closes a fraction later.
	var strength = grip()
	if i:
		if k == 0:
			strength *= smoothstep(.13,.43,grip_time)
	elif drive_pending:
		strength *= smoothstep(.16,.32,grip_time)
	return goal.lerp(lock,strength)
