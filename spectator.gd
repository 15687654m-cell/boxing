extends Camera3D
const MESH_HAIR := "Hair"
const MESH_TONGUE := "Tongue"
const MESH_LASHES := "Lashes"
const PATH_ROPES := "Ring/Ropes"
var names = ["Автокамера", "Вблизи", "Сверху", "Свободная", "За Рокки", "Шихо", "Рокки","Глазами Шихо","Глазами Рокки"]
var last_view=-1
var sight=Vector3.ZERO
var mode = 0
var gaze=Vector2.ZERO
var zoom = 1.0
var kick = 0.0
var orbit = 0.0
var elevation = .15
var radius = 3.4
var free_yaw = 0.0
var free_pitch = .15
var velocity=Vector3.ZERO
var target = Vector3(0,1,0)

func choose(index):
	if index == 3 and mode != 3:
		free_yaw = rotation.y
		free_pitch = rotation.x
		velocity=Vector3.ZERO
	mode = clampi(index,0,8)
	gaze=Vector2.ZERO
	reset_physics_interpolation()

func drag(delta):
	if mode>=7:
		gaze=(gaze+Vector2(-delta.x,-delta.y)*.0028).clamp(Vector2(-.8,-.52),Vector2(.8,.52))
		return
	choose(3)
	var screen = get_viewport().get_visible_rect().size
	free_yaw -= delta.x*4.9/screen.x
	free_pitch = clampf(free_pitch-delta.y*3.14/screen.y,-1.54,1.54)

func key(k):
	return float(Input.is_physical_key_pressed(k))

func fly(dt,axes,fast,_bout):
	basis=Basis.from_euler(Vector3(free_pitch,free_yaw,0.))
	var dir=basis*Vector3(axes.x,0.,axes.z)+Vector3.UP*axes.y
	velocity=velocity.lerp(dir.limit_length(1.)*(6.2 if fast else 2.22),1.-exp(-16.*dt))
	var desired=(position+velocity*dt).clamp(Vector3(-7.,.104,-7.),Vector3(7.,7.5,7.))
	position=move_camera_safely(position,desired)
	near=.028
	fov=clampf(61./zoom,36.,91.)

func eyes(bout,dt,who,enter):
	var me=bout.dynamics[who]
	var foe=bout.dynamics[1-who]
	var head=me.rig.global_transform*me.rig.get_bone_global_pose(me.skull)
	var other=foe.rig.global_transform*foe.rig.get_bone_global_pose(foe.skull)
	var pelvis=foe.rig.global_transform*foe.rig.get_bone_global_pose(foe.hip)
	var aim=other.origin.lerp(pelvis.origin,.236)
	if who==0:aim+=other.basis.z*.079
	var p=head* (Vector3(0,.064,.125) if who==1 else Vector3(0,.048,-.018))
	p.y=maxf(.125,p.y)
	var blend=1.-exp(-36.*dt)
	if enter or position.distance_to(p)>.38:position=p
	else:position=p+(position.lerp(p,blend)-p).limit_length(.027)
	if enter or sight.distance_to(aim)>.72:sight=aim
	else:sight=sight.lerp(aim,1.-exp(-15.*dt))
	var dir=(sight-position).normalized()
	if dir.length_squared()<.001:dir=bout.pair.basis.x*me.facing
	if absf(dir.y)>.972:dir=(dir+bout.pair.basis.x*me.facing*.25).normalized()
	var upright=Vector3.UP.lerp(head.basis.y.normalized(),.146)
	var frame=Basis.looking_at(dir,upright)
	var wobble=kick*.72
	basis=frame*Basis.from_euler(Vector3(gaze.y+wobble*cos(bout.age*69.),gaze.x+wobble*sin(bout.age*58.),0))
	near=.031
	fov=clampf((94. if who==0 else 86.)/pow(zoom,.54),70.,104.)
	if not bout.paused:kick*=exp(-22.*dt)

