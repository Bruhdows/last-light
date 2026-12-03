
extends Node
class_name PlayerAudio

@export_group("Slide")
@export var slide_volume_db: float = -24.0
@export var slide_audio_fade_in: float = 0.08
@export var slide_audio_fade_out: float = 0.18

@export_group("Footsteps")
@export var footstep_distance: float = 2.2
@export var footstep_min_speed: float = 1.5
@export var footstep_max_speed: float = 10.0

@export_group("Landing")
@export var landing_min_speed: float = 5.0

@onready var dash_sound: AudioStreamPlayer = $Dash
@onready var slide_sound: AudioStreamPlayer = $Slide
@onready var grapple_sound: AudioStreamPlayer = $Grapple
@onready var rebound_sound: AudioStreamPlayer = $Rebound
@onready var footstep_sound: AudioStreamPlayer = $Footsteps
@onready var landing_sound: AudioStreamPlayer = $Landing

var slide_audio_gain: float = 0.0
var footstep_progress: float = 0.0


func play_dash() -> void:
	dash_sound.play()


func play_grapple() -> void:
	grapple_sound.play()


func play_rebound() -> void:
	rebound_sound.play()


func update_slide_audio(
	delta: float,
	speed: float,
	slide_start_speed: float,
	sliding: bool
) -> void:
	var target_gain := 0.0

	# adjust slide volume based on movement speed
	if sliding:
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


func update_footsteps(
	delta: float,
	real_velocity: Vector3,
	grounded: bool,
	sliding: bool,
	grappling: bool,
	dashing: bool
) -> void:
	# prevent footsteps during movement abilities
	if (
		not grounded
		or sliding
		or grappling
		or dashing
	):
		footstep_progress = 0.0
		return

	var speed := Vector2(
		real_velocity.x,
		real_velocity.z
	).length()

	if speed < footstep_min_speed:
		footstep_progress = 0.0
		return

	# synchronize footsteps with distance travelled
	footstep_progress += minf(speed, footstep_max_speed) * delta

	if footstep_progress >= footstep_distance:
		footstep_progress = fmod(
			footstep_progress,
			footstep_distance
		)

		footstep_sound.play()


func update_landing(
	was_grounded: bool,
	grounded: bool,
	impact_speed: float
) -> void:
	if was_grounded or not grounded:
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
