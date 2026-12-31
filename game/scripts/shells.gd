class_name Shells
extends Node3D
## Every shell in the air. Shells fly with gravity and drag, and are checked against the ground and the real outer surface of every tank.

const TRAIL_S: float = 0.22 ## how long the trail of a tracer stays

signal result(shot: Dictionary) ## what a shell did in the end: {from, start, way, at, gun, he, tank, text, out, wrecked, lost}; lost: Squad -> men
signal landed(where: Vector3, what: String) ## what: "ground", "tank" or "gone"

var effects: Effects
var _air: Array[Dictionary] = [] # {pos, vel, gun, from, age, spent, show}
var _streak: CapsuleMesh
var _ribbons: MeshInstance3D ## all machine gun tracers
var _glow: StandardMaterial3D
var _trails: Array[Dictionary] = [] # of bullets that have landed: {start, at, age}

func _ready() -> void:
	add_to_group("shells")
	effects = Effects.new()
	add_child(effects)
	_streak = CapsuleMesh.new()
	_streak.radius = 0.025
	_streak.height = 1.2
	_streak.radial_segments = 6
	_streak.rings = 1
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#ffd9a0")
	_streak.material = m
	_ribbons = MeshInstance3D.new()
	_ribbons.mesh = ImmediateMesh.new()
	_ribbons.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ribbons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ribbons.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.vertex_color_use_as_albedo = true
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glow.disable_fog = true
	add_child(_ribbons)

## Machine gun tracers: a bright head and a trail that stays a moment, because the bullet itself is there in a tenth of a second.
## Never thinner than the eye can follow, at any distance.
func _process(delta: float) -> void:
	var c: Camera3D = get_viewport().get_camera_3d()
	var mesh: ImmediateMesh = _ribbons.mesh
	mesh.clear_surfaces()
	if c == null or DisplayServer.get_name() == "headless":
		_trails.clear()
		return
	var back: float = (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
	var all: Array[Array] = [] # start, head, strength
	for s: Dictionary in _air:
		if (s["gun"] as GunSpecs).automatic and not s["spent"]:
			all.append([s["start"], (s["pos"] as Vector3) - (s["vel"] as Vector3) * back, 1.0])
			if (s["start"] as Vector3).distance_to(all[-1][1]) < 5.0: # still at the muzzle
				all.pop_back()
	for i: int in range(_trails.size() - 1, -1, -1):
		var t: Dictionary = _trails[i]
		t["age"] += delta
		if float(t["age"]) > TRAIL_S or (t["start"] as Vector3).distance_to(t["at"]) < 5.0:
			_trails.remove_at(i)
		else:
			all.append([t["start"], t["at"], 1.0 - float(t["age"]) / TRAIL_S])
	if all.is_empty():
		return
	var eye: Vector3 = c.global_position
	var fine: float = tan(deg_to_rad(c.fov * 0.5)) * 0.006
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _glow)
	for l: Array in all:
		var head: Vector3 = l[1]
		var way: Vector3 = head - (l[0] as Vector3)
		var flown: float = way.length()
		way /= flown
		_ribbon(mesh, head - way * minf(flown - 4.0, 70.0), head, eye, fine, Color(1.0, 0.16, 0.04, 0.0), Color(1.0, 0.16, 0.04, 0.95 * float(l[2])))
		_ribbon(mesh, head - way * minf(flown - 4.0, 5.0), head, eye, fine * 2.0, Color(1.0, 0.5, 0.2, 0.3 * float(l[2])), Color(1.0, 0.85, 0.5, float(l[2])))
	mesh.surface_end()

func _ribbon(mesh: ImmediateMesh, a: Vector3, b: Vector3, eye: Vector3, fine: float, at_a: Color, at_b: Color) -> void:
	var side: Vector3 = (b - a).cross(eye - b).normalized()
	var wa: Vector3 = side * maxf(0.012, a.distance_to(eye) * fine)
	var wb: Vector3 = side * maxf(0.012, b.distance_to(eye) * fine)
	for v: Array in [[a - wa, at_a], [a + wa, at_a], [b + wb, at_b], [a - wa, at_a], [b + wb, at_b], [b - wb, at_b]]:
		mesh.surface_set_color(v[1])
		mesh.surface_add_vertex(v[0])

func fire(shooter: Node3D, at: Vector3, velocity: Vector3, gun: GunSpecs, explosive: bool = false) -> void:
	var show: MeshInstance3D = MeshInstance3D.new()
	if not gun.automatic:
		show.mesh = _streak
	show.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	show.visible = false # not in the first instant, inside the muzzle flash
	add_child(show)
	_air.append({"pos": at, "vel": velocity, "gun": gun, "from": shooter, "age": 0.0, "spent": false, "show": show, "he": explosive, "side": shooter.side, "start": at, "way": velocity.normalized(), "at": at, "tank": null, "text": "", "out": false, "wrecked": null, "lost": {}})
	effects.muzzle(at, velocity.normalized(), gun.automatic)

