# Interwar Tanks: design

Working title. Written 2026-12-26. Steps 1 to 4 of the order of work are built, and the Panzer I of step 5; see `README.md`.

**[D]** = you decided it. **[P]** = proposed, and you have not objected. Change anything.
Historical facts and figures here are from memory unless a source is given. Check them before they go in the game.

## The game in one paragraph

A single-player strategy game about 1930s armour. You command a small mixed force of tanks, infantry and guns from above. At any moment you can enter one of your tanks and fight from inside it, in first person. You see less from in there, but you fight better than the computer crew.

## Main decisions

- **[D]** Strategy view from above, with first-person view from inside your own tanks.
- **[D]** Most of the playing time is in the command view.
- **[D]** Player against computer for now. Playing either side comes later.
- **[D]** The Spanish Civil War is the first campaign.
- **[D]** Tank models are made in a separate chat, with its own workflow. See `MODEL_SPEC.md`.
- **[D]** Soldiers are simple in detail for now: realistic shape, painted-looking clothes, little facial detail.
- **[P]** You play the Republican side first.
- **[P]** Infantry squads and anti-tank guns are in the game.
- **[P]** About 6 tanks a side in the prototype. Real battles use the numbers that were there, in platoons (see "Commanding many tanks"). No base building and no resource gathering.
- **[P]** Battles of 10 to 20 minutes.

## Command view

- Camera looks down at an angle. Tanks need a clear outline, a unit number and a small marker.
- Orders: move, attack, hold, take cover, retreat, face this way. Orders can be queued.
- Facing matters, because armour differs by side.
- You see only enemies that your units have spotted.
- Pause and 2x speed are available, so slow advances do not drag.
- An alert tells you when a unit makes contact. One key takes you into that tank.
- **[D]** The battle is played with an Xbox controller (2026-12-26). **[P]** Keyboard and mouse keep working. See "Controller".

## Inside a tank

- Two seats: driver, or commander/gunner. The computer crew does the other jobs.
- You can enter at any time, not only in combat.
- The battle continues in real time. No pause, no overview, and only simple orders ("follow me", "hold").
- Your other units follow their last orders.
- If the tank is knocked out, you return to the command view.
- **Balance rule:** a battle can be won without entering a tank. Entering one at the right moment can turn a fight. Computer crews must be competent without you.
- A tank without a finished interior can be commanded, but not entered.

## Commanding many tanks

You want command of single tanks and of groups, and battles sized by what was really there (2026-12-26).

