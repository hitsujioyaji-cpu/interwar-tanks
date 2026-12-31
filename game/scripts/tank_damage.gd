class_name TankDamage
extends Node
## Armour and what is behind it. A shell is followed through the real surface of the model, then through crew, engine, fuel and ammunition.

signal report(text: String)
signal lost(reason: String)

const TRACK: int = -1
const GUN_ZONE: int = 6
const ARMOURED: Array[int] = [0, 1] ## hull and turret; everything else is loose gear in front of the armour

const BAIL_OUT: float = 0.35 ## chance that the crew gives the tank up, for every hole after the first (estimate)
var holes: int = 0
var knocked_out: bool = false
var burning: bool = false
var exploded: bool = false
var driver_ok: bool = true
var gunner_ok: bool = true
var engine_hits: int = 0
var random: RandomNumberGenerator = RandomNumberGenerator.new()
var _tank: TankBody
var _burn: float = 0.0
var _parts: Array[Dictionary] = [] # {node, tri, zones}
static var _surfaces: Dictionary = {} # shared by all tanks of one kind

func _ready() -> void:
	_tank = get_parent()
	for part: String in ["Hull", "Turret", "Gun"]:
		var node: Node3D = _tank.visual.find_child(part, true, false)
		var key: String = _tank.tank_name + part
		if not _surfaces.has(key):
			var mesh: Mesh = (_tank.visual.find_child(part + "_LOD1", true, false) as MeshInstance3D).mesh
			var arrays: Array = mesh.surface_get_arrays(0)
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			var zones: PackedInt32Array = []
			for f: int in range(0, index.size(), 3):
				zones.append(roundi(uv[index[f]].x * 16.0 - 0.5))
			_surfaces[key] = {"tri": mesh.generate_triangle_mesh(), "zones": zones}
		_parts.append({"name": part, "node": node, "tri": _surfaces[key]["tri"], "zones": _surfaces[key]["zones"]})

## Metres from `from` to the first touch of this tank on the way to `to`, or INF.
func first_contact(from: Vector3, to: Vector3) -> float:
	var middle: Vector3 = _tank.global_transform * Vector3(0, 0.9, 0.5)
	if Geometry3D.get_closest_point_to_segment(middle, from, to).distance_to(middle) > 3.6:
		return INF
	var hit: Dictionary = _first(from, to, [])
	return hit["far"] if hit else INF

func _first(from: Vector3, to: Vector3, skip_tracks: Array) -> Dictionary:
	var best: Dictionary = {}
	for p: Dictionary in _parts:
		var place: Transform3D = (p["node"] as Node3D).global_transform
		var back: Transform3D = place.affine_inverse()
		var hit: Dictionary = (p["tri"] as TriangleMesh).intersect_segment(back * from, back * to)
		if hit:
			var at: Vector3 = place * (hit["position"] as Vector3)
			var far: float = from.distance_to(at)
			if best.is_empty() or far < float(best["far"]):
				var n: Vector3 = place.basis * (hit["normal"] as Vector3)
				if n.dot(to - from) > 0.0:
					n = -n
				best = {"far": far, "at": at, "normal": n.normalized(), "zone": p["zones"][hit["face_index"]], "part": p["name"], "node": p["node"]}
	for side: int in 2:
		if not _tank.track_ok[side] or side in skip_tracks:
			continue
		var t: float = _touch_track(side, from, to)
		if t < (float(best["far"]) if best else INF):
			best = {"far": t, "at": from + (to - from).normalized() * t, "normal": (from - to).normalized(), "zone": TRACK, "part": "Track", "side": side, "node": null}
	return best

