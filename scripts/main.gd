extends Node3D

var car: DriveZoneCar
var camera: Camera3D
var speed_label: Label
var mission_label: Label
var touch_state := {"left": false, "right": false, "accelerate": false, "brake": false, "reverse": false}
var checkpoint_index := 0
var reset_key_was_pressed := false
var checkpoints: Array[Vector3] = []

func _ready() -> void:
    _build_environment()
    _build_car()
    _build_camera()
    _build_hud()
    _build_checkpoints()
    _set_message("Explore the town and reach the blue checkpoints")

func _physics_process(_delta: float) -> void:
    if car == null:
        return
    var throttle := 0.0
    if touch_state.accelerate or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
        throttle += 1.0
    if touch_state.reverse or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
        throttle -= 1.0
    var steering := 0.0
    if touch_state.left or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
        steering -= 1.0
    if touch_state.right or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
        steering += 1.0
    var braking: bool = bool(touch_state["brake"]) or Input.is_key_pressed(KEY_SPACE)
    car.set_drive(throttle, steering, braking)
    var reset_key_pressed := Input.is_key_pressed(KEY_R)
    if reset_key_pressed and not reset_key_was_pressed:
        _reset_car()
    reset_key_was_pressed = reset_key_pressed
    if speed_label:
        speed_label.text = "%03d km/h" % int(absf(car.speed) * 3.6)
    _check_checkpoint()

func _build_environment() -> void:
    var world_env := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    env.sky = Sky.new()
    env.sky.sky_material = ProceduralSkyMaterial.new()
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.72, 0.78, 0.86)
    env.ambient_light_energy = 0.8
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world_env.environment = env
    add_child(world_env)

    var sunlight := DirectionalLight3D.new()
    sunlight.name = "Sunlight"
    sunlight.rotation_degrees = Vector3(-48, -32, 0)
    sunlight.light_energy = 1.25
    sunlight.shadow_enabled = true
    add_child(sunlight)

    _box("Ground", Vector3(0, -0.7, 0), Vector3(150, 1, 150), Color(0.32, 0.52, 0.31), true)
    # A compact crossroad layout with a loop road.
    _box("Main road", Vector3(0, -0.12, 0), Vector3(13, 0.2, 112), Color(0.16, 0.18, 0.20), false)
    _box("Cross road", Vector3(0, -0.10, 0), Vector3(112, 0.2, 13), Color(0.16, 0.18, 0.20), false)
    _box("North road", Vector3(0, -0.1, -43), Vector3(78, 0.2, 10), Color(0.16, 0.18, 0.20), false)
    _box("South road", Vector3(0, -0.1, 43), Vector3(78, 0.2, 10), Color(0.16, 0.18, 0.20), false)
    _add_road_markings()
    _add_buildings()
    _add_trees()

func _add_road_markings() -> void:
    for z in range(-52, 53, 8):
        _box("Road dash", Vector3(0, 0.02, z), Vector3(0.22, 0.035, 3.2), Color(0.92, 0.88, 0.68), false)
    for x in range(-50, 51, 8):
        _box("Road dash", Vector3(x, 0.02, 0), Vector3(3.2, 0.035, 0.22), Color(0.92, 0.88, 0.68), false)

func _add_buildings() -> void:
    var positions := [
        Vector3(-20, 0, -22), Vector3(-34, 0, -22), Vector3(20, 0, -22),
        Vector3(34, 0, -22), Vector3(-22, 0, 22), Vector3(22, 0, 22),
        Vector3(-35, 0, 22), Vector3(35, 0, 22), Vector3(-22, 0, 57),
        Vector3(22, 0, 57), Vector3(-38, 0, -55), Vector3(38, 0, -55)
    ]
    var colors := [Color("#d8c6a5"), Color("#a9bdc8"), Color("#d2a59a"), Color("#c8c9b8")]
    for i in range(positions.size()):
        var h := 5.0 + float((i * 7) % 5)
        _box("Town building", positions[i] + Vector3(0, h * 0.5, 0), Vector3(9, h, 9), colors[i % colors.size()], true)
        _box("Flat roof", positions[i] + Vector3(0, h + 0.15, 0), Vector3(9.3, 0.3, 9.3), Color(0.25, 0.29, 0.32), false)

