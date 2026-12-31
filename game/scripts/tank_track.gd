class_name TankTrack
extends MultiMeshInstance3D
## One track: copies of a single link, placed pin to pin along the track's own outline.

var travel: float = 0.0: ## metres this side has driven, forward is positive
	set(value):
		travel = value
		_place()
var _bend_z: PackedFloat32Array = []
var _bend: PackedFloat32Array = []
var _low: float = 0.0
var _pins: PackedVector2Array = [] # x = height, y = z, from the ground run towards the tail
var _x: float = 0.0
var pitch: float = 0.25 ## metres from pin to pin

func setup(link: Mesh, pins: Array, x: float, mat: Material) -> void:
	_x = x
	for p: Array in pins:
		_pins.append(Vector2(p[0], p[1]))
	pitch = 0.0
	_low = INF
	for p: Vector2 in _pins:
		_low = minf(_low, p.x)
	for i: int in _pins.size():
		pitch += _pins[i].distance_to(_pins[i - 1]) / _pins.size()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = link
	multimesh.instance_count = _pins.size()
	material_override = mat
	_place()
	for i: int in _pins.size():
		var at: Vector3 = multimesh.get_instance_transform(i).origin
		multimesh.set_instance_custom_data(i, Color(at.x, at.y, at.z, 0.0))

## Lets the ground run follow the ground: `up` metres at each `z`. Shown at the next change of `travel`.
func set_bend(z: PackedFloat32Array, up: PackedFloat32Array) -> void:
	_bend_z = z
	_bend = up

static func bend_at(z: PackedFloat32Array, up: PackedFloat32Array, at: float) -> float:
	if z.is_empty():
		return 0.0
	for i: int in range(1, z.size()):
		if at < z[i]:
			return lerpf(up[i - 1], up[i], clampf(inverse_lerp(z[i - 1], z[i], at), 0.0, 1.0))
	return up[-1]

func _pin(at: float) -> Vector2:
	var i: int = floori(at)
	var p: Vector2 = _pins[posmod(i, _pins.size())].lerp(_pins[posmod(i + 1, _pins.size())], at - i)
	if p.x < _low + 0.05:
		p.x += bend_at(_bend_z, _bend, p.y)
	return p

func _place() -> void:
	var shift: float = travel / pitch
	var a: Vector2 = _pin(shift - 1.0)
	for i: int in _pins.size():
		var b: Vector2 = _pin(shift + i)
		var along: Vector3 = Vector3(0.0, b.x - a.x, b.y - a.y).normalized()
		var link_basis: Basis = Basis(Vector3.RIGHT, along.cross(Vector3.RIGHT), along)
		multimesh.set_instance_transform(i, Transform3D(link_basis, Vector3(_x, (a.x + b.x) * 0.5, (a.y + b.y) * 0.5)))
		a = b
