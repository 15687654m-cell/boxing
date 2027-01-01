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

# Jill 12:50.10–12:51.40. A low lead straight followed by a short
# opposite-hand body shot. The other glove comes down to cover the ribs.
const BODY_SHOT = [
	[-.36, Vector3(.21,-.92,.26), Vector3(.70,.65,-.23), .06],
	[-.25, Vector3(.14,-.94,.39), Vector3(.88,.34,-.24), .21],
	[-.15, Vector3(.28,-.72,.59), Vector3(.95,.01,-.32), .33],
	[-.08, Vector3(.72,-.44,.55), Vector3(.96,-.11,-.26), .09],
	[.00,  Vector3(.94,-.19,.25), Vector3(.94,-.14,-.26), -.17],
	[.10,  Vector3(.70,-.60,.37), Vector3(.93,-.04,-.30), -.07],
	[.23,  Vector3(.13,-.97,.24), Vector3(.88,.10,-.33), .26],
	[.34,  Vector3(.10,-.95,.22), Vector3(.76,.55,-.25), .15],
	[.44,  Vector3(.19,-.93,.16), Vector3(.61,.72,-.24), .01]
]
# Clash 01:07.27–01:08.35. The second paw reaches across to the
# opponent's guard, then stays up a fraction longer than the striking paw.
const FRAME_PAW = [
	[-.36, Vector3(.09,-.95,.22), Vector3(.93,-.24,-.15), .22],
	[-.26, Vector3(.22,-.91,.31), Vector3(.96,.18,-.21), .21],
	[-.14, Vector3(.38,-.69,.55), Vector3(.78,.60,-.21), .31],
	[-.07, Vector3(.55,-.55,.55), Vector3(.69,.71,-.25), .28],
	[.02,  Vector3(.61,-.48,.57), Vector3(.71,.64,-.34), .18],
	[.16,  Vector3(.60,-.51,.49), Vector3(.82,.52,-.30), .27],
	[.27,  Vector3(.34,-.81,.39), Vector3(.93,.27,-.23), .37],
	[.44,  Vector3(.08,-.97,.25), Vector3(.93,-.25,-.16), .24]
]

# Relative to the punch marker. Translation is forward, down, lateral
# in metres. Rotation is roll, yaw and forward pitch in radians. Signs
# of the lateral shift, roll and yaw follow the attacking shoulder.
# Jill 06:30–06:36, a split step, lead foot plant and an upright return.
const STEP_IN = [
	[-.54, Vector3(0.,0.,0.), Vector3(0.,0.,0.)],
	[-.39, Vector3(-.041,-.015,.028), Vector3(.042,.146,-.075)],
	[-.27, Vector3(-.025,.034,.052), Vector3(.074,.21,.019)],
	[-.15, Vector3(.071,.061,.014), Vector3(.025,-.112,.105)],
	[-.05, Vector3(.086,.033,-.015), Vector3(-.031,-.256,.069)],
	[.00,  Vector3(.085,.028,-.021), Vector3(-.038,-.27,.065)],
	[.14,  Vector3(.039,.015,-.037), Vector3(-.063,-.117,.021)],
	[.30,  Vector3(-.061,-.028,-.074), Vector3(-.104,.137,-.09)],
	[.43,  Vector3(-.027,.007,-.039), Vector3(-.066,.071,-.033)],
	[.52,  Vector3(0.,0.,0.), Vector3(0.,0.,0.)]
]
# Jill 12:50.10, 12:50.74 and 12:51.14, lowering the centre of mass,
# shoulder rotation and a delayed return after a change of level.
const LOW_TURN = [
	[-.54, Vector3(0.,0.,0.), Vector3(0.,0.,0.)],
	[-.37, Vector3(-.026,.018,.023), Vector3(.076,.124,.022)],
	[-.24, Vector3(-.035,.068,.073), Vector3(.134,.31,.095)],
	[-.13, Vector3(.049,.096,.033), Vector3(.094,.049,.156)],
	[.00,  Vector3(.085,.075,-.022), Vector3(-.049,-.34,.138)],
	[.13,  Vector3(.062,.066,-.045), Vector3(-.11,-.234,.107)],
	[.23,  Vector3(.015,.051,-.063), Vector3(-.14,-.09,.064)],
	[.38,  Vector3(-.034,.021,-.039), Vector3(-.08,.14,-.02)],
	[.52,  Vector3(0.,0.,0.), Vector3(0.,0.,0.)]
]
# Clash 01:07.7–01:08.6 and 01:22–01:24. The trunk straightens before
# the forepaws reach. The pelvis comes back first on the way out.
const REAR_UP = [
	[-.54, Vector3(0.,0.,0.), Vector3(0.,0.,0.)],
	[-.44, Vector3(-.068,.053,.009), Vector3(.02,.047,.088)],
	[-.32, Vector3(-.012,-.018,.017), Vector3(.044,.094,-.095)],
	[-.19, Vector3(.044,.018,.022), Vector3(.039,.068,-.099)],
	[-.11, Vector3(.072,-.021,.011), Vector3(.018,-.024,.019)],
	[.00,  Vector3(.086,-.041,-.012), Vector3(-.02,-.14,.073)],
	[.13,  Vector3(.057,-.039,-.026), Vector3(-.022,-.075,.07)],
	[.22,  Vector3(-.022,.028,-.034), Vector3(-.043,.044,.032)],
	[.33,  Vector3(-.097,-.018,-.023), Vector3(-.037,.091,-.13)],
	[.44,  Vector3(-.061,.026,-.009), Vector3(-.008,.032,-.06)],
	[.52,  Vector3(0.,0.,0.), Vector3(0.,0.,0.)]
]

