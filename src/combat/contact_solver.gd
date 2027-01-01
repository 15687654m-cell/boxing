extends RefCounted
## Analytic hit volumes in Formation space. Both animated skeletons are sampled
## together, after retargeting/active-ragdoll offsets and before the skin update.
signal contact_resolved(result: String, region: int)

const HEAD=0
const BODY=1
const LOWER=2
const GUARD=3
const STRIKE=4
const TOUCH=.009
const PAD=.004

class Zone:
	var a:Vector3
	var b:Vector3
	var r:float
	var kind:int
	var skin_bone:int
	func _init(start:Vector3,end:Vector3,radius:float,region:int,bone_index:int=-1):
		a=start
		b=end
		r=radius
		kind=region
		skin_bone=bone_index
	func closest(p:Vector3)->Vector3:
		if a==b:return a
		return Geometry3D.get_closest_point_to_segment(p,a,b)
	func gap(p:Vector3,radius:float)->float:
		return p.distance_to(closest(p))-r-radius

class Arm:
	var owner:int
	var side:int
	var shoulder:Vector3
	var elbow:Vector3
	var hand:Vector3
	var axis:Vector3
	var start_e:Vector3
	var start_h:Vector3
	var length_a:float
	var length_b:float
	var profile:RefCounted
	var reach:float
	var mobility:float
	var outside:Zone
	var upper:Zone
	var lower:Zone
	var glove:Zone
	var strap:Zone
	var force=0.
	func _init(d,k):
		owner=d.id
		side=k
		var j=12+k*42 if owner else 6+k*6
		var actor_transform=d.actor.transform
		shoulder=actor_transform*d.rig.get_bone_pose_position(j)
		elbow=actor_transform*d.rig.get_bone_pose_position(j+(1 if owner else 2))
		hand=actor_transform*d.hands[k].position
		start_h=hand
		start_e=elbow
		length_a=elbow.distance_to(shoulder)
		length_b=hand.distance_to(elbow)
		reach=maxf(hand.distance_to(shoulder),d.arms.length_a+d.arms.length_b)
		profile=d.arms
		mobility=1.
		outside=Zone.new(shoulder,elbow,.046,GUARD)
		upper=Zone.new(shoulder,elbow,.054 if owner else .049,GUARD)
		lower=Zone.new(elbow,hand,.043 if owner else .039,GUARD)
		glove=Zone.new(hand,hand,profile.pad_radius,STRIKE)
		strap=Zone.new(hand,hand,profile.band_radius,GUARD)
		refresh()
	func refresh():
		axis=(hand-elbow).normalized()
		upper.b=elbow
		outside.a=shoulder.lerp(elbow,.65)
		outside.b=elbow
		lower.a=elbow
		lower.b=hand+axis*profile.fore_end
		glove.a=hand+axis*profile.front
		glove.b=hand+axis*profile.rear
		strap.a=hand+axis*profile.band_front
		strap.b=hand+axis*profile.band_rear
	func fit():
		# Soft length limits avoid straightening a bent elbow or stretching a wrist.
		var dir=hand-shoulder
		if dir.length_squared()>reach*reach:hand=shoulder+dir.normalized()*reach
		var delta=elbow-shoulder
		elbow-=delta.normalized()*(delta.length()-length_a)*.61
		delta=elbow-hand
		elbow-=delta.normalized()*(delta.length()-length_b)*.58
		refresh()

var core=[[],[]]
var arms=[]
var previous=[[],[]]
var history=[]
var game
var pending=[]
var last={}
var serial=0
var trace=false
var viewer
var now=0.
var split=0.
var shifts=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var elbow_shifts=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]

func _init(bout):
	game=bout

func reset():
	pending.clear()
	last.clear()
	serial=0
	previous=[[],[]]
	history.clear()
	arms.clear()
	core=[[],[]]
	shifts.fill(Vector3.ZERO)
	elbow_shifts.fill(Vector3.ZERO)
	split=0.

