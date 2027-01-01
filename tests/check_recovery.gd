extends SceneTree
## Regression check: both fighters receive independent persistent recovery decay.
var errors := 0

func verify(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ", label)
		errors += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var bout = load("res://scenes/Match.tscn").instantiate()
	root.add_child(bout)
	await process_frame
	bout.demo = false
	bout.practice = false
	bout.preview = false
	bout.recovery_efficiency[0] = 1.0
	bout.recovery_efficiency[1] = 1.0
	bout.career_bouts = 0
	bout.career_penalty_applied = false
	bout.rng.seed = 4100
	bout.apply_career_penalty()
	var shiho = bout.recovery_efficiency[0]
	var rocky = bout.recovery_efficiency[1]
	verify(shiho >= .91 and shiho <= .95, "Shiho loses a random 5–9% recovery efficiency")
	verify(rocky >= .91 and rocky <= .95, "Rocky loses a random 5–9% recovery efficiency")
	verify(shiho < 1.0 and rocky < 1.0, "both fighters are affected")
	verify(bout.career_bouts == 1, "completed bout counter increments once")
	bout.apply_career_penalty()
	verify(is_equal_approx(bout.recovery_efficiency[0], shiho), "Shiho is not penalized twice for one bout")
	verify(is_equal_approx(bout.recovery_efficiency[1], rocky), "Rocky is not penalized twice for one bout")
	verify(bout.career_bouts == 1, "bout counter is not double-counted")
	bout.queue_free()
	await process_frame
	print("RECOVERY CHECKS — ", errors, " errors")
	quit(1 if errors else 0)
