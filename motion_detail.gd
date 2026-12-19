@tool
extends Node3D
## Independent follow-through for hair and the supported chest.
## Both are driven by their own animated attachment via existing mesh shape keys.
const Spring = preload("res://secondary_motion.gd")
@export_range(0.0,1.5,.05) var hair_response: float = 1.0
@export_range(0.0,1.5,.05) var chest_response: float = 1.0
var hair = Spring.new(Vector3(0.,-.12,-.088),2.62,.55,.045,.67)
var chest = Spring.new(Vector3(0.,.291,.131),4.12,.64,.0115,.275)
var blink = 0.0
var exhale = 0.0
var breath_phase = 0.0

var abs_shift=0.
var chains
var lids=0.
var jaw=0.
var soft=[Vector3.ZERO,Vector3.ZERO]
var soft_v=[Vector3.ZERO,Vector3.ZERO]
var layers=[]

func _ready():
	layers=[$Body,$Face]
	if not Engine.is_editor_hint():
		chains=preload("res://springs.gd").new()
		chains.name="ResponseRig"
		add_child(chains)
		chains.configure()

func restart():
	soft.fill(Vector3.ZERO)
	soft_v.fill(Vector3.ZERO)
	hair.reset()
	abs_shift=0.
	if chains:chains.reset_motion()
	chest.reset()
	blink = 0
	exhale = 0

func follow(dt,age,energy,eyes_closed,voiced=0.0):
	if dt <= .000001: return
	var head = $Skeleton3D.global_transform*$Skeleton3D.get_bone_global_pose(2)
	var thorax = $Skeleton3D.global_transform*$Skeleton3D.get_bone_global_pose(1)
	var tips = hair.update(dt,head,4.0)*hair_response
	var upper = chest.update(dt,thorax,1.5)*chest_response
	chains.tick(head,thorax,dt)
	var m=chains.motion
	tips=(tips*.95+m[0]*.41*hair_response).limit_length(.053)
	upper=(upper*.98+(m[1]+m[2])*.133*chest_response).limit_length(.014)
	abs_shift=lerpf(abs_shift,clampf(m[3].z*31.+upper.z*31.+.22*sin(breath_phase),-1.,1.),1.-exp(-22.*dt))
	var off_mat = smoothstep(.20,.43,head.origin.y)
	# Suppress hair travel through the floor while the head is supported.
	var swing = clampf(tips.x/.04,-1.,1.)*lerpf(.36,1.,off_mat)
	var trail = clampf(tips.z/.04,-1.,.72)*lerpf(.14,1.,off_mat)
	blink = maxf(0,blink-4.9*dt)
	exhale = maxf(0,exhale-2.65*dt)
	var closed = 1.0-smoothstep(.011,.09,abs(fmod(age+1.13,3.82)-.09))
	var effort = 1.0-energy*.01
	breath_phase += dt*TAU*(.32+effort*.22)
	lids=1.0 if eyes_closed else maxf(blink,closed)
	jaw=maxf(voiced,exhale+.13*effort)
	# Two damped local fields with a weak coupling across the upper body.
	# Every displacement is in the body's frame, including the fabric.
	var prev=soft.duplicate()
	for j in 2:
		var target=(upper*.77+m[j+1]*.34*chest_response).limit_length(.018)
		var count=maxi(1,ceili(dt*120.))
		var h=dt/count
		for iter in count:
			var accel=(target-soft[j])*912.-soft_v[j]*36.+(prev[1-j]-soft[j])*86.
			soft_v[j]=(soft_v[j]+accel*h).limit_length(.53)
			soft[j]=(soft[j]+soft_v[j]*h).limit_length(.018)
		if chest_response==0.:
			soft[j]=Vector3.ZERO
			soft_v[j]=Vector3.ZERO
	for layer in layers:
		layer.set_blend_shape_value(0,.91*sin(breath_phase))
		layer.set_blend_shape_value(1,abs_shift)
		layer.set_blend_shape_value(2,swing)
		layer.set_blend_shape_value(3,trail)
		for j in 2:
			for k in 3:
				layer.set_blend_shape_value(4+3*j+k,clampf(soft[j][k]/[.017,.018,.011][k],-1.,1.))
