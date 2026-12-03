
extends CharacterBody3D
class_name LightOrb

enum State {
	HELD,
	FLYING,
	RETURNING
}

@export_group("Throw")
@export var throw_speed: float = 25.0
@export var max_flight_time: float = 8.0
@export var max_range: float = 35.0

@export_group("Recall")
@export var recall_speed: float = 40.0
@export var recall_max_speed: float = 120.0
@export var recall_acceleration: float = 4.0
@export var max_recall_time: float = 0.6
@export var catch_distance: float = 0.3

@export_group("Held Movement")
@export var follow_smoothing: float = 22.0
@export var max_follow_distance: float = 0.45

var state: State = State.HELD
var origin: Marker3D

var flight_time: float = 0.0
var recall_time: float = 0.0


func setup(player: CharacterBody3D, marker: Marker3D) -> void:
	top_level = true
	origin = marker

	add_collision_exception_with(player)

	global_position = origin.global_position


func _process(delta: float) -> void:
	if not is_instance_valid(origin):
		return

	if state == State.HELD:
		update_held_position(delta)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(origin):
		return

	match state:
		State.FLYING:
			update_flight(delta)

		State.RETURNING:
			update_recall(delta)


func update_held_position(delta: float) -> void:
	var target := origin.global_position

	var weight := 1.0 - exp(-follow_smoothing * delta)

	global_position = global_position.lerp(
		target,
		weight
	)

	# Prevent excessive lag during fast movement.
	var offset := global_position - target

	if offset.length() > max_follow_distance:
		global_position = target + (
			offset.normalized() * max_follow_distance
		)


func toggle(camera: Camera3D) -> void:
	match state:
		State.HELD:
			throw_orb(camera)

		State.FLYING:
			recall()


func throw_orb(camera: Camera3D) -> void:
	global_position = camera.global_position

	var direction := -camera.global_transform.basis.z

	velocity = direction.normalized() * throw_speed

	flight_time = 0.0
	recall_time = 0.0

	state = State.FLYING


func update_flight(delta: float) -> void:
	flight_time += delta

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

		var normal := collision.get_normal()

		velocity = velocity.bounce(normal)
		motion = collision.get_remainder().bounce(normal)


func recall() -> void:
	state = State.RETURNING

	recall_time = 0.0
	velocity = Vector3.ZERO


func update_recall(delta: float) -> void:
	recall_time += delta

	var target := origin.global_position
	var distance := global_position.distance_to(target)

	if distance <= catch_distance:
		catch_orb()
		return

	# Never leave the player waiting too long.
	if recall_time >= max_recall_time:
		catch_orb(true)
		return

	# Distant orbs return significantly faster.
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


func catch_orb(snap: bool = false) -> void:
	state = State.HELD

	velocity = Vector3.ZERO
	flight_time = 0.0
	recall_time = 0.0

	if snap:
		global_position = origin.global_position
