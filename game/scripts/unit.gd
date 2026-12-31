class_name Unit
extends Node3D
## Anything that takes orders in a battle: a tank with its crew, a squad, a gun. Player and computer give the same orders.

signal news(unit: Unit, text: String, urgent: bool)

var battle: Node ## the Battle
var side: int = 0 ## 0 = you, 1 = the computer
var title: String = ""
var sign_text: String = "" ## on the marker
var soft: bool = false ## men in the open, no armour
var order: String = "hold" ## hold, move, attack
var goal: Vector3
var order_target: Unit
var seen: bool = false ## by the other side
var last_seen_at: Vector3
var last_seen: float = -100.0
var fired_at: float = -100.0 ## battle time of its last shot
var inside: bool = false ## the player sits in it

func out() -> bool: return false ## no longer counts
func eye() -> Vector3: return global_position + Vector3.UP
func look_spots() -> Array[Vector3]: return [eye()] ## what others may see of it
func body() -> Node3D: return self ## what gunners aim at
func speed_now() -> float: return 0.0
func status() -> String: return ""
func strength() -> float: return 1.0
func go(_place: Vector3, _after: bool = false) -> void: pass
func attack(_enemy: Unit) -> void: pass
func hold() -> void: pass
func face(_way: Vector3) -> void: pass
func back_away() -> void: pass

func tell(text: String, urgent: bool = false) -> void:
	if text != "":
		news.emit(self, text, urgent)
