extends RefCounted
## Model-space fall poses layered onto the original pair of synchronised clips.
## X runs along the line of attack. Y is height, the floor is world Y = 0.
var actor: Node3D
var rig: Skeleton3D
var roo: bool
var bind = PackedVector3Array()
var floor_y = 0.0

func _init(node, index):
	actor = node
	rig = node.get_node("Skeleton3D")
	roo = index == 1
	for i in rig.get_bone_count():
		bind.append(rig.get_bone_rest(i).origin)

func pose(j, frame: Basis, pos: Vector3, w: float):
	var target = Transform3D(frame,pos)
	if w < .999999:
		target = rig.get_bone_pose(j).interpolate_with(target,w)
	rig.set_bone_pose(j,target)

func bone(j, origin: Vector3, end: Vector3, orientation: Basis, scale_factor: float, w):
	var src = (orientation*(bind[j+1]-bind[j])).normalized()
	var aim = (end-origin).normalized()
	var align = Basis(Quaternion(src,aim))
	pose(j,(align*orientation).scaled(Vector3.ONE*scale_factor),origin,w)

func turn(a): return Basis(Vector3.UP,a)
func lean(a): return Basis(Vector3.BACK,a)

func apply(t):
	floor_y = -actor.position.y
	if roo:
		animal(t)
	else:
		boxer(t)

func boxer(t):
	var w = smoothstep(.115,.47,t)*(1.-smoothstep(3.08,3.74,t))
	if w <= 0.: return
	var roll = smoothstep(.22,.80,t)*(1.-smoothstep(2.84,3.65,t))
	var settle = smoothstep(.52,.83,t)*(1.-smoothstep(2.62,3.36,t))
	var bend = smoothstep(.31,.82,t)*(1.-smoothstep(2.9,3.77,t))
	var t_hit = maxf(0,t-.76)
	var give = sin(t_hit*22.)*exp(-t_hit*9.5)
	var breath = sin(t*4.83)*settle
	# Buckle the knees first, catch the fall on the right, and rock the
	# shoulders forward before transferring the weight to the planted hand.
	var buckle=sin(PI*smoothstep(.09,.62,t))
	var brace=sin(PI*smoothstep(2.58,3.63,t))
	var hip = rig.get_bone_pose_position(0)
	hip.x+=.023*buckle+.083*brace
	hip.z-=.072*brace
	hip.z += .218*smoothstep(.24,.71,t)*(1.-smoothstep(2.85,3.72,t))
	hip.x += .048*bend
	hip.y += .0465*roll
	# Right hip first, then the ribs and the tucked chin. The lower leg stays
	# longer while the upper knee folds in front of the hip.
	var seat = turn(.11*roll)*lean(.14+1.24*smoothstep(.27,.64,t))*turn(1.48-1.10*roll)
	var drop = smoothstep(.305,.797,t)
	var pitch = -.09+1.613*drop-.024*give+.005*breath
	pitch -= 1.18*smoothstep(2.93,3.77,t)
	pitch-=.092*buckle+.145*brace
	var axis = turn(.09+.238*bend-.125*buckle+.101*brace)*lean(pitch)
	var body = axis*turn(1.57-1.185*roll)
	var base = hip+Vector3.UP*(-.014*settle)
	var head = base+body*Vector3(0,.603,.014)
	var tuck = .31*smoothstep(.22,.53,t)-.21*smoothstep(.59,.91,t)+.18*smoothstep(2.72,3.29,t)
	var look = body*turn(-.15*roll)*Basis(Vector3.RIGHT,tuck+.085*give)
	head += (look.y-body.y)*.105-Vector3.UP*(.081*settle)
	head.y=maxf(head.y,floor_y+.15)
	pose(0,seat,hip,w)
	pose(1,body,base,w)
	pose(2,look,head,w)
	for side in 2:
		var j = 3+6*side
		var right = side==0
		pose(j+3,body,base+body*bind[j+3],w)
		var a = hip+seat*bind[j]
		var ankle = rig.get_bone_pose_position(j+2)
		var end = hip+(Vector3(.736,0,-.087) if right else Vector3(.456,0,-.243))
		end.x-=brace*(.087 if right else .25)
		end.y = floor_y+(.081 if right else .10)
		var fold = smoothstep(.27 if right else .39,.86 if right else .93,t)*(1.-smoothstep(2.93,3.71,t))
		ankle = ankle.lerp(end,fold)
		ankle.y+= (.046 if right else .085)*sin(PI*fold)
		var dir = (ankle-a).normalized()
		var reach = clampf(ankle.distance_to(a),.22,.86)
		ankle = a+dir*reach
		var hint = Vector3(.64,.62,.40 if right else -.14).lerp(
			Vector3(.40,.092 if right else .19,.96),bend)
		var pole = hint.slide(dir).normalized()
		var along = (.442*.442-.421*.421+reach*reach)/(2.*reach)
		var knee = a+dir*along+pole*sqrt(maxf(.0,.442*.442-along*along))
		var across = pole.cross(dir).normalized()
		var femur = (a-knee).normalized()
		var calf = (knee-ankle).normalized()
		bone(j,a,knee,Basis(across,femur,across.cross(femur)),1.,w)
		bone(j+1,knee,ankle,Basis(across,calf,across.cross(calf)),1.,w)
		var foot = turn(.05)*lean(1.13 if right else .83)*turn(.22 if right else .26)
		var boot = rig.get_bone_pose(j+2).basis.orthonormalized().slerp(foot,fold)
		pose(j+2,boot,ankle,w)

