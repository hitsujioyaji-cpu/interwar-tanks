extends Node3D
## A converted tank on an empty ground, with the full-detail original to compare. FT-17 unless told otherwise.
## Mouse: drag to turn, wheel to zoom. O original, 1/2/3 near/far versions, 0 automatic, N next paint, A/D turret, R/F gun, W/S tracks.
## Command line, after "--": tank <name>, shots = save the comparison pictures, bench = measure 12 tanks.

const VIEW: Dictionary = {"ft17": {"designs": [1, 6, 8, 11]}, "panzer1": {"designs": [0, 1, 4, 9]}} ## paint schemes to photograph
var tank_name: String = "ft17"
const OUT: String = "res://compare/pictures"
var tank: TankVisual
var original: Node3D
var camera: Camera3D
var label: Label
var yaw: float = 2.4
var pitch: float = 0.28
var distance: float = 9.0
var turret_angle: float = 0.0
var gun_angle: float = 0.0
var travel: float = 0.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_stage()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "tank" in args:
		tank_name = args[args.find("tank") + 1]
	tank = TankVisual.new()
	tank.tank_name = tank_name
	add_child(tank)
	if "shots" in args:
		_shots()
	elif "bench" in args:
		_bench()
	else:
		label = Label.new()
		label.position = Vector2(24, 20)
		add_child(label)

func _stage() -> void: # close to the paint shop's "Daylight"
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#7ba0c4")
	sky_mat.sky_horizon_color = Color("#d6dfe4")
	sky_mat.ground_bottom_color = Color("#8b8984")
	sky_mat.ground_horizon_color = Color("#d6dfe4")
	sky_mat.sun_angle_max = 0.0
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ssao_enabled = true
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = Color("#fff1dc")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	sun.look_at_from_position(Vector3(-5, 8, -4), Vector3.ZERO)
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(600, 600)
	var ground_mat: StandardMaterial3D = StandardMaterial3D.new()
	ground_mat.albedo_color = Color("#a9a7a1")
	ground_mat.roughness = 1.0
	plane.material = ground_mat
	ground.mesh = plane
	add_child(ground)
	camera = Camera3D.new()
	camera.fov = 30.0
	camera.near = 0.05
	camera.far = 1000.0
	add_child(camera)