## The belt itself: the line through the link pins, as wide as the links and 6 cm thick.
func _touch_track(side: int, from: Vector3, to: Vector3) -> float:
	var back: Transform3D = _tank.global_transform.affine_inverse()
	var a: Vector3 = back * from
	var b: Vector3 = back * to
	var info: Dictionary = _tank.visual.info["track"]
	var x: float = float(info["x"]) * (-1.0 if side == 0 else 1.0)
	var pins: Array = info["pins"]["L" if side == 0 else "R"]
	var half: float = float(info.get("width", 0.34)) * 0.5
	var long: float = a.distance_to(b)
	var lo: float = 0.0
	var hi: float = 1.0
	if absf(b.x - a.x) > 0.0001:
		var t1: float = (x - half - a.x) / (b.x - a.x)
		var t2: float = (x + half - a.x) / (b.x - a.x)
		lo = maxf(lo, minf(t1, t2))
		hi = minf(hi, maxf(t1, t2))
	elif absf(a.x - x) > half:
		return INF
	var t: float = lo
	while t <= hi:
		var p: Vector3 = a.lerp(b, t)
		if absf(p.z) < 2.6 and p.y < 1.4 and p.y > -0.1:
			var q: Vector2 = Vector2(p.y, p.z)
			for i: int in pins.size():
				var c: Vector2 = Vector2(pins[i - 1][0], pins[i - 1][1])
				var d: Vector2 = Vector2(pins[i][0], pins[i][1])
				if Geometry2D.get_closest_point_to_segment(q, c, d).distance_to(q) < 0.06:
					return t * long
			t += 0.03 / long
		else:
			t += 0.1 / long
	return INF

## Follows a shell into the tank. Gives back {at, normal, bounced, through, text, parts}.
func strike(from: Vector3, way: Vector3, speed: float, gun: GunSpecs, explosive: bool = false) -> Dictionary:
	var pierce: float = gun.pierce(speed) * random.randf_range(0.94, 1.06) * (0.2 if explosive else 1.0)
	var out: Dictionary = {"at": from, "normal": -way, "bounced": false, "through": false, "text": "", "parts": []}
	var words: PackedStringArray = []
	var skip: Array = []
	var pos: Vector3 = from
	var first: bool = true
	var effects: Effects = _effects()
	for step: int in 10:
		var hit: Dictionary = _first(pos, pos + way * 12.0, skip)
		if hit.is_empty():
			break
		if first:
			out["at"] = hit["at"]
			out["normal"] = hit["normal"]
			first = false
		var zone: int = hit["zone"]
		if zone == TRACK:
			skip.append(hit["side"])
			pierce -= 8.0
			if gun.automatic:
				words.append("bullets on the track")
			elif random.randf() < 0.6:
				_break_track(hit["side"])
				words.append("%s track broken" % ["left", "right"][hit["side"]])
				out["parts"].append("track")
			else:
				words.append("track hit, holds")
			if effects:
				effects.sparks(hit["at"], hit["normal"])
		elif zone == GUN_ZONE and not gun.automatic:
			_tank.weapon.gun_ok = false
			_leave_mark(hit, way, gun, TankVisual.Mark.DENT, explosive)
			words.append("gun wrecked")
			out["parts"].append("gun")
			pierce = 0.0
		elif not zone in ARMOURED:
			pierce -= 5.0
			_leave_mark(hit, way, gun, TankVisual.Mark.BULLET if gun.automatic and pierce <= 0.0 else TankVisual.Mark.HOLE, explosive)
			if step == 0:
				words.append("through the running gear")
		else:
			var plate: Array = _plate(hit)
			var angle: float = (-way).angle_to(hit["normal"])
			var needs: float = float(plate[1]) / pow(maxf(cos(angle), 0.05), 1.15) # matches the listed values at 30 degrees
			words.append("%s, %d mm at %d°" % [plate[0], plate[1], roundi(rad_to_deg(angle))])
			out["through"] = pierce >= needs and angle < deg_to_rad(75.0)
			_leave_mark(hit, way, gun, TankVisual.Mark.HOLE if out["through"] else TankVisual.Mark.BULLET if gun.automatic else TankVisual.Mark.GOUGE if angle > deg_to_rad(40.0) else TankVisual.Mark.DENT, explosive)
			if effects:
				effects.sparks(hit["at"], hit["normal"])
			if out["through"]:
				words.append("goes through")
				_inside(hit["at"], way, words, out["parts"])
			else:
				out["bounced"] = angle > deg_to_rad(40.0)
				out["at"] = hit["at"]
				out["normal"] = hit["normal"]
				words.append("bounces off" if out["bounced"] else "stopped")
				if hit["part"] == "Turret" and not gun.automatic and _tank.weapon.turret_ok and (hit["at"] as Vector3).y - (hit["node"] as Node3D).global_position.y < 0.08 and random.randf() < 0.4:
					_tank.weapon.turret_ok = false
					words.append("turret jammed")
					out["parts"].append("turret")
			break
		if pierce <= 0.0:
			words.append("stopped")
			break
		pos = (hit["at"] as Vector3) + way * 0.03
	out["text"] = ", ".join(words)
	if out["through"] and not knocked_out:
		holes += 1
		if _tank.side >= 0 and holes > 1 and random.randf() < BAIL_OUT: # in a battle a crew does not wait for the tenth hit
			_knock_out("the crew bails out")
	if not gun.automatic or out["through"]:
		report.emit(out["text"])
	return out

