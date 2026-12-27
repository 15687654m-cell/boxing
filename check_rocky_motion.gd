extends SceneTree
## Run with godot --headless --path . -s res://check_rocky_motion.gd
const Video = preload("res://roo_video.gd")
const Motion = preload("res://rocky_motion.gd")
const Tracks = preload("res://rocky_tracks.gd")
var failures := 0

func verify(ok: bool, label: String) -> void:
	if ok:
		return
	if failures < 8:
		printerr("FAIL ", label)
	failures += 1

func _initialize():
	run.call_deferred()

func check_traces():
	for keys in [Video.RISE, Video.ENTRY, Video.KICK, Video.PUSH]:
		var last := -1
		for row in keys:
			verify(row[0] > last and row.size() == keys[0].size(), "trace order and columns")
			last = row[0]
			var pose := Video.sample(keys, row[0])
			for j in pose.size():
				verify(pose[j].is_equal_approx(row[j+1]), "film frame " + str(last))
		var mid := Video.sample(keys, (keys[0][0] + keys[1][0]) * 0.5)
		verify(mid[0].is_equal_approx(keys[0][1].lerp(keys[1][1], 0.5)), "film interpolation")
	var reach := Video.entry(0.34 + 10.0 / Video.FPS)
	verify(reach[2].y > reach[1].y and reach[3].y < reach[1].y, "staggered reach")
	verify(Video.push(2.19).y > 0.80 and Video.push(2.33).y > 0.80, "paired push window")

func run():
	check_traces()
	for clip in Tracks.CLIPS:
		var rows: Array = Tracks.CLIPS[clip]
		for row in rows:
			for v in row:
				verify(v.is_finite(), "non-finite sample in " + clip)
		var mid: Array = Motion.sample(clip, 0.5)
		verify(mid[0].is_equal_approx((rows[0][0]+rows[1][0])*0.5), "interpolation " + clip)
	verify(Motion.sample("Idle", 0) == Motion.sample("Idle", 90), "idle loop seam")
	verify(Motion.sample("Tail_Kick", 28)[3].x > 0.54, "source ankle extension")
	var b = load("res://Match.tscn").instantiate()
	b.random_seed = 265
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled = false
	await process_frame
	b.toggle_demo(true, true)
	var rig: Skeleton3D = b.dynamics[1].rig
	var clips := {}
	var visits := {}
	var score := []
	var high := 0.0
	var ears := 0.0
	var paused_once := false
	var low := 0.0
	var upright := 0.0
	var paw_low := 0.0
	var paw_high := 0.0
	var stagger := 0.0
	var push := 0.0
	for frame in range(60 * 32):
		b.advance_frame(1.0 / 60.0)
		if not b.demo:
			break
		var m = b.roo.motion
		if b.demo_index > 0:
			visits[b.program[b.demo_index - 1]] = true
		if b.phase == "clinch":
			var glove: float = b.dynamics[1].hands[1].position.y - rig.get_bone_pose_position(54).y
			if b.phase_time > 0.32 and b.phase_time < 0.47:
				paw_low = minf(paw_low, glove)
			if b.phase_time > 0.62 and b.phase_time < 0.82:
				paw_high = maxf(paw_high, glove)
			if b.motion_layer.clinch.roo.style == b.Roo.PUSH and absf(b.phase_time - 2.25) < 0.05:
				push = maxf(push, minf(rig.get_bone_pose_position(71).y, rig.get_bone_pose_position(83).y))
		if b.phase != "live":
			continue
		if b.demo_index > 0 and b.program[b.demo_index - 1] == "RooRise":
			var t: float = b.clip_time / b.clip_rate
			var lean := rig.get_bone_pose_position(3).x - rig.get_bone_pose_position(28).x
			if absf(t - 0.45) < 0.009:
				low = lean
			if absf(t - 1.30) < 0.009:
				upright = lean
			verify(b.roo.kick < 0.0 and b.hits == [0,0], "no strike during rise")
		if m.hop != "":
			clips[m.hop] = true
		if m.reach > 0.1:
			clips[m.attack] = true
			var pair := [Vector3.DOWN, Vector3.UP]
			m.arm(pair, m.lead, 0.0)
			verify(pair == [Vector3.DOWN, Vector3.UP], "contact lock")
		if m.reaction > 0.0:
			clips["Hit"] = true
		ears = maxf(ears, absf(m.face.y - m.face.z))
		for j in [13, 14, 28, 29, 31, 55, 56, 71, 83, 113]:
			verify(rig.get_bone_pose(j).is_finite(), "invalid pose on bone " + str(j))
		if b.roo.kick >= 0.0:
			if b.roo.kick > 0.72 and b.roo.kick < 0.87:
				stagger = maxf(stagger, rig.get_bone_pose_position(71).y - rig.get_bone_pose_position(83).y)
			if score.is_empty():
				score = b.hits.duplicate()
			verify(b.hits == score and not b.roo.resolved, "demo kick scored")
			if b.roo.kick >= 0.49 and b.roo.kick <= 0.55:
				high = maxf(high, minf(rig.get_bone_pose_position(71).y, rig.get_bone_pose_position(83).y))
				if not paused_once:
					var held := rig.get_bone_pose(71)
					b.paused = true
					b.advance_frame(0.3)
					verify(held.is_equal_approx(rig.get_bone_pose(71)), "kick advanced on pause")
					b.paused = false
					paused_once = true
		if frame % 60 == 0:
			print("ROCKY frame ", frame, " ", b.current, " hits ", b.hits)
	print("WILD lean ", low, " to ", upright, " glove ", paw_low, " to ", paw_high, " split ", stagger, " push ", push)
	verify(low - upright > 0.20, "measured rise from low stance")
	verify(paw_high - paw_low > 0.24, "lift paws on entry")
	verify(stagger > 0.17, "asymmetric kick recovery")
	verify(push > 0.74, "paired push stays high")
	verify(high > 0.55 and paused_once, "hind feet lift together")
	verify(ears > 0.01, "independent ear movement")
	verify(clips.has("Box") and clips.has("Box_Combo"), "punch samples")
	verify(clips.has("Hop") or clips.has("Hop_Fast"), "hop samples")
	verify(visits.size() == b.ROO_DRILLS.size() and b.phase == "ready", "complete Shift+T drill")
	verify(b.roo.kick < 0 and b.roo.motion.reach == 0.0, "drill reset")
	print("ROCKY ", clips.keys(), " feet ", high, " ear delta ", ears, " steps ", visits.size(), " errors ", failures)
	b.queue_free()
	quit(1 if failures else 0)
