@tool
extends EditorPlugin
## Rebuilds the compressed FBX source into the project folder when opened in
## Godot. The WEBP texture is committed as a normal binary asset.

const FBX_CHUNKS := PackedStringArray([
	"res://assets/osana_hair/payload/fbx_00.b64",
	"res://assets/osana_hair/payload/fbx_01.b64",
	"res://assets/osana_hair/payload/fbx_02.b64",
	"res://assets/osana_hair/payload/fbx_03.b64",
	"res://assets/osana_hair/payload/fbx_04.b64",
	"res://assets/osana_hair/payload/fbx_05.b64",
	"res://assets/osana_hair/payload/fbx_06.b64",
	"res://assets/osana_hair/payload/fbx_07.b64",
	"res://assets/osana_hair/payload/fbx_08.b64",
	"res://assets/osana_hair/payload/fbx_09.b64",
	"res://assets/osana_hair/payload/fbx_10.b64",
	"res://assets/osana_hair/payload/fbx_11.b64",
	"res://assets/osana_hair/payload/fbx_12.b64",
	"res://assets/osana_hair/payload/fbx_13.b64",
	"res://assets/osana_hair/payload/fbx_14.b64",
	"res://assets/osana_hair/payload/fbx_15.b64",
	"res://assets/osana_hair/payload/fbx_16.b64"
])

const MODEL_PATH := "res://assets/osana_hair/OsanaHairNewNP.fbx"
const COMPRESSED_MODEL_PATH := "res://assets/osana_hair/OsanaHairNewNP.fbx.gz"
const MIN_MODEL_SIZE := 50000
const MAX_MODEL_SIZE := 16 * 1024 * 1024

func _enter_tree() -> void:
	call_deferred("_unpack_model")

func _unpack_model() -> void:
	if FileAccess.file_exists(MODEL_PATH):
		var existing_model := FileAccess.get_file_as_bytes(MODEL_PATH)
		if existing_model.size() >= MIN_MODEL_SIZE and _looks_like_fbx(existing_model):
			return

	var compressed_model := PackedByteArray()
	if FileAccess.file_exists(COMPRESSED_MODEL_PATH):
		compressed_model = FileAccess.get_file_as_bytes(COMPRESSED_MODEL_PATH)

	# The compressed binary is the primary source. The text chunks remain as
	# a fallback for older checkouts that predate the .fbx.gz archive.
	if compressed_model.is_empty():
		var encoded_model := _read_chunks(FBX_CHUNKS)
		if encoded_model.is_empty():
			push_warning("Osana hair: compressed FBX and fallback payload chunks are missing.")
			return
		compressed_model = Marshalls.base64_to_raw(encoded_model)

	if compressed_model.is_empty():
		push_warning("Osana hair: FBX payload is empty or invalid.")
		return

	var model_bytes := compressed_model.decompress_dynamic(
		MAX_MODEL_SIZE,
		FileAccess.COMPRESSION_GZIP
	)
	if model_bytes.size() < MIN_MODEL_SIZE or not _looks_like_fbx(model_bytes):
		push_warning("Osana hair: decompressed FBX failed validation.")
		return

	if not _write_asset(MODEL_PATH, model_bytes):
		return

	get_editor_interface().get_resource_filesystem().scan()

func _read_chunks(paths: PackedStringArray) -> String:
	var data := ""
	for path in paths:
		if not FileAccess.file_exists(path):
			push_warning("Osana hair: missing asset payload " + path)
			return ""
		data += FileAccess.get_file_as_string(path).strip_edges()
	return data

func _looks_like_fbx(data: PackedByteArray) -> bool:
	if data.size() < MIN_MODEL_SIZE:
		return false

	const BINARY_MAGIC := "Kaydara FBX Binary"
	if data.slice(0, BINARY_MAGIC.length()).get_string_from_ascii() == BINARY_MAGIC:
		return true

	var text_header := data.slice(0, mini(data.size(), 256)).get_string_from_ascii()
	return text_header.contains("FBX")

func _write_asset(path: String, data: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Osana hair: could not write " + path)
		return false
	file.store_buffer(data)
	file.close()
	return true
