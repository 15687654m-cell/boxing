extends RefCounted
## Close boxing in the coordinate system of the line between the fighters.
## The controlling forearm rides the upper arm. The other glove comes back
## inside the elbow before either boxer is allowed to throw a short shot.
const Roo=preload("res://src/fighters/rocky/roo_exchange.gd")
var roo=Roo.new()
var game
var parent_ref
var layer:
	get:return parent_ref.get_ref()
var duration=3.88
var release=2.61
var entry_end=1.14
var angle=.18
var pressure=0.
var exit_dir=1.
var lead=0
var controlled=[false,false]
var start=Vector3.ZERO
var finish=Vector3.ZERO
var angle0=0.

func _init(b,m):
	game=b
	parent_ref=weakref(m)

func begin(style=0):
	lead=layer.lead
	start=game.pair.position
	angle0=game.pair.rotation.y
	exit_dir=layer.grip_side
	roo.style=style
	if style:
		layer.plan=[]
		duration=Roo.LENGTH
		release=2.19
		finish=start
		phase(0.)
		return
	# Keep the demonstration repeatable. During live play a tired boxer can
	# tie up both arms, or find room for just one short shot before the break.
	var kind=0 if game.demo or layer.ties==0 else (layer.ties+lead)%3
	if not game.demo and layer.ties>0 and maxf(game.stamina[0],game.stamina[1])<21.:kind=2
	layer.plan=[[1.49,lead],[2.30,1-lead]]
	duration=3.88
	release=2.61
	angle=.182
	if kind==1:
		duration=3.31
		release=2.11
		angle=.255
		layer.plan=[[1.70,1-lead]]
	elif kind==2:
		duration=2.91
		release=1.85
		angle=.132
		layer.plan=[]
	if not game.demo and layer.ties>0 and (layer.ties%2)==1:exit_dir*=-1.
	# Steer the exit away from the turnbuckle instead of snapping to centre.
	var n=game.walk.wall_normal(start)
	if absf(start.dot(n))>1.49 and game.pair.basis.z.dot(n)*exit_dir>.04:exit_dir*=-1.
	finish=start+game.pair.basis.z*exit_dir*.199
	var extent=(game.pair.basis.x.rotated(Vector3.UP,exit_dir*angle)).abs()*1.08
	var space=Vector3(2.875,0.,2.875)-extent
	finish=finish.clamp(-space,space)
	phase(0.)

func sounds():
	if roo.style:return roo.sounds()
	var notes=[[.20,"hop" if lead else "step"],[.50,"step" if lead else "hop"],[.81,"step"],[.88,"tie"],[.96,"mitt0"]]
	for shot in layer.plan:notes.append([shot[0]-.155,"swing"])
	notes.append([release,"separate"])
	notes.append([release+.01,"exhale"])
	notes.append([release+.34,"step"])
	notes.append([release+.82,"hop"])
	return notes

func phase(t):
	layer.lock=smoothstep(.12,entry_end,t)*(1.-smoothstep(release,duration-.13,t))
	layer.weight_shift=sin(clampf((t-.75)/(release-.75),0.,1.)*TAU)
	layer.shoulder_turn=smoothstep(.63,1.22,t)-1.65*smoothstep(1.34,release,t)
	pressure=smoothstep(.55,1.21,t)*(1.-smoothstep(release-.16,release+.29,t))
	for i in 2:
		controlled[i]=pressure>.45 and window(i,t)<.08

func window(i,t):
	for e in layer.plan:
		if e[1]==i:return smoothstep(-.4,-.17,t-e[0])*(1.-smoothstep(.17,.43,t-e[0]))
	return 0.

func strike(i,t):
	for e in layer.plan:
		if e[1]==i:return layer.poses.inside(t-e[0],lead)
	return Vector3.ZERO

func planned():
	var t=game.phase_time
	for e in layer.plan:
		if absf(e[0]-t)<.32 and not controlled[e[1]]:
			return [e[0],"hit",e[1],0.,"body",1 if lead==0 else -1]
	return []

func entry(i,t):
	var delay=.096 if i!=lead else 0.
	var leave=.10 if i==lead else 0.
	return smoothstep(.08+delay,1.04+delay,t)*(1.-smoothstep(release+leave,duration-.13+leave,t))

func travel():
	var t=game.phase_time
	if roo.style:
		# Keep the tail planted at a fixed point during the hind-leg thrust.
		game.pair.position=start
		game.pair.rotation.y=angle0
		var gap=roo.hips(1,t).x-roo.hips(0,t).x
		game.distance_between=lerpf(game.previous_gap,gap,smoothstep(0.,.31,t))
		return
	var pivot=smoothstep(.91,release+.63,t)
	var into=smoothstep(.22,.96,t)*(1.-smoothstep(release,duration-.12,t))
	var dir=game.pair.basis.x
	# Shoulder entry, a check step and a turn out on the lead foot.
	var tuck=smoothstep(.03,.46,t)*(1.-smoothstep(.48,1.05,t))
	var frame_out=smoothstep(release,release+.29,t)*(1.-smoothstep(release+.32,duration,t))
	var drive=(into*(.063+.031*layer.weight_shift)+.055*tuck-.047*frame_out)*layer.grip_side
	game.pair.position=start.lerp(finish,pivot)+dir*drive+game.pair.basis.z*(.06*tuck-.047*frame_out)*exit_dir
	game.pair.rotation.y=angle0+exit_dir*angle*pivot
	game.distance_between=lerpf(game.previous_gap,1.82,smoothstep(0.,.39,t))-1.05*layer.lock

