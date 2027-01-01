extends RefCounted
## Technique overlays are timed relative to each clip's actual impact.
const IK = preload("res://addons/kickback/two_bone_ik.gd")
var ik_solves=0
const PLAYS = {"Jab":"Финт и джеб","Cross":"Кросс с уклоном","Hook":"Встречный хук с уходом","Body":"Боковой снизу в корпус","Uppercut":"Апперкот с подседом","Double":"Двойной джеб с шагом","OneTwo":"Джеб и кросс с переносом веса"}
var driver_ref
var d:
	get:return driver_ref.get_ref()
var targets=[Vector3.ZERO,Vector3.ZERO]
var pins=[0.,0.]
var active=""
var events=[]
var samples=0
var shift_peak=0.
var previous=[Vector3.ZERO,Vector3.ZERO]

func _init(driver):
	driver_ref=weakref(driver)

func begin(key,info):
	active=""
	events=[]
	if info.id!=d.id:return
	active=key.substr(2)
	for e in info.events:
		if e[1] in ["hit","guard","miss"]:events.append(e)

func pulse(t,center,width):
	return 1.-smoothstep(0.,width,absf(t-center))

func apply(t,_dt):
	if d.falling:
		pins=[0.,0.]
		return
	var f=d.facing
	var transfer=0.
	var pivot=0.
	var lean=0.
	var squat=0.
	var sidestep=0.
	var release=0.
	for e in events:
		var ahead=e[0]-t
		if ahead<-.48 or ahead>.58:continue
		var hand=1 if e.size()<6 or e[5]>0 else -1
		var strike=pulse(ahead,.044,.194)
		var phase_load=pulse(ahead,.26,.23)
		var exit=pulse(ahead,-.22,.215)
		var arc=pulse(ahead,.132,.124)
		var side=1 if hand>0 else 0
		var wrist=d.hands[side]
		var elbow=(13+42*side) if d.id else (8+6*side)
		var extra=Vector3.ZERO
		transfer+=.021*strike-.014*phase_load
		pivot+=hand*(.056*strike-.046*phase_load)
		squat+=.012*phase_load
		match active:
			"Jab","Double":
				var fake=pulse(ahead,.363,.133)
				extra+=Vector3(.099*f,.009,.021*hand*f)*fake
				lean+=.052*fake
				if active=="Double":transfer+=.014*strike
			"Cross":
				lean+=.148*phase_load
				sidestep+=.042*f*phase_load
				pivot-=.056*strike
			"Hook":
				pivot+=.18*hand*exit
				sidestep-=.065*f*exit
				transfer-=.047*exit
				extra.z+=.075*f*hand*arc
			"Body":
				squat+=.045*phase_load
				extra=Vector3(.018*f,-.089,.065*f*hand)*arc
				lean+=.12*phase_load
			"Uppercut":
				squat+=.059*phase_load
				extra.y-=.064*arc
				release+=.013*strike
			"OneTwo":
				pivot+=hand*.062*strike
				sidestep+=.018*hand*f*strike
		if extra.length_squared()>.000001:
			var old=d.rig.get_bone_pose_position(elbow)
			wrist.position+=extra
			d.rig.set_bone_pose_position(elbow,old+extra*.56)
			samples+=1
	var hip=d.rig.get_bone_pose_position(d.hip)
	var move=Vector3(transfer*f,-squat+release,sidestep)
	if d.motors:
		var correction=d.motors.support_step.slide(Vector3.UP).limit_length(.05)
		move+=correction*.34
	shift_peak=maxf(shift_peak,move.length())
	var spin=Basis(Vector3.UP,pivot*f)
	var top=Basis.from_euler(Vector3(lean*f,pivot*f,-.013*f*transfer/.03))
	var torso=d.pivot(hip,top)
	torso.origin+=move
	d.move_bones(d.torso_bones,torso)
	d.move_bones(d.head_bones,torso)
	for k in 2:
		d.move_bones(d.left_arm if k else d.right_arm,torso)
		d.hands[k].transform=torso*d.hands[k].transform
	# Keep leg origins on the rotated pelvis and refit the knee bend to the planted ankle.
	var hips=d.pivot(hip,spin)
	hips.origin+=move
	d.move_bones([d.hip],hips)
	for k in 2:
		var j=69+12*k if d.id else 3+6*k
		var a=d.rig.get_bone_pose_position(j)
		var ankle=d.rig.get_bone_pose_position(j+2)
		var ankle_frame=d.rig.get_bone_pose(j+2)
		var goal=ankle
		if not d.id:
			var floor_y=1.
			for local in SOLE[k]:
				var p=ankle_frame.basis*local
				floor_y=minf(floor_y,p.y)
			var above=ankle.y+floor_y
			if above<.037:
				goal.y+=clampf(.0015-above,-.027,.04)*(1.-smoothstep(.017,.037,above))
		align(j,hips*a,goal)

