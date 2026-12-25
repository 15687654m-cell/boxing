extends MeshInstance3D
## Optional live outline of exactly the volumes used in contact_solver.gd.
const COLORS=[Color("65eff9"),Color("65eff9"),Color("9faac3"),Color("88f69f"),Color("ffba41")]
const SEGMENTS=16
var lines=ImmediateMesh.new()
var paint=StandardMaterial3D.new()

func _init():
	name="ContactView"
	mesh=lines
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo=true
	paint.no_depth_test=true
	paint.render_priority=10

func line(a:Vector3,b:Vector3):
	lines.surface_add_vertex(a)
	lines.surface_add_vertex(b)

func arc(center:Vector3,u:Vector3,v:Vector3,half=false):
	var prev=center+u
	for j in range(1,1+(int(SEGMENTS*0.5) if half else SEGMENTS)):
		var ang=j*TAU/SEGMENTS
		var point=center+cos(ang)*u+sin(ang)*v
		line(prev,point)
		prev=point

func wire(zone):
	lines.surface_set_color(COLORS[zone.kind])
	var dir:Vector3=zone.b-zone.a
	if dir.length_squared()<.000001:
		for j in 3:
			arc(zone.a,Basis.IDENTITY[j]*zone.r,Basis.IDENTITY[(j+1)%3]*zone.r)
		return
	var axis=dir.normalized()
	var u=axis.cross(Vector3.UP if absf(axis.y)<.94 else Vector3.RIGHT).normalized()*zone.r
	var v=axis.cross(u)
	arc(zone.a,u,v)
	arc(zone.b,u,v)
	for offset in [u,v]:
		line(zone.a+offset,zone.b+offset)
		line(zone.a-offset,zone.b-offset)
		arc(zone.a,offset,-axis*zone.r,true)
		arc(zone.b,offset,axis*zone.r,true)

func draw_volumes(s):
	lines.clear_surfaces()
	if s.arms.size()!=4:return
	lines.surface_begin(Mesh.PRIMITIVE_LINES,paint)
	for side in s.core:
		for zone in side:wire(zone)
	for a in s.arms:
		for part in [a.upper,a.lower,a.strap,a.glove]:wire(part)
	if not s.last.is_empty() and s.last.result!="miss" and s.now-s.last.time<.19:
		lines.surface_set_color(Color("ff4d65") if s.last.result=="hit" else Color.WHITE)
		for j in 3:
			var move=Basis.IDENTITY[j]*.054
			line(s.last.point-move,s.last.point+move)
	lines.surface_end()
