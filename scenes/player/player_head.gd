
extends Node3D
class_name PlayerCamera

@export_group("Camera")
@export var base_fov: float = 95.0
@export var max_fov: float = 110.0
@export var fov_smoothing: float = 8.0
@export var camera_tilt: float = 2.5
@export var camera_smoothing: float = 12.0

@export_group("Camera Effects")
@export var movement_effects_enabled: bool = true

@export var dash_fov_boost: float = 14.0
@export var dash_camera_roll: float = 8.0
@export var dash_camera_kick: float = 0.12
@export var dash_camera_attack: float = 35.0
@export var dash_camera_recovery: float = 7.0

@export var slide_camera_drop: float = 0.55
@export var slide_fov_boost: float = 7.0
@export var slide_camera_roll: float = 5.0
@export var slide_camera_attack: float = 22.0
@export var slide_camera_recovery: float = 9.0

@export_group("View Bobbing")
@export var view_bob_enabled: bool = true
@export var view_bob_frequency: float = 12.0
@export var view_bob_vertical: float = 0.045
@export var view_bob_horizontal: float = 0.025
@export var view_bob_smoothing: float = 12.0

@onready var camera: Camera3D = $Camera3D
@onready var camera_rest_position: Vector3 = camera.position
@onready var head_rest_y: float = position.y

var dash_camera_impulse: float = 0.0
var dash_roll_direction: float = 0.0
var movement_camera_offset: Vector3 = Vector3.ZERO

var view_bob_time: float = 0.0
var view_bob_strength: float = 0.0
var view_bob_offset: Vector3 = Vector3.ZERO


func _ready() -> void:
	camera.fov = base_fov


func trigger_dash(direction: float) -> void:
	# trigger a camera impulse independently of movement speed
	dash_camera_impulse = 1.0
	dash_roll_direction = direction


func update_frame(
	delta: float,
	speed: float,
	move_speed: float,
	dash_speed: float,
	grounded: bool,
	sliding: bool,
	grappling: bool,
	dashing: bool
) -> void:
	update_camera(
		delta,
		speed,
		move_speed,
		dash_speed,
		sliding,
		dashing
	)

	update_view_bob(
		delta,
		speed,
		move_speed,
		grounded,
		sliding,
		grappling,
		dashing
	)


func update_camera(
	delta: float,
	speed: float,
	move_speed: float,
	dash_speed: float,
	sliding: bool,
	dashing: bool
) -> void:
	# increase FOV with horizontal speed
	var speed_factor := clampf(
		(speed - move_speed) / maxf(dash_speed - move_speed, 0.01),
		0.0,
		1.0
	)

	var target_fov := lerpf(
		base_fov,
		max_fov,
		speed_factor
	)

	var fov_response := fov_smoothing

	# slight camera roll when strafing
	var strafe := Input.get_axis("move_left", "move_right")
	var target_tilt := -strafe * camera_tilt
	var tilt_response := camera_smoothing
	var target_offset := Vector3.ZERO

	if movement_effects_enabled:
		# emphasize the speed and posture of sliding
		if sliding:
			target_fov += slide_fov_boost
			target_tilt += slide_camera_roll
			fov_response = slide_camera_attack
			tilt_response = slide_camera_attack

		# apply a sharp camera impulse during dashes
		if dash_camera_impulse > 0.001:
			target_fov += dash_fov_boost * dash_camera_impulse

			target_tilt -= (
				dash_roll_direction
				* dash_camera_roll
				* dash_camera_impulse
			)

			target_offset.z = (
				dash_camera_kick * dash_camera_impulse
			)

			fov_response = dash_camera_attack
			tilt_response = dash_camera_attack

	camera.fov = lerpf(
		camera.fov,
		target_fov,
		1.0 - exp(-fov_response * delta)
	)

	camera.rotation.z = lerpf(
		camera.rotation.z,
		deg_to_rad(target_tilt),
		1.0 - exp(-tilt_response * delta)
	)

	# lower the camera during slides
	var target_height := head_rest_y
	var height_response := camera_smoothing

	if sliding:
		target_height -= slide_camera_drop

	if movement_effects_enabled:
		height_response = (
			slide_camera_attack if sliding
			else slide_camera_recovery
		)

	position.y = lerpf(
		position.y,
		target_height,
		1.0 - exp(-height_response * delta)
	)

	# smooth the positional camera kick
	movement_camera_offset = movement_camera_offset.lerp(
		target_offset,
		1.0 - exp(-dash_camera_attack * delta)
	)

	# gradually recover after the dash ends
	if not dashing:
		dash_camera_impulse *= exp(
			-dash_camera_recovery * delta
		)


func update_view_bob(
	delta: float,
	speed: float,
	move_speed: float,
	grounded: bool,
	sliding: bool,
	grappling: bool,
	dashing: bool
) -> void:
	var target_strength := 0.0

	# only bob while moving along the ground
	if (
		view_bob_enabled
		and grounded
		and not sliding
		and not grappling
		and not dashing
	):
		target_strength = clampf(
			speed / move_speed,
			0.0,
			1.0
		)

	var weight := 1.0 - exp(
		-view_bob_smoothing * delta
	)

	# smoothly transition between movement states
	view_bob_strength = lerpf(
		view_bob_strength,
		target_strength,
		weight
	)

	view_bob_time += delta * view_bob_frequency * clampf(
		speed / move_speed,
		0.0,
		1.5
	)

	var target_offset := Vector3(
		sin(view_bob_time * 0.5) * view_bob_horizontal,
		cos(view_bob_time) * view_bob_vertical,
		0.0
	) * view_bob_strength

	view_bob_offset = view_bob_offset.lerp(
		target_offset,
		weight
	)

	camera.position = (
		camera_rest_position
		+ view_bob_offset
		+ movement_camera_offset
	)