func animal(t):
	var w = smoothstep(.10,.395,t)*(1.-smoothstep(4.28,4.76,t))
	if w <= 0.: return
	var h = rig.get_bone_pose_position(3)
	var fall = smoothstep(.275,.783,t)
	var low = fall*(1.-smoothstep(3.18,4.39,t))
	var push = smoothstep(3.02,3.78,t)
	var lift = smoothstep(3.74,4.47,t)
	var recoil = sin(maxf(0.,t-.783)*20.)*exp(-maxf(0.,t-.783)*8.)
	var breath = .006*sin(4.66*t+.63)*low
	h.x += .052*fall-.036*push-.067*lift
	h.z *= .32
	# Stand on the hocks until the forepaws take weight. Keep the centre of
	# gravity low until the rear feet have come underneath the animal.
	var rise_height = .242+.13*push+.47*lift
	h.y = lerpf(h.y, floor_y+rise_height,smoothstep(2.85,3.5,t))
	var pitch = .20-.14*smoothstep(.13,.33,t)+1.55*fall-.053*recoil+breath
	pitch -= .42*push+.89*lift
	# Catch on one paw before the other, fold the hind legs, then push
	# forward over the forepaws to clear the mat.
	var catch=sin(PI*smoothstep(.11,.84,t))
	var gather=sin(PI*smoothstep(2.72,4.25,t))
	h.x-=.056*catch+.074*gather
	h.z+=.046*catch-.038*gather
	pitch+=.123*catch-.116*gather
	var yaw = -.07-.15*low+.13*catch-.107*gather
	var yaw_frame = turn(yaw)
	var chest = yaw_frame*lean(pitch-.937)*turn(-PI*.5)
	var spine = chest*turn(.14*low)
	var size = .936
	var frame = spine.scaled(Vector3.ONE*size)
	for j in [3,4,5,6,7,8,9,10,11,26,27,53,68]:
		pose(j,frame,h+frame*(bind[j]-bind[3]),w)
	var skull = h+frame*(bind[28]-bind[3])
	var peek = smoothstep(2.32,2.95,t)+.34*sin(PI*smoothstep(1.34,2.05,t))
	var nod = .08-.27*smoothstep(.12,.28,t)+.73*smoothstep(.31,.79,t)-.38*peek-.06*lift
	nod -= .135*recoil
	var face = turn(yaw-.17*low)*lean(nod)*turn(-PI*.5)*Basis(Vector3.BACK,-.25*low)
	skull.y += .045*peek+.031*recoil-.038*low
	skull.y = maxf(skull.y,floor_y+.152)
	for j in range(28,53):
		var head_pos = skull+face*(bind[j]-bind[28])*.943
		var head_frame = face
		if j in [29,30,31,32]:
			var root = 29 if j<=30 else 31
			var ear = skull+face*(bind[root]-bind[28])*.943
			var flick = .18*sin(16.*t)*smoothstep(1.88,2.18,t)*(1.-smoothstep(2.18,2.82,t))
			var trail = .40*smoothstep(.17,.57,t)-.21*fall+.31*recoil+flick-.18*lift
			head_frame = lean(-trail-.18)*face*Basis(Vector3.BACK,.29 if j<=30 else -.32)
			head_pos = ear+head_frame*(bind[j]-bind[root])*.943
		pose(j,head_frame.scaled(Vector3.ONE*.943),head_pos,w)
	for side in 2:
		var arm = 12+side*42
		pose(arm,frame,h+frame*(bind[arm]-bind[3]),w)
		hind_leg(side,h,t,w)
	tail(h,t,w)