func sample(d):
	var out=[]
	var pose=d.actor.transform
	var sk=d.rig
	var head=pose*sk.get_bone_pose(d.skull)
	var hip=pose*sk.get_bone_pose_position(d.hip)
	if d.id:
		# The long muzzle needs its own rounded tip, separate from the skull.
		var nose=pose*sk.get_bone_pose_position(45)
		var jaw=head*Vector3(0,.026,.076)
		out.append(Zone.new(jaw,jaw,.106,HEAD,28))
		out.append(Zone.new(jaw.lerp(nose,.27),nose.lerp(jaw,.16),.065,HEAD,28))
		var low=pose*sk.get_bone_pose_position(6)
		var chest=pose*sk.get_bone_pose_position(9)
		var neck=pose*sk.get_bone_pose_position(26)
		out.append(Zone.new(chest,neck,.123,BODY,9))
		out.append(Zone.new(low,chest,.152,BODY,6))
		out.append(Zone.new(hip,low,.174,LOWER,3))
	else:
		var skull=head*Vector3(0,.015,0)
		var chin=head*Vector3(0,-.071,.03)
		out.append(Zone.new(skull,skull,.108,HEAD,2))
		out.append(Zone.new(head*Vector3(0,-.02,.022),chin,.075,HEAD,2))
		var frame=(pose*sk.get_bone_pose(1)).orthonormalized()
		out.append(Zone.new(frame*Vector3(0,.13,.01),frame*Vector3(0,.38,.01),.11,BODY,1))
		for s in 2:
			var p=frame*(Vector3(-.097 if s==0 else .097,.235,.106)+game.secondary.tissue.support[s])
			out.append(Zone.new(p,p+frame.basis.y*.033,.099,BODY,1))
		out.append(Zone.new(hip,frame*Vector3(0,.09,0),.132,LOWER,0))
	for k in 2:
		var j=69+12*k if d.id else 3+6*k
		var top=pose*sk.get_bone_pose_position(j)
		var knee=pose*sk.get_bone_pose_position(j+1)
		var foot=pose*sk.get_bone_pose(j+2)
		var toe=pose*sk.get_bone_pose_position(j+4) if d.id else foot*Vector3(0,-.072,.107)
		out.append(Zone.new(top,knee,.089 if d.id else .081,LOWER,j))
		out.append(Zone.new(knee,foot.origin,.054,LOWER,j+1))
		out.append(Zone.new(foot.origin.lerp(toe,.50),toe,.057,LOWER,j+2))
	core[d.id]=out

static func offset(a:Zone,b:Zone)->Vector3:
	if a.a==a.b:return a.a-b.closest(a.a)
	if b.a==b.b:return a.closest(b.a)-b.a
	# Compare the relative angle, not an absolute determinant. Short glove
	# and chest capsules must give the same distance in both argument orders.
	var u=a.b-a.a
	var v=b.b-b.a
	var w=a.a-b.a
	var aa=u.dot(u)
	var bb=u.dot(v)
	var cc=v.dot(v)
	var dd=u.dot(w)
	var ee=v.dot(w)
	var det=aa*cc-bb*bb
	var s=clampf((bb*ee-cc*dd)/det,0.,1.) if det>aa*cc*1.e-6 else 0.
	var t=(bb*s+ee)/cc
	if t<0.:
		t=0.
		s=clampf(-dd/aa,0.,1.)
	elif t>1.:
		t=1.
		s=clampf((bb-dd)/aa,0.,1.)
	return w+u*s-v*t

func separate(dt:float):
	# A horizontal constraint for the two bodies. Do not lift or roll a grounded actor.
	var need=0.
	var away=game.phase=="break"
	if not away and (core[0][0].a.distance_squared_to(core[1][0].a)<1.9 or game.phase=="clinch"):
		for a:Zone in core[0]:
			for b:Zone in core[1]:
				var r=a.r+b.r+PAD
				if absf(a.a.y-b.a.y)>r+.92:continue
				var dv=offset(a,b)
				var lateral=dv.y*dv.y+dv.z*dv.z
				if lateral<r*r and dv.x<.025 and -dv.x<r:
					need=maxf(need,sqrt(r*r-lateral)+dv.x)
	split=clampf(maxf(need,split-dt*.62),0.,.26)
	if split<.00001:return
	var part=.50
	if game.dynamics[0].falling:part=0.
	if game.dynamics[1].falling:part=1.
	for i in 2:
		var d=game.dynamics[i]
		var dx=Vector3.RIGHT*split*(float(i)-part)
		if dx.length_squared()<.0000001:continue
		d.actor.position+=dx
		for z:Zone in core[i]:
			z.a+=dx
			z.b+=dx

func queue_strike(event):
	pending.append(event)

func planned():
	if game.phase=="clinch":
		return game.motion_layer.clinch.planned()
	if game.phase!="live":return []
	var closest=.29
	var ev=[]
	for e in game.moves.events:
		if e[1] not in ["hit","guard","miss"]:continue
		var interval=absf(e[0]-game.clip_time)
		if interval<closest:
			ev=e
			closest=interval
	return game.series.punch(ev) if game.series.striking and not ev.is_empty() else ev

