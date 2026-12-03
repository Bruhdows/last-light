
extends CharacterBody3D

@export_group("Movement")
@export var move_speed: float = 9.0
@export var ground_acceleration: float = 45.0
@export var air_acceleration: float = 40.0
@export var air_speed: float = 9.0
@export var ground_friction: float = 6.0
@export var momentum_decay: float = 12.0
@export var jump_velocity: float = 9.0
@export var gravity: float = 24.0

@export_group("Dash")
@export var dash_speed: float = 24.0
@export var dash_duration: float = 0.18
@export var dash_cooldown: float = 0.5

@export_group("Camera")
@export var mouse_sensitivity: float = 0.002
@export var base_fov: float = 95.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D

var dash_time_left: float = 0.0
var dash_cooldown_left: float = 0.0
var dash_direction: Vector3 = Vector3.ZERO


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
	var jumping := grounded and Input.is_action_pressed("jump")

	dash_cooldown_left = maxf(
		dash_cooldown_left - delta,
		0.0
	)

	var input_dir := Input.get_vector(
		"move_left",
		"move_right",
		"move_forward",
		"move_backward"
	)

	var wish_dir := (
		transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
	).normalized()

	if Input.is_action_just_pressed("dash") and dash_cooldown_left <= 0.0:
		start_dash(wish_dir)

	var dashing := dash_time_left > 0.0

	if not dashing:
		if not grounded:
			velocity.y -= gravity * delta

		if grounded and not jumping:
			if wish_dir.is_zero_approx():
				apply_friction(delta)
			else:
				move_ground(wish_dir, delta)
		else:
			move_air(wish_dir, delta)

		if jumping:
			velocity.y = jump_velocity

	move_and_slide()

	if dashing:
		if dash_hit_wall():
			end_dash()

			if not is_on_floor():
				velocity.y -= gravity * delta
		else:
			dash_time_left = maxf(
				dash_time_left - delta,
				0.0
			)

			if dash_time_left <= 0.0:
				end_dash()

	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()


func move_ground(direction: Vector3, delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var current_speed := horizontal.length()

	var target_speed := maxf(
		move_speed,
		current_speed - momentum_decay * delta
	)

	var target := direction * target_speed

	horizontal = horizontal.move_toward(
		target,
		ground_acceleration * delta
	)

	velocity.x = horizontal.x
	velocity.z = horizontal.z


func move_air(direction: Vector3, delta: float) -> void:
	if direction.is_zero_approx():
		return

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var current_speed := horizontal.length()

	var target_speed := maxf(current_speed, air_speed)
	var target := direction * target_speed

	horizontal = horizontal.move_toward(
		target,
		air_acceleration * delta
	)

	velocity.x = horizontal.x
	velocity.z = horizontal.z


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


func start_dash(direction: Vector3) -> void:
	if direction.is_zero_approx():
		direction = -global_transform.basis.z

	direction.y = 0.0
	dash_direction = direction.normalized()

	velocity = dash_direction * dash_speed

	dash_time_left = dash_duration
	dash_cooldown_left = dash_cooldown


func end_dash() -> void:
	dash_time_left = 0.0
	dash_direction = Vector3.ZERO


func dash_hit_wall() -> bool:
	for i in range(get_slide_collision_count()):
		var collision := get_slide_collision(i)
		var normal := collision.get_normal()

		# ignore walkable floor surfaces
		if normal.dot(up_direction) >= cos(floor_max_angle):
			continue

		# cancel only when the surface obstructs the dash
		if normal.dot(dash_direction) < -0.1:
			return true

	return false
