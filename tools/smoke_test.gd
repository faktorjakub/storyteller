extends SceneTree
## Smoke test for the basics: launcher, sample room, player movement, look,
## crouch, jump, interaction and the pause menu.
##
## Run it through tools/run_hidden.py so no window appears and the real mouse
## cannot interfere (see that file), from the project folder:
##
##   python tools/run_hidden.py <godot.exe> --path . --disable-vsync --fixed-fps 60 --script tools/smoke_test.gd
##
## Add "-- --shots=<folder>" at the end to also save screenshots there.
## It also runs with plain "--headless", minus the mouse-look checks and
## screenshots. Exit code is 0 when everything passed.

const LAUNCHER := "res://ui/scene_launcher/scene_launcher.tscn"

var _shots_dir := ""
var _fails := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots_dir = arg.trim_prefix("--shots=")
	if DisplayServer.get_name() == "headless":
		_shots_dir = ""
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _shot(file: String) -> void:
	if _shots_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots_dir.path_join(file))
	# Leave the render callback before the test touches the scene again.
	await process_frame


func _action(action: String, pressed := true) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _tap(action: String) -> void:
	_action(action)
	await _frames(3)
	_action(action, false)


## Teleports the player and points the view. Yaw 0 looks along -Z, 180 along +Z.
func _place(player: CharacterBody3D, position: Vector3, yaw_degrees: float, pitch_degrees := 0.0) -> void:
	player.global_position = position
	player.velocity = Vector3.ZERO
	player.set("_yaw", deg_to_rad(yaw_degrees))
	player.set("_pitch", deg_to_rad(pitch_degrees))
	player.reset_physics_interpolation()
	await _ticks(5)
	await _frames(2)


