extends SceneTree
## Regression checks: personality state still reacts, but spoken/text taunts stay disabled.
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
	var ai = bout.shiho_ai
	verify(ai != null, "Shiho personality layer is installed")
	if ai == null:
		bout.queue_free()
		quit(1)
		return

	bout.phase = "live"
	ai.reset()
	var initial = ai.dominance
	ai.on_her_hit(7.1, "body")
	verify(ai.dominance > initial, "Shiho gains dominance after landing a hit")
	verify(bout.hud.shiho_line.is_empty(), "no dialogue after a landed hit")

	var before_hurt = ai.dominance
	var aggression_before_hurt = ai.aggression
	ai.on_her_hurt(7.0, "body")
	verify(ai.dominance < before_hurt, "dominance falls when Shiho is hit")
	verify(ai.aggression > aggression_before_hurt, "Shiho becomes more aggressive after taking a hit")
	verify(bout.hud.shiho_line.is_empty(), "no dialogue after taking a hit")

	ai.reset()
	ai.on_rocky_falls()
	verify(ai.dominance > 0.7, "dominance rises after Rocky is knocked down")
	verify(bout.hud.shiho_line.is_empty(), "no dialogue when Rocky falls")

	ai.reset()
	ai.on_shiho_falls()
	verify(ai.dominance < 0.4, "dominance falls when Shiho is knocked down")
	verify(bout.hud.shiho_line.is_empty(), "no dialogue when Shiho falls")

	ai.reset()
	ai.on_round_start(2)
	ai.quiet_time = 17.1
	ai.tick(0.1)
	ai.on_match_end(0)
	verify(bout.hud.shiho_line.is_empty(), "no opening, round, idle or victory dialogue")

	bout.queue_free()
	await process_frame
	print("SHIHO PERSONALITY CHECKS — ", errors, " errors")
	quit(1 if errors else 0)