- **Prototype:** orders to one unit, to all tanks, to all infantry, or to everybody. A group moves in line.
- **[P]** After it: **platoons** of 3 to 5 tanks as one unit with one marker. Orders such as advance in line, follow in column, cover them, go round the flank. Any one tank can still be picked out or entered.
- **[P]** Saved groups: tanks and infantry that work together.
- **Jarama, from search results only, to be checked:** about 50 T-26s in the Republican counterattack of 14 February ([Wikipedia](https://en.wikipedia.org/wiki/Battle_of_Jarama)); 55 tanks on the Nationalist side by one account. That is about 10 to 15 platoons a side, so a battle would show one part of the front at a time, or need platoons to run themselves well.
- FT-17s at Jarama are **not** documented so far. They are in the prototype because the model exists.
- Needs faster driving code first: today's costs about 0.4 ms a tank in every physics step.

## Controller

**[P]** Layout for the prototype, to be changed after you play it.

| | Commanding from above | Inside a tank |
|---|---|---|
| Left stick | move the camera over the ground | drive and steer |
| Right stick | turn and zoom the camera | turret and gun |
| RT | - | fire |
| LT | hold for slow, exact pointing | gun sight: the gun swings to what you look at, then the sight opens |
| A | select; with a unit selected: go there, or attack that enemy | - |
| B | deselect, cancel | brake |
| X | hold position | "follow me" / "hold" to the others |
| Y | enter the selected tank (its order goes on until you take the stick; hold B to halt) | back to the command view |
| LB, RB | previous, next unit | - |
| RB held | order wheel: face this way, take cover, retreat, queue | machine gun |
| D-pad | up: 2x speed; down: all units; left, right: groups | - |
| View | jump to the last alert | - |
| Menu | pause; orders can still be given | menu |

- A pointer stays in the middle of the screen and pulls gently towards units near it. You move the camera, not a cursor.
- Few units (about 4 tanks and 2 squads) are what makes this practical. No box selection.
- The gun sight has no aim assist, only finer stick movement: real values are never faked. A scale shows how far the gun can still go up and down; at the end there is a buzz and a message (2026-12-27).
- **[P]** If that is not enough: "hold on target" (the crew keeps the gun roughly on the chosen tank) and "find me a firing position" (the driver creeps until the gun bears).
- The controller shakes when you fire and when you are hit.

## Fighting

- Slow, heavy movement. Each track drives separately. Tanks turn on the spot badly and climb slowly.
- Turrets turn at their own speed and lag behind the aim.
- Shells have travel time and drop.
- Damage depends on where you hit: tracks, engine, turret, crew.
- No enemy health bars. Smoke, a thrown track and slowing down show the damage.
- Tanks cannot hold ground alone, and infantry struggles to advance without them. This was the central problem of the period, and it is the heart of the game.
- Tanks near unseen infantry are in danger. Anti-tank guns are hard to spot.
- Nations differ in command as well as in armour. FT-17s get orders late unless a command tank is near; tanks with radio respond at once.
- Real values are never faked for balance. Balance comes from cost, numbers and objectives.

## Seeing the damage: hit window and lasting marks

Your idea, 2026-12-27. **Built the same day: the marks (1) and the burnt look (3). The window and the zoom too. Not built: loose parts (2).**

**[D]** When you hit an enemy tank from inside your own, a small window in the game shows that tank taking the damage, and the damage stays on it.

**Lasting damage without new meshes [P].** The game already knows for every shell the place, the angle, whether it went through and what it hit inside. Three layers:

1. **Marks in the paint shader.** Each tank keeps a list of its hits (place on the part, direction, size, kind), about 16 to 32, and the shader draws them: a dark hole with a bright torn rim, a long gouge for a bounce, a shallow dent, bare metal and scorching around it. They sit in the part's own space, so they turn with the turret, and all three versions of the tank show them. Dents are shading only: the outline does not change.
2. **Loose parts.** Fenders, wheels, hatches, lamps and silencers can be bent, hidden or thrown off, since the outline shows these best. Tracks already come off. Needs those parts kept separate by `convert_tank.py`.
3. **Burnt out.** One value that blackens the paint, for tanks that burned.

As built (`tank_marks.gdshaderinc`, `TankVisual.add_mark`): 32 marks a tank, at most 10 of them bullets; when full, the oldest goes. Cost with 12 tanks, each with 32 marks: about 15% of the frame rate (358 to 297 fps close up). The stand-in T-26 still has the old stuck-on pictures until its model is ready.

**The window [P].** A second camera on the real enemy tank, not a copy, so it always shows the true state. It opens as the shell arrives, for 2 to 3 seconds, from the side that was hit, with a line such as "hull side, goes through, engine hit". Small picture (about 480 x 270) and only while open, to save frame rate. One hit at a time: a new hit restarts it, and machine-gun bullets do not open it.

**[open]** Does it show everything, or only what your crew could see? The design says that damage is read from smoke and slowing down, not told. Proposal: the outside view for everyone, and the cutaway of the inside only as an option.
**[open]** Slow motion in the window only, or none. The battle itself keeps running.

**When [P]:** the marks are done; next the window; then loose parts, together with the T-26.

### Hitting anti-tank guns from a distance

User, 2026-12-27: too difficult. Causes found and changed the same day:

- The sight never told the distance. Now the commander calls it, and two red points show where to hold on a known enemy.
- Only a circle of 0.42 m counted as a hit on a dug-in gun, though its shield is 1.35 m wide. Now all of the body that is drawn counts, except the long barrel and the trails (cannon shells only; bullets as before).
- An explosive shell that lands within about a third of its reach (1.2 to 1.8 m) wrecks the gun; further out it frightens the crew.
- The sight narrows to 10 degrees instead of 14.

Average shots to silence a gun at 300 m, aim error 1.5 mrad: FT-17 before 10 to 15 with the distance guessed, now 1.4 with it told; T-26 before 3.5 to 4.3, now 1.3.

The computer's tank gunners got a wider error against guns to make up for the larger target (`SMALL_TARGET` 7, was 4). Nine battles played by the computer after that: careful 2 won of 3, rush 3 won of 6. Few battles, so only a rough picture.

### Clearing infantry out of a trench

User, 2026-12-27: they cannot be hit, they keep their heads down. Measured: one FT-17 needed three to five minutes and more, and pinned men never gave up. Changed the same day:

- Explosive shells are twice as dangerous to men in a trench, and frighten them for longer.
- Men in a trench who stay pinned down for 6 seconds run away when half of them are gone, or when an enemy tank is within 25 m. A tank that close frightens them by itself: about 14 seconds without a shot. Within 16 m they throw grenades.
- They stand while a tank of their own that can fight is within 60 m. The crew of a gun never runs.
- Men in the open do not run without an order. When they did, the player lost both squads in all seven careful battles.

Now: T-26 with machine gun 9 to 52 s, T-26 shells only 14 to 138 s, FT-17 at 60 m 32 to 130 s, at 150 m two to over three minutes. An FT-17 should drive up. Eight battles after the last change: careful 3 won of 4, rush 2 of 4.

### Zoom at the moment of impact

Your idea, 2026-12-27 (typed in the T-26 chat): zoom in when a shell strikes an anti-tank gun or a vehicle. **Built 2026-12-27** (`hit_camera.gd`): window, zoom, skipping, setting, free viewpoints, unspotted enemies left out. **Not built:** the gun coming apart, the crew getting out, sound, the look inside.

What other games do (read about, not played for this):

| Game | What it shows | What we take |
|---|---|---|
| Sniper Elite 5 | slow-motion shot camera with a look inside; the player sets how often it comes, or turns it off, and can change its speed and angle ([source](https://www.gamedeveloper.com/press-release/sniper-elite-5-takes-kill-cam-to-the-next-level)) | the full zoom, kept for shots that decide something, with a setting |
| War Thunder | a hit camera that shows the damage to the target while you play on; it can be switched off ([players' thread](https://steamcommunity.com/app/236390/discussions/0/3821921399624688701)) | the small window for ordinary hits |
| World of Tanks | after a tank is destroyed: the path of the shell, armour, penetration, and the enemy only if he was spotted ([1.24.1](https://worldoftanks.eu/content/docs/release_notes/release-notes-1-24-1/)) | one line of facts; never give away hidden enemies |
| Gunner, HEAT, PC! | every shot can be reviewed after the battle ([Steam](https://store.steampowered.com/app/1705180/Gunner_HEAT_PC)) | later: a list of your shots on the result page |
| Company of Heroes 3 | damage appears on the part that was hit ([NME](https://www.nme.com/news/company-of-heroes-3-tanks-will-show-accurate-dirt-and-damage-3210943)) | the lasting marks above |

A study of action games found that a short stop, matching sound and camera work do most for the feeling of impact ([paper](https://arxiv.org/abs/2208.06155)). Our game has no sound yet.

**Two levels [P]**

1. **Full zoom** when your cannon shell destroys a gun or knocks out a vehicle. The view jumps to about 7 m from the target as the shell strikes, time slows down, and after about 3 seconds you are back in your sight.
2. **Small window** for other cannon hits, as above. Time does not slow and you keep control. Misses and machine-gun bullets show neither.

**Rules [P]**

- Any button ends it at once. A hit on your own tank ends it too.
- Setting: full zoom and window (as above), window only, off.
- Only from inside a tank. From the map the battle is not interrupted.
- The camera picks a free side, never inside a wall or the ground, and enemies you have not spotted are not drawn in it.
- The result is the real one: the camera only shows what the damage rules decided.

**What each target needs**

- *Anti-tank gun:* today it only tilts and smokes. Needed: a bent shield, a wheel that comes off, the gun thrown back, earth and splinters, the crew falling or running. No gore.
- *Vehicle:* the lasting marks, sparks for a bounce, a flash and smoke for a hole, hatches thrown open and the crew getting out when it is knocked out.

**How, as built:** the camera opens in the same instant the shell strikes, not before. The shell crosses the last metres in a hundredth of a second, so nothing is missed, and the picture can never disagree with the result. Time runs at a fifth for 0.7 s, then picks up again to show the smoke; 2.9 s in all. The window costs about a quarter of the frame rate while it is open (450 to 330 fps at 1920x1080).

**Order [P]:** 1. marks, 2. camera for window and zoom together, 3. the anti-tank gun coming apart, 4. sound of firing and impact, 5. as an option, the look inside (the places of crew, engine and ammunition are already known for each tank).

**[open]** Full zoom on every decisive hit, or only the first of each kind in a battle?

## Spanish campaign

You choose a side, not a nation.

| Side | Tanks |
|---|---|
| Republican | T-26, BT-5, FT-17, Trubia |
| Nationalist | Panzer I A, CV-33/35, captured T-26 |

Candidate battles, each to be researched first:

| Battle | Main idea |
|---|---|
| Oviedo, 1936 | small opening battle, FT-17s and Trubias |
| Seseña, October 1936 | break through, then get back out |
| Madrid, November 1936 | defend the edge of the city |
| Jarama, February 1937 | river crossings, olive groves, counterattacks |
| Guadalajara, March 1937 | tankettes on a muddy road |
| Fuentes de Ebro, October 1937 | fast tanks carrying infantry into a trap |
| Teruel, winter 1937-38 | snow and frozen ground |
| Ebro, 1938 | bridges and a bridgehead |

- Surviving tanks and crews carry over between battles.
- Knocked-out tanks can be recovered. Whoever holds the field keeps the wrecks.
- The Verdeja prototype did not see combat, so it is a bonus tank.
- Period unit signs, numbers and recognition crosses are fine. No swastikas and no party symbols.
- Military units only. Civilians are never targets.

## First real battlefield: Jarama, February 1937

**[P]** Jarama, proposed 2026-12-26. **[D]** The ground should look as it did then, as far as sources allow.

- **Shape of the land:** Spanish LiDAR heights, for hills, ridges and valley only. Quarries, motorways, new buildings and changes to the river are taken out by hand.
- **What stood on it:** villages, olive groves, tracks, bridges and trenches come from period sources, never from today's map.
- Every feature is marked as documented, likely or guessed.
- **Place:** you lean towards the Morata de Tajuna side (2026-12-26). **[open]** until we know how well its 1937 ground is documented. The others are the Arganda bridge, the Pindoque railway bridge, San Martin de la Vega and Pingarron hill. The fighting was mostly at the crossings and on the high ground, not in the towns.

Sources found 2026-12-26, from search results only. Nothing is downloaded, and licences and sizes are not checked:

| Source | Use | Still to check |
|---|---|---|
| US Air Force flights, 1945-46 and 1956-57, in the Spanish mapping agency's [photo library](https://datos.gob.es/es/aplicaciones/fototeca-digital) | fields, groves, tracks and villages 8 to 20 years later | that they cover the area; licence |
| [Operations map drawn on glass](https://revistas.ucm.es/index.php/AGUC/en/article/view/108844), 1937, Museo del Ejercito (MUE-201861). Article opened 2026-12-26, CC BY 4.0 | trenches, command posts and anti-tank ditches after the front settled; Republican red, Nationalist blue. **Only the Rivas-Vaciamadrid spur, not Morata** | whether the licence covers the museum's picture |
| Army map 1:25,000, 1936 (sheet Perales del Rio is shown in that article) | **best lead for the ground just before the battle** | whether the sheets for Morata exist, where, licence |
| 1:50,000 map, sheet 605 Aranjuez, 1937 edition (used in that article, Archivo General Militar de Avila) | roads, crops, villages; so wartime editions exist | the 1937 edition of sheet 583, Arganda |
| [Archaeology of the battle](https://revistas.ucm.es/index.php/CMPL/en/article/view/CMPL0808220063A), Complutum 2008 | surviving trenches and positions | which places it maps |
| [War photographs](https://vscw.ca/en/node/79), Salamanca archive | look of the ground and the people | rights |
| Map sheet 583, Arganda, 1:50,000 | roads, crops, village outlines | an edition from 1937 or earlier: the one found is from 1965 |

Leads for people and units, not yet an order of battle: the columns of Barron and Asensio (Nationalist); the Garibaldi Battalion of the International Brigades, and General Vicente Rojo's own written account (Republican). The article on the glass map cites Rojo describing the valley: north to south, rolling sides, small steep banks.

**To research before the real battle: strength of both sides at Jarama.** Infantry (brigades, battalions, men), artillery (batteries, calibres, where they stood) and aircraft (types, numbers, who held the air on which day), each with a source. Nothing reliable found yet. From memory only, to be checked: I-15 and I-16 (Republican); He 51 and CR.32 (Nationalist).
In the game: infantry as squads on the map, heavy artillery firing from off the map when called, aircraft in single attack passes. The prototype has only squads and two anti-tank guns.

## Animated history before each battle

**[D]** The game tells the history as well. **[P]** How:

- An animated briefing: the background, then a period-style map on which the front and the units move.
- Short portraits of the main commanders and units of both sides.
- The town and its surroundings, ending on the ground where you then fight.
- It can be skipped, and watched again later.
- Every fact has a source, both sides are covered, and disputed points are called disputed.
- Photographs only with known rights. The rule on symbols applies here too.
- Built with the first real battle (step 8), not before.

## All tanks

10 nations and 17 tanks. The BT-5 and BT-7 count as one model with two turrets.

| Stage | Tanks |
|---|---|
| 1. Spain | FT-17, Panzer I A, T-26, CV-33/35, BT-5, Trubia, Verdeja |
| 2. Far East | Type 89, BT-7 turret, and the T-26 again |
| 3. "What if" battles | Vickers Medium Mk II, M2A2, LT vz. 35, LT vz. 38, Strv m/31, L-60, Fiat 3000 |
| 4. Heavies | T-28, T-35: several turrets, so special rules for aiming and crews |

The Vickers Medium and M2A2 are my choice for Britain and the US. You have not confirmed them.

## Troops, guns, planes and trucks

All **[P]** except the simple style of the soldiers and the detail of the machines.

- **[D]** Guns, trucks and planes are modelled in as much detail as the tanks, and go through the same conversion. The in-game versions are reduced to suit how close they are seen.

- **Troops:** one body and one skeleton for everyone. Uniforms, helmets and weapons are swapped on top. Squads of 6 to 8, ordered as one unit, and about 60 soldiers on screen at most (to be tested).
- **Animations, about 12-15:** stand, walk, run, crouch, crawl, fire, throw, climb onto a tank, get hit, fall, and gun crew work.
- **Anti-tank guns:** on the map, with moving parts like a tank turret and no skeleton. Start with the German 37 mm and the Soviet 45 mm.
- **Heavy artillery:** off the map. You call for a barrage and see the shells land.
- **Planes:** events, not units. They make one pass when called or sent. Likely types: I-15 and I-16 (Republican), He 51 and CR.32 (Nationalist).
- **Trucks:** turning and steering wheels, no skeleton.

Built in this order: plain figures and a box gun for the prototype; then one finished soldier and one real gun; then uniforms for both sides, gun crews, trucks and off-map artillery for the first real battle; planes last.

## Prototype

| | You | Computer |
|---|---|---|
| Tanks | 3 FT-17, 1 T-26 stand-in | 3 Panzer I stand-ins |
| Support | 2 infantry squads | 2 infantry squads, 1 anti-tank gun |
| Task | take the high ground beyond the river | hold it, then counterattack once |

- Map: 500 x 500 m of Jarama-style country with a river, a bridge, a ford, an olive grove and a ridge. A fictional action. Later maps may need about 1 km.
- Quick start for trying things out: over the river, near the ridge (user, 2026-12-27).
- Stand-ins are plain boxes of the right size. Infantry are simple figures. The tank interior is a box with a slit and a sight.

It must answer three questions before many more tanks are modelled:

1. Is commanding from above enjoyable by itself?
2. Is entering a tank exciting without becoming the answer to everything?
3. Do tanks and infantry really need each other?

## Order of work

1. FT-17 converted and standing in an empty scene. **You compare it with a render of the original.**
2. Driving, by hand and by "go there" order. **You play it.**
3. Guns, hits and damage.
4. The prototype battle. **Built 2026-12-26: you play it, and we decide what to change.**
5. Panzer I through the whole model process, then the T-26 and CV-33. **Panzer I done 2026-12-27; the other two are being modelled in their own chat (asked 2026-12-27).**
6. One finished soldier with skeleton and animations, and one real anti-tank gun.
7. Tank interiors, starting with the FT-17.
8. Better computer opponent, the first real battle, menus and sound.
9. More battles, tanks and planes, by stage.

The computer opponent grows in the same way: first defend, then counterattack as a group, then scout, choose where to attack and keep a reserve.

After each step: run the game, take a screenshot, check the log for errors, and measure the frame rate at 1920 x 1080. Target: 60 fps with 12 tanks on screen.

## Technical choices

- Godot 4.7.1. Typed GDScript, Forward+ renderer. Git from step 1.
- Tanks are a custom rigid body with ground rays along each track, not Godot's car vehicle.
- Terrain is our own height map, with no add-on.
- Player and computer give the same kind of orders to the same units. That keeps "play either side" cheap to add.
- One resource file per tank for all tuning values, with sources.
- Computer crews and player seats use the same controls, so entering a tank only changes who gives the input.

### Tank conversion

One repeatable script in Blender 5.3 (`-b --factory-startup`; never call `read_factory_settings`):

1. Turn the model to face Godot's -Z. Put the origin on the ground at the middle of the tracks.
2. Split into hull, turret, gun, wheels and tracks. Remove the interior into its own file.
3. Reduce to about 40,000, 12,000 and 3,000 triangles. Tracks have their own budget; far tanks get a textured band.
4. Unwrap, then bake normal, ambient occlusion and wear at 2048 px. Compare with 4096 on the FT-17.
5. Export a `.glb` with named pivots: `Hull`, `Turret`, `Gun`, `Muzzle`, `Wheel_L_01`...

Camouflage is a Godot shader worked out from the position on each part, as in the paint shops, so it has no seams and turns with the turret.

The full-detail source models are made in separate projects and are not in this repository.

### Found in the two finished models (2026-12-26)

- **FT-17:** 10 meshes, 899,376 triangles. It has no interior meshes. All tracks are one mesh and all wheels are one mesh. The moving gun mesh is small, so part of the gun mount is probably in the turret mesh: check before making the gun elevate.
- **Type 89:** 52 meshes, 1,459,036 triangles, with interior. Left and right are already separate, but the wheels on each side are joined.
- The left side is +X before the turn and -X after it.
- The FT-17 paint shop has French and museum designs. A design for Spain has to be researched.

## Rules

- No downloaded models, textures or sounds without source, licence and size agreed first.
- `README.md` will say how to run the game, how to convert a tank, and what is still a placeholder.
- Say plainly what does not work yet.

## Open questions

- Britain and US: Vickers Medium Mk II and M2A2?
- Soldier animations: made in Blender, or from a library (source, licence and size agreed first)?
- How long is the campaign, and how do losses and repairs work?
- Later: does "both sides" also mean two human players?
