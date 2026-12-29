extends RefCounted
## Load locally converted motion only. Source FBX files stay outside the project.
const FILE := "user://mixamo_boxing.json"
const LANES := 12
var clips := {}
var frames := [[], []]
var weights := [0.0, 0.0]
var active := ["", ""]
const RATE := 60.0

func _init():
	if FileAccess.file_exists(FILE):
		read_clips(JSON.parse_string(FileAccess.get_file_as_string(FILE)))

func read_clips(data) -> bool:
	if not data is Dictionary or not data.get("clips") is Dictionary:
		return false
	if data.get("fps") != 60:
		return false
	var loaded := {}
	for key in data.clips:
		var rows = data.clips[key]
		if not key is String or not rows is Array or rows.size() < 2:
			return false
		var samples := PackedVector3Array()
		for row in rows:
			if not row is Array or row.size() != LANES:
				return false
			for channel in LANES:
				var axis = row[channel]
				if not axis is Array or axis.size() != 3:
					return false
				for component in axis:
					if not (component is int or component is float) or not is_finite(component):
						return false
				var v := Vector3(axis[0], axis[1], axis[2])
				if not v.is_finite() or v.length() > 100.0:
					return false
				if channel not in [7, 9, 11] and v.length() < 0.1:
					return false
				samples.append(v)
		var peak := 0
		var extent := -INF
		var side := 2 if key.ends_with("Left") else 0
		for i in rows.size():
			var base: int = i*LANES + side
			var fist := samples[base]*0.273 + samples[base+1]*0.331
			var score: float = fist.x + (fist.y*0.55 if key.begins_with("Uppercut") else 0.0)
			if score > extent:
				peak = i
				extent = score
		loaded[key] = {"samples":samples, "count":rows.size(), "peak":peak}
	clips = loaded
	return not clips.is_empty()

func sample(key: String, phase: float, facing: float, mirror: bool) -> Array:
	var clip: Dictionary = clips[key]
	var data: PackedVector3Array = clip.samples
	var at: float = clampf(phase, 0.0, 1.0)*(clip.count-1)
	var before := floori(at)
	var after := mini(before+1, clip.count-1)
	var output := []
	for lane in LANES:
		var source := int(lane)
		if mirror and (lane < 4 or lane in [7, 8, 9, 10]):
			source = (lane ^ 2) if lane < 4 else (lane + 2 if lane < 9 else lane - 2)
		var v := data[before*LANES + source].lerp(data[after*LANES + source], at-before)
		if mirror and lane == 5:
			v = -v
		if lane not in [7, 9, 11]:
			if v.is_zero_approx():
				v = data[before*LANES + source]
			v = v.normalized()
		output.append(v * Vector3(facing, 1.0, -facing if mirror else facing))
	return output

func choose(d, game, layer):
	var id: int = d.id
	weights[id] = 0.0
	active[id] = ""
	if clips.is_empty() or not game.kit.motion_on or d.falling:
		return
	var key := "Idle"
	var mirror := false
	var phase := 0.0
	var foot = layer.feet[id]
	var gain := 1.0
	if game.current == "Guard" and foot.swing >= 0 and clips.has(foot.take):
		key = foot.take
		phase = foot.u
		gain = sin(PI * phase)
	elif clips.has(key):
		phase = pingpong((game.age + id*0.41)*RATE / (clips[key].count - 1), 1.0)
	var nearest := INF
	var near_event := []
	var local_time := 0.0
	for event in layer.cue:
		var relative: float = layer.sample_time(game.clip_time) - event[0]
		if absf(relative) < nearest:
			near_event = event
			nearest = absf(relative)
			local_time = relative
	if nearest < 0.5:
		var e := near_event
		var suffix := "Left" if e[5] > 0 else "Right"
		if id == e[2]:
			key = {"body":"BodyHook", "hook":"Hook", "cross":"Cross", "up":"Uppercut"}.get(e[4], "Jab") + suffix
		elif e[1] == "miss":
			key = "Dodge" + suffix
		elif e[1] == "guard":
			key = "Block" + suffix
		else:
			key = "StomachHit" if e[4] == "body" else "HeadHit"
		if not clips.has(key) and key.ends_with(suffix):
			key = key.trim_suffix(suffix) + ("Right" if suffix == "Left" else "Left")
			mirror = true
		if not clips.has(key):
			return
		var hit: float = clampf(float(clips[key].peak)/(clips[key].count-1), 0.15, 0.85) if id == e[2] else 0.45
		if key in ["HeadHit","StomachHit"]:
			hit = 0.12
		phase = lerpf(0.0, hit, (local_time+0.5)*2.0) if local_time < 0.0 else lerpf(hit, 1.0, local_time*2.0)
		gain = 1.0 - smoothstep(0.30, 0.5, nearest)
	if not clips.has(key):
		return
	frames[id] = sample(key, phase, d.facing, mirror)
	weights[id] = gain * game.capture_layer.influence
	active[id] = key

# Preserve the SI-unit lift profile but let the support planner set the
# landing time, horizontal travel and contact floor for each character.
func lift(id: int, foot: int, u: float, fallback: float) -> float:
	if weights[id] <= 0.0 or active[id] not in ["Advance", "Retreat", "SideStepLeft", "SideStepRight"]:
		return fallback
	var a: Vector3 = frames[id][7 + 2*foot]
	var b: Vector3 = frames[id][9 - 2*foot]
	var height := clampf(absf(a.y-b.y), 0.018, 0.090) * sin(PI*u)
	return lerpf(fallback, height, weights[id])
