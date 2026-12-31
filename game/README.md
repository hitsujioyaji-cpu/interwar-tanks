# Interwar Tanks

A strategy game about 1930s armour, made in Godot 4.7.1. The plan is in `DESIGN.md`, the rules for new models in `MODEL_SPEC.md`.

**State:** step 5 of 9, under way: the Panzer I is the real model now; the T-26 and CV-33 wait for their models. A prototype battle can be played: take a ridge with four tanks and two squads against a computer opponent. The map is made up, and there is no sound yet.

## Run it

```
godot --path game
```

The battle opens. Take the ridge beyond the river and hold it for a minute. Expect one counterattack.

From above:

| Xbox controller | Keyboard and mouse | Does |
|---|---|---|
| left stick; right stick | W A S D; Q E, wheel | move the view; turn and zoom |
| A | left click; right click | select what is in the middle; with a unit selected: go there, or attack that enemy |
| RB held and A | Shift and right click | go there afterwards |
| X, RB+X, RB+B | X, G, B | hold, face there, back away |
| Y | Enter | get into the selected tank |
| LB RB | Tab, 1-6 | previous and next unit |
| pad down, left, right | 7 | everybody, tanks, infantry |
| pad up | F | twice as fast |
| View, Menu | Backspace, Space | go to the last alert, pause (orders still work) |

**Quick start:** in the briefing press X (N on the keyboard), or start the game with `-- near`. Your units then begin over the river, about 200 m from the ridge and just out of reach of the anti-tank guns; the enemy squad at the bridge is left out.

Squads are picked by pointing at any man, or with the mouse on their card. They are numbered 5 and 6, because A and B are buttons.

Inside a tank: left stick drives, right stick looks, RT fires, LT gun sight (the gun first swings to what you look at), RB machine gun with tracers (T-26), B brake, pad left/right changes the shell, X the others follow or hold, Y leaves.

Getting in does not end the order given on the map: the driver goes on until you move the left stick. Hold B to stop for a shot, let go and he drives on. A cannon hit also opens a small window on the target, and a shell that finishes a gun or a vehicle brings a slow zoom (any button ends it). View, or V on the keyboard, switches between zoom and window, window only, and off; the choice is kept. After every shot a line says what it did (a miss is measured only from enemies already spotted). Finished enemies stay on the map, grey and crossed out; a wrecked gun smokes.

Checks, with the `_console.exe`: `--headless --fixed-fps 60 res://scenes/battle.tscn -- test <name> seed <n>`. Names: map, stand, drive, weapons (seed 1-7 picks the pair), pad, inside, sight, orders, results, camera, guns, select (every way to pick a unit), infantry (time to clear a trench; add `45` or `37`), breaks (when men run), quick (the quick start; `save` for pictures), battle (a careful commander plays it out), rush (a careless one). Add `trace` to follow a battle. `-- shots` saves pictures, `--resolution 1920x1080 -- bench twelve` measures 12 fighting tanks.

### Firing range

Add `res://scenes/test_range.tscn` to the command above.

| Key | Does |
|---|---|
| W S, A D | drive, steer |
| Space | brake |
| right click | on the ground: go there (with Shift, afterwards). On an enemy: your gunner attacks it |
| V | look through the gun sight; the mouse aims, left button fires |
| T | enemies fire back, or stop |
| X | cancel orders |
| Q E, R F | turret, gun |
| drag, wheel, C | camera; C looks from above |
| N | next paint scheme (12) |
| Backspace | set everything up again |

With an Xbox controller (it takes over when you touch it; any key or mouse button takes over again):

| Control | Does |
|---|---|
| left stick, B | drive and steer, brake |
| right stick | look; the turret follows at its own speed |
| RT, LT | fire, gun sight while held |
| A | gunner attacks the enemy in the middle of the view, or drive to the ground there |
| X | cancel |
| Y | from above and back |
| pad up/down, left/right | zoom, paint scheme |
| View, Menu | enemies fire back, set up again |

The white dot is where you look, the ring where the gun points: green = loaded.

In the sight, the marks 1 2 3 4 6 are hundreds of metres: put the mark for the distance on the target.

Checks, with the `_console.exe`:

- `--headless --fixed-fps 60 res://scenes/test_range.tscn -- test <name>`: gun and damage tests. Names: aim, flight, armour, parts, effects, gunner, duel, keys, pad (simulated controller).
- `res://scenes/test_range.tscn -- shots`: pictures in `compare/pictures`.

### Driving course

Add `res://scenes/test_drive.tscn` to the command above. Same driving keys.

