extends AnimatableBody3D
class_name PoweredDoor

@export var receptor: EnergyReceptor

@export_group("Movement")
@export var open_offset: Vector3 = Vector3(0, 3.2, 0)
@export var open_duration: float = 0.7

@onready var opening_sound: AudioStreamPlayer3D = $OpeningSound

var closed_position: Vector3
var opened: bool = false


func _ready() -> void:
	closed_position = position

	if is_instance_valid(receptor):
		receptor.activated.connect(open)

		if receptor.powered:
			open()


func open() -> void:
	if opened:
		return

	opened = true

	opening_sound.play()

	# smoothly move the door out of the doorway
	var tween := create_tween()

	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_IN_OUT)

	tween.tween_property(
		self,
		"position",
		closed_position + open_offset,
		open_duration
	)