func guide(ev):
	# Retarget existing punches to the new silhouettes, within anatomical reach.
	# This steers the animation only. Scoring uses the final contacts below.
	if ev.is_empty() or ev[1]=="miss":return
	# A high punch tracks the original line, not the ducking target.
	if game.moves.duck:return
	if game.moves.ribs:
		var action=game.moves
		action.guide_ribs(self,arms[2*action.attacker+action.hand],game.clip_time-action.impact)
		return
	var t=game.phase_time if game.phase=="clinch" else game.clip_time
	var amount=1.-smoothstep(.032,.225,absf(t-ev[0]))
	if amount<=0.:return
	var who=int(ev[2])
	var arm:Arm=arms[2*who+int(ev[5]>0)]
	var other=1-who
	var fist=arm.glove.a
	var target:Zone
	var score=INF
	var defend=ev[1]=="guard"
	var inside=game.phase=="clinch"
	var kind=BODY if ev[4]=="body" else HEAD
	var possible=core[other] if not defend else [arms[2*other].glove,arms[2*other+1].glove]
	for z:Zone in possible:
		if not defend and z.kind!=kind:continue
		var gap=z.gap(fist,arm.glove.r)
		if gap<score:
			score=gap
			target=z
	if inside:
		target=core[other][3 if other or game.motion_layer.lead==1 else 4]
		score=target.gap(fist,arm.glove.r)
	elif game.demo and game.current=="R_Body" and who==1 and kind==BODY and not defend:
		# Aim the opening shot across the guard. On the next beat the
		# opposite hand works the near side from the clinch.
		target=core[other][3]
		score=target.gap(fist,arm.glove.r)
	if not target or score>(.34 if game.series.striking else .179):return
	var center=target.closest(fist)
	var normal=(fist-center).normalized()
	var approach=Vector3(-game.dynamics[who].facing,0,0)
	if inside:
		center=target.a.lerp(target.b,.32)
		var side=game.dynamics[who].facing*(1. if arm.side==0 else -1.)
		normal=Vector3(approach.x,.16,side*.12 if other else .04).normalized()
	elif normal.dot(approach)<.15:normal=(normal+approach*.55).normalized()
	var point=center+normal*(target.r+arm.glove.r-.003)
	var delta=(point-fist).limit_length(.22 if game.series.striking else .118)*amount
	# Protract the shoulder slightly at full extension instead of stretching the wrist.
	var add=minf(.035*amount,maxf(0.,(arm.hand+delta).distance_to(arm.shoulder)-arm.reach))
	if add>.0001:
		var forward=(arm.hand+delta-arm.shoulder).normalized()*add
		var d=game.dynamics[who]
		var j=game.motion_layer.shoulder(d,arm.side)
		arm.shoulder+=forward
		arm.upper.a=arm.shoulder
		arm.elbow+=forward*.55
		d.rig.set_bone_pose_position(j,d.actor.transform.affine_inverse()*arm.shoulder)
	arm.hand+=delta
	arm.elbow+=delta*.38
	arm.force=amount
	arm.fit()
	# In rehearsed combinations the off-hand opens a lane for the incoming shot.
	# A defender who still catches the glove will block it at the contact test.
	if defend or inside:return
	for k in 2:
		var shield:Arm=arms[2*other+k]
		var sign_z=game.dynamics[other].facing*(1. if k==0 else -1.)
		var diff=shield.glove.a-arm.glove.a
		var w=1.-smoothstep(.165,.354,diff.length())
		if w<=0.:continue
		var out=Vector3(0,-.60 if kind==HEAD else .94,sign_z).normalized()
		var move=out*w*amount*(.144 if game.demo else .121)
		shield.hand+=move
		shield.elbow+=move*.39
		shield.refresh()

func shove(a:Zone,b:Zone,fallback:Vector3)->Vector3:
	var d=offset(a,b)
	var radius=a.r+b.r+PAD
	var square=d.length_squared()
	if square>=radius*radius:return Vector3.ZERO
	if square<.000001:return fallback*radius
	var length=sqrt(square)
	return d*((radius-length)/length)

func clear_body(a:Arm):
	if a.mobility<=0.:return
	var f=game.dynamics[a.owner].facing
	var out=Vector3(0.,0.,f*(1. if a.side==0 else -1.))
	for i in 2:
		var own=i==a.owner
		if not own and not close_range:continue
		var forward=Vector3.RIGHT*(f if own else -f)
		for z:Zone in core[i]:
			if z.kind==LOWER and a.hand.y>maxf(z.a.y,z.b.y)+.235 and a.elbow.y>maxf(z.a.y,z.b.y)+.19:continue
			var central=z.closest(a.hand)
			if a.hand.distance_squared_to(central)>pow(.30+z.r,2) and a.elbow.distance_squared_to(z.closest(a.elbow))>pow(.25+z.r,2):continue
			var shift=shove(a.glove,z,forward)
			var strap=shove(a.strap,z,forward)
			if strap.length_squared()>shift.length_squared():shift=strap
			if shift!=Vector3.ZERO:
				a.hand+=shift*a.mobility
				a.refresh()
			var elbow=shove(a.lower,z,out)
			if not own or z.kind!=LOWER:
				var upper=shove(a.outside if own else a.upper,z,out)
				if upper.length_squared()>elbow.length_squared():elbow=upper
			if elbow.length_squared()<.000001:continue
			if own and z.kind!=HEAD and elbow.dot(out)<0.:
				elbow=(elbow.slide(out)+out*elbow.length()).normalized()*elbow.length()
			a.elbow+=elbow.limit_length(.04)*a.mobility
			a.hand+=elbow.limit_length(.035)*.18*a.mobility
			a.refresh()

