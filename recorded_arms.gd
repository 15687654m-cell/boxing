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
## Shiho's stance from the video capture, 10 samples a second. Each row is
## right upper arm, right forearm, left upper arm, left forearm.
const STANCE=[
	[Vector3(0.096,-0.945,0.314),Vector3(0.666,0.736,-0.120),Vector3(0.042,-0.993,-0.111),Vector3(0.564,0.668,0.486)],
	[Vector3(0.089,-0.947,0.309),Vector3(0.673,0.730,-0.117),Vector3(0.039,-0.993,-0.113),Vector3(0.570,0.664,0.484)],
	[Vector3(0.085,-0.950,0.301),Vector3(0.687,0.718,-0.112),Vector3(0.032,-0.993,-0.112),Vector3(0.582,0.660,0.475)],
	[Vector3(0.091,-0.953,0.290),Vector3(0.703,0.703,-0.106),Vector3(0.022,-0.994,-0.107),Vector3(0.597,0.658,0.460)],
	[Vector3(0.107,-0.956,0.274),Vector3(0.717,0.690,-0.099),Vector3(0.011,-0.995,-0.098),Vector3(0.613,0.656,0.440)],
	[Vector3(0.124,-0.958,0.258),Vector3(0.726,0.681,-0.090),Vector3(-0.000,-0.996,-0.088),Vector3(0.628,0.655,0.419)],
	[Vector3(0.130,-0.961,0.244),Vector3(0.732,0.677,-0.083),Vector3(-0.008,-0.997,-0.080),Vector3(0.640,0.653,0.404)],
	[Vector3(0.111,-0.965,0.238),Vector3(0.736,0.673,-0.078),Vector3(-0.011,-0.997,-0.078),Vector3(0.648,0.649,0.399)],
	[Vector3(0.065,-0.968,0.242),Vector3(0.741,0.667,-0.077),Vector3(-0.007,-0.996,-0.084),Vector3(0.652,0.641,0.405)],
	[Vector3(0.004,-0.967,0.255),Vector3(0.750,0.657,-0.080),Vector3(0.004,-0.995,-0.097),Vector3(0.653,0.630,0.420)],
	[Vector3(-0.050,-0.961,0.273),Vector3(0.759,0.646,-0.088),Vector3(0.017,-0.993,-0.113),Vector3(0.653,0.617,0.440)],
	[Vector3(-0.081,-0.953,0.293),Vector3(0.765,0.637,-0.097),Vector3(0.028,-0.991,-0.128),Vector3(0.652,0.605,0.457)],
	[Vector3(-0.082,-0.947,0.310),Vector3(0.767,0.633,-0.106),Vector3(0.035,-0.990,-0.139),Vector3(0.649,0.599,0.469)],
	[Vector3(-0.060,-0.945,0.323),Vector3(0.764,0.635,-0.113),Vector3(0.035,-0.989,-0.143),Vector3(0.645,0.600,0.473)],
	[Vector3(-0.025,-0.944,0.328),Vector3(0.758,0.642,-0.117),Vector3(0.030,-0.990,-0.140),Vector3(0.638,0.610,0.470)],
	[Vector3(0.015,-0.945,0.327),Vector3(0.748,0.654,-0.116),Vector3(0.021,-0.991,-0.131),Vector3(0.630,0.623,0.462)],
	[Vector3(0.055,-0.946,0.318),Vector3(0.736,0.668,-0.112),Vector3(0.012,-0.993,-0.118),Vector3(0.623,0.639,0.451)],
	[Vector3(0.089,-0.948,0.304),Vector3(0.724,0.682,-0.106),Vector3(0.005,-0.995,-0.104),Vector3(0.618,0.653,0.438)],
	[Vector3(0.117,-0.951,0.287),Vector3(0.713,0.695,-0.098),Vector3(0.003,-0.996,-0.090),Vector3(0.617,0.663,0.424)],
	[Vector3(0.135,-0.954,0.269),Vector3(0.704,0.704,-0.090),Vector3(0.005,-0.997,-0.080),Vector3(0.619,0.668,0.413)],
	[Vector3(0.142,-0.956,0.255),Vector3(0.699,0.710,-0.082),Vector3(0.010,-0.997,-0.074),Vector3(0.625,0.667,0.406)],
	[Vector3(0.137,-0.959,0.248),Vector3(0.698,0.712,-0.077),Vector3(0.017,-0.997,-0.074),Vector3(0.632,0.660,0.406)],
	[Vector3(0.122,-0.961,0.248),Vector3(0.702,0.708,-0.074),Vector3(0.024,-0.996,-0.081),Vector3(0.638,0.649,0.413)],
	[Vector3(0.099,-0.962,0.256),Vector3(0.711,0.699,-0.076),Vector3(0.030,-0.995,-0.093),Vector3(0.643,0.636,0.428)],
	[Vector3(0.074,-0.961,0.268),Vector3(0.723,0.686,-0.080),Vector3(0.034,-0.994,-0.108),Vector3(0.644,0.621,0.446)],
	[Vector3(0.053,-0.958,0.282),Vector3(0.736,0.671,-0.087),Vector3(0.035,-0.992,-0.122),Vector3(0.643,0.610,0.464)],
	[Vector3(0.040,-0.955,0.295),Vector3(0.748,0.657,-0.094),Vector3(0.034,-0.991,-0.132),Vector3(0.638,0.604,0.477)],
	[Vector3(0.035,-0.952,0.303),Vector3(0.758,0.645,-0.100),Vector3(0.030,-0.990,-0.137),Vector3(0.630,0.606,0.485)],
	[Vector3(0.037,-0.951,0.306),Vector3(0.764,0.637,-0.104),Vector3(0.025,-0.990,-0.137),Vector3(0.618,0.616,0.488)],
	[Vector3(0.042,-0.952,0.305),Vector3(0.767,0.633,-0.106),Vector3(0.021,-0.991,-0.131),Vector3(0.606,0.631,0.485)],
	[Vector3(0.049,-0.953,0.297),Vector3(0.768,0.631,-0.106),Vector3(0.018,-0.992,-0.121),Vector3(0.595,0.647,0.477)],
	[Vector3(0.056,-0.957,0.286),Vector3(0.768,0.633,-0.103),Vector3(0.016,-0.994,-0.110),Vector3(0.590,0.661,0.465)],
	[Vector3(0.062,-0.961,0.271),Vector3(0.764,0.638,-0.096),Vector3(0.014,-0.995,-0.097),Vector3(0.590,0.670,0.450)],
	[Vector3(0.067,-0.965,0.255),Vector3(0.756,0.648,-0.087),Vector3(0.012,-0.996,-0.084),Vector3(0.598,0.674,0.434)],
	[Vector3(0.067,-0.968,0.242),Vector3(0.745,0.662,-0.076),Vector3(0.009,-0.997,-0.074),Vector3(0.609,0.672,0.421)],
	[Vector3(0.059,-0.970,0.236),Vector3(0.734,0.676,-0.067),Vector3(0.007,-0.998,-0.069),Vector3(0.621,0.666,0.414)],
	[Vector3(0.041,-0.971,0.237),Vector3(0.725,0.686,-0.060),Vector3(0.007,-0.997,-0.072),Vector3(0.628,0.657,0.417)],
	[Vector3(0.015,-0.969,0.248),Vector3(0.724,0.687,-0.060),Vector3(0.011,-0.996,-0.083),Vector3(0.630,0.647,0.431)],
	[Vector3(-0.013,-0.964,0.264),Vector3(0.731,0.679,-0.065),Vector3(0.018,-0.995,-0.100),Vector3(0.629,0.634,0.450)],
	[Vector3(-0.036,-0.959,0.282),Vector3(0.743,0.665,-0.074),Vector3(0.029,-0.993,-0.118),Vector3(0.628,0.621,0.470)],
	[Vector3(-0.045,-0.953,0.300),Vector3(0.756,0.648,-0.086),Vector3(0.039,-0.990,-0.136),Vector3(0.629,0.608,0.484)],
	[Vector3(-0.038,-0.949,0.313),Vector3(0.766,0.635,-0.097),Vector3(0.046,-0.988,-0.148),Vector3(0.632,0.600,0.490)],
	[Vector3(-0.017,-0.947,0.320),Vector3(0.770,0.630,-0.106),Vector3(0.049,-0.987,-0.154),Vector3(0.635,0.598,0.489)],
	[Vector3(0.012,-0.947,0.321),Vector3(0.767,0.632,-0.112),Vector3(0.046,-0.987,-0.153),Vector3(0.637,0.602,0.481)],
	[Vector3(0.044,-0.948,0.315),Vector3(0.759,0.641,-0.113),Vector3(0.040,-0.988,-0.147),Vector3(0.636,0.612,0.471)],
	[Vector3(0.073,-0.950,0.304),Vector3(0.748,0.654,-0.112),Vector3(0.032,-0.990,-0.138),Vector3(0.631,0.625,0.459)],
	[Vector3(0.097,-0.952,0.290),Vector3(0.737,0.667,-0.109),Vector3(0.024,-0.992,-0.126),Vector3(0.623,0.641,0.448)],
	[Vector3(0.114,-0.955,0.275),Vector3(0.727,0.679,-0.104),Vector3(0.018,-0.993,-0.115),Vector3(0.615,0.656,0.438)],
	[Vector3(0.123,-0.958,0.260),Vector3(0.717,0.690,-0.097),Vector3(0.014,-0.994,-0.106),Vector3(0.608,0.667,0.431)],
	[Vector3(0.121,-0.961,0.249),Vector3(0.711,0.698,-0.089),Vector3(0.014,-0.995,-0.101),Vector3(0.605,0.671,0.428)],
	[Vector3(0.109,-0.963,0.245),Vector3(0.709,0.701,-0.082),Vector3(0.017,-0.995,-0.100),Vector3(0.608,0.668,0.430)],
	[Vector3(0.087,-0.965,0.247),Vector3(0.712,0.698,-0.077),Vector3(0.022,-0.994,-0.105),Vector3(0.615,0.656,0.438)],
	[Vector3(0.060,-0.965,0.255),Vector3(0.723,0.687,-0.075),Vector3(0.028,-0.993,-0.114),Vector3(0.625,0.638,0.451)],
	[Vector3(0.035,-0.963,0.268),Vector3(0.737,0.672,-0.076),Vector3(0.033,-0.992,-0.124),Vector3(0.635,0.617,0.464)],
	[Vector3(0.018,-0.959,0.282),Vector3(0.751,0.656,-0.080),Vector3(0.035,-0.990,-0.133),Vector3(0.642,0.601,0.475)],
	[Vector3(0.013,-0.955,0.295),Vector3(0.760,0.644,-0.086),Vector3(0.033,-0.990,-0.139),Vector3(0.643,0.595,0.482)],
	[Vector3(0.018,-0.952,0.306),Vector3(0.762,0.642,-0.092),Vector3(0.030,-0.990,-0.139),Vector3(0.637,0.600,0.484)],
	[Vector3(0.032,-0.949,0.312),Vector3(0.755,0.648,-0.097),Vector3(0.029,-0.990,-0.135),Vector3(0.622,0.616,0.483)],
	[Vector3(0.051,-0.948,0.314),Vector3(0.744,0.660,-0.101),Vector3(0.031,-0.991,-0.127),Vector3(0.603,0.638,0.479)],
	[Vector3(0.071,-0.948,0.310),Vector3(0.734,0.671,-0.102),Vector3(0.032,-0.992,-0.118),Vector3(0.584,0.660,0.473)],
	[Vector3(0.094,-0.949,0.300),Vector3(0.728,0.678,-0.099),Vector3(0.027,-0.994,-0.109),Vector3(0.574,0.676,0.462)],
	[Vector3(0.117,-0.952,0.284),Vector3(0.727,0.680,-0.093),Vector3(0.012,-0.995,-0.101),Vector3(0.581,0.681,0.446)],
	[Vector3(0.138,-0.954,0.265),Vector3(0.727,0.681,-0.084),Vector3(-0.008,-0.995,-0.096),Vector3(0.600,0.676,0.428)],
	[Vector3(0.148,-0.957,0.248),Vector3(0.729,0.681,-0.074),Vector3(-0.024,-0.995,-0.093),Vector3(0.624,0.664,0.413)],
	[Vector3(0.135,-0.962,0.237),Vector3(0.733,0.677,-0.066),Vector3(-0.027,-0.995,-0.094),Vector3(0.644,0.649,0.405)],
	[Vector3(0.092,-0.967,0.236),Vector3(0.743,0.667,-0.063),Vector3(-0.016,-0.995,-0.100),Vector3(0.659,0.632,0.408)],
	[Vector3(0.023,-0.969,0.246),Vector3(0.755,0.653,-0.065),Vector3(0.005,-0.994,-0.110),Vector3(0.667,0.616,0.419)],
	[Vector3(-0.050,-0.963,0.264),Vector3(0.765,0.640,-0.072),Vector3(0.029,-0.992,-0.122),Vector3(0.671,0.601,0.435)],
	[Vector3(-0.099,-0.954,0.283),Vector3(0.768,0.635,-0.081),Vector3(0.049,-0.990,-0.133),Vector3(0.671,0.589,0.451)],
	[Vector3(-0.112,-0.948,0.299),Vector3(0.765,0.638,-0.090),Vector3(0.059,-0.989,-0.139),Vector3(0.668,0.583,0.462)],
	[Vector3(-0.092,-0.947,0.309),Vector3(0.759,0.644,-0.099),Vector3(0.058,-0.989,-0.139),Vector3(0.665,0.584,0.465)],
	[Vector3(-0.053,-0.949,0.311),Vector3(0.757,0.644,-0.107),Vector3(0.046,-0.990,-0.132),Vector3(0.663,0.590,0.461)],
	[Vector3(-0.010,-0.953,0.304),Vector3(0.768,0.631,-0.112),Vector3(0.028,-0.992,-0.121),Vector3(0.662,0.599,0.451)],
	[Vector3(0.028,-0.957,0.289),Vector3(0.791,0.601,-0.116),Vector3(0.007,-0.994,-0.107),Vector3(0.664,0.606,0.438)],
	[Vector3(0.055,-0.961,0.272),Vector3(0.820,0.560,-0.120),Vector3(-0.011,-0.995,-0.095),Vector3(0.670,0.610,0.424)],
	[Vector3(0.073,-0.964,0.256),Vector3(0.846,0.518,-0.123),Vector3(-0.025,-0.996,-0.085),Vector3(0.676,0.610,0.413)],
	[Vector3(0.082,-0.966,0.245),Vector3(0.863,0.489,-0.125),Vector3(-0.033,-0.996,-0.080),Vector3(0.681,0.609,0.406)],
	[Vector3(0.085,-0.967,0.241),Vector3(0.871,0.476,-0.125),Vector3(-0.036,-0.996,-0.077),Vector3(0.684,0.608,0.404)],
	[Vector3(0.086,-0.967,0.240),Vector3(0.872,0.473,-0.125),Vector3(-0.037,-0.996,-0.077),Vector3(0.684,0.608,0.403)]
]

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

func stance(d,k,clock):
	# Played forth and back, so the loop has no seam.
	var u=pingpong(clock*10.,float(STANCE.size()-1))
	var i=mini(int(u),STANCE.size()-2)
	var w=u-i
	var frame=Vector3(d.facing,1.,d.facing)
	var pair=[]
	for n in 2:
		pair.append(STANCE[i][2*k+n].lerp(STANCE[i+1][2*k+n],w).normalized()*frame)
	return pair

func guard(d,k,clock):
	if d.id==0:return stance(d,k,clock)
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
