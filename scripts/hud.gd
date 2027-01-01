extends CanvasLayer

const SettingsManager := preload("res://scripts/settings_manager.gd")

signal reset_requested
signal camera_cycle_requested
signal headlights_toggle_requested
signal settings_changed

var settings: SettingsManager

var touch_throttle := 0.0
var touch_steering := 0.0
var touch_brake := false

var _active_touches: Dictionary = {}
var _wheel_touch_index: int = -1
var _wheel_steer: float = 0.0

var root: Control
var touch_container: Control
var buttons_group: Control
var wheel_group: Control
var wheel_disc: Control

var pads: Dictionary = {}

var speed_value_label: Label
var gear_label: Label
var rpm_bar: ProgressBar
var _rpm_fill_style: StyleBoxFlat
var checkpoint_label: Label
var timer_label: Label
var best_label: Label
var toast_label: Label
var waypoint_arrow: Label

var settings_overlay: Control
var _tab_buttons: Array[Button] = []
var _tab_pages: Array[Control] = []
var _active_tab := 0

var _style_buttons: Array[Button] = []
var _color_buttons: Array[Button] = []
var _ctrl_buttons: Array[Button] = []
var _quality_buttons: Array[Button] = []
var _time_buttons: Array[Button] = []
var _cam_buttons: Array[Button] = []
var _motion_blur_btn: Button
var _sound_btn: Button

var _toast_timer := 0.0

func setup(p_settings: SettingsManager) -> void:
	layer = 1
	settings = p_settings
	_build_hud()
	_build_settings_modal()
	refresh_from_settings()

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and toast_label:
			toast_label.visible = false

	_recompute_touch_outputs()

	if wheel_disc:
		wheel_disc.rotation = lerpf(wheel_disc.rotation, _wheel_steer * 1.15, minf(delta * 14.0, 1.0))

func _input(event: InputEvent) -> void:
	if settings_overlay and settings_overlay.visible:
		_clear_all_touches()
		return

	if event is InputEventScreenTouch:
		_handle_pointer(event.index, event.pressed, event.position, false)
	elif event is InputEventScreenDrag:
		_handle_pointer(event.index, true, event.position, true)
	elif event is InputEventMouseButton and event.device != -1 and event.button_index == MOUSE_BUTTON_LEFT:
		_handle_pointer(999, event.pressed, event.position, false)
	elif event is InputEventMouseMotion and event.device != -1 and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_handle_pointer(999, true, event.position, true)

func _handle_pointer(idx: int, pressed: bool, pos: Vector2, is_drag: bool) -> void:
	if not pressed:
		if idx == _wheel_touch_index:
			_wheel_touch_index = -1
			_wheel_steer = 0.0
		_active_touches.erase(idx)
		return

	if settings and settings.control_mode == SettingsManager.ControlMode.WHEEL and wheel_group and wheel_group.visible:
		var wheel_rect := wheel_disc.get_global_rect().grow(36.0)
		if idx == _wheel_touch_index or (not is_drag and wheel_rect.has_point(pos)):
			_wheel_touch_index = idx
			var center := wheel_disc.get_global_rect().get_center()
			var half_w := maxf(wheel_disc.get_global_rect().size.x * 0.5, 40.0)
			_wheel_steer = clampf((pos.x - center.x) / half_w, -1.0, 1.0)
			return

	var hit_id := ""
	for pad_id in pads.keys():
		var panel: Control = pads[pad_id]["panel"]
		if not panel.is_visible_in_tree():
			continue
		if panel.get_global_rect().grow(8.0).has_point(pos):
			hit_id = pad_id
			break

	if hit_id != "":
		_active_touches[idx] = hit_id
	elif is_drag and _active_touches.has(idx):
		var old_id: String = _active_touches[idx]
		var old_panel: Control = pads[old_id]["panel"]
		if not old_panel.get_global_rect().grow(42.0).has_point(pos):
			_active_touches.erase(idx)