func foot(d,side,ankle,t,progress,foot_travel):
	var delay=.096 if d.id!=lead else 0.
	var retreat=.1 if d.id==lead else 0.
	var front=side==1
	var u=smoothstep(.03+delay,.63+delay,t) if front else smoothstep(.43+delay,1.067+delay,t)
	var v=smoothstep(release+.36+retreat,duration-.068+retreat,t) if front else smoothstep(release+retreat,release+.62+retreat,t)
	ankle.x+=clampf(foot_travel*(u-v-progress),-.165,.165)
	ankle.y+=maxf(sin(PI*u),sin(PI*v))*(.056 if d.id else .069)
	ankle.z+=d.facing*layer.lock*(.065 if not side else -.056)
	if not front:
		var step=smoothstep(1.06+delay,1.62+delay,t)
		ankle.y+=sin(step*PI)*.035
		ankle.z+=exit_dir*layer.lock*(step-.5)*.084
	return ankle

func hands(d,t):
	var foe=game.dynamics[1-d.id]
	if roo.style:
		roo.hands(d,foe,layer,t)
		return
	var f=d.facing
	var lean=layer.shoulder_turn
	var rel=foe.actor.position-d.actor.position
	var active=window(d.id,t)
	var give=window(foe.id,t)
	var offset=.09 if d.id!=lead else 0.
	# A hard first punch leaves the outside arm higher on the return.
	# A shorter stroke lets the lead cover the near ribs in time.
	var close_guard=1.-smoothstep(.30,.33,game.boxing.force[foe.id])
	for arm in 2:
		var side=f*(1. if arm==0 else -1.)
		var own=d.rig.get_bone_pose_position(layer.shoulder(d,arm))
		var other=foe.rig.get_bone_pose_position(layer.shoulder(foe,1-arm))+rel
		var goal=own
		var pole=Vector3(-.6*f,-1.,.51*side)
		var clamp_arm=arm==lead
		var timing=smoothstep(.18+offset,.93+offset,t)*(1.-smoothstep(release+.025,duration-.32,t))
		if clamp_arm:
			# Short lever across the near biceps, with the elbow below the
			# glove. No reaching behind the head or clasping the neck.
			var level=.035 if d.id==lead else .098
			goal=other+Vector3(-f*(.045+.026*give),level+.023*lean,side*(.205+.037*give))
			goal.z=lerpf(goal.z,own.z,.36)
			goal.x=own.x+f*clampf((goal.x-own.x)*f,.165,.411)
			goal.y=lerpf(goal.y,own.y+.092,.43)+give*.072
			var high_cover=own+Vector3(f*.205,.135,side*.126)
			if d.id==lead:high_cover=high_cover.lerp(own+Vector3(f*.275,.06,-side*.17),close_guard)
			goal=goal.lerp(high_cover,give*.91)
			pole=Vector3(-f*.38,-.88+.67*give,side*(.71+.36*give))
		else:
			# A compact inside guard opens along a curved path, returns to
			# the ribs after the punch and wedges the arm on the separation.
			var swing=strike(d.id,t)
			var body=foe.rig.get_bone_pose_position(6).lerp(foe.rig.get_bone_pose_position(9),.29) if foe.id else foe.rig.get_bone_pose(1)*Vector3(.097*layer.grip_side,.248,.106)
			body+=rel+Vector3(-f*(.250 if foe.id else .219),.021,side*.042)
			var guard=own+Vector3(f*.168,-.034+.079*pressure,side*.210)
			guard.y+=.043*give
			if d.id!=lead:guard+=Vector3(.0,.091,side*.11)*give
			else:guard=guard.lerp(own+Vector3(f*.211,.028,side*.036),give*close_guard)
			var chamber=own+Vector3(f*(.197-.112*swing.y),-.203-.052*swing.y,side*(.211+.044*swing.y))
			chamber.z+=side*swing.z
			goal=guard.lerp(chamber,active).lerp(body,swing.x)
			pole=Vector3(-f*.94,-1.62,side*(.46+.89*swing.x+.56*swing.y))
			timing=smoothstep(.26+offset,1.04+offset,t)*(1.-smoothstep(release+.17,duration-.16,t))
		# Enter behind the nearer glove. Post on the biceps when stepping
		# out and recover the other glove first, leaving no open chin.
		var guard_at=d.rig.get_bone_pose_position(d.skull)+Vector3(f*.175,-.035,side*.164)
		var shield=smoothstep(.01,.29,t)*(1.-smoothstep(.36,.86,t))
		var exit=smoothstep(release,release+.34,t)*(1.-smoothstep(release+.51,duration,t))
		var extend=exit if clamp_arm else 0.
		goal=goal.lerp(guard_at,shield*.72)
		goal+=Vector3(f*.103,.039,-side*.074)*extend
		goal=goal.lerp(guard_at,.87*exit if not clamp_arm else .0)
		timing=maxf(timing,.78*shield if not clamp_arm else .47*shield)
		goal.z+=side*.069*sin(PI*timing)
		var recorded=game.boxing.library.clinch_pole(d,arm,layer,t,clamp_arm)
		var direction=pole.normalized().slerp(recorded,.72)
		if clamp_arm and d.id!=lead:
			direction=direction.slerp(Vector3(-f,-.7,side*.45).normalized(),give)
		if not clamp_arm and d.id!=lead:
			# One boxer opens the lane for an inside punch. The initiator
			# closes the elbow over the ribs during the counter.
			var cover=Vector3(-f,-.5,side*1.6)
			direction=direction.slerp(cover.normalized(),give*.92)
		layer.place_hand(d,arm,goal,direction,timing)
