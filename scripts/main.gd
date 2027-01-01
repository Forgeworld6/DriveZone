extends Node3D

const SettingsManager := preload("res://scripts/settings_manager.gd")
const CarScript := preload("res://scripts/car_controller.gd")
const WorldScript := preload("res://scripts/world_builder.gd")
const HudScript := preload("res://scripts/hud.gd")
const AudioScript := preload("res://scripts/audio_manager.gd")
const MotionBlurScript := preload("res://scripts/motion_blur.gd")

var settings: SettingsManager
var world: Node3D
var car: CharacterBody3D
var camera: Camera3D
var hud: CanvasLayer
var audio: Node
var motion_blur: CanvasLayer

var checkpoints: Array[Vector3] = []
var checkpoint_index := 0
var lap_time := 0.0
var reset_key_was_pressed := false
var cam_key_was_pressed := false
var lights_key_was_pressed := false

const SPAWN_POS := Vector3(0.0, 0.12, 62.0)

func _ready() -> void:
	settings = SettingsManager.new()
	settings.load_settings()

	world = WorldScript.new()
	world.name = "World"
	add_child(world)
	world.build_world()
	checkpoints = world.get_checkpoints()

	car = CarScript.new()
	car.name = "PlayerCar"
	car.position = SPAWN_POS
	add_child(car)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 68.0
	camera.far = 420.0
	camera.current = true
	add_child(camera)
	camera.global_position = SPAWN_POS + Vector3(0, 5.5, 9.5)

	audio = AudioScript.new()
	audio.name = "AudioManager"
	add_child(audio)

	motion_blur = MotionBlurScript.new()
	motion_blur.name = "MotionBlur"
	add_child(motion_blur)

	hud = HudScript.new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(settings)
	hud.reset_requested.connect(_reset_car)
	hud.camera_cycle_requested.connect(_cycle_camera)
	hud.headlights_toggle_requested.connect(_toggle_headlights)
	hud.settings_changed.connect(_apply_all_settings)

	_apply_all_settings()
	if not checkpoints.is_empty():
		world.update_checkpoint_visual(checkpoints[0], 0.0)
	hud.show_toast("Welcome to Drive Zone! Follow the blue beacon.", 3.5)

func _physics_process(delta: float) -> void:
	if car == null or hud == null:
		return

	# Combine Multi-Touch HUD + Keyboard inputs
	var throttle: float = hud.touch_throttle
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		throttle += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		throttle -= 1.0

	var steering: float = hud.touch_steering
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steering -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steering += 1.0

	var braking: bool = hud.touch_brake or Input.is_key_pressed(KEY_SPACE)
	var handbrake: bool = Input.is_key_pressed(KEY_SHIFT)

	car.set_drive(throttle, steering, braking, handbrake)

	# Keyboard shortcuts (R = reset, C = camera, L = headlights)
	var r_down := Input.is_key_pressed(KEY_R)
	if r_down and not reset_key_was_pressed:
		_reset_car()
	reset_key_was_pressed = r_down

	var c_down := Input.is_key_pressed(KEY_C)
	if c_down and not cam_key_was_pressed:
		_cycle_camera()
	cam_key_was_pressed = c_down

	var l_down := Input.is_key_pressed(KEY_L)
	if l_down and not lights_key_was_pressed:
		_toggle_headlights()
	lights_key_was_pressed = l_down

	lap_time += delta
	_check_checkpoints()

func _process(delta: float) -> void:
	if car == null or camera == null:
		return

	_update_camera(delta)

	if not checkpoints.is_empty():
		world.update_checkpoint_visual(checkpoints[checkpoint_index], delta)

	if audio:
		audio.set_rpm_ratio(car.get_rpm_ratio())

	if motion_blur:
		motion_blur.update_blur(absf(car.speed) / maxf(car.max_speed, 1.0), car.current_steer)

	var wp_angle := 0.0
	if not checkpoints.is_empty():
		var to_cp := checkpoints[checkpoint_index] - car.global_position
		to_cp.y = 0.0
		if to_cp.length_squared() > 0.1:
			var forward := -car.global_transform.basis.z
			forward.y = 0.0
			wp_angle = forward.signed_angle_to(to_cp.normalized(), Vector3.UP)
			wp_angle = -wp_angle

	if hud:
		hud.update_telemetry(
			car.get_speed_kmh(),
			car.get_gear_label(),
			car.get_rpm_ratio(),
			checkpoint_index,
			checkpoints.size(),
			lap_time,
			settings.best_lap_time,
			wp_angle
		)