func _physics_process(delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var tanks: Array[Node] = get_tree().get_nodes_in_group("tanks")
	var squads: Array[Node] = get_tree().get_nodes_in_group("squads")
	var solid: Array[RID] = []
	for t: TankBody in tanks:
		solid.append(t.get_rid())
	for i: int in range(_air.size() - 1, -1, -1):
		var s: Dictionary = _air[i]
		var owner_unit: TankUnit = (s["from"] as Node).get_parent() as TankUnit if is_instance_valid(s["from"]) else null
		effects.player_shot = owner_unit != null and owner_unit.inside
		var gun: GunSpecs = s["gun"]
		var from: Vector3 = s["pos"]
		var vel: Vector3 = s["vel"]
		vel += (Vector3.DOWN * 9.81 - vel * vel.length() * gun.drag) * delta
		var to: Vector3 = from + ((s["vel"] as Vector3) + vel) * 0.5 * delta
		s["age"] += delta
		var nearest: float = INF
		var victim: TankBody = null
		for t: TankBody in tanks:
			if t == s["from"] and float(s["age"]) < 0.2:
				continue
			var d: float = t.damage.first_contact(from, to)
			if d < nearest:
				nearest = d
				victim = t
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
		ray.exclude = solid
		var hit: Dictionary = space.intersect_ray(ray)
		var done: bool = false
		if not s["spent"]: # men in the way
			var wall: float = minf(nearest, from.distance_to(hit["position"]) if hit else INF)
			var struck: Dictionary = {}
			var who: Squad = null
			for q: Squad in squads:
				if q.side == int(s["side"]):
					continue
				var c: Dictionary = q.crossed_by(from, to, 0.035 if gun.automatic else 0.12)
				if c and float(c["far"]) < wall and (struck.is_empty() or float(c["far"]) < float(struck["far"])):
					struck = c
					who = q
			if who:
				if not gun.automatic and struck["man"] == null:
					(who as FieldGun).wreck()
					s["wrecked"] = who
					effects.sparks(struck["at"], (from - to).normalized())
					effects.finished(struck["at"])
					effects.dirt(struck["at"], Vector3.UP)
				if s["he"]:
					_blast(struck["at"], gun, s)
				elif struck["man"]:
					who.hit(struck["man"])
					s["lost"][who] = int(s["lost"].get(who, 0)) + 1
				if s["he"] or gun.automatic or struck["man"] == null:
					landed.emit(struck["at"], "men")
					s["at"] = struck["at"]
					result.emit(s)
					_leave_trail(s, struck["at"])
					(s["show"] as Node).queue_free()
					_air.remove_at(i)
					continue
		if hit and from.distance_to(hit["position"]) < nearest:
			if s["he"]:
				_blast(hit["position"], gun, s)
			else:
				effects.dirt(hit["position"], hit["normal"], 0.35 if gun.automatic else 1.0)
			landed.emit(hit["position"], "ground")
			if s["tank"] == null:
				s["at"] = hit["position"]
			done = true
		elif victim != null:
			if s["spent"]:
				done = true
			else:
				var was_out: bool = victim.damage.knocked_out
				var out: Dictionary = victim.damage.strike(from, (to - from).normalized(), vel.length(), gun, s["he"])
				s["tank"] = victim
				s["text"] = out["text"]
				s["out"] = victim.damage.knocked_out and not was_out
				if s["out"]:
					effects.finished(victim.visual.turret.global_position + Vector3.UP * 0.35)
				s["at"] = out["at"]
				if s["he"]:
					_blast(out["at"], gun, s)
					out["bounced"] = false
				victim.apply_impulse(vel * gun.shell_kg, out["at"] - victim.global_position)
				landed.emit(out["at"], "tank")
				if out["bounced"]:
					to = out["at"] + (out["normal"] as Vector3) * 0.05
					vel = vel.bounce(out["normal"]) * 0.45
					s["spent"] = true
				else:
					done = true
		if done or float(s["age"]) > 8.0:
			if not done:
				landed.emit(to, "gone")
				if s["tank"] == null:
					s["at"] = to
			result.emit(s)
			_leave_trail(s, to if s["at"] == s["start"] else s["at"])
			(s["show"] as Node).queue_free()
			_air.remove_at(i)
			continue
		s["pos"] = to
		s["vel"] = vel
		var show: MeshInstance3D = s["show"]
		if gun.automatic:
			continue
		show.visible = float(s["age"]) > 0.03
		var along: Vector3 = vel.normalized()
		show.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, along)), to)
	effects.player_shot = false

func _leave_trail(s: Dictionary, at: Vector3) -> void:
	if (s["gun"] as GunSpecs).automatic and not s["spent"]:
		_trails.append({"start": s["start"], "at": at, "age": 0.0})

## An explosive shell goes off: splinters are dangerous to men on both sides.
func _blast(at: Vector3, gun: GunSpecs, s: Dictionary) -> void:
	var lost: Dictionary = s["lost"]
	effects.burst_shell(at, gun.he_radius / 4.0)
	for q: Squad in get_tree().get_nodes_in_group("squads"):
		var before: int = q.alive()
		var whole: bool = q is FieldGun and (q as FieldGun).gun_ok
		q.blast(at, gun.he_radius)
		if whole and not (q as FieldGun).gun_ok:
			effects.finished(q.global_position + Vector3.UP * 0.5)
			if s["wrecked"] == null or q.side != int(s["side"]):
				s["wrecked"] = q
		if q.alive() < before:
			lost[q] = int(lost.get(q, 0)) + before - q.alive()
