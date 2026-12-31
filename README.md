# Interwar Tanks

A strategy game about 1930s tanks. You command a small force from above, and at any moment you can climb into one of your own tanks and fight from inside it. The first campaign is the Spanish Civil War.

![A Panzer I is knocked out](docs/img/hero.jpg)

**See it:** https://hitsujioyaji-cpu.github.io/interwar-tanks/

It is a work in progress. One made-up battle can be played from start to end. There is no sound yet, the T-26 is still a plain box, and there is no ready-made download.

## Play it

1. Install [Godot 4.7.1](https://godotengine.org/download/archive/) or later (the standard version).
2. Choose **Code > Download ZIP** and extract it, or clone the repository.
3. In Godot, choose **Import** and pick `game/project.godot`. Wait for the first import to finish.
4. Press **F5**. In the briefing, A (or Enter) begins the battle, and X (or N) begins it close to the ridge.

You need a graphics card that supports Vulkan. The game was measured at 1920 x 1080 on a GeForce RTX 5060 Ti. An Xbox controller is recommended; keyboard and mouse work too. [All controls](game/docs/PLAN.md#controls).

## The plan and its history

**[Read it on the web page](https://hitsujioyaji-cpu.github.io/interwar-tanks/plan/)**, with a search, or here:

- [The plan and its history](game/docs/PLAN.md)
- [The design](game/DESIGN.md)
- [Rules for new models](game/MODEL_SPEC.md)
- [Running, testing and converting](game/README.md)

In these notes, "the user" (or "you" in the design) is the person who directs the game.

## What is where

| Folder | What it holds |
|---|---|
| `game/` | The Godot project: scripts, shaders, tanks and the plan |
| `game/tools/` | The script that turns a full-detail model into a game tank |
| `docs/` | The web page |

The full-detail source models are not in this repository, so the conversion tools are here to show how it was done.

## Licence

Code, models and textures are under the [MIT licence](LICENSE). They were made for this project; nothing was downloaded for the game. The web page uses the Alegreya fonts, under the SIL Open Font License (`docs/fonts/OFL.txt`).

The battle in the game is made up. Markings and flags appear for their history only.
