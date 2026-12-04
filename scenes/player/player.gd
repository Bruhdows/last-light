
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

@export_group("Slide")
@export var slide_start_speed: float = 13.0
@export var slide_min_speed: float = 5.0
@export var slide_friction: float = 3.0
@export var slide_steering: float = 8.0

@export_group("Grapple")
@export var grapple_speed: float = 28.0
@export var grapple_acceleration: float = 65.0
@export var grapple_min_distance: float = 3.0
@export var grapple_max_distance: float = 35.0
@export var grapple_duration: float = 0.65

@export_group("Anchored Grapple")
@export var anchored_grapple_speed: float = 32.0
@export var anchored_grapple_acceleration: float = 90.0
@export var anchored_grapple_duration: float = 1.25
@export var anchored_grapple_min_distance: float = 1.5

@export_group("Rebound")
@export var rebound_range: float = 5.0
@export var rebound_speed: float = 26.0
@export var rebound_max_speed: float = 34.0
@export var rebound_multiplier: float = 1.1

@export_group("Input Buffering")
@export var grapple_buffer_duration: float = 0.8
@export var rebound_buffer_duration: float = 1.0
@export var grapple_tap_duration: float = 0.15

@export_group("Camera")
@export var mouse_sensitivity: float = 0.002

@onready var head: PlayerCamera = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var audio: PlayerAudio = $Audio
@onready var post_processing: PlayerPostProcessing = $PostProcessing

@onready var orb_origin: Marker3D = $Head/Camera3D/OrbOrigin
@onready var orb: LightOrb = $Head/Camera3D/OrbOrigin/Orb

@onready var grapple_tether: GrappleTether = $GrappleTether
@onready var crosshair: Crosshair = $HUD/Crosshair

var dash_time_left: float = 0.0
var dash_cooldown_left: float = 0.0
var dash_direction: Vector3 = Vector3.ZERO

var is_sliding: bool = false
var is_grappling: bool = false

var grapple_used: bool = false
var grapple_time_left: float = 0.0

var rebound_used: bool = false
var orb_toggle_pending: bool = false

var grapple_buffer_left: float = 0.0
var rebound_buffer_left: float = 0.0
var grapple_release_grace_left: float = 0.0