func _load_original() -> bool:
	var file: String = "res://compare/%s_original.glb" % tank_name
	if original == null and ResourceLoader.exists(file):
		original = (load(file) as PackedScene).instantiate()
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = TankPaint.shader(tank_name, true)
		TankPaint.apply(mat, "res://assets/%s/paint" % tank_name, tank.design, tank.info)
		for m: MeshInstance3D in original.find_children("*", "MeshInstance3D", true, false):
			m.material_override = mat
		add_child(original)
		original.visible = false
	return original != null

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw -= event.relative.x * 0.006
		pitch = clampf(pitch + event.relative.y * 0.006, 0.02, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(distance * 0.9, 1.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(distance * 1.1, 400.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_0: tank.forced_version = -1
			KEY_1: tank.forced_version = 0
			KEY_2: tank.forced_version = 1
			KEY_3: tank.forced_version = 2
			KEY_N:
				tank.design = (tank.design + 1) % TankPaint.designs("res://assets/%s/paint" % tank_name).size()
				if original:
					var showing: bool = original.visible
					original.free()
					original = null
					_load_original()
					original.visible = showing
			KEY_O:
				if _load_original():
					original.visible = not original.visible
					tank.visible = not original.visible

func _process(delta: float) -> void:
	if label == null:
		return
	turret_angle += delta * 0.6 * (float(Input.is_key_pressed(KEY_A)) - float(Input.is_key_pressed(KEY_D)))
	gun_angle = clampf(gun_angle + delta * 0.3 * (float(Input.is_key_pressed(KEY_R)) - float(Input.is_key_pressed(KEY_F))), -0.35, 0.5)
	var push: float = float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	if push != 0.0:
		travel += delta * push * 1.5
		tank.set_travel(travel, travel)
	tank.set_aim(turret_angle, gun_angle)
	var target: Vector3 = Vector3(0, 0.9, 0)
	camera.position = target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.look_at(target)
	var design: Dictionary = TankPaint.designs("res://assets/%s/paint" % tank_name)[tank.design]
	label.text = "%s   |   %s   |   version %s   |   %d fps\nO original   0-3 version   N paint   A/D turret   R/F gun   W/S tracks   drag and wheel: camera" % ["ORIGINAL" if original and original.visible else "Game model", design["name"], "auto" if tank.forced_version < 0 else str(tank.forced_version + 1), Engine.get_frames_per_second()]

func _wait(frames: int) -> void:
	for i: int in frames:
		await get_tree().process_frame

func _save(file: String) -> void:
	await _wait(6)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s%s.png" % [OUT, "" if tank_name == "ft17" else tank_name + "_", file])

func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().size = Vector2i(1600, 900)
	var kinds: Array = ["game", "original"] if _load_original() else ["game"]
	await _wait(20)
	var z0: float = float(tank.info["paint_origin_z"])
	for view: String in ["three-quarter", "side", "front", "rear", "turret", "tracks"]:
		var v: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://compare/reference%s/ref_%s.json" % ["" if tank_name == "ft17" else "_" + tank_name, view]))
		camera.position = Vector3(-v["pos"][0], v["pos"][1], -v["pos"][2] - z0)
		camera.look_at(Vector3(-v["target"][0], v["target"][1], -v["target"][2] - z0))
		for which: String in kinds:
			tank.visible = which == "game"
			if original:
				original.visible = which == "original"
			await _save("%s_%s" % [view, which])
	if original:
		original.visible = false
	tank.visible = true
	camera.position = Vector3(-6.6, 2.7, -8.2)
	camera.look_at(Vector3(0, 0.86, 0))
	for i: int in 3:
		tank.forced_version = i
		await _save("version_%d" % (i + 1))
	tank.forced_version = 0
	tank.set_aim(deg_to_rad(50), deg_to_rad(12))
	tank.set_travel(0.6, -0.35)
	await _save("moved")
	if tank_name != "ft17":
		camera.position = tank.turret.global_position + Vector3(-2.2, 0.35, -1.6)
		camera.look_at(tank.turret.global_position + Vector3(0, 0.15, -0.3))
		for up: float in [-12.0, 0.0, 18.0]:
			tank.set_aim(0, deg_to_rad(up))
			await _save("gun_%d" % roundi(up))
		camera.position = Vector3(-6.6, 2.7, -8.2)
		camera.look_at(Vector3(0, 0.86, 0))
	tank.set_aim(0, 0)
	for i: int in VIEW[tank_name]["designs"]:
		tank.design = i
		await _save("design_%02d" % i)
	get_tree().quit()

func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().size = Vector2i(1920, 1080)
	var all: Array[TankVisual] = [tank]
	for i: int in range(1, 12):
		var t: TankVisual = TankVisual.new()
		t.tank_name = tank_name
		t.design = i % 12
		add_child(t)
		all.append(t)
	for i: int in 12:
		all[i].position = Vector3((i % 4) * 5.5 - 8.25, 0, floori(i / 4.0) * 8.0)
	if "marks" in OS.get_cmdline_user_args():
		for t: TankVisual in all:
			for i: int in TankVisual.MARKS:
				var a: float = randf() * TAU
				var out: Vector3 = Vector3(cos(a), 0, sin(a))
				t.add_mark(t.find_child("Hull", true, false), t.position + out * 0.8 + Vector3(0, randf_range(0.5, 1.4), randf_range(-1.5, 1.5)), out, -out, i % 4 as TankVisual.Mark, 0.045)
	camera.fov = 50.0
	for test: Array in [["command view", Vector3(0, 20, -22), -1], ["close, every tank in its near version", Vector3(-6, 4, -11), 0]]:
		for t: TankVisual in all:
			t.forced_version = test[2]
		camera.position = test[1]
		camera.look_at(Vector3(0, 0.5, 6))
		await _wait(120)
		var times: PackedFloat64Array = []
		var travel_now: float = 0.0
		for f: int in 600:
			var start: int = Time.get_ticks_usec()
			travel_now += 0.01
			for t: TankVisual in all:
				t.set_travel(travel_now, travel_now)
			await get_tree().process_frame
			times.append((Time.get_ticks_usec() - start) / 1000.0)
		times.sort()
		var sum: float = 0.0
		for x: float in times:
			sum += x
		print("BENCH %s | %s | average %.0f fps | slowest 1%% %.0f fps | %d draw calls | %d triangles" % [test[0], get_viewport().get_visible_rect().size, 1000.0 * times.size() / sum, 1000.0 / times[int(times.size() * 0.99)], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		await _save("bench_%s" % ("command" if test[2] == -1 else "close"))
	get_tree().quit()
