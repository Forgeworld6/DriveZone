extends CharacterBody3D
class_name DriveZoneCar

@export var acceleration := 22.0
@export var reverse_acceleration := 12.0
@export var max_speed := 28.0
@export var reverse_speed := 9.0
@export var steering_speed := 1.8
@export var friction := 18.0
@export var brake_strength := 34.0

var throttle_input := 0.0
var steering_input := 0.0
var brake_input := false
var speed := 0.0

func _physics_process(delta: float) -> void:
    var forward: Vector3 = -global_transform.basis.z

    if brake_input:
        speed = move_toward(speed, 0.0, brake_strength * delta)
    elif throttle_input > 0.0:
        speed = move_toward(speed, max_speed, acceleration * throttle_input * delta)
    elif throttle_input < 0.0:
        speed = move_toward(speed, -reverse_speed, reverse_acceleration * -throttle_input * delta)
    else:
        speed = move_toward(speed, 0.0, friction * delta)

    var steer_factor: float = clampf(absf(speed) / 7.0, 0.0, 1.0)
    if absf(speed) > 0.15:
        rotate_y(-steering_input * steering_speed * steer_factor * signf(speed) * delta)

    forward = -global_transform.basis.z
    velocity.x = forward.x * speed
    velocity.z = forward.z * speed

    if is_on_floor():
        velocity.y = 0.0
    else:
        velocity.y -= 24.0 * delta

    move_and_slide()

func set_drive(throttle: float, steering: float, braking: bool) -> void:
    throttle_input = clampf(throttle, -1.0, 1.0)
    steering_input = clampf(steering, -1.0, 1.0)
    brake_input = braking
