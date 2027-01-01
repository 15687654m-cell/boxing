extends Node3D
# Nighttime indoor lighting and soft contact shadows for both fighters.
const modes=["Лёгкая","Высокая","Ультра"]
var edge := DirectionalLight3D.new()
var disks: Array[MeshInstance3D] = []
var quality := -1
var near_mat: ShaderMaterial
var ring_spot: SpotLight3D
var bar_spot: SpotLight3D
var interior_lights: Array[OmniLight3D] = []
var fighter_lights: Array[SpotLight3D] = []

func setup(_b) -> void:
	edge.name = "Edge"
	edge.rotation = Vector3(-.41, -2.61, 0.)
	edge.light_specular = .36
	add_child(edge)

	ring_spot = SpotLight3D.new()
	ring_spot.name = "RingKey"
	ring_spot.position = Vector3(0., 7.0, 0.)
	ring_spot.rotation.x = -PI * .5
	ring_spot.light_color = Color("#ffe0b5")
	ring_spot.light_energy = 3.4
	ring_spot.spot_range = 19.0
	ring_spot.spot_angle = 72.0
	ring_spot.shadow_enabled = true
	ring_spot.shadow_bias = .049
	ring_spot.shadow_normal_bias = 1.45
	ring_spot.shadow_blur = 1.25
	add_child(ring_spot)

	bar_spot = SpotLight3D.new()
	bar_spot.name = "BarKey"
	bar_spot.position = Vector3(7.4, 5.1, -7.2)
	bar_spot.rotation.x = -PI * .5
	bar_spot.light_color = Color("#ffc18a")
	bar_spot.light_energy = 2.0
	bar_spot.spot_range = 11.0
	bar_spot.spot_angle = 60.0
	bar_spot.shadow_enabled = false
	add_child(bar_spot)

	# Moving fighter keys keep faces and shoulders readable as the boxers circle.
	# One soft shadowed key plus one fill per fighter; the ring key remains the main shadow source.
	for i in 2:
		var key := SpotLight3D.new()
		key.name = "FighterKey_%d" % i
		key.light_color = Color("#ffd9b2") if i == 0 else Color("#9bbcff")
		key.light_energy = 1.05 if i == 0 else .78
		key.spot_range = 8.5
		key.spot_angle = 52.0
		key.shadow_enabled = i == 0
		key.shadow_bias = .05
		key.shadow_normal_bias = 1.32
		key.shadow_blur = 1.16
		add_child(key)
		fighter_lights.append(key)

	var fill_specs := [
		{"name": "Fill_West", "position": Vector3(-5.4, 5.2, 0.0), "energy": 1.45},
		{"name": "Fill_East", "position": Vector3(5.4, 5.2, 0.0), "energy": 1.45},
		{"name": "Fill_North", "position": Vector3(0.0, 5.2, 5.2), "energy": 1.20},
		{"name": "Fill_South", "position": Vector3(0.0, 5.2, -5.2), "energy": 1.20},
		{"name": "Fill_Bar", "position": Vector3(8.0, 3.7, -7.3), "energy": 1.35},
		{"name": "Fill_Lounge", "position": Vector3(8.0, 3.6, 1.0), "energy": 1.05}
	]
	for spec in fill_specs:
		var light := OmniLight3D.new()
		light.name = spec["name"]
		light.position = spec["position"]
		light.light_color = Color("#ffd1a1")
		light.light_energy = float(spec["energy"])
		light.set_meta("base_energy", float(spec["energy"]))
		light.omni_range = 10.5
		light.shadow_enabled = false
		add_child(light)
		interior_lights.append(light)

	var plane := PlaneMesh.new()
	plane.size = Vector2(1., 1.)
	near_mat = ShaderMaterial.new()
	near_mat.shader = preload("res://shaders/contact.gdshader")
	for index in 6:
		var obj := MeshInstance3D.new()
		obj.mesh = plane
		obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		obj.material_override = near_mat.duplicate()
		add_child(obj)
		disks.append(obj)

