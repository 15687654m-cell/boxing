extends RefCounted
## Seconds on the bout clock paired with frames from the 60 Hz takes.
## A missed round kick also recovers through the bent knee. Frames after
## the extension in the MMA take continue into an unwanted full spin.
const KEYS = {
	# Short setup, the original contact frame and a direct return to guard.
	"jab": [Vector2(0,9),Vector2(.065,16),Vector2(.183,26),
		Vector2(.29,37),Vector2(.408,49)],
	"cross": [Vector2(0,18),Vector2(.10,27),Vector2(.243,39),
		Vector2(.37,51),Vector2(.493,62)],
	"teep": [Vector2(0,37), Vector2(.13,48), Vector2(.25,60),
		Vector2(.37,72), Vector2(.405,74), Vector2(.53,82), Vector2(.74,97)],
	"roundhouse": [Vector2(0,17),Vector2(.13,25),Vector2(.275,36),
		Vector2(.405,44),Vector2(.44,45),Vector2(.475,44),
		Vector2(.63,35),Vector2(.765,27),Vector2(.92,17)],
	"hind": [Vector2(0,10),Vector2(.19,29),Vector2(.33,40),
		Vector2(.42,48),Vector2(.54,55),Vector2(.585,62),
		Vector2(.75,76),Vector2(1.02,101),Vector2(1.13,110)],
	"paw": [Vector2(0,27),Vector2(.12,35),Vector2(.21,41),
		Vector2(.26,50),Vector2(.39,58)],
	"rake": [Vector2(0,77),Vector2(.14,85),Vector2(.23,92),
		Vector2(.30,95),Vector2(.37,101),Vector2(.54,116)]
}
const CONTACT = {"jab":.183,"cross":.243,"teep":.37,"roundhouse":.405,"hind":.54,"paw":.21,"rake":.30}

static func set_timing(a):
	if KEYS.has(a.kind):
		a.peak = CONTACT[a.kind]
		a.end = KEYS[a.kind][-1].x
		a.load_time = a.peak - (.145 if a.leg else .106)

static func source_frame(a) -> float:
	var t = a.recoil_at if a.result == "interrupted" else a.t
	if not KEYS.has(a.kind):
		return a.first_frame+60.*t
	var curve = KEYS[a.kind]
	for i in range(1,curve.size()):
		var low = curve[i-1]
		var high = curve[i]
		if t <= high.x:
			return lerpf(low.y,high.y,inverse_lerp(low.x,high.x,t))
	return curve[-1].y

static func reflect(v: Vector3) -> Vector3:
	return Vector3(v.x,v.y,-v.z)

static func mirror_paws(row: PackedVector3Array):
	for n in [0,1,3]:
		row[n] = reflect(row[n])
	for n in [2,4]:
		row[n] = -reflect(row[n])
	for n in [5,6,9,10,11,12]:
		var other = n + (2 if n < 9 else 4)
		var tmp = row[n]
		row[n] = reflect(row[other])
		row[other] = reflect(tmp)
	for n in range(17,row.size()):
		row[n] = reflect(row[n])

static func kick_pose(library, row: PackedVector3Array, a):
	# A high centre block and boxing idle are the upper-body reference
	# throughout the kick. Retain the hip, knee and foot tracks separately.
	var guard = library.sample("Block",8.5+1.6*a.weight())
	var stance = library.sample("Idle",a.t*60.)
	var circular = a.kind == "roundhouse"
	var prep = smoothstep(.015,a.peak,a.t)*(1.-smoothstep(a.peak,a.end,a.t))
	for j in range(5,9):
		row[j] = stance[j].lerp(guard[j],.78+.22*prep)
	row[1] = stance[1].lerp(row[1],.32 if circular else .60).normalized()
	row[2] = stance[2].lerp(row[2],.54 if circular else .55).normalized()
	row[3] = guard[3].lerp(row[3],.22).normalized()
	row[4] = stance[4].lerp(row[4],.65 if circular else .86).normalized()
	row[0].y *= .33
	if circular:
		# Pitch the extended leg into the rib line. Rotate the two links
		# together to keep the knee angle from the recorded roundhouse.
		var turn = Basis(Vector3.BACK,-.34*smoothstep(.15,.80,row[12].x))
		for j in range(9,13):
			row[j] = turn*row[j]

static func animal_pose(library, row: PackedVector3Array, a):
	if a.kind in ["paw","rake"]:
		if a.side != int(a.kind == "paw"):
			mirror_paws(row)
		# The target gloves are wider than the paws in the source rig.
		# Guide each arc into its own lane, without aiming at the opponent.
		var j = 5+2*a.side
		var forward = 1. if a.side == 0 else -1.
		var arc = Basis(Vector3.UP,-forward*.23)
		if a.kind == "rake":
			var support = library.sample("RooBox",23.)
			var w = smoothstep(.09,.22,a.t)*(1.-smoothstep(.31,.44,a.t))
			for n in [j,j+1]:
				row[n] = support[n].lerp(row[n],.49+.39*w).normalized()
			arc = Basis(Vector3.BACK,-.24*w)*Basis(Vector3.UP,-forward*.14)
		for n in [j,j+1]:
			row[n] = arc*row[n]
	elif a.kind == "hind":
		var brace = library.sample("RooLean_Back",18.+48.*a.t)
		var w = smoothstep(.07,.37,a.t)*(1.-smoothstep(.70,1.08,a.t))
		for j in [1,2,3]:
			row[j] = row[j].lerp(brace[j],w*.76)
