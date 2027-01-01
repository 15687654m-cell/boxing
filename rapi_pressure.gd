extends RefCounted
## Visual response to sustained contact and changes in posture. Sample the
## existing combat capsules read-only, on the same clock as the tissue springs.
const CENTERS := [Vector3(-.074, 1.250, .099), Vector3(.074, 1.250, .099)]
const RADIUS := .077
var down := Vector3.DOWN
var load_by_side: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var velocity: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]

func reset() -> void:
	down = Vector3.DOWN
	load_by_side.fill(Vector2.ZERO)
	velocity.fill(Vector2.ZERO)

# X is pressure from the front, Y is pressure on the outer side. Use the
# strongest contact along each axis so a cuff and its glove count only once.
static func contact(axis: Vector3, overlap: float, side: float) -> Vector2:
	var amount := smoothstep(0.0, .036, overlap)
	return Vector2(maxf(axis.z, 0.0), maxf(side*axis.x, 0.0)) * amount

func advance(dt: float, frame: Transform3D, formation: Transform3D, zones: Array) -> void:
	if dt <= 0.0:
		return
	var local := frame.basis.transposed()
	var gravity := local * Vector3.DOWN
	down = down.lerp(gravity, 1.0-exp(-14.0*dt))
	var to_arena := formation.affine_inverse() * frame
	var to_chest := to_arena.basis.transposed()
	var count := maxi(1, ceili(dt*240.0))
	var h := dt/count
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var center: Vector3 = CENTERS[k]
		var at := to_arena * center
		var target := contact(gravity, RADIUS - (frame * center).y, side)
		for zone in zones:
			var delta: Vector3 = zone.closest(at) - at
			var overlap: float = RADIUS + zone.r - delta.length()
			if overlap > 0.0:
				var axis := to_chest * delta.normalized()
				target = target.max(contact(axis, overlap, side))
		# A fast compression followed by a softer, slightly underdamped release.
		for i in count:
			var gap := target - load_by_side[k]
			var rate := Vector2(42.0 if gap.x > 0.0 else 22.0, 42.0 if gap.y > 0.0 else 22.0)
			velocity[k] += rate * (rate*gap - 1.24*velocity[k]) * h
			load_by_side[k] += velocity[k]*h

func shape(k: int, tip: Vector3, gain: float) -> Vector2:
	# Local body blows still compress the struck side when the glove has
	# already pulled away. Lying on the back also spreads the mass sideways.
	var force := load_by_side[k] * gain
	force.x = maxf(force.x, .70*gain*pow(maxf(0.0, -down.z), 2.0))
	force.x = maxf(force.x, .75*smoothstep(.003, .035, -tip.z))
	force = force.clamp(Vector2.ZERO, Vector2.ONE)
	return force / maxf(1.0, force.x+force.y)

func shift(k: int, gain: float) -> Vector3:
	var side := -1.0 if k == 0 else 1.0
	var result := (down-Vector3.DOWN) * Vector3(.016, .012, .018)
	result.x += side * (.010*maxf(-down.z, 0.0) - .009*load_by_side[k].y)
	result.y += .005*load_by_side[k].y
	result.z -= .008*load_by_side[k].x
	return result * gain