func _run() -> void:
	var pause_menu := root.get_node("PauseMenu")

	print("launcher")
	change_scene_to_file(LAUNCHER)
	await _frames(5)
	var list := current_scene.get_node("%LevelList")
	_check(list.get_child_count() >= 1, "launcher lists the levels (found %d)" % list.get_child_count())
	_check(not pause_menu.enabled, "pause menu disabled in launcher")
	await _tap("pause")
	_check(not paused, "Esc does nothing in launcher")
	await _shot("1_launcher.png")

	print("sample room")
	change_scene_to_file("res://levels/sample_room/sample_room.tscn")
	await _frames(5)
	await _ticks(30)
	_check(current_scene.name == "SampleRoom", "sample room loaded")
	var player := current_scene.get_node("Player") as CharacterBody3D
	var camera := player.get_node("Head/Camera") as Camera3D
	var interactor := player.get_node("Head/Camera/Interactor")
	var capsule := (player.get_node("Collision") as CollisionShape3D).shape as CapsuleShape3D
	var prompt := player.get_node("HUD/%Prompt") as Label
	_check(pause_menu.enabled, "pause menu enabled in level")
	_check(player.is_on_floor(), "player stands on the floor (y=%.3f)" % player.global_position.y)
	_check(absf(camera.global_position.y - 1.65) < 0.02, "eye height 1.65 (is %.3f)" % camera.global_position.y)
	_check(root.get_camera_3d() == camera, "player camera is current")
	_check(not prompt.visible, "no prompt when aiming at nothing")
	await _shot("2_start.png")

	print("walk and sprint")
	await _place(player, Vector3(-3.5, 0, -2.4), -90)  # facing +X, 7 m of free floor
	var start := player.global_position
	Input.action_press("move_forward")
	await _ticks(60)
	var walked := player.global_position - start
	_check(walked.length() > 2.3 and walked.length() < 3.1, "walked %.2f m in 1 s (walk_speed 3)" % walked.length())
	_check(walked.normalized().dot(Vector3.RIGHT) > 0.99, "moved along the facing direction")
	await _place(player, Vector3(-3.5, 0, -2.4), -90)
	Input.action_press("sprint")
	await _ticks(50)
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	_check(absf(speed - 5.5) < 0.1, "sprint speed %.2f m/s (sprint_speed 5.5)" % speed)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _ticks(30)

	print("look")
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		await _place(player, Vector3(0, 0, 0.5), 0)
		var yaw_before := camera.global_rotation.y
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(100, 50)
		motion.screen_relative = Vector2(100, 50)
		Input.parse_input_event(motion)
		await _frames(3)
		var turned := rad_to_deg(angle_difference(camera.global_rotation.y, yaw_before))
		var pitched := rad_to_deg(camera.global_rotation.x)
		_check(absf(turned - 12.0) < 0.1, "mouse 100 px right turns 12 deg right (turned %.2f)" % turned)
		_check(absf(pitched + 6.0) < 0.1, "mouse 50 px down looks 6 deg down (pitched %.2f)" % pitched)
	else:
		print("  (mouse cannot be captured in this mode, skipped)")

	print("crouch")
	await _place(player, Vector3(0, 0, 0.5), 0)
	Input.action_press("crouch")
	await _ticks(30)
	await _frames(2)
	_check(is_equal_approx(capsule.height, 1.1), "collider shrinks to 1.1 (is %.2f)" % capsule.height)
	_check(absf(camera.global_position.y - 0.95) < 0.03, "eye height 0.95 crouched (is %.3f)" % camera.global_position.y)
	# The low opening in the divider: x 4..4.3, z 1.6..2.6, 1.2 m high.
	await _place(player, Vector3(3.4, 0, 2.1), -90)
	Input.action_press("move_forward")
	await _ticks(25)
	Input.action_release("move_forward")
	Input.action_release("crouch")
	await _ticks(20)
	_check(player.global_position.x > 4.0 and player.global_position.x < 4.35, "stopped inside the opening (x=%.2f)" % player.global_position.x)
	_check(capsule.height < 1.15, "cannot stand up under the lintel (height %.2f)" % capsule.height)
	await _shot("3_crawl_opening.png")
	Input.action_press("move_forward")
	await _ticks(60)
	Input.action_release("move_forward")
	await _ticks(20)
	_check(player.global_position.x > 4.6, "crawled into the second room (x=%.2f)" % player.global_position.x)
	_check(is_equal_approx(capsule.height, 1.8), "stands up again once clear (height %.2f)" % capsule.height)

	print("ramp and jump")
	Input.action_press("move_forward")
	await _ticks(110)
	Input.action_release("move_forward")
	await _ticks(10)
	_check(absf(player.global_position.y - 0.6) < 0.05, "walked up the ramp onto the platform (y=%.2f)" % player.global_position.y)
	await _shot("4_second_room.png")
	var base := player.global_position.y
	var peak := base
	Input.action_press("jump")
	for i in 60:
		await physics_frame
		peak = maxf(peak, player.global_position.y)
	Input.action_release("jump")
	_check(absf((peak - base) - 0.8) < 0.08, "jump height %.2f m (jump_height 0.8)" % (peak - base))

	print("interact")
	var spot := current_scene.get_node("Lights/DisplaySpotRealtime") as Light3D
	await _place(player, Vector3(2.2, 0, 1.75), 180, -16)  # in front of the switch
	_check(interactor.focused != null, "switch is focused")
	_check(prompt.visible and prompt.text == "[E] Turn light off", "prompt reads '%s'" % prompt.text)
	await _shot("5_switch_prompt.png")
	await _tap("interact")
	_check(not spot.visible, "interact switches the light off")
	_check(prompt.text == "[E] Turn light on", "prompt updates to '%s'" % prompt.text)
	await _place(player, Vector3(5.0, 0, -2.0), 90)  # facing the divider wall
	_check(interactor.focused == null, "nothing focused when facing a wall")

	print("pause menu")
	await _tap("pause")
	_check(paused and pause_menu.visible, "Esc pauses and shows the menu")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "mouse released while paused")
	await _shot("6_pause_menu.png")
	await _tap("pause")
	_check(not paused and not pause_menu.visible, "Esc again resumes")
	pause_menu.open()
	await _frames(2)
	(pause_menu.get_node("%RestartButton") as Button).pressed.emit()
	await _frames(5)
	_check(not paused and current_scene.name == "SampleRoom", "restart reloads the scene")
	_check((current_scene.get_node("Lights/DisplaySpotRealtime") as Light3D).visible, "restart resets the light")
	pause_menu.open()
	await _frames(2)
	(pause_menu.get_node("%LauncherButton") as Button).pressed.emit()
	await _frames(5)
	_check(current_scene.name == "SceneLauncher" and not paused, "back to the scene list")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "mouse visible in launcher")

	print("RESULT: %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(1 if _fails > 0 else 0)
