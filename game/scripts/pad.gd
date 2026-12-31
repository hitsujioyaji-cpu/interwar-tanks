class_name Pad
extends RefCounted
## Reads an Xbox controller. Sticks have a dead middle and are gentle near it.

const DEAD: float = 0.16

static func device() -> int:
	var all: Array[int] = Input.get_connected_joypads()
	return all[0] if all else 0

## -1 to 1. A higher `gentle` gives finer control near the middle.
static func stick(axis: JoyAxis, gentle: float) -> float:
	var v: float = Input.get_joy_axis(device(), axis)
	return signf(v) * pow(clampf((absf(v) - DEAD) / (1.0 - DEAD - 0.03), 0.0, 1.0), gentle)

static func pulled(trigger: JoyAxis) -> bool:
	return Input.get_joy_axis(device(), trigger) > 0.4

static func held(button: JoyButton) -> bool:
	return Input.is_joy_button_pressed(device(), button)

static func shake(weak: float, strong: float, seconds: float) -> void:
	Input.start_joy_vibration(device(), weak, strong, seconds)