func clear_arms(a:Arm,b:Arm):
	var own=a.owner==b.owner
	if not own and not close_range:return
	if a.hand.distance_squared_to(b.hand)>.52 and a.elbow.distance_squared_to(b.elbow)>.55:return
	var wa=a.mobility*(1.-a.force*.59)
	var wb=b.mobility*(1.-b.force*.59)
	if wa+wb<.0001:return
	var fallback=Vector3(0,0,game.dynamics[a.owner].facing) if own else Vector3.LEFT
	var move=shove(a.glove,b.glove,fallback)
	for pair in [[a.strap,b.glove],[a.glove,b.strap],[a.strap,b.strap]]:
		var v=shove(pair[0],pair[1],fallback)
		if v.length_squared()>move.length_squared():move=v
	if move!=Vector3.ZERO:
		a.hand+=move*wa/(wa+wb)
		b.hand-=move*wb/(wa+wb)
		a.refresh()
		b.refresh()
	if own and a.hand.distance_squared_to(b.hand)>.28:return
	for k in 2:
		var glove:Arm=b if k else a
		var arm:Arm=a if k else b
		var hit=shove(glove.glove,arm.lower,fallback)
		var touch=shove(glove.glove,arm.upper,fallback)
		if touch.length_squared()>hit.length_squared():hit=touch
		if hit==Vector3.ZERO:continue
		var share=(wb if k else wa)/(wa+wb)
		glove.hand+=hit*share
		arm.elbow-=hit*(1.-share)
		glove.refresh()
		arm.refresh()
	var clash=shove(a.lower,b.lower,fallback)
	for pair in [[a.upper,b.lower],[a.lower,b.upper],[a.upper,b.upper]]:
		var v=shove(pair[0],pair[1],fallback)
		if v.length_squared()>clash.length_squared():clash=v
	if clash!=Vector3.ZERO:
		a.elbow+=clash*wa/(wa+wb)
		b.elbow-=clash*wb/(wa+wb)
		a.refresh()
		b.refresh()

var close_range=false

func commit_arm(a:Arm,index:int,dt:float):
	if a.mobility<=0.:return
	var correction=a.hand-a.start_h
	var bend=a.elbow-a.start_e
	var old:Vector3=shifts[index]
	var old_bend:Vector3=elbow_shifts[index]
	var speed=5.1 if a.force>.1 else 3.2
	if game.clip_time<dt*game.clip_rate+.0003 or game.phase_time<dt+.0001:
		old=Vector3.ZERO
		old_bend=Vector3.ZERO
	
	shifts[index]=old.move_toward(correction.limit_length(.23),speed*dt)
	elbow_shifts[index]=old_bend.move_toward(bend.limit_length(.167),speed*dt)
	a.hand=a.start_h+shifts[index]
	a.elbow=a.start_e+elbow_shifts[index]
	a.refresh()

func write_arm(a:Arm):
	if a.mobility<=0.:return
	var d=game.dynamics[a.owner]
	if (a.hand-a.start_h).length_squared()+(a.elbow-a.start_e).length_squared()<.000000001:return
	var inv=d.actor.transform.affine_inverse()
	d.arms.refit(a.side,inv*a.elbow,inv*a.hand)

