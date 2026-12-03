
extends Node3D
class_name GrappleTether


func _ready() -> void:
	top_level = true
	hide()


func update_beam(start: Vector3, end: Vector3) -> void:
	var offset := end - start
	var distance := offset.length()

	if distance < 0.01:
		hide()
		return

	var direction := offset / distance

	# choose a reference axis that is not parallel to the tether
	var reference := Vector3.UP

	if absf(direction.dot(reference)) > 0.99:
		reference = Vector3.RIGHT

	# align the cylinder's vertical axis with the tether
	var x_axis := reference.cross(direction).normalized()
	var z_axis := x_axis.cross(direction).normalized()

	var beam_basis := Basis(
		x_axis,
		direction * distance,
		z_axis
	)

	# position the tether between the player and orb
	global_transform = Transform3D(
		beam_basis,
		start.lerp(end, 0.5)
	)

	show()


func clear() -> void:
	hide()