func _update_camera(delta: float) -> void:
	match settings.camera_mode:
		SettingsManager.CameraMode.HOOD:
			if car.hood_cam_anchor:
				camera.global_transform = car.hood_cam_anchor.global_transform
				camera.fov = lerpf(camera.fov, 74.0, minf(delta * 8.0, 1.0))
		SettingsManager.CameraMode.FAR_CHASE:
			var speed_fov := 68.0 + clampf(absf(car.speed) / 38.0, 0.0, 1.0) * 10.0
			camera.fov = lerpf(camera.fov, speed_fov, minf(delta * 5.0, 1.0))
			var desired_far: Vector3 = car.global_position + car.global_transform.basis * Vector3(0.0, 7.2, 13.5)
			camera.global_position = camera.global_position.lerp(desired_far, minf(delta * 6.5, 1.0))
			camera.look_at(car.global_position + Vector3(0.0, 1.4, 0.0), Vector3.UP)
		_:
			var speed_fov := 66.0 + clampf(absf(car.speed) / 38.0, 0.0, 1.0) * 9.0
			camera.fov = lerpf(camera.fov, speed_fov, minf(delta * 5.0, 1.0))
			var desired: Vector3 = car.global_position + car.global_transform.basis * Vector3(0.0, 4.4, 8.6)
			camera.global_position = camera.global_position.lerp(desired, minf(delta * 7.5, 1.0))
			camera.look_at(car.global_position + Vector3(0.0, 1.25, 0.0), Vector3.UP)

func _check_checkpoints() -> void:
	if checkpoints.is_empty():
		return
	var dist := Vector2(car.global_position.x, car.global_position.z).distance_to(
		Vector2(checkpoints[checkpoint_index].x, checkpoints[checkpoint_index].z)
	)
	if dist < 5.2:
		if audio:
			audio.play_checkpoint_chime()
		checkpoint_index += 1
		if checkpoint_index >= checkpoints.size():
			checkpoint_index = 0
			var finished_time := lap_time
			lap_time = 0.0
			if settings.best_lap_time <= 0.0 or finished_time < settings.best_lap_time:
				settings.best_lap_time = finished_time
				settings.save_settings()
				hud.show_toast("NEW BEST LAP: %.1fs!" % finished_time, 3.5)
			else:
				hud.show_toast("Circuit Complete! Time: %.1fs" % finished_time, 3.0)
		else:
			hud.show_toast("Checkpoint %d / %d" % [checkpoint_index, checkpoints.size()], 1.8)

func _reset_car() -> void:
	if car == null:
		return
	car.global_position = SPAWN_POS
	car.rotation = Vector3.ZERO
	car.velocity = Vector3.ZERO
	car.speed = 0.0
	car.current_steer = 0.0
	lap_time = 0.0
	checkpoint_index = 0
	if hud:
		hud.show_toast("Car reset to start.", 2.0)

func _cycle_camera() -> void:
	settings.camera_mode = (settings.camera_mode + 1) % 3
	settings.save_settings()
	hud.refresh_from_settings()
	var names := ["Chase Camera", "Far Chase Camera", "Hood Camera"]
	hud.show_toast(names[settings.camera_mode], 1.6)

func _toggle_headlights() -> void:
	settings.headlights_on = not settings.headlights_on
	settings.save_settings()
	car.set_headlights(settings.headlights_on)
	hud.show_toast("Headlights: ON" if settings.headlights_on else "Headlights: OFF", 1.5)

func _apply_all_settings() -> void:
	if car:
		car.steering_sensitivity = settings.steering_sensitivity
		car.apply_style(settings.car_style, settings.get_car_color())
		var auto_lights := settings.headlights_on or (settings.time_of_day == SettingsManager.TimeOfDay.NIGHT)
		car.set_headlights(auto_lights)
	if world:
		world.apply_atmosphere(settings.time_of_day, settings.quality_level)
	if audio:
		audio.set_audio_settings(settings.sound_enabled, settings.master_volume)
	if motion_blur:
		motion_blur.set_blur_enabled(settings.motion_blur_enabled and settings.quality_level != SettingsManager.QualityLevel.LOW)
