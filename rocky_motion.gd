extends RefCounted
## Additive CC0 motion for the flat Rocky rig. One sample per physics pose,
## shared by the body and both arm solvers. No independently running clock.
const Tracks = preload("res://rocky_tracks.gd")
var body := Vector3.ZERO
var face := Vector3.ZERO
var guard := Vector3.ZERO
var punch := []
var reach := 0.0
var lead := 1
var hop := ""
var attack := ""
var reaction := 0.0

static func sample(clip: String, frame: float) -> Array:
	var keys: Array = Tracks.CLIPS[clip]
	var at := clampf(frame, 0.0, keys.size() - 1.0)
	var j := mini(floori(at), keys.size() - 2)
	var row := []
	for channel in keys[j].size():
		row.append(keys[j][channel].lerp(keys[j+1][channel], at - j))
	return row

func clear() -> void:
	body = Vector3.ZERO
	face = Vector3.ZERO
	guard = Vector3.ZERO
	punch = []
	reach = 0.0
	hop = ""
	attack = ""
	reaction = 0.0

func prepare(b, air: Vector2, custom: bool, space: float) -> void:
	clear()
	if custom or b.phase not in ["intro", "live", "ready"]:
		return
	var layer = b.boxing
	var idle := sample("Idle", fposmod(b.age * 30.0, 90.0))
	body = idle[0] * space
	face = idle[1]
	guard = idle[2] * 0.55 * space
	if air.y > 0.0:
		# The original running hop starts at touchdown. Align the apex
		# with the existing ballistic flight, leaving the feet on their IK.
		hop = "Hop" if air.y > 0.22 else "Hop_Fast"
		var count := float(Tracks.CLIPS[hop].size()-1)
		var u := clampf((air.x + 0.065) / (air.y + 0.125), 0.0, 1.0)
		var jump := sample(hop, count * u)
		body += jump[0] * Vector3(0.91, 0.0, 0.16) * space
		face += jump[1] * Vector3(0.35, 0.68, 0.68)
		guard += jump[2] * 0.34 * space
	for n in layer.cue.size():
		var e: Array = layer.cue[n]
		if e[2] != 1 or e[4] not in ["jab", "cross"]:
			continue
		var dt: float = b.clip_time - e[0]
		var w := smoothstep(-0.33, -0.15, dt) * (1.0 - smoothstep(0.13, 0.34, dt))
		if w <= reach:
			continue
		reach = w
		lead = 1 if e[5] > 0 else 0
		attack = "Box_Combo" if layer.cue.size() > 1 else "Box"
		# First extension is source frame 22 in Box, 21 and 33 in
		# Box_Combo. Mirror the whole pose when the right paw leads.
		var peak := 8 if attack == "Box" else (7 if n == 0 else 19)
		punch = sample(attack, peak + clampf(dt * 24.0, -6.0, 5.0))
	if reach > 0.0:
		body += punch[0] * Vector3(0.8, -0.64 if lead else 0.64, 0.7) * reach * space
		face += punch[1] * reach
		guard *= 1.0 - reach
	var since: float = b.age - layer.last_impact[1]
	if since >= 0.0 and since < 0.60:
		var hit := sample("Hit", since * 75.0)
		reaction = clampf(layer.force[1], 0.0, 1.0) * (1.0 - smoothstep(0.42, 0.60, since))
		var chin := 0.05 if layer.to_ribs[1] else 0.21
		body += hit[0] * Vector3(chin, layer.side[1] * 0.32, 0.12) * reaction * space
		face += hit[1] * Vector3(chin, 0.46, 0.46) * reaction
		guard += hit[2] * (0.095 * reaction)
	reach *= space

func arm(pair: Array, k: int, unlocked: float) -> void:
	if unlocked <= 0.0:
		return
	for j in 2:
		pair[j] = pair[j].rotated(Vector3.BACK, guard[j] * unlocked)
		if reach > 0.0:
			var axis: Vector3 = punch[(2 if k == lead else 4) + j]
			if lead == 0:
				axis.z = -axis.z
			var w := 0.59 if k == lead else 0.40
			pair[j] = pair[j].slerp(axis.normalized(), reach * unlocked * w).normalized()

# The ears have independent roots in Rocky's flattened skeleton.
static func expression(d, angles: Vector3) -> void:
	var skull: Vector3 = d.rig.get_bone_pose_position(28)
	d.move_bones(d.head_bones, d.pivot(skull, Basis(Vector3.FORWARD, angles.x)))
	for k in 2:
		var j := 29 + k*2
		var root: Vector3 = d.rig.get_bone_pose_position(j)
		d.move_bones([j,j+1], d.pivot(root, Basis(Vector3.BACK, angles[1+k])))