The course has slopes of 20-42 degrees, steps of 0.3-0.9 m, trenches of 1.5-2.8 m, a wall, and hills to the south.

Checks, with the `_console.exe`:

- `--headless --fixed-fps 60 res://scenes/test_drive.tscn -- test <name>`: a measured driving test, a few seconds each. Names: flat, turn, slopes, steps, trenches, hold, orders, rough, controls.
- The same scene with `-- shots`: pictures in `compare/pictures`. With `--resolution 1920x1080 -- bench`: 12 driving tanks.

### Compare with the original

Add `res://scenes/test_model.tscn` to the command above for the FT-17, or `res://scenes/test_model.tscn -- tank panzer1` for the Panzer I.

| Key | Does |
|---|---|
| drag, wheel | turn and zoom the camera |
| O | switch between the game model and the full-detail original |
| 1 2 3, 0 | near, middle and far version; 0 = by distance |
| N | next paint scheme (12) |
| A D, R F, W S | turret, gun, tracks |

Checks: add `shots` (after `--`) to save the comparison pictures in `compare/pictures`, or `--resolution 1920x1080` and `bench` to measure 12 tanks.

## Convert a tank

1. Write `tools/tanks/<name>.json` (copy `ft17.json`). It says which meshes belong to which part, and where the turret and gun turn.
2. `blender -b --factory-startup --python tools/convert_tank.py -- tanks/<name>.json assets/<name>` (1 to 2 minutes). Add `--stop` to see only the triangle counts, before the baking.
3. `python tools/paint_export/export_paint.py <paint shop web folder> <name> <output folder>`, then copy `designs.json`, `drip.png` and `marks_*.png` to `assets/<name>/paint/`, and `noise.f32` to `assets/shared/`.
4. Import once in Godot, run `sh tools/import_settings.sh assets/<name>`, and import again. Without this the wear map is damaged on import.

5. If the paint shop has its own places for signs, tyres and soot: write `shaders/places/<name>.gdshaderinc` from its `materials.js`, and two short shaders like `tank_paint_panzer1.gdshader` and `tank_paint_original_panzer1.gdshader`. Tanks without them use the FT-17's places.
6. Write `assets/<name>/<name>_specs.tres`. From then on the battle uses the model instead of the boxes.
7. Look at all three versions and the gun at both ends of its range: `test_model.tscn -- tank <name> shots`.

Settings in the json beyond the FT-17's: `drop_inner_walls` leaves out the inside of the armour; `own` gives large thin plates such as fenders their own share of triangles; `no_skin` for a turret that is open below; `muzzles` for several barrels.

The source model is only read. `--original` also saves the full-detail model for comparing; move it to `compare/`.

## How driving works

- `scripts/tank_body.gd`: about 50 rays around the two tracks carry the weight and push the tank. Solid shapes just inside them stop it at walls and grip on sharp edges.
- Steering is by clutch and brake, as in the real tank: one track is held back and the other keeps driving. It cannot turn on the spot with the tracks running in opposite directions.
- `scripts/tank_driver.gd`: the computer driver. It sets the same `throttle`, `steer` and `brake` as the player, and finds its way with Godot's navigation mesh.
- `assets/<name>/<name>_specs.tres`: weight, engine, speeds and grip, with sources and a list of estimates.

## How guns and damage work

- `scripts/tank_weapon.gd`: turret and gun with their own speeds, loading and firing. Player and computer gunner set the same controls.
- `scripts/tank_gunner.gd`: the computer gunner. It guesses the distance, waits for a clear shot, and corrects after each round.
- `scripts/shells.gd`: shells fly with gravity and drag, and are tested against the real surface of the tank (the 12,000 triangle version).
- `scripts/tank_damage.gd`: the plate's thickness and the angle decide whether a shell goes through. If it does, it is followed inside to crew, engine, gearbox, fuel and ammunition.
- `assets/guns/<gun>.tres` holds each gun, `<name>_specs.tres` each tank's armour and what is inside, with sources and estimates.
- `scripts/effects.gd`: flash, smoke, fire, dirt and shell marks, all made in code.

## How the battle works

- `scripts/battle.gd`: forces, who sees whom, winning and losing. `battle_ground.gd`: the map. `computer.gd`: the enemy commander, who knows only what his units have seen.
- `scripts/unit.gd` is the base for `tank_unit.gd`, `squad.gd` and `field_gun.gd`. Player and computer give the same orders.
- `scripts/battle_view.gd` and `battle_hud.gd`: camera, buttons, markers.
- `scripts/box_tank.gd`: plain stand-ins for the T-26 and Panzer I. A converted model in `assets/<name>/` replaces them by itself, as it did for the Panzer I.

