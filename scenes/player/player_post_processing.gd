
extends CanvasLayer
class_name PlayerPostProcessing

@export var enabled: bool = true

@export_group("Movement Blur")
@export var minimum_speed: float = 9.0
@export var maximum_speed: float = 32.0
@export var maximum_blur: float = 0.045
@export var dash_blur: float = 0.065

@export_group("Camera Blur")
@export var turn_sensitivity: float = 0.006
@export var maximum_turn_blur: float = 0.025

@export_group("Response")
@export var blur_attack: float = 24.0
@export var blur_recovery: float = 10.0

@onready var blur_rect: ColorRect = $MotionBlur
@onready var shader_material: ShaderMaterial = (
	blur_rect.material as ShaderMaterial
)

var current_blur: float = 0.0
var current_turn_blur: Vector2 = Vector2.ZERO

var previous_forward: Vector3 = Vector3.ZERO
var initialized: bool = false


func update_frame(
	delta: float,
	speed: float,
	dashing: bool,
	camera: Camera3D
) -> void:
	var basis := camera.global_transform.basis
	var forward := -basis.z.normalized()

	if not initialized:
		previous_forward = forward
		initialized = true

	# calculate camera rotation independently of framerate
	var turn := Vector2(
		previous_forward.dot(basis.x),
		-previous_forward.dot(basis.y)
	) / maxf(delta, 0.001)

	previous_forward = forward

	if not enabled:
		current_blur = 0.0
		current_turn_blur = Vector2.ZERO
		blur_rect.hide()
		return

	# increase radial blur with movement speed
	var speed_factor := clampf(
		(speed - minimum_speed)
		/ maxf(maximum_speed - minimum_speed, 0.01),
		0.0,
		1.0
	)

	var target_blur := speed_factor * maximum_blur

	if dashing:
		target_blur = dash_blur

	var response := (
		blur_attack if target_blur > current_blur
		else blur_recovery
	)

	current_blur = lerpf(
		current_blur,
		target_blur,
		1.0 - exp(-response * delta)
	)

	# create directional blur while rotating the camera
	var target_turn_blur := (
		turn * turn_sensitivity
	).limit_length(maximum_turn_blur)

	current_turn_blur = current_turn_blur.lerp(
		target_turn_blur,
		1.0 - exp(-blur_attack * delta)
	)

	shader_material.set_shader_parameter(
		"radial_strength",
		current_blur
	)

	shader_material.set_shader_parameter(
		"turn_blur",
		current_turn_blur
	)

	# skip the post processing pass when unnecessary
	blur_rect.visible = (
		current_blur > 0.0005
		or current_turn_blur.length() > 0.0005
	)