# lifecycle and input

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	orb.setup(self, orb_origin, move_speed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		orb_toggle_pending = false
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

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event.is_action_pressed("orb_throw"):
			orb_toggle_pending = true


func _physics_process(delta: float) -> void:
	# process pending orb input during the physics update
	if orb_toggle_pending:
		orb_toggle_pending = false

		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			orb.toggle(camera)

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

	update_ability_buffers(delta)

	var rebounding := (
		not dashing
		and rebound_buffer_left > 0.0
		and try_rebound()
	)

	if rebounding:
		# consume pending inputs after a successful rebound
		rebound_buffer_left = 0.0
		grapple_buffer_left = 0.0
	else:
		update_grapple_state(dashing, delta)

	if not dashing and not rebounding:
		if not grounded:
			velocity.y -= gravity * delta

		if is_grappling:
			is_sliding = false
			move_grapple(delta)
		else:
			update_slide_state(grounded, jumping)

			if is_sliding:
				move_slide(wish_dir, delta)
			elif grounded and not jumping:
				if wish_dir.is_zero_approx():
					apply_friction(delta)
				else:
					move_ground(wish_dir, delta)
			else:
				move_air(wish_dir, delta)

			if jumping:
				velocity.y = jump_velocity

	var impact_speed := maxf(-velocity.y, 0.0)

	move_and_slide()

	audio.update_landing(
		grounded,
		is_on_floor(),
		impact_speed
	)

	audio.update_footsteps(
		delta,
		get_real_velocity(),
		is_on_floor(),
		is_sliding,
		is_grappling,
		dashing
	)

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

	# restore grapple availability after returning to the ground
	if is_on_floor() and not is_grappling:
		grapple_used = false

	# restore rebound availability after landing
	if is_on_floor() and not rebounding:
		rebound_used = false

	update_crosshair()

	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()


func _process(delta: float) -> void:
	var speed := get_horizontal_velocity().length()

	head.update_frame(
		delta,
		speed,
		move_speed,
		dash_speed,
		is_on_floor(),
		is_sliding,
		is_grappling,
		dash_time_left > 0.0
	)

	update_grapple_tether()

	audio.update_slide_audio(
		delta,
		speed,
		slide_start_speed,
		is_sliding
	)

	post_processing.update_frame(
		delta,
		velocity.length(),
		dash_time_left > 0.0,
		camera
	)


# movement

func move_ground(direction: Vector3, delta: float) -> void:
	var horizontal := get_horizontal_velocity()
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

	set_horizontal_velocity(horizontal)


func move_air(direction: Vector3, delta: float) -> void:
	if direction.is_zero_approx():
		return

	var horizontal := get_horizontal_velocity()
	var current_speed := horizontal.length()

	var target_speed := maxf(current_speed, air_speed)
	var target := direction * target_speed

	horizontal = horizontal.move_toward(
		target,
		air_acceleration * delta
	)

	set_horizontal_velocity(horizontal)


func apply_friction(delta: float) -> void:
	var horizontal := get_horizontal_velocity()
	var speed := horizontal.length()

	if speed < 0.01:
		set_horizontal_velocity(Vector3.ZERO)
		return

	var new_speed := maxf(
		speed - speed * ground_friction * delta,
		0.0
	)

	set_horizontal_velocity(
		horizontal.normalized() * new_speed
	)


func get_horizontal_velocity() -> Vector3:
	return Vector3(velocity.x, 0.0, velocity.z)


func set_horizontal_velocity(horizontal: Vector3) -> void:
	velocity.x = horizontal.x
	velocity.z = horizontal.z


# sliding

func update_slide_state(grounded: bool, jumping: bool) -> void:
	if not grounded or jumping or not Input.is_action_pressed("slide"):
		is_sliding = false
		return

	if not is_sliding:
		if get_horizontal_velocity().length() >= slide_min_speed:
			start_slide()


func start_slide() -> void:
	var horizontal := get_horizontal_velocity()
	var speed := maxf(horizontal.length(), slide_start_speed)

	set_horizontal_velocity(
		horizontal.normalized() * speed
	)

	is_sliding = true


func move_slide(direction: Vector3, delta: float) -> void:
	var horizontal := get_horizontal_velocity()
	var speed := horizontal.length()

	if speed < 0.01:
		set_horizontal_velocity(Vector3.ZERO)
		return

	# allow limited steering without adding speed
	if not direction.is_zero_approx():
		var target := direction * speed

		horizontal = horizontal.move_toward(
			target,
			slide_steering * delta
		)

	# gradually lose momentum while sliding
	horizontal = horizontal.move_toward(
		Vector3.ZERO,
		slide_friction * delta
	)

	set_horizontal_velocity(horizontal)


# dashing

func start_dash(direction: Vector3) -> void:
	if direction.is_zero_approx():
		direction = -global_transform.basis.z

	direction.y = 0.0
	dash_direction = direction.normalized()

	is_sliding = false
	velocity = dash_direction * dash_speed

	dash_time_left = dash_duration
	dash_cooldown_left = dash_cooldown

	# trigger a camera impulse independently of movement speed
	head.trigger_dash(
		dash_direction.dot(global_transform.basis.x)
	)

	audio.play_dash()


func end_dash() -> void:
	dash_time_left = 0.0
	dash_direction = Vector3.ZERO


func dash_hit_wall() -> bool:
	for i in range(get_slide_collision_count()):
		var collision := get_slide_collision(i)
		var normal := collision.get_normal()

		if normal.dot(up_direction) >= cos(floor_max_angle):
			continue

		if normal.dot(dash_direction) < -0.1:
			return true

	return false


# grappling

func update_grapple_state(dashing: bool, delta: float) -> void:
	if is_grappling:
		grapple_time_left = maxf(
			grapple_time_left - delta,
			0.0
		)

		grapple_release_grace_left = maxf(
			grapple_release_grace_left - delta,
			0.0
		)

		var released := (
			not Input.is_action_pressed("grapple")
			and grapple_release_grace_left <= 0.0
		)

		# detach when the player reaches the orb or loses connection
		if (
			dashing
			or released
			or not can_grapple()
			or grapple_time_left <= 0.0
		):
			end_grapple()

		return

	# prevent repeated grappling while airborne
	if dashing or grapple_used:
		return

	# require a new button press to initiate a grapple
	# allow the buffered press to activate once in range
	if grapple_buffer_left > 0.0 and can_grapple():
		grapple_buffer_left = 0.0
		start_grapple()


func start_grapple() -> void:
	is_grappling = true
	grapple_used = true
	is_sliding = false

	grapple_time_left = (
		anchored_grapple_duration if orb.is_anchored()
		else grapple_duration
	)

	# allow early taps to produce a short grapple
	grapple_release_grace_left = (
		0.0 if Input.is_action_pressed("grapple")
		else grapple_tap_duration
	)

	audio.play_grapple()


func end_grapple() -> void:
	is_grappling = false
	grapple_time_left = 0.0
	grapple_release_grace_left = 0.0
	grapple_tether.clear()


func can_grapple() -> bool:
	if not orb.can_grapple():
		return false

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false

	var distance := global_position.distance_to(orb.global_position)

	var min_distance := (
		anchored_grapple_min_distance if orb.is_anchored()
		else grapple_min_distance
	)

	if distance <= min_distance:
		return false

	if distance > grapple_max_distance:
		return false

	return has_orb_line_of_sight()


func has_orb_line_of_sight() -> bool:
	# prevent grappling through walls
	var query := PhysicsRayQueryParameters3D.create(
		camera.global_position,
		orb.global_position,
		orb.flight_collision_mask,
		[get_rid(), orb.get_rid()]
	)

	query.hit_from_inside = true

	var result := get_world_3d().direct_space_state.intersect_ray(query)

	return result.is_empty()


func move_grapple(delta: float) -> void:
	var direction := global_position.direction_to(
		orb.global_position
	)

	var speed := (
		anchored_grapple_speed if orb.is_anchored()
		else grapple_speed
	)

	var acceleration := (
		anchored_grapple_acceleration if orb.is_anchored()
		else grapple_acceleration
	)

	# preserve existing momentum when moving above grapple speed
	var target_speed := maxf(
		velocity.length(),
		speed
	)

	var target := direction * target_speed

	# gradually accelerate towards the orb
	velocity = velocity.move_toward(
		target,
		acceleration * delta
	)


func update_grapple_tether() -> void:
	if not is_grappling or not orb.can_grapple():
		grapple_tether.clear()
		return

	grapple_tether.update_beam(
		orb_origin.global_position,
		orb.global_position
	)


# rebound

func can_rebound() -> bool:
	if rebound_used or not orb.can_grapple():
		return false

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false

	var distance := global_position.distance_to(orb.global_position)

	if distance > rebound_range or distance < 0.1:
		return false

	return has_orb_line_of_sight()


func try_rebound() -> bool:
	if not can_rebound():
		return false

	var normal := orb.global_position.direction_to(global_position)
	var outward_speed := velocity.dot(normal)

	# preserve momentum parallel to the rebound surface
	var tangent := velocity - normal * outward_speed

	# reward approaching the orb at high speed
	var launch_speed := maxf(
		rebound_speed,
		-outward_speed * rebound_multiplier
	)

	velocity = (
		tangent + normal * launch_speed
	).limit_length(rebound_max_speed)

	rebound_used = true
	is_sliding = false

	end_grapple()
	orb.rebound(-normal)

	audio.play_rebound()

	return true


# input buffering

func update_ability_buffers(delta: float) -> void:
	grapple_buffer_left = maxf(
		grapple_buffer_left - delta,
		0.0
	)

	rebound_buffer_left = maxf(
		rebound_buffer_left - delta,
		0.0
	)

	# discard pending inputs when the orb is unavailable
	if (
		Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
		or not orb.can_grapple()
	):
		grapple_buffer_left = 0.0
		rebound_buffer_left = 0.0
		return

	# remember early ability inputs
	if (
		Input.is_action_just_pressed("grapple")
		and not grapple_used
		and not is_grappling
	):
		grapple_buffer_left = grapple_buffer_duration

	if (
		Input.is_action_just_pressed("rebound")
		and not rebound_used
	):
		rebound_buffer_left = rebound_buffer_duration


# hud

func update_crosshair() -> void:
	var dashing := dash_time_left > 0.0

	var grapple_available := (
		not dashing
		and not grapple_used
		and can_grapple()
	)

	var rebound_available := (
		not dashing
		and can_rebound()
	)

	crosshair.set_abilities(
		grapple_available,
		rebound_available,
		is_grappling
	)
