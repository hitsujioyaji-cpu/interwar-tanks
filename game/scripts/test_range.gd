extends "res://scripts/test_drive.gd"
## Step 3 test scene: a firing range. Drive as before, right-click an enemy to have your gunner attack it, or aim yourself through the sight.
## Command line, after "--": test <name>, shots.

const RANGE_HELP: String = "W S A D drive    right click: go there, or attack that tank    V gun sight    T enemies fire back: %s\nQ E R F turret and gun    drag, wheel, C camera    X cancel    Backspace: set up again"
const PAD_HELP: String = "left stick drive    right stick look, the turret follows    RT fire    LT gun sight    B brake    A attack that tank, or go there    X cancel\nY from above    pad up, down: zoom    pad left, right: paint    View: enemies fire back: %s    Menu: set up again"
const LOOK_SPEED: float = 1.7 ## radians a second at full stick
const SIGHT_SPEED: float = 0.3
const SETUP: Array = [ # place, facing, what it does
	[Vector3(-14, 0, 15), 90.0, "side on, 80 m"], [Vector3(6, 0, -5), 180.0, "front on, 100 m"], [Vector3(26, 0, 15), 0.0, "from behind, 80 m"],
	[Vector3(-30, 0, -45), 90.0, "driving to and fro, 140 m"], [Vector3(15, 0, -95), 60.0, "far, 190 m"]]
var shells: Shells
var enemies: Array[TankBody] = []
var fire_back: bool = false
var sight: GunSight
var news: PackedStringArray = []
var _aim_yaw: float = 0.0
var _aim_pitch: float = 0.0
var _legs: Dictionary = {}
var pad_on: bool = false ## the controller was used last
var marks: AimMarks
var _pad_drives: bool = false
var _pad_sight: bool = false
var _shots_felt: int = 0

func _ready() -> void:
	ground = TestGround.new()
	ground.course = false
	ground.STEP = 1.0
	add_child(ground)
	_light()
	shells = Shells.new()
	add_child(shells)
	camera = Camera3D.new()
	camera.near = 0.03
	camera.far = 600.0
	camera.fov = 45.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	line = MeshInstance3D.new()
	line.mesh = ImmediateMesh.new()
	var line_mat: StandardMaterial3D = StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.albedo_color = Color("#ffd35a")
	line.material_override = line_mat
	add_child(line)
	sight = GunSight.new()
	sight.camera = camera
	sight.visible = false
	add_child(sight)
	marks = AimMarks.new()
	marks.camera = camera
	marks.visible = false
	add_child(marks)
	pitch = 0.3
	yaw = 0.35
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "test" in args:
		var which: String = args[args.find("test") + 1]
		if which in ["keys", "pad"]:
			_set_up()
			_make_label()
		_gun_tests = GunTests.new()
		_gun_tests.run(self, which)
	elif "marks" in args:
		_marks_shots()
	elif "shots" in args:
		_range_shots()
	else:
		_set_up()
		_make_label()
var _gun_tests: GunTests

func _put(at: Vector3, degrees: float = 0.0, design: int = 0) -> TankBody:
	at.y = ground.height(at.x, at.z) + 0.15
	var t: TankBody = _add_tank(at, degrees, design)
	return t

func _set_up() -> void:
	for t: Node in get_tree().get_nodes_in_group("tanks"):
		t.remove_from_group("tanks")
		t.queue_free()
	for laid: Node in find_children("*", "MultiMeshInstance3D", false, false): # thrown tracks
		laid.queue_free()
	enemies.clear()
	_legs.clear()
	news.clear()
	tank = _put(Vector3(0, 0, 95))
	driver = tank.driver
	_shots_felt = 0
	_pad_drives = false
	tank.damage.report.connect(func(text: String) -> void:
		_tell("YOU: " + text)
		if pad_on:
			Pad.shake(0.8, 1.0, 0.45))
	for i: int in SETUP.size():
		var e: TankBody = _put(SETUP[i][0], SETUP[i][1], [3, 5, 7, 9, 2][i])
		e.damage.report.connect(func(text: String) -> void: _tell("%s: %s" % [SETUP[i][2], text]))
		enemies.append(e)
	_legs[enemies[3]] = 1.0

func _tell(text: String) -> void:
	news.append(text)
	if news.size() > 7:
		news.remove_at(0)

