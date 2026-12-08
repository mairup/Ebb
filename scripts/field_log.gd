class_name FieldLog
extends RefCounted

## Keep the last complete generation if a write or rename is interrupted.
const SLOT := "user://ebb_field_survey_v1.dat"
const FORMAT := 1


static func read_slot(path: String = SLOT) -> Dictionary:
	for name: String in [path, path + ".bak", path + ".tmp"]:
		if not FileAccess.file_exists(name):
			continue
		var file := FileAccess.open(name, FileAccess.READ)
		if file == null:
			continue
		var record: Variant = file.get_var(false)
		if record is Dictionary and record.get("format") == FORMAT and record.get("seed") is int and record.get("chapter") is int and record.chapter > 0:
			return record
	return {}


static func write_slot(data: Dictionary, path: String = SLOT) -> bool:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	data["format"] = FORMAT
	file.store_var(data, false)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return false
	var backup := path + ".bak"
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
			return false
		if DirAccess.rename_absolute(path, backup) != OK:
			return false
	return DirAccess.rename_absolute(temp, path) == OK
