class_name GunSpecs
extends Resource
## One gun and its armour-piercing shell. Say in `sources` where numbers come from.

@export var title: String = ""
@export var calibre_mm: float = 37.0
@export var shell_kg: float = 0.56
@export var velocity: float = 388.0 ## m/s at the muzzle
@export var drag: float = 0.00067 ## share of its speed the shell loses per metre
@export var pierce_100m: float = 20.0 ## mm of upright armour at 100 m
@export var reload_s: float = 6.0
@export var spread_mrad: float = 1.0 ## scatter of the gun itself: 1 = 10 cm at 100 m
@export var he_radius: float = 0.0 ## metres in which its explosive shell is dangerous to men; 0 = it has none
@export var automatic: bool = false ## machine gun: each shell stands for a few bullets
@export_multiline var sources: String = ""

## mm of upright armour the shell goes through at this speed
func pierce(speed: float) -> float:
	return pierce_100m * pow(speed / (velocity * exp(-drag * 100.0)), 1.43)

func flight_time(metres: float) -> float:
	return (exp(drag * metres) - 1.0) / (drag * velocity)

## How far the shell falls below a straight line over this distance.
func drop(metres: float) -> float:
	var t: float = flight_time(metres)
	return 4.905 * t * t * (1.0 - drag * metres / 3.0)
