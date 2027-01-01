extends RefCounted
## An individual action runs on the match clock. Times are seconds, not
## animation indices. Targets are frozen in ring space before acceleration.
#                     load   drive  return  effort force  line
const TECHNIQUES = {
	"jab":         [.059, .113, .165, 2.4, 3.1, "jab"],
	"cross":       [.104, .135, .215, 4.0, 5.3, "cross"],
	"hook":        [.122, .138, .218, 4.4, 5.5, "hook"],
	"uppercut":    [.138, .148, .214, 4.8, 5.9, "up"],
	"ribs":        [.114, .142, .222, 4.0, 4.7, "body"],
	"teep":        [.209, .159, .340, 6.7, 6.1, "body"],
	"roundhouse":  [.241, .191, .383, 8.6, 7.6, "body"],
	"rake":        [.133, .150, .230, 3.6, 4.0, "hook"],
	"paw":         [.085, .135, .206, 2.8, 3.5, "jab"],
	"shove":       [.162, .154, .246, 4.8, 4.4, "body"],
	"hind":        [.313, .173, .387, 9.5, 7.4, "body"],
	"slip":        [.127, .075, .198, 1.8, 0.0, ""],
	"duck":        [.145, .087, .233, 2.2, 0.0, ""],
	"shell":       [.098, .175, .189, 0.8, 0.0, ""],
	"withdraw":    [.138, .119, .181, 1.1, 0.0, ""],
	"feint":       [.091, .037, .145, 1.1, 0.0, ""],
}
var source := ""
var first_frame := 0
var kind: String
var side: int
var t := 0.0
var speed: float
var load_time: float
var peak: float
var end: float
var line: String
var force: float
# Health loss is independent of the impulse used for recoil and footwork.
var damage_multiplier := 1.
var effort: float
var leg: bool
var both: bool
var aim := Vector3.ZERO
var fired := false
var result := ""
var recoil_at := INF
var stop_at := 1.0
var stopped_weight := 0.

func _init(move: String, k: int, stamina: float):
	kind = move
	side = k
	var data: Array = TECHNIQUES[kind]
	load_time = data[0]
	peak = load_time + data[1]
	end = peak + data[2]
	effort = data[3]
	force = data[4] * lerpf(.66, 1.0, clampf(stamina / 58.0, 0., 1.))
	line = data[5]
	speed = lerpf(.77, 1.04, smoothstep(0., 85., stamina))
	leg = kind in ["teep", "roundhouse", "hind"]
	both = kind in ["hind", "shove"]

func winding() -> float:
	if result == "interrupted":
		return weight()
	return smoothstep(0., load_time, t) * (1. - smoothstep(load_time, peak, t))

func extension() -> float:
	var launch := smoothstep(load_time, peak, t)
	if t >= recoil_at:
		return stop_at * (1. - smoothstep(recoil_at, minf(end, recoil_at + (end - peak) * .81), t))
	return launch * (1. - smoothstep(peak, peak + (end - peak) * .84, t))

func weight() -> float:
	if result == "interrupted":
		return stopped_weight * (1.-smoothstep(recoil_at, end, t))
	return smoothstep(0., load_time, t) * (1. - smoothstep(peak, end, t))

func striking() -> bool:
	return force > 0. and fired and result.is_empty() and t >= load_time + (peak - load_time) * .28

func connects(outcome: String):
	if outcome == "interrupted":
		stopped_weight = weight()
		end = t+.19
		force = 0.
	stop_at = extension()
	recoil_at = t
	result = outcome

func event(i: int) -> Array:
	return [peak, "hit", i, force, line, 1 if side else -1]
