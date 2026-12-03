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
@export var slide_camera_drop: float = 0.55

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

@export_group("Audio")
@export var slide_volume_db: float = -24.0
@export var slide_audio_fade_in: float = 0.08
@export var slide_audio_fade_out: float = 0.18
@export var footstep_distance: float = 1.8
@export var footstep_min_speed: float = 1.5
@export var landing_min_speed: float = 5.0

@onready var orb_origin: Marker3D = $Head/Camera3D/OrbOrigin
@onready var orb: LightOrb = $Head/Camera3D/OrbOrigin/Orb
@onready var grapple_tether: GrappleTether = $GrappleTether
@onready var crosshair: Crosshair = $HUD/Crosshair

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var camera_rest_position: Vector3 = camera.position
@onready var head_rest_y: float = head.position.y

@onready var dash_sound: AudioStreamPlayer = $Audio/Dash
@onready var slide_sound: AudioStreamPlayer = $Audio/Slide
@onready var grapple_sound: AudioStreamPlayer = $Audio/Grapple
@onready var rebound_sound: AudioStreamPlayer = $Audio/Rebound
@onready var footstep_sound: AudioStreamPlayer = $Audio/Footsteps
@onready var landing_sound: AudioStreamPlayer = $Audio/Landing

var dash_time_left: float = 0.0
var dash_cooldown_left: float = 0.0
var dash_direction: Vector3 = Vector3.ZERO

var is_sliding: bool = false
var is_grappling: bool = false

var grapple_used: bool = false
var grapple_time_left: float = 0.0

var rebound_used: bool = false

var grapple_buffer_left: float = 0.0
var rebound_buffer_left: float = 0.0
var grapple_release_grace_left: float = 0.0

var dash_camera_impulse: float = 0.0
var dash_roll_direction: float = 0.0
var movement_camera_offset: Vector3 = Vector3.ZERO

var view_bob_time: float = 0.0
var view_bob_strength: float = 0.0
var view_bob_offset: Vector3 = Vector3.ZERO

var slide_audio_gain: float = 0.0

var footstep_progress: float = 0.0


# lifecycle and input

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.fov = base_fov
	orb.setup(self, orb_origin)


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

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event.is_action_pressed("orb_throw"):
			orb.toggle(camera)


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

	update_landing(grounded, impact_speed)
	update_footsteps(delta, dashing)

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
	update_camera(delta)
	update_view_bob(delta)
	update_grapple_tether()
	update_slide_audio(delta)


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
	dash_camera_impulse = 1.0
	dash_roll_direction = dash_direction.dot(
		global_transform.basis.x
	)
	
	dash_sound.play()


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
	
	grapple_sound.play()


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

	rebound_sound.play()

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


# camera and hud

func update_camera(delta: float) -> void:
	var speed := get_horizontal_velocity().length()
	var dashing := dash_time_left > 0.0

	# increase FOV with horizontal speed
	var speed_factor := clampf(
		(speed - move_speed) / maxf(dash_speed - move_speed, 0.01),
		0.0,
		1.0
	)

	var target_fov := lerpf(base_fov, max_fov, speed_factor)
	var fov_response := fov_smoothing

	# slight camera roll when strafing
	var strafe := Input.get_axis("move_left", "move_right")
	var target_tilt := -strafe * camera_tilt
	var tilt_response := camera_smoothing
	var target_offset := Vector3.ZERO

	if movement_effects_enabled:
		# emphasize the speed and posture of sliding
		if is_sliding:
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
			target_offset.z = dash_camera_kick * dash_camera_impulse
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

	if is_sliding:
		target_height -= slide_camera_drop

	if movement_effects_enabled:
		height_response = (
			slide_camera_attack if is_sliding
			else slide_camera_recovery
		)

	head.position.y = lerpf(
		head.position.y,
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
		dash_camera_impulse *= exp(-dash_camera_recovery * delta)


func update_view_bob(delta: float) -> void:
	var speed := get_horizontal_velocity().length()
	var target_strength := 0.0

	# only bob while moving along the ground
	if (
		view_bob_enabled
		and is_on_floor()
		and not is_sliding
		and not is_grappling
		and dash_time_left <= 0.0
	):
		target_strength = clampf(
			speed / move_speed,
			0.0,
			1.0
		)

	var weight := 1.0 - exp(-view_bob_smoothing * delta)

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



func update_slide_audio(delta: float) -> void:
	var speed := get_horizontal_velocity().length()
	var target_gain := 0.0

	# adjust slide volume based on movement speed
	if is_sliding:
		target_gain = clampf(
			speed / slide_start_speed,
			0.0,
			1.0
		)

	var fade_duration := (
		slide_audio_fade_in if target_gain > slide_audio_gain
		else slide_audio_fade_out
	)

	slide_audio_gain = move_toward(
		slide_audio_gain,
		target_gain,
		delta / maxf(fade_duration, 0.001)
	)

	# fade in and out without restarting the sound
	slide_sound.volume_db = (
		slide_volume_db
		+ linear_to_db(maxf(slide_audio_gain, 0.0001))
	)

	if slide_audio_gain > 0.001:
		if not slide_sound.playing:
			slide_sound.play()
	elif slide_sound.playing:
		slide_sound.stop()


func update_footsteps(delta: float, dashing: bool) -> void:
	# prevent footsteps during movement abilities
	if (
		not is_on_floor()
		or is_sliding
		or is_grappling
		or dashing
	):
		footstep_progress = 0.0
		return

	var real_velocity := get_real_velocity()

	var speed := Vector2(
		real_velocity.x,
		real_velocity.z
	).length()

	if speed < footstep_min_speed:
		footstep_progress = 0.0
		return

	# synchronize footsteps with distance travelled
	footstep_progress += speed * delta

	if footstep_progress >= footstep_distance:
		footstep_progress = fmod(
			footstep_progress,
			footstep_distance
		)

		footstep_sound.play()


func update_landing(
	was_grounded: bool,
	impact_speed: float
) -> void:
	if was_grounded or not is_on_floor():
		return

	if impact_speed < landing_min_speed:
		return

	# make harder landings sound heavier
	var strength := clampf(
		(impact_speed - landing_min_speed) / 20.0,
		0.0,
		1.0
	)

	landing_sound.volume_db = lerpf(
		-10.0,
		0.0,
		strength
	)

	landing_sound.play()
