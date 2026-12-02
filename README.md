# Barnyard Bluff — a Roblox hide-and-seek experiment

A learning clone of the Roblox game *Animal Hide and Seek*, built by a father and daughter who were learning Roblox (Luau) together, with Claude Code doing most of the typing through the Roblox Studio MCP.

Hiders disguise themselves as farm animals and try to blend into real herds. A farmer with a goo blaster has to find them. Every caught animal becomes another farmer. Shooting a real cow by mistake hurts.

It is an experiment and a backup, not a finished product. Take whatever is useful.

> По-русски: учебный клон «Animal Hide and Seek» для Roblox, который мы с дочкой делали, чтобы научиться Roblox и Luau. Код — в `Place1.rbxl` (открыть в Roblox Studio) и копией в `src/`. План, правила и журнал всех этапов — в `CLAUDE.md`. Пользуйтесь на здоровье.

## What works

- Full round loop, forever: lobby → (map vote) → hide phase (farmer locked in a pen, black screen) → seek phase (4 min) → results → lobby.
- Any mix of players: 2 humans + bots, 1 human + bots, or bots only. Bots fill the empty slots; people can join and leave at any time.
- Six animals to disguise as (chicken, pig, sheep, cow, goat, duck), herds of NPC animals that wander, graze and flee.
- Farmer kit: blaster (left mouse button, short range, cooldown), health penalty and stun for hitting NPC animals, caught hiders turn into farmers.
- Taunt (T): an animal sound with particles, gives points, gives your position away.
- HUD, scoreboard with bots, end-of-round results.
- Rule-based bots on both sides: hiders pick spots and copy their herd's rhythm; farmers patrol, build suspicion, share the map between them, get careful after mistakes. Bots can only do what a human can (same actions, same cooldowns, only what they can see or hear).
- Benchmark mode: 20 bot-only rounds and a summary table (see `benchmarks/RESULTS.md`).

## Not finished

- Looks: only the pig is a "real" model (made from our own picture with Tripo, with a Blender skeleton so its legs really walk). The other animals and the farmers are quick AI meshes from Roblox's built-in generator.
- Bot balance: they taunt too often and shoot too many real animals.
- One test map, no shop or rewards, never played on live Roblox servers.
- Stage 12 (LLM-driven bots, armed chickens) exists only as a design note in `CLAUDE.md`.

## Play it

1. Install [Roblox Studio](https://create.roblox.com/) and open `Place1.rbxl`.
2. Press **Test (F5)**. You start as the farmer (`Config.Participants.HumanRolePreference = "PreferSeeker"`); set it to `"Random"` or `"PreferHider"` to play an animal.
3. Controls: WASD, Space, mouse camera, **left click** shoots (farmer), **T** taunts (animal), **1–6** pick an animal during the hide phase.

Note: textures, icons, sounds and meshes are Roblox assets uploaded to the author's account. Images and meshes normally load anywhere; uploaded audio may stay silent outside our own experience because Roblox keeps user audio private by default. Re-upload your own if needed (`assets/` has the files).

## Repository layout

| Path | What it is |
|---|---|
| `Place1.rbxl` | **The game.** Source of truth for all scripts, models and the map. Open in Roblox Studio. |
| `src/` | Read-only text copy of every script in the place (45 files), exported by `tools/export_place_scripts.mjs`, so the code is readable here. Edit in Studio, then re-export. |
| `CLAUDE.md` | Project plan: rules, architecture, the 13 stages, and a detailed log (Progress) of what was built and verified in each stage. **Start here** — for people and for Claude Code. |
| `.claude/skills/roblox-reference/` | Our reference skill: current Studio UI, MCP tool usage and every lesson we learned the hard way. |
| `ASSET_PROMPTS.md` | Prompts used to make the pictures (textures, icons, animal and farmer sheets). |
| `assets/` | Pictures, textures, icons, sounds, the Tripo pig model; `assets/ASSET_IDS.md` lists every uploaded Roblox asset id. |
| `tools/tripo.mjs` | Image → 3D model through the Tripo API (needs your own key in `.env`, never committed). |
| `tools/blender/rig_quadruped.py` | Headless Blender script that puts a walking skeleton into a one-mesh animal. |
| `tools/export_place_scripts.mjs` | Exports all scripts from `Place1.rbxl` into `src/` (no dependencies). |
| `benchmarks/RESULTS.md` | Bot-only benchmark results (our measuring stick for changes). |

## How the code is organised

Everything lives in the place; `src/` mirrors it.

- **Participants, not players** — `ParticipantService` is the only module that knows about Roblox `Players`. Humans and bots are the same kind of participant everywhere else.
- **Roles as data** — `RoleService` changes roles and fires one `RoleChanged` signal; character swaps, abilities, UI and bot brains react to it.
- **One action API** — `ActionService` is the single entry for everything a participant can do; human input (RemoteEvents, validated on the server) and bot brains go through the same path. The server decides hits, catches, timers and scores.
- **Abilities** — one module per ability in `ServerStorage/Abilities` (`Blaster`, `Taunt`), checked and executed by `AbilityService`.
- **Brains** — `BrainService` ticks every bot and NPC at 5 Hz; `PerceptionService` builds what each one may legitimately see and hear; brains (`HerdAnimalBrain`, `BotHiderBrain`, `BotSeekerBrain`) return intents executed through `ActionService`.
- **Animation** — models are rigs with tagged joints; the client animates them in code (`ProceduralMotion` + `RigAnimationController`), for Motor6D rigs and for skinned meshes with bones.
- **Config** — every tunable number (timers, speeds, ranges, bot difficulty, herd sizes…) is in `ReplicatedStorage/Shared/Config`.

## Continuing the project (people or Claude Code)

1. Read `CLAUDE.md` (rules + stage plan + Progress) and `.claude/skills/roblox-reference/SKILL.md`.
2. Open `Place1.rbxl` in Roblox Studio and connect the Studio MCP to Claude Code (in the project folder):
   `claude mcp add --transport stdio Roblox_Studio -- "cmd.exe" "/c" "cd /d %LOCALAPPDATA%\Roblox && .\mcp.bat"`
3. Asset uploads through the MCP need the place to be published (privately is enough) and the MCP permissions enabled in Studio's Assistant settings.
4. After changing the game in Studio: **File → Download a Copy** over `Place1.rbxl`, run `node tools/export_place_scripts.mjs`, commit both.
5. Before saying something works, test it as a human in Play (a real mouse click, a real key press) and check what a model faces by eye — bot-only tests and bone numbers have fooled us before (see the Progress log).

Next planned stage: 12 — design only first (LLM agent bots via DeepSeek/Qwen behind the existing Brain interface, and our own ideas such as armed chickens).

## License

Code: MIT (see `LICENSE`). Pictures, textures, icons and the pig model were made for this project and may be reused under the same terms. The pig/sheep/cow taunt sounds are referenced by id from Roblox's licensed Pro Sound Effects library and are not part of this repository.
