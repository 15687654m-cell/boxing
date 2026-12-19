extends Node3D
# A low fill along the silhouette, plus a small, soft ground shadow per contact.
const modes=["Лёгкая","Высокая","Ультра"]
var edge=DirectionalLight3D.new()
var disks=[]
var quality=-1
var near_mat
func setup(b):
	edge.name="Edge"
	edge.rotation=Vector3(-.41,-2.61,0.)
	edge.light_specular=.36
	add_child(edge)
	var plane=PlaneMesh.new()
	plane.size=Vector2(1.,1.)
	near_mat=ShaderMaterial.new()
	near_mat.shader=preload("res://contact.gdshader")
	for index in 6:
		var obj=MeshInstance3D.new()
		obj.mesh=plane
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		obj.material_override=near_mat.duplicate()
		add_child(obj)
		disks.append(obj)

func adjust(b):
	var q=b.kit.quality
	if q!=quality:
		quality=q
		get_viewport().msaa_3d=[Viewport.MSAA_2X,Viewport.MSAA_4X,Viewport.MSAA_8X][q]
		for obj in disks:obj.visible=q>0
		for row in b.kit.surface:
			for part in row:part[1].set_shader_parameter("full_lighting",q>0)
	var sun=b.get_node("Sun")
	sun.shadow_blur=[.72,1.22,1.42][q]
	sun.directional_shadow_max_distance=13.
	sun.light_specular=.44
	b.get_node("Bounce").light_color=Color("d3e2f5")
	edge.light_color=Color("ffe6bf")
	edge.light_energy=(.0 if q==0 else .19)*b.light_scale
	sun.light_energy=.80*b.light_scale*(.94 if q>0 else 1.)

func place(index,p,s,alpha,turn):
	var obj=disks[index]
	obj.transform=Transform3D(Basis(Vector3.UP,turn).scaled_local(Vector3(s.x,1.,s.y)),Vector3(p.x,.006+.00023*index,p.z))
	obj.material_override.set_shader_parameter("strength",alpha)

func shadows(b):
	if quality==0:return
	for d in b.dynamics:
		var space=d.rig.global_transform
		var hip=space*d.rig.get_bone_pose_position(d.hip)
		var skull=space*d.rig.get_bone_pose_position(d.skull)
		var yaw=b.pair.rotation.y
		var low=1.-smoothstep(.2,.82,hip.y)
		var center=hip.lerp(skull,.31*low)
		place(d.id*3,center,Vector2(1.34+.42*low,.86),.128+.174*low,yaw)
		for foot in 2:
			var j=71+foot*12 if d.id else 5+6*foot
			var point=space*d.rig.get_bone_pose_position(j)
			var h=maxf(0.,point.y-(.17 if d.id else .12))
			var spread=Vector2(.59,.225) if d.id else Vector2(.42,.202)
			var offset=b.pair.basis.x*(-.152 if d.id else .052)
			place(d.id*3+1+foot,point+offset,spread*(1.+h*.89),.37*(1.-smoothstep(.0,.32,h)),yaw)