func protect(cuffs:bool):
	var largest=0.
	if game.phase=="clinch":
		# A glove pressing into an elbow in a crowded guard has to slide
		# around the bent arm. Split the correction at the elbow and cuff.
		for a:Arm in arms:
			for other:Arm in arms:
				if a==other:continue
				var fix=shove(a.glove,other.lower,Vector3.UP)
				var high=shove(a.glove,other.upper,Vector3.UP)
				if high.length_squared()>fix.length_squared():fix=high
				if fix.length_squared()<.000001:continue
				largest=maxf(largest,fix.length_squared())
				a.hand+=fix*.79
				other.elbow-=fix*.21
				a.refresh()
				other.refresh()
	# Final projection for the knuckles, including the glove cuff.
	for a:Arm in arms:
		if a.mobility<=0.:continue
		for i in 2:
			if i!=a.owner and not close_range:continue
			for z:Zone in core[i]:
				if a.hand.distance_squared_to(z.closest(a.hand))>pow(.20+z.r,2):continue
				var step=shove(a.glove,z,Vector3.UP)
				var cuff=shove(a.strap,z,Vector3.UP) if cuffs else Vector3.ZERO
				if cuff.length_squared()>step.length_squared():step=cuff
				if step==Vector3.ZERO:continue
				largest=maxf(largest,step.length_squared())
				a.hand+=step
				a.refresh()
	for j in 3:
		var a:Arm=arms[j]
		for k in range(j+1,4):
			var b:Arm=arms[k]
			if a.hand.distance_squared_to(b.hand)>.115:continue
			var move=shove(a.glove,b.glove,Vector3.LEFT)
			var m1=shove(a.glove,b.strap,Vector3.LEFT) if cuffs else Vector3.ZERO
			var m2=shove(a.strap,b.glove,Vector3.LEFT) if cuffs else Vector3.ZERO
			if m1.length_squared()>move.length_squared():move=m1
			if m2.length_squared()>move.length_squared():move=m2
			if move==Vector3.ZERO:continue
			largest=maxf(largest,move.length_squared())
			var share=.5 if a.mobility==b.mobility else a.mobility
			if a.mobility>0.:
				a.hand+=move*share
				a.refresh()
			if b.mobility>0.:
				b.hand-=move*(1.-share)
				b.refresh()

	return largest

func elbows(a:Arm):
	# A shoulder is attached to the chest. Constrain the distal upper arm,
	# elbow and forearm, leaving the joint itself inside the shoulder socket.
	if a.mobility<=0.:return
	var outward=game.dynamics[a.owner].facing*(1. if a.side==0 else -1.)
	var side=Vector3(0.,0.,outward)
	for z:Zone in core[a.owner]:
		if z.gap(a.elbow,.225)>.04:continue
		var fix=shove(a.lower,z,side)
		var upper=shove(a.outside,z,side)
		if upper.length_squared()>fix.length_squared():fix=upper
		if fix.length_squared()<=.000001:continue
		if z.kind==BODY and fix.dot(side)<0.:
			fix=side*fix.length()
		a.elbow+=fix.limit_length(.043)
		a.refresh()

func finish_punch(ev,series=false):
	# A bent arm can finish a short inside stroke without extending the shoulder.
	# Follow the surface normal only during the last few centimetres of the swing.
	var now_at=game.phase_time if game.phase=="clinch" else game.clip_time
	var w=1.-smoothstep(.028,.114,absf(now_at-ev[0]))
	if w<=0.:return
	var who=int(ev[2])
	var arm:Arm=arms[2*who+int(ev[5]>0)]
	var nearest=INF
	var delta=Vector3.ZERO
	var region=HEAD if series and ev[4]!="body" else BODY
	for z:Zone in core[1-who]:
		if z.kind!=region:continue
		var diff=offset(arm.glove,z)
		var gap=diff.length()-z.r-arm.glove.r
		if gap<nearest:
			delta=-diff.normalized()*clampf(gap-.002,0.,.062)
			nearest=gap
	if nearest>.088:return
	var goal=arm.hand+delta*w
	if series:
		var extension=clampf(goal.distance_to(arm.shoulder)-arm.reach,0.,.028*w)
		var lean=(goal-arm.shoulder).normalized()*extension
		arm.shoulder+=lean
		arm.upper.a=arm.shoulder
		var d=game.dynamics[who]
		var j=game.motion_layer.shoulder(d,arm.side)
		d.rig.set_bone_pose_position(j,d.actor.transform.affine_inverse()*arm.shoulder)
	arm.hand=arm.shoulder+(goal-arm.shoulder).limit_length(arm.reach)
	arm.elbow+=delta*w*.34
	arm.refresh()

func rising_arm(a:Arm,dt:float):
	# A planted palm must stay fixed. Once released, ease the elbow around the
	# chest with a bounded angular correction as the guard comes back up.
	var d=game.dynamics[a.owner]
	if d.id or not d.falling or game.clip_time<4.4 or d.arms.support:return
	var outward=Vector3.BACK*(1. if a.side==0 else -1.)
	var shift=Vector3.ZERO
	for z:Zone in core[0]:
		if z.kind!=BODY:continue
		var axis=offset(a.outside,z)
		var penetration=z.r+a.outside.r+PAD-axis.length()
		if penetration>0.:shift+=outward*penetration*1.35
	var key=a.side
	elbow_shifts[key]=elbow_shifts[key].move_toward(shift.limit_length(.107),dt*.64)
	if elbow_shifts[key].is_zero_approx():return
	var elbow=a.elbow+elbow_shifts[key]
	var inv=d.actor.transform.affine_inverse()
	d.arms.refit(a.side,inv*elbow,inv*a.hand)
	a.elbow=elbow
	a.refresh()