func adjust(b) -> void:
	var q: int = b.kit.quality
	if q != quality:
		quality = q
		get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
		# Cheaper presets: lower 3D resolution and fewer lamps.
		get_viewport().scaling_3d_scale = [0.77, 0.9, 1.0][q]
		for i in interior_lights.size():
			interior_lights[i].visible = q == 2 or i in [0, 1, 4]
		fighter_lights[1].visible = q > 0
		# Contact shadows are useful even on the lowest graphics preset.
		for obj in disks:
			obj.visible = true
		for row in b.kit.surface:
			for part in row:
				part[1].set_shader_parameter("full_lighting", q > 0)

	var env: Environment = b.get_node("World").environment
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#050a16")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#405477")
	env.ambient_light_energy = .17 * b.light_scale
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05

	var sun := b.get_node("Sun") as DirectionalLight3D
	sun.shadow_enabled = q == 2
	ring_spot.shadow_enabled = q > 0
	sun.shadow_blur = [.72, 1.22, 1.42][q]
	sun.directional_shadow_max_distance = 24.0
	sun.light_color = Color("#8ba4d7")
	sun.light_energy = .13 * b.light_scale
	sun.light_specular = .28

	var bounce := b.get_node("Bounce") as DirectionalLight3D
	bounce.light_color = Color("#344b74")
	bounce.light_energy = .055 * b.light_scale
	bounce.light_specular = .08
	edge.light_color = Color("#a5c0ef")
	edge.light_energy = .15 * b.light_scale
	ring_spot.light_energy = 3.4 * b.light_scale
	bar_spot.light_energy = 2.0 * b.light_scale
	for light in interior_lights:
		light.light_energy = float(light.get_meta("base_energy", 1.0)) * b.light_scale
	for i in fighter_lights.size():
		fighter_lights[i].light_energy = (1.05 if i == 0 else .78) * b.light_scale
		fighter_lights[i].shadow_enabled = i == 0 and q == 2

func place(index: int, p: Vector3, size: Vector2, alpha: float, turn: float) -> void:
	var obj := disks[index]
	obj.transform = Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(size.x, 1., size.y)), Vector3(p.x, .006 + .00023 * index, p.z))
	var quality_scale := .66 if quality == 0 else .86 if quality == 1 else 1.0
	obj.material_override.set_shader_parameter("strength", alpha * quality_scale)

func shadows(b) -> void:
	# Use Skeleton3D's accumulated pose for every point. get_bone_pose_position()
	# is parent-local and can place the shadow away from the visible limb.
	for d in b.dynamics:
		var rig: Skeleton3D = d.rig
		var space: Transform3D = rig.global_transform
		var hip := space * rig.get_bone_global_pose(d.hip).origin
		var skull := space * rig.get_bone_global_pose(d.skull).origin
		var yaw: float = b.pair.rotation.y
		var low := 1.0 - smoothstep(.2, .82, hip.y)
		var center := hip.lerp(skull, .31 * low)
		place(d.id * 3, center, Vector2(1.34 + .42 * low, .86), .128 + .174 * low, yaw)
		for foot in 2:
			var j: int = 71 + foot * 12 if d.id else 5 + 6 * foot
			var point := space * rig.get_bone_global_pose(j).origin
			var floor_height := .17 if d.id else .12
			var height := maxf(0.0, point.y - floor_height)
			var spread := Vector2(.59, .225) if d.id else Vector2(.42, .202)
			var offset: Vector3 = b.pair.basis.x * (-0.152 if d.id else 0.052)
			place(d.id * 3 + 1 + foot, point + offset, spread * (1.0 + height * .89), .46 * (1.0 - smoothstep(.0, .32, height)), yaw)
		# Aim a soft moving key at the upper torso; target position comes from the live skeleton.
		var focus := hip.lerp(skull, .62)
		var side := Vector3(2.35, 3.65, 2.85) if d.id == 0 else Vector3(-2.35, 3.65, 2.85)
		var key := fighter_lights[d.id]
		key.global_position = focus + side
		if key.global_position.distance_squared_to(focus) > .01:
			key.look_at(focus, Vector3.UP)