func _recompute_touch_outputs() -> void:
	var left := false
	var right := false
	var accel := false
	var rev := false
	var brk := false

	for pad_id in _active_touches.values():
		match pad_id:
			"left": left = true
			"right": right = true
			"accel": accel = true
			"rev": rev = true
			"brake": brk = true

	for pad_id in pads.keys():
		var info: Dictionary = pads[pad_id]
		var is_down := false
		for active_id in _active_touches.values():
			if active_id == pad_id:
				is_down = true
				break
		var panel: PanelContainer = info["panel"]
		panel.add_theme_stylebox_override("panel", info["pressed"] if is_down else info["normal"])

	touch_throttle = (1.0 if accel else 0.0) - (1.0 if rev else 0.0)
	touch_brake = brk

	if settings and settings.control_mode == SettingsManager.ControlMode.WHEEL:
		touch_steering = _wheel_steer
	elif settings and settings.control_mode == SettingsManager.ControlMode.TILT:
		var accel_vec := Input.get_accelerometer()
		touch_steering = clampf(accel_vec.x / 4.5, -1.0, 1.0)
	else:
		touch_steering = (1.0 if right else 0.0) - (1.0 if left else 0.0)

func _clear_all_touches() -> void:
	_active_touches.clear()
	_wheel_touch_index = -1
	_wheel_steer = 0.0
	touch_throttle = 0.0
	touch_steering = 0.0
	touch_brake = false

func update_telemetry(kmh: int, gear: String, rpm_ratio: float, cp_idx: int, cp_total: int, lap_time: float, best_time: float, waypoint_angle_rad: float) -> void:
	if speed_value_label:
		speed_value_label.text = "%03d" % kmh
	if gear_label:
		gear_label.text = gear
	if rpm_bar:
		rpm_bar.value = rpm_ratio * 100.0
		if _rpm_fill_style:
			if rpm_ratio > 0.82:
				_rpm_fill_style.bg_color = Color("#ef4444")
			elif rpm_ratio > 0.60:
				_rpm_fill_style.bg_color = Color("#f59e0b")
			else:
				_rpm_fill_style.bg_color = Color("#38bdf8")
	if checkpoint_label:
		checkpoint_label.text = "CP %d / %d" % [cp_idx + 1, cp_total]
	if timer_label:
		timer_label.text = _format_time(lap_time)
	if best_label:
		best_label.text = "BEST " + (_format_time(best_time) if best_time > 0.0 else "--:--.-")
	if waypoint_arrow:
		waypoint_arrow.rotation = waypoint_angle_rad

func show_toast(msg: String, duration := 2.8) -> void:
	if toast_label:
		toast_label.text = msg
		toast_label.visible = true
		_toast_timer = duration

func refresh_from_settings() -> void:
	if settings == null:
		return
	var is_wheel := settings.control_mode == SettingsManager.ControlMode.WHEEL
	var is_tilt := settings.control_mode == SettingsManager.ControlMode.TILT

	if buttons_group:
		buttons_group.visible = not is_wheel and not is_tilt
	if wheel_group:
		wheel_group.visible = is_wheel
	if touch_container:
		touch_container.modulate.a = settings.control_opacity
		for pad_id in pads.keys():
			var p: Control = pads[pad_id]["panel"]
			p.scale = Vector2.ONE * settings.control_scale

	_highlight_group(_style_buttons, settings.car_style)
	_highlight_group(_color_buttons, settings.car_color_index)
	_highlight_group(_ctrl_buttons, settings.control_mode)
	_highlight_group(_quality_buttons, settings.quality_level)
	_highlight_group(_time_buttons, settings.time_of_day)
	_highlight_group(_cam_buttons, settings.camera_mode)

	if _motion_blur_btn:
		_motion_blur_btn.text = "MOTION BLUR: ON" if settings.motion_blur_enabled else "MOTION BLUR: OFF"
		_motion_blur_btn.add_theme_stylebox_override("normal", _pad_style(Color("#0284c7") if settings.motion_blur_enabled else Color("#1e293b"), Color.WHITE if settings.motion_blur_enabled else Color(1, 1, 1, 0.2)))

	if _sound_btn:
		_sound_btn.text = "SOUND: ON" if settings.sound_enabled else "SOUND: OFF"
		_sound_btn.add_theme_stylebox_override("normal", _pad_style(Color("#0284c7") if settings.sound_enabled else Color("#1e293b"), Color.WHITE if settings.sound_enabled else Color(1, 1, 1, 0.2)))