## How the tank is built

- **Paint** is worked out in `shaders/tank_paint.gdshaderinc`, a port of the FT-17 paint shop's `materials.js`. One tank carries every scheme. If the pattern rules change there, change them here too.
- **Baked maps:** normal, and wear (distance to outward edges, to inward edges, rivets, openness to light).
- **Versions:** about 40,000 triangles, 12,000 from 45 m, 3,000 from 140 m. Tracks are extra: 64 links of 420, or 124 from 45 m.
- **Tracks** are single links placed pin to pin on the outline measured from the model.

## Placeholders and limits

- The FT-17 climbs a 0.6 m step but not 0.8 m; the source says 0.91 m for the US-built version. It gets up, then balances just short of tipping forward. The centre of mass is an estimate.
- No gears, engine sound, dust, track marks or soft ground. The hull does not rock on its springs separately from the tracks.
- The battle: the map is made up, not Morata. The T-26 is a box, the soldiers plain figures, the anti-tank gun a few blocks. No FT-17 is documented at Jarama so far.
- How well men see, shoot, take cover and lose their nerve, how far shells reach, and when a crew gives up are all estimates.
- The enemy commander has one plan: defend, then one counterattack. The anti-tank guns never move.
- Tanks steer round each other only simply. Avoids slopes above 31 degrees.
- Frame rate at 1920x1080 (RTX 5060 Ti, 2026-12-27, Plasticity open in the background): 448 on average in the battle, 339 with 12 tanks fighting (slowest 1%: 131). Physics takes about 7.4 ms of the 16.7 ms a step with 12 (4.9 before the real Panzer I, reason not looked into), so platoons need faster driving code.
- Armour thickness by plate comes from a player's table, and the gun's piercing figures are calculated, not measured. Turret and gun speed, rounds carried, spread, the gunner's errors and everything inside the tank are estimates.
- No splinters from the plate itself.
- The crew are two places inside the hull, not figures. In a battle a crew may bail out after the second hole. Nobody takes over a dead man's job. Nothing can be repaired.
- A broken track is laid out behind the tank in one go; it does not run off the wheels. Shells and tanks pass through it.
- Smoke does not hide a tank from the computer gunner.
- How low the guns go: no manual found. T-26 -7 to +22 degrees (game wikis disagree: -6 to -10), Panzer I -12 to +18 ([one secondary page](https://www.landmarkscout.com/panzerkampfwagen-i-ausf-a-sd-kfz-101)), FT-17 -15 to +35 (range from the US copy, middle estimated).
- Distance in the sight: the commander calls it exactly, which a real one could not. When a known enemy is near the cross, two red points show where to hold; the numbered marks return without one. Shots needed for an anti-tank gun: `-- test guns` with `45` or `37` and `near` or `far`; picture: `res://scenes/battle.tscn -- distance`.
- Infantry: when men in a trench run is an estimate. They vanish after 14 seconds of running, and nobody surrenders yet. Your own squads never run by themselves.
- Hit camera: the crew of a destroyed gun stay at their places in the picture, and the gun does not come apart yet. Pictures and the cost of the window: `res://scenes/battle.tscn -- camera`; check: `-- test camera`.
- Damage marks: drawn by the paint, so dents do not change the outline, wheels and tracks carry none, and a mark sits on the plate only (no hole to look through). The box T-26 has simple stuck-on marks and does not blacken. Pictures: `res://scenes/test_range.tscn -- marks`; check: `-- test marks`; worst-case frame rate: `res://scenes/test_model.tscn -- tank ft17 bench marks`.
- The sight is a plain cross, not the real one. It opens wide and narrows, which real sights of the time did not. There is no tank interior.
- The gun's pivot is an estimate (the middle of the gun shield). It tilts from -12 to +25 degrees without visibly cutting into the turret; the ends of its range (-15 and +35) were not looked at.
- Paint schemes are French, museum and made-up ones. None is for Spain yet.
- `convert_tank.py` was tried on the FT-17 and the Panzer I. It handles one turret and one gun mount; a tank without a turret (CV-33) and the Type 89 will need additions.
- Panzer I: how far the guns tilt (-12 to +18 degrees), turret speed and gun pivot are estimates. The two guns fire in turn. Its Spanish scheme rests partly on one forum post: the flags and the cross on the roof are unproven. Hatches do not open. Its interior exists in the source model but is not in the game yet.
- Worn paint on edges and rivets comes from the `_WEAR` data that the paint shop's `build_glb.py` adds to a model. A tank without it still converts, but its edges look unworn.
- Versions switch by distance only, without allowing for a zoomed gunsight.
