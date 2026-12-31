class_name Effects
extends Node3D
## Flash, smoke, dirt, sparks, fire and shell marks. All pictures are made here; nothing is downloaded.

static var _puff: Texture2D
static var _marks: Array[Texture2D] = []
var player_shot: bool = false ## the shell being worked on is the player's own: its effects are never left out, the hit camera may look at them
var _on_tank: Dictionary = {} # tank -> its smoke

static func puff() -> Texture2D: # a soft, uneven ball
	if _puff == null:
		var n: FastNoiseLite = FastNoiseLite.new()
		n.frequency = 0.045
		n.fractal_octaves = 4
		var im: Image = Image.create_empty(128, 128, true, Image.FORMAT_RGBA8)
		for y: int in 128:
			for x: int in 128:
				var r: float = Vector2(x - 63.5, y - 63.5).length() / 63.5
				var k: float = n.get_noise_2d(x, y)
				var a: float = clampf((1.0 - r) * 1.7 + k * 0.9 - 0.25, 0.0, 1.0) * smoothstep(1.0, 0.75, r)
				var c: float = clampf(0.86 + k * 0.35 - (y - 64) / 420.0, 0.0, 1.0)
				im.set_pixel(x, y, Color(c, c, c, a))
		im.generate_mipmaps()
		_puff = ImageTexture.create_from_image(im)
	return _puff

static func _mark_picture(through: bool) -> Texture2D:
	if _marks.is_empty():
		for kind: int in 2:
			var im: Image = Image.create_empty(64, 64, true, Image.FORMAT_RGBA8)
			var n: FastNoiseLite = FastNoiseLite.new()
			n.frequency = 0.12
			for y: int in 64:
				for x: int in 64:
					var r: float = Vector2(x - 31.5, y - 31.5).length() / 31.5 + n.get_noise_2d(x, y) * 0.22
					var c: Color = Color(0.5, 0.48, 0.45, smoothstep(0.85, 0.6, r))
					if kind == 0: # hole: black inside, bright torn rim
						c = Color(0.01, 0.01, 0.01, 1.0) if r < 0.45 else Color(0.55, 0.53, 0.5, 1.0) if r < 0.6 else Color(0.1, 0.09, 0.08, smoothstep(1.0, 0.6, r))
					im.set_pixel(x, y, c)
			im.generate_mipmaps()
			_marks.append(ImageTexture.create_from_image(im))
	return _marks[0 if through else 1]

func _particles(count: int, life: float, once: bool, size: float, grow: float, colours: Array[Color], glow: bool = false) -> GPUParticles3D:
	var p: GPUParticles3D = GPUParticles3D.new()
	p.amount = count
	p.lifetime = life
	p.one_shot = once
	p.explosiveness = 0.95 if once else 0.0
	p.visibility_aabb = AABB(Vector3(-15, -5, -15), Vector3(30, 40, 30))
	p.interpolate = true
	var m: ParticleProcessMaterial = ParticleProcessMaterial.new()
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.scale_min = size * 0.7
	m.scale_max = size * 1.3
	var curve: Curve = Curve.new()
	curve.max_value = maxf(grow, 1.0)
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, grow))
	var ct: CurveTexture = CurveTexture.new()
	ct.curve = curve
	m.scale_curve = ct
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	g.colors = PackedColorArray(colours)
	var gt: GradientTexture1D = GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	var q: QuadMesh = QuadMesh.new()
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_texture = puff()
	look.vertex_color_use_as_albedo = true
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = 0.4
	if glow:
		look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = look
	p.draw_pass_1 = q
	return p

func _burst(p: GPUParticles3D, at: Vector3, way: Vector3, spread: float, slow: float, fast: float, pull: Vector3, damp: float) -> void:
	var m: ParticleProcessMaterial = p.process_material
	m.direction = way
	m.spread = spread
	m.initial_velocity_min = slow
	m.initial_velocity_max = fast
	m.gravity = pull
	m.damping_min = damp
	m.damping_max = damp
	add_child(p)
	p.global_position = at
	p.reset_physics_interpolation()
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)

func _light(at: Vector3, power: float, reach: float, time: float) -> void:
	var l: OmniLight3D = OmniLight3D.new()
	l.light_color = Color("#ffc27a")
	l.light_energy = power
	l.omni_range = reach
	add_child(l)
	l.global_position = at
	var t: Tween = create_tween()
	t.tween_property(l, "light_energy", 0.0, time)
	t.tween_callback(l.queue_free)

