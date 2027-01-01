extends CharacterBody3D

const SettingsManager := preload("res://scripts/settings_manager.gd")
const TextureFactory := preload("res://scripts/texture_factory.gd")

@export var max_speed := 36.0
@export var reverse_speed := 12.0
@export var acceleration := 24.0
@export var reverse_acceleration := 15.0
@export var brake_strength := 42.0
@export var coast_friction := 10.0
@export var steering_speed := 2.35

var throttle_input := 0.0
var steering_input := 0.0
var brake_input := false
var handbrake_input := false

var speed := 0.0
var current_steer := 0.0
var steering_sensitivity := 1.0
var drift_angle := 0.0

var body_pivot: Node3D
var hood_cam_anchor: Marker3D
var front_left_steer: Node3D
var front_right_steer: Node3D
var wheel_meshes: Array[Node3D] = []
var paint_materials: Array[StandardMaterial3D] = []
var spoiler_node: Node3D

var headlight_spots: Array[SpotLight3D] = []
var headlight_mat: StandardMaterial3D
var taillight_mat: StandardMaterial3D
var reverselight_mat: StandardMaterial3D

var _headlights_enabled := false
var _car_color := Color("#e63946")
var _car_style := SettingsManager.CarStyle.SPORT
var _wheel_spin := 0.0
var _pitch_angle := 0.0
var _roll_angle := 0.0

func _ready() -> void:
	floor_snap_length = 0.45
	_build_car_model()
	apply_style(_car_style, _car_color)
	set_headlights(_headlights_enabled)

func _physics_process(delta: float) -> void:
	var prev_speed := speed

	if brake_input:
		if speed > 0.4:
			speed = move_toward(speed, 0.0, brake_strength * delta)
		elif speed < -0.4:
			speed = move_toward(speed, 0.0, brake_strength * delta)
		else:
			speed = 0.0
	elif throttle_input > 0.05:
		var accel_curve := 1.0 - 0.35 * clampf(absf(speed) / max_speed, 0.0, 1.0)
		speed = move_toward(speed, max_speed, acceleration * accel_curve * throttle_input * delta)
	elif throttle_input < -0.05:
		if speed > 0.5:
			speed = move_toward(speed, 0.0, brake_strength * 0.85 * delta)
		else:
			speed = move_toward(speed, -reverse_speed, reverse_acceleration * -throttle_input * delta)
	else:
		speed = move_toward(speed, 0.0, coast_friction * delta)

	# Smooth steering input
	var target_steer := steering_input * clampf(steering_sensitivity, 0.4, 2.0)
	current_steer = move_toward(current_steer, clampf(target_steer, -1.2, 1.2), 7.5 * delta)

	# Speed-sensitive steering: nimble at low-mid speed, stable at high speed
	var abs_speed := absf(speed)
	var low_speed_factor := clampf(abs_speed / 4.5, 0.0, 1.0)
	var high_speed_damp := lerpf(1.0, 0.62, clampf(abs_speed / max_speed, 0.0, 1.0))
	var handbrake_boost := 1.35 if (handbrake_input and abs_speed > 8.0) else 1.0

	if abs_speed > 0.15:
		var turn_dir := signf(speed)
		rotate_y(-current_steer * steering_speed * low_speed_factor * high_speed_damp * handbrake_boost * turn_dir * delta)

	# Subtle drift slip angle for visual feel
	var target_drift := 0.0
	if handbrake_input and abs_speed > 7.0:
		target_drift = -current_steer * 0.24
		speed = move_toward(speed, 0.0, 6.0 * delta)
	elif abs_speed > 14.0:
		target_drift = -current_steer * 0.06
	drift_angle = lerpf(drift_angle, target_drift, minf(delta * 8.0, 1.0))

	var forward := -global_transform.basis.z
	var move_dir := forward.rotated(Vector3.UP, drift_angle * 0.45)
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed

	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= 26.0 * delta

	move_and_slide()

	# If we hit a wall hard, bleed speed realistically
	if get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			if col.get_normal().y < 0.5:
				speed *= 0.72
				break

	_update_visuals(delta, (speed - prev_speed) / maxf(delta, 0.001))

