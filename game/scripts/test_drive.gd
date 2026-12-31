extends Node3D
## Step 2 test scene: drive the FT-17 by hand, or right-click the ground to send it there.
## Command line, after "--": test <name> = one measured driving test, shots = pictures, bench = 12 driving tanks.

const OUT: String = "res://compare/pictures"
const HELP: String = "W S drive    A D steer    Space brake    right click: go there (Shift: afterwards)    X cancel\nQ E turret    R F gun    drag, wheel: camera    C from above    N paint    Backspace: back to the start"
var ground: TestGround
var tank: TankBody
var driver: TankDriver
var camera: Camera3D
var label: Label
var line: MeshInstance3D
var yaw: float = 0.6
var pitch: float = 0.35
var distance: float = 11.0
var above: bool = false
var by_hand: bool = false
var _tests: DriveTests ## kept here, or it would be freed while it waits

func _ready() -> void:
	ground = TestGround.new()
	add_child(ground)
	_light()
	camera = Camera3D.new()
	camera.fov = 45.0
	camera.near = 0.05
	camera.far = 600.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	line = MeshInstance3D.new()
	line.mesh = ImmediateMesh.new()
	var line_mat: StandardMaterial3D = StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.albedo_color = Color("#ffd35a")
	line.material_override = line_mat
	add_child(line)
	tank = _add_tank(Vector3(0, 0.05, 0))
	driver = tank.get_node("Driver")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not ("shots" in args or "bench" in args or ("test" in args and not "controls" in args)):
		_make_label()
	if "test" in args:
		_tests = DriveTests.new()
		print("ready after %.1f s" % (Time.get_ticks_msec() / 1000.0))
		_tests.run(self, args[args.find("test") + 1])
	elif "shots" in args:
		_shots()
	elif "bench" in args:
		_bench()

func _make_label() -> void:
	label = Label.new()
	label.position = Vector2(24, 20)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	add_child(label)

func _add_tank(at: Vector3, degrees: float = 0.0, design: int = 0) -> TankBody:
	var t: TankBody = TankBody.new()
	t.design = design
	t.position = at
	t.rotation_degrees.y = degrees
	add_child(t)
	return t

func _light() -> void:
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#6f97bf")
	sky_mat.sky_horizon_color = Color("#d6dfe4")
	sky_mat.ground_horizon_color = Color("#cfcdbf")
	sky_mat.ground_bottom_color = Color("#8b8984")
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = Color("#fff1dc")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	sun.look_at_from_position(Vector3(5, 7, 4), Vector3.ZERO)

func _unhandled_input(event: InputEvent) -> void:
	if label == null:
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw -= event.relative.x * 0.006
		pitch = clampf(pitch + event.relative.y * 0.006, 0.02, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(distance * 0.9, 3.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(distance * 1.1, 90.0)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			var from: Vector3 = camera.project_ray_origin(event.position)
			var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(event.position) * 500.0)
			ray.exclude = [tank.get_rid()]
			var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
			if hit:
				driver.go_to(hit["position"], event.shift_pressed)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C:
				above = not above
				pitch = 1.1 if above else 0.35
				distance = 32.0 if above else 11.0
			KEY_N: tank.visual.design = (tank.visual.design + 1) % TankPaint.designs("res://assets/ft17/paint").size()
			KEY_X: driver.stop()
			KEY_BACKSPACE:
				driver.stop()
				tank.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0))
				tank.linear_velocity = Vector3.ZERO
				tank.angular_velocity = Vector3.ZERO
				tank.reset_physics_interpolation()

func _held(key: Key) -> float:
	return float(Input.is_key_pressed(key))

func _physics_process(_delta: float) -> void:
	if label == null:
		return
	var drive: float = _held(KEY_W) - _held(KEY_S)
	var turn: float = _held(KEY_A) - _held(KEY_D)
	var hold: bool = Input.is_key_pressed(KEY_SPACE)
	if drive != 0.0 or turn != 0.0 or hold:
		driver.stop()
		by_hand = true
	if by_hand:
		tank.throttle = drive
		tank.steer = turn
		tank.brake = hold
		by_hand = drive != 0.0 or turn != 0.0 or hold
	if _held(KEY_Q) + _held(KEY_E) + _held(KEY_R) + _held(KEY_F) > 0.0:
		tank.weapon.turn = _held(KEY_Q) - _held(KEY_E)
		tank.weapon.lift = _held(KEY_R) - _held(KEY_F)

func _process(_delta: float) -> void:
	if label == null:
		return
	_follow(tank)
	_draw_path()
	var nose: float = rad_to_deg(asin(clampf(-tank.global_basis.z.y, -1.0, 1.0)))
	label.text = "%.1f km/h    tracks %.1f | %.1f km/h    nose %+.0f°    %s    %d fps\n%s" % [tank.forward_speed() * 3.6, tank.track_speed[0] * 3.6, tank.track_speed[1] * 3.6, nose, driver.state + (" (%d more)" % (driver.orders.size() - 1) if driver.orders.size() > 1 else ""), Engine.get_frames_per_second(), HELP]

func _follow(t: TankBody) -> void:
	var target: Vector3 = t.get_global_transform_interpolated().origin + Vector3(0, 0.9, 0)
	var at: Vector3 = target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	at.y = maxf(at.y, ground.height(at.x, at.z) + 0.3)
	camera.position = at
	camera.look_at(target)

