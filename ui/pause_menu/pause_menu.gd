extends CanvasLayer
## In-game pause menu.
##
## Registered as the "PauseMenu" autoload, so it works in every scene,
## including one started straight from the editor with F6.

## Set to false while a scene that should not be pausable is running
## (the scene launcher does this).
var enabled: bool = true

var _mouse_mode_before: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

@onready var _scene_label: Label = %SceneLabel
@onready var _resume_button: Button = %ResumeButton
@onready var _restart_button: Button = %RestartButton
@onready var _launcher_button: Button = %LauncherButton
@onready var _quit_button: Button = %QuitButton


func _ready() -> void:
	hide()
	_resume_button.pressed.connect(close)
	_restart_button.pressed.connect(_on_restart_pressed)
	_launcher_button.pressed.connect(_on_launcher_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"pause"):
		return
	if is_open():
		close()
	elif enabled:
		open()
	else:
		return
	get_viewport().set_input_as_handled()


func is_open() -> bool:
	return visible


func open() -> void:
	if is_open():
		return
	var scene := get_tree().current_scene
	_scene_label.text = scene.scene_file_path if scene != null else ""
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	show()
	_resume_button.grab_focus()


func close() -> void:
	if not is_open():
		return
	hide()
	get_tree().paused = false
	Input.mouse_mode = _mouse_mode_before


func _on_restart_pressed() -> void:
	close()
	get_tree().reload_current_scene()


func _on_launcher_pressed() -> void:
	close()
	var main_scene: String = ProjectSettings.get_setting("application/run/main_scene")
	get_tree().change_scene_to_file(main_scene)


func _on_quit_pressed() -> void:
	get_tree().quit()