func _update_visuals(delta: float, accel_rate: float) -> void:
	# Spin wheels
	_wheel_spin += (speed / 0.42) * delta
	for w in wheel_meshes:
		if is_instance_valid(w):
			w.rotation.x = -_wheel_spin

	# Turn front wheels
	var visual_steer := -clampf(current_steer, -1.0, 1.0) * 0.48
	if front_left_steer:
		front_left_steer.rotation.y = visual_steer
	if front_right_steer:
		front_right_steer.rotation.y = visual_steer

	# Body pitch (nose dive on brake, squat on accel) and roll (lean into turn)
	if body_pivot:
		var target_pitch := clampf(-accel_rate * 0.0018, -0.045, 0.045)
		var speed_ratio := clampf(absf(speed) / max_speed, 0.0, 1.0)
		var target_roll := clampf(current_steer * speed_ratio * 0.055 * signf(speed), -0.06, 0.06)
		_pitch_angle = lerpf(_pitch_angle, target_pitch, minf(delta * 10.0, 1.0))
		_roll_angle = lerpf(_roll_angle, target_roll, minf(delta * 10.0, 1.0))
		body_pivot.rotation = Vector3(_pitch_angle, drift_angle * 0.55, _roll_angle)

	# Brake & reverse light brightness
	if taillight_mat:
		var is_braking := brake_input or (throttle_input < -0.05 and speed > 0.5)
		taillight_mat.emission_energy_multiplier = 3.2 if is_braking else (1.1 if _headlights_enabled else 0.35)
	if reverselight_mat:
		var is_reversing := speed < -0.3 or (throttle_input < -0.05 and speed <= 0.3)
		reverselight_mat.emission_enabled = is_reversing
		reverselight_mat.emission_energy_multiplier = 2.6 if is_reversing else 0.0

func set_drive(throttle: float, steering: float, braking: bool, handbrake := false) -> void:
	throttle_input = clampf(throttle, -1.0, 1.0)
	steering_input = clampf(steering, -1.0, 1.0)
	brake_input = braking
	handbrake_input = handbrake

func apply_style(style: int, color: Color) -> void:
	_car_style = style
	_car_color = color
	match style:
		SettingsManager.CarStyle.SPORT:
			max_speed = 38.0
			acceleration = 25.0
			steering_speed = 2.4
			if spoiler_node:
				spoiler_node.visible = true
		SettingsManager.CarStyle.MUSCLE:
			max_speed = 35.0
			acceleration = 29.0
			steering_speed = 2.15
			if spoiler_node:
				spoiler_node.visible = false
		SettingsManager.CarStyle.RALLY:
			max_speed = 33.0
			acceleration = 26.0
			steering_speed = 2.65
			if spoiler_node:
				spoiler_node.visible = true

	for mat in paint_materials:
		mat.albedo_color = color

func set_headlights(enabled: bool) -> void:
	_headlights_enabled = enabled
	for spot in headlight_spots:
		if is_instance_valid(spot):
			spot.visible = enabled
	if headlight_mat:
		headlight_mat.emission_energy_multiplier = 3.0 if enabled else 0.4

func get_speed_kmh() -> int:
	return int(roundf(absf(speed) * 3.6))

func get_gear_label() -> String:
	if speed < -0.4:
		return "R"
	if absf(speed) < 0.35 and absf(throttle_input) < 0.05:
		return "N"
	var kmh := absf(speed) * 3.6
	if kmh < 25.0:
		return "1"
	if kmh < 52.0:
		return "2"
	if kmh < 82.0:
		return "3"
	if kmh < 110.0:
		return "4"
	return "5"

func get_rpm_ratio() -> float:
	var kmh := absf(speed) * 3.6
	if kmh < 1.0:
		return 0.14 + (0.25 if absf(throttle_input) > 0.1 else 0.0)
	var gear_span := 28.0
	var in_gear := fmod(kmh, gear_span) / gear_span
	return clampf(0.28 + in_gear * 0.68, 0.15, 0.98)

