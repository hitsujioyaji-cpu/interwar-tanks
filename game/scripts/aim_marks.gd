class_name AimMarks
extends Control
## With the controller, from outside: a dot where you look, a ring where the gun really points.

var camera: Camera3D
var gun_at: Vector3
var ready_to_fire: bool = false
var stop: int = 0 ## the gun cannot follow: it is at its lowest (-1) or highest (1)
var swinging: bool = false ## the sight opens as soon as the gun is there

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	draw_circle(size * 0.5, 4.5, Color(0, 0, 0, 0.6))
	draw_circle(size * 0.5, 3.0, Color(1, 1, 1, 0.9))
	if camera.is_position_behind(gun_at):
		return
	var p: Vector2 = camera.unproject_position(gun_at)
	draw_arc(p, 13.0, 0.0, TAU, 40, Color(0, 0, 0, 0.6), 5.0, true)
	draw_arc(p, 13.0, 0.0, TAU, 40, Color(0.55, 1.0, 0.5) if ready_to_fire else Color(1.0, 0.75, 0.35), 2.5, true)
	var text: String = "gun swinging" if swinging else "gun at its lowest" if stop < 0 else "gun at its highest" if stop > 0 else ""
	if text != "":
		var big: int = maxi(roundi(20.0 * size.y / 1080.0), 8)
		var at: Vector2 = p + Vector2(22, 7)
		draw_string_outline(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 5, Color(0, 0, 0, 0.7))
		draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(1.0, 0.75, 0.4))