## What this hit looks like from now on. An explosive shell scorches; only one that breaks in leaves a hole as well.
func _leave_mark(hit: Dictionary, way: Vector3, gun: GunSpecs, kind: TankVisual.Mark, explosive: bool) -> void:
	var size: float = gun.calibre_mm * 0.001
	if explosive:
		_tank.visual.add_mark(hit["node"], hit["at"], hit["normal"], way, TankVisual.Mark.SCORCH, size)
		if kind != TankVisual.Mark.HOLE:
			return
	_tank.visual.add_mark(hit["node"], hit["at"], hit["normal"], way, kind, size)

## Grenades or petrol from close by.
func close_attack() -> void:
	var words: PackedStringArray = ["infantry attack"]
	var luck: float = random.randf()
	if luck < 0.5:
		var side: int = random.randi() % 2
		if track_left(side):
			_break_track(side)
			words.append("%s track broken" % ["left", "right"][side])
	elif luck < 0.8:
		_wound("engine", words)
	else:
		_fire(words)
	report.emit(", ".join(words))

func track_left(side: int) -> bool:
	return _tank.track_ok[side]

## The river got into the engine.
func drown() -> void:
	if _tank.can_drive:
		_tank.can_drive = false
		_tank.power_left = 0.0
		engine_hits = 2
		report.emit("stuck in the river, engine flooded")

func _plate(hit: Dictionary) -> Array: # [name, mm]
	var s: TankSpecs = _tank.specs
	var n: Vector3 = (hit["node"] as Node3D).global_basis.inverse() * (hit["normal"] as Vector3)
	var where: String = "turret" if int(hit["zone"]) == 1 else "hull"
	if where == "hull" and n.y > 0.7 and n.z < -0.25: # the sloping front plates
		return ["hull front slope", s.armour_front]
	if n.y > 0.7:
		return [where + " roof", s.armour_roof]
	if n.y < -0.7:
		return [where + " floor", s.armour_floor]
	var face: String = "side" if absf(n.x) > absf(n.z) else "front" if n.z < 0.0 else "rear"
	return ["%s %s" % [where, face], s.armour_turret if where == "turret" else s.armour_front if face == "front" else s.armour_side if face == "side" else s.armour_rear]

## What the shell meets behind the armour, in order. Splinters may reach things a little beside its path.
func _inside(at: Vector3, way: Vector3, words: PackedStringArray, parts: Array) -> void:
	var start: Vector3 = at + way * 0.05
	var end: Vector3 = at + way * 2.5
	var wall: Dictionary = _first(start, end, [0, 1])
	if wall and int(wall["zone"]) in ARMOURED:
		end = wall["at"]
	var back: Transform3D = _tank.global_transform.affine_inverse()
	var a: Vector3 = back * start
	var b: Vector3 = back * end
	var met: Array[Dictionary] = []
	for c: Dictionary in _tank.specs.inside:
		var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(a, b, c["from"], c["to"])
		var gap: float = near[0].distance_to(near[1]) - float(c["radius"])
		if gap < 0.12:
			met.append({"what": c["what"], "far": a.distance_to(near[0]), "chance": 0.9 if gap < 0.0 else 0.35})
	met.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["far"] < q["far"])
	var count: int = 0
	for m: Dictionary in met:
		if count < 2 and random.randf() < float(m["chance"]):
			count += 1
			parts.append(m["what"])
			_wound(m["what"], words)
	if count == 0:
		words.append("hits nothing important")

