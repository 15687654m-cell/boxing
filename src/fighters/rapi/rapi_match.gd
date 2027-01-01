extends "res://src/fighters/rapi/new_boxer.gd"
## Match integration for the supplied RAP3 loader. Keep both source files intact.
const ChestMesh = preload("res://src/fighters/rapi/rapi_chest_mesh.gd")
var pressure := preload("res://src/fighters/rapi/rapi_pressure.gd").new()
var body: MeshInstance3D
var outfit: MeshInstance3D
var skin_mat: ShaderMaterial
var face_mat: ShaderMaterial
var _bust := []
var _hair_ready := false
var _last_head := Transform3D.IDENTITY
var _age := -1.0
var fabric: StandardMaterial3D
var _links := {}
var _trunk := []
var _elbows := []

func _ready():
	super._ready()
	if face == null:
		return
	# These positions already use the actor's contact space. Don't inherit
	# the scale used to compress the original Shiho meshes.
	body_rig.transform = Transform3D.IDENTITY
	hair.transform = Transform3D.IDENTITY
	for key in ["DEF-Hips", "DEF-Spine", "DEF-Chest", "DEF-Neck", "DEF-Head"]:
		_trunk.append(body_rig.find_bone(key))
	for side in ["Left","Right"]:
		var prefix = "DEF-" + side
		_elbows.append([body_rig.find_bone(prefix+" arm.002"),body_rig.find_bone(prefix+" elbow")])
	for label in ["RapiBustR", "RapiBustL"]:
		_bust.append(body_rig.find_bone(label))
	actor.tissue_advanced.connect(_sample_pressure)
	actor.tissue_reset.connect(pressure.reset)
	pose_body()
	_register_skin()
	swing(0.0)

# Only the two skin surfaces participate in the combat shader. The swimsuit
# keeps the material supplied with the mesh and ignores the glove palette.
func game_skin(color, cloth):
	if cloth:
		fabric = StandardMaterial3D.new()
		fabric.albedo_color = color
		fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
		fabric.roughness = 0.75
		return fabric
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/surface.gdshader")
	mat.set_shader_parameter("atlas", game.secondary.get_node("Body").material_override.get_shader_parameter("atlas"))
	mat.set_shader_parameter("solid_color", true)
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("skin_surface", true)
	return mat

func _register_skin():
	for entry in skin_paint:
		if entry[1] == fabric:
			continue
		if entry[0] == face:
			face_mat = entry[1]
			face_mat.set_shader_parameter("rapi_face", true)
		else:
			skin_mat = entry[1]
			skin_mat.set_shader_parameter("rapi_body", true)
		game.kit.surface[0].append(entry)
	painted = true
	dress()

func dress():
	if not painted:
		return
	var world: Transform3D = actor.get_global_transform_interpolated() * moved("DEF-Head")
	face_mat.set_shader_parameter("head_to_rest", world.affine_inverse())
	var marks: Vector3 = game.kit.shown_cuts if game.kit.visible_cuts else Vector3.ZERO
	face_mat.set_shader_parameter("marks", marks)

# Average neighbouring shading directions once, in bind space. A shared
# position joins UV splits without welding the mesh or changing skin weights.
# Leave hard creases and the separate facial expression meshes alone.
func _skin_normals(arrays: Array):
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sums := {}
	for tri in range(0,indices.size(),3):
		var a := indices[tri]
		var b := indices[tri+1]
		var c := indices[tri+2]
		var around := normals[a]+normals[b]+normals[c]
		if around.length_squared() < 7.6:
			continue
		for j in [a,b,c]:
			var p: Vector3 = points[j]
			sums[p] = sums.get(p,Vector3.ZERO)+around-normals[j]
	for j in points.size():
		var average: Vector3 = sums.get(points[j],Vector3.ZERO)
		var n := average.normalized()
		if n.dot(normals[j]) > .87:
			normals[j] = normals[j].lerp(n,.38).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals

# Paint the original skin vertices in bind space. Red/green store the two
# pigment weights; the blue channel masks front-facing perspiration trails.
func _skin_coordinates(arrays: Array):
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	var coords := PackedVector2Array()
	colors.resize(points.size())
	coords.resize(points.size())
	for i in points.size():
		var p := points[i]
		var radial := Vector3(absf(p.x) - 0.069, (p.y - 1.256)*1.08, p.z - 0.154).length()
		var tint := 1.0 - smoothstep(0.009, 0.016, radial)
		var center := 1.0 - smoothstep(0.002, 0.006, radial)
		colors[i] = Color(tint, center, smoothstep(0.005, 0.045, p.z), 1.0)
		coords[i] = Vector2(p.x, p.y)
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV2] = coords

