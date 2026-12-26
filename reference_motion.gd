extends RefCounted
## Hand-keyed from the side views. Axes are forward, up and out from
## the working shoulder. Times in the attack tracks are relative to impact.
## The last number is an extra twist around the elbow-to-knuckle axis.

# Jill vs Kyle, 04:10.46–04:11.71. The lead glove dips as the knee bends,
# then turns over late. On the way back the elbow drops before the wrist.
const STRAIGHT = [
	[-.34, Vector3(.18,-.96,.21), Vector3(.56,.78,-.29), .10],
	[-.21, Vector3(.26,-.92,.28), Vector3(.78,.54,-.27), .16],
	[-.13, Vector3(.61,-.69,.39), Vector3(.93,.31,-.23), .22],
	[-.065,Vector3(.91,-.28,.30), Vector3(.97,.16,-.18), -.09],
	[.00,  Vector3(.99,-.03,.12), Vector3(.99,.06,-.12), -.16],
	[.10,  Vector3(.88,-.39,.26), Vector3(.96,.04,-.23), -.12],
	[.19,  Vector3(.48,-.85,.22), Vector3(.87,.41,-.27), .14],
	[.30,  Vector3(.19,-.97,.16), Vector3(.62,.73,-.28), .08],
	[.44,  Vector3(.14,-.98,.16), Vector3(.48,.83,-.25), .00]
]
# Clash of the Titan, 01:30.90–01:32.28 and 01:52–01:54.
# Both paws scoop up. The second paw bends and lingers as the first retracts.
const REACH = [
	[-.36, Vector3(.10,-.97,.23), Vector3(.91,-.36,-.17), .26],
	[-.25, Vector3(.18,-.94,.30), Vector3(.98,-.05,-.18), .20],
	[-.16, Vector3(.42,-.80,.43), Vector3(.86,.47,-.19), .14],
	[-.07, Vector3(.83,-.23,.50), Vector3(.80,.51,-.28), .38],
	[.00,  Vector3(.94,.16,.29), Vector3(.93,.27,-.23), .44],
	[.12,  Vector3(.79,.18,.58), Vector3(.89,.30,-.36), .32],
	[.21,  Vector3(.54,-.50,.68), Vector3(.83,.43,-.35), .24],
	[.35,  Vector3(.23,-.93,.32), Vector3(.97,.14,-.22), .18],
	[.44,  Vector3(.15,-.96,.23), Vector3(.97,-.16,-.16), .22]
]

static func pose(d, k, upper, fore, twist):
	var axes=Vector3(d.facing,1.,d.facing*(-1. if k else 1.))
	return [upper.normalized()*axes,fore.normalized()*axes,twist]

static func guard(d, k, rhythm):
	# A small time lag in the wrists keeps the two hands from bouncing in sync.
	var lead=1. if k else 0.
	var cycle=rhythm*2.-.42*lead
	var shift=sin(rhythm+.9*k)
	if d.id==0:
		var spring=cos(cycle-.45)
		var upper=Vector3(.13+.14*lead+.061*shift,-.97,.18+.043*spring)
		var fore=Vector3(.51+.15*lead+.09*spring,.83-.105*lead-.083*spring,-.26+.054*shift)
		return pose(d,k,upper,fore,.095*shift-.08*lead)
	# Relax the paws below the chest between exchanges. Keep the two
	# gloves staggered so the inner edges clear each other and the muzzle.
	var sway=cos(cycle*.5)
	var scoop=.21*sin(cycle-.6)+.12*shift
	return pose(d,k,Vector3(.06+.13*lead+.07*sway,-.98,.20+.05*shift),
		Vector3(.91,-.39+.15*lead+scoop,-.16+.06*sway),.23+.14*sway)

static func strike(d, k, event, dt):
	var active=(event[5]>0.)==(k==1)
	if not active:
		if d.id==0:
			# The rear glove covers the cheek. The returning lead clears the cross.
			var open=smoothstep(-.19,.04,dt)*(1.-smoothstep(.10,.30,dt))
			if k==1:
				return pose(d,k,Vector3(.23,-.94,.23),Vector3(.62,.73-.31*open,-.24),.12*open)
			return pose(d,k,Vector3(.19,-.94,.22),Vector3(.41,.89,-.21),-.13*open)
		var raise_paw=smoothstep(-.29,-.055,dt)*(1.-smoothstep(.14,.41,dt))
		return pose(d,k,Vector3(.18+.34*raise_paw,-.91+.48*raise_paw,.27+.19*raise_paw),
			Vector3(.91-.23*raise_paw,-.12+.85*raise_paw,-.18),.28*raise_paw)
	var keys=REACH if d.id==1 else STRAIGHT
	var upper=d.arms.curve(keys,dt,1)
	var fore=d.arms.curve(keys,dt,2)
	var twist=keys[0][3]
	for n in range(1,keys.size()):
		var end=keys[n]
		twist=lerpf(keys[n-1][3],end[3],smoothstep(keys[n-1][0],end[0],dt))
		if dt<=end[0]:break
	return pose(d,k,upper,fore,twist)
