
extends Control
class_name Crosshair

@export_group("Appearance")
@export var crosshair_color: Color = Color("#e2e8f0")
@export var grapple_color: Color = Color("#35ebd9")
@export var rebound_color: Color = Color("#ffad52")

@export var dot_size: float = 2.0
@export var indicator_radius: float = 9.0
@export var line_width: float = 2.0
@export var inactive_opacity: float = 0.12
@export var smoothing: float = 25.0

var grapple_available: bool = false
var rebound_available: bool = false
var grappling: bool = false

var grapple_strength: float = 0.0
var rebound_strength: float = 0.0
var active_strength: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_abilities(
	can_grapple: bool,
	can_rebound: bool,
	is_grappling: bool
) -> void:
	grapple_available = can_grapple
	rebound_available = can_rebound
	grappling = is_grappling


func _process(delta: float) -> void:
	var weight := 1.0 - exp(-smoothing * delta)

	# smoothly transition between ability states
	grapple_strength = lerpf(
		grapple_strength,
		1.0 if grapple_available or grappling else 0.0,
		weight
	)

	rebound_strength = lerpf(
		rebound_strength,
		1.0 if rebound_available else 0.0,
		weight
	)

	active_strength = lerpf(
		active_strength,
		1.0 if grappling else 0.0,
		weight
	)

	queue_redraw()


func _draw() -> void:
	var center := (size * 0.5).round()

	# draw the central crosshair
	var dot_rect := Rect2(
		center - Vector2.ONE * dot_size * 0.5,
		Vector2.ONE * dot_size
	)

	draw_rect(
		dot_rect.grow(1.0),
		Color(0.0, 0.0, 0.0, 0.6)
	)

	draw_rect(dot_rect, crosshair_color)

	# draw the grapple indicators on the sides
	var grapple_tint := crosshair_color.lerp(
		grapple_color,
		grapple_strength
	)

	grapple_tint.a = lerpf(
		inactive_opacity,
		1.0,
		grapple_strength
	)

	var grapple_width := line_width + active_strength * 0.5

	draw_indicator(
		center, -32.0, 32.0,
		grapple_tint, grapple_width
	)

	draw_indicator(
		center, 148.0, 212.0,
		grapple_tint, grapple_width
	)

	# draw the rebound indicators above and below
	var rebound_tint := crosshair_color.lerp(
		rebound_color,
		rebound_strength
	)

	rebound_tint.a = lerpf(
		inactive_opacity,
		1.0,
		rebound_strength
	)

	draw_indicator(
		center, 58.0, 122.0,
		rebound_tint, line_width
	)

	draw_indicator(
		center, 238.0, 302.0,
		rebound_tint, line_width
	)


func draw_indicator(
	center: Vector2,
	start_angle: float,
	end_angle: float,
	color: Color,
	width: float
) -> void:
	# draw a subtle outline for visibility
	draw_arc(
		center,
		indicator_radius,
		deg_to_rad(start_angle),
		deg_to_rad(end_angle),
		24,
		Color(0.0, 0.0, 0.0, color.a * 0.5),
		width + 1.0,
		true
	)

	# draw the antialiased indicator
	draw_arc(
		center,
		indicator_radius,
		deg_to_rad(start_angle),
		deg_to_rad(end_angle),
		24,
		color,
		width,
		true
	)
