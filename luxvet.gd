extends RefCounted
## Local-only reader for the original Luxvet pair. No Unity components,
## external texture links, skeletons or scripts are imported or executed.
const ARCHIVE = "Luxvet_Boxing_Gloves.zip"
const PREFIX = "Luxvet Boxing Gloves/"
const MODEL = "FBX/Luxvet Boxing Gloves 1.fbx"
const DIGEST = "558559d63305c218ad7f2e131440e76684d4d40dafd332ad8d73e1ec182cdea4"
# Source L hand joint in metres. Reflect X before changing coordinate
# frames so the R Hand joint uses the identical origin on the other side.
const WRIST := Vector3(.495689809,-.00944915,1.177918196)
var meshes := []
var masks := []
var grain: Texture2D
var rough: Texture2D
var status := "Базовая пара"
var loaded := false

func find_pair():
	var folder := OS.get_executable_path().get_base_dir()
	var dirs := [folder,folder.get_base_dir(),"user://"]
	if OS.has_feature("editor"):
		dirs = ["user://"]
	for base in dirs:
		var file: String = base.path_join(ARCHIVE)
		if FileAccess.file_exists(file):
			load_pair(file)
			return

func load_pair(path: String):
	status = "Проверьте ZIP Luxvet"
	# Validate the complete archive before decompressing any entry.
	if FileAccess.get_sha256(path) != DIGEST: return
	var archive := ZIPReader.new()
	if archive.open(path) != OK: return
	var bytes := archive.read_file(PREFIX + MODEL)
	# Only parse the known 7400 geometry layout after identifying this exact
	# model. The two sides have different UV islands and independent masks.
	var data := {}
	_collect(bytes,27,bytes.size(),data)
	var pair := [_hand(data,true),_hand(data,false)]
	var maps := []
	for side in ["L","R"]:
		maps.append(_map(archive,"Masks/"+side+".png",Image.FORMAT_L8,1024))
	var normal_map := _map(archive,"Textures/Leather027_2K-PNG_NormalGL.png",Image.FORMAT_RGB8,1024)
	var rough_map := _map(archive,"Textures/Leather027_2K-PNG_Roughness.png",Image.FORMAT_L8,512)
	archive.close()
	if null in pair or null in maps or not normal_map or not rough_map: return
	meshes = pair
	masks = maps
	grain = normal_map
	rough = rough_map
	loaded = true
	status = "Luxvet"
	print("Luxvet • paired FBX, L/R masks and leather maps loaded")

func _map(archive: ZIPReader, path: String, format: int, limit: int) -> Texture2D:
	var png := archive.read_file(PREFIX + path)
	if png.size() < 24 or png.size() > 25000000: return null
	var pic := Image.new()
	if pic.load_png_from_buffer(png) != OK: return null
	pic.convert(format)
	pic.resize(limit,limit,Image.INTERPOLATE_LANCZOS)
	pic.generate_mipmaps(format == Image.FORMAT_RGB8)
	return ImageTexture.create_from_image(pic)

func _collect(bytes: PackedByteArray, pos: int, end: int, out: Dictionary):
	while pos+13 <= end:
		var next := bytes.decode_u32(pos)
		if next <= pos or next > end: break
		var length := bytes.decode_u32(pos+8)
		var start := pos+13+bytes[pos+12]
		var label := bytes.slice(pos+13,start).get_string_from_ascii()
		if out.has(label):
			pos = next
			continue
		if label in ["Objects","Geometry","LayerElementUV","LayerElementNormal"]:
			_collect(bytes,start+length,next,out)
		elif label in ["Vertices","PolygonVertexIndex","UV","UVIndex","Normals","NormalsIndex"]:
			var fp := bytes[start] == 100
			var raw := bytes.slice(start+13,start+length)
			if bytes.decode_u32(start+5) == 1:
				raw = raw.decompress(bytes.decode_u32(start+1)*(8 if fp else 4),FileAccess.COMPRESSION_DEFLATE)
			if fp: out[label] = raw.to_float64_array()
			else: out[label] = raw.to_int32_array()
		pos = next

func _hand(d: Dictionary, left: bool) -> ArrayMesh:
	# The contact solver mirrors the right hand in X at its parent node.
	# Convert both hands into a common frame with +Y along the forearm.
	var v: PackedFloat64Array = d.Vertices
	var n: PackedFloat64Array = d.Normals
	var f: PackedInt32Array = d.PolygonVertexIndex
	var uv: PackedFloat64Array = d.UV
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for first in range(0,f.size(),4):
		if (v[f[first]*3] > 0) != left: continue
		var corners := [0,2,1,0,3,2] if left else [0,1,2,0,2,3]
		for corner in corners:
			var idx: int = first+corner
			var key := f[idx] if corner != 3 else ~f[idx]
			var i := 3*key
			var j: int = 3*d.NormalsIndex[key]
			var u: int = 2*d.UVIndex[idx]
			# Axis permutation and translation only. Keep the FBX dimensions.
			var raw := Vector3(absf(v[i]),v[i+1],v[i+2])-WRIST
			var pos := Vector3(-raw.z,raw.x,-raw.y)
			var axis := n[j] if left else -n[j]
			st.set_normal(Vector3(-n[j+2],axis,-n[j+1]).normalized())
			st.set_uv(Vector2(uv[u],1.-uv[u+1]))
			st.add_vertex(pos)
	st.index()
	st.generate_tangents()
	return st.commit()
