extends RefCounted
const FILE := "user://harbor.json"
const OPTIONS := "user://video.cfg"

static func write(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not f: return false
	f.store_string(JSON.stringify(data))
	f.flush()
	var valid := f.get_error()==OK
	f.close()
	if not valid: return false
	# Keep one known-good generation while replacing the live slot.
	if FileAccess.file_exists(path):
		if DirAccess.copy_absolute(path,path+".bak")!=OK: return false
	return DirAccess.rename_absolute(path+".tmp",path)==OK

static func read_dict(path: String) -> Dictionary:
	for p in [path,path+".bak"]:
		if not FileAccess.file_exists(p): continue
		var value = JSON.parse_string(FileAccess.get_file_as_string(p))
		if value is Dictionary and value.get("version")==1: return value
	return {}
