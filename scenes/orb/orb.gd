
extends CharacterBody3D
class_name LightOrb

enum State {
	HELD,
	FLYING,
	RETURNING,
	ANCHORED
}

@export_group("Throw")
@export var throw_speed: float = 25.0
@export var rebound_speed: float = 35.0
@export var max_flight_time: float = 8.0
@export var max_range: float = 35.0

@export_group("Recall")
@export var recall_speed: float = 40.0
@export var recall_max_speed: float = 120.0
@export var recall_acceleration: float = 4.0
@export var max_recall_time: float = 0.6
@export var catch_distance: float = 0.3

@export_group("Held Movement")
@export var sway_amount: float = 0.002
@export var sway_limit: float = 0.15
@export var sway_smoothing: float = 16.0
@export var sway_return_speed: float = 10.0

@export var bob_amount: float = 0.025
@export var bob_frequency: float = 10.0

@export_group("Anchor")
@export var anchor_release_grace: float = 0.15

@onready var trail: CPUParticles3D = $Trail

@onready var ricochet_sound: AudioStreamPlayer3D = $Audio/Ricochet
@onready var anchor_sound: AudioStreamPlayer3D = $Audio/Anchor
@onready var throw_sound: AudioStreamPlayer = $Audio/Throw
@onready var recall_sound: AudioStreamPlayer = $Audio/Recall

const IMPACT_SCENE := preload(
	"res://scenes/effects/orb_impact.tscn"
)

const REBOUND_BURST := preload(
	"res://scenes/effects/rebound_burst.tscn"
)

var sway_target: Vector3 = Vector3.ZERO
var sway_offset: Vector3 = Vector3.ZERO
var bob_time: float = 0.0
var bob_strength: float = 0.0

var player_body: CharacterBody3D
var player_move_speed: float = 9.0

var state: State = State.HELD
var origin: Marker3D

var flight_time: float = 0.0
var recall_time: float = 0.0
var flight_collision_mask: int = 1

var anchor_ignore_left: float = 0.0


func setup(
	player: CharacterBody3D,
	marker: Marker3D,
	move_speed: float
) -> void:
	player_body = player
	origin = marker
	player_move_speed = maxf(move_speed, 0.01)
	flight_collision_mask = collision_mask

	add_collision_exception_with(player)
	catch_orb()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(origin):
		return

	match state:
		State.FLYING:
			update_flight(delta)

		State.RETURNING:
			update_recall(delta)

		State.ANCHORED:
			update_anchor()


func _input(event: InputEvent) -> void:
	if state != State.HELD:
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		sway_target.x -= event.relative.x * sway_amount
		sway_target.y += event.relative.y * sway_amount

		sway_target = sway_target.limit_length(sway_limit)


func _process(delta: float) -> void:
	if state != State.HELD:
		return

	if not is_instance_valid(player_body):
		return

	# smoothly follow the sway target
	sway_offset = sway_offset.lerp(
		sway_target,
		1.0 - exp(-sway_smoothing * delta)
	)

	# return to the resting position
	sway_target = sway_target.lerp(
		Vector3.ZERO,
		1.0 - exp(-sway_return_speed * delta)
	)

	var horizontal_speed := Vector2(
		player_body.velocity.x,
		player_body.velocity.z
	).length()

	var target_bob := 0.0

	if player_body.is_on_floor():
		target_bob = clampf(horizontal_speed / player_move_speed, 0.0, 1.0)

	bob_strength = lerpf(
		bob_strength,
		target_bob,
		1.0 - exp(-10.0 * delta)
	)

	bob_time += delta * bob_frequency * clampf(
		horizontal_speed / player_move_speed,
		0.0,
		2.0
	)

	var bob := Vector3(
		sin(bob_time * 0.5) * bob_amount,
		cos(bob_time) * bob_amount,
		0.0
	) * bob_strength

	position = sway_offset + bob


func toggle(camera: Camera3D) -> void:
	match state:
		State.HELD:
			throw_orb(camera)

		State.FLYING, State.ANCHORED:
			recall()


