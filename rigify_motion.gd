extends RefCounted
## Animation retargeter. The small combat rig owns the contact points and physics.
## Only the Rigify skeleton from the downloaded Blender file deforms the character.
var rig: Skeleton3D
var motion: Skeleton3D
var gloves=[]
var rest=[]
var joints={}
var segments=[]
var bust=[]
var locks=[]
var pelvis=[]
var lean=Vector2.ZERO

func _init(actor):
	rig=actor.get_node("Rigify")
	motion=actor.get_node("Skeleton3D")
	gloves=[actor.get_node("RightGlove"),actor.get_node("LeftGlove")]
	for i in rig.get_bone_count():
		var label=rig.get_bone_name(i)
		joints[label]=i
		rest.append(rig.get_bone_global_rest(i))
		if label.begins_with("cf_s_bust") or label.contains("bnip"):
			var layer=0 if label.contains("bust01") else 1 if label.contains("bust02") else 2
			bust.append([i,0 if label.ends_with("_R") else 1,layer])
		elif label.begins_with("DEF-joint") and rest[i].origin.z<-.042:
			var hair_weight=1.-smoothstep(.88,1.53,rest[i].origin.y)
			if hair_weight>0.:locks.append([i,hair_weight])
		elif rig.get_bone_parent(i)<0 and (label.begins_with("cf_s_siri") or label in ["cf_s_waist02","cf_j_ana","cf_j_kokan","DEF-Hips"]):
			pelvis.append(i)
	for side in 2:
		var prefix="DEF-"+("Left " if side else "Right ")
		var end="_L" if side else "_R"
		var sg=1. if side else -1.
		var h=3+side*6
		var bones=[]
		for n in ["leg","knee","ankle","arm","elbow","wrist"]:bones.append(joints[prefix+n])
		var rest_w=Vector3(sg*.403,.022,-.003)
		var entries=[]
		for pair in [[0,h,h+1],[1,h+1,h+2],[3,h+3,h+5],[4,h+5,-1]]:
			var j=pair[0]
			var source_dir=rest[bones[j+1]].origin-rest[bones[j]].origin
			var ref_end=motion.get_bone_rest(pair[2]).origin if pair[2]>=0 else rest_w
			var ref_dir=ref_end-motion.get_bone_rest(pair[1]).origin
			var bind=Basis(Quaternion(source_dir.normalized(),ref_dir.normalized()))
			var key=rig.get_bone_name(bones[j])
			entries.append([bones[j],joints[key+".001"],joints[key+".002"],source_dir,bind,pair[1]])
		segments.append([bones,entries,joints["cf_s_shoulder02"+end],joints["cf_d_hand"+end]])
		# Close the imported finger joints inside the existing gloves.
		for finger in ["IndexFinger","MiddleFinger","RingFinger","LittleFinger","Thumb"]:
			var first=0 if finger=="Thumb" else 1
			for i in 3:
				var name_key="DEF-"+finger+str(first+i)+end
				if not joints.has(name_key):continue
				var j=joints[name_key]
				var local=rig.get_bone_rest(j)
				var axis=rest[rig.get_bone_parent(j)].basis.inverse()*Vector3.BACK
				var angle=[.35,1.30,1.24][i] if first else [.28,.21,.24][i]
				local.basis=Basis(axis.normalized(),-sg*angle)*local.basis
				if not first and i==0:
					var oppose=rest[rig.get_bone_parent(j)].basis.inverse()*Vector3.UP
					local.basis=Basis(oppose.normalized(),sg*.44)*local.basis
				rig.set_bone_pose(j,local)

func place(j,xform):
	var target=xform*rest[j]
	var p=rig.get_bone_parent(j)
	if p>=0:target=rig.get_bone_global_pose(p).affine_inverse()*target
	rig.set_bone_pose(j,target)

func at_point(rot,anchor,goal):
	return Transform3D(rot,goal-rot*anchor)

func segment(spec,a,b):
	# Match direction and distribute reach along Rigify's three existing twist segments.
	var frame=motion.get_bone_pose(spec[5]).basis.orthonormalized()*spec[4]
	var dir=b-a
	if dir.length_squared()>.00001:
		frame=Basis(Quaternion((frame*spec[3]).normalized(),dir.normalized()))*frame
	var result=at_point(frame,rest[spec[0]].origin,a)
	place(spec[0],result)
	for j in [1,2]:
		place(spec[j],at_point(frame,rest[spec[j]].origin,a+dir*(j/3.)))
	return result