func _tank_under(at: Vector2) -> TankBody:
	var from: Vector3 = camera.project_ray_origin(at)
	var way: Vector3 = camera.project_ray_normal(at)
	for e: TankBody in enemies: # generous: anywhere near it counts
		var mid: Vector3 = e.global_position + Vector3.UP
		if Geometry3D.get_closest_point_to_segment(mid, from, from + way * 500.0).distance_to(mid) < 2.0:
			return e
	return null

func _look_through(on: bool) -> void:
	sight.visible = on
	sight.weapon = tank.weapon
	camera.fov = 14.0 if on else 45.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if on:
		tank.gunner.cease()
		var d: Vector3 = tank.weapon.direction()
		_aim_yaw = atan2(-d.x, -d.z)
		_aim_pitch = asin(d.y)

func _use_pad(on: bool) -> void:
	if on == pad_on:
		return
	pad_on = on
	if on:
		if not sight.visible:
			_aim_yaw = yaw
			_aim_pitch = 0.0
	else:
		yaw = _aim_yaw
		_pad_drives = false

## The enemy nearest to the middle of the view, if there is one within a few degrees.
func _tank_ahead() -> TankBody:
	var best: TankBody = null
	var least: float = deg_to_rad(12.0 if above else 5.0)
	var way: Vector3 = _aim_way()
	for e: TankBody in enemies:
		var to: Vector3 = e.global_position + Vector3.UP - camera.global_position
		if above: # from above only the direction over the ground counts
			to = e.global_position - tank.global_position
			to.y = 0.0
			way = Vector3(way.x, 0.0, way.z)
		var off: float = way.angle_to(to)
		if off < least and not e.damage.knocked_out:
			least = off
			best = e
	return best

func _aim_way() -> Vector3:
	return Vector3(-sin(_aim_yaw) * cos(_aim_pitch), sin(_aim_pitch), -cos(_aim_yaw) * cos(_aim_pitch))