func _add_trees() -> void:
    var spots := [
        Vector3(-55, 0, -35), Vector3(-58, 0, -12), Vector3(-55, 0, 20),
        Vector3(55, 0, -35), Vector3(58, 0, -12), Vector3(55, 0, 20),
        Vector3(-52, 0, 55), Vector3(52, 0, 55), Vector3(-65, 0, 5), Vector3(65, 0, 5)
    ]
    for p in spots:
        var trunk := _cylinder("Tree trunk", p + Vector3(0, 1.2, 0), 0.35, 2.4, Color("#76543b"))
        var crown := _sphere("Tree crown", p + Vector3(0, 3.1, 0), 1.8, Color("#4d8050"))
        add_child(trunk)
        trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
        crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _build_car() -> void:
    car = DriveZoneCar.new()
    car.name = "PlayerCar"
    car.position = Vector3(0, -0.15, 26)
    car.floor_snap_length = 0.4
    add_child(car)
    _box("Car body", Vector3(0, 0.65, 0), Vector3(2.1, 0.75, 4.0), Color("#e5e9ed"), false, car)
    _box("Car cabin", Vector3(0, 1.28, 0.15), Vector3(1.55, 0.65, 1.9), Color("#6c899b"), false, car)
    for x in [-1.05, 1.05]:
        for z in [-1.25, 1.25]:
            var wheel := _cylinder("Wheel", Vector3(x, 0.35, z), 0.42, 0.25, Color("#202326"))
            wheel.rotation.z = PI * 0.5
            car.add_child(wheel)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(2.0, 1.5, 3.8)
    collision.shape = shape
    collision.position.y = 0.7
    car.add_child(collision)

func _build_camera() -> void:
    camera = Camera3D.new()
    camera.name = "FollowCamera"
    camera.position = Vector3(0, 6.5, 10)
    camera.rotation_degrees = Vector3(-20, 180, 0)
    camera.current = true
    car.add_child(camera)

func _process(delta: float) -> void:
    if camera and car:
        var desired := car.global_position + car.global_transform.basis * Vector3(0, 6.5, 10)
        camera.global_position = camera.global_position.lerp(desired, minf(delta * 4.0, 1.0))
        camera.look_at(car.global_position + Vector3(0, 1.0, 0), Vector3.UP)

func _build_checkpoints() -> void:
    checkpoints = [Vector3(0, 0.2, -38), Vector3(34, 0.2, 0), Vector3(0, 0.2, 38), Vector3(-34, 0.2, 0)]
    _show_checkpoint()

func _show_checkpoint() -> void:
    for child in get_tree().get_nodes_in_group("checkpoint_visual"):
        child.queue_free()
    if checkpoint_index >= checkpoints.size():
        checkpoint_index = 0
    var ring := _torus("Checkpoint", checkpoints[checkpoint_index], 2.8, Color("#42b9ff"))
    ring.add_to_group("checkpoint_visual")

func _check_checkpoint() -> void:
    if checkpoints.is_empty():
        return
    if car.global_position.distance_to(checkpoints[checkpoint_index]) < 4.0:
        checkpoint_index += 1
        if checkpoint_index >= checkpoints.size():
            checkpoint_index = 0
            _set_message("Checkpoint loop complete! Keep exploring.")
        else:
            _set_message("Checkpoint %d / %d" % [checkpoint_index, checkpoints.size()])
        _show_checkpoint()