func _draw_path() -> void:
	var m: ImmediateMesh = line.mesh
	m.clear_surfaces()
	if driver.path.size() < 2:
		return
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(1, driver.path.size()):
		var a: Vector3 = driver.path[i - 1] + Vector3.UP * 0.15
		var b: Vector3 = driver.path[i] + Vector3.UP * 0.15
		_strip(m, a, b)
	var end: Vector3 = driver.path[-1] + Vector3.UP * 0.15
	for i: int in 24:
		_strip(m, end + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0) * 0.9, end + Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 24.0) * 0.9)
	m.surface_end()

func _strip(m: ImmediateMesh, a: Vector3, b: Vector3) -> void:
	var w: Vector3 = (b - a).cross(Vector3.UP).normalized() * 0.05
	for p: Vector3 in [a - w, b - w, b + w, a - w, b + w, a + w, a - w, b + w, b - w, a - w, a + w, b + w]:
		m.surface_add_vertex(p)

func _seconds(s: float) -> void:
	for i: int in int(s * Engine.physics_ticks_per_second):
		await get_tree().physics_frame

func _save(file: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, file])

func _shots() -> void:
	get_window().size = Vector2i(1600, 900)
	var jobs: Array = [] # name, tank position, seconds, throttle, steer, camera yaw, pitch, distance
	jobs.append(["drive_flat", Vector3(0, 0.05, 6), 3.0, 1.0, 0.0, 2.4, 0.2, 8.0])
	jobs.append(["drive_turn", Vector3(0, 0.05, 6), 4.0, 1.0, 0.6, 2.4, 0.5, 9.0])
	jobs.append(["drive_slope", Vector3(-26, 0.05, -11), 11.0, 1.0, 0.0, 1.5, 0.15, 11.0])
	jobs.append(["drive_step", Vector3(-6, 0.05, -11), 5.0, 1.0, 0.0, 1.9, 0.12, 8.0])
	jobs.append(["drive_trench", Vector3(20, 0.05, -11), 9.5, 1.0, 0.0, 1.9, 0.15, 10.0])
	jobs.append(["drive_rough", Vector3(10, 4.0, 38), 6.0, 1.0, 0.0, 2.2, 0.15, 8.0])
	for j: Array in jobs:
		tank.queue_free()
		var at: Vector3 = j[1]
		at.y = ground.height(at.x, at.z) + 0.1
		tank = _add_tank(at)
		tank.throttle = j[3]
		tank.steer = j[4]
		yaw = j[5]
		pitch = j[6]
		distance = j[7]
		await _seconds(j[2])
		_follow(tank)
		await _save(j[0])
	for near: Array in [["drive_contact_flat", Vector3(-20, 0, -8)], ["drive_contact_rough", Vector3(4, 0, 40)]]: # do the tracks touch the ground?
		tank.queue_free()
		tank = _add_tank(near[1] + Vector3.UP * (ground.height(near[1].x, near[1].z) + 0.3))
		await _seconds(2.0)
		tank.throttle = 1.0
		await _seconds(2.0)
		var side: Vector3 = tank.get_global_transform_interpolated().origin + Vector3(0, 0.5, 0)
		camera.position = side + Vector3(5.2, 0.15, 0)
		camera.position.y = maxf(camera.position.y, ground.height(camera.position.x, camera.position.z) + 0.15)
		camera.look_at(side)
		await _save(near[0])
	tank.queue_free()
	tank = _add_tank(Vector3(43, 0.05, -10))
	driver = tank.get_node("Driver")
	await _seconds(0.5)
	driver.go_to(Vector3(43, 0, -30))
	await _seconds(8.0)
	yaw = 0.3
	pitch = 0.9
	distance = 34.0
	_follow(tank)
	_draw_path()
	await _save("drive_go_there")
	get_tree().quit()

func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var all: Array[TankBody] = [tank]
	for i: int in range(1, 12):
		all.append(_add_tank(Vector3((i % 4) * 5.5 - 8.25, 0.05, floori(i / 4.0) * 7.0 - 6.0), 180.0, i))
	tank.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-8.25, 0.05, -6))
	await _seconds(1.0)
	for i: int in 12:
		(all[i].get_node("Driver") as TankDriver).go_to(all[i].position + Vector3(0, 0, 45))
	for view: Array in [["command view", Vector3(0, 20, -20), -1], ["close, every tank in its near version", Vector3(-7, 4, -13), 0]]:
		for t: TankBody in all:
			t.visual.forced_version = view[2]
		camera.position = view[1]
		camera.look_at(Vector3(0, 0.5, 8))
		await _seconds(1.0)
		var times: PackedFloat64Array = []
		var physics: float = 0.0
		var worst: float = 0.0
		while times.size() < 1500:
			var start: int = Time.get_ticks_usec()
			await get_tree().process_frame
			times.append((Time.get_ticks_usec() - start) / 1000.0)
			var p: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			physics += p
			worst = maxf(worst, p)
		times.sort()
		var sum: float = 0.0
		for x: float in times:
			sum += x
		print("BENCH %s | %s | average %.0f fps | slowest 1%% %.0f fps | driving %.1f ms per step, worst %.1f" % [view[0], get_viewport().get_visible_rect().size, 1000.0 * times.size() / sum, 1000.0 / times[int(times.size() * 0.99)], physics / times.size(), worst])
		await _save("bench_drive_%s" % ("command" if view[2] == -1 else "close"))
	get_tree().quit()
