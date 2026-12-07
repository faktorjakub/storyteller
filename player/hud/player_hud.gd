class_name PlayerHUD
extends CanvasLayer
## The player's on-screen overlay: a crosshair and the interaction prompt.

@onready var _crosshair: Control = %Crosshair
@onready var _prompt: Label = %Prompt

var _interact_key: String = ""


func _ready() -> void:
	_interact_key = _key_name(&"interact")
	set_prompt("")


## Shows "[key] text" under the crosshair. An empty [param text] hides it.
func set_prompt(text: String) -> void:
	var has_prompt := not text.is_empty()
	_prompt.visible = has_prompt
	_crosshair.modulate.a = 1.0 if has_prompt else 0.5
	if has_prompt:
		_prompt.text = "[%s] %s" % [_interact_key, text]


## Name of the first keyboard key bound to [param action], e.g. "E".
static func _key_name(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return (event as InputEventKey).as_text_physical_keycode()
	return "?"