## One bullet or a short burst from a rifle: a thin streak and a spark at the muzzle.
func rifle(at: Vector3, to: Vector3) -> void:
	if not _wanted(at):
		return
	var way: Vector3 = (to - at).normalized()
	_burst(_particles(3, 0.07, true, 0.12, 1.2, [Color(1, 0.9, 0.6, 1), Color(1, 0.6, 0.2, 0.9), Color(0.8, 0.2, 0, 0)], true), at + way * 0.7, way, 10.0, 1.0, 4.0, Vector3.ZERO, 0.0)

## Small effects far from the camera are not worth making.
func _wanted(at: Vector3) -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if player_shot:
		return true
	var c: Camera3D = get_viewport().get_camera_3d()
	return c != null and c.global_position.distance_to(at) < 260.0 and get_child_count() < 160

func burst_shell(at: Vector3, size: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_light(at + Vector3.UP * 0.5, 6.0, 9.0 * size, 0.12)
	_burst(_particles(8, 0.14, true, 0.7 * size, 1.8, [Color(1, 0.9, 0.6, 1), Color(1, 0.5, 0.15, 0.9), Color(0.5, 0.1, 0, 0)], true), at, Vector3.UP, 80.0, 1.0, 6.0, Vector3.ZERO, 0.0)
	_burst(_particles(34, 2.4, true, 0.6 * size, 4.2, [Color(0.36, 0.31, 0.24, 0.95), Color(0.5, 0.44, 0.34, 0.7), Color(0.62, 0.57, 0.46, 0)]), at, Vector3.UP, 38.0, 1.5, 9.0 * size, Vector3(0.2, -2.0, 0), 2.5)

func muzzle(at: Vector3, way: Vector3, small: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if small:
		rifle(at - way * 0.7, at + way)
		return
	_light(at + way * 0.4, 5.0, 7.0, 0.09)
	_burst(_particles(10, 0.09, true, 0.35, 1.6, [Color(1, 0.9, 0.6, 1), Color(1, 0.6, 0.2, 0.9), Color(0.8, 0.2, 0, 0)], true), at, way, 12.0, 3.0, 12.0, Vector3.ZERO, 0.0)
	_burst(_particles(36, 1.8, true, 0.4, 4.0, [Color(0.85, 0.83, 0.78, 0.55), Color(0.8, 0.78, 0.74, 0.4), Color(0.75, 0.74, 0.7, 0)]), at, way, 9.0, 0.3, 5.0, Vector3(0.3, 0.35, 0), 4.0)

func dirt(at: Vector3, normal: Vector3, size: float = 1.0) -> void:
	if not _wanted(at):
		return
	_burst(_particles(6 if size < 1.0 else 22, 1.6 * maxf(size, 0.5), true, 0.35 * size, 4.0, [Color(0.52, 0.45, 0.33, 0.9), Color(0.58, 0.51, 0.38, 0.65), Color(0.65, 0.59, 0.46, 0)]), at, (normal + Vector3.UP).normalized(), 28.0, 1.0, 7.0 * maxf(size, 0.5), Vector3(0, -3.0, 0), 2.0)

func sparks(at: Vector3, normal: Vector3) -> void:
	if not _wanted(at):
		return
	_light(at + normal * 0.2, 3.0, 4.0, 0.07)
	_burst(_particles(20, 0.35, true, 0.05, 0.4, [Color(1, 0.95, 0.7, 1), Color(1, 0.7, 0.3, 1), Color(1, 0.3, 0.1, 0)], true), at, normal, 55.0, 4.0, 14.0, Vector3(0, -9.8, 0), 0.0)
	_burst(_particles(8, 0.9, true, 0.2, 3.5, [Color(0.4, 0.38, 0.35, 0.7), Color(0.5, 0.48, 0.45, 0.45), Color(0.6, 0.58, 0.55, 0)]), at, normal, 35.0, 0.5, 2.5, Vector3(0, 0.6, 0), 2.0)

## A gun or a vehicle is finished: flash, flying splinters and a dark cloud.
func finished(at: Vector3) -> void:
	if not _wanted(at):
		return
	_light(at + Vector3.UP * 0.4, 9.0, 10.0, 0.2)
	_burst(_particles(14, 0.22, true, 0.45, 1.9, [Color(1, 0.92, 0.65, 1), Color(1, 0.5, 0.15, 0.95), Color(0.4, 0.1, 0.02, 0)], true), at, Vector3.UP, 85.0, 1.0, 6.0, Vector3.ZERO, 1.0)
	_burst(_particles(46, 1.1, true, 0.055, 0.8, [Color(1, 0.85, 0.5, 1), Color(0.25, 0.22, 0.2, 1), Color(0.15, 0.14, 0.13, 1)]), at, Vector3.UP, 75.0, 3.0, 13.0, Vector3(0, -9.8, 0), 0.2)
	_burst(_particles(34, 3.2, true, 0.5, 4.0, [Color(0.07, 0.065, 0.06, 0.95), Color(0.13, 0.12, 0.11, 0.75), Color(0.35, 0.34, 0.32, 0)]), at, Vector3.UP, 42.0, 0.8, 5.0, Vector3(0.4, 0.9, 0), 1.8)

func blast(at: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_light(at + Vector3.UP, 16.0, 22.0, 0.5)
	_burst(_particles(30, 0.7, true, 1.4, 2.4, [Color(1, 0.9, 0.6, 1), Color(1, 0.5, 0.15, 0.95), Color(0.3, 0.08, 0.02, 0)], true), at, Vector3.UP, 70.0, 2.0, 9.0, Vector3(0, 2.0, 0), 3.0)
	_burst(_particles(40, 4.0, true, 1.4, 3.2, [Color(0.12, 0.11, 0.1, 0.95), Color(0.16, 0.15, 0.14, 0.8), Color(0.35, 0.34, 0.33, 0)]), at, Vector3.UP, 50.0, 1.5, 7.0, Vector3(0.6, 1.2, 0), 1.5)

## Shell mark on the plate it hit. Turns with the turret.
func mark(node: Node3D, at: Vector3, normal: Vector3, through: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var d: Decal = Decal.new()
	d.size = Vector3(0.13, 0.12, 0.13) if through else Vector3(0.1, 0.12, 0.1)
	d.texture_albedo = _mark_picture(through)
	d.upper_fade = 0.01
	d.lower_fade = 0.01
	d.distance_fade_enabled = true
	d.distance_fade_begin = 60.0
	node.add_child(d)
	d.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), at)
	var all: Array[Node] = node.find_children("*", "Decal", false, false)
	if all.size() > 16:
		all[0].queue_free()

## Thin dark smoke that stays over a wrecked gun.
func smoke_at(node: Node3D, at: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var p: GPUParticles3D = _particles(36, 5.0, false, 0.5, 4.5, [Color(0.08, 0.08, 0.08, 0), Color(0.1, 0.095, 0.09, 0.7), Color(0.35, 0.35, 0.35, 0)])
	var m: ParticleProcessMaterial = p.process_material
	m.direction = Vector3.UP
	m.spread = 10.0
	m.initial_velocity_min = 0.8
	m.initial_velocity_max = 1.6
	m.gravity = Vector3(0.3, 0.4, 0.1)
	node.add_child(p)
	p.position = at

## Lasting smoke: "damaged" thin and grey, "fire" flames, "wreck" a dark column.
func smoke_on(tank: Node3D, kind: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for old: Node in _on_tank.get(tank, []):
		if is_instance_valid(old):
			old.queue_free()
	var made: Array[Node] = []
	var p: GPUParticles3D
	if kind == "damaged":
		p = _particles(24, 3.0, false, 0.4, 3.5, [Color(0.5, 0.5, 0.5, 0), Color(0.45, 0.45, 0.45, 0.4), Color(0.6, 0.6, 0.6, 0)])
	else:
		p = _particles(60, 7.0, false, 0.8, 5.0, [Color(0.05, 0.05, 0.05, 0), Color(0.07, 0.065, 0.06, 0.8), Color(0.3, 0.3, 0.3, 0)])
	made.append(p)
	if kind == "fire" or kind == "wreck" and tank.damage.burning:
		var f: GPUParticles3D = _particles(36, 0.8, false, 0.55, 0.5, [Color(1, 0.8, 0.4, 0), Color(1, 0.55, 0.15, 0.9), Color(0.6, 0.1, 0.02, 0)], true)
		made.append(f)
	for n: GPUParticles3D in made:
		var m: ParticleProcessMaterial = n.process_material
		m.direction = Vector3.UP
		m.spread = 12.0
		m.initial_velocity_min = 0.8
		m.initial_velocity_max = 1.8
		m.gravity = Vector3(0.35, 0.5, 0.1)
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(0.3, 0.05, 0.5)
		tank.add_child(n)
		n.position = Vector3(0, 1.45, 1.1) # over the engine
	_on_tank[tank] = made
