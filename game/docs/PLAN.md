# The plan and its history

A strategy game about 1930s tanks, made in Godot. You command a small force from above, and at any moment you can climb into one of your own tanks and fight from inside it. The first campaign is the Spanish Civil War.

These are working notes. "The user" is the person who directs and tests the game. *(my pick)* marks a choice made by the AI that the user has not confirmed. Numbers are measurements unless they are called estimates. Historical facts without a source are from memory and still have to be checked.

![A Panzer I is knocked out, seen by the hit camera](images/01_panzer_knocked_out.jpg)

## Where it stands (30 December 2026)

Step 5 of 9 is under way. One made-up battle can be played from start to end.

| Part | State |
|---|---|
| Command from above, orders, pause, double speed | built |
| Climbing into a tank: driving, gun sight, machine gun | built, with a view slit instead of a real interior |
| Driving on real ground: slopes, steps, trenches | built |
| Shells, armour, damage to crew and machinery | built |
| Damage marks that stay on the tank | built for the FT-17 and Panzer I |
| Hit camera: slow zoom and small window | built |
| Infantry squads and anti-tank guns | built, with plain figures and a gun made of blocks |
| Computer opponent | built: defends, then counterattacks once |
| Quick start near the ridge | built |
| Renault FT-17 | in the game |
| Panzer I Ausf. A | in the game |
| T-26 | model finished in its own project; still a box in the game |
| CV-33 | model finished in its own project; not in the game |
| Anti-tank gun that comes apart when hit | proposed, next in the agreed order |
| Sound | proposed; the game is silent |
| Tank interiors, finished soldiers, menus | planned |
| Platoons and larger battles | designed, needs faster driving code |
| Real battlefield: Jarama, February 1937 | researched a little; nothing built |
| Animated history before a battle | designed only |
| Playing the other side | parked until later |

### What waits for the user

- Does the fight start soon enough with the quick start, and does clearing a trench feel right?
- Next step: the anti-tank gun that comes apart, or first the T-26 and CV-33?
- Slow zoom on every decisive hit, or only on the first of each kind?
- Are the Vickers Medium Mk II and the M2A2 the right tanks for Britain and the United States? *(my pick)*

## Controls

An Xbox controller is the main way to play. Keyboard and mouse work too.

| From above | Controller | Keyboard and mouse |
|---|---|---|
| Move the view; turn and zoom | left stick; right stick | W A S D; Q E and wheel |
| Select, then send or attack | A | left click, then right click |
| Do this afterwards | hold RB and press A | Shift and right click |
| Hold, face there, back away | X, RB+X, RB+B | X, G, B |
| Next unit | LB, RB | Tab, or 1 to 6 |
| Everybody; all tanks; all infantry | D-pad down; left; right | 7 for everybody |
| Double speed; pause | D-pad up; Menu | F; Space |
| Climb into the selected tank | Y | Enter |

| Inside a tank | Controller | Keyboard and mouse |
|---|---|---|
| Drive; look | left stick; right stick | W A S D; mouse |
| Gun sight; fire | LT; RT | right button; left button |
| Machine gun (T-26) | RB | F |
| Brake | B | Space |
| Change shell | D-pad left or right | Tab |
| The others follow or hold | X | X |
| Hit camera: zoom, window, off | View | V |
| Back to the map | Y | Enter |

In the briefing, A starts the battle and X starts it close to the ridge.

## How it works

- **Same rules for both sides.** Player and computer give the same orders to the same units, and the computer's crews use the same controls as the player. That keeps playing the other side cheap to add later.
- **You see what your units see.** Hidden enemies are not drawn. The computer also knows only what its own units have seen.
- **Tracks, not wheels.** About 50 rays around the two tracks carry the tank and push it. It steers by holding one track back, as the real one did.
- **A shell is followed all the way.** It drops and slows down, meets a plate of a given thickness at an angle, and bounces, stops or goes through. If it goes through, it is followed inside to crew, engine, gearbox, fuel and ammunition. There are no health bars.
- **Real values are not changed for balance.** Balance comes from numbers, places and tasks. Many values are still estimates, and the files say which.
- **Paint is calculated.** Camouflage, rust and damage marks are worked out by a shader, so one model carries every paint scheme, and holes turn with the turret.

