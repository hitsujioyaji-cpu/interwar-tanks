class_name HitCamera
extends Node
## Shows what your cannon shell did, on the real target: a small window for a hit, a slow zoom when it finishes a gun or a vehicle.
## The camera opens in the same instant the shell strikes, so what it shows is always what really happened.

enum Mode { ALL, WINDOW, OFF }
const NAMES: PackedStringArray = ["zoom and window", "window only", "off"]
const ZOOM_S: float = 2.9 ## real seconds
const WINDOW_S: float = 2.8
const SLOW: float = 0.2 ## how fast time runs at the impact; it picks up again so that the smoke and what follows are seen too
const HIDDEN_LAYER: int = 2 ## enemies nobody has spotted are on this layer, and these cameras do not draw it
const SETTINGS: String = "user://settings.cfg"

signal zoom_ended

var battle: Battle
var main: Camera3D
var mode: Mode = Mode.ALL
var zooming: bool = false
var window_open: bool = false
var title: String = ""
var picture: SubViewport
var _eye: Camera3D
var target: Unit ## what it is looking at
var _body: Node3D
var _offset: Vector3 ## camera seen from the target
var _hit: Vector3 ## where it was struck, seen from the target
var _middle: float = 0.9
var _age: float = 0.0

func _ready() -> void:
	picture = SubViewport.new()
	picture.render_target_update_mode = SubViewport.UPDATE_DISABLED
	picture.size = Vector2i(456, 256)
	picture.msaa_3d = Viewport.MSAA_4X
	add_child(picture)
	_eye = Camera3D.new()
	_eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_eye.cull_mask = 0xFFFFF & ~HIDDEN_LAYER
	_eye.near = 0.1
	_eye.far = 700.0
	_eye.fov = 32.0
	picture.add_child(_eye)
	_eye.current = true

func load_mode() -> void:
	var file: ConfigFile = ConfigFile.new()
	if file.load(SETTINGS) == OK:
		mode = clampi(int(file.get_value("view", "hit_camera", 0)), 0, 2) as Mode

func next_mode() -> void:
	mode = (mode + 1) % 3 as Mode
	var file: ConfigFile = ConfigFile.new()
	file.load(SETTINGS)
	file.set_value("view", "hit_camera", int(mode))
	file.save(SETTINGS)

## `decisive`: the shell finished a gun or a vehicle.
func open(unit: Unit, at: Vector3, from: Vector3, decisive: bool) -> void:
	if mode == Mode.OFF or zooming:
		return
	var is_gun: bool = unit is FieldGun
	_middle = 0.55 if is_gun else 0.95
	var place: Vector3 = free_place(unit, at, from, 6.2 if is_gun else 7.5)
	if place == Vector3.INF:
		return
	target = unit
	hide_from_cameras(target, false) # you hit it, so you may see it
	_body = target.body()
	_offset = place - _body.global_position
	_hit = at - _body.global_position
	if _hit.length() > 3.5: # a burst beside it
		_hit = Vector3.UP * _middle
	_age = 0.0
	title = target.title
	if decisive and mode == Mode.ALL:
		close_window()
		zooming = true
		main.cull_mask = 0xFFFFF & ~HIDDEN_LAYER
		Engine.time_scale = SLOW
	else:
		window_open = true
		picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_point(main if zooming else _eye)

## A place near the target from where the side that was hit can be seen: above the ground, nothing in between.
func free_place(unit: Unit, at: Vector3, from: Vector3, far: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = battle.get_world_3d().direct_space_state
	var middle: Vector3 = unit.global_position + Vector3.UP * _middle
	var towards: Vector3 = Vector3(from.x - middle.x, 0, from.z - middle.z).normalized()
	if towards == Vector3.ZERO:
		towards = Vector3.BACK
	for strict: bool in [true, false]: # trees are in the way only of the view, so they are accepted if there is nothing better
		for near: float in [1.0, 0.72]:
			for up: float in [1.7, 3.2]:
				for turn: float in [38.0, -38.0, 58.0, -58.0, 20.0, -20.0, 80.0, -80.0, 110.0, -110.0, 150.0, -150.0]:
					var p: Vector3 = battle.ground.on_ground(middle + towards.rotated(Vector3.UP, deg_to_rad(turn)) * far * near)
					p.y = maxf(p.y + up, middle.y + 0.4)
					if strict and (BattleGround.in_grove(p) or BattleGround.trees_between(p, middle) > 0.0):
						continue
					if _clear(space, p, middle, unit) and _clear(space, p, middle.lerp(at, 0.8) if at.distance_to(middle) < 3.5 else middle, unit):
						return p
	return Vector3.INF

func _clear(space: PhysicsDirectSpaceState3D, p: Vector3, to: Vector3, unit: Unit) -> bool:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p, to)
	if unit is TankUnit:
		ray.exclude = [(unit as TankUnit).tank.get_rid()]
	ray.hit_from_inside = true
	return space.intersect_ray(ray).is_empty()

## `real`: seconds as the player feels them, also when time runs slowly.
func step(real: float) -> void:
	if not zooming and not window_open:
		return
	_age += real
	if not is_instance_valid(_body) or _age > (ZOOM_S if zooming else WINDOW_S):
		end_zoom()
		close_window()
		return
	if zooming:
		Engine.time_scale = lerpf(SLOW, 1.0, smoothstep(0.7, 1.7, _age))
	_point(main if zooming else _eye)

func _point(camera: Camera3D) -> void:
	var k: float = _age / (ZOOM_S if zooming else WINDOW_S)
	var base: Vector3 = _body.get_global_transform_interpolated().origin
	var middle: Vector3 = Vector3.UP * _middle
	var arm: Vector3 = (_offset - middle).rotated(Vector3.UP, lerpf(-0.07, 0.07, k)) * lerpf(1.0, 0.76, sqrt(k))
	var shake: float = maxf(0.0, 1.0 - _age / 0.35) * 0.035 if zooming else 0.0
	camera.fov = lerpf(39.0, 33.0, sqrt(k)) if zooming else 29.0
	camera.global_position = base + middle + arm
	camera.look_at(base + middle.lerp(_hit, 0.5) + Vector3(sin(_age * 71.0), sin(_age * 93.0), 0) * shake)
	TankVisual.second_eye = camera.global_position

func end_zoom() -> void:
	if not zooming:
		return
	zooming = false
	target = null
	main.cull_mask = 0xFFFFF
	Engine.time_scale = 1.0
	TankVisual.second_eye = Vector3.INF
	zoom_ended.emit()

func close_window() -> void:
	target = null if not zooming else target
	if window_open:
		window_open = false
		picture.render_target_update_mode = SubViewport.UPDATE_DISABLED
		TankVisual.second_eye = Vector3.INF

## Enemies nobody has spotted go to the layer these cameras leave out.
static func hide_from_cameras(u: Unit, hidden: bool) -> void:
	if bool(u.get_meta("camera_hidden", false)) == hidden:
		return
	u.set_meta("camera_hidden", hidden)
	for g: Node in u.find_children("*", "GeometryInstance3D", true, false):
		if (g as GeometryInstance3D).layers != 0:
			(g as GeometryInstance3D).layers = HIDDEN_LAYER if hidden else 1
