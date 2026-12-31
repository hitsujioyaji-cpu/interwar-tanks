# Tank model specification

For the chat that models the tanks. Version 3, 2026-12-27: the Panzer I A has gone all the way into the game. **Its paint shop's `tank.glb` worked as it was**, with a few settings on the game's side, so that form is accepted: `web/tank.glb` with the zone and group names, the `_WEAR` data and the inner walls marked 0.5.

The game converts every model with one script, so each tank must arrive in the same form. You deliver the full-detail model and one data file. **You do not need to** reduce triangles, make UVs, bake textures or add materials. Do include the `_WEAR` data that the paint shop's `build_glb.py` adds: without it, edges look unworn.

## Deliver

In the models folder, for each new tank:

```
<tank>_model/game/tank.glb     full detail, exterior and any finished interior
<tank>_model/game/tank.json    the data file described below
```

Short lower-case names: `panzer1a`, `t26`, `cv33`, `bt5`.

## Position and scale

The same as the two existing `tank.glb` files:

- Metres, real size, Y up.
- Lowest point of the tracks at y = 0, within 10 mm. Middle of the hull at x = 0. The turret may sit to one side: give its real pivot.
- Front of the tank faces **+Z**, nose near z = 0. The tank's own **left side is +X**.
- No rotation or scale left on the objects.

Do not turn the tank for Godot. The game script does that.

## Mesh names: `zone__group`

**Zone** says what the part is, for the paint. Use only these:

| Where | Zones |
|---|---|
| Outside | `hull` `turret` `running` `wheels` `tracks` `tail` `gun` `silencer` `cage` `springs` `fender` `tools` `trough` |
| Inside | `lining` `floor` `fit` `seats` `shells` `batt` `radio` `ammo` |
| Engine | `cyl` `crank` `pipes` `gear` `fans` `belts` `tanks` `air` |

`shells` is for cannon rounds, `ammo` for machine-gun magazines and belts.

Every inside and engine zone counts as interior. Inner walls may be a separate `lining` mesh, or stay part of `hull` and `turret` if their `_WEAR` blue value is 0.5, as in the Panzer I.

**Group** says what moves together:

| Group | Use |
|---|---|
| `t_...` | turns with the turret, e.g. `turret__t_shell`, `lining__t_lining` |
| `t1_...`, `t2_...` | the same, for tanks with several turrets |
| `t_gun` | the turret's main weapon and all that tilts with it, also when that is a pair of machine guns |
| `t_mg`, `hmg` | a turret machine gun that moves on its own, hull machine gun |
| `wheels_l`, `wheels_r` | all wheels of one side |
| `tracks_l`, `tracks_r` | the full track of one side |
| anything else | fixed to the hull |

## Keep these parts separate

- **Turret:** everything that turns, including parts inside it.
- **Guns:** everything that moves up and down with the gun, separate from the turret shell. Parts that stay still, such as a strip below the gun shield, belong to the turret. The turret needs a real opening behind the gun shield.
- **Wheels:** one mesh per side is enough. Wheels must not touch each other or be joined to the hull, so that the script can separate them. One mesh per wheel (`w_l01`, `w_r01`..., front to back) also works.
- **Hatches and visors:** each is its own mesh, modelled closed.
- **Track:** the full track of each side. Every link is one closed piece, all links are identical and none are joined. A separate `tracks__link` is not needed.

## Modelling

- Model real shapes: rivets, bolts, plate edges, hinges. They are baked into textures, so the triangle count is free.
- Surfaces face outward. No duplicate or overlapping faces.
- Close the hull where it can be seen through slits, hatches or the turret ring.
- No markings in the geometry. They are paint.

## Interior (may come later)

Only what can be seen from two seats, the driver and the commander/gunner:

- inner walls, floor, roof, turret ring and turret inside
- vision slits as real openings, all the way through visor, armour and vision block, so that the player can see out from each seat
- everything that turns with the turret, such as seat and handwheels, with room to turn all the way round
- gun breech, sight, controls, seats, ammunition racks
- engine only where it is visible from a seat

A tank without an interior can be used in the game, but the player cannot enter it.

## Data file: `tank.json`

- Positions are `[x, y, z]` in metres, in the same coordinates as `tank.glb`.
- Angles are in degrees. Turning left and raising the gun are positive.
- Use `null` for anything unknown. **Do not guess silently:** if a value is an estimate, say so in `notes`.