More in [the design](../DESIGN.md) and [the rules for new models](../MODEL_SPEC.md).

## Known rough edges

- There is no sound at all.
- The T-26 is a box, the soldiers are plain figures, and the anti-tank gun is made of blocks.
- The map is made up. No FT-17 is documented at Jarama so far; it is there because the model was finished first.
- The FT-17 climbs a step of 0.6 m but not 0.8 m. A source gives 0.91 m for the version built in the United States. Its centre of mass is an estimate.
- The commander calls distances exactly, which a real one could not do.
- Men who run away vanish after 14 seconds. Nobody surrenders.
- The enemy commander has one plan, and its guns never move.
- The Spanish flags and roof cross on the Panzer I rest on a single forum post.
- An FT-17 that shells a trench from 150 m still needs two to over three minutes. It has to drive up.

## Order of work

1. FT-17 converted and standing in an empty scene. **Done 26 December.**
2. Driving, by hand and by order. **Done 26 December.**
3. Guns, hits and damage. **Done 26 December.**
4. The prototype battle. **Done 26 December.**
5. Panzer I, then T-26 and CV-33. **Panzer I done 27 December.**
6. One finished soldier and one real anti-tank gun.
7. Tank interiors, starting with the FT-17.
8. A better opponent, the first real battle, menus and sound.
9. More battles, tanks and planes.

The user plays after each step and says what to change before the next one starts.

## History at a glance

| Date | What happened |
|---|---|
| 26 December | Idea turned from a third-person tank game into a strategy game; design and model rules written; steps 1 to 4 built |
| 27 December, morning | Panzer I in the battle; better gun sight; tracers and hit reports |
| 27 December, midday | Damage marks; hit camera |
| 27 December, afternoon | Anti-tank guns fairer to hit; squads easier to select; trenches can be cleared; quick start |
| 30 December | This plan, the web page and the public copy |

---

## 26 December: from a tank game to a strategy game

**The start.** The user brought a written plan for a small third-person tank game: three nations, one tank each, the FT-17, the Type 89 and the Panzer I. Two of them were already modelled. The first message was "we are in the planning stage for this new game so don't do anything yet".

**The turn.** Three minutes later the user wrote:

> I am thinking of having a 3rd person strategy and then when the tanks engage, allowing the user to inhabit tanks on his/her side in first-person from within the tank...

Asked how much of the game that should be, the answer was "Mostly command". That solved real problems in the first plan. A tank that drives 7 km/h is dull to steer across a map, but fine to order across one. A Panzer I that cannot get through armour becomes a scout.

**Decided by the user that day**

- Strategy from above, with a first-person view inside your own tanks.
- Player against the computer for now; "eventually both sides".
- The Spanish Civil War is the first campaign.
- More nations: Britain and the United States, and the suggested tanks from the Soviet Union, Italy, Czechoslovakia, Sweden and Spain. That makes 10 nations and 17 tanks.
- Tank models are made in separate projects, with their own way of working.
- Soldiers are "simple in detail for now". Guns, trucks and planes may be as detailed as the tanks.

**Thrown away:** the third-person view, the three-nation match, and the 5 to 10 minute rounds.

**Written:** `DESIGN.md` and `MODEL_SPEC.md`. The second one was corrected the same day, after the first new model had been measured against it: wheels and track links may stay joined, turrets may sit off-centre, and everything that turns with a turret must have room to go all the way round.

## 26 December: step 1, the FT-17 in the game

![The FT-17 in the game beside the original](images/02_ft17_comparison.jpg)

One script turns a full-detail model into a game tank. It splits it into hull, turret, gun, wheels and tracks, reduces it, and bakes the lost detail into textures.