func can_throw(camera: Camera3D) -> bool:
	# prevent spawning the orb inside world geometry
	var query := PhysicsShapeQueryParameters3D.new()

	query.shape = $CollisionShape3D.shape
	query.transform = Transform3D(
		Basis.IDENTITY,
		camera.global_position
	)

	query.collision_mask = flight_collision_mask
	query.exclude = [get_rid(), player_body.get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	return get_world_3d().direct_space_state.intersect_shape(
		query,
		1
	).is_empty()


func throw_orb(camera: Camera3D) -> void:
	if not can_throw(camera):
		return

	var direction := -camera.global_transform.basis.z

	# detach from the camera transform
	top_level = true
	global_position = camera.global_position

	collision_mask = flight_collision_mask
	velocity = direction.normalized() * throw_speed

	flight_time = 0.0
	recall_time = 0.0
	anchor_ignore_left = 0.0

	state = State.FLYING
	reset_physics_interpolation()

	trail.emitting = true
	throw_sound.play()


func update_flight(delta: float) -> void:
	flight_time += delta

	anchor_ignore_left = maxf(
		anchor_ignore_left - delta,
		0.0
	)

	var distance := global_position.distance_to(
		origin.global_position
	)

	if flight_time >= max_flight_time or distance >= max_range:
		recall()
		return

	var motion := velocity * delta

	for i in range(4):
		if motion.is_zero_approx():
			break

		var collision := move_and_collide(motion)

		if collision == null:
			break

		var collider := collision.get_collider()

		spawn_impact(
			collision.get_position(),
			collision.get_normal()
		)

		# transfer energy when hitting a receptor
		if collider is EnergyReceptor:
			collider.activate()

		# capture the orb on anchor surfaces
		if (
			anchor_ignore_left <= 0.0
			and collider is Node
			and collider.is_in_group("orb_anchor")
		):
			anchor()
			return

		var normal := collision.get_normal()

		velocity = velocity.bounce(normal)
		motion = collision.get_remainder().bounce(normal)

		ricochet_sound.play()


func recall() -> void:
	state = State.RETURNING

	recall_time = 0.0
	velocity = Vector3.ZERO
	collision_mask = 0

	trail.emitting = true
	recall_sound.play()


func update_recall(delta: float) -> void:
	recall_time += delta

	var target := origin.global_position
	var distance := global_position.distance_to(target)

	if distance <= catch_distance:
		catch_orb()
		return

	# recover the orb if recall takes too long
	if recall_time >= max_recall_time:
		catch_orb()
		return

	var speed := clampf(
		recall_speed + distance * recall_acceleration,
		recall_speed,
		recall_max_speed
	)

	global_position = global_position.move_toward(
		target,
		speed * delta
	)

	if global_position.distance_to(target) <= catch_distance:
		catch_orb()


func catch_orb() -> void:
	state = State.HELD

	velocity = Vector3.ZERO
	flight_time = 0.0
	recall_time = 0.0
	anchor_ignore_left = 0.0
	collision_mask = 0

	sway_target = Vector3.ZERO
	sway_offset = Vector3.ZERO
	bob_strength = 0.0
	bob_time = 0.0

	# inherit the camera transform while held
	top_level = false
	transform = Transform3D.IDENTITY

	reset_physics_interpolation()

	trail.emitting = false


func can_grapple() -> bool:
	return state == State.FLYING or state == State.ANCHORED


func rebound(direction: Vector3) -> void:
	if not can_grapple():
		return

	if direction.is_zero_approx():
		return

	# prevent immediately attaching to the same anchor
	if state == State.ANCHORED:
		anchor_ignore_left = anchor_release_grace

	state = State.FLYING

	# launch away from the player
	velocity = direction.normalized() * rebound_speed

	# give the orb a fresh flight duration
	flight_time = 0.0

	trail.emitting = true
	spawn_rebound_burst()


func anchor() -> void:
	state = State.ANCHORED
	velocity = Vector3.ZERO
	flight_time = 0.0

	trail.emitting = false
	anchor_sound.play()


func update_anchor() -> void:
	# recover the orb when the player moves too far away
	if global_position.distance_to(origin.global_position) >= max_range:
		recall()


func is_anchored() -> bool:
	return state == State.ANCHORED


func spawn_impact(
	point: Vector3,
	normal: Vector3
) -> void:
	var effect := IMPACT_SCENE.instantiate() as CPUParticles3D

	get_tree().current_scene.add_child(effect)

	effect.global_position = point + normal * 0.03
	effect.direction = normal
	effect.restart()
	effect.emitting = true

func spawn_rebound_burst() -> void:
	var effect := REBOUND_BURST.instantiate() as CPUParticles3D

	get_tree().current_scene.add_child(effect)

	effect.global_position = global_position
	effect.restart()
	effect.emitting = true
