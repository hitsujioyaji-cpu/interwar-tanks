class_name Computer
extends Node
## The enemy commander. First it defends. Once, when the ridge is in danger, it counterattacks with all its tanks.
## It knows only what its own units have seen, and gives the same orders as you.

const WAIT_PLACES: Array[Vector3] = [Vector3(-22, 0, -186), Vector3(4, 0, -192), Vector3(30, 0, -186)]
const GIVE_UP: float = 150.0 ## seconds after which a counterattack is over

var battle: Battle
var plan: String = "defend" ## defend, counterattack, last stand
var countered: bool = false ## the counterattack has come and gone
var _in: float = 2.0
var _since: float = 0.0

func _tanks() -> Array[TankUnit]:
	var list: Array[TankUnit] = []
	for u: Unit in battle.units:
		if u.side == 1 and u is TankUnit and (u as TankUnit).can_fight() and (u as TankUnit).tank.can_drive:
			list.append(u)
	return list

func _physics_process(delta: float) -> void:
	_in -= delta
	if _in > 0.0:
		return
	_in = 1.5
	var tanks: Array[TankUnit] = _tanks()
	match plan:
		"defend":
			if _ridge_in_danger():
				plan = "counterattack"
				_since = battle.time
		"counterattack":
			_attack(tanks)
			if tanks.is_empty() or battle.time - _since > GIVE_UP:
				countered = true
				plan = "last stand"
				for i: int in tanks.size():
					tanks[i].go(battle.ground.on_ground(WAIT_PLACES[i % 3]))

func _ridge_in_danger() -> bool:
	var close: int = 0
	for u: Unit in battle.units:
		if u.side == 0 and u.seen and not u.out() and u.global_position.distance_to(BattleGround.RIDGE) < 95.0:
			close += 1
	return close >= 1

## Tanks go for infantry they know about, since their machine guns do nothing to tanks. Otherwise for the ridge.
func _attack(tanks: Array[TankUnit]) -> void:
	for i: int in tanks.size():
		var t: TankUnit = tanks[i]
		var prey: Unit = null
		var least: float = 260.0
		for u: Unit in battle.units:
			if u.side == 0 and u.seen and u.soft and not u.out():
				var far: float = t.global_position.distance_to(u.global_position)
				if far < least:
					least = far
					prey = u
		if prey:
			if t.order_target != prey:
				t.attack(prey)
		elif t.order != "move":
			var place: Vector3 = BattleGround.RIDGE + Vector3((i - 1) * 16.0, 0, 6.0)
			if t.global_position.distance_to(place) > 14.0:
				t.go(battle.ground.on_ground(place))
