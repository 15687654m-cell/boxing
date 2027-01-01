extends RefCounted
## Two close exchanges timed from Clash of the Titan (01:07 and 02:29).
## All targets are in the formation frame. The gloves remain on the paws.
## This is a separation, never a scoring blow or a queued strike.
const POST=1
const PUSH=2
const LENGTH=3.92
const CONTACT=2.19
const UP=Vector3.UP
const RockyMotion=preload("res://src/fighters/rocky/rocky_motion.gd")
var style=0

# Seconds, hip X, hip height, trunk pitch about the positive Z axis.
# The two animals reach up before leaning away from each other.
const ROCKY = [
	[0.00,.936,.852,.00], [.26,.947,.773,.21], [.35,.911,.852,.12],
	[.50,.740,.962,-.09], [.65,.568,.852,.12], [.72,.557,.801,.19],
	[.92,.516,.965,-.08], [1.12,.481,.929,.04], [1.36,.555,.868,-.21],
	[1.61,.457,.955,.09], [1.84,.510,.904,-.09],
	[2.05,.525,.803,-.22], [2.19,.565,.791,-.365], [2.33,.504,.763,-.57],
	[2.51,.608,.820,-.36], [2.71,.692,.760,.05], [2.84,.708,.836,.08],
	[3.00,.853,.946,-.15], [3.15,.975,.836,.08], [3.23,.993,.775,.19], [3.43,.965,.889,-.14],
	[3.67,.921,.829,.03], [3.92,.938,.852,.00]
]
const SHIHO = [
	[0.00,-.936,.901,.00], [.29,-.862,.853,-.06], [.66,-.587,.899,.01],
	[.98,-.425,.864,-.11], [1.22,-.392,.871,-.04], [1.44,-.451,.891,.07],
	[1.63,-.376,.849,-.10], [1.85,-.423,.867,-.01], [2.10,-.415,.836,-.07],
	[2.19,-.427,.850,-.03], [2.33,-.699,.887,.245], [2.48,-.861,.885,.15],
	[2.71,-.994,.807,-.03], [2.99,-1.040,.893,-.08], [3.28,-.968,.849,-.14],
	[3.58,-.941,.895,-.02], [3.92,-.936,.901,.00]
]
# During the forepaw-only break the hocks stay on the mat until the skip.
const POSTURE = [
	[1.84,.510,.904,-.09], [2.02,.542,.859,.02], [2.19,.485,.974,.14],
	[2.33,.544,.949,.08], [2.51,.615,.868,-.21], [2.71,.692,.760,.05]
]
# Ankle X relative to pelvis, height, rotation of the long foot. Both
# knees fold first. Only the terminal extension follows the moving target.
const HOCK = [
	[1.90,.115,.169,.00], [1.974,.102,.214,-.075], [2.064,-.074,.34,-.32],
	[2.13,-.337,.525,-.62], [2.19,-.597,.848,-1.02], [2.33,-.809,.885,-1.12],
	[2.398,-.670,.703,-.92], [2.51,-.153,.422,-.45], [2.66,.111,.169,.00]
]

static func track(keys,t):
	for j in range(1,keys.size()):
		var b=keys[j]
		if t>b[0]:continue
		var a=keys[j-1]
		return Vector3(a[1],a[2],a[3]).lerp(Vector3(b[1],b[2],b[3]),smoothstep(a[0],b[0],t))
	var end=keys[-1]
	return Vector3(end[1],end[2],end[3])

static func pulse(t,a,b,c,d):
	return smoothstep(a,b,t)*(1.-smoothstep(c,d,t))

func hips(i,t):
	if i and style==POST and t>=1.84 and t<=2.71:return track(POSTURE,t)
	return track(ROCKY if i else SHIHO,t)

func sounds():
	var notes=[[.32,"step"],[.65,"hop"],[.83,"mitt0"],[1.09,"tie"],[1.57,"mitt0"]]
	if style==PUSH:notes.append([2.04,"swing"])
	notes.append([CONTACT,"mitt0"])
	notes.append([2.29,"exhale"])
	notes.append([2.47,"step"])
	if style==PUSH:notes.append([2.66,"hop"])
	notes.append([2.78,"step"])
	notes.append([3.15,"hop"])
	return notes

