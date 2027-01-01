extends Node3D
## One chance per round. Time comes from the same clock as the match.
const Actor = preload("res://src/arena/npcs/bar_actor.gd")
const Seat = preload("res://src/arena/corner_chair.gd")
const HOME = Vector3(6.36, -1.0, -6.42)
const PASS = Vector3(6.96, -1.0, -6.23)
const AISLE = Vector3(6.26, -1.0, -4.67)
const GUEST = Vector3(6.65, -1.0, 1.24)
const TABLE = Vector3(6.99, -0.496, 1.68)
const COUNTER = Vector3(6.18, 0.104, -6.94)
const HANDLE = Vector3(.056,-.150,-.003)
const STEM = Vector3(.028,.057,-.005)
const CALL_CHANCE = 20
const SIP_INTERVAL = 29.0
var sleeper
var server
var guest
var bottle := Node3D.new()
var cocktail := Node3D.new()
var rng := RandomNumberGenerator.new()
var clock := 0.0
var since_call := -1.0
var waiting := false
var delay := 0.0
var delivered := false

func _ready():
	var game = get_parent().get_parent()
	if game.random_seed != 0:
		rng.seed = game.random_seed ^ 0x53a1
	else:
		rng.randomize()
	guest = get_node_or_null("../NPCSlots/LoungeSpectator/Character/Routine")
	sleeper = Actor.new(preload("res://assets/npcs/femme.tres"),true)
	sleeper.name = "FemmeSoule"
	sleeper.position = Vector3(4.79, -1.0, -6.42)
	sleeper.rotation.y = PI
	add_child(sleeper)
	server = Actor.new(preload("res://assets/npcs/feys.tres"))
	server.name = "Feys"
	add_child(server)
	for seat_position in [sleeper.position, HOME]:
		var stool = Seat.new()
		stool.name = "GuestSeat" if seat_position != HOME else "WaitressSeat"
		stool.position = seat_position
		stool.scale.y = 1.55
		stool.visible = true
		add_child(stool)
	bottle.name = "Bottle"
	sleeper.add_child(bottle)
	# Pivot at the bottle lip so the opening follows the head through each sip.
	part(bottle, -0.194, 0.166, 0.039, 0.039, "195449")
	part(bottle, -0.093, 0.036, 0.039, 0.015, "246758")
	part(bottle, -0.038, 0.076, 0.015, 0.015, "206358")
	part(bottle, -0.192, 0.077, 0.040, 0.040, "ffde94")
	part(bottle, -0.22, 0.019, 0.041, 0.041, "992e38")
	part(bottle, -0.013, 0.016, 0.018, 0.018, "e8b65b")
	cocktail.name = "Cocktail"
	add_child(cocktail)
	part(cocktail, 0.005, 0.01, 0.048, 0.043, "b6dde7")
	part(cocktail, 0.056, 0.102, 0.008, 0.007, "d7fbff")
	part(cocktail, 0.14, 0.089, 0.014, 0.078, "ee4467")
	part(cocktail, 0.185, 0.009, 0.078, 0.08, "ffcab6")
	var lime = part(cocktail, 0.188, 0.008, 0.033, 0.033, "daec63")
	lime.position.x = -0.061
	lime.rotation.x = PI * 0.5
	var straw = part(cocktail, 0.202, 0.146, 0.004, 0.004, "fff4dc")
	straw.position.x = 0.035
	straw.rotation.z = -0.38
	reset()

func part(parent, height, length, bottom, top, color):
	var node := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.radial_segments = 18
	shape.rings = 1
	shape.height = length
	shape.bottom_radius = bottom
	shape.top_radius = top
	node.mesh = shape
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = 0.26
	mat.metallic = 0.1
	node.material_override = mat
	node.position.y = height
	parent.add_child(node)
	return node

func reset():
	clock = 0.0
	begin_round(100)
	sleep_pose()
	serve_pose()

func begin_round(roll: int):
	waiting = roll >= 0 and roll < CALL_CHANCE and guest != null
	delay = 4.0
	since_call = -1.0
	delivered = false
	cocktail.position = COUNTER

func tick(delta: float, phase: String):
	clock += delta
	if waiting and phase == "live":
		delay -= delta
		if delay <= 0.0:
			waiting = false
			guest.call_waitress()
			since_call = 0.0
	if since_call >= 0.0:
		since_call += delta
		if since_call >= 19.0:
			since_call = -1.0
	sleep_pose()
	serve_pose()

