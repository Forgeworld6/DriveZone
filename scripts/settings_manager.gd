extends RefCounted

const SETTINGS_PATH := "user://settings.cfg"

enum ControlMode { BUTTONS = 0, WHEEL = 1, TILT = 2 }
enum QualityLevel { LOW = 0, MEDIUM = 1, HIGH = 2 }
enum TimeOfDay { DAY = 0, SUNSET = 1, NIGHT = 2 }
enum CameraMode { CHASE = 0, FAR_CHASE = 1, HOOD = 2 }
enum CarStyle { SPORT = 0, MUSCLE = 1, RALLY = 2 }

var control_mode: int = ControlMode.BUTTONS
var steering_sensitivity: float = 1.0
var control_scale: float = 1.0
var control_opacity: float = 0.88

var quality_level: int = QualityLevel.MEDIUM
var time_of_day: int = TimeOfDay.SUNSET
var camera_mode: int = CameraMode.CHASE
var motion_blur_enabled: bool = true

var master_volume: float = 0.7
var sound_enabled: bool = true

var car_style: int = CarStyle.SPORT
var car_color_index: int = 0
var headlights_on: bool = false

var best_lap_time: float = 0.0

const CAR_COLORS: Array[Color] = [
	Color("#e63946"), # Crimson Red
	Color("#1d7afc"), # Electric Blue
	Color("#f4a261"), # Sunset Orange
	Color("#2ec4b6"), # Cyber Teal
	Color("#f8f9fa"), # Pearl White
	Color("#2b2d42"), # Stealth Matte
	Color("#ffd166"), # Racing Yellow
	Color("#7209b7"), # Midnight Purple
]

const CAR_COLOR_NAMES: Array[String] = [
	"Crimson", "Electric", "Sunset", "Teal", "Pearl", "Stealth", "Racing", "Purple"
]

func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_PATH)
	if err != OK:
		return
	control_mode = int(cfg.get_value("controls", "mode", ControlMode.BUTTONS))
	steering_sensitivity = float(cfg.get_value("controls", "sensitivity", 1.0))
	control_scale = float(cfg.get_value("controls", "scale", 1.0))
	control_opacity = float(cfg.get_value("controls", "opacity", 0.88))

	quality_level = int(cfg.get_value("graphics", "quality", QualityLevel.MEDIUM))
	time_of_day = int(cfg.get_value("graphics", "time_of_day", TimeOfDay.SUNSET))
	camera_mode = int(cfg.get_value("camera", "mode", CameraMode.CHASE))
	motion_blur_enabled = bool(cfg.get_value("graphics", "motion_blur", true))

	master_volume = float(cfg.get_value("audio", "volume", 0.7))
	sound_enabled = bool(cfg.get_value("audio", "enabled", true))

	car_style = int(cfg.get_value("car", "style", CarStyle.SPORT))
	car_color_index = clampi(int(cfg.get_value("car", "color_index", 0)), 0, CAR_COLORS.size() - 1)
	headlights_on = bool(cfg.get_value("car", "headlights", false))

	best_lap_time = float(cfg.get_value("records", "best_lap", 0.0))

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "mode", control_mode)
	cfg.set_value("controls", "sensitivity", steering_sensitivity)
	cfg.set_value("controls", "scale", control_scale)
	cfg.set_value("controls", "opacity", control_opacity)

	cfg.set_value("graphics", "quality", quality_level)
	cfg.set_value("graphics", "time_of_day", time_of_day)
	cfg.set_value("camera", "mode", camera_mode)
	cfg.set_value("graphics", "motion_blur", motion_blur_enabled)

	cfg.set_value("audio", "volume", master_volume)
	cfg.set_value("audio", "enabled", sound_enabled)

	cfg.set_value("car", "style", car_style)
	cfg.set_value("car", "color_index", car_color_index)
	cfg.set_value("car", "headlights", headlights_on)

	cfg.set_value("records", "best_lap", best_lap_time)
	cfg.save(SETTINGS_PATH)

func get_car_color() -> Color:
	return CAR_COLORS[clampi(car_color_index, 0, CAR_COLORS.size() - 1)]