# Retarget the contact solution to each skeleton. A forearm pushed
# by a glove must rotate around its elbow, never stretch to reach it.
func constrain_arm(a:Arm,index:int,dt:float):
	if a.mobility<=0.:return
	var rig=game.dynamics[a.owner].arms
	var ray=a.hand-a.shoulder
	var axis=ray.normalized()
	if axis==Vector3.ZERO:axis=Vector3.RIGHT if a.owner==0 else Vector3.LEFT
	var distance=clampf(ray.length(),.201 if a.owner else .178,rig.length_a+rig.length_b-.0015)
	a.hand=a.shoulder+axis*distance
	var pole=(a.elbow-a.shoulder).slide(axis)
	if pole.length_squared()<.00001:pole=Vector3.DOWN.slide(axis)
	# Parallel transport the previous bend plane across full extension.
	# Near straight, a tiny collision correction can otherwise flip its sign.
	if history.size()==4:
		var old:Arm=history[index]
		var last_axis=(old.hand-old.shoulder).normalized()
		var before=Quaternion(last_axis,axis)*(old.elbow-old.shoulder).slide(last_axis)
		if before.length_squared()>.00001:
			var turn=before.signed_angle_to(pole,axis)
			pole=before.rotated(axis,clampf(turn,-15.*dt,15.*dt))
	# Limit axial roll about a close guard to the elbow side of
	# the recorded stance. This also disambiguates a folded wrist.
	var d=game.dynamics[a.owner]
	var ref=game.boxing.library.guard(d,a.side,game.age)[0].slide(axis)
	if ref.length_squared()>.04 and pole.length_squared()>.00001:
		var limit=1.02 if game.phase=="clinch" else 1.36
		var deviation=ref.signed_angle_to(pole,axis)
		pole=ref.rotated(axis,clampf(deviation,-limit,limit))
	if pole.length_squared()<.000001:pole=Vector3.FORWARD.slide(axis)
	a.elbow=rig.elbow_ik(a.shoulder,a.hand,pole)
	var series=game.series
	if series.striking and series.defender==a.owner and a.side==series.support:
		var rest=series.rest_axis
		var strength=series.grip_arm[a.side]
		var bent=(a.elbow-a.shoulder).normalized().slerp(rest,strength)
		a.elbow=a.shoulder+bent*rig.length_a
		a.hand=a.elbow+(a.hand-a.elbow).normalized()*rig.length_b
	a.refresh()

# Bound the swing of both bones together. A single time fraction
# preserves the bend of a fast hook when the target changes abruptly.
func limit_swing(a:Arm,old:Arm,dt:float):
	if game.series.striking and a.owner==game.series.defender and a.side==game.series.support:return
	var rig=game.dynamics[a.owner].arms
	var upper=(a.elbow-a.shoulder).normalized()
	var fore=(a.hand-a.elbow).normalized()
	var u=(old.elbow-old.shoulder).normalized()
	var v=(old.hand-old.elbow).normalized()
	var speed=24. if a.force>.1 else 18.
	var step=maxf(u.angle_to(upper),v.angle_to(fore))
	if step<=speed*dt:return
	var fraction=speed*dt/step
	a.elbow=a.shoulder+u.slerp(upper,fraction)*rig.length_a
	a.hand=a.elbow+v.slerp(fore,fraction)*rig.length_b
	a.refresh()