# RAP3 binds the open fingers to a single wrist. Fold the fingertips
# into the padded shell once in bind space. Preserve the forearm, the
# seam at the wrist and the original vertex count, indices and weights.
func _close_hands(arrays: Array, skeleton: Skeleton3D):
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var links: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	for label in ["Left", "Right"]:
		var joint := skeleton.find_bone("DEF-" + label + " wrist")
		if joint < 0:continue
		var root_point := skeleton.get_bone_rest(joint).origin
		var finger_axis := Vector3.RIGHT if label == "Left" else Vector3.LEFT
		for i in points.size():
			var delta := points[i] - root_point
			var reach := delta.dot(finger_axis)
			if reach <= 0.:continue
			var influence := 0.
			for j in range(4*i,4*i+4):
				if links[j] == joint:influence += weights[j]
			if influence <= 0.:continue
			var bend := smoothstep(.016,.075,reach)
			var knuckle := minf(reach,.043) - .019*bend
			var radial := delta.slide(finger_axis).limit_length(.017)
			radial = radial.lerp(Vector3.DOWN*.009,bend*.58)
			var closed := root_point + finger_axis*knuckle + radial
			points[i] = points[i].lerp(closed,smoothstep(0.,.019,reach)*minf(1.,influence*2.))
	arrays[Mesh.ARRAY_VERTEX] = points

# The BIN stores the swimsuit as one surface of the same mesh as the hair
# and body. Split the surfaces once and share the original skin and binds.
func attach(parent, mesh, skin, title):
	if title != "RapiBody":
		return super.attach(parent, mesh, skin, title)
	var figure := ChestMesh.make_mesh()
	var kit := ChestMesh.make_mesh()
	for i in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(i)
		var dest := kit if mat == fabric else figure
		var arrays: Array = mesh.surface_get_arrays(i)
		if mat is ShaderMaterial:
			_close_hands(arrays,parent)
			_skin_normals(arrays)
			_skin_coordinates(arrays)
		ChestMesh.add_surface(dest, arrays, parent, mat is ShaderMaterial or mat == fabric)
		dest.surface_set_material(dest.get_surface_count() - 1, mat)
	body = super.attach(parent, figure, skin, title)
	if kit.get_surface_count() > 0:
		outfit = super.attach(parent, kit, skin, "RapiOutfit")
	return body

func toggle_outfit():
	if outfit:
		outfit.visible = not outfit.visible
		skin_mat.set_shader_parameter("show_pigment", not outfit.visible)

# The RAP3 skeleton uses flat, independent binds. Rebuild a two-link
# chain for each arm/leg and keep its intermediate twist points rigid.
func limb_turn(side, from, to, parent):
	var key: String = "DEF-" + side + " "
	if from in ["arm", "leg"]:
		var tip: String = "wrist" if from == "arm" else "ankle"
		var first: int = rig.find_bone(key + from)
		var middle: int = rig.find_bone(key + to)
		var last: int = rig.find_bone(key + tip)
		var start: Vector3 = rig.get_bone_global_pose(first).origin
		var guide: Vector3 = rig.get_bone_global_pose(middle).origin
		var goal: Vector3 = rig.get_bone_global_pose(last).origin
		var a: Vector3 = rig.get_bone_global_rest(first).origin
		var b: Vector3 = rig.get_bone_global_rest(middle).origin
		var c: Vector3 = rig.get_bone_global_rest(last).origin
		var upper := a.distance_to(b)
		var lower := b.distance_to(c)
		var ray := goal - start
		var axis := ray.normalized() if ray.length_squared() > 0.0000001 else Vector3.DOWN
		var length_now := clampf(ray.length(), absf(upper - lower) + 0.00001, upper + lower - 0.00001)
		# Follow the cuff or planted foot. At full reach the shoulder/hip
		# can shift slightly without lengthening any segment.
		start = goal - axis * length_now
		var along := (length_now*length_now + upper*upper - lower*lower)/(2.0*length_now)
		var pole := (guide - start).slide(axis)
		if pole.length_squared() < 0.0000001:
			pole = axis.cross(Vector3.RIGHT if absf(axis.x) < 0.95 else Vector3.UP)
		var pivot := start + axis*along + pole.normalized()*sqrt(maxf(0.0, upper*upper - along*along))
		_links[key + from] = [a, b, start, pivot]
		_links[key + to] = [b, c, pivot, goal]
	var pair: Array = _links[key + from]
	var before: Vector3 = parent * (pair[1] - pair[0])
	var after: Vector3 = pair[3] - pair[2]
	var turn: Basis = Basis(Quaternion(before.normalized(), after.normalized())) * parent
	return [turn.orthonormalized(), Vector3.ONE, pair[2], pair[0]]