func _wound(what: String, words: PackedStringArray) -> void:
	match what:
		"driver":
			words.append("driver hit")
			driver_ok = false
			_tank.can_drive = false
		"gunner":
			words.append("gunner hit")
			gunner_ok = false
			_tank.weapon.manned = false
		"engine":
			engine_hits += 1
			words.append("engine damaged" if engine_hits == 1 else "engine dead")
			_tank.power_left = 0.5 if engine_hits == 1 else 0.0
			if engine_hits > 1:
				_tank.can_drive = false
			_smoke("damaged")
			if random.randf() < 0.25:
				_fire(words)
		"gearbox":
			words.append("gearbox wrecked")
			_tank.can_drive = false
		"fuel":
			words.append("fuel tank hit")
			if random.randf() < 0.6:
				_fire(words)
		"ammunition":
			if random.randf() < 0.35:
				words.append("ammunition explodes")
				var effects: Effects = _effects()
				if effects and not knocked_out:
					effects.blast(_tank.global_transform * Vector3(0, 1.2, 0))
				exploded = true
				_knock_out("ammunition exploded")
			else:
				words.append("ammunition hit, does not go off")
	if not driver_ok and not gunner_ok:
		_knock_out("crew lost")

func _fire(words: PackedStringArray) -> void:
	if burning or knocked_out:
		return
	burning = true
	words.append("fire")
	_burn = 10.0
	_smoke("fire")

func _physics_process(delta: float) -> void:
	if burning or exploded: # the paint blackens, and a tank that burns out ends up bare and rusty
		var most: float = 1.0 if knocked_out else 0.45
		if _tank.visual.burnt < most:
			_tank.visual.burnt = minf(_tank.visual.burnt + delta * (0.25 if exploded else 0.06), most)
	if burning and not knocked_out:
		_burn -= delta
		if _burn <= 0.0:
			_knock_out("burnt out")

func _break_track(side: int) -> void:
	_tank.track_ok[side] = false
	_tank.visual.throw_track(side, _tank)

func _knock_out(reason: String) -> void:
	if knocked_out:
		return
	knocked_out = true
	_tank.can_drive = false
	_tank.weapon.manned = false
	_tank.driver.stop()
	_tank.gunner.cease()
	_smoke("wreck")
	lost.emit(reason)
	report.emit("KNOCKED OUT: " + reason)

func _effects() -> Effects:
	var shells: Shells = get_tree().get_first_node_in_group("shells")
	return shells.effects if shells else null

func _smoke(kind: String) -> void:
	var effects: Effects = _effects()
	if effects:
		effects.smoke_on(_tank, kind)

## In words, for the player's own tank.
func condition() -> String:
	if knocked_out:
		return "knocked out"
	var bad: PackedStringArray = []
	if burning: bad.append("on fire")
	if not driver_ok: bad.append("driver hit")
	if not gunner_ok: bad.append("gunner hit")
	if engine_hits == 1: bad.append("engine damaged")
	if engine_hits > 1: bad.append("engine dead")
	if not _tank.can_drive and driver_ok and engine_hits < 2: bad.append("gearbox wrecked")
	for i: int in 2:
		if not _tank.track_ok[i]: bad.append("%s track broken" % ["left", "right"][i])
	if not _tank.weapon.turret_ok: bad.append("turret jammed")
	if not _tank.weapon.gun_ok: bad.append("gun wrecked")
	return ", ".join(bad) if bad else "in order"