func _build_hud() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP LEFT: Motorsport Speedometer ---
	var speed_card := _glass_panel(Vector2(20, 16), Vector2(228, 94), false)
	root.add_child(speed_card)
	var speed_vbox := VBoxContainer.new()
	speed_vbox.add_theme_constant_override("separation", 6)
	speed_card.add_child(speed_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	speed_vbox.add_child(top_row)

	speed_value_label = Label.new()
	speed_value_label.text = "000"
	speed_value_label.add_theme_font_size_override("font_size", 38)
	speed_value_label.add_theme_color_override("font_color", Color("#f8fafc"))
	top_row.add_child(speed_value_label)

	var unit_col := VBoxContainer.new()
	unit_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(unit_col)

	var kmh_lbl := Label.new()
	kmh_lbl.text = "KM/H"
	kmh_lbl.add_theme_font_size_override("font_size", 11)
	kmh_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	unit_col.add_child(kmh_lbl)

	var gear_pill := PanelContainer.new()
	gear_pill.add_theme_stylebox_override("panel", _pad_style(Color("#0f172a"), Color("#38bdf8")))
	unit_col.add_child(gear_pill)

	gear_label = Label.new()
	gear_label.text = "N"
	gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_label.add_theme_font_size_override("font_size", 18)
	gear_label.add_theme_color_override("font_color", Color("#38bdf8"))
	gear_pill.add_child(gear_label)

	rpm_bar = ProgressBar.new()
	rpm_bar.custom_minimum_size = Vector2(0, 8)
	rpm_bar.show_percentage = false
	rpm_bar.max_value = 100.0
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.08, 0.12, 0.18, 0.9)
	bar_bg.corner_radius_top_left = 4
	bar_bg.corner_radius_top_right = 4
	bar_bg.corner_radius_bottom_left = 4
	bar_bg.corner_radius_bottom_right = 4
	_rpm_fill_style = StyleBoxFlat.new()
	_rpm_fill_style.bg_color = Color("#38bdf8")
	_rpm_fill_style.corner_radius_top_left = 4
	_rpm_fill_style.corner_radius_top_right = 4
	_rpm_fill_style.corner_radius_bottom_left = 4
	_rpm_fill_style.corner_radius_bottom_right = 4
	rpm_bar.add_theme_stylebox_override("background", bar_bg)
	rpm_bar.add_theme_stylebox_override("fill", _rpm_fill_style)
	speed_vbox.add_child(rpm_bar)

	# --- TOP CENTER: Checkpoint, Timer & Waypoint ---
	var mission_card := _glass_panel(Vector2(-162, 16), Vector2(324, 68), false)
	mission_card.anchor_left = 0.5
	mission_card.anchor_right = 0.5
	root.add_child(mission_card)

	var m_hbox := HBoxContainer.new()
	m_hbox.add_theme_constant_override("separation", 14)
	mission_card.add_child(m_hbox)

	waypoint_arrow = Label.new()
	waypoint_arrow.text = "▲"
	waypoint_arrow.custom_minimum_size = Vector2(36, 36)
	waypoint_arrow.pivot_offset = Vector2(18, 18)
	waypoint_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	waypoint_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	waypoint_arrow.add_theme_font_size_override("font_size", 24)
	waypoint_arrow.add_theme_color_override("font_color", Color("#38bdf8"))
	m_hbox.add_child(waypoint_arrow)

	var m_vbox := VBoxContainer.new()
	m_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_hbox.add_child(m_vbox)

	checkpoint_label = Label.new()
	checkpoint_label.text = "CP 1 / 8"
	checkpoint_label.add_theme_font_size_override("font_size", 15)
	checkpoint_label.add_theme_color_override("font_color", Color.WHITE)
	m_vbox.add_child(checkpoint_label)

	best_label = Label.new()
	best_label.text = "BEST --:--.-"
	best_label.add_theme_font_size_override("font_size", 12)
	best_label.add_theme_color_override("font_color", Color("#94a3b8"))
	m_vbox.add_child(best_label)

	timer_label = Label.new()
	timer_label.text = "00:00.0"
	timer_label.add_theme_font_size_override("font_size", 20)
	timer_label.add_theme_color_override("font_color", Color("#f8fafc"))
	m_hbox.add_child(timer_label)

	# --- TOP RIGHT: Action Toolbar ---
	var toolbar := HBoxContainer.new()
	toolbar.anchor_left = 1.0
	toolbar.anchor_right = 1.0
	toolbar.position = Vector2(-318, 16)
	toolbar.size = Vector2(298, 46)
	toolbar.add_theme_constant_override("separation", 8)
	root.add_child(toolbar)

	toolbar.add_child(_top_btn("CAM", func(): camera_cycle_requested.emit()))
	toolbar.add_child(_top_btn("LIGHTS", func(): headlights_toggle_requested.emit()))
	toolbar.add_child(_top_btn("RESET", func(): reset_requested.emit()))
	toolbar.add_child(_top_btn("⚙", func(): _open_settings()))

	toast_label = Label.new()
	toast_label.anchor_left = 0.5
	toast_label.anchor_right = 0.5
	toast_label.position = Vector2(-220, 94)
	toast_label.size = Vector2(440, 34)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 16)
	toast_label.add_theme_color_override("font_color", Color("#e2e8f0"))
	toast_label.visible = false
	root.add_child(toast_label)

	# --- MULTI-TOUCH CONTROLS ---
	touch_container = Control.new()
	touch_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(touch_container)

	buttons_group = Control.new()
	buttons_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	buttons_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_container.add_child(buttons_group)

	_create_touch_pad(buttons_group, "left", "◀", Vector2(24, -124), Vector2(96, 96), true, Color("#0f172a"), Color("#0284c7"))
	_create_touch_pad(buttons_group, "right", "▶", Vector2(134, -124), Vector2(96, 96), true, Color("#0f172a"), Color("#0284c7"))

	wheel_group = Control.new()
	wheel_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wheel_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_group.visible = false
	touch_container.add_child(wheel_group)

	var wheel_panel := PanelContainer.new()
	wheel_panel.anchor_left = 0.0
	wheel_panel.anchor_right = 0.0
	wheel_panel.anchor_top = 1.0
	wheel_panel.anchor_bottom = 1.0
	wheel_panel.position = Vector2(28, -176)
	wheel_panel.size = Vector2(148, 148)
	wheel_panel.pivot_offset = Vector2(74, 74)
	wheel_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w_style := StyleBoxFlat.new()
	w_style.bg_color = Color(0.05, 0.09, 0.16, 0.78)
	w_style.corner_radius_top_left = 74
	w_style.corner_radius_top_right = 74
	w_style.corner_radius_bottom_left = 74
	w_style.corner_radius_bottom_right = 74
	w_style.border_width_left = 5
	w_style.border_width_top = 5
	w_style.border_width_right = 5
	w_style.border_width_bottom = 5
	w_style.border_color = Color("#38bdf8")
	wheel_panel.add_theme_stylebox_override("panel", w_style)
	wheel_group.add_child(wheel_panel)
	wheel_disc = wheel_panel

	var wheel_lbl := Label.new()
	wheel_lbl.text = "── ◉ ──\nSTEER"
	wheel_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wheel_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wheel_lbl.add_theme_font_size_override("font_size", 15)
	wheel_lbl.add_theme_color_override("font_color", Color("#e2e8f0"))
	wheel_panel.add_child(wheel_lbl)

	_create_touch_pad(touch_container, "accel", "GAS\n▲", Vector2(-116, -158), Vector2(92, 132), false, Color("#14532d"), Color("#16a34a"))
	_create_touch_pad(touch_container, "brake", "BRAKE", Vector2(-220, -108), Vector2(90, 82), false, Color("#7f1d1d"), Color("#dc2626"))
	_create_touch_pad(touch_container, "rev", "REV", Vector2(-220, -184), Vector2(90, 64), false, Color("#1e293b"), Color("#f59e0b"))

