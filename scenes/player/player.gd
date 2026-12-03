extends CharacterBody3D

@export_group("Movement")
@export var move_speed: float = 9.0
@export var ground_acceleration: float = 55.0
@export var air_acceleration: float = 18.0
@export var air_speed: float = 9.0
@export var ground_friction: float = 8.0
@export var jump_velocity: float = 9.0
@export var gravity: float = 24.0

@export_group("Camera")
@export var mouse_sensitivity: float = 0.002
@export var base_fov: float = 95.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.fov = base_fov


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return

	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			rotate_y(-event.relative.x * mouse_sensitivity)

			head.rotate_x(-event.relative.y * mouse_sensitivity)
			head.rotation.x = clampf(
				head.rotation.x,
				deg_to_rad(-89.0),
				deg_to_rad(89.0)
			)


func _physics_process(delta: float) -> void:
	var grounded := is_on_floor()
	var jumping := grounded and Input.is_action_just_pressed("jump")

	if not grounded:
		velocity.y -= gravity * delta

	var input_dir := Input.get_vector(
		"move_left",
		"move_right",
		"move_forward",
		"move_backward"
	)

	var wish_dir := (
		transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
	).normalized()

	if grounded and not jumping:
		apply_friction(delta)
		accelerate(wish_dir, move_speed, ground_acceleration, delta)
	else:
		accelerate(wish_dir, air_speed, air_acceleration, delta)

	if jumping:
		velocity.y = jump_velocity

	move_and_slide()

	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()


func accelerate(
	direction: Vector3,
	target_speed: float,
	acceleration: float,
	delta: float
) -> void:
	if direction.is_zero_approx():
		return

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var current_speed := horizontal.dot(direction)
	var remaining_speed := target_speed - current_speed

	if remaining_speed <= 0.0:
		return

	var acceleration_amount := minf(
		acceleration * delta,
		remaining_speed
	)

	velocity += direction * acceleration_amount


func apply_friction(delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var speed := horizontal.length()

	if speed < 0.01:
		velocity.x = 0.0
		velocity.z = 0.0
		return

	var new_speed := maxf(
		speed - speed * ground_friction * delta,
		0.0
	)

	var scale_factor := new_speed / speed

	velocity.x *= scale_factor
	velocity.z *= scale_factor
