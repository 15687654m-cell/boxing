@tool
extends RefCounted
## One damped spring per attachment. Measurements are taken at a point on
## the moving bone in world space, including torso turns and camera-independent travel.
var prev = Vector3.ZERO
var speed = Vector3.ZERO
var value = Vector3.ZERO
var rate = Vector3.ZERO
var start = true
var frequency: float
var damping: float
var limit: float
var inertia: float
var point: Vector3

func _init(offset, hz, damping_ratio, travel_limit, mass_factor):
	point = offset
	frequency = TAU*hz
	damping = 2.*frequency*damping_ratio
	limit = travel_limit
	inertia = mass_factor

func reset():
	start = true
	value = Vector3.ZERO
	speed = Vector3.ZERO
	rate = Vector3.ZERO

func update(dt, transform, gravity_amount):
	var basis = transform.basis.orthonormalized()
	var center = transform.origin + basis*point
	if start or center.distance_to(prev)>.82:
		reset()
		start = false
		prev = center
		return value
	var raw = (center-prev)/maxf(dt,.00001)
	prev = center
	var filtered = speed.lerp(raw,1.0-exp(-24.*dt))
	var accel = ((filtered-speed)/dt).limit_length(48.)
	speed = filtered
	var local_accel = basis.transposed()*accel
	var gravity = (basis.transposed()*Vector3.DOWN - Vector3.DOWN)*gravity_amount
	var spring_force = (-local_accel*inertia+gravity).limit_length(frequency*frequency*limit*1.35)
	var remain = dt
	while remain>.000001:
		var step = minf(remain,1./180.)
		remain -= step
		rate += (spring_force - value*(frequency*frequency) - rate*damping)*step
		value += rate*step
		if value.length_squared()>limit*limit:
			value = value.limit_length(limit)
			var n = value.normalized()
			rate -= n*maxf(.0,rate.dot(n))
	return value