# Paired bounds in the Rocky drill use the same gravity as live footwork.
func bound_height(t):
	var elapsed=clampf(t-.35 if t<2. else t-2.85,0.,.30)
	return .5*RockyMotion.GRAVITY*elapsed*(.30-elapsed)

func ankle(i,k,t):
	var side=1. if not k else -1.
	if i:
		var enter=smoothstep(.35,.65,t)
		var leave=smoothstep(2.85,3.15,t)
		var lift=bound_height(t)
		var at=1.083-.422*enter+.425*leave+side*.065+.43*lift
		# The two rest ankles sit at different heights over the long toes.
		var base=Vector3(at,(.188 if not k else .156)+lift,-side*.177)
		if style==PUSH and t>=1.90 and t<=2.66:
			var leg=track(HOCK,t)
			var curl=pulse(t,1.90,2.038,2.51,2.66)
			var aim=pulse(t,2.13,CONTACT,2.33,2.42)
			var x=lerpf(hips(1,t).x+leg.x,hips(0,t).x+.395,aim)
			base=base.lerp(Vector3(x,leg.y,-side*(.167-.092*aim)),curl)
		return base
	# Shiho catches the shove on the rear foot and brings the lead foot back.
	var entry=smoothstep(.17,.61,t) if k else smoothstep(.56,1.08,t)
	var away=smoothstep(2.44,2.84,t) if k else smoothstep(2.19,2.56,t)
	var recover=smoothstep(3.00,3.43,t) if k else smoothstep(3.33,3.72,t)
	var rise=.061*sin(PI*entry)+.09*sin(PI*away)+.047*sin(PI*recover)
	return Vector3(-.94-.223*side+.508*entry-.617*away+.109*recover,.122+rise,.184*side)

# Bow the tail sideways as the hip moves over the planted tip. A quadratic
# arc avoids buckling a nearly straight chain when its ends get closer.
# Find the curvature by length, then sample at each bone's own arc distance.
func support_arc(pos,lengths,end,hold):
	var start=pos[0]
	var span=end-start
	var side=span.cross(UP).normalized()
	var size=0.
	for length in lengths:size+=length
	var lo=0.
	var hi=2.
	var shape=[]
	var distance=[]
	for iteration in 13:
		var q=(lo+hi)*.5
		var bow=Vector3(-.57*span.x,.99*span.y,-.57*span.z)*minf(q,1.)+side*2.15*maxf(0.,q-1.)
		shape=[start]
		distance=[0.]
		for j in range(1,21):
			var u=j/20.
			var point=start+span*u+bow*(u*(1.-u))
			distance.append(distance[-1]+point.distance_to(shape[-1]))
			shape.append(point)
		if distance[-1]>size:hi=q
		else:lo=q
	var at=0.
	var n=1
	for j in range(1,21):
		at+=lengths[j-1]*distance[-1]/size
		while n<20 and distance[n]<at:n+=1
		var s=inverse_lerp(distance[n-1],distance[n],at)
		pos[j]=pos[j].lerp(shape[n-1].lerp(shape[n],s),hold)

func tail(d,shift,t,load_weight=-1.,pivot_point=Vector3.ZERO,counterweight=Vector3.ZERO):
	var rig=d.rig
	var hold=pulse(t,1.73,1.988,2.50,2.815) if style==PUSH else 0.
	if load_weight>=0.:hold=load_weight
	else:pivot_point=Vector3(1.492,.062,.0)-d.actor.position
	var old=[]
	var pos=[]
	var lengths=[]
	for j in range(93,114):
		var raw=rig.get_bone_pose_position(j)
		var u=(j-93)/20.
		var p=raw+shift*(1.-.85*u)+counterweight*u*u
		p.z+=.061*u*u*sin(5.*t-3.1*u)
		p.y=maxf(.062,p.y-.062*hold*sin(u*PI))
		if j>93:lengths.append(raw.distance_to(old[-1]))
		old.append(raw)
		pos.append(p)
	if hold>0.:support_arc(pos,lengths,pivot_point,hold)
	var point=pos[0]
	rig.set_bone_pose_position(93,point)
	for j in 20:
		var v=(pos[j+1]-pos[j]).normalized()*lengths[j]
		if point.y+v.y<.062:
			var rise=.062-point.y
			v=v.slide(UP).normalized()*sqrt(maxf(0.,lengths[j]*lengths[j]-rise*rise))+UP*rise
		point+=v
		var delta=Quaternion((old[j+1]-old[j]).normalized(),v.normalized())
		var frame=rig.get_bone_pose(94+j)
		rig.set_bone_pose(94+j,Transform3D(Basis(delta)*frame.basis,point))