func update_view(bout,dt):
	var changed=last_view!=mode
	if changed:
		set_cull_mask_value(2,mode!=7)
		set_cull_mask_value(3,mode!=8)
		for mesh_key in [MESH_HAIR, MESH_TONGUE]:
			bout.secondary.get_node(mesh_key).layers=2
		bout.pair.get_child(1).get_node(MESH_LASHES).layers=4
		last_view=mode
	if mode>=7:
		eyes(bout,0.0 if bout.paused else dt,mode-7,changed)
		walls(bout)
		return
	if mode==3:
		fly(dt,Vector3(key(KEY_D)-key(KEY_A),key(KEY_E)-key(KEY_Q),key(KEY_S)-key(KEY_W)),Input.is_key_pressed(KEY_SHIFT),bout)
		walls(bout)
		return
	near=.045
	var view = get_viewport().get_visible_rect().size
	var t = bout.age
	var gap = bout.distance_between
	var center = bout.pair.position
	if bout.phase=="live" and not bout.demo:
		var a=bout.dynamics[0]
		var r=bout.dynamics[1]
		var hips=(a.rig.global_transform*a.rig.get_bone_pose_position(a.hip)+r.rig.global_transform*r.rig.get_bone_pose_position(r.hip))*.5
		center=center.lerp(hips,.57)
	var yaw = bout.pair.rotation.y
	var x_axis = bout.pair.basis.x
	var spin = yaw + .282*sin(t*.418+.3)+.195*sin(t*.217)
	var pitch = .204+.052*sin(.343*t)
	var distance = 3.11+.322*gap
	var high = .934
	match mode:
		0:
			if bout.phase == "ready":
				spin = .555+.084*sin(t*.43)
				center -= x_axis*.138
				distance = 3.33+.049*cos(.56*t)
				pitch = .124+.019*cos(t*.48)
				high = .994
		1:
			spin = yaw-.39+.331*sin(t*.39)
			pitch = .143
			distance = 2.99+.23*gap
		2:
			spin = yaw-.34
			pitch = 1.093
			distance = maxf(5.55,gap*1.07)
			center *= .86
			high = .64
		4:
			spin = yaw+1.169
			center -= x_axis*gap*.393
			high = 1.122
			pitch = .118
			distance = 1.93+.493*gap
		5,6:
			var rocky = mode==6
			center += x_axis*(1.0 if rocky else -1.0)*maxf(.15,gap*.5-.37)
			spin = yaw+(-.81 if rocky else .664)+.115*sin(.51*t)
			pitch = .122
			high = 1.135
			distance = 2.26+.08*gap
	if mode in [0,1] and bout.phase=="live" and not bout.demo:
		var near_edge=smoothstep(1.28,2.5,maxf(absf(center.x),absf(center.z)))
		distance+=.28*near_edge+maxf(0.,gap-2.25)*.46
		pitch+=.125*near_edge
		if bout.series.striking:
			distance-=.47*bout.series.grip
			high+=.105*bout.series.grip
	if mode in [0,1] and bout.phase=="clinch":
		var tie=bout.motion_layer.lock
		distance-=tie*1.16
		high+=tie*.17
		pitch+=tie*.043
	if mode in [0,1,4,5,6] and bout.phase=="break":
		var retreat=bout.motion_layer.outside
		var seat=bout.motion_layer.poses.chair.position
		var far_corner=x_axis*1.94
		var rest_focus=(seat+far_corner)*.5
		if mode in [4,5]:rest_focus=seat+x_axis*.23
		if mode==6:rest_focus=far_corner
		center=center.lerp(rest_focus,retreat)
		distance=lerpf(distance,5.25 if mode in [0,1] else 2.70,retreat)
		if mode in [0,1]:
			spin=lerp_angle(spin,yaw+.046*sin(t*1.6),retreat)
			pitch=lerpf(pitch,.264,retreat)
	if (bout.phase=="down" or bout.knockout) and mode not in [2,3]:
		pitch = .455
		high = .712
		center += x_axis*(.17 if bout.loser else -.17)
		distance = 3.33+.315*gap
	if bout.phase=="end" and bout.winner==0 and mode in [0,1,5]:
		center=bout.dynamics[0].rig.global_transform*bout.dynamics[0].rig.get_bone_pose_position(0)
		distance=3.36
		pitch=.038
		spin=yaw+.94+.14*sin(t*.76)
		high=1.125
	var camera_blend = 1.0-exp(-(21.0 if mode==3 else 4.9)*dt)
	orbit = lerp_angle(orbit,spin,1.0-exp(-(28.0 if mode==3 else 3.82)*dt))
	radius = lerpf(radius,distance,camera_blend)
	elevation = lerpf(elevation,pitch,camera_blend)
	center.y = high
	target = target.lerp(center,1.0-exp(-9*dt))
	var offset = Vector3(sin(orbit)*cos(elevation),sin(elevation),cos(orbit)*cos(elevation))
	var desired = target + offset*maxf(1.773,radius/maxf(1.0,zoom))
	position = avoid_fighter_intersection(bout, target + Vector3.UP*.08, desired)
	fov = rad_to_deg(2.0*atan(1.0/(2.21*minf(1,view.x/view.y/1.227)*minf(1.0,zoom))))
	look_at(target+Vector3(sin(t*98)*kick,cos(t*121)*kick,0), Vector3.UP)
	if not bout.paused: kick *= exp(-21*dt)
	walls(bout)