static func torso(i,kind,t):
	var keys=REAR_UP if i else (LOW_TURN if kind=="body" else STEP_IN)
	for j in range(1,keys.size()):
		if t>keys[j][0]:continue
		var a=keys[j-1]
		var b=keys[j]
		var w=smoothstep(a[0],b[0],t)
		return [a[1].lerp(b[1],w),a[2].lerp(b[2],w)]
	return [Vector3.ZERO,Vector3.ZERO]

# Plan one takeoff per approach, with room for both feet to land before
# a punch. Only allow the hop away after the last contact of a series.
static func jump(cues,t,duration):
	if cues.is_empty():return Vector2.ZERO
	var first=cues[0]
	var last=cues[-1]
	if first[2]==1 and first[0]>=.62:
		var air=.246 if first[4] in ["jab","cross"] else .214
		var elapsed=t-first[0]+.417
		if elapsed>=-.083 and elapsed<=air+.070:return Vector2(elapsed,air)
	if (last[2]==1 or last[1]=="miss") and duration-last[0]>.524:
		var elapsed=t-last[0]-.219
		if elapsed>=-.067 and elapsed<=.268:return Vector2(elapsed,.204)
	return Vector2.ZERO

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
	if not active and d.id==0:
		if event[4]=="body":
			var cover=smoothstep(-.30,-.10,dt)*(1.-smoothstep(.15,.43,dt))
			return pose(d,k,Vector3(.11,-.94,.23+.14*cover),Vector3(.49+.24*cover,.82-.46*cover,-.24),.21*cover)
		# The rear glove covers the cheek. The returning lead clears the cross.
		var open=smoothstep(-.19,.04,dt)*(1.-smoothstep(.10,.30,dt))
		if k==1:
			return pose(d,k,Vector3(.23,-.94,.23),Vector3(.62,.73-.31*open,-.24),.12*open)
		return pose(d,k,Vector3(.19,-.94,.22),Vector3(.41,.89,-.21),-.13*open)
	var keys=REACH if d.id==1 else STRAIGHT
	if d.id and not active:keys=FRAME_PAW
	if not d.id and event[4]=="body":keys=BODY_SHOT
	var upper=d.arms.curve(keys,dt,1)
	var fore=d.arms.curve(keys,dt,2)
	var twist=keys[0][3]
	for n in range(1,keys.size()):
		var end=keys[n]
		twist=lerpf(keys[n-1][3],end[3],smoothstep(keys[n-1][0],end[0],dt))
		if dt<=end[0]:break
	return pose(d,k,upper,fore,twist)