func solve(dt:float):
	now=game.age
	game.vision.steady_rocky(dt)
	for d in game.dynamics:sample(d)
	separate(dt)
	if split > .00001 and game.combat.active:
		for d in game.dynamics:
			game.combat.pose_driver.restore_support(d)
			sample(d)
	close_range=core[0][0].a.distance_squared_to(core[1][0].a)<2.78 or game.phase=="clinch"
	arms.clear()
	for d in game.dynamics:
		for k in 2:
			var a=Arm.new(d,k)
			if d.falling:
				a.mobility=0.
				shifts[d.id*2+k]=Vector3.ZERO
				if d.id or game.clip_time<4.4:elbow_shifts[d.id*2+k]=Vector3.ZERO
			arms.append(a)
	var ev_plan=planned()
	guide(ev_plan)
	for it in 3:
		for a:Arm in arms:
			clear_body(a)
			if a.mobility>0.:a.fit()
		for j in 3:
			for k in range(j+1,4):clear_arms(arms[j],arms[k])
	for a:Arm in arms:elbows(a)
	for i in 4:commit_arm(arms[i],i,dt)
	if not ev_plan.is_empty() and (game.phase=="clinch" or game.series.striking):
		finish_punch(ev_plan,game.series.striking)
	if game.phase=="clinch" and history.size()==4:
		for i in 4:
			var a:Arm=arms[i]
			var max_rate=4.4 if a.force>.1 else 2.58
			a.hand=history[i].hand.move_toward(a.hand,dt*max_rate)
			a.elbow=history[i].elbow.move_toward(a.elbow,dt*3.1)
			a.refresh()
	if game.phase=="study" and history.size()==4:
		for i in 4:
			var a:Arm=arms[i]
			a.hand=history[i].hand.move_toward(a.hand,dt*6.8)
			a.elbow=history[i].elbow.move_toward(a.elbow,dt*7.4)
			a.refresh()
	# When a clinch wedges a cuff between the other glove and the ribs,
	# give the padded striking surface priority over the narrower wrist.
	for iteration in 18:
		if protect(iteration<5)<.00000025:break
	if game.phase in ["study","end"] and history.size()==4:
		for i in 4:
			var a:Arm=arms[i]
			if a.mobility>0.:
				var speed=8.6 if game.phase=="study" else 5.7
				a.hand=history[i].hand.move_toward(a.hand,dt*speed)
				a.refresh()
	if game.phase in ["live","clinch","ready","intro","break"]:
		if history.size()==4 and game.phase=="live":
			for i in 4:
				var a:Arm=arms[i]
				var old:Arm=history[i]
				var radius=dt*((8.3 if game.moves.ribs else 10.8) if a.force>.1 else 6.6)
				var start=a.shoulder+old.hand-old.shoulder
				a.hand=start.move_toward(a.hand,radius)
		for n in 9:
			for i in 4:constrain_arm(arms[i],i,dt)
			if n==0:
				if not ev_plan.is_empty() and (game.series.striking or (game.phase=="clinch" and ev_plan[2]==game.motion_layer.lead)):
					finish_punch(ev_plan,game.series.striking)
					var hand=2*ev_plan[2]+int(ev_plan[5]>0)
					constrain_arm(arms[hand],hand,dt)
				if history.size()==4 and game.phase=="live":
					for i in 4:limit_swing(arms[i],history[i],dt)
				if game.moves.ribs and not ev_plan.is_empty():
					# Refit the short arc to the curved side of the torso after
					# limiting angular speed. Each pass still respects reach.
					var hand=2*game.moves.attacker+game.moves.hand
					for j in 2:
						finish_punch(ev_plan)
						constrain_arm(arms[hand],hand,dt)
			if protect(false)<.00000025:break
	for a:Arm in arms:
		if a.mobility>0.:write_arm(a)
		else:rising_arm(a,dt)
	for d in game.dynamics:
		if not d.falling and game.phase in ["live","clinch","ready","intro"]:
			for side in 2:d.arms.stabilize_roll(side,d.shown_pose,dt)
		if not d.falling and d.motors:d.motors.targets()
		d.remember()
	var queue=pending
	pending=[]
	for ev in queue:
		var contact=resolve(ev)
		if confirm(ev,contact):break
	if game.combat.active:
		game.combat.detect(self)
	previous=[core[0],core[1]]
	history=arms.duplicate()
	if viewer and viewer.visible:viewer.draw_volumes(self)

func confirm(ev,contact):
	if trace:print("CONTACT ",game.current," ",ev," ",contact)
	serial+=1
	last=contact
	contact_resolved.emit(contact.result,contact.get("region",-1))
	if contact.result=="miss":
		game.audio.air_pass(game.active_speed,game.moves.duck)
		game.series.interrupt()
		game.next_attacker=1-int(ev[2])
		game.opponent_can_reply=true
		game.series.after_punch(ev)
		return game.phase=="down"
	var confirmed=ev.duplicate()
	confirmed[1]=contact.result
	if contact.result=="guard":
		confirmed[3]=minf(ev[3],.53)
	elif contact.region in [BODY,LOWER]:confirmed[4]="body"
	elif contact.region==HEAD and confirmed[4]=="body":confirmed[4]="cross"
	game.register_contact(confirmed,game.pair.global_transform*contact.point,contact.bone,game.pair.global_basis*contact.inward,contact.skin_bone)
	game.series.after_punch(ev)
	return game.phase=="down" or game.series.consider(confirmed)