The numbers below only show the format. They are not data for a real tank.

```json
{
  "name": "Example tank",
  "variant": "Ausf. X, 1936",
  "nation": "Germany",
  "weight_t": 5.0,
  "road_speed_kmh": 35,
  "engine_hp": 60,
  "crew": ["driver", "commander/gunner"],
  "radio": "receiver",
  "turrets": [
    {
      "groups": "t_",
      "pivot": [0.0, 1.3, -1.8],
      "min_deg": null,
      "max_deg": null,
      "drive": "hand",
      "turn_deg_per_s": null
    }
  ],
  "guns": [
    {
      "name": "machine guns",
      "group": "t_mg",
      "turret": 0,
      "pivot": [0.0, 1.5, -1.3],
      "muzzles": [[0.1, 1.5, -0.9], [-0.1, 1.5, -0.9]],
      "calibre_mm": 7.92,
      "min_elev_deg": -10,
      "max_elev_deg": 20,
      "rounds": null
    }
  ],
  "eyes": {
    "driver": {"position": [0.3, 1.2, -1.2], "turret": null},
    "gunner": {"position": [0.0, 1.5, -1.8], "turret": 0}
  },
  "wheels": [
    {"id": "w_l01", "centre": [0.8, 0.5, -0.4], "radius": 0.3, "kind": "sprocket"}
  ],
  "track": {
    "links_per_side": 90,
    "pitch": 0.09,
    "width": 0.28,
    "centre_x": 0.8,
    "path_zy": [[-0.1, 0.5], [-0.2, 0.8]]
  },
  "hatches": [
    {"mesh": "turret__t_hatch", "hinge": [0.2, 1.7, -1.9], "axis": [0, 0, 1], "open_deg": 110}
  ],
  "armour_mm": {
    "hull_front": 13, "hull_side": 13, "hull_rear": 13, "hull_roof": 6, "hull_floor": 6,
    "turret_front": 13, "turret_side": 13, "turret_rear": 13, "turret_roof": 8
  },
  "sources": [
    {"for": "armour_mm", "source": "title and page, or link", "date": "2026-12-26"}
  ],
  "notes": ["Which values are estimates, and why."]
}
```

- `turrets.min_deg` and `max_deg` are `null` when the turret turns all the way round. For a tank with no turret, use an empty `turrets` list and `"turret": null` for its guns and eyes.
- `kind` is one of `sprocket`, `idler`, `road`, `return`.
- `wheels` lists every wheel, also when they are joined in one mesh. `id` is `w_l01`, `w_r01`... from front to back.
- `path_zy` is the closed line through the link pins, seen from the side, without repeating the first point.

## Check before handing over

- [ ] Size matches the sources, and the data file says which source.
- [ ] Faces +Z, left is +X, tracks at y = 0.
- [ ] Every mesh name follows `zone__group`, with a zone from the list.
- [ ] Turning the turret all the way round hits nothing and leaves nothing behind, inside as well as outside.
- [ ] The gun moves through its whole range without cutting into the turret.
- [ ] Each wheel turns around its listed centre, and no wheels or links are joined together.
- [ ] With an interior: driver and gunner can see out through their slits, and there are no other gaps.
- [ ] `links_per_side` x `pitch` agrees with the length of `path_zy`.
- [ ] `tank.json` opens as valid JSON, and estimates are named in `notes`.

## The two finished tanks

Leave these as they are. The game script handles their differences.

- **FT-17** (`ft17_paint/web/tank.glb`): older names without groups, left and right joined, no interior.
- **Type 89** (`type89_paint/web/tank.glb`): the model for the names above, but the wheels on each side are joined.

Both still need a `tank.json`. The game project will write those and keep them there.

## Order

The variants are proposals: confirm each one before starting.

1. **Panzer I Ausf. A**: the test of this document
2. **T-26**, single turret with 45 mm gun
3. **CV-33/35**
4. **BT-5**, with the turret separate so that a BT-7 version can follow
5. **Trubia**, then **Verdeja**: few were built, so expect thin sources
6. Later: Vickers Medium Mk II, M2A2, LT vz. 35, LT vz. 38, Strv m/31, L-60, Fiat 3000 (start from the FT-17), T-28, T-35

The Panzer I has been through the game script. What helped most, for the next tanks: every wheel and every track link one closed piece; the gun shield a separate piece from the strip below it; turret and gun pivots, wheel centres and muzzles written down.
