extends RefCounted
## Ringside's original southpaw shell, mirrored by ArmMotion at the wrist.
## Coordinates below are in millimetres. +Y follows the punch, +Z the thumb.
const OUTER = Color(1,0,0)
const TRIM = Color(0,1,0)
const PALM = Color(0,0,1)
const PATCH = Color(0,0,0)
var mesh := SurfaceTool.new()
var count := 0

func create() -> ArrayMesh:
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Wrist neck, broad dorsal pad and rolled knuckles.
	_shell([
		[-109,0,0,42,44],[-88,0,0,50,53],[-68,-4,-1,53,55],
		[-54,-7,-3,56,59],[-40,-10,-4,61,64],[-15,-14,-6,67,73],
		[14,-16,-7,71,82],[40,-13,-8,76,88],[66,-7,-9,80,89],
		[88,-5,-9,77,85],[108,-5,-10,71,77],[124,-7,-10,61,66],
		[137,-9,-10,46,51],[145,-11,-10,27,31],[149,-11,-10,0,0]
	],OUTER,32,0.82)
	# Curled inner fingers, thumb welt and padded thumb.
	_shell([[-7,41,-16,0,0],[4,53,-16,15,51],[14,60,-16,19,63],
		[36,64,-15,21,68],[58,63,-14,19,64],[77,59,-13,15,53],[88,54,-13,0,0]],PALM,24)
	_shell([[-50,22,32,0,0],[-34,28,47,19,16],[-8,36,64,28,25],
		[21,39,73,34,32],[44,41,73,34,34],[62,47,67,30,31],
		[76,51,60,23,24],[85,54,55,14,15],[89,54,52,0,0]],OUTER,24)
	# Protective cuff and raised contrast piping. The hollow at the base
	# accepts the forearm even when the paw rolls into a high guard.
	_shell([[-133,0,0,41,43],[-154,0,0,43,46],[-158,0,0,49,53],
		[-157,0,0,57,62],[-151,0,0,62,67],[-141,0,0,64,69],
		[-87,0,0,66,71],[-72,0,0,65,70],[-65,0,0,61,66],
		[-63,0,0,49,54],[-69,0,0,42,45]],TRIM,32,.89)
	for y in [-145,-78]:
		var radius := 65 if y < -90 else 67
		_shell([[y-4,0,0,radius-3,radius+2],[y-2,0,0,radius,radius+5],
			[y+2,0,0,radius,radius+5],[y+4,0,0,radius-3,radius+2]],OUTER,32,.89)
	# Curved badge with twin chevrons, following the cuff rather than a decal.
	_ribbon(-111,44,0,PATCH,68.)
	for y in [-119,-104]:
		_ribbon(y,7,10,TRIM,69.2)
	mesh.generate_normals()
	mesh.index()
	return mesh.commit()

func _vertex(pos: Vector3, panel: Color):
	mesh.set_color(panel)
	mesh.set_uv(Vector2(pos.z,pos.y)*.006)
	mesh.add_vertex(pos*.001)
	count += 1

func _quad(a: int,b: int,c: int,d: int):
	for idx in [a,b,c,a,c,d]:mesh.add_index(idx)

func _shell(rows: Array, panel: Color, slices: int, power := 1.0):
	var start := count
	for row in rows:
		for i in slices:
			var angle := TAU*float(i)/slices
			var x := cos(angle)
			var z := sin(angle)
			var p := Vector3(row[1]+row[3]*signf(x)*pow(absf(x),power),row[0],row[2]+row[4]*signf(z)*pow(absf(z),power))
			_vertex(p,panel)
	for j in range(rows.size()-1):
		for i in slices:
			var a := start+j*slices+i
			var b := start+j*slices+(i+1)%slices
			if rows[j][3] == 0:
				for idx in [a,b+slices,a+slices]:mesh.add_index(idx)
			elif rows[j+1][3] == 0:
				for idx in [a,b,b+slices]:mesh.add_index(idx)
			else:_quad(a,b,b+slices,a+slices)

func _ribbon(center: int,height: int,rise: int,panel: Color,radius: float):
	var start := count
	for i in 17:
		var t := float(i-8)/8.
		var arc := t*(.61 if rise == 0 else .42)
		var y := center+rise*(.5-absf(t))
		for edge in [-.5,.5]:
			_vertex(Vector3(-radius*cos(arc),y+edge*height,(radius+5.)*sin(arc)),panel)
		if i:
			var a := start+(i-1)*2
			_quad(a,a+1,a+3,a+2)
