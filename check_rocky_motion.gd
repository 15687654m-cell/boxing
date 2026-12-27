extends SceneTree
## Run with godot --headless --path . -s res://check_rocky_motion.gd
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

func run():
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
	for frame in range(60 * 32):
		b.advance_frame(1.0 / 60.0)
		if not b.demo:
			break
		var m = b.roo.motion
		if b.demo_index > 0:
			visits[b.program[b.demo_index - 1]] = true
		if b.phase != "live":
			continue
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
	verify(high > 0.55 and paused_once, "hind feet lift together")
	verify(ears > 0.01, "independent ear movement")
	verify(clips.has("Box") and clips.has("Box_Combo"), "punch samples")
	verify(clips.has("Hop") or clips.has("Hop_Fast"), "hop samples")
	verify(visits.size() == b.ROO_DRILLS.size() and b.phase == "ready", "complete Shift+T drill")
	verify(b.roo.kick < 0 and b.roo.motion.reach == 0.0, "drill reset")
	print("ROCKY ", clips.keys(), " feet ", high, " ear delta ", ears, " steps ", visits.size(), " errors ", failures)
	b.queue_free()
	quit(1 if failures else 0)
