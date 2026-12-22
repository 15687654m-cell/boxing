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
	print("BRAIN — ", errors, " errors")
	b.queue_free()
	quit(1 if errors else 0)