var fixed=[false,false]
var lock_count=0

func unpin():
	fixed=[false,false]
	previous=[Vector3.ZERO,Vector3.ZERO]
	pins=[0.,0.]

# Evaluate after actor motion. Latch a world-space support point until toe-off.
func support(game,dt):
	if d.falling or game.phase in ["down","end"] or dt<=0.:
		unpin()
		return
	var xf=d.rig.global_transform
	for side in 2:
		var j=69+12*side if d.id else 3+6*side
		var ankle=d.rig.get_bone_pose_position(j+2)
		var world=xf*ankle
		var speed=(world-previous[side]).slide(Vector3.UP).length()/maxf(.001,dt)
		previous[side]=world
		var level=.208 if d.id else .144
		var enter=world.y<level and speed<.43
		var error=(targets[side]-world).slide(Vector3.UP)
		if fixed[side]:
			if world.y>level+.028 or error.length()>.119 or speed>1.41:
				fixed[side]=false
		elif enter and pins[side]<.001:
			fixed[side]=true
			targets[side]=world
			error=Vector3.ZERO
			lock_count+=1
		pins[side]=move_toward(pins[side],1. if fixed[side] else 0.,dt*(24. if fixed[side] else 12.))
		if pins[side]<=.001 or error.length_squared()<.00000001:continue
		var offset=xf.basis.inverse()*error.limit_length(.118)*smoothstep(0.,1.,pins[side])
		align(j,d.rig.get_bone_pose_position(j),ankle+offset)

func align(j,a,foot,pole=Vector3.ZERO,w=0.):
	var rig=d.rig
	var pose=rig.get_bone_pose(j)
	var shin=rig.get_bone_pose(j+1)
	var old=rig.get_bone_pose(j+2)
	var u=shin.origin-pose.origin
	var l=old.origin-shin.origin
	var fallback=Vector3(d.facing,0.,.20*(1. if j in [9,81] else -1.))
	var fit=IK.solve(u.length(),l.length(),a,foot,a+u.lerp(pole,w),pose,shin,old,fallback)
	if fit.is_empty():return
	ik_solves+=1
	rig.set_bone_pose(j,fit.upper)
	rig.set_bone_pose(j+1,fit.lower)
	for k in range(j+2,j+3 if not d.id else j+12):
		rig.set_bone_pose_position(k,rig.get_bone_pose_position(k)+fit["end"]-old.origin)

const SOLE=[[Vector3(-0.04371,-0.09587,0.13596),Vector3(-0.02002,-0.11225,-0.05266),Vector3(-0.01293,-0.11436,-0.05339),Vector3(0.02311,-0.11620,-0.03453),Vector3(0.00280,-0.11735,-0.02439),Vector3(0.00461,-0.11681,-0.04889),Vector3(-0.01716,-0.11421,-0.04911),Vector3(0.02202,-0.09673,0.15802),Vector3(-0.02282,-0.11292,-0.04328),Vector3(0.01006,-0.11792,-0.03207),Vector3(-0.00934,-0.11585,-0.05048),Vector3(-0.00314,-0.11692,-0.04814),Vector3(-0.01091,-0.09644,0.16026),Vector3(0.01666,-0.09822,0.15907),Vector3(0.01980,-0.11640,-0.04300),Vector3(-0.05229,-0.09587,0.11586),Vector3(0.02426,-0.11445,-0.04692),Vector3(0.01401,-0.11756,-0.03945),Vector3(0.02757,-0.11447,-0.04223),Vector3(0.01266,-0.09704,0.16509)],
[Vector3(0.01598,-0.11122,-0.05043),Vector3(-0.01449,-0.11604,-0.05127),Vector3(0.00736,-0.11463,-0.05079),Vector3(-0.03451,-0.11485,-0.03935),Vector3(-0.00374,-0.11665,-0.05091),Vector3(0.04595,-0.09510,0.11547),Vector3(0.02150,-0.09729,0.14479),Vector3(0.01104,-0.11427,-0.04554),Vector3(-0.02890,-0.09707,0.15780),Vector3(-0.02136,-0.09797,0.16123),Vector3(0.03665,-0.09655,0.13003),Vector3(-0.00624,-0.11760,-0.04371),Vector3(-0.03369,-0.11459,-0.04413),Vector3(0.00260,-0.09595,0.16253),Vector3(-0.01017,-0.11758,-0.02724),Vector3(-0.01853,-0.11780,-0.03140),Vector3(-0.01690,-0.11753,-0.04424),Vector3(-0.02983,-0.11623,-0.03392),Vector3(0.03665,-0.09593,0.13439),Vector3(0.01793,-0.11166,-0.04353)]]