func sleep_pose():
	var t := fposmod(clock + 18.0, SIP_INTERVAL)
	var awake := smoothstep(0.0, 1.7, t) - smoothstep(5.1, 7.6, t)
	var sip := smoothstep(1.7, 3.2, t) - smoothstep(4.0, 5.1, t)
	var sway := sin(clock * 2.4) * 0.045
	var take := smoothstep(.40,1.52,t) - smoothstep(5.25,6.54,t)
	var turn := smoothstep(.04,1.06,t)-smoothstep(5.38,6.63,t)
	# Look, lean into reach, close the hand, then lift. Keep leaning
	# until the bottle is down so the wrist never falls short on return.
	var lean := lerpf(.88,.52,awake)-.56*sip+.012*sin(clock*1.6)
	sleeper.pose(1.0, lean, lerpf(1.39,.24,awake)-.74*sip,
		-.18+sway+.42*turn*(1.-sip),0.,0.)
	var mouth: Vector3 = sleeper.head_frame * Vector3(0,.064,.089)
	var arc := sin(PI*sip)
	bottle.position = Vector3(.234,1.38,.493).lerp(mouth,sip) + Vector3(.026,.06,-.061)*arc
	var tilt := smoothstep(.15,.98,sip)
	bottle.rotation = Vector3(-1.88*tilt,0.,.42*tilt)
	var handle := bottle.transform * HANDLE
	var palm := Vector3(.115,1.145,.417).lerp(handle,take)
	palm += Vector3(.027,.038,-.023)*sin(PI*take)
	var forward := Vector3(-.69,.06,.98).lerp(Vector3(-.83,.56,.47),tilt)
	var curl := smoothstep(.96,1.52,t)-smoothstep(5.25,5.86,t)
	sleeper.reach(1,palm,forward,curl,bottle.basis)
	sleeper.reach(-1, Vector3(-0.083, 1.147, 0.513).lerp(Vector3(-0.18, 0.88, 0.29), awake), Vector3(0.67, -0.41*awake, 0.77))

func route(t: float) -> Vector3:
	if t < 0.9:
		return HOME.lerp(PASS, smoothstep(0.0, 0.9, t))
	if t < 2.35:
		return PASS.lerp(AISLE, (t-0.9)/1.45)
	return AISLE.lerp(GUEST, clampf((t-2.35)/4.8, 0.0, 1.0))

func serve_pose():
	var t := since_call
	var outbound := t < 10.3
	var travel := clampf(t-1.6 if outbound else 17.45-t, 0.0, 7.15)
	var walk := smoothstep(0.0, 0.3, travel) - smoothstep(6.87, 7.15, travel)
	var standing := smoothstep(0.37, 1.55, t) - smoothstep(17.48, 18.92, t)
	var reach := smoothstep(8.7, 9.5, t) - smoothstep(9.9, 10.56, t)
	var lift := smoothstep(0.36, 1.46, t)
	var drop := smoothstep(8.68, 9.47, t)
	var rhythm := t*6.4
	var angle := PI
	angle -= 1.87*smoothstep(1.22, 2.17, t)
	angle -= 1.7*smoothstep(2.16, 2.81, t)
	angle += 0.5*smoothstep(3.43, 4.14, t)
	angle += 0.35*smoothstep(8.24, 8.86, t)
	angle += 2.8*smoothstep(9.97, 10.91, t)
	angle -= 0.53*smoothstep(14.55, 15.36, t)
	angle += 2.0*smoothstep(16.18, 16.91, t)
	angle -= 1.55*smoothstep(17.03, 17.87, t)
	server.position = route(travel)
	server.rotation.y = angle
	var idle := 1.0-standing
	var pick := smoothstep(-.02,.35,t) - smoothstep(.46,1.32,t)
	var look := smoothstep(8.27,8.94,t) - smoothstep(9.78,10.38,t)
	server.pose(idle, .11*idle+1.23*reach+.28*pick, -.04+.41*look+.22*pick, .24*idle*sin(clock*.63)+.18*look,
		0.34*sin(rhythm)*walk, 0.020*walk*absf(sin(rhythm)),.222*reach)
	var hold := Vector3(.16,1.206,.327) + Vector3(.013*sin(rhythm),.008*sin(2.*rhythm),.009*cos(rhythm))*walk
	if drop >= 1.0:
		delivered = true
	if delivered:
		cocktail.position = TABLE
	else:
		cocktail.position = COUNTER.lerp(server.transform * hold, lift).lerp(TABLE, drop)
	var other := Vector3(-0.21, 0.84, 0.092 - sin(rhythm)*walk*0.18).lerp(Vector3(-0.17, 0.822, 0.29), idle)
	server.reach(-1, other, Vector3(0, -standing, idle))
	var tray = server.transform.affine_inverse() * cocktail.position + STEM
	var grasp := smoothstep(-0.02, 0.34, t) - smoothstep(9.65, 10.48, t)
	var hand := Vector3(0.215, 0.84, 0.1 + sin(rhythm)*walk*0.18).lerp(Vector3(0.16, 0.835, 0.31), idle)
	var arc := Vector3(.022,.048,-.023)*sin(PI*grasp)
	var curl := smoothstep(.08,.34,t)-smoothstep(9.65,10.03,t)
	server.reach(1,hand.lerp(tray,grasp)+arc,Vector3(-.21,-standing*(1.-grasp),.35+grasp),curl)