func _ray(from: Vector3, way: Vector3, far: float) -> Dictionary:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + way * far)
	ray.exclude = [tank.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(ray)

func _pad_button(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_A:
			var enemy: TankBody = _tank_ahead()
			if enemy:
				tank.gunner.attack(enemy)
			elif not above and not sight.visible:
				var hit: Dictionary = _ray(camera.global_position, _aim_way(), 300.0)
				if hit:
					driver.go_to(hit["position"], false)
		JOY_BUTTON_X:
			driver.stop()
			tank.gunner.cease()
		JOY_BUTTON_Y:
			above = not above
			pitch = 1.1 if above else 0.35
			distance = 32.0 if above else 11.0
		JOY_BUTTON_BACK:
			fire_back = not fire_back
		JOY_BUTTON_START:
			if sight.visible:
				_look_through(false)
			_set_up()
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			var count: int = TankPaint.designs("res://assets/ft17/paint").size()
			tank.visual.design = posmod(tank.visual.design + (1 if button == JOY_BUTTON_DPAD_RIGHT else -1), count)

func _pad_steps(delta: float) -> void:
	# driving
	var drive: float = -Pad.stick(JOY_AXIS_LEFT_Y, 1.3)
	var turn: float = -Pad.stick(JOY_AXIS_LEFT_X, 1.3)
	var hold: bool = Pad.held(JOY_BUTTON_B)
	var busy: bool = drive != 0.0 or turn != 0.0 or hold
	if busy:
		driver.stop()
	if busy or _pad_drives:
		tank.throttle = drive
		tank.steer = turn
		tank.brake = hold
	_pad_drives = busy
	if Pad.held(JOY_BUTTON_DPAD_UP) or Pad.held(JOY_BUTTON_DPAD_DOWN):
		distance = clampf(distance * (1.0 + delta * (1.2 if Pad.held(JOY_BUTTON_DPAD_DOWN) else -1.2)), 5.0, 90.0)
	# sight, as long as the left trigger is held
	var wants_sight: bool = Pad.pulled(JOY_AXIS_TRIGGER_LEFT)
	if wants_sight != _pad_sight:
		_pad_sight = wants_sight
		_look_through(wants_sight)
	# looking and aiming
	var w: TankWeapon = tank.weapon
	var speed: float = SIGHT_SPEED if sight.visible else LOOK_SPEED
	var gentle: float = 2.2 if sight.visible else 1.7
	_aim_yaw = wrapf(_aim_yaw - Pad.stick(JOY_AXIS_RIGHT_X, gentle) * speed * delta, -PI, PI)
	_aim_pitch = clampf(_aim_pitch - Pad.stick(JOY_AXIS_RIGHT_Y, gentle) * speed * 0.6 * delta, -0.4, 0.6)
	if sight.visible: # the aim may not run away from the slow turret
		var gun: Vector3 = w.direction()
		var gun_yaw: float = atan2(-gun.x, -gun.z)
		_aim_yaw = gun_yaw + clampf(wrapf(_aim_yaw - gun_yaw, -PI, PI), -0.06, 0.06)
		_aim_pitch = clampf(_aim_pitch, asin(gun.y) - 0.05, asin(gun.y) + 0.05)
	var fire: bool = Pad.pulled(JOY_AXIS_TRIGGER_RIGHT)
	if fire:
		tank.gunner.cease()
	if not sight.visible and not above and tank.gunner.target == null:
		var seen: Dictionary = _ray(camera.global_position + _aim_way() * distance, _aim_way(), 400.0)
		var spot: Vector3 = seen["position"] if seen else camera.global_position + _aim_way() * 400.0
		w.swing_to(spot - w.muzzle_position())
	w.trigger = w.trigger or fire
	var points: Dictionary = _ray(w.muzzle_position(), w.direction(), 400.0)
	marks.gun_at = points["position"] if points else w.muzzle_position() + w.direction() * 400.0
	marks.ready_to_fire = w.ready_to_fire()

func _unhandled_input(event: InputEvent) -> void:
	if label == null:
		return
	if event is InputEventJoypadButton:
		if event.pressed:
			_use_pad(true)
			_pad_button(event.button_index)
		return
	if event is InputEventJoypadMotion:
		if absf(event.axis_value) > 0.3:
			_use_pad(true)
		return
	if (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		_use_pad(false)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_V:
				_look_through(not sight.visible)
				return
			KEY_T:
				fire_back = not fire_back
				return
			KEY_X:
				tank.gunner.cease()
			KEY_BACKSPACE:
				_look_through(false)
				_set_up()
				return
	if sight.visible:
		if event is InputEventMouseMotion:
			_aim_yaw -= event.relative.x * 0.0004
			_aim_pitch = clampf(_aim_pitch - event.relative.y * 0.0004, -0.5, 0.7)
		return # firing is read in _physics_process, so that holding the button works
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var enemy: TankBody = _tank_under(event.position)
		if enemy:
			tank.gunner.attack(enemy)
			return
	super(event)

func _physics_process(delta: float) -> void:
	if label == null:
		return
	super(delta)
	if sight.visible:
		tank.weapon.swing_to(Vector3(-sin(_aim_yaw) * cos(_aim_pitch), sin(_aim_pitch), -cos(_aim_yaw) * cos(_aim_pitch)))
		tank.weapon.trigger = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if pad_on:
		_pad_steps(delta)
		if tank.weapon.shots > _shots_felt:
			Pad.shake(0.3, 0.9, 0.22)
	_shots_felt = tank.weapon.shots
	for e: TankBody in enemies:
		if fire_back and not tank.damage.knocked_out:
			e.gunner.attack(tank)
		elif e.gunner.target:
			e.gunner.cease()
	for e: TankBody in _legs: # the moving target
		if e.driver.path.is_empty() and e.can_drive and e.track_ok[0] and e.track_ok[1]:
			_legs[e] = -float(_legs[e])
			e.driver.go_to(Vector3(-30.0 - 22.0 * float(_legs[e]), 0, -45))

func _process(_delta: float) -> void:
	if label == null:
		return
	_draw_path()
	marks.visible = pad_on and not sight.visible and not above
	if sight.visible:
		var gun_at: Transform3D = tank.visual.gun.get_global_transform_interpolated()
		camera.global_transform = Transform3D(gun_at.basis.orthonormalized(), gun_at * Vector3(-0.06, 0.09, -0.16))
	elif pad_on and not above: # over the tank, looking where you aim
		var way: Vector3 = _aim_way()
		var at: Vector3 = tank.get_global_transform_interpolated().origin + Vector3.UP * (1.9 + distance * 0.09) - way * distance * 0.8
		at.y = maxf(at.y, ground.height(at.x, at.z) + 0.4)
		camera.position = at
		camera.look_at(at + way)
	else:
		if pad_on:
			yaw = _aim_yaw
		_follow(tank)
	var w: TankWeapon = tank.weapon
	var loaded: String = "loaded" if w.reload_left <= 0.0 else "loading %.0f" % ceilf(w.reload_left)
	label.text = "%.1f km/h    %s    gun: %s, %d rounds    gunner: %s    driver: %s    %d fps\n%s\n\n%s" % [tank.forward_speed() * 3.6, tank.damage.condition(), loaded, w.rounds, tank.gunner.state, driver.state, Engine.get_frames_per_second(), (PAD_HELP if pad_on else RANGE_HELP) % ("yes" if fire_back else "no"), "\n".join(news)]

func _look(from: Vector3, at: Vector3, fov: float = 40.0) -> void:
	camera.fov = fov
	from.y = maxf(from.y, ground.height(from.x, from.z) + 0.3)
	camera.position = from
	camera.look_at(at)

func _range_shots() -> void:
	get_window().size = Vector2i(1600, 900)
	var a: TankBody = _put(Vector3(0, 0, 60))
	await _seconds(1.0)
	for job: Array in [["gun_low", -12.0, 0.0], ["gun_level", 0.0, 0.0], ["gun_high", 25.0, 0.0]]:
		for i: int in 240:
			a.weapon.swing_to(a.global_basis * Vector3(0, sin(deg_to_rad(job[1])), -cos(deg_to_rad(job[1]))))
			await get_tree().physics_frame
		var g: Vector3 = a.visual.gun.global_position
		_look(g + Vector3(1.0, 0.25, -1.0), g, 35.0)
		await _save(job[0])
	a.weapon.random.seed = 1
	for i: int in 120:
		a.weapon.swing_to(a.global_basis * Vector3(0, 0, -1))
		await get_tree().physics_frame
	_look(a.global_position + Vector3(4.5, 1.9, -4.0), a.global_position + Vector3(0, 1.3, -1.5))
	a.weapon.trigger = true
	await _seconds(0.05)
	await _save("fire_flash")
	await _seconds(0.35)
	await _save("fire_smoke")
	# hits, thrown track, fire
	var gun: GunSpecs = a.weapon.gun
	var b: TankBody = _put(Vector3(-20, 0, 40), 90.0, 3)
	await _seconds(1.0)
	var side: Vector3 = b.global_basis * Vector3(0.0, 0.0, 0.0)
	b.damage.random.seed = 3
	for spot: Array in [[Vector3(-0.5, 1.2, 0.1), 380.0], [Vector3(-0.5, 1.3, 0.9), 380.0], [Vector3(-0.45, 1.75, -0.1), 300.0], [Vector3(-0.5, 1.15, 1.4), 200.0]]:
		var p: Vector3 = b.global_transform * (spot[0] as Vector3)
		var way: Vector3 = (b.global_basis * Vector3(1, -0.08, 0.05)).normalized()
		print(b.damage.strike(p - way * 4.0, way, spot[1], gun)["text"])
	_look(b.global_transform * Vector3(-3.4, 1.7, -1.6) + side, b.global_transform * Vector3(-0.4, 1.35, 0.3), 32.0)
	await _seconds(0.03)
	await _save("hit_sparks")
	await _seconds(3.0)
	await _save("hit_marks")
	var c: TankBody = _put(Vector3(-5, 0, 30), 60.0, 5)
	await _seconds(1.0)
	c.throttle = 1.0
	await _seconds(2.5)
	c.damage._break_track(0)
	await _seconds(2.0)
	_look(c.global_transform * Vector3(-5.5, 3.2, 3.5), c.global_transform * Vector3(-0.4, 0.4, 1.0))
	await _save("track_broken")
	var d: TankBody = _put(Vector3(20, 0, 30), 130.0, 7)
	await _seconds(0.5)
	d.damage._fire(PackedStringArray())
	_look(d.global_position + Vector3(-9, 3, 7), d.global_position + Vector3(0, 2.4, 0), 45.0)
	await _seconds(5.0)
	await _save("on_fire")
	shells.effects.blast(d.global_position + Vector3.UP)
	await _seconds(0.2)
	await _save("explosion")
	tank = a
	sight.weapon = a.weapon
	sight.visible = true
	camera.fov = 14.0
	for i: int in 300:
		var spot: Vector3 = c.global_position + Vector3(0, 0.9, 0)
		a.weapon.swing_to(spot + Vector3.UP * gun.drop(30.0) - a.weapon.muzzle_position())
		await get_tree().physics_frame
	var at: Transform3D = a.visual.gun.global_transform
	camera.global_transform = Transform3D(at.basis.orthonormalized(), at * Vector3(-0.06, 0.09, -0.16))
	await _save("sight")
	sight.visible = false
	camera.fov = 45.0
	_set_up()
	_make_label()
	await _seconds(1.5)
	tank.gunner.attack(enemies[0])
	await _seconds(9.0)
	await _save("range")
	_use_pad(true)
	_aim_yaw = -0.05
	_aim_pitch = 0.0
	tank.gunner.cease()
	await _seconds(3.0)
	await _save("range_pad")
	get_tree().quit()

func _marks_shots() -> void: # every kind of lasting mark on every real tank, near and far, and a burnt one
	get_window().size = Vector2i(1600, 900)
	await _seconds(0.5)
	var big: GunSpecs = load("res://assets/guns/k20_45mm.tres")
	var bullets: GunSpecs = load("res://assets/guns/dt_mg.tres")
	var x: float = -12.0
	for kind: String in ["ft17", "panzer1"]:
		var t: TankBody = TankBody.new()
		t.tank_name = kind
		t.design = 9 if kind == "panzer1" else 3
		add_child(t)
		t.global_position = Vector3(x, ground.height(x, 40.0) + 0.15, 40.0)
		x += 24.0
		await _seconds(1.0)
		t.weapon.set_physics_process(false)
		t.visual.set_aim(0.5, 0.1)
		t.damage.random.seed = 5
		t.damage.knocked_out = true # only the marks matter here
		# from where, to where on the tank, speed, gun, explosive
		for l: Array in [[Vector3(-6, 1.6, -0.5), Vector3(0, 1.05, 0.0), 760.0, big, false], [Vector3(-3, 1.9, -6), Vector3(-0.55, 1.15, 0.5), 760.0, big, false], [Vector3(-6, 1.8, 1.0), Vector3(0, 1.75, 0.0), 760.0, big, false],
			[Vector3(-6, 1.5, 2.0), Vector3(0, 1.0, 0.9), 90.0, big, false], [Vector3(-1, 2.4, -6), Vector3(-0.3, 1.2, 0.3), 120.0, big, false], [Vector3(-6, 2.2, -3.0), Vector3(0.0, 1.7, 0.0), 100.0, big, false], [Vector3(-5, 1.2, 1.5), Vector3(0, 1.05, 1.3), 300.0, big, true]]:
			var from: Vector3 = t.global_transform * (l[0] as Vector3)
			var way: Vector3 = (t.global_transform * (l[1] as Vector3) - from).normalized()
			print(kind, " ", t.damage.strike(from, way, l[2], l[3], l[4])["text"])
		for i: int in 12:
			var from: Vector3 = t.global_transform * Vector3(-6, 1.6, -1.5)
			t.damage.strike(from, (t.global_transform * Vector3(0, 1.1 + randf() * 0.7, -0.4 + randf() * 0.9) - from).normalized(), 500.0, bullets)
		print(kind, " marks: ", t.visual.hits.map(func(h: Dictionary) -> String: return "%d on %d" % [h["kind"], h["piece"]]))
		await _seconds(2.5)
		for v: Array in [["near", Vector3(-3.4, 1.9, -2.0), Vector3(-0.3, 1.3, 0.2), 32.0], ["close", Vector3(-1.9, 1.5, -0.7), Vector3(-0.4, 1.2, 0.3), 34.0], ["side", Vector3(-6.0, 1.8, -3.0), Vector3(0, 1.0, 0), 32.0], ["middle", Vector3(-48.0, 6.0, -24.0), Vector3(0, 1.0, 0), 5.0]]:
			_look(t.global_transform * (v[1] as Vector3), t.global_transform * (v[2] as Vector3), v[3])
			await _seconds(0.2)
			await _save("marks_%s_%s" % [kind, v[0]])
		_look(t.global_transform * Vector3(-6.0, 2.4, -4.0), t.global_transform * Vector3(0, 1.0, 0), 34.0)
		for b: float in [0.45, 1.0]:
			t.visual.burnt = b
			await _seconds(0.1)
			await _save("marks_%s_burnt_%d" % [kind, roundi(b * 100)])
	get_tree().quit()
