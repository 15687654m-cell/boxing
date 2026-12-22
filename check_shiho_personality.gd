extends SceneTree
## Regression checks for Shiho's context-aware taunt/personality layer.
var errors := 0

func verify(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ", label)
		errors += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var bout = load("res://Match.tscn").instantiate()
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
	verify(not bout.hud.shiho_line.is_empty(), "a contextual hit line is displayed")
	var first_line = bout.hud.shiho_line
	ai.on_her_hit(7.1, "body")
	verify(bout.hud.shiho_line == first_line, "taunt cooldown suppresses rapid repeated lines")
	ai.reset()
	var before_hurt = ai.dominance
	var aggression_before_hurt = ai.aggression
	ai.on_her_hurt(7.0, "body")
	verify(ai.dominance < before_hurt, "dominance falls when Shiho is hit")
	verify(ai.aggression > aggression_before_hurt, "Shiho becomes more aggressive after taking a hit")
	verify(not bout.hud.shiho_line.is_empty(), "Shiho reacts to taking a heavy hit")
	ai.reset()
	ai.on_rocky_falls()
	verify(ai.dominance > 0.7, "dominance rises after Rocky is knocked down")
	verify(not bout.hud.shiho_line.is_empty(), "Shiho taunts when Rocky falls")
	ai.reset()
	ai.on_shiho_falls()
	verify(ai.dominance < 0.4, "dominance falls when Shiho is knocked down")
	ai.reset()
	ai.on_match_end(0)
	verify(not bout.hud.shiho_line.is_empty(), "Shiho has a distinct victory line")
	bout.queue_free()
	await process_frame
	print("SHIHO PERSONALITY CHECKS — ", errors, " errors")
	quit(1 if errors else 0)
