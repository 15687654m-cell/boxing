@tool
extends EditorPlugin
## Reassembles the FBX and texture from base64 text chunks when the project is
## opened in Godot. This keeps the original assets recoverable in the repo
## while avoiding manual Python or command-line installation.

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
	"res://assets/osana_hair/payload/fbx_12a.b64",
	"res://assets/osana_hair/payload/fbx_12b.b64",
	"res://assets/osana_hair/payload/fbx_12c.b64",
	"res://assets/osana_hair/payload/fbx_12d.b64",
	"res://assets/osana_hair/payload/fbx_13.b64",
	"res://assets/osana_hair/payload/fbx_14.b64",
	"res://assets/osana_hair/payload/fbx_15.b64",
	"res://assets/osana_hair/payload/fbx_16.b64"
])
const TEXTURE_CHUNKS := PackedStringArray([
	"res://assets/osana_hair/payload/texture_00.b64",
	"res://assets/osana_hair/payload/texture_00b.b64",
	"res://assets/osana_hair/payload/texture_01.b64",
	"res://assets/osana_hair/payload/texture_02.b64",
	"res://assets/osana_hair/payload/texture_03.b64"
])
const MODEL_PATH := "res://assets/osana_hair/OsanaHairNewNP.fbx"
const TEXTURE_PATH := "res://assets/osana_hair/OsanaHairNew_NP.webp"

func _enter_tree() -> void:
	call_deferred("_unpack_assets")

func _unpack_assets() -> void:
	var model_ready := FileAccess.file_exists(MODEL_PATH) and FileAccess.get_file_as_bytes(MODEL_PATH).size() > 50000
	if not model_ready:
		var encoded_model := _read_chunks(FBX_CHUNKS)
		if encoded_model.is_empty():
			push_warning("Osana hair: model payload chunks are missing.")
			return
		var compressed := Marshalls.base64_to_raw(encoded_model)
		var model_bytes := compressed.decompress_dynamic(FileAccess.COMPRESSION_GZIP)
		if model_bytes.size() < 50000:
			push_warning("Osana hair: model payload failed validation.")
			return
		if not _write_asset(MODEL_PATH, model_bytes):
			return

	var texture_ready := FileAccess.file_exists(TEXTURE_PATH) and FileAccess.get_file_as_bytes(TEXTURE_PATH).size() > 10000
	if not texture_ready:
		var encoded_texture := _read_chunks(TEXTURE_CHUNKS)
		if encoded_texture.is_empty():
			push_warning("Osana hair: texture payload chunks are missing.")
			return
		var texture_bytes := Marshalls.base64_to_raw(encoded_texture)
		if texture_bytes.size() < 10000 or texture_bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
			push_warning("Osana hair: texture payload failed validation.")
			return
		if not _write_asset(TEXTURE_PATH, texture_bytes):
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

func _write_asset(path: String, data: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Osana hair: could not write " + path)
		return false
	file.store_buffer(data)
	file.close()
	return true