| | Original | Game |
|---|---|---|
| Close up | 899,376 triangles | 40,297, and about 27,000 for the tracks |
| From 45 m | | 11,892, and about 8,000 for the tracks |
| From 140 m | | 2,858, and about 8,000 for the tracks |

**Measured:** the picture differs from the original by about 6 on a scale of 255. Twelve tanks ran at 389 frames a second from above and 325 close up; the target is 60. Textures of 4096 pixels added almost nothing over 2048, so the smaller ones stayed.

## 26 December: step 2, driving

![The FT-17 climbs a step on the driving course](images/03_driving_step.jpg)

| | Real tank | Game |
|---|---|---|
| Top speed | 7 km/h | 7.0 km/h |
| Steepest slope | 35° | climbs 35°, not 42° |
| Widest trench | 2.1 m | crosses 2.1 m, not 2.8 m |
| Turning circle | 6.1 m | 6.4 m |
| Highest step | 0.91 m | 0.6 m, not 0.8 m |

The speed is for the French tank, the other limits for the version built in the United States. The step was left as it is. Changing an unknown centre of mass until the test passes would only hide the gap *(my pick)*.

## 26 December: step 3, guns, hits and damage

A firing range with five targets. At 100 m a shell from an FT-17 goes through the side of another FT-17 when it strikes fairly straight, bounces off at 50°, and is stopped by the turret.

**Measured:** two equal tanks, front to front at 70 m, won 6 and 9 of 16 duels, with one undecided.

**The controller.** After playing, the user decided: "I think for the battle we should use xbox controller". It was added to the range the same evening, and the user confirmed that it works.

**Looking for the real battlefield.** The user wants to "recreate what the actual battlefield looked like", and pointed out that today's laser measurements show today's towns, not those of the 1930s. So the plan is: modern heights for the shape of the land only, and period maps and photographs for everything that stood on it. The user leans towards Morata de Tajuña. An article with a trench map from 1937 was found, but it covers a different part of the front. The user also asked for "a very animated and cool history" before the battle: the background, the commanders, the units and the town.

## 26 December: step 4, the prototype battle

![The bridge, seen from above](images/04_bridge.jpg)

Take the ridge beyond the river and hold it for a minute. The player has one T-26, three FT-17s and two squads. The enemy has two squads, two hidden anti-tank guns and three Panzer Is.

**Measured:** the computer played the player's side eight times, without ever climbing into a tank. Careful play won 2 and ran out of test time in 2. Rushing the bridge won 3 and lost 1. Twelve fighting tanks ran at 369 frames a second.

**From the user:** "I really like the overhead view", with a wish to command groups of tanks in the numbers that were really there. Platoons were designed for that, and put off by the user: "we can deal with the command system later".

## 27 December: step 5, the Panzer I

![The Panzer I in the game beside the original](images/05_panzer_comparison.jpg)

The Panzer I replaced its box, in Spanish paint. Its sloped plates now count, so some shells bounce off where the box used to stop them. Eight battles showed no clear change in how hard the battle is. The user had the T-26 and the CV-33 started as separate modelling work.

## 27 December: a better gun sight

> It is really hard to use the LT and get a lock on the enemy because the cannon does not lower sufficiently enough... I appreciate the challenge of a moving fire control but please make recommendations as to how to make this mechanic a little bit more satisfying.

The gun's lower limit is measured from the hull. With the nose pointing uphill, the gun cannot reach level ground, and nothing told the player why the stick had stopped working. Five changes were proposed, and the user chose the first three:

1. A scale shows how far the gun can still go. At the end the controller buzzes and a line says "Gun at its lowest: move the tank".
2. The gun first swings to what you were looking at, and then the sight opens.
3. The stick is fine near its middle and fast at its edge.

The limits themselves were not changed, because no manual was found for any of the three tanks. The machine gun moved to RB at the user's wish.

## 27 December: orders, reports and tracers

After the next battle, the user asked for three things, and all were built:

- "tank needs to keep moving in direction originally told when Y is pressed". Climbing in no longer ends an order. The driver goes on until you take the stick.
- "I have no idea if I hit their artillery positions or not". Every shot is now followed by a line that says what it did, or how far it missed.
- "I don't see the machine gun firing at all". The gun was firing, but a bullet lands in about a tenth of a second, too fast to see. Bursts now have a tracer whose trail lingers for a moment. A real one did not linger; it is there so that you can see it.

## 27 December: damage that stays

![Holes, gouges and scorching on both tanks](images/06_damage_marks.jpg)

The user's idea was a small window that shows the enemy tank taking the damage, and damage that stays. The question was whether that needs a new model for every damaged tank. It does not. The paint shader draws up to 32 marks a tank: holes with torn edges, gouges, dents, scorching. A tank that burns out turns black.

**Measured:** undamaged tanks look exactly as before. In the worst case, with twelve tanks close up and 32 marks each, the frame rate fell from 358 to 297.

**Limit:** dents do not change the outline, and only the tracks can come off.

## 27 December: the hit camera

![A Panzer I hit from the T-26, with the window at the top right](images/07_hit_window.jpg)

A second idea from the user: zoom in at the moment of impact. Other games were read about first, not played, and the lesson was to keep the full zoom for shots that decide something.

- **Slow zoom** when your shell destroys a gun or knocks out a tank. About three seconds; any button ends it.
- **Small window** for other cannon hits. The battle goes on.
- It never shows an enemy you have not found, and it can be turned off.

**Thrown away:** opening the camera before the shell arrives. The last metres take a hundredth of a second, so nothing is lost, and the picture can never disagree with the result.

## 27 December: anti-tank guns were unfair

![The sight now tells the distance and where to hold](images/08_distance.jpg)

> I think it is too difficult to hit the anti-tank guns from a distance

Measuring showed three causes, and one was plainly a fault. The sight never told the distance. Only a small circle in the middle of the gun counted as a hit, so a shell could pass through the shield. A near miss with an explosive shell did almost nothing.

| Shots needed at 300 m | Before | After |
|---|---|---|
| FT-17 | 10 to 15 | 1.4 |
| T-26 | about 4 | 1.3 |

The computer's gunners were then made less exact against guns, because their target had grown too. Nine battles after that: careful play won 2 of 3, rushing won 3 of 6.

**Lesson kept:** when something feels too hard, first look for what the player is not told, and only then change numbers.

## 27 December: selecting squads and clearing trenches

> squad b not selectable and all I see is the infantry and I can't hit them because they are keeping their heads down

**Squads.** Only the marker in the middle could be picked. Pointing at a man worked for only 4 of 8 men. Now any man will do. The squads were called A and B, like two buttons on the controller, and B means "select nothing". They are now 5 and 6. Which of these faults the user had met is not certain.

**Trenches.** One FT-17 needed three to five minutes or more to clear a trench, and pinned men never gave up. Explosive shells are now twice as dangerous there, and men run when half of them are down or when a tank comes within 25 m.

**Thrown away:** the same rule for the player's own squads. With it, both squads were lost in all seven careful battles that were played. Now only men in a trench run, and your own squads wait for your order.

![Men leave their trench](images/09_running.jpg)

Eight battles after the last change: careful play won 3 of 4, rushing won 2 of 4. That is too few to be sure of the balance.

## 27 December: a quick start

> for the test runs, we want to accelerate our approach to the ridge

![The quick start, beyond the river](images/10_quick_start.jpg)

Pressing X in the briefing puts the player's units beyond the river, about 200 m from the ridge. The first two places tried were inside the range of an anti-tank gun. In the place that stayed, nothing was hit in the first 15 seconds. Driving straight on, the first gun shows itself after about 45 seconds and the first Panzer after about 80.

## 30 December: the plan becomes public

The user asked for a plan and history like the one of an earlier game, Pterodactyl 3D, readable on a web page and linked from the homepage. This document, the page and a clean copy of the project were made for that. The game itself did not change, apart from one line in the briefing that still called the Panzers stand-ins.