func move_camera_safely(from: Vector3, desired: Vector3) -> Vector3:
	var state=get_world_3d().direct_space_state
	var direction=desired-from
	if direction.length_squared()<0.000001:
		return desired
	# Sweep the lens volume against the active-ragdoll bodies.
	var sphere=SphereShape3D.new()
	sphere.radius=.135
	var shape_query=PhysicsShapeQueryParameters3D.new()
	shape_query.shape=sphere
	shape_query.transform=Transform3D(Basis.IDENTITY,from)
	shape_query.motion=direction
	shape_query.collision_mask=40
	shape_query.collide_with_areas=false
	shape_query.collide_with_bodies=true
	var fractions=state.cast_motion(shape_query)
	if fractions.size()>=2 and fractions[0]<1.0:
		return from+direction*maxf(0.0,fractions[0]-.018/maxf(direction.length(),.018))
	return desired


func avoid_fighter_intersection(_bout, focus: Vector3, desired: Vector3) -> Vector3:
	# Only cinematic views use this sweep. First-person and free-camera modes
	# intentionally place the camera at/inside the fighter or under user control.
	var origin=focus
	var destination=desired
	for attempt in 3:
		var query=PhysicsRayQueryParameters3D.create(origin,destination)
		query.collide_with_areas=false
		query.collide_with_bodies=true
		query.collision_mask=40 # Active ragdoll bodies: Boxer layer 8 and Rocky layer 32.
		var hit=get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			break
		# A glove crossing the midpoint is part of the action. Pulling
		# a ringside lens to that hit would put it between the boxers.
		if mode in [0,1] and focus.distance_to(hit.position)<1.70:
			return desired
		var normal:Vector3=hit.get("normal",Vector3(0.,0.,1.))
		destination=hit.position+normal.normalized()*.24
		origin=hit.position+normal.normalized()*.06
	return destination

func walls(bout):
	# Keep the ropes between the viewer and the fight out of the frame.
	for side in 4:
		var wall = bout.get_node(PATH_ROPES+str(side))
		var hide_wall = position.dot(Vector3.BACK.rotated(Vector3.UP,side*PI/2)) < -3.0
		if bout.ropes and bout.ropes.cables[side].live and mode<7:hide_wall=false
		wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if hide_wall else GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