func body(d,t):
	var i=d.id
	var rig=d.rig
	var w=pulse(t,0.,.31,3.58,LENGTH)
	var h=hips(i,t)
	var hip=rig.get_bone_pose_position(d.hip)
	d.actor.rotation.y=0.
	d.actor.position=Vector3(h.x-hip.x,0.,-hip.z)*w
	var shift=UP*(h.y-hip.y)*w
	var swivel=.104*sin(7.*t+.9*i)*pulse(t,.45,.82,1.8,2.18)
	var top=d.pivot(hip,Basis(UP,swivel)*Basis(Vector3.BACK,h.z*w))
	top.origin+=shift
	var head=rig.get_bone_pose_position(d.skull)
	var nod=d.pivot(head-UP*.112,Basis(Vector3.BACK,-h.z*w*.73))
	d.move_bones(d.torso_bones,top)
	d.move_bones(d.head_bones,top*nod)
	for k in 2:
		d.move_bones(d.left_arm if k else d.right_arm,top)
		d.hands[k].transform=top*d.hands[k].transform
		var j=69+12*k if i else 3+6*k
		var goal=ankle(i,k,t)-d.actor.position
		goal=rig.get_bone_pose_position(j+2).lerp(goal,w)
		var up=pulse(t,1.904,2.112,2.45,2.66) if i and style==PUSH else 0.
		var pole=Vector3(d.facing*.63,up*.86-.05,d.facing*(.15 if not k else -.15))
		d.steps.align(j,rig.get_bone_pose_position(j)+shift,goal,pole,w*(.73+.26*up))
		if up>0.:
			var turn=Basis(Vector3.BACK,track(HOCK,t).z)
			d.move_bones(range(j+2,j+12),d.pivot(rig.get_bone_pose_position(j+2),turn))
	rig.set_bone_pose_position(d.hip,hip+shift)
	if i:tail(d,shift,t,-1.,Vector3.ZERO,UP*bound_height(t))

func hands(d,foe,layer,t):
	var i=d.id
	var w=pulse(t,0.,.29,3.56,LENGTH)
	for k in 2:
		var side=d.facing*(1. if not k else -1.)
		var own=d.rig.get_bone_pose_position(layer.shoulder(d,k))
		var other=foe.rig.get_bone_pose_position(layer.shoulder(foe,1-k))+foe.actor.position-d.actor.position
		var pole=Vector3(-d.facing*.44,-.86,side*.71)
		var goal=own
		if i:
			# One paw tests the high guard. The other hooks outside it,
			# then both stay on the upper arms through the push.
			var lag=.125 if not k else 0.
			var reach=pulse(t,.405+lag,.826+lag,2.19+lag,2.67+lag)
			var post=RockyMotion.grip_offset(k,t-.545)
			var drop=.391+.052*sin(6.7*t+.82*k)
			var rest=own+Vector3(-.283,-drop,side*.061)
			var shield_clear=pulse(t,1.81,1.975,2.095,2.2) if style==PUSH else 0.
			var hold=other+post+Vector3(.012,.036,side*(.112+.059*shield_clear))
			goal=rest.lerp(hold,reach)
			pole.y+=.75*reach
			d.arms.extra_roll[k]=(.37+.39*reach-1.6*post.y)*w
		else:
			var cover=pulse(t,.54,.88,2.31,2.72)
			var shield=pulse(t,1.87,2.138,2.33,2.61) if style==PUSH else 0.
			goal=own+Vector3(.239-.077*cover,.113+.068*cover-.285*shield,side*(.063-.084*cover))
			pole.z-=side*.58*shield
		layer.place_hand(d,k,goal,pole,w)
