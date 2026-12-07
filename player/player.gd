class_name Player
extends CharacterBody3D
## First-person player: walk, sprint, jump, crouch, look and interact.
##
## Self-contained. Instance player.tscn anywhere in a level and run the scene.
## The scene origin is at the feet and the player starts out facing its own -Z
## axis, so rotate the instance around Y to choose the starting direction.

@export_group("Movement")
@export var walk_speed: float = 3.0
@export var sprint_speed: float = 5.5
@export var crouch_speed: float = 1.6
## How quickly the player reaches the target speed on the ground. Higher is snappier.
@export var ground_acceleration: float = 10.0
## Same, while airborne. Low values give little air control.
@export var air_acceleration: float = 2.0
## Height of a jump in metres, at the project's default gravity.
@export var jump_height: float = 0.8

@export_group("Look")
## Degrees turned per pixel of mouse travel.
@export var mouse_sensitivity: float = 0.12
## Degrees turned per second at full stick deflection.
@export var gamepad_sensitivity: float = 160.0
## How far up and down the player can look.
@export_range(0.0, 89.0, 1.0, "suffix:°") var pitch_limit: float = 85.0
@export var invert_y: bool = false

@export_group("Stance")
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.1
## Distance from the top of the collider down to the eyes.
@export var eye_drop: float = 0.15
## Metres per second the collider grows or shrinks when changing stance.
@export var stance_speed: float = 4.0

var _yaw: float = 0.0
var _pitch: float = 0.0
var _height: float = 0.0
var _crouching: bool = false

@onready var _collision: CollisionShape3D = $Collision
@onready var _capsule: CapsuleShape3D = _collision.shape as CapsuleShape3D
@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera
@onready var _interactor: Interactor = $Head/Camera/Interactor
@onready var _stand_check: ShapeCast3D = $StandCheck
@onready var _hud: PlayerHUD = $HUD


func _ready() -> void:
	_yaw = global_rotation.y
	_height = stand_height
	_apply_height()

	# Sweeps from the top of the crouched collider up to standing height, to
	# tell whether there is room to stand up.
	_stand_check.position.y = crouch_height - _capsule.radius
	_stand_check.target_position = Vector3(0.0, stand_height - crouch_height, 0.0)

	# The camera is placed by hand every rendered frame (see _update_camera),
	# so it must not inherit the body's transform.
	_camera.top_level = true
	_update_camera()

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			# screen_relative ignores window stretch, so sensitivity is the
			# same at every resolution.
			_look((event as InputEventMouseMotion).screen_relative * mouse_sensitivity)
	elif event is InputEventMouseButton:
		# Clicking the window takes the mouse back after it was released.
		if event.is_pressed() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	if not stick.is_zero_approx():
		_look(stick * gamepad_sensitivity * delta)

	_update_camera()

	var target := _interactor.focused
	_hud.set_prompt(target.prompt if target != null else "")


func _physics_process(delta: float) -> void:
	global_rotation = Vector3(0.0, _yaw, 0.0)
	_update_stance(delta)

	if is_on_floor():
		if Input.is_action_just_pressed(&"jump") and not _crouching:
			velocity.y = sqrt(2.0 * get_gravity().length() * jump_height)
	else:
		velocity += get_gravity() * delta

	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var wanted := Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y) * _target_speed()
	var acceleration := ground_acceleration if is_on_floor() else air_acceleration
	var weight := 1.0 - exp(-acceleration * delta)
	velocity.x = lerpf(velocity.x, wanted.x, weight)
	velocity.z = lerpf(velocity.z, wanted.z, weight)

	move_and_slide()


## Turns the view by [param amount] degrees: x to the right, y downwards.
func _look(amount: Vector2) -> void:
	_yaw = wrapf(_yaw - deg_to_rad(amount.x), -PI, PI)
	var pitch_change := deg_to_rad(amount.y) * (1.0 if invert_y else -1.0)
	var limit := deg_to_rad(pitch_limit)
	_pitch = clampf(_pitch + pitch_change, -limit, limit)


## Physics interpolation smooths the body between physics ticks, but would add
## lag to mouse look. So the camera takes its position from the interpolated
## head and its rotation straight from the latest input.
func _update_camera() -> void:
	var eye := _head.get_global_transform_interpolated().origin
	_camera.global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0.0)), eye)


func _target_speed() -> float:
	if _crouching:
		return crouch_speed
	if Input.is_action_pressed(&"sprint"):
		return sprint_speed
	return walk_speed


func _update_stance(delta: float) -> void:
	if Input.is_action_pressed(&"crouch"):
		_crouching = true
	elif _crouching and not _stand_check.is_colliding():
		_crouching = false

	var target_height := crouch_height if _crouching else stand_height
	if not is_equal_approx(_height, target_height):
		_height = move_toward(_height, target_height, stance_speed * delta)
		_apply_height()


## Resizes the collider from the feet up and keeps the eyes near its top.
func _apply_height() -> void:
	_capsule.height = _height
	_collision.position.y = _height * 0.5
	_head.position.y = _height - eye_drop
