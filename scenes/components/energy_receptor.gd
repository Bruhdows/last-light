
extends StaticBody3D
class_name EnergyReceptor

signal activated

@export_group("Appearance")
@export var inactive_color: Color = Color("#ad7438")
@export var active_color: Color = Color("#35ebd9")
@export var inactive_emission: float = 0.3
@export var active_emission: float = 1.2

@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var activation_sound: AudioStreamPlayer3D = $ActivationSound

var powered: bool = false
var material: StandardMaterial3D


func _ready() -> void:
	material = StandardMaterial3D.new()
	material.emission_enabled = true

	mesh.material_override = material

	update_appearance()


func activate() -> void:
	if powered:
		return

	powered = true
	update_appearance()

	activation_sound.play()

	activated.emit()


func update_appearance() -> void:
	var color := active_color if powered else inactive_color

	# update the receptor's visual power state
	material.albedo_color = color
	material.emission = color

	material.emission_energy_multiplier = (
		active_emission if powered
		else inactive_emission
	)
