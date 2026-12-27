@tool
extends EditorPlugin

## Folders whose raw .svg files are packed into exports, so
## [SvgShapeLoader] can read them at runtime. (Godot otherwise only exports
## the imported texture.)
const FOLDERS_SETTING := "xr_shape_draw/svg_shape_folders"

var _export_plugin : SvgShapeExportPlugin


func _enter_tree() -> void:
	if not ProjectSettings.has_setting(FOLDERS_SETTING):
		ProjectSettings.set_setting(FOLDERS_SETTING, PackedStringArray(["res://shapes"]))
	ProjectSettings.set_initial_value(FOLDERS_SETTING, PackedStringArray(["res://shapes"]))
	ProjectSettings.add_property_info({
		"name": FOLDERS_SETTING,
		"type": TYPE_PACKED_STRING_ARRAY,
		"hint": PROPERTY_HINT_TYPE_STRING,
		"hint_string": "%d/%d:" % [TYPE_STRING, PROPERTY_HINT_DIR],
	})
	_export_plugin = SvgShapeExportPlugin.new()
	add_export_plugin(_export_plugin)


func _exit_tree() -> void:
	remove_export_plugin(_export_plugin)
	_export_plugin = null


class SvgShapeExportPlugin extends EditorExportPlugin:
	func _get_name() -> String:
		return "XRShapeDrawSvg"

	func _export_begin(_features : PackedStringArray, _is_debug : bool, _path : String, _flags : int) -> void:
		var folders : PackedStringArray = ProjectSettings.get_setting(FOLDERS_SETTING, PackedStringArray(["res://shapes"]))
		for folder in folders:
			_add_folder(folder)
		# The bundled examples are the fallback while res://shapes doesn't exist.
		if not DirAccess.dir_exists_absolute("res://shapes"):
			_add_folder("res://addons/xr_shape_draw/example_shapes")

	func _add_folder(folder : String) -> void:
		if not DirAccess.dir_exists_absolute(folder):
			return
		for file in DirAccess.get_files_at(folder):
			if file.get_extension().to_lower() == "svg":
				var path := folder.path_join(file)
				add_file(path, FileAccess.get_file_as_bytes(path), false)
		for dir in DirAccess.get_directories_at(folder):
			_add_folder(folder.path_join(dir))
