extends Control
## Development start screen and the project's main scene: lists every scene
## under [constant LEVELS_DIR] and runs the one you pick.
##
## Folders whose name starts with "_" are skipped, so pieces of a level that
## are not playable on their own can live in e.g. levels/my_level/_parts/.

const LEVELS_DIR: String = "res://levels"

@onready var _title: Label = %Title
@onready var _level_list: VBoxContainer = %LevelList
@onready var _empty_label: Label = %EmptyLabel
@onready var _quit_button: Button = %QuitButton


func _ready() -> void:
	PauseMenu.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_title.text = ProjectSettings.get_setting("application/config/name")
	_quit_button.pressed.connect(get_tree().quit)

	var scenes := _find_scenes(LEVELS_DIR)
	for path in scenes:
		_add_scene_button(path)
	_empty_label.visible = scenes.is_empty()

	if _level_list.get_child_count() > 0:
		(_level_list.get_child(0) as Button).grab_focus()
	else:
		_quit_button.grab_focus()


func _exit_tree() -> void:
	PauseMenu.enabled = true


func _add_scene_button(path: String) -> void:
	var button := Button.new()
	var relative_path := path.trim_prefix(LEVELS_DIR + "/")
	button.text = "%s    (%s)" % [path.get_file().get_basename().capitalize(), relative_path]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 48.0
	button.pressed.connect(get_tree().change_scene_to_file.bind(path))
	_level_list.add_child(button)


## Returns the paths of all .tscn files in [param directory] and below, sorted.
static func _find_scenes(directory: String) -> PackedStringArray:
	var scenes: PackedStringArray = []
	# ResourceLoader.list_directory also works in exported builds, where the
	# files on disk are renamed and DirAccess would not find them.
	for entry in ResourceLoader.list_directory(directory):
		if entry.ends_with("/"):
			if not entry.begins_with("_"):
				scenes.append_array(_find_scenes(directory.path_join(entry.trim_suffix("/"))))
		elif entry.get_extension() == "tscn":
			scenes.append(directory.path_join(entry))
	scenes.sort()
	return scenes