func _build_hud() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(root)

    speed_label = Label.new()
    speed_label.position = Vector2(28, 24)
    speed_label.add_theme_font_size_override("font_size", 27)
    speed_label.add_theme_color_override("font_color", Color.WHITE)
    root.add_child(speed_label)

    mission_label = Label.new()
    mission_label.position = Vector2(28, 62)
    mission_label.add_theme_font_size_override("font_size", 16)
    mission_label.add_theme_color_override("font_color", Color("#dce9f3"))
    root.add_child(mission_label)

    _make_hold_button(root, "◀", Vector2(30, -105), "left", Vector2(72, 72))
    _make_hold_button(root, "▶", Vector2(115, -105), "right", Vector2(72, 72))
    _make_hold_button(root, "BRAKE", Vector2(-190, -105), "brake", Vector2(82, 72))
    _make_hold_button(root, "GO", Vector2(-98, -105), "accelerate", Vector2(82, 72))
    _make_hold_button(root, "REV", Vector2(-190, -190), "reverse", Vector2(82, 62))
    _make_action_button(root, "RESET", Vector2(-98, -190), Vector2(82, 62), _reset_car)

func _make_hold_button(parent: Control, caption: String, offset: Vector2, key: String, size: Vector2) -> void:
    var button := Button.new()
    button.text = caption
    button.size = size
    button.anchor_left = 0.0 if offset.x >= 0 else 1.0
    button.anchor_right = button.anchor_left
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.position = Vector2(offset.x, offset.y)
    button.add_theme_font_size_override("font_size", 17)
    button.add_theme_color_override("font_color", Color.WHITE)
    button.add_theme_stylebox_override("normal", _button_style(Color("#263746")))
    button.add_theme_stylebox_override("pressed", _button_style(Color("#1686bd")))
    button.button_down.connect(func(): touch_state[key] = true)
    button.button_up.connect(func(): touch_state[key] = false)
    parent.add_child(button)

func _make_action_button(parent: Control, caption: String, offset: Vector2, size: Vector2, action: Callable) -> void:
    var button := Button.new()
    button.text = caption
    button.size = size
    button.anchor_left = 1.0
    button.anchor_right = 1.0
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.position = offset
    button.add_theme_font_size_override("font_size", 15)
    button.add_theme_color_override("font_color", Color.WHITE)
    button.add_theme_stylebox_override("normal", _button_style(Color("#4a3540")))
    button.add_theme_stylebox_override("pressed", _button_style(Color("#a34a58")))
    button.pressed.connect(action)
    parent.add_child(button)

func _reset_car() -> void:
    if car == null:
        return
    car.global_position = Vector3(0, -0.15, 26)
    car.rotation = Vector3.ZERO
    car.velocity = Vector3.ZERO
    car.speed = 0.0
    _set_message("Car reset. Reach the blue checkpoint.")

func _button_style(color: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = color
    style.corner_radius_top_left = 14
    style.corner_radius_top_right = 14
    style.corner_radius_bottom_left = 14
    style.corner_radius_bottom_right = 14
    style.border_width_left = 1
    style.border_width_top = 1
    style.border_width_right = 1
    style.border_width_bottom = 1
    style.border_color = Color("#91a8b8")
    return style

func _set_message(value: String) -> void:
    if mission_label:
        mission_label.text = value

func _box(label: String, pos: Vector3, size: Vector3, color: Color, solid: bool, parent: Node = null) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = label
    var mesh := BoxMesh.new()
    mesh.size = size
    node.mesh = mesh
    node.position = pos
    node.material_override = _material(color)
    var target: Node = parent if parent != null else self
    target.add_child(node)
    if solid:
        var body := StaticBody3D.new()
        target.add_child(body)
        var collision := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        collision.shape = shape
        collision.position = pos
        body.add_child(collision)
    return node

func _cylinder(label: String, pos: Vector3, radius: float, height: float, color: Color) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = label
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    node.mesh = mesh
    node.position = pos
    node.material_override = _material(color)
    return node

func _sphere(label: String, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = label
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    node.mesh = mesh
    node.position = pos
    node.material_override = _material(color)
    add_child(node)
    return node

func _torus(label: String, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = label
    var mesh := TorusMesh.new()
    mesh.inner_radius = radius - 0.18
    mesh.outer_radius = radius
    node.mesh = mesh
    node.position = pos
    node.rotation.x = PI * 0.5
    node.material_override = _material(color, true)
    add_child(node)
    return node

func _material(color: Color, emissive := false) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    if emissive:
        material.emission_enabled = true
        material.emission = color
        material.emission_energy_multiplier = 1.5
    return material