func _create_touch_pad(parent: Control, id: String, text: String, offset: Vector2, size: Vector2, left_side: bool, bg: Color, active_bg: Color) -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.0 if left_side else 1.0
	panel.anchor_right = panel.anchor_left
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.position = offset
	panel.size = size
	panel.pivot_offset = size * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var normal_sb := _pad_style(bg, Color(0.55, 0.75, 0.95, 0.28))
	var pressed_sb := _pad_style(active_bg, Color("#ffffff"))
	panel.add_theme_stylebox_override("panel", normal_sb)

	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(lbl)

	parent.add_child(panel)
	pads[id] = {"panel": panel, "normal": normal_sb, "pressed": pressed_sb}

func _pad_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(bg.r, bg.g, bg.b, 0.84)
	sb.corner_radius_top_left = 16
	sb.corner_radius_top_right = 16
	sb.corner_radius_bottom_left = 16
	sb.corner_radius_bottom_right = 16
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = border
	return sb

func _glass_panel(pos: Vector2, size: Vector2, is_modal: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = pos
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_STOP if is_modal else Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.07, 0.12, 0.80 if not is_modal else 0.95)
	sb.corner_radius_top_left = 16
	sb.corner_radius_top_right = 16
	sb.corner_radius_bottom_left = 16
	sb.corner_radius_bottom_right = 16
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.22, 0.74, 0.97, 0.35)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	return p

