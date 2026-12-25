@tool
extends EditorPlugin
## Expands the compressed FBX source into the project on editor startup so that
## Godot can import it through its normal FBX importer. The compressed asset is
## kept in Git to avoid committing opaque binary data directly.

const COMPRESSED_SOURCE := "res://assets/osana_hair/OsanaHairNewNP.fbx.gz"
const TARGET_SOURCE := "res://assets/osana_hair/OsanaHairNewNP.fbx"

func _enter_tree() -> void:
	call_deferred("_unpack_model")

func _unpack_model() -> void:
	if FileAccess.file_exists(TARGET_SOURCE):
		return
	if not FileAccess.file_exists(COMPRESSED_SOURCE):
		push_warning("Osana hair unpacker: compressed FBX source was not found.")
		return

	var packed := FileAccess.get_file_as_bytes(COMPRESSED_SOURCE)
	var unpacked := packed.decompress_dynamic(FileAccess.COMPRESSION_GZIP)
	if unpacked.is_empty():
		push_warning("Osana hair unpacker: gzip decompression failed.")
		return

	var target := FileAccess.open(TARGET_SOURCE, FileAccess.WRITE)
	if target == null:
		push_warning("Osana hair unpacker: cannot write FBX into project folder.")
		return
	target.store_buffer(unpacked)
	target.close()

	var file_system := get_editor_interface().get_resource_filesystem()
	file_system.scan()
