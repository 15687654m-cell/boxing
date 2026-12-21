extends RefCounted
## Local-space FK from the four recorded arm tracks of each source clip.
## Timing markers are frame numbers in the uncut BVH and GLB files.
const BANK=preload("res://assets/BoxingArms.res")
const MARK={
	"DuckLeft":35,"DuckRight":22,
	"JabLeft":34,"JabRight":24,"CrossLeft":24,"CrossRight":21,
	"HookLeft":28,"HookRight":33,"UppercutLeft":30,"UppercutRight":20,
	"BodyJabLeft":21,"BodyJabRight":24,"BodyHookLeft":34,"BodyHookRight":19,
	"BlockLeftHigh":29,"BlockRightHigh":24,"BlockMiddleHigh":27,"BlockRightMiddle":27,"BlockLeftMiddle":27,
	"BlockLeftLow":24,"BlockRightLow":32,"DodgeLeft":19,"DodgeRight":25,
	"Punch_cross_right_2":8,"Punch_jab_left_2":5
}
var used=[{},{}]

static func read(key:String,k:int,seconds:float,facing:float):
	var a:Animation=BANK.get_animation(key)
	var t=clampf(seconds,0.,a.length)
	var frame=Vector3(facing,1.,facing)
	return [a.position_track_interpolate(2*k,t).normalized()*frame,
			a.position_track_interpolate(2*k+1,t).normalized()*frame]

func sample_arm(d,k,key,seconds):
	used[d.id][key]=true
	return read(key,k,seconds,d.facing)

func select_clip(e,i,alternate):
	var left=e[5]>0.
	var side="Left" if left else "Right"
	if i!=e[2]:
		if e[1]=="miss":return "Dodge"+side
		if e[4]=="body":return "Block"+side+"Low"
		if alternate and e[1]=="guard":return "Block"+side+"High"
		return "BlockMiddleHigh" if e[1]=="guard" else "Block"+side+"Middle"
	match e[4]:
		"body":return ("BodyHook" if alternate else "BodyJab")+side
		"hook":return "Hook"+side
		"up":return "Uppercut"+side
		"cross":return "Punch_cross_right_2" if alternate and not left else "Cross"+side
		_:return "Punch_jab_left_2" if alternate and left else "Jab"+side

func around(d,k,key,dt):
	var speed=.71 if key.begins_with("Punch_") else 1.12
	return sample_arm(d,k,key,MARK[key]*BANK.get_animation(key).step+dt*speed)

func overlay(pair,other,weight):
	for j in 2:pair[j]=pair[j].slerp(other[j],weight).normalized()

func guard(d,k,clock):
	# A held portion of the return to guard, played back and forth without a cut.
	return sample_arm(d,k,"JabLeft",(47.+pingpong(clock*23.,46.))/30.)

func apply(d,b,layer):
	var i=d.id
	var t=layer.sample_time(b.clip_time)
	var clock=b.age+i*.63
	var weight=layer.blend(d)
	for k in 2:
		var pair=guard(d,k,clock)
		if layer.intensity[i]>.01:
			overlay(pair,sample_arm(d,k,"Bounce",(80.+pingpong(clock*30.,94.))/30.),minf(.45,layer.intensity[i]*.32))
		var foot=layer.feet[i]
		if b.current=="Guard" and foot.take_weight>.001:
			overlay(pair,sample_arm(d,k,foot.take,foot.take_at),foot.take_weight*.56)
		var lock=0.
		# Overlap the return and the next windup in combinations.
		for e in layer.cue:
			var dt=t-e[0]
			if dt<-.36 or dt>.44:continue
			if i==b.moves.actor or b.moves.ribs:continue
			var key=select_clip(e,i,layer.pattern[i]==1 or "Pivot" in b.current)
			var mix=smoothstep(-.36,-.105,dt)*(1.-smoothstep(.085,.44,dt))
			if i!=e[2] and e[1]=="hit":mix*=.40
			overlay(pair,around(d,k,key,dt),mix)
			lock=maxf(lock,1.-smoothstep(.042,.153 if dt<0. else .22,absf(dt)))
		b.moves.pose(d,k,pair,layer,t)
		var hit=layer.recoil(i)
		if hit>.001:
			var response="Hit_to_the_chest" if layer.to_ribs[i] else "Hit_to_the_head"
			overlay(pair,sample_arm(d,k,response,b.age-layer.last_impact[i]),minf(.42,.43*hit))
			var since=b.age-layer.last_impact[i]
			if layer.force[i]>.7 and since>.065:
				overlay(pair,sample_arm(d,k,"Hit_knockback",since),hit*.34*smoothstep(.065,.14,since))
		var j=b.motion_layer.shoulder(d,k)
		var lower=j+(1 if i else 2)
		var s=d.rig.get_bone_pose_position(j)
		var original=d.rig.get_bone_pose_position(lower)
		var e=s+pair[0]*d.arms.length_a
		var goal=e+pair[1]*d.arms.length_b
		# The paired motion supplies the contact point only. Keep the
		# recorded elbow pole on the same side of the shoulder-wrist axis.
		goal=b.moves.anchor(d,b,k,e,goal,t)
		goal=d.hands[k].position.lerp(goal,weight*(1.-lock))
		var pole=(original-s).lerp(e-s,weight*(1.-.52*lock))
		d.rig.set_bone_pose_position(lower,d.arms.elbow_ik(s,goal,pole))
		d.hands[k].position=goal

func clinch_pole(d,k,layer,t,closed):
	var pair=guard(d,k,t)
	if not closed:
		for e in layer.plan:
			if d.id==e[1]:
				var key="BodyHookLeft" if k else "BodyHookRight"
				overlay(pair,around(d,k,key,t-e[0]),1.-smoothstep(.085,.39,absf(t-e[0])))
	return pair[0]