func pose_body():
	super.pose_body()
	# At high guard a full forearm rotation on the crease collapses
	# the elbow. Distribute flexion over the existing independent binds.
	# The next two forearm binds and glove retain their original targets.
	for link in _elbows:
		var arm: Quaternion = body_rig.get_bone_pose_rotation(link[0])
		var forearm: Quaternion = body_rig.get_bone_pose_rotation(link[1])
		var flex := smoothstep(.25,1.96,arm.angle_to(forearm))
		body_rig.set_bone_pose_rotation(link[1],forearm.slerp(arm,.36*flex))
	# The neck and spine also use fixed offsets. Preserve the rotations
	# and the local motion of both secondary chest binds from the loader.
	for k in range(1, _trunk.size()):
		var p: int = _trunk[k - 1]
		var j: int = _trunk[k]
		var delta: Transform3D = body_rig.get_bone_pose(p) * bound[p][2]
		var point: Vector3 = delta * body_rig.get_bone_rest(j).origin
		body_rig.set_bone_pose_position(j, point)
	_support_chest()

func moved(title):
	var j: int = body_rig.find_bone(title)
	return body_rig.get_bone_pose(j) * bound[j][2]

func swing_turn(basis):
	return basis.orthonormalized()

# Reproduce the two fixed-length links in pose_body without writing to the
# render rig during a physics tick. Using the source chest origin directly
# would move the pressure probes off the visible torso during a deep lean.
func _pressure_frame() -> Transform3D:
	var hips: Transform3D = moved_raw("DEF-Hips")
	var spine: Transform3D = moved_raw("DEF-Spine")
	var chest: Transform3D = moved_raw("DEF-Chest")
	var a: Vector3 = body_rig.get_bone_rest(_trunk[1]).origin
	var b: Vector3 = body_rig.get_bone_rest(_trunk[2]).origin
	chest.origin = hips*a + spine.basis*(b-a) - chest.basis*b
	return chest

# Rigify has just been updated for this physics tick. Sample in Formation
# space before the visual pose is interpolated for the display.
func _sample_pressure(dt: float) -> void:
	var frame: Transform3D = actor.global_transform * _pressure_frame()
	var capsules: Array = []
	for arm in game.contacts.arms:
		capsules.append_array([arm.upper, arm.lower, arm.strap, arm.glove])
	for zone in game.contacts.core[1]:
		if zone.kind == game.contacts.BODY:
			capsules.append(zone)
	pressure.advance(dt, frame.orthonormalized(), game.pair.global_transform, capsules)

# The existing tissue solver records deep and surface displacement in the
# rib frame. Pivot the two weighted binds independently about their support
# points so the base is quieter than the tip without scaling the torso.
func _support_chest():
	var chest: Transform3D = moved("DEF-Chest")
	var frame: Basis = chest.basis.orthonormalized()
	var support := 0.82 if outfit != null and outfit.visible else 1.0
	var gain := clampf(actor.chest_response, 0.0, 2.0) * support/1.5
	for k in 2:
		var root := Vector3(-0.069 if k == 0 else 0.069, 1.30, 0.037)
		var deep: Vector3 = game.secondary.middle[k]
		var tip: Vector3 = game.secondary.soft[k]
		# Preserve vertical travel during a pivot. A spherical cap used to
		# consume the bounce budget when the torso was turning sideways.
		var travel := (deep*.32 + tip*.68)*support + pressure.shift(k, gain)
		var load_state := pressure.shape(k, tip*support, gain)
		for part in [body, outfit]:
			if part != null:
				part.set_blend_shape_value(k, .5*load_state.x)
				part.set_blend_shape_value(k+2, .5*load_state.y)
		var limits := Vector3(.033,.043,.031)
		var strain := (travel/limits).length()
		if strain > .72:
			travel *= (.72 + .28*tanh((strain-.72)/.28))/strain
		var lean := Vector3(-travel.y*3.35,travel.x*3.1,0.)
		var rotation := frame * Basis.from_euler(lean)
		var bind: int = _bust[k]
		var rest: Transform3D = body_rig.get_bone_rest(bind)
		var location: Vector3 = chest*root + frame*Vector3(travel.x*0.63, travel.y*0.71, travel.z)
		var pose := Transform3D(rotation*rest.basis, location + rotation*(rest.origin-root))
		body_rig.set_bone_pose(bind, pose)

