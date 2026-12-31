class_name DriveTests
extends RefCounted
## Measured driving tests. Run without a window: --headless --fixed-fps 60 -- test <name>

const NAMES: PackedStringArray = ["flat", "turn", "slopes", "steps", "trenches", "hold", "orders", "rough", "controls"]
var _s: Node3D

func run(scene: Node3D, which: String) -> void:
	_s = scene
	if which != "controls":
		_s.tank.queue_free() # out of the way of the test tanks
	await _wait(1.0)
	await call("_" + which)
	_s.get_tree().quit()

func _wait(seconds: float) -> void:
	await _s.call("_seconds", seconds)

func _new_tank(at: Vector3, degrees: float = 0.0) -> TankBody:
	at.y += _s.ground.height(at.x, at.z) + 0.05
	var t: TankBody = _s.call("_add_tank", at, degrees)
	await _wait(1.0)
	return t

func _say(ok: bool, text: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", text])

func _flat() -> void:
	var t: TankBody = await _new_tank(Vector3(-45, 0, 4), -90.0)
	_say(absf(t.position.y) < 0.015 and t.global_basis.y.y > 0.9998, "stands level, track %.0f mm above the ground, tilt %.2f degrees" % [t.position.y * 1000.0, rad_to_deg(acos(minf(t.global_basis.y.y, 1.0)))])
	var start: Vector3 = t.position
	t.throttle = 1.0
	var reached: float = -1.0
	for i: int in 600:
		await _s.get_tree().physics_frame
		if reached < 0.0 and t.forward_speed() * 3.6 > 6.5:
			reached = i / 60.0
	var top: float = t.forward_speed() * 3.6
	_say(absf(top - 7.0) < 0.3, "top speed %.2f km/h (source 7), 6.5 km/h after %.1f s" % [top, reached])
	_say(absf(t.position.z - start.z) < 0.3, "drives straight: %.2f m off after %.0f m" % [t.position.z - start.z, t.position.x - start.x])
	_say(absf(t.track_speed[0] * 3.6 - top) < 0.2, "tracks run at ground speed: %.2f km/h" % (t.track_speed[0] * 3.6))
	var at: float = t.position.x
	t.throttle = 0.0
	t.brake = true
	await _wait(3.0)
	_say(t.linear_velocity.length() < 0.01, "stops in %.1f m, then %.3f m/s" % [t.position.x - at, t.linear_velocity.length()])
	t.brake = false
	t.throttle = -1.0
	await _wait(4.0)
	_say(absf(t.forward_speed() * 3.6 + 2.5) < 0.2, "reverse %.2f km/h" % (t.forward_speed() * 3.6))

func _turn() -> void:
	for job: Array in [["left from standstill", 0.0, 1.0], ["right from standstill", 0.0, -1.0], ["hard left while driving", 1.0, 1.0], ["half left while driving", 1.0, 0.5]]:
		var t: TankBody = await _new_tank(Vector3(0, 0, 4))
		t.throttle = job[1]
		t.steer = job[2]
		await _wait(3.0)
		var turned: float = 0.0
		var last: float = t.rotation.y
		var lo: Vector3 = Vector3.ONE * INF
		var hi: Vector3 = -lo
		var out: float = 0.0
		var points: PackedVector3Array = []
		var time: float = 0.0
		while absf(turned) < TAU and time < 60.0:
			await _s.get_tree().physics_frame
			time += 1.0 / 60.0
			turned += wrapf(t.rotation.y - last, -PI, PI)
			last = t.rotation.y
			lo = lo.min(t.position)
			hi = hi.max(t.position)
			points.append(t.global_transform * Vector3(0, 0.9, 3.1))
			points.append(t.global_transform * Vector3(0.87, 0.6, -1.83))
			points.append(t.global_transform * Vector3(-0.87, 0.6, -1.83))
		var mid: Vector3 = (lo + hi) * 0.5
		for p: Vector3 in points:
			out = maxf(out, Vector2(p.x - mid.x, p.z - mid.z).length())
		var good: bool = signf(turned) == signf(job[2]) and absf(turned) >= TAU
		if job[1] == 0.0:
			good = good and absf(out * 2.0 - 6.1) < 0.7
		_say(good, "%s: full circle in %.0f s, circle of the middle %.1f m, whole tank with tail %.1f m (source 6.1 smallest), tracks %.1f | %.1f km/h" % [job[0], time, (hi.x - lo.x + hi.z - lo.z) * 0.5, out * 2.0, t.track_speed[0] * 3.6, t.track_speed[1] * 3.6])
		t.queue_free()
		await _wait(0.1)

func _course(x: float, end_z: float, limit: float) -> Dictionary: # drive north until past end_z
	var t: TankBody = await _new_tank(Vector3(x, 0, -10))
	t.throttle = 1.0
	var time: float = 0.0
	var steep: float = 0.0
	var slow: float = INF
	while time < limit and t.position.z > end_z and t.global_basis.y.y > 0.2:
		await _s.get_tree().physics_frame
		time += 1.0 / 60.0
		steep = maxf(steep, rad_to_deg(asin(clampf(-t.global_basis.z.y, -1.0, 1.0))))
		if time > 3.0:
			slow = minf(slow, t.forward_speed() * 3.6)
	return {"tank": t, "through": t.position.z <= end_z, "time": time, "steep": steep, "slow": slow, "drift": absf(t.position.x - x)}

func _slopes() -> void:
	for x: int in TestGround.SLOPES:
		var deg: float = TestGround.SLOPES[x]
		var r: Dictionary = await _course(x, TestGround.START_Z - _s.ground.slope_at(x, 3.0) - 3.0, 45.0)
		var should: bool = deg <= 35.0 # source: 70%, which is 35 degrees
		_say(r["through"] == should, "%.0f degrees: %s in %.0f s, slowest %.1f km/h, nose up to %.0f degrees, drift %.2f m" % [deg, "climbed" if r["through"] else "not climbed", r["time"], r["slow"], r["steep"], r["drift"]])
		r["tank"].queue_free()
		await _wait(0.1)

func _steps() -> void:
	for x: int in TestGround.STEPS:
		var r: Dictionary = await _course(x, TestGround.START_Z - 5.0, 30.0)
		if OS.get_cmdline_user_args().has("trace") and not r["through"]:
			var t: TankBody = r["tank"]
			var p: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(t.get_rid())
			print("stuck z ", t.position.snappedf(0.01), " nose ", snappedf(rad_to_deg(asin(-t.global_basis.z.y)), 1), " load ", t.load_n, " belt ", t.track_speed)
			for c: int in p.get_contact_count():
				print("   part ", p.get_contact_local_shape(c), " at ", (t.global_transform.affine_inverse() * p.get_contact_local_position(c)).snappedf(0.01), " facing ", p.get_contact_local_normal(c).snappedf(0.01), " kN ", snappedf(p.get_contact_impulse(c).length() * 0.06, 0.1))
		_say(r["through"], "step %.1f m (source 0.91 at most): %s in %.0f s, nose up to %.0f degrees" % [TestGround.STEPS[x], "climbed" if r["through"] else "not climbed", r["time"], r["steep"]])
		r["tank"].queue_free()
		await _wait(0.1)

func _trenches() -> void:
	for x: int in TestGround.TRENCHES:
		var gap: float = TestGround.TRENCHES[x]
		var r: Dictionary = await _course(x, TestGround.START_Z - 11.0 - gap - 4.0, 40.0)
		_say(r["through"] == (gap < 2.2), "trench %.1f m (source 2.1 at most): %s, slowest %.1f km/h" % [gap, "crossed" if r["through"] else "not crossed", r["slow"]])
		r["tank"].queue_free()
		await _wait(0.1)

func _hold() -> void:
	for x: int in [-33, -26]:
		var t: TankBody = _s.call("_add_tank", Vector3(x, 2.05, TestGround.START_Z - _s.ground.slope_at(x, 2.0)), 0.0)
		t.rotation_degrees.x = TestGround.SLOPES[x]
		await _wait(2.0)
		var at: Vector3 = t.position
		await _wait(10.0)
		_say(t.position.distance_to(at) < 0.02, "parked on %.0f degrees: moved %.0f mm in 10 s" % [TestGround.SLOPES[x], t.position.distance_to(at) * 1000.0])
		t.queue_free()
		await _wait(0.1)
	var u: TankBody = _s.call("_add_tank", Vector3(-33, 2.05, TestGround.START_Z - _s.ground.slope_at(-33, 2.0)), 0.0) # across the slope
	u.basis = Basis(Vector3.RIGHT, deg_to_rad(30.0)) * Basis(Vector3.UP, deg_to_rad(90.0))
	await _wait(2.0)
	var from: Vector3 = u.position
	await _wait(10.0)
	_say(u.position.distance_to(from) < 0.02, "parked across 30 degrees: moved %.0f mm in 10 s" % (u.position.distance_to(from) * 1000.0))

func _orders() -> void:
	for job: Array in [["straight on", Vector3(0, 0, 4), Vector3(0, 0, -8)], ["behind it", Vector3(0, 0, -6), Vector3(3, 0, 10)], ["4 m straight back", Vector3(0, 0, 0), Vector3(0, 0, 4)], ["round the walls", Vector3(43, 0, -10), Vector3(43, 0, -30)], ["over the 20 degree ramp", Vector3(-40, 0, -10), Vector3(-40, 0, -24)], ["into the hills", Vector3(0, 0, 8), Vector3(12, 0, 50)], ["inside a wall", Vector3(43, 0, -10), Vector3(43, 0, -18.2)]]:
		var t: TankBody = await _new_tank(job[1])
		var d: TankDriver = t.get_node("Driver")
		var got: Array = [""]
		d.finished.connect(func(r: String) -> void: got[0] = r)
		d.go_to(job[2])
		var long: float = 0.0
		for i: int in range(1, d.path.size()):
			long += d.path[i].distance_to(d.path[i - 1])
		var time: float = 0.0
		while got[0] == "" and time < 120.0:
			await _s.get_tree().physics_frame
			time += 1.0 / 60.0
		await _wait(1.0)
		var off: float = Vector2(t.position.x - job[2].x, t.position.z - job[2].z).length()
		var good: bool = got[0] == ("as near as possible" if job[0] == "inside a wall" else "arrived")
		_say(good and (off < 1.5 or job[0] == "inside a wall"), "%s: %s after %.0f s, path %.0f m, %.1f m from the point" % [job[0], got[0] if got[0] != "" else "no result", time, long, off])
		t.queue_free()
		await _wait(0.1)

func _rough() -> void:
	var t: TankBody = await _new_tank(Vector3(-20, 0.5, 40), -90.0)
	await _wait(1.0)
	t.throttle = 1.0
	var worst: float = 1.0
	var kick: float = 0.0
	var slow: float = INF
	var last: Vector3 = t.linear_velocity
	var where: Vector3 = Vector3.ZERO
	for i: int in 2400:
		t.steer = 0.4 * sin(i / 150.0)
		await _s.get_tree().physics_frame
		worst = minf(worst, t.global_basis.y.y)
		if i % 150 == 0 and OS.get_cmdline_user_args().has("trace"):
			print(i, " ", t.position.snappedf(0.1), " lean ", snappedf(rad_to_deg(acos(t.global_basis.y.y)), 1), " ground ", snappedf(rad_to_deg(atan(Vector2(_s.ground.height(t.position.x + 1, t.position.z) - _s.ground.height(t.position.x - 1, t.position.z), _s.ground.height(t.position.x, t.position.z + 1) - _s.ground.height(t.position.x, t.position.z - 1)).length() / 2)), 1), " kmh ", snappedf(t.forward_speed() * 3.6, 0.1), " under ", snappedf(t.position.y - _s.ground.height(t.position.x, t.position.z), 0.01))
		if i > 120:
			slow = minf(slow, t.forward_speed() * 3.6)
			if i % 6 == 0 and (t.linear_velocity - last).length() * 10.0 > kick: # over 0.1 s
				kick = (t.linear_velocity - last).length() * 10.0
				where = t.position
		if i % 6 == 0:
			last = t.linear_velocity
	_say(worst > 0.77 and slow > 0.0 and kick < 9.8, "40 s over the hills: steepest lean %.0f degrees, slowest %.1f km/h, hardest jolt %.1f m/s2 at %s" % [rad_to_deg(acos(worst)), slow, kick, where.snappedf(0.1)])

func _key(code: Key, down: bool, shift: bool = false) -> void:
	var e: InputEventKey = InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	e.shift_pressed = shift
	Input.parse_input_event(e)

func _click(at: Vector3, shift: bool) -> void:
	for down: bool in [true, false]:
		var e: InputEventMouseButton = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_RIGHT
		e.pressed = down
		e.shift_pressed = shift
		e.position = _s.camera.unproject_position(at)
		e.global_position = e.position
		Input.parse_input_event(e)
	await _wait(0.1)

func _controls() -> void: # the real keys and mouse, sent as input events
	var t: TankBody = _s.tank
	var d: TankDriver = _s.driver
	_key(KEY_W, true)
	await _wait(3.0)
	_say(t.forward_speed() > 1.8, "W: %.1f km/h" % (t.forward_speed() * 3.6))
	_key(KEY_W, false)
	await _wait(2.5)
	_say(absf(t.forward_speed()) < 0.02, "released: %.2f km/h" % (t.forward_speed() * 3.6))
	_key(KEY_S, true)
	await _wait(3.0)
	_say(t.forward_speed() < -0.6, "S: %.1f km/h" % (t.forward_speed() * 3.6))
	_key(KEY_S, false)
	for job: Array in [[KEY_A, 1.0, "A turns left"], [KEY_D, -1.0, "D turns right"]]:
		await _wait(1.0)
		var from: float = t.rotation.y
		_key(job[0], true)
		await _wait(3.0)
		_key(job[0], false)
		_say(wrapf(t.rotation.y - from, -PI, PI) * job[1] > 0.5, "%s: %.0f degrees in 3 s" % [job[2], rad_to_deg(wrapf(t.rotation.y - from, -PI, PI))])
	_key(KEY_C, true)
	_key(KEY_C, false)
	await _wait(0.5)
	await _click(Vector3(5, 0, 5), false)
	await _click(Vector3(-5, 0, 7), true)
	_say(d.orders.size() == 2 and d.orders[0].distance_to(Vector3(5, 0, 5)) < 0.3, "right click, then Shift and right click: orders %s" % [d.orders])
	var time: float = 0.0
	while not d.orders.is_empty() and time < 60.0:
		await _wait(0.5)
		time += 0.5
	_say(Vector2(t.position.x + 5, t.position.z - 7).length() < 1.5, "both orders driven in %.0f s, ends at %s" % [time, t.position.snappedf(0.1)])
	await _click(Vector3(0, 0, -6), false)
	await _wait(1.0)
	_key(KEY_W, true)
	await _wait(0.2)
	_key(KEY_W, false)
	_say(d.orders.is_empty(), "taking the controls cancels the order")
	_key(KEY_BACKSPACE, true)
	_key(KEY_BACKSPACE, false)
	await _wait(1.0)
	_say(t.position.length() < 0.1, "Backspace: back at the start")
	t.position = Vector3(60, 0.05, 0)
	t.rotation.y = -PI / 2
	_key(KEY_W, true)
	await _wait(6.0)
	_key(KEY_W, false)
	_say(t.position.x < 64.0 and t.position.y > -0.5, "stops at the edge of the map: %s" % t.position.snappedf(0.1))