# Both hocks (or paws) are one attack. Resolve the earliest swept hit
# over all eligible surfaces, preferring a guard at the same instant.
func strike_contact(ev,leg:bool,both:bool):
	var i=int(ev[2])
	var best={"result":"miss","fraction":2.}
	for k in 2:
		if not both and k!=int(ev[5]>0):continue
		var samples=[]
		if leg:
			for index in [-5+3*k,-4+3*k]:
				var z:Zone=core[i][index]
				var prev:Zone=previous[i][index] if previous[i].size()==core[i].size() else z
				# Only the distal shin can score, never the bent knee.
				var weight=.64 if index in [-5,-2] else 0.
				var current_zone=Zone.new(z.a.lerp(z.b,weight),z.b,z.r,STRIKE)
				var last_zone=Zone.new(prev.a.lerp(prev.b,weight),prev.b,prev.r,STRIKE)
				samples.append(resolve(ev,current_zone,last_zone))
		else:
			var shot=ev.duplicate()
			shot[5]=1 if k else -1
			samples.append(resolve(shot))
		for hit in samples:
			if hit.result=="miss":continue
			if hit.fraction<best.fraction or (hit.result=="guard" and hit.fraction<=best.fraction+.001):
				best=hit
				ev[5]=1 if k else -1
	return best

# Find the first entry time of a swept sphere relative to a moving target.
# A negative value means separation for the whole interval.
static func enter(start:Vector3,finish:Vector3,radius:float)->float:
	var travel=finish-start
	var c=start.length_squared()-radius*radius
	if c<=0.:return 0.
	var a=travel.length_squared()
	var b=start.dot(travel)
	if a<.00000001 or b>=0.:return -1.
	var det=b*b-a*c
	if det<0.:return -1.
	var u=(-b-sqrt(det))/a
	return u if u<=1. else -1.

func resolve(ev,striker:Zone=null,prior_striker:Zone=null):
	var i=int(ev[2])
	var j=1-i
	var hand=2*i+int(ev[5]>0)
	var fist:Zone=striker if striker else arms[hand].glove
	var old:Zone=prior_striker if prior_striker else (history[hand].glove if history.size()==4 else fist)
	var targets=core[j].duplicate()
	var prior=previous[j].duplicate() if previous[j].size()==targets.size() else targets.duplicate()
	for k in [j*2,j*2+1]:
		var a:Arm=arms[k]
		var b:Arm=history[k] if history.size()==4 else a
		targets.append_array([a.glove,a.strap,a.lower,a.upper])
		prior.append_array([b.glove,b.strap,b.lower,b.upper])
	var best=2.
	var nearest=INF
	var result={"result":"miss","region":-1,"bone":-1,"skin_bone":-1,"point":Vector3.ZERO,"time":now}
	for n in targets.size():
		var z:Zone=targets[n]
		# Lower limbs collide but do not score as boxing targets. A kick
		# can also strike the short capsule at the base of the trunk.
		if z.kind==LOWER and (not striker or z.skin_bone!=game.dynamics[j].hip):continue
		var prev:Zone=prior[n]
		var block=z.kind>=GUARD
		var diff=offset(fist,z)
		var old_diff=offset(old,prev)
		var r=z.r+fist.r
		var gap=diff.length()-r
		nearest=minf(nearest,gap)
		var u=enter(old_diff,diff,r+TOUCH)
		if u<0.:continue
		if u>=best and not (block and u<=best+.001):continue
		var normal=old_diff.lerp(diff,u).normalized()
		best=u
		result.result="guard" if block else "hit"
		result.inward=-normal
		result.region=z.kind
		result.skin_bone=z.skin_bone
		var arm_part=n-core[j].size()
		if block:
			result.bone=(5 if arm_part%4<2 else 4 if arm_part%4==2 else 3)+(6 if arm_part>=4 else 0)
		elif z.kind==HEAD:
			result.bone=2
		elif z.kind==LOWER:
			var base=69 if j else 3
			var stride=12 if j else 6
			var limb=clampi(floori(float(z.skin_bone-base)/float(stride)),0,1)
			var segment=posmod(z.skin_bone-base,stride)
			result.bone=(6 if limb==0 else 12)+mini(segment,2)
		else:
			result.bone=1
		# Use the surface at first contact, not the end of the swing.
		var first=z.a if prev==z else prev.a.lerp(z.a,u)
		var axis=(z.b if prev==z else prev.b.lerp(z.b,u))-first
		var point=old.a.lerp(fist.a,u)
		var along=clampf((point-first).dot(axis)/maxf(.0000001,axis.length_squared()),0.,1.)
		result.point=first+axis*along+normal*z.r
		result.gap=gap
	result.fraction=best
	result.nearest=nearest
	return result

func toggle_view():
	if not viewer:
		viewer=preload("res://src/ui/contact_view.gd").new()
		viewer.visible=false
		game.pair.add_child(viewer)
	viewer.visible=not viewer.visible
	if viewer.visible:viewer.draw_volumes(self)
	return viewer.visible
