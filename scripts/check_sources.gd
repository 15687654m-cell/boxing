extends SceneTree
## Compile every active script, including import tools and the optional capture test.
func _initialize() -> void:
	var checked := 0
	var failed := 0
	var folders: Array[String] = ["res://"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for subdir in DirAccess.get_directories_at(folder):
			var dir_path := folder.path_join(subdir)
			if not subdir.begins_with(".") and not FileAccess.file_exists(dir_path.path_join(".gdignore")):
				folders.append(dir_path)
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() != "gd":continue
			var path := folder.path_join(file)
			checked += 1
			var compiled := ResourceLoader.load(path, "GDScript") as GDScript
			if compiled == null or not compiled.can_instantiate():
				printerr("Cannot compile ",path)
				failed += 1
	print("Compiled ",checked," active scripts, ",failed," failed")
	quit(1 if failed > 0 or checked == 0 else 0)