func hind_leg(side,h,t,w):
	var j = 69+side*12
	var s = -1. if side==0 else 1.
	var fold = smoothstep(.22,.71,t)*(1.-smoothstep(3.46,4.44,t))
	var a = h + Vector3(.02,0,s*(.147+.027*fold))
	var tilt = .412+.32*fold
	var sole = .295*cos(tilt)-.19*sin(tilt)
	var foot = Vector3(1.04-.216*side,floor_y+sole,s*.173)
	foot.x += (.544+.164*side)*smoothstep(.21,.661,t)
	foot.x -= (.393+.032*side)*smoothstep(3.31+.16*side,4.26+.12*side,t)
	foot.z += s*.156*fold
	foot.y += .023*sin(PI*smoothstep(3.31+.16*side,4.26+.12*side,t))
	foot.y += .044*sin(PI*smoothstep(.26,.64,t))
	# Fold long kangaroo shins alongside the thigh, with the hocks behind
	# the knees and the toes still pointing forwards.
	var forward = Vector3(-1.,-.53+.46*fold,s*(.29+.18*fold)).normalized()
	var knee = a+forward*.302
	var ray = foot-a
	var reach = clampf(ray.length(),.302,.894)
	var along = (.302*.302-.596*.596+reach*reach)/(2.*reach)
	var adjusted = a+ray.normalized()*along+forward.slide(ray.normalized()).normalized()*sqrt(maxf(.0,.302*.302-along*along))
	knee = knee.lerp(adjusted,.72*(1.-fold))
	knee.y = maxf(knee.y,floor_y+.14)
	var frame = turn(-PI*.5+.32*s)
	bone(j,a,knee,frame,.95,w)
	bone(j+1,knee,foot,frame,.925,w)
	var paw = turn(-PI*.5+.33*s)*Basis(Vector3.RIGHT,-tilt)
	for b in range(j+2,j+12):
		pose(b,paw.scaled(Vector3.ONE*.88),foot+paw*(bind[b]-bind[j+2])*.88,w)

func tail(hip,t,w):
	# A wave follows the base rather than swinging the tail as one rigid rod.
	var p = hip+Vector3(.114,-.042,0.)
	var crouch = clampf((hip.y-floor_y-.242)/.58,0.,1.)
	for j in range(93,114):
		var u = (j-93)/20.
		var at = t-.21*u
		var sweep = smoothstep(.11,.83,at)*(1.-smoothstep(3.2,4.48,at))
		var swing = sweep*(.26+.73*u)+.103*sin(at*5.-3.2*u)*u
		var grade = -.21-.86*crouch+.053*u
		grade *= 1.-smoothstep(.35,.91,u)
		var floor_limit = floor_y+.024+.114*(1.-u)
		var dy = maxf(sin(grade)*.065, floor_limit-p.y)
		dy = clampf(dy,-.064,.064)
		var dz = sqrt(.065*.065-dy*dy)
		var step = Vector3(cos(swing)*dz,dy,sin(swing)*dz)
		var f = turn(-PI*.5)
		var axis = (f*(bind[94]-bind[93])).normalized()
		pose(j,(Basis(Quaternion(axis,step.normalized()))*f).scaled(Vector3.ONE*.95),p,w)
		p += step
