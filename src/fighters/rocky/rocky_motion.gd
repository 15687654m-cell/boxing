extends RefCounted
## Balance in the ring frame. Rocky faces -X. Both live pose drivers use
## the same spring, grip and weight transfer, before IK and swept contacts.
const GRAVITY := 9.81
const RATE := 13.0
var lean := Vector3.ZERO # pitch, vertical suspension, lateral roll
var rate := Vector3.ZERO
var last_speed := Vector3.ZERO
var landing_speed := 0.
var counterweight := Vector3.ZERO
var shift := Vector3.ZERO
var pitch := 0.
var yaw := 0.
var guard := 0.

func reset():
	lean = Vector3.ZERO
	rate = Vector3.ZERO
	last_speed = Vector3.ZERO
	landing_speed = 0.
	counterweight = Vector3.ZERO
	shift = Vector3.ZERO
	pitch = 0.
	yaw = 0.
	guard = 0.

static func pulse(t: float, start: float, high: float, release: float, finish: float) -> float:
	return smoothstep(start,high,t)*(1.-smoothstep(release,finish,t))

# A bound transfers its vertical velocity to the hocks exactly once.
# Integrate a critically damped spring analytically, including slow playback.
func balance(speed: Vector3, dt: float, flight: float, gather: float):
	if dt <= 0.:
		return
	if flight > 0.:
		landing_speed = .5*GRAVITY*flight
	elif landing_speed > 0.:
		rate.y -= landing_speed
		landing_speed = 0.
	var accel = ((speed-last_speed)/dt).limit_length(6.)
	last_speed = speed
	var drive = (speed*.115+accel*.012).limit_length(.185)
	var aim = Vector3(-drive.x,-.054*gather,drive.z)
	var offset = lean-aim
	var initial = rate+RATE*offset
	var decay = exp(-RATE*dt)
	lean = aim+(offset+initial*dt)*decay
	rate = (rate-RATE*dt*initial)*decay
	# Swing the free tip opposite the upper body, trailing a change of lane.
	var tip = Vector3(0.,maxf(0.,lean.x*.69)+.09*landing_speed,-lean.z*1.17)
	counterweight = counterweight.lerp(tip,1.-exp(-8.*dt))

func update(b, dt: float, flight: float, gather: float):
	var speed = b.pair.basis.inverse()*b.walk.delta[1]
	balance(speed,dt,flight,gather)
	var a = b.combat.actions[1]
	var t = b.combat.pose_driver.grip_time
	var close = 1.-smoothstep(1.02,1.58,b.distance_between)
	guard = move_toward(guard,close,dt*3.4)
	# Rise onto the haunches to size up a nearby opponent. The head leads
	# the high catch, then the chest rocks back against the extended arms.
	var tall = guard*(1.-smoothstep(.18,.85,speed.length()))
	var catch_up = pulse(t,.02,.36,.48,.73)
	var pull = pulse(t,.42,.80,.98,1.27)
	var press = pulse(t,1.22,1.58,1.71,2.11)
	var kick_load = a.weight() if a and a.leg else 0.
	var rock = (pull-press)*(1.-kick_load)
	pitch = lean.x-.064*tall-.13*rock+.095*catch_up
	yaw = .117*pulse(t,.16,.51,.73,1.22)-.09*press
	shift = Vector3(.041*rock,lean.y+.037*tall+.044*catch_up-.032*press,.12*lean.z)
	if a and a.kind == "shove":
		shift.y += .052*a.winding()
		pitch += .09*a.extension()
	elif a and a.kind == "withdraw":
		shift.y += .047*a.weight()
		pitch -= .109*a.weight()

# Raise the paws in succession and let the elbows fold on the return.
# Keep the attack's original destination and contact clock at full reach.
func paw(shoulder: Vector3, goal: Vector3, k: int, a) -> Vector3:
	var side = -1. if k == 0 else 1.
	var ready = shoulder+Vector3(-.368,-.145+.063*side,.052*side)
	# Keep the resting wrists low. Reserve the high post for an active
	# catch or parry so the gloves do not form a permanent high guard.
	var reach = .39*guard
	if a:
		var w = a.weight()
		var rest = goal.lerp(ready,reach*(1.-w))
		if a.leg:
			# Reach out before tucking both knees, draw in as the feet fire.
			var brace = shoulder+Vector3(-.505,.045,.086*side)
			return rest.lerp(brace,w*(1.-a.extension()))
		if a.kind == "withdraw":
			return rest.lerp(ready+Vector3(-.12,.19,0.),w)
		if a.kind == "feint" and k == a.side:
			return rest.lerp(ready+Vector3(-.157,.19,0.),w)
		if a.both or k == a.side:
			reach *= 1.-w
			var rise = a.winding()*(.65 if a.both and k == 0 else 1.)
			var height = .225 if a.kind in ["rake","shove"] else .122
			goal += Vector3(.027,height,side*.063)*rise
		else:
			reach = maxf(reach,.82*w)
	return goal.lerp(ready,reach)

# The leading paw posts high, the second closes outside the other shoulder.
# Regrip lower on the arm before both paws push away together.
static func grip_offset(k: int, t: float) -> Vector3:
	var side = -1. if k == 0 else 1.
	var sweep = pulse(t,.06,.37,.53,.89) if k == 1 else pulse(t,.2,.56,.78,1.11)
	var pull = pulse(t,.73,1.02,1.15,1.50)
	var press = pulse(t,1.22,1.58,1.71,2.11)
	return Vector3(.083+.076*pull,-.048+.173*sweep-.09*pull+.071*press,side*(.064+.057*sweep))