func limbs(side):
	var group=segments[side]
	var bone=group[0]
	var chain=group[1]
	var src=3+6*side
	var thigh=motion.get_bone_pose_position(src)
	var knee=motion.get_bone_pose_position(src+1)
	var ankle=motion.get_bone_pose(src+2)
	var floor_basis=ankle.basis.orthonormalized()
	var foot=ankle.origin+floor_basis*Vector3(0.,-.003,-.036)
	segment(chain[0],thigh,knee)
	segment(chain[1],knee,foot)
	place(bone[2],at_point(floor_basis,rest[bone[2]].origin,foot))
	var glove=gloves[side].transform
	var axes=glove.basis.orthonormalized()
	var shoulder=motion.get_bone_pose_position(src+3)
	var elbow=motion.get_bone_pose_position(src+5)
	var wrist=glove.origin-axes.y*.098
	var upper=segment(chain[2],shoulder,elbow)
	var fore=segment(chain[3],elbow,wrist)
	place(group[2],upper)
	place(group[3],fore)
	if side:place(joints["DEF-o_syusyu"],fore)
	var s=1. if side else -1.
	var hand=Basis(axes.z,.42*s)*Basis(axes.y*s,-axes.x*s,axes.z)
	place(bone[5],at_point(hand,rest[bone[5]].origin,wrist))

func update(soft,middle,swing,trail,breath,sight,gaze):
	var hip=motion.get_bone_pose(0)
	var chest=motion.get_bone_pose(1)
	var skull=motion.get_bone_pose(2)
	var pivot=rest[joints["DEF-Hips"]].origin
	var base=at_point(hip.basis.orthonormalized(),pivot,hip.origin)
	var torso=at_point(chest.basis.orthonormalized(),pivot,chest.origin)
	torso.origin+=torso.basis*Vector3(0,.0013,.0034)*breath
	for i in pelvis:place(i,base)
	place(joints["DEF-Spine"],base.interpolate_with(torso,.58))
	place(joints["DEF-Chest"],torso)
	var look=skull.basis.orthonormalized()*Basis(Vector3.UP,sight.x)*Basis(Vector3.RIGHT,-sight.y)
	var head=at_point(look,Vector3(0.,1.548,-.018),skull.origin)
	place(joints["DEF-Neck"],torso.interpolate_with(head,.54))
	place(joints["DEF-Head"],head)
	place(joints["cf_J_FaceRoot"],head)
	var eyes=look*Basis(Vector3.UP,gaze.x)*Basis(Vector3.RIGHT,-gaze.y)
	for eye in ["Left Eye","Right Eye"]:
		var eye_bone=joints[eye]
		var point=rest[eye_bone].origin
		place(eye_bone,at_point(eyes,point,head*point))
	place(joints["cf_j_tang_01"],head)
	place(joints["DEF-O_chocker"],torso.interpolate_with(head,.65))
	# Skin and top share the same rig. Keep attachment points near the ribs
	# while the outer layer tilts around its moving centre without scaling.
	var layers=[]
	for j in 2:
		var outer=rest[joints["cf_s_bust03_L" if j else "cf_s_bust03_R"]].origin
		var inner=rest[joints["cf_s_bust02_L" if j else "cf_s_bust02_R"]].origin
		var link=outer-inner
		var tilt=Quaternion(link.normalized(),(link+soft[j]-middle[j]).normalized())
		var rotation=Basis(Quaternion.IDENTITY.slerp(tilt,.47))
		layers.append([torso.translated_local(middle[j]*.18),torso.translated_local(middle[j]),
			torso*at_point(rotation,outer,outer+soft[j])])
	for row in bust:place(row[0],layers[row[1]][row[2]])
	# The original long locks have multiple authored joints. Their roots stay on the skull.
	lean=Vector2(swing,trail)
	for row in locks:
		var w=row[1]
		var j=row[0]
		var anchor=rest[j].origin
		var pt=head.interpolate_with(torso,.74*w)*anchor
		pt+=torso.basis*Vector3(swing*.062,0.,trail*.042)*w*w
		place(j,at_point(head.basis.slerp(torso.basis,.69*w),anchor,pt))
	for side in 2:limbs(side)