# The head and the hair mesh now use the same actor space. Velocities
# are in metres/second and survive transitions between slow and normal play.
func swing(step):
	# A rematch may rewind the clock while the spectator is paused.
	# Defer that reset until simulation time advances again.
	if _hair_ready and step <= 0.0:
		return
	var world: Transform3D = actor.get_global_transform_interpolated()
	var head_local: Transform3D = moved("DEF-Head")
	var head := world * head_local
	var restart: bool = not _hair_ready or game.age < _age or step > 0.15
	_age = game.age
	if restart:
		_last_head = head
	zones.clear()
	for zone in BODY:
		zones.append([world*(moved(zone[0])*zone[1]), world*(moved(zone[2])*zone[3]), zone[4]])
	for k in 2:
		var arm: String = "Left" if k else "Right"
		var j: int = body_rig.find_bone("DEF-" + arm + " elbow")
		var elbow: Vector3 = world * body_rig.get_bone_pose_position(j)
		var glove: Transform3D = game.dynamics[0].hands[k].get_global_transform_interpolated()
		var fit = game.dynamics[0].arms
		var axis := glove.basis.y.normalized()
		zones.append([elbow, glove.origin+axis*fit.fore_end, 0.041])
		zones.append([glove.origin+axis*fit.band_rear, glove.origin+axis*fit.band_front, fit.band_radius])
		zones.append([glove.origin+axis*fit.rear, glove.origin+axis*fit.front, fit.pad_radius])
		var pivot: Vector3 = pressure.CENTERS[k]
		var center: Vector3 = world * (body_rig.get_bone_pose(_bust[k]) * bound[_bust[k]][2] * pivot)
		zones.append([center, center, pressure.RADIUS])
	var count := maxi(1, ceili(step * 120.0))
	var h: float = step / count
	for chain in chains:
		var rest: PackedVector3Array = chain.rest
		if restart or chain.p[0].distance_to(head * rest[0]) > 0.48:
			chain.p.clear()
			chain.velocity = []
			for point in rest:
				chain.p.append(head * point)
				chain.velocity.append(Vector3.ZERO)
			continue
		for substep in count:
			var anchor := _last_head.interpolate_with(head, float(substep+1)/count)
			chain.p[0] = anchor * rest[0]
			for i in range(1, rest.size()):
				var parent_point: Vector3 = chain.p[i-1]
				var segment := rest[i] - rest[i-1]
				var direction := anchor.basis * segment
				var previous: Vector3 = chain.p[i]
				var velocity: Vector3 = chain.velocity[i]
				var fraction := float(i)/(rest.size()-1)
				var stiffness := lerpf(410.0, 78.0, fraction)
				var force := (parent_point + direction - previous)*stiffness + Vector3.DOWN*9.81
				velocity = (velocity + force*h) * exp(-lerpf(9.0, 4.2, fraction)*h)
				var point := previous + velocity*h
				# Limit free swing near the scalp. Contacts can still deflect
				# a strand past this cone when the head rests against the mat.
				var target := direction.normalized()
				var free := (point-parent_point).normalized()
				var angle := target.angle_to(free)
				var limit := lerpf(0.35, 1.03, fraction)
				if angle > limit:
					var pole := free.slide(target).normalized()
					if pole.is_zero_approx():
						pole = anchor.basis.x.slide(target).normalized()
					point = parent_point + (target*cos(limit) + pole*sin(limit))*segment.length()
				var radius: float = chain.radius[i]
				for iteration in 3:
					var delta := point - parent_point
					if delta.is_zero_approx():
						delta = direction
					point = parent_point + delta.normalized()*segment.length()
					point = outside(point, radius)
					point.y = maxf(point.y, radius)
				# Project onto the fixed link sphere after contact, including
				# the floor plane during a knockdown.
				var axis := (point-parent_point).normalized()
				if axis.is_zero_approx():
					axis = direction.normalized()
				var rise := clampf((radius-parent_point.y)/segment.length(), -1.0, 1.0)
				if axis.y < rise:
					var tangent := axis.slide(Vector3.UP).normalized()
					if tangent.is_zero_approx():
						tangent = Vector3.BACK
					axis = tangent*sqrt(maxf(0.0, 1.0-rise*rise)) + Vector3.UP*rise
				point = parent_point + axis*segment.length()
				chain.velocity[i] = ((point-previous)/h).limit_length(4.5)
				chain.p[i] = point
	_last_head = head
	_hair_ready = true
	pose_hair(world, head_local)
