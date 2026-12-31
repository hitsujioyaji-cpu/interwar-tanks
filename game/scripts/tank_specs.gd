class_name TankSpecs
extends Resource
## Every tuning value of one tank. Say in `sources` where a number comes from and which ones are estimates.

@export var title: String = ""
@export var mass_kg: float = 6500.0
@export var centre_of_mass: Vector3 = Vector3(0.0, 0.75, 0.1) ## game space: -z is forward, origin on the ground
@export var body_size: Vector3 = Vector3(1.5, 1.6, 4.0) ## a box of this size gives the resistance to turning over
@export_group("Engine")
@export var engine_kw: float = 29.0
@export var efficiency: float = 0.6 ## share of the engine's power that reaches the tracks
@export var max_pull_kn: float = 45.0 ## both tracks together, in the lowest gear
@export var max_speed_kmh: float = 7.0
@export var reverse_speed_kmh: float = 2.5
@export_group("Steering")
@export var turn_speed_kmh: float = 2.0 ## speed of the outer track when turning from standstill
@export var can_counter_rotate: bool = false ## true = one track can run backwards while the other runs forwards
@export_group("Ground")
@export var grip: float = 0.85 ## friction of the tracks on firm soil
@export var edge_grip: float = 1.3 ## the same on a sharp edge, where the ridges of the links hook on
@export var hull_drag: float = 0.3 ## friction where the hull or tail scrapes the ground
@export var rolling_resistance: float = 0.06
@export var spring_travel: float = 0.03 ## how far the suspension is pressed in at rest, metres
@export var tail_from_z: float = 100.0 ## parts of the hull behind this are a separate tail
@export_group("Gun")
@export var gun: GunSpecs
@export var rounds: int = 0
@export var mg: GunSpecs ## machine gun beside the main gun, if any
@export var mg_rounds: int = 0
@export var turret_speed: float = 20.0 ## degrees a second
@export var gun_speed: float = 10.0
@export var gun_lowest: float = -15.0 ## degrees
@export var gun_highest: float = 35.0
@export_group("Armour, mm")
@export var armour_front: float = 16.0
@export var armour_side: float = 16.0
@export var armour_rear: float = 16.0
@export var armour_turret: float = 22.0
@export var armour_roof: float = 8.0
@export var armour_floor: float = 6.0
@export var inside: Array[Dictionary] = [] ## {what, from, to, radius}: rounded bars in game space
@export_multiline var sources: String = ""
