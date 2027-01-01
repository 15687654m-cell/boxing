extends RefCounted
## Markers are on the 60 Hz source timeline. Ignore the padded idle frames.
## [clip, in, contact, out, striking side]. Negative side = no strike.
const PATH = "res://assets/fight_capture.res"
const MOVES = {
	"jab": ["JabLeft", 9, 26, 49, 1],
	"cross": ["CrossRight", 18, 39, 62, 0],
	"hook": ["HookLeft", 7, 28, 54, 1],
	"uppercut": ["UppercutRight", 17, 45, 70, 0],
	"ribs": ["Body", 24, 36, 57, 0],
	"teep": ["FrontKick", 37, 72, 97, 1],
	"roundhouse": ["Roundhouse", 17, 44, 45, 0],
	"shell": ["Block", 0, 10, 17, -1],
	"slip": ["Slip", 1, 20, 38, -1],
	"duck": ["Duck", 3, 25, 45, -1],
	"withdraw": ["Retreat", 0, 21, 48, -1],
	"feint": ["JabLeft", 1, 10, 18, -1],
	"paw": ["RooBox", 27, 41, 58, 1],
	"rake": ["RooBox_Combo", 77, 95, 116, 0],
	"hind": ["RooTail_Kick", 10, 55, 110, 0],
	"lean": ["RooLean_Back", 5, 28, 50, -1],
	"check": ["RooBox_Combo", 1, 13, 23, -1]
}
const EXTRA = {
	"Idle": 3, "Advance": 3, "SideStepLeft": 3, "HeadHit": 46, "BodyHit": 46,
	"RooIdle": 3, "RooHop": 37, "RooHit": 46, "18_05": 161, "19_05": 161
}
# The faster bound is optional so a previously built pack remains usable.
const OPTIONAL = {"RooHop_Fast": 29}
var clips := {}

static func stride(key: String) -> int:
	return 22 if key.begins_with("Roo") else 17

static func required() -> Dictionary:
	var keys = EXTRA.duplicate()
	for spec in MOVES.values():
		keys[spec[0]] = maxi(keys.get(spec[0], 0), spec[3]+1)
	return keys

func valid() -> bool:
	var keys = required()
	for key in OPTIONAL:
		if clips.has(key):
			keys[key] = OPTIONAL[key]
	for key in keys:
		var data = clips.get(key)
		if not data is PackedVector3Array or data.size() % stride(key) != 0:
			return false
		if data.size() < keys[key] * stride(key):
			return false
		for point in data:
			if not point.is_finite():
				return false
	return clips["18_05"].size() == clips["19_05"].size()

func open() -> bool:
	if not ResourceLoader.exists(PATH):
		return false
	var bank = load(PATH)
	if bank and bank.get_meta("fight_format", 0) == 1:
		clips = bank.get_meta("takes", {})
		if valid():
			return true
	push_error("Incomplete capture pack. Rebuild assets/fight_capture.res.")
	clips.clear()
	return false

func frames(key: String) -> int:
	return floori(float(clips[key].size())/stride(key))

func sample(key: String, frame: float) -> PackedVector3Array:
	var data: PackedVector3Array = clips[key]
	var count = stride(key)
	var t = clampf(frame, 0., frames(key)-1.)
	var j = floori(t)*count
	var row = data.slice(j,j+count)
	if t > floorf(t):
		for n in count:
			row[n] = row[n].lerp(data[j+count+n], t-floorf(t))
	return row
