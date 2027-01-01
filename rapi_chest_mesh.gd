extends RefCounted
## Bind-space sculpt shared by the skin and swimsuit. All distances in metres.
## Build once at load time. Only the four blend weights change during a fight.
const CHANNELS := ["PressR", "PressL", "GatherR", "GatherL"]
const MOBILE_WEIGHT := .90

static func make_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for label in CHANNELS:
		mesh.add_blend_shape(label)
	return mesh

# Follow the curved rib surface. Leave the sternum, back, abdomen and the
# upper strap attachments still. The lower free edge can move with the tip.
static func freedom(p: Vector3) -> float:
	var lateral := smoothstep(.012, .130, absf(p.x))
	var depth := smoothstep(.082 - .046*lateral, .150 - .030*lateral, p.z)
	return depth * smoothstep(1.145, 1.200, p.y) * (1.0 - smoothstep(1.290, 1.360, p.y)) * (1.0 - smoothstep(.138, .165, absf(p.x)))

# Blend between both support axes across the whole bridge. A narrower
# transition can invert the swimsuit seam when both sides move inward.
static func left_share(x: float) -> float:
	return smoothstep(-.069, .069, x)

static func sculpt(p: Vector3, channel: int = -1) -> Vector3:
	var mobility := freedom(p)
	var rest := p + mobility * Vector3(p.x*.08, (p.y-1.275)*.08-.010, .021)
	if channel < 0:
		return rest
	var left := left_share(p.x)
	var share := left if channel % 2 == 1 else 1.0-left
	# Front pressure flattens the leading surface first, displacing volume
	# outwards. Side contact gathers it towards the centre and lifts it.
	if channel < 2:
		var depth := maxf(0.0, p.z-.068)
		return rest + share*mobility*Vector3(p.x*.16, (p.y-1.253)*.18, -4.25*depth*depth)
	return rest + share*mobility*Vector3(-p.x*.22, .010+(p.y-1.253)*.08, .012)

# Transform the original shading frame, preserving UV splits and hard edges.
static func sculpt_normal(p: Vector3, n: Vector3, channel: int, point: Vector3) -> Vector3:
	var axis := Vector3.RIGHT if absf(n.x) < .9 else Vector3.UP
	var u := n.cross(axis).normalized() * .0002
	var v := n.cross(u)
	var a := sculpt(p+u, channel) - point
	var b := sculpt(p+v, channel) - point
	return a.cross(b).normalized()

static func add_surface(mesh: ArrayMesh, arrays: Array, rig: Skeleton3D, deform: bool) -> void:
	var source: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var original: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var points := source.duplicate()
	var normals := original.duplicate()
	var active := PackedInt32Array()
	if deform:
		var chest := rig.find_bone("DEF-Chest")
		var right := rig.find_bone("RapiBustR")
		var left := rig.find_bone("RapiBustL")
		var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for i in source.size():
			var p := source[i]
			if p.z < .024 or absf(p.x) > .165 or p.y < 1.145 or p.y > 1.360:
				continue
			# Split rib influence between the chest and two secondary binds.
			# Keep the remaining weight on the strongest supporting bone.
			var fixed := 0.0
			var strongest := 0.0
			var anchor := chest
			var start := 4*i
			for j in range(start, start+4):
				if binds[j] != chest and binds[j] != left and binds[j] != right:
					if weights[j] > strongest:
						strongest = weights[j]
						anchor = binds[j]
					fixed += weights[j]
			var mobility := freedom(p)
			var mobile := mobility * MOBILE_WEIGHT * (1.0-fixed)
			binds[start] = chest
			binds[start+1] = right
			binds[start+2] = left
			binds[start+3] = anchor
			weights[start] = 1.0-fixed-mobile
			weights[start+2] = mobile * left_share(p.x)
			weights[start+1] = mobile-weights[start+2]
			weights[start+3] = fixed
			if mobility > 0.0:
				active.append(i)
				points[i] = sculpt(p)
				normals[i] = sculpt_normal(p, original[i], -1, points[i])
		arrays[Mesh.ARRAY_BONES] = binds
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	# RAP3 has no tangent maps. Let ArrayMesh rebuild the same default
	# tangents for the rest mesh and every normalized target.
	arrays[Mesh.ARRAY_TANGENT] = null
	var targets: Array[Array] = []
	for channel in CHANNELS.size():
		var positions := points.duplicate()
		var directions := normals.duplicate()
		for i in active:
			var p := source[i]
			var point := sculpt(p, channel)
			var direction := sculpt_normal(p, original[i], channel, point)
			# Half of the normalized blend budget belongs to each side. At
			# weight .5, the midpoint and bisector give the desired surface.
			positions[i] = 2.0*point - points[i]
			directions[i] = 2.0*normals[i].dot(direction)*direction - normals[i]
		var target := []
		target.resize(Mesh.ARRAY_MAX)
		target[Mesh.ARRAY_VERTEX] = positions
		target[Mesh.ARRAY_NORMAL] = directions
		targets.append(target)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, targets)