func _top_btn(caption: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(68, 42)
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _pad_style(Color("#0b111e"), Color(0.22, 0.74, 0.97, 0.38)))
	b.add_theme_stylebox_override("pressed", _pad_style(Color("#0284c7"), Color.WHITE))
	b.pressed.connect(cb)
	return b

func _build_settings_modal() -> void:
	settings_overlay = ColorRect.new()
	settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_overlay.color = Color(0.02, 0.04, 0.08, 0.76)
	settings_overlay.visible = false
	root.add_child(settings_overlay)

	var modal := _glass_panel(Vector2(-340, -235), Vector2(680, 470), true)
	modal.anchor_left = 0.5
	modal.anchor_right = 0.5
	modal.anchor_top = 0.5
	modal.anchor_bottom = 0.5
	settings_overlay.add_child(modal)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 12)
	modal.add_child(main_vbox)

	var header := HBoxContainer.new()
	main_vbox.add_child(header)
	var title := Label.new()
	title.text = "DRIVE ZONE"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#38bdf8"))
	header.add_child(title)

	var close_btn := _top_btn("RESUME", func(): _close_settings())
	close_btn.custom_minimum_size = Vector2(110, 38)
	header.add_child(close_btn)

	# Tab Bar
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 8)
	main_vbox.add_child(tab_bar)
	var tab_names := ["GARAGE", "CONTROLS", "GRAPHICS", "AUDIO"]
	for i in range(tab_names.size()):
		var tb := _choice_btn(tab_names[i], func(): _switch_tab(i))
		tab_bar.add_child(tb)
		_tab_buttons.append(tb)

	# Tab Pages Container
	var pages_holder := Control.new()
	pages_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(pages_holder)

	# --- PAGE 0: GARAGE ---
	var p_garage := _make_tab_page(pages_holder)
	_add_section_label(p_garage, "CAR MODEL")
	var style_row := _btn_row(p_garage)
	var style_names := ["SPORT", "MUSCLE", "RALLY"]
	for i in range(style_names.size()):
		var b := _choice_btn(style_names[i], func():
			settings.car_style = i
			_apply_and_save()
		)
		style_row.add_child(b)
		_style_buttons.append(b)

	_add_section_label(p_garage, "CLEARCOAT METALLIC PAINT")
	var color_row := _btn_row(p_garage)
	for i in range(SettingsManager.CAR_COLORS.size()):
		var c: Color = SettingsManager.CAR_COLORS[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(62, 42)
		b.add_theme_stylebox_override("normal", _pad_style(c, Color(1, 1, 1, 0.35)))
		b.add_theme_stylebox_override("pressed", _pad_style(c, Color.WHITE))
		b.pressed.connect(func():
			settings.car_color_index = i
			_apply_and_save()
		)
		color_row.add_child(b)
		_color_buttons.append(b)

	# --- PAGE 1: CONTROLS ---
	var p_controls := _make_tab_page(pages_holder)
	_add_section_label(p_controls, "MULTI-TOUCH STEERING MODE")
	var ctrl_row := _btn_row(p_controls)
	var ctrl_names := ["BUTTONS", "STEERING WHEEL", "TILT"]
	for i in range(ctrl_names.size()):
		var b := _choice_btn(ctrl_names[i], func():
			settings.control_mode = i
			_apply_and_save()
		)
		ctrl_row.add_child(b)
		_ctrl_buttons.append(b)

	_add_slider(p_controls, "Steering Sensitivity", 0.5, 1.8, settings.steering_sensitivity, func(v: float):
		settings.steering_sensitivity = v
		_apply_and_save()
	)
	_add_slider(p_controls, "Control Size", 0.75, 1.25, settings.control_scale, func(v: float):
		settings.control_scale = v
		_apply_and_save()
	)
	_add_slider(p_controls, "Control Opacity", 0.4, 1.0, settings.control_opacity, func(v: float):
		settings.control_opacity = v
		_apply_and_save()
	)

	# --- PAGE 2: GRAPHICS ---
	var p_graphics := _make_tab_page(pages_holder)
	_add_section_label(p_graphics, "RENDER QUALITY & SHADOWS")
	var q_row := _btn_row(p_graphics)
	for i in range(3):
		var q_names := ["LOW", "MEDIUM", "HIGH"]
		var b := _choice_btn(q_names[i], func():
			settings.quality_level = i
			_apply_and_save()
		)
		q_row.add_child(b)
		_quality_buttons.append(b)

	_add_section_label(p_graphics, "TIME OF DAY")
	var t_row := _btn_row(p_graphics)
	for i in range(3):
		var t_names := ["DAY", "SUNSET", "NIGHT"]
		var b := _choice_btn(t_names[i], func():
			settings.time_of_day = i
			_apply_and_save()
		)
		t_row.add_child(b)
		_time_buttons.append(b)

	_add_section_label(p_graphics, "CAMERA & POST-PROCESSING")
	var cam_row := _btn_row(p_graphics)
	for i in range(3):
		var cam_names := ["CHASE", "FAR", "HOOD"]
		var b := _choice_btn(cam_names[i], func():
			settings.camera_mode = i
			_apply_and_save()
		)
		cam_row.add_child(b)
		_cam_buttons.append(b)

	_motion_blur_btn = _choice_btn("MOTION BLUR: ON", func():
		settings.motion_blur_enabled = not settings.motion_blur_enabled
		_apply_and_save()
	)
	p_graphics.add_child(_motion_blur_btn)

	# --- PAGE 3: AUDIO ---
	var p_audio := _make_tab_page(pages_holder)
	_add_section_label(p_audio, "ENGINE & EFFECTS")
	_sound_btn = _choice_btn("SOUND: ON", func():
		settings.sound_enabled = not settings.sound_enabled
		_apply_and_save()
	)
	p_audio.add_child(_sound_btn)
	_add_slider(p_audio, "Master Volume", 0.0, 1.0, settings.master_volume, func(v: float):
		settings.master_volume = v
		_apply_and_save()
	)

	_switch_tab(0)

func _make_tab_page(parent: Control) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	parent.add_child(vb)
	_tab_pages.append(vb)
	return vb

func _switch_tab(idx: int) -> void:
	_active_tab = idx
	for i in range(_tab_pages.size()):
		_tab_pages[i].visible = (i == idx)
	_highlight_group(_tab_buttons, idx)

func _add_section_label(parent: Control, title: String) -> void:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	parent.add_child(lbl)

func _btn_row(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	return h

func _choice_btn(caption: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.pressed.connect(cb)
	return b

func _add_slider(parent: Control, label_text: String, min_v: float, max_v: float, initial: float, cb: Callable) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	parent.add_child(h)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(180, 0)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color("#e2e8f0"))
	h.add_child(lbl)

	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = 0.05
	slider.value = initial
	slider.value_changed.connect(cb)
	h.add_child(slider)

func _highlight_group(buttons: Array[Button], active_idx: int) -> void:
	for i in range(buttons.size()):
		var is_active := (i == active_idx)
		if buttons[i].text != "":
			buttons[i].add_theme_stylebox_override("normal", _pad_style(Color("#0284c7") if is_active else Color("#1e293b"), Color.WHITE if is_active else Color(1, 1, 1, 0.2)))
		else:
			var c: Color = SettingsManager.CAR_COLORS[i]
			buttons[i].add_theme_stylebox_override("normal", _pad_style(c, Color.WHITE if is_active else Color(1, 1, 1, 0.2)))

func _apply_and_save() -> void:
	settings.save_settings()
	refresh_from_settings()
	settings_changed.emit()

func _open_settings() -> void:
	if settings_overlay:
		settings_overlay.visible = true
		_clear_all_touches()

func _close_settings() -> void:
	if settings_overlay:
		settings_overlay.visible = false

func _format_time(sec: float) -> String:
	var mins := int(sec / 60.0)
	var rem := sec - float(mins * 60)
	return "%02d:%04.1f" % [mins, rem]