func _build_car_model() -> void:
	# Collision shape
	var col := CollisionShape3D.new()
	var col_shape := BoxShape3D.new()
	col_shape.size = Vector3(2.08, 1.35, 4.35)
	col.shape = col_shape
	col.position = Vector3(0, 0.72, 0)
	add_child(col)

	body_pivot = Node3D.new()
	body_pivot.name = "BodyPivot"
	add_child(body_pivot)

	# Clearcoat metallic automotive paint PBR
	var paint_mat := StandardMaterial3D.new()
	paint_mat.albedo_color = _car_color
	paint_mat.metallic = 0.65
	paint_mat.roughness = 0.22
	paint_mat.clearcoat_enabled = true
	paint_mat.clearcoat = 0.88
	paint_mat.clearcoat_roughness = 0.10
	paint_mat.rim_enabled = true
	paint_mat.rim = 0.25
	paint_mat.rim_tint = 0.5
	paint_materials.append(paint_mat)

	# Procedural Carbon Fiber PBR for aero parts
	var carbon_mat := TextureFactory.create_pbr_material("carbon", Color.WHITE, 4.0, true)

	var dark_trim := StandardMaterial3D.new()
	dark_trim.albedo_color = Color("#15181d")
	dark_trim.roughness = 0.68
	dark_trim.metallic = 0.15

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color("#0c1824")
	glass_mat.metallic = 0.9
	glass_mat.roughness = 0.06
	glass_mat.clearcoat_enabled = true
	glass_mat.clearcoat = 1.0

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color("#dce3ec")
	chrome_mat.metallic = 0.94
	chrome_mat.roughness = 0.14

	var caliper_mat := StandardMaterial3D.new()
	caliper_mat.albedo_color = Color("#e11d48")
	caliper_mat.metallic = 0.4
	caliper_mat.roughness = 0.3

	headlight_mat = StandardMaterial3D.new()
	headlight_mat.albedo_color = Color("#fff9e6")
	headlight_mat.emission_enabled = true
	headlight_mat.emission = Color("#fff4c2")
	headlight_mat.emission_energy_multiplier = 0.5

	taillight_mat = StandardMaterial3D.new()
	taillight_mat.albedo_color = Color("#ff2a2a")
	taillight_mat.emission_enabled = true
	taillight_mat.emission = Color("#ff1e1e")
	taillight_mat.emission_energy_multiplier = 0.4

	reverselight_mat = StandardMaterial3D.new()
	reverselight_mat.albedo_color = Color("#eef6ff")
	reverselight_mat.emission_enabled = false
	reverselight_mat.emission = Color("#ffffff")
	reverselight_mat.emission_energy_multiplier = 0.0

	# Lower chassis & carbon side skirts
	_add_mesh_box(body_pivot, Vector3(0, 0.56, 0), Vector3(2.04, 0.50, 4.38), paint_mat)
	_add_mesh_box(body_pivot, Vector3(0, 0.33, 0), Vector3(2.10, 0.14, 4.46), carbon_mat)

	# Wheel arch fenders (flared look)
	for sx in [-0.96, 0.96]:
		_add_mesh_box(body_pivot, Vector3(sx, 0.62, -1.36), Vector3(0.24, 0.28, 0.92), paint_mat)
		_add_mesh_box(body_pivot, Vector3(sx, 0.62, 1.36), Vector3(0.24, 0.28, 0.92), paint_mat)
		# Side intake accent
		_add_mesh_box(body_pivot, Vector3(sx * 1.04, 0.55, 0.55), Vector3(0.06, 0.24, 0.58), dark_trim)

	# Sculpted sloped hood + power bulge
	var hood := _add_mesh_box(body_pivot, Vector3(0, 0.78, -1.26), Vector3(1.88, 0.22, 1.56), paint_mat)
	hood.rotation_degrees.x = 4.8
	var bulge := _add_mesh_box(body_pivot, Vector3(0, 0.86, -1.18), Vector3(0.84, 0.09, 1.18), paint_mat)
	bulge.rotation_degrees.x = 4.8

	# Greenhouse & sloped windshield / rear glass
	_add_mesh_box(body_pivot, Vector3(0, 1.12, 0.28), Vector3(1.56, 0.50, 1.65), glass_mat)
	var front_glass := _add_mesh_box(body_pivot, Vector3(0, 1.06, -0.56), Vector3(1.52, 0.42, 0.64), glass_mat)
	front_glass.rotation_degrees.x = -38.0
	var rear_glass := _add_mesh_box(body_pivot, Vector3(0, 1.06, 1.18), Vector3(1.50, 0.36, 0.78), glass_mat)
	rear_glass.rotation_degrees.x = 28.0

	# Roof panel + shark-fin antenna
	_add_mesh_box(body_pivot, Vector3(0, 1.38, 0.26), Vector3(1.48, 0.08, 1.38), paint_mat)
	var fin := _add_mesh_box(body_pivot, Vector3(0, 1.47, 0.72), Vector3(0.06, 0.12, 0.22), carbon_mat)
	fin.rotation_degrees.x = 18.0

	# Rear deck
	_add_mesh_box(body_pivot, Vector3(0, 0.83, 1.62), Vector3(1.92, 0.22, 1.02), paint_mat)

	# Front grille, carbon splitter & fog lights
	_add_mesh_box(body_pivot, Vector3(0, 0.48, -2.22), Vector3(1.26, 0.24, 0.08), dark_trim)
	_add_mesh_box(body_pivot, Vector3(0, 0.28, -2.25), Vector3(2.04, 0.07, 0.22), carbon_mat)
	for sx in [-0.78, 0.78]:
		_add_mesh_box(body_pivot, Vector3(sx, 0.44, -2.21), Vector3(0.24, 0.10, 0.06), dark_trim)

	# Side mirrors
	_add_mesh_box(body_pivot, Vector3(-1.06, 0.96, -0.45), Vector3(0.24, 0.13, 0.16), carbon_mat)
	_add_mesh_box(body_pivot, Vector3(1.06, 0.96, -0.45), Vector3(0.24, 0.13, 0.16), carbon_mat)

	# Carbon Rear Spoiler
	spoiler_node = Node3D.new()
	spoiler_node.position = Vector3(0, 1.08, 2.02)
	body_pivot.add_child(spoiler_node)
	_add_mesh_box(spoiler_node, Vector3(0, 0.08, 0), Vector3(1.92, 0.06, 0.30), carbon_mat)
	_add_mesh_box(spoiler_node, Vector3(-0.62, -0.06, 0), Vector3(0.08, 0.22, 0.16), dark_trim)
	_add_mesh_box(spoiler_node, Vector3(0.62, -0.06, 0), Vector3(0.08, 0.22, 0.16), dark_trim)

	# Headlights + SpotLight3D with smooth light falloff
	for sx in [-0.72, 0.72]:
		_add_mesh_box(body_pivot, Vector3(sx, 0.62, -2.20), Vector3(0.40, 0.13, 0.08), headlight_mat)
		var spot := SpotLight3D.new()
		spot.position = Vector3(sx, 0.66, -2.28)
		spot.rotation_degrees = Vector3(-5.5, 0.0, 0.0)
		spot.light_color = Color("#fff6de")
		spot.light_energy = 4.6
		spot.spot_range = 52.0
		spot.spot_angle = 38.0
		spot.spot_angle_attenuation = 1.65
		spot.spot_attenuation = 1.45
		spot.shadow_enabled = false
		body_pivot.add_child(spot)
		headlight_spots.append(spot)

	# Full-width LED taillight bar + side clusters + reverse lights
	_add_mesh_box(body_pivot, Vector3(0, 0.68, 2.20), Vector3(1.66, 0.06, 0.06), taillight_mat)
	for sx in [-0.72, 0.72]:
		_add_mesh_box(body_pivot, Vector3(sx, 0.66, 2.20), Vector3(0.42, 0.13, 0.08), taillight_mat)
	for sx in [-0.36, 0.36]:
		_add_mesh_box(body_pivot, Vector3(sx, 0.60, 2.20), Vector3(0.18, 0.08, 0.08), reverselight_mat)

	# Rear diffuser fins + Quad exhaust tips
	_add_mesh_box(body_pivot, Vector3(0, 0.31, 2.22), Vector3(1.65, 0.12, 0.12), carbon_mat)
	for fx in [-0.28, 0.0, 0.28]:
		_add_mesh_box(body_pivot, Vector3(fx, 0.29, 2.26), Vector3(0.05, 0.12, 0.14), carbon_mat)
	for sx in [-0.62, -0.46, 0.46, 0.62]:
		_add_mesh_box(body_pivot, Vector3(sx, 0.30, 2.26), Vector3(0.11, 0.09, 0.14), chrome_mat)

	# Hood camera anchor
	hood_cam_anchor = Marker3D.new()
	hood_cam_anchor.name = "HoodCamAnchor"
	hood_cam_anchor.position = Vector3(0, 1.38, -0.65)
	body_pivot.add_child(hood_cam_anchor)

	# 4 Detailed Wheels
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color("#16181b")
	tire_mat.roughness = 0.88

	front_left_steer = _build_wheel(Vector3(-0.98, 0.40, -1.36), tire_mat, chrome_mat, caliper_mat, true)
	front_right_steer = _build_wheel(Vector3(0.98, 0.40, -1.36), tire_mat, chrome_mat, caliper_mat, false)
	_build_wheel(Vector3(-0.98, 0.40, 1.36), tire_mat, chrome_mat, caliper_mat, true)
	_build_wheel(Vector3(0.98, 0.40, 1.36), tire_mat, chrome_mat, caliper_mat, false)

