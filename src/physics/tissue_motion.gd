@tool
extends RefCounted
## Spring masses in the frame of the rib cage (metres, seconds).
## Two layers on each side share a deep support. The fifth mass drives the abdomen.
## Acceleration is measured at each attachment in world space so turning around
## the spine drives the left and right sides differently.
const REST = [
	Vector3(-.088,.236,.088), Vector3(.088,.236,.088),
	Vector3(-.144,.219,.153), Vector3(.144,.219,.153),
	Vector3(0.,.099,.089)
]
const STIFFNESS = [Vector3(340,262,360),Vector3(260,207,300),Vector3(802,615,845)]
const DRAG = [Vector3(13,9.8,14),Vector3(10,7.3,11),Vector3(20,18,23)]
const MASS_GAIN = [Vector3(.34,.62,.30),Vector3(.48,.84,.41),Vector3(.24,.32,.28)]
const LIMIT = [Vector3(.027,.043,.026),Vector3(.037,.058,.034),Vector3(.011,.016,.014)]
const PAIR = [[0,2,298.,5.3],[1,3,298.,5.3],[0,1,77.,1.9],[2,3,31.,.85],[0,4,36.,1.],[1,4,36.,1.]]
var offset: Array[Vector3]=[]
var velocity: Array[Vector3]=[]
var drive: Array[Vector3]=[]
var acceleration: Array[Vector3]=[]
var speed: Array[Vector3]=[]
var previous: Array[Vector3]=[]
# Filter the support’s vertical acceleration separately. A short landing
# excites the surface, then the deep spring draws it through equilibrium.
var lift := Vector2.ZERO
var initialized=false
var prior=Transform3D.IDENTITY
# The inner supports also drive the padded hit volumes, independently of
# the spectator's visual setting. This preserves identical scoring at 0–200%.
var support=[Vector3.ZERO,Vector3.ZERO]
var support_v=[Vector3.ZERO,Vector3.ZERO]

func _init():
	for array in [offset,velocity,drive,acceleration,speed,previous]:
		array.resize(REST.size())
	reset()

func reset():
	initialized=false
	lift = Vector2.ZERO
	for array in [offset,velocity,drive,acceleration,speed,previous,support,support_v]:
		array.fill(Vector3.ZERO)

func tick_support(dt,upper,chains):
	var prev=support.duplicate()
	var count=maxi(1,ceili(dt*120.))
	var h=dt/count
	for j in 2:
		var target=(upper*.77+chains[j+1]*.34).limit_length(.018)
		for step in count:
			var a=(target-support[j])*912.-support_v[j]*36.+(prev[1-j]-support[j])*86.
			support_v[j]=(support_v[j]+a*h).limit_length(.53)
			support[j]=(support[j]+support_v[j]*h).limit_length(.018)

func strike(p:Vector3,inward:Vector3,strength:float):
	# A glove first compresses the side it touches. The support and links
	# below transmit the impulse and pull the surface back past equilibrium.
	var hit=clampf(strength,0.,1.5)
	if hit<=0. or not p.is_finite():return
	var high=smoothstep(.113,.220,p.y)*(1.-smoothstep(.342,.462,p.y))
	var along=clampf(inward.x,-.82,.82)
	var lift=clampf((.254-p.y)*5.6+inward.y*.39,-.68,.68)
	var kick=Vector3(along*.43,lift*1.22,-.78-.18*absf(inward.z))*hit
	for side in 2:
		var dx=absf(p.x-REST[side].x)
		var weight=high*(1.-smoothstep(.02,.211,dx))
		velocity[side]=(velocity[side]+kick*weight*.68).limit_length(1.18)
		velocity[side+2]=(velocity[side+2]+kick*weight).limit_length(1.52)
	var low=1.-smoothstep(.115,.257,p.y)
	velocity[4]=(velocity[4]+kick*low*.70).limit_length(.82)

func advance(dt:float,frame:Transform3D,upper:Vector3,chains:Array):
	if dt<=.000001:return
	frame=frame.orthonormalized()
	if initialized and (dt>.22 or frame.origin.distance_to(prior.origin)>.52 or frame.basis.z.dot(prior.basis.z)<.34):
		reset()
	tick_support(dt,upper,chains)
	var local=frame.basis.transposed()
	var gravity=(local*Vector3.DOWN-Vector3.DOWN)*2.65
	var blend=1.-exp(-29.*dt)
	for i in REST.size():
		var at=frame*REST[i]
		var measured=Vector3.ZERO
		if initialized:
			var filtered=speed[i].lerp((at-previous[i])/dt,blend)
			measured=(local*((filtered-speed[i])/dt)).limit_length(37.)
			speed[i]=filtered
		previous[i]=at
		var chain=chains[3] if i==4 else chains[(i%2)+1]
		var base=chain*.28 if i==4 else support[i%2]*.32+chain*.14
		var layer=i>>1
		drive[i]=base*STIFFNESS[layer]+(gravity-measured)*MASS_GAIN[layer]
		if layer == 0:
			lift[i] = lerpf(lift[i],measured.y,1.-exp(-16.*dt))
		elif layer == 1:
			# Retain the short high-frequency component of a foot plant.
			# No timed wobble when stationary, paused or repositioned.
			drive[i].y -= clampf(measured.y-lift[i-2],-13.,13.)*.24
	initialized=true
	prior=frame
	var steps=maxi(1,ceili(dt*240.))
	var h=dt/steps
	for step in steps:
		for i in REST.size():
			var layer=i>>1
			acceleration[i]=drive[i]-offset[i]*STIFFNESS[layer]-velocity[i]*DRAG[layer]
		# Accumulate equal and opposite forces before moving either endpoint.
		for link in PAIR:
			var a=link[0]
			var b=link[1]
			var pull=(offset[b]-offset[a])*link[2]+(velocity[b]-velocity[a])*link[3]
			acceleration[a]+=pull
			acceleration[b]-=pull
		for i in REST.size():
			var limit=LIMIT[i>>1]
			var v=(velocity[i]+acceleration[i]*h).limit_length(1.32)
			var pos=offset[i]+v*h
			var scaled=pos/limit
			if scaled.length_squared()>1.:
				pos=scaled.normalized()*limit
				var n=(scaled/limit).normalized()
				v-=n*maxf(0.,n.dot(v))
			velocity[i]=v
			offset[i]=pos

func displacement(index:int,gain:float)->Vector3:
	# Leave reserve at the high end of the slider without stretching straps.
	var bounds=LIMIT[index>>1]*1.18
	# Compress near the stop instead of normalizing a saturated vector
	# twice. Moving the slider up must never reduce the displacement.
	var radius: float = (offset[index]/bounds).length()
	var response := clampf(gain,0.,2.)
	if radius*response > .72:
		response = (.72+.28*tanh((radius*response-.72)/.28))/radius
	return offset[index]*response
