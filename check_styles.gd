extends SceneTree
## Headless style comparison. One short round per seed and style pair.
var errors = 0
const SEEDS = 10
const BALANCE_SEEDS = 16

func verify(ok, label):
	if not ok:
		if errors < 12:
			printerr("FAIL ", label)
		errors += 1

func _initialize():
	run.call_deferred()

func share(counts, key, total):
	return 0.0 if total <= 0 else float(counts.get(key, 0)) / float(total)

func play(b, shiho, rocky, seed, seconds = 16):
	b.style_shiho = shiho
	b.style_rocky = rocky
	b.round_seconds = seconds
	b.max_rounds = 1
	b.rng.seed = seed
	b.reset_match()
	b.brain.clear_counts()
	b.start_round()
	var frames = 0
	while b.phase != "end" and frames < 60 * (seconds + 54):
		b.advance_frame(1.0 / 60.0)
		frames += 1
	var brain = b.brain
	var total = brain.exchanges
	return {
		"end": b.phase == "end",
		"ko": b.knockout,
		"hits": b.hits[0] + b.hits[1],
		"n": total,
		"single": share(brain.pool_counts, "SINGLE", total),
		"combo": share(brain.pool_counts, "COMBOS", total),
		"evade": share(brain.pool_counts, "EVASIONS", total),
		"block": share(brain.pool_counts, "BLOCKS", total),
		"low": share(brain.pool_counts, "LOW_COST", total),
		"jab": share(brain.move_counts, "Jab", total),
		"probe": share(brain.move_counts, "Probe", total),
	}

func balance(b, kicks: bool):
	b.kit.boxer_kicks = kicks
	var wins = [0, 0]
	var hits = [0, 0]
	var damage = [0., 0.]
	for s in BALANCE_SEEDS:
		var row = play(b, "Классика", "Классика", 5300 + s * 31, 35)
		verify(row.end, "balance round finished")
		if b.winner >= 0:
			wins[b.winner] += 1
		for i in 2:
			hits[i] += b.hits[i]
			damage[i] += 100. - b.health[1-i]
	print("Balance kicks=", kicks, " wins ", wins, " hits ", hits, " damage ", damage)
	# Flag a runaway matchup, without requiring an exact split on a small sample.
	verify(wins.min() >= 5, "both fighters win at least five rounds (kicks=%s)" % kicks)
	verify(damage.min() >= .75 * damage.max(), "competitive damage (kicks=%s)" % kicks)

func run():
	var b = load("res://Match.tscn").instantiate()
	b.random_seed = 1
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled = false
	await process_frame
	var initial_kicks = b.kit.boxer_kicks
	balance(b, true)
	balance(b, false)
	b.kit.boxer_kicks = true
	for s in 6:
		var long_round = play(b, "Классика", "Классика", 7800 + s * 43, 180)
		verify(long_round.end, "regulation kickboxing round finished")
		print("Full kickboxing ", s, " hits ", b.hits, " hp ", b.health, " stamina ", b.stamina, " winner ", b.winner)
	b.kit.boxer_kicks = initial_kicks
	var pairs = [
		["Классика", "Классика"],
		["Атакующий", "Атакующий"],
		["Контрпанчер", "Контрпанчер"],
		["Аутфайтер", "Аутфайтер"],
		["Атакующий", "Контрпанчер"],
		["Аутфайтер", "Атакующий"],
	]
	var summary = {}
	for pair in pairs:
		var key = pair[0] + "/" + pair[1]
		var acc = {"n": 0.0, "hits": 0.0, "ko": 0.0, "single": 0.0, "combo": 0.0, "evade": 0.0, "block": 0.0, "low": 0.0, "jab": 0.0, "probe": 0.0, "ends": 0.0}
		for s in SEEDS:
			var row = play(b, pair[0], pair[1], 4100 + s * 17)
			acc["ends"] += 1.0 if row["end"] else 0.0
			acc["ko"] += 1.0 if row["ko"] else 0.0
			for field in ["n", "hits", "single", "combo", "evade", "block", "low", "jab", "probe"]:
				acc[field] += float(row[field])
		for field in acc.keys():
			acc[field] /= float(SEEDS)
		summary[key] = acc
		print("Style %s  exchanges %.1f  pools S %.2f C %.2f E %.2f B %.2f L %.2f  jab %.2f probe %.2f  hits %.2f  ko %.2f" % [key, acc["n"], acc["single"], acc["combo"], acc["evade"], acc["block"], acc["low"], acc["jab"], acc["probe"], acc["hits"], acc["ko"]])
		verify(acc["ends"] > .9, key + " finished")
	var classic = summary["Классика/Классика"]
	var attack = summary["Атакующий/Атакующий"]
	var counter = summary["Контрпанчер/Контрпанчер"]
	var out = summary["Аутфайтер/Аутфайтер"]
	verify(attack["combo"] + attack["single"] > classic["combo"] + classic["single"] + 0.08, "attacker uses more offense")
	verify(counter["evade"] + counter["block"] > classic["evade"] + classic["block"] + 0.08, "counter uses more defense")
	verify(out["jab"] + out["probe"] > classic["jab"] + classic["probe"] + 0.1, "outfighter lives on the jab")
	verify(out["combo"] + 0.08 < attack["combo"], "outfighter avoids long combos")
	print("STYLES — ", errors, " errors")
	b.queue_free()
	quit(1 if errors else 0)