func _build_wheel(pos: Vector3, tire_mat: Material, rim_mat: Material, caliper_mat: Material, is_left: bool) -> Node3D:
	var steer_pivot := Node3D.new()
	steer_pivot.position = pos
	add_child(steer_pivot)

	# Stationary brake caliper (does not spin with wheel)
	var caliper := MeshInstance3D.new()
	var cal_mesh := BoxMesh.new()
	cal_mesh.size = Vector3(0.09, 0.16, 0.12)
	caliper.mesh = cal_mesh
	caliper.position = Vector3(-0.04 if is_left else 0.04, 0.08, 0.14)
	caliper.material_override = caliper_mat
	steer_pivot.add_child(caliper)

	var spin_pivot := Node3D.new()
	steer_pivot.add_child(spin_pivot)
	wheel_meshes.append(spin_pivot)

	# Tire
	var tire := MeshInstance3D.new()
	var tire_mesh := CylinderMesh.new()
	tire_mesh.top_radius = 0.40
	tire_mesh.bottom_radius = 0.40
	tire_mesh.height = 0.28
	tire_mesh.radial_segments = 22
	tire.mesh = tire_mesh
	tire.rotation.z = PI * 0.5
	tire.material_override = tire_mat
	tire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	spin_pivot.add_child(tire)

	# Inner rim barrel
	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.26
	barrel_mesh.bottom_radius = 0.26
	barrel_mesh.height = 0.29
	barrel_mesh.radial_segments = 16
	barrel.mesh = barrel_mesh
	barrel.rotation.z = PI * 0.5
	barrel.material_override = tire_mat
	spin_pivot.add_child(barrel)

	# 5-Spoke Alloy Rim + Center Cap
	var side_x := -0.145 if is_left else 0.145
	for i in range(5):
		var angle := (float(i) / 5.0) * TAU
		var spoke := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.03, 0.24, 0.055)
		spoke.mesh = sm
		spoke.position = Vector3(side_x, sin(angle) * 0.12, cos(angle) * 0.12)
		spoke.rotation.x = -angle
		spoke.material_override = rim_mat
		spin_pivot.add_child(spoke)

	var hub := MeshInstance3D.new()
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.075
	hub_mesh.bottom_radius = 0.075
	hub_mesh.height = 0.31
	hub_mesh.radial_segments = 12
	hub.mesh = hub_mesh
	hub.rotation.z = PI * 0.5
	hub.material_override = rim_mat
	spin_pivot.add_child(hub)

	return steer_pivot

func _add_mesh_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(node)
	return node
